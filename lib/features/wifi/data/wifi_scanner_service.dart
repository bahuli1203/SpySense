import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:multicast_dns/multicast_dns.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wifi_scan/wifi_scan.dart';

/// Connected Wi-Fi interface snapshot from `network_info_plus`.
class ConnectedWifiSnapshot {
  const ConnectedWifiSnapshot({
    this.ssid,
    this.bssid,
    this.ipv4,
    this.gatewayIp,
    this.subnetMask,
  });

  final String? ssid;
  final String? bssid;
  final String? ipv4;
  final String? gatewayIp;
  final String? subnetMask;
}

/// Discovered Wi-Fi access point entry.
class WifiApObservation {
  const WifiApObservation({
    required this.ssid,
    required this.bssid,
    required this.rssi,
    required this.frequencyMhz,
    required this.capabilities,
    required this.isKnown,
  });

  final String ssid;
  final String bssid;
  final int rssi;
  final int frequencyMhz;
  final String capabilities;
  final bool isKnown;
}

/// Discovered local-network service via authorised mDNS or SSDP.
class LocalServiceObservation {
  const LocalServiceObservation({
    required this.protocol,
    required this.identifier,
    required this.displayName,
    required this.detail,
    required this.isKnown,
  });

  final String protocol; // 'mDNS' | 'SSDP'
  final String identifier;
  final String displayName;
  final String detail;
  final bool isKnown;
}

/// Complete output of a Wi-Fi + optional authorised local-network scan.
class WifiScanOutcome {
  const WifiScanOutcome({
    required this.connected,
    required this.accessPoints,
    required this.localServices,
    this.unavailableReason,
  });

  final ConnectedWifiSnapshot connected;
  final List<WifiApObservation> accessPoints;
  final List<LocalServiceObservation> localServices;
  final String? unavailableReason;
}

/// Scans nearby Wi-Fi APs, reads connected interface details, and performs
/// consent-gated mDNS/SSDP discovery using pure Dart/Flutter plugins.
class WifiScannerService {
  const WifiScannerService();

  Future<ConnectedWifiSnapshot> readConnectedInfo() async {
    try {
      final info = NetworkInfo();
      return ConnectedWifiSnapshot(
        ssid: await info.getWifiName(),
        bssid: await info.getWifiBSSID(),
        ipv4: await info.getWifiIP(),
        gatewayIp: await info.getWifiGatewayIP(),
        subnetMask: await info.getWifiSubmask(),
      );
    } catch (_) {
      return const ConnectedWifiSnapshot();
    }
  }

  Future<WifiScanOutcome> scanAccessPoints({
    required Set<String> knownIdentifiers,
  }) async {
    final connected = await readConnectedInfo();

    try {
      final locPerm = await Permission.locationWhenInUse.request();
      final nearbyPerm = await Permission.nearbyWifiDevices.request();
      if (!locPerm.isGranted && !nearbyPerm.isGranted) {
        return WifiScanOutcome(
          connected: connected,
          accessPoints: const [],
          localServices: const [],
          unavailableReason:
              'Wi-Fi scanning requires Location or Nearby Wi-Fi Devices permission on Android.',
        );
      }

      final canStart = await WiFiScan.instance.canStartScan(askPermissions: true);
      if (canStart != CanStartScan.yes) {
        return WifiScanOutcome(
          connected: connected,
          accessPoints: const [],
          localServices: const [],
          unavailableReason:
              'Android OS prevented Wi-Fi scan start (${canStart.name}). '
              'Ensure Wi-Fi and Location services are enabled or wait for scan throttle cooldown.',
        );
      }

      await WiFiScan.instance.startScan();
      final canRead =
          await WiFiScan.instance.canGetScannedResults(askPermissions: true);
      if (canRead != CanGetScannedResults.yes) {
        return WifiScanOutcome(
          connected: connected,
          accessPoints: const [],
          localServices: const [],
          unavailableReason:
              'Cannot read Wi-Fi scan results (${canRead.name}).',
        );
      }

      final rawResults = await WiFiScan.instance.getScannedResults();
      final aps = rawResults.map((ap) {
        final bssid = ap.bssid.trim();
        final ssid = ap.ssid.trim().isEmpty ? '<Hidden SSID>' : ap.ssid.trim();
        return WifiApObservation(
          ssid: ssid,
          bssid: bssid,
          rssi: ap.level,
          frequencyMhz: ap.frequency,
          capabilities: ap.capabilities,
          isKnown: knownIdentifiers.contains(bssid.toLowerCase()),
        );
      }).toList()
        ..sort((a, b) => b.rssi.compareTo(a.rssi));

      return WifiScanOutcome(
        connected: connected,
        accessPoints: aps,
        localServices: const [],
      );
    } catch (e) {
      return WifiScanOutcome(
        connected: connected,
        accessPoints: const [],
        localServices: const [],
        unavailableReason: 'Wi-Fi scan unavailable on this host: $e',
      );
    }
  }

