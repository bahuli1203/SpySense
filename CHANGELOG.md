# Changelog

All notable changes to **SpySense – Smart Privacy Scanner** are documented in this file.

## [1.0.0+1] - Complete Application & ML Integration (Phases 1–8 / ML Stages 1–7)

### Added
- Inspected `best_model.joblib` (`SimpleImputer(strategy=median)` + 300-tree `RandomForestClassifier`, 8 numerical features, 5 classes: `camera_lens`, `glass_bead`, `led`, `metal`, `mirror`) and exported losslessly to `assets/ml/best_model.json` ([docs/ml_model_report.md](docs/ml_model_report.md)).
- Implemented pure-Dart `ReflectionClassifier` verified within `1e-12` against 40 golden `best_model.joblib` cases.
- Added local Drift SQLite database (`SpySenseDatabase`) with `ScanSession`, `OpticalObservation`, `DeviceObservation`, `DetectionCandidate`, `LocationProfile`, `KnownDevice`, `ExperimentLabel`, and `CalibrationRecord`.
- Implemented Onboarding, live `CapabilityScreen`, `OpticalScreen` + `OpticalFeatureExtractor`, `WifiScreen` + consent-gated mDNS/SSDP discovery, `BleScreen`, `RoomSweepScreen`, `InspectionSessionScreen` + `EvidenceFusionEngine`, `KnownDevicesScreen`, `ReportsScreen` + `PdfReportService`, `ResearchScreen` (CSV/JSON export + `fl_chart`), and `SettingsScreen`.
- Added unit, ML golden validation, CV, database/PDF, fusion, widget, and integration tests.

## [0.1.0+1] - Phase 0: Environment Setup & Initial App Shell

### Added
- Created `spy_sense` Flutter project (`com.spysense.privacy`), dark Material 3 theme, animated `SplashScreen`, and `DashboardScreen`.
