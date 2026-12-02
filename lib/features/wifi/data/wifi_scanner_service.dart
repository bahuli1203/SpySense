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
    this.needsLocationService = false,
    this.needsPermissionSettings = false,
  });

  final ConnectedWifiSnapshot connected;
  final List<WifiApObservation> accessPoints;
  final List<LocalServiceObservation> localServices;
  final String? unavailableReason;
  final bool needsLocationService;
  final bool needsPermissionSettings;
}

/// Scans nearby Wi-Fi APs, reads connected interface details, and performs
/// consent-gated mDNS/SSDP discovery using pure Dart/Flutter plugins.
class WifiScannerService {
  const WifiScannerService();

  static String signalStrengthLabel(int rssi) {
    if (rssi >= -55) return 'Very Strong';
    if (rssi >= -70) return 'Good';
    if (rssi >= -82) return 'Fair';
    return 'Weak';
  }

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
    try {
      final locPerm = await Permission.locationWhenInUse.request();
      final nearbyPerm = await Permission.nearbyWifiDevices.request();
      final connected = await readConnectedInfo();

      if (!locPerm.isGranted && !nearbyPerm.isGranted) {
        return WifiScanOutcome(
          connected: connected,
          accessPoints: const [],
          localServices: const [],
          needsPermissionSettings:
              locPerm.isPermanentlyDenied || nearbyPerm.isPermanentlyDenied,
          unavailableReason:
              'Please allow Location or Nearby Wi-Fi access so SpySense can check Wi-Fi networks around you.',
        );
      }

      final locService = await Permission.locationWhenInUse.serviceStatus;
      if (locService == ServiceStatus.disabled) {
        return WifiScanOutcome(
          connected: connected,
          accessPoints: const [],
          localServices: const [],
          needsLocationService: true,
          unavailableReason:
              'Please turn on your phone\'s Location toggle in Quick Settings — Android requires it to scan nearby Wi-Fi.',
        );
      }

      final canStart = await WiFiScan.instance.canStartScan(askPermissions: true);
      if (canStart == CanStartScan.yes) {
        try {
          await WiFiScan.instance.startScan();
        } catch (_) {
          // Fall through to read cached OS scan results if throttled.
        }
      }

      final canRead =
          await WiFiScan.instance.canGetScannedResults(askPermissions: true);
      if (canRead != CanGetScannedResults.yes) {
        return WifiScanOutcome(
          connected: connected,
          accessPoints: const [],
          localServices: const [],
          needsLocationService: canStart == CanStartScan.noLocationServiceDisabled,
          unavailableReason:
              'Could not read nearby Wi-Fi networks right now. Make sure Wi-Fi and Location are turned on, then try again.',
        );
      }

      final rawResults = await WiFiScan.instance.getScannedResults();
      final aps = rawResults.map((ap) {
        final bssid = ap.bssid.trim();
        final ssid = ap.ssid.trim().isEmpty ? 'Hidden Network' : ap.ssid.trim();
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
      return const WifiScanOutcome(
        connected: ConnectedWifiSnapshot(),
        accessPoints: [],
        localServices: [],
        unavailableReason:
            'Could not check nearby Wi-Fi networks right now. Please make sure Wi-Fi and Location are turned on.',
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
