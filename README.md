# SpySense – Smart Privacy Scanner

> **Detect the Unseen. Protect Your Privacy.**

<p>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-Pure%20Dart-02569B?style=flat-square" alt="Flutter" height="20" /></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/Dart-%5E3.8.1-0175C2?style=flat-square" alt="Dart SDK" height="20" /></a>
  <a href="https://www.android.com"><img src="https://img.shields.io/badge/Platform-Android-3DDC84?style=flat-square" alt="Platform: Android" height="20" /></a>
  <a href="#-privacy--architecture-principles"><img src="https://img.shields.io/badge/Privacy-100%25%20On--Device-2EA043?style=flat-square" alt="Privacy: 100% On-Device" height="20" /></a>
</p>

**SpySense** is a pure Flutter and Dart Android application designed as a guided, privacy-preserving, on-device inspection aid. All sensor checks, machine learning inference, local SQLite storage, PDF report generation, and research exports execute strictly on-device with **zero cloud APIs** and **zero remote analytics**.

---

## Disclaimer

> [!IMPORTANT]
> **SpySense is a guided privacy inspection aid, not a certified detector.**
> It may miss offline, passive, or well-concealed devices. Optical classifications are **uncalibrated ensemble scores** rather than calibrated probabilities, and RSSI values alone are never used to claim exact physical distances. Every flagged candidate requires manual physical verification.

---

## System & Inspection Flowchart

```mermaid
flowchart TD
    A([App Launch: SplashScreen]) --> B[OnboardingScreen<br/>5-Slide Methodology & Limits]
    B --> C[CapabilityScreen<br/>Live Hardware, Sensor & ML Diagnostics]
    C --> D[DashboardScreen<br/>Inspection Hub]

    D --> E[Optical Inspection<br/>Camera + Torch Flash-Delta]
    D --> F[Wi-Fi & Discovery<br/>AP Scan + Consent-Gated mDNS / SSDP]
    D --> G[Bluetooth LE Scanner<br/>Advertising & Evidence Tagging]
    D --> H[Guided Room Sweep<br/>12-Sector Viewing Sphere]

    subgraph ML["On-Device ML Pipeline (Pure Dart)"]
        E1[Multi-Frame Capture & Quality Check] --> E2[OpticalFeatureExtractor<br/>8 Numerical Features]
        E2 --> E3[ReflectionClassifier<br/>SimpleImputer + 300-Tree RandomForest]
    end

    E --> E1
    E3 --> I

    subgraph Fusion["Evidence Fusion Engine"]
        I[ObservationNormalizer] --> J[EvidenceAssociator]
        J --> K[EvidenceEvaluator]
        K --> L[UncertaintyEstimator]
        L --> M[DetectionCandidateManager<br/>Deduplication & Attention Tiers: Low / Medium / High]
    end

    F --> I
    G --> I
    H --> I

    M --> N[(SpySenseDatabase<br/>Local Drift SQLite · 8 Tables)]

    N --> O[KnownDevicesScreen<br/>Baseline Management]
    N --> P[ReportsScreen & PdfReportService<br/>PDF Preview / Share / Delete]
    N --> Q[ResearchScreen<br/>fl_chart + CSV / JSON Export]
    N --> R[SettingsScreen<br/>One-Tap Delete All Local Data]
```

---

## Implemented Modules

| Module | Key Components | Capabilities |
|---|---|---|
| **Onboarding & Capabilities** | `SplashScreen`, `OnboardingScreen`, `CapabilityScreen`, `CapabilityService` | Animated splash, 5-slide methodology & limitations walkthrough, just-in-time runtime permissions, and live hardware/sensor/ML diagnostics. |
| **Optical Inspection + ML** | `OpticalScreen`, `OpticalFeatureExtractor`, `ReflectionClassifier` | Live camera preview, torch ON/OFF control, multi-frame flash-delta capture, pure-Dart image quality check, 8-feature extraction, and lossless 300-tree `RandomForestClassifier` inference. |
| **Wi-Fi & Authorised Discovery** | `WifiScreen`, `WifiScannerService` | Nearby AP scanning (`wifi_scan`), connected network info (`network_info_plus`), baseline comparison, and consent-gated mDNS (`multicast_dns`) + UDP SSDP discovery. |
| **Bluetooth LE Scanner** | `BleScreen`, `BleScannerService` | Advertising BLE discovery (`flutter_blue_plus`) with evidence-backed tagging (`Audio-capable`, `Wearable`, `Tracker-like`, `Unknown`) and explicit RSSI distance disclaimers. |
| **Guided Room Sweep** | `RoomSweepScreen`, `RoomSweepService` | Motion-tracked 12-sector viewing sphere (`sensors_plus`) with coverage progress tracking and manual candidate markers. |
| **Evidence Fusion** | `InspectionSessionScreen`, `EvidenceFusionEngine` | `ObservationNormalizer`, `EvidenceAssociator`, `EvidenceEvaluator`, `UncertaintyEstimator`, and `DetectionCandidateManager` producing deduplicated candidates with uncalibrated attention tiers (`Low`, `Medium`, `High`). |
| **Database, Reports & Research** | `SpySenseDatabase`, `PdfReportService`, `ReportsScreen`, `KnownDevicesScreen`, `ResearchScreen`, `SettingsScreen` | Local Drift SQLite across 8 domain tables (`ScanSession`, `OpticalObservation`, `DeviceObservation`, `DetectionCandidate`, `LocationProfile`, `KnownDevice`, `ExperimentLabel`, `CalibrationRecord`), PDF generation/preview/share/delete, Known Devices baselines, Research Mode with `fl_chart` and CSV/JSON export, and one-tap **Delete All Local Data**. |

