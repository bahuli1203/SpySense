# SpySense – Smart Privacy Scanner

> **Detect the Unseen. Protect Your Privacy.**

SpySense is a pure Flutter + Dart Android application designed as a guided, privacy-preserving on-device inspection aid. All sensor checks, ML inference (`best_model.joblib` exported losslessly to `assets/ml/best_model.json`), local SQLite/Drift storage, PDF reporting, and research exports remain strictly on-device with no cloud backend or remote analytics.

## Disclaimer

> SpySense is a guided privacy inspection aid, not a certified detector. It may miss offline, passive or well-concealed devices.

## Implemented Modules

- **Onboarding & Capabilities (`Phase 1`)**: Animated Splash Screen, 5-slide interactive methodology & limits onboarding, runtime permission requests only when needed, and live hardware/sensor/ML capability diagnostics (`CapabilityService`).
- **Optical Inspection + ML (`Phase 2`, `ML Stages 1–6`)**: Live camera preview, torch ON/OFF control, multi-frame flash-delta capture, pure-Dart image quality check & 8-feature extraction (`OpticalFeatureExtractor`), and lossless pure-Dart 300-tree `RandomForestClassifier` + `SimpleImputer` inference from `best_model.joblib` (`ReflectionClassifier`).
- **Wi-Fi Scanner & Authorised Discovery (`Phase 3`)**: Nearby AP scanning (`wifi_scan`), connected network info (`network_info_plus`), baseline comparison, and consent-gated mDNS (`multicast_dns`) + UDP SSDP discovery.
- **Bluetooth LE Scanner (`Phase 4`)**: Advertising BLE discovery (`flutter_blue_plus`) with evidence-backed tagging (`Audio-capable`, `Wearable`, `Tracker-like`, `Unknown`) and RSSI distance disclaimers.
- **Room Sweep (`Phase 5`)**: Motion-tracked 12-sector viewing sphere (`sensors_plus`) with coverage progress and manual candidate markers.
- **Evidence Fusion (`Phase 6`)**: `ObservationNormalizer`, `EvidenceAssociator`, `EvidenceEvaluator`, `UncertaintyEstimator`, and `DetectionCandidateManager` with uncalibrated attention tiers (`Low`, `Medium`, `High`) and deduplication.
- **Database, Reports & Research Mode (`Phase 7`)**: Local Drift SQLite database across 8 domain tables, PDF generation/preview/share/delete (`pdf`, `printing`, `share_plus`), Known Devices baselines, Research Mode trial logging with `fl_chart` and CSV/JSON export, and one-tap Delete All Local Data.

## Verification

```powershell
flutter analyze
flutter test
flutter build apk --debug
```
