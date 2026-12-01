# SpySense ML Model Inspection & Validation Report

## 1. Source Model Metadata

- **Provided File**: `best_model.joblib` (5,020,778 bytes)
- **Framework**: `scikit-learn` `Pipeline` (saved with `scikit-learn 1.6.1`, inspected under Python `3.12.10` with `joblib 1.5.3` / `scikit-learn 1.9.0`)
- **Pipeline Steps**:
  1. `imputer`: `sklearn.impute.SimpleImputer(strategy='median')`
  2. `model`: `sklearn.ensemble.RandomForestClassifier(n_estimators=300, max_depth=30, min_samples_leaf=4, min_samples_split=5, class_weight='balanced', criterion='gini', max_features='sqrt', random_state=42)`
- **Total Tree Nodes**: 47,030 across 300 `DecisionTreeClassifier` estimators (137–179 nodes per tree; actual depths 9–16).
- **Scaling / Normalization**: None present in the pipeline.

## 2. Exact Input Feature Schema

The classifier expects 8 numerical floating-point features in this exact order (`shape = (n, 8)`):

| Index | Feature Name | Imputer Median | Synthetic Dataset Range |
|---:|---|---:|---:|
| 0 | `brightness_diff` | `92.01395` | `0.0000` – `255.0000` |
| 1 | `glint_area` | `23.36305` | `1.0000` – `249.5263` |
| 2 | `glint_circularity` | `0.68515` | `0.0000` – `1.0000` |
| 3 | `glint_aspect_ratio` | `1.10605` | `0.1000` – `4.0349` (`width / height`) |
| 4 | `glint_intensity` | `227.72385` | `107.7702` – `255.0000` |
| 5 | `persistence` | `0.57875` | `0.0000` – `1.0000` |
| 6 | `angle_consistency` | `0.45155` | `0.0000` – `1.0000` |
| 7 | `motion_magnitude` | `0.21895` | `0.0000` – `0.9619` |

## 3. Output Classes & Probabilities

- **Exact `classes_` array (5 classes)**: `['camera_lens', 'glass_bead', 'led', 'metal', 'mirror']`
- **Probabilities**: `predict_proba` returns mean leaf proportions across the 300 trees. Because no separate probability calibration step is included, SpySense presents these as **uncalibrated ensemble scores**.

## 4. Flutter-Only Conversion & Equivalence

- **Bundled Asset**: `assets/ml/best_model.json` (2,103,248 bytes) — lossless export of `imputer.statistics_` and all 300 tree arrays.
- **Pure-Dart Runtime**: `lib/core/ml/reflection_classifier.dart` runs 100% offline in Dart with zero Kotlin, Java, MethodChannels, or native C++ runtimes.
- **Equivalence Check**: Verified against `best_model.joblib` across **40/40** synthetic/NaN golden cases (`test/ml/reflection_classifier_test.dart`) AND all **1,000/1,000** rows of `spysense_synthetic_optical_dataset (1).csv` (`test/ml/synthetic_dataset_validation_test.dart`), matching every predicted class (`0` mismatches) and every probability within `1e-12`.

## 5. Evaluation on `spysense_synthetic_optical_dataset (1).csv`

- **Dataset Overview**: 1,000 rows, 0 missing values, balanced 200 samples per class across 10 sessions and 250 objects.
- **Important Caveat**: This is a **synthetic** dataset whose medians closely match the model's `SimpleImputer` medians (meaning part or all of it was likely used in model development). These metrics do **not** represent real-world camera performance until validated on physical phone captures.
- **Overall Accuracy**: **91.80%** (`918 / 1000`), Macro F1 = **0.9178**.

| Class | Precision | Recall | F1-Score | Support |
|---|---:|---:|---:|---:|
| `camera_lens` | 0.9036 | 0.8900 | 0.8967 | 200 |
| `glass_bead` | 0.8878 | 0.9100 | 0.8988 | 200 |
| `led` | 0.9610 | 0.9850 | 0.9728 | 200 |
| `metal` | 0.9219 | 0.8850 | 0.9031 | 200 |
| `mirror` | 0.9154 | 0.9200 | 0.9177 | 200 |

- **Binary `camera_lens` Check**: `TP=178`, `FP=19`, `FN=22`, `TN=781`, Brier score (`camera_lens`) = `0.0491`.
- **Main Confusion Pairs**: `camera_lens` ↔ `glass_bead` (16 `camera_lens` predicted as `glass_bead`, 15 `glass_bead` predicted as `camera_lens`) and `metal` ↔ `mirror` (17 `metal` predicted as `mirror`, 13 `mirror` predicted as `metal`). This reinforces SpySense's rule that optical classifications require manual physical verification.