---

## On-Device ML Pipeline

SpySense bundles a lossless pure-Dart export of the trained `scikit-learn` pipeline (`best_model.joblib` -> `assets/ml/best_model.json`) with zero Kotlin/Java MethodChannels or native C++ runtimes:

- **Pipeline**: `SimpleImputer(strategy='median')` + 300-tree `RandomForestClassifier` (47,030 total tree nodes).
- **8 Input Features**: `brightness_diff`, `glint_area`, `glint_circularity`, `glint_aspect_ratio`, `glint_intensity`, `persistence`, `angle_consistency`, `motion_magnitude`.
- **5 Output Classes**: `camera_lens`, `glass_bead`, `led`, `metal`, `mirror`.
- **Verification**: Verified against `best_model.joblib` across **40/40** golden cases and **1,000/1,000** rows of `spysense_synthetic_optical_dataset (1).csv`, matching every predicted class (`0` mismatches) and every probability within `1e-12`. *(Note: synthetic dataset metrics do not replace physical phone-capture validation; see [docs/ml_model_report.md](docs/ml_model_report.md) for details.)*

---

## Privacy & Architecture Principles

1. **100% On-Device**: No cloud endpoints, no telemetry, and no external data transmission.
2. **Pure Flutter & Dart**: Built exclusively with maintained Flutter plugins and Dart packages—no custom native platform channels.
3. **Honest & Uncalibrated Reporting**: Never fabricates scan results, never infers exact physical distances from RSSI, and clearly labels ML outputs as uncalibrated attention signals.
4. **User Data Control**: Full local inspection history, Known Devices baseline management, and one-tap **Delete All Local Data**.

---

## Tech Stack

| Category | Packages |
|---|---|
| **Framework & State** | `flutter`, `flutter_riverpod`, `go_router` |
| **Permissions & Device** | `permission_handler`, `device_info_plus`, `package_info_plus` |
| **Optical & Image** | `camera`, `image` |
| **Wireless & Sensors** | `wifi_scan`, `network_info_plus`, `multicast_dns`, `flutter_blue_plus`, `sensors_plus` |
| **Local Storage** | `drift`, `drift_flutter`, `path_provider`, `path` |
| **Reporting & Charts** | `pdf`, `printing`, `share_plus`, `fl_chart`, `uuid` |

---

## Project Structure

```text
SpySense/
├── assets/
│   └── ml/
│       └── best_model.json              # Lossless pure-Dart ML model asset
├── docs/
│   ├── architecture.md                  # Core design principles
│   └── ml_model_report.md               # Model inspection & validation report
├── integration_test/
│   └── app_test.dart                    # End-to-end integration tests
├── lib/
│   ├── app/
│   │   ├── router/app_router.dart       # GoRouter route definitions
│   │   ├── theme/spy_sense_theme.dart   # Dark Material 3 theme
│   │   └── app.dart
│   ├── core/
│   │   ├── constants/                   # App constants
│   │   ├── database/                    # Drift SQLite database (8 tables)
│   │   ├── device/                      # Device metadata service
│   │   ├── ml/                          # ReflectionClassifier & model types
│   │   ├── models/                      # Shared domain models
│   │   └── providers/                   # Riverpod providers
│   ├── features/
│   │   ├── bluetooth/                   # BLE scanner & categorization
│   │   ├── capabilities/                # Hardware/sensor/ML capability checks
│   │   ├── dashboard/                   # Main inspection hub
│   │   ├── fusion/                      # Multi-modal evidence fusion engine
│   │   ├── known_devices/               # Baseline device management
│   │   ├── onboarding/                  # Splash & 5-slide onboarding
│   │   ├── optical/                     # Camera flash-delta & feature extraction
│   │   ├── reports/                     # PDF report generation & sharing
│   │   ├── research/                    # Trial logging, charts & CSV/JSON export
│   │   ├── room_sweep/                  # 12-sector viewing sphere sweep
│   │   ├── settings/                    # Preferences & Delete All Local Data
│   │   └── wifi/                        # Wi-Fi scan & consent-gated mDNS/SSDP
│   ├── shared/
│   │   └── widgets/                     # Reusable UI components
│   └── main.dart
└── test/
    ├── database/                        # Drift database tests
    ├── fixtures/                        # Golden ML & synthetic eval fixtures
    ├── fusion/                          # Fusion engine & module tests
    ├── ml/                              # ReflectionClassifier & dataset tests
    ├── optical/                         # Optical feature extractor tests
    └── widget_test.dart
```

---

## Getting Started & Verification

### Prerequisites
- **Flutter SDK** (with Dart SDK `^3.8.1`)
- **Android SDK** & physical Android device (recommended for camera, torch, Wi-Fi, BLE, and motion sensors)

### Setup & Run

```powershell
# 1. Install dependencies
flutter pub get

# 2. Run static analysis
flutter analyze

# 3. Run unit, ML golden, database, fusion, and widget tests
flutter test

# 4. Build debug APK
flutter build apk --debug
```

---

## Documentation

- [Architecture Notes](docs/architecture.md)
- [ML Model Inspection & Validation Report](docs/ml_model_report.md)
- [Changelog](CHANGELOG.md)
- [Development Tasks](TASKS.md)