  /// Performs consent-gated mDNS + SSDP local discovery on the currently
  /// connected network. Does NOT discover all hosts or perform packet sniffing.
  Future<List<LocalServiceObservation>> discoverAuthorisedLocalServices({
    required Set<String> knownIdentifiers,
  }) async {
    final results = <String, LocalServiceObservation>{};

    // 1. mDNS / DNS-SD query via multicast_dns
    MDnsClient? mdns;
    try {
      mdns = MDnsClient();
      await mdns.start();
      const queries = [
        '_services._dns-sd._udp.local',
        '_http._tcp.local',
        '_rtsp._tcp.local',
        '_googlecast._tcp.local',
      ];
      for (final q in queries) {
        await for (final PtrResourceRecord ptr in mdns
            .lookup<PtrResourceRecord>(ResourceRecordQuery.serverPointer(q))
            .timeout(const Duration(milliseconds: 900), onTimeout: (sink) {
          sink.close();
        })) {
          final id = 'mdns:${ptr.domainName.toLowerCase()}';
          results[id] = LocalServiceObservation(
            protocol: 'mDNS',
            identifier: id,
            displayName: ptr.domainName,
            detail: 'Service type: $q',
            isKnown: knownIdentifiers.contains(id),
          );
        }
      }
    } catch (_) {
      // Multicast DNS may be disabled on some networks/emulators.
    } finally {
      mdns?.stop();
    }

    // 2. SSDP / UPnP M-SEARCH over pure-Dart UDP multicast
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      const mSearch = 'M-SEARCH * HTTP/1.1\r\n'
          'HOST: 239.255.255.250:1900\r\n'
          'MAN: "ssdp:discover"\r\n'
          'MX: 1\r\n'
          'ST: ssdp:all\r\n\r\n';
      socket.send(
        utf8.encode(mSearch),
        InternetAddress('239.255.255.250'),
        1900,
      );

      final completer = Completer<void>();
      final sub = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = socket?.receive();
        if (dg == null) return;
        final text = utf8.decode(dg.data, allowMalformed: true);
        final headers = _parseSsdpHeaders(text);
        final usn = headers['usn'] ?? dg.address.address;
        final server = headers['server'] ?? headers['st'] ?? 'UPnP device';
        final id = 'ssdp:${dg.address.address}:$usn'.toLowerCase();
        results[id] = LocalServiceObservation(
          protocol: 'SSDP',
          identifier: id,
          displayName: '${dg.address.address} • $server',
          detail: headers['location'] ?? usn,
          isKnown: knownIdentifiers.contains(id),
        );
      });

      Timer(const Duration(milliseconds: 1500), () {
        if (!completer.isCompleted) completer.complete();
      });
      await completer.future;
      await sub.cancel();
    } catch (_) {
      // UDP multicast may be blocked by OS or network isolation.
    } finally {
      socket?.close();
    }

    return results.values.toList();
  }

  Map<String, String> _parseSsdpHeaders(String raw) {
    final map = <String, String>{};
    for (final line in raw.split('\n')) {
      final idx = line.indexOf(':');
      if (idx <= 0) continue;
      final k = line.substring(0, idx).trim().toLowerCase();
      final v = line.substring(idx + 1).trim();
      map[k] = v;
    }
    return map;
  }
}
