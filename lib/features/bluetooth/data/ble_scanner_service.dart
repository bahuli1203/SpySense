import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

/// Evidence-backed BLE category. Unverified devices remain [unknown].
enum BleDeviceCategory {
  audioCandidate('Audio-capable device candidate'),
  wearable('Wearable'),
  trackerLike('Tracker-like device'),
  unknown('Unknown');

  const BleDeviceCategory(this.label);

  final String label;
}

/// Snapshot of a single actively advertising BLE peripheral.
class BleObservedDevice {
  const BleObservedDevice({
    required this.deviceId,
    required this.name,
    required this.rssi,
    required this.serviceUuids,
    required this.manufacturerDataHex,
    required this.connectable,
    required this.category,
    required this.evidenceReason,
    required this.isKnown,
    this.activityHint = 'Standard Gadget',
  });

  final String deviceId;
  final String name;
  final int rssi;
  final List<String> serviceUuids;
  final Map<int, String> manufacturerDataHex;
  final bool connectable;
  final BleDeviceCategory category;
  final String evidenceReason;
  final bool isKnown;
  final String activityHint;
}

class BleScanOutcome {
  const BleScanOutcome({
    required this.devices,
    this.unavailableReason,
    this.bluetoothTurnedOff = false,
    this.needsPermissionSettings = false,
  });

  final List<BleObservedDevice> devices;
  final String? unavailableReason;
  final bool bluetoothTurnedOff;
  final bool needsPermissionSettings;
}

/// Pure-Dart Bluetooth LE evidence evaluator and `flutter_blue_plus` scanner.
class BleScannerService {
  const BleScannerService();

  static String proximityLabel(int rssi) {
    if (rssi >= -55) return 'Very Close';
    if (rssi >= -72) return 'Nearby';
    if (rssi >= -85) return 'In Room / Next Room';
    return 'Far Away';
  }

  static const Set<String> _audioServicePrefixes = {
    '110a',
    '110b',
    '1108',
    '111e',
    '184e',
    '1850',
    '1843',
    '1844',
  };

  static const Set<String> _wearableServicePrefixes = {
    '180d', // Heart Rate
    '1826', // Fitness Machine
    '1814', // Running Speed
    '1816', // Cycling Speed
    'fee0', // Common fitness wearable service
    'fee7', // Wearable / fitness band service
  };

  static const Set<String> _trackerServicePrefixes = {
    'feed', // Tile
    'fd44', // Apple Find My accessory
    'fd5a', // Samsung SmartTag
    'fe2c', // Google Fast Pair / Find My
    'feaa', // Eddystone beacon
  };

  /// Evidence-based classification from advertised UUIDs & manufacturer bytes.
  static ({BleDeviceCategory category, String reason}) classifyAdvertisement({
    required List<String> serviceUuids,
    required Map<int, List<int>> manufacturerData,
  }) {
    final normalizedUuids =
        serviceUuids.map((u) => u.toLowerCase()).toList(growable: false);

    for (final u in normalizedUuids) {
      if (_trackerServicePrefixes.any((p) => u.contains(p))) {
        return (
          category: BleDeviceCategory.trackerLike,
          reason: 'Advertised tracker/beacon service UUID ($u).',
        );
      }
    }

    // Apple FindMy offline-finding advertisement signature (company ID 0x004C, type 0x12)
    final applePayload = manufacturerData[0x004C];
    if (applePayload != null && applePayload.isNotEmpty && applePayload.first == 0x12) {
      return (
        category: BleDeviceCategory.trackerLike,
        reason: 'Apple company ID (0x004C) offline-finding payload prefix 0x12.',
      );
    }

    for (final u in normalizedUuids) {
      if (_audioServicePrefixes.any((p) => u.contains(p))) {
        return (
          category: BleDeviceCategory.audioCandidate,
          reason: 'Advertised Bluetooth audio profile UUID ($u).',
        );
      }
    }

    for (final u in normalizedUuids) {
      if (_wearableServicePrefixes.any((p) => u.contains(p))) {
        return (
          category: BleDeviceCategory.wearable,
          reason: 'Advertised health/wearable service UUID ($u).',
        );
      }
    }

    return (
      category: BleDeviceCategory.unknown,
      reason: 'No verified service UUID or manufacturer payload signature.',
    );
  }

