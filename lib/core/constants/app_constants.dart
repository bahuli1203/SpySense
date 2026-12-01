/// Core application-wide constants and immutable copy for SpySense.
class AppConstants {
  AppConstants._();

  static const String appName = 'SpySense';
  static const String appFullName = 'SpySense – Smart Privacy Scanner';
  static const String tagline = 'Detect the Unseen. Protect Your Privacy.';
  static const String packageId = 'com.spysense.privacy';
  static const String appVersion = '0.1.0+1';

  static const String privacyDisclaimer =
      'SpySense is a guided privacy inspection aid, not a certified detector. '
      'It may miss offline, passive or well-concealed devices.';

  static const String localOnlyNotice =
      'All inspection data remains strictly on-device. No cloud backend or remote telemetry.';
}
