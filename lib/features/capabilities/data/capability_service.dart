import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:wifi_scan/wifi_scan.dart';

enum CapabilityState {
  available,
  permissionRequired,
  unavailable,
  needsRuntimeInit,
}

/// Verified status of an individual hardware, sensor, or OS capability.
class CapabilityItem {
  const CapabilityItem({
    required this.id,
    required this.title,
    required this.state,
    required this.detail,
    this.permission,
  });

  final String id;
  final String title;
  final CapabilityState state;
  final String detail;
  final Permission? permission;
}

/// Snapshot of all device capabilities checked via live Flutter plugins.
class CapabilityReport {
  const CapabilityReport({
    required this.checkedAt,
    required this.items,
  });

  final DateTime checkedAt;
  final List<CapabilityItem> items;

  int get availableCount => items
      .where((i) =>
          i.state == CapabilityState.available ||
          i.state == CapabilityState.needsRuntimeInit)
      .length;
}

/// Probes real hardware, sensor, and permission states without assuming support.
class CapabilityService {
  const CapabilityService();

  Future<CapabilityReport> checkAll() async {
    final items = <CapabilityItem>[
      await _checkCamera(),
      await _checkFlashlight(),
      await _checkWifi(),
      await _checkBluetooth(),
      await _checkSensor(
        id: 'accelerometer',
        title: 'Accelerometer',
        streamProvider: () => accelerometerEventStream(),
      ),
      await _checkSensor(
        id: 'gyroscope',
        title: 'Gyroscope',
        streamProvider: () => gyroscopeEventStream(),
      ),
      await _checkSensor(
        id: 'magnetometer',
        title: 'Magnetometer',
        streamProvider: () => magnetometerEventStream(),
      ),
    ];

    return CapabilityReport(
      checkedAt: DateTime.now(),
      items: items,
    );
  }

