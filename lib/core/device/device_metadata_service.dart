import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:spy_sense/core/constants/app_constants.dart';

/// Immutable snapshot of host phone and app version metadata.
class DeviceMetadata {
  const DeviceMetadata({
    required this.phoneModel,
    required this.androidVersion,
    required this.appVersion,
  });

  final String phoneModel;
  final String androidVersion;
  final String appVersion;
}

/// Reads real device and package metadata using Flutter plugins with safe
/// fallbacks in headless unit tests.
class DeviceMetadataService {
  const DeviceMetadataService();

  Future<DeviceMetadata> load() async {
    var phoneModel = 'Unknown Device';
    var androidVersion = Platform.operatingSystemVersion;
    var appVersion = AppConstants.appVersion;

    try {
      final packageInfo = await PackageInfo.fromPlatform();
      if (packageInfo.version.isNotEmpty) {
        appVersion = '${packageInfo.version}+${packageInfo.buildNumber}';
      }
    } catch (_) {
      // Headless unit test environments may not register PackageInfo channels.
    }

    try {
      if (!kIsWeb && Platform.isAndroid) {
        final info = await DeviceInfoPlugin().androidInfo;
        final brand = info.manufacturer.trim();
        final model = info.model.trim();
        phoneModel = brand.isNotEmpty && !model.toLowerCase().startsWith(brand.toLowerCase())
            ? '$brand $model'
            : model;
        androidVersion = 'Android ${info.version.release} (SDK ${info.version.sdkInt})';
      } else {
        phoneModel = '${Platform.operatingSystem} host';
      }
    } catch (_) {
      // Keep safe OS fallback when plugin channel is unavailable.
    }

    return DeviceMetadata(
      phoneModel: phoneModel,
      androidVersion: androidVersion,
      appVersion: appVersion,
    );
  }
}
