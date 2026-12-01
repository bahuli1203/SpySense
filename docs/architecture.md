# SpySense Architecture Notes

## Design Principles

1. **100% On-Device**: Zero cloud APIs, zero remote analytics, local SQLite/Drift storage.
2. **Pure Flutter & Dart**: Only maintained Flutter plugins and Dart packages; no custom Kotlin/Java or platform channels.
3. **Honesty & Calibration**: Never fabricate scan results, never estimate exact distance from RSSI alone, and display uncalibrated confidence until experimentally validated.
4. **Modularity**: Feature-first folders under `lib/features/` with shared primitives in `lib/core/` and `lib/shared/`.