  Future<CapabilityItem> _checkCamera() async {
    try {
      final perm = await Permission.camera.status;
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        return const CapabilityItem(
          id: 'camera',
          title: 'Camera Hardware',
          state: CapabilityState.unavailable,
          detail: 'No camera sensors reported by Flutter camera plugin.',
          permission: Permission.camera,
        );
      }
      if (!perm.isGranted) {
        return CapabilityItem(
          id: 'camera',
          title: 'Camera Hardware',
          state: CapabilityState.permissionRequired,
          detail:
              '${cameras.length} camera(s) found; camera permission is ${perm.name}.',
          permission: Permission.camera,
        );
      }
      return CapabilityItem(
        id: 'camera',
        title: 'Camera Hardware',
        state: CapabilityState.available,
        detail: '${cameras.length} camera(s) accessible and permitted.',
        permission: Permission.camera,
      );
    } catch (e) {
      return CapabilityItem(
        id: 'camera',
        title: 'Camera Hardware',
        state: CapabilityState.unavailable,
        detail: 'Camera check unavailable on this host: $e',
        permission: Permission.camera,
      );
    }
  }

  Future<CapabilityItem> _checkFlashlight() async {
    try {
      final cameras = await availableCameras();
      final hasBack =
          cameras.any((c) => c.lensDirection == CameraLensDirection.back);
      if (!hasBack) {
        return const CapabilityItem(
          id: 'flashlight',
          title: 'Flashlight / Torch',
          state: CapabilityState.unavailable,
          detail: 'No rear camera detected to drive torch mode.',
        );
      }
      return const CapabilityItem(
        id: 'flashlight',
        title: 'Flashlight / Torch',
        state: CapabilityState.needsRuntimeInit,
        detail:
            'Rear camera present; Flutter camera plugin verifies FlashMode.torch '
            'support only after opening the camera stream.',
      );
    } catch (e) {
      return CapabilityItem(
        id: 'flashlight',
        title: 'Flashlight / Torch',
        state: CapabilityState.unavailable,
        detail: 'Torch capability could not be probed: $e',
      );
    }
  }

  Future<CapabilityItem> _checkWifi() async {
    try {
      final locationStatus = await Permission.locationWhenInUse.status;
      final nearbyStatus = await Permission.nearbyWifiDevices.status;
      final canStart = await WiFiScan.instance.canStartScan(askPermissions: false);
      final canRead =
          await WiFiScan.instance.canGetScannedResults(askPermissions: false);

      if (canStart == CanStartScan.yes && canRead == CanGetScannedResults.yes) {
        return const CapabilityItem(
          id: 'wifi',
          title: 'Wi-Fi Scanning',
          state: CapabilityState.available,
          detail: 'Wi-Fi scan and result reading permitted by OS.',
          permission: Permission.locationWhenInUse,
        );
      }

      if (!locationStatus.isGranted && !nearbyStatus.isGranted) {
        return CapabilityItem(
          id: 'wifi',
          title: 'Wi-Fi Scanning',
          state: CapabilityState.permissionRequired,
          detail:
              'Location (${locationStatus.name}) / Nearby Wi-Fi (${nearbyStatus.name}) '
              'permission required by Android for Wi-Fi scan results.',
          permission: Permission.locationWhenInUse,
        );
      }

      return CapabilityItem(
        id: 'wifi',
        title: 'Wi-Fi Scanning',
        state: CapabilityState.unavailable,
        detail:
            'OS scan status: start=${canStart.name}, read=${canRead.name}. '
            'Enable Wi-Fi & Location services or wait for Android scan throttle.',
        permission: Permission.locationWhenInUse,
      );
    } catch (e) {
      return CapabilityItem(
        id: 'wifi',
        title: 'Wi-Fi Scanning',
        state: CapabilityState.unavailable,
        detail: 'Wi-Fi scan plugin unavailable on this host: $e',
        permission: Permission.locationWhenInUse,
      );
    }
  }

  Future<CapabilityItem> _checkBluetooth() async {
    try {
      final supported = await FlutterBluePlus.isSupported;
      if (!supported) {
        return const CapabilityItem(
          id: 'bluetooth',
          title: 'Bluetooth LE',
          state: CapabilityState.unavailable,
          detail: 'Device does not report Bluetooth LE hardware support.',
        );
      }
      final scanPerm = await Permission.bluetoothScan.status;
      final connectPerm = await Permission.bluetoothConnect.status;
      if (!scanPerm.isGranted) {
        return CapabilityItem(
          id: 'bluetooth',
          title: 'Bluetooth LE',
          state: CapabilityState.permissionRequired,
          detail:
              'BLE supported; BLUETOOTH_SCAN is ${scanPerm.name}, '
              'BLUETOOTH_CONNECT is ${connectPerm.name}.',
          permission: Permission.bluetoothScan,
        );
      }
      final adapterState = await FlutterBluePlus.adapterState
          .first
          .timeout(const Duration(seconds: 2), onTimeout: () => BluetoothAdapterState.unknown);
      if (adapterState != BluetoothAdapterState.on) {
        return CapabilityItem(
          id: 'bluetooth',
          title: 'Bluetooth LE',
          state: CapabilityState.unavailable,
          detail: 'BLE adapter state is ${adapterState.name}. Turn Bluetooth ON to scan.',
          permission: Permission.bluetoothScan,
        );
      }
      return const CapabilityItem(
        id: 'bluetooth',
        title: 'Bluetooth LE',
        state: CapabilityState.available,
        detail: 'BLE hardware supported, adapter ON, and scan permission granted.',
        permission: Permission.bluetoothScan,
      );
    } catch (e) {
      return CapabilityItem(
        id: 'bluetooth',
        title: 'Bluetooth LE',
        state: CapabilityState.unavailable,
        detail: 'BLE capability check unavailable on this host: $e',
        permission: Permission.bluetoothScan,
      );
    }
  }

  Future<CapabilityItem> _checkSensor({
    required String id,
    required String title,
    required Stream<dynamic> Function() streamProvider,
  }) async {
    try {
      await streamProvider().first.timeout(const Duration(milliseconds: 450));
      return CapabilityItem(
        id: id,
        title: title,
        state: CapabilityState.available,
        detail: 'Sensor event stream active on device.',
      );
    } catch (_) {
      return CapabilityItem(
        id: id,
        title: title,
        state: CapabilityState.unavailable,
        detail: 'No sensor events received within 450ms (unavailable or absent).',
      );
    }
  }
}