  Future<BleScanOutcome> scan({
    required Set<String> knownIdentifiers,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      final supported = await FlutterBluePlus.isSupported;
      if (!supported) {
        return const BleScanOutcome(
          devices: [],
          unavailableReason: 'Bluetooth LE is not supported on this device.',
        );
      }

      final scanPerm = await Permission.bluetoothScan.request();
      final connectPerm = await Permission.bluetoothConnect.request();
      if (!scanPerm.isGranted || !connectPerm.isGranted) {
        // Legacy Android <=11 uses location permission for BLE scans
        final locPerm = await Permission.locationWhenInUse.request();
        if (!scanPerm.isGranted && !locPerm.isGranted) {
          return BleScanOutcome(
            devices: const [],
            needsPermissionSettings:
                scanPerm.isPermanentlyDenied || locPerm.isPermanentlyDenied,
            unavailableReason:
                'Please allow Nearby Devices / Bluetooth permission so SpySense can look for nearby Bluetooth gadgets.',
          );
        }
      }

      final adapterState = await FlutterBluePlus.adapterState
          .where((s) => s != BluetoothAdapterState.unknown)
          .first
          .timeout(
            const Duration(seconds: 3),
            onTimeout: () => BluetoothAdapterState.unknown,
          );
      if (adapterState != BluetoothAdapterState.on) {
        return BleScanOutcome(
          devices: const [],
          bluetoothTurnedOff: adapterState == BluetoothAdapterState.off,
          unavailableReason: adapterState == BluetoothAdapterState.off
              ? 'Bluetooth is turned off. Turn on Bluetooth to check nearby gadgets.'
              : 'Bluetooth is not ready yet. Make sure Bluetooth is turned on and try again.',
        );
      }

      final latestById = <String, ScanResult>{};
      final sub = FlutterBluePlus.scanResults.listen((results) {
        for (final r in results) {
          latestById[r.device.remoteId.str] = r;
        }
      });

      await FlutterBluePlus.startScan(timeout: timeout);
      await Future<void>.delayed(timeout + const Duration(milliseconds: 250));
      await FlutterBluePlus.stopScan();
      await sub.cancel();

      final observed = latestById.values.map((r) {
        final adv = r.advertisementData;
        final uuids = adv.serviceUuids.map((g) => g.str).toList();
        final mfgHex = <int, String>{};
        for (final entry in adv.manufacturerData.entries) {
          mfgHex[entry.key] = entry.value
              .map((b) => b.toRadixString(16).padLeft(2, '0'))
              .join(' ');
        }
        final classified = classifyAdvertisement(
          serviceUuids: uuids,
          manufacturerData: adv.manufacturerData,
        );
        final id = r.device.remoteId.str;
        final name = adv.advName.trim().isNotEmpty
            ? adv.advName.trim()
            : (r.device.platformName.trim().isNotEmpty
                ? r.device.platformName.trim()
                : 'Unnamed BLE Device');

        final lowerName = name.toLowerCase();
        String activityHint;
        if (classified.category == BleDeviceCategory.trackerLike) {
          activityHint = 'Location Tracker';
        } else if (lowerName.contains('cam') ||
            lowerName.contains('gopro') ||
            lowerName.contains('dji') ||
            lowerName.contains('insta360') ||
            lowerName.contains('lens') ||
            uuids.any((u) => u.toLowerCase().contains('111a'))) {
          activityHint = 'Possible Camera / Recorder Gadget';
        } else if (classified.category == BleDeviceCategory.audioCandidate) {
          activityHint = 'Audio / Mic Capable';
        } else if (classified.category == BleDeviceCategory.wearable) {
          activityHint = 'Watch / Fitness Band';
        } else {
          activityHint = 'Standard Gadget';
        }

        return BleObservedDevice(
          deviceId: id,
          name: name,
          rssi: r.rssi,
          serviceUuids: uuids,
          manufacturerDataHex: mfgHex,
          connectable: adv.connectable,
          category: classified.category,
          evidenceReason: classified.reason,
          isKnown: knownIdentifiers.contains(id.toLowerCase()),
          activityHint: activityHint,
        );
      }).toList()
        ..sort((a, b) => b.rssi.compareTo(a.rssi));

      return BleScanOutcome(devices: observed);
    } catch (e) {
      return BleScanOutcome(
        devices: const [],
        unavailableReason: 'BLE scan unavailable on this host: $e',
      );
    }
  }
}
