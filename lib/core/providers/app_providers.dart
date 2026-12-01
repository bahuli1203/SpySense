import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/device/device_metadata_service.dart';
import 'package:spy_sense/core/ml/reflection_classifier.dart';

/// Local Drift SQLite database singleton.
final databaseProvider = Provider<SpySenseDatabase>((ref) {
  final db = SpySenseDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Emits an event whenever the local database mutates.
final databaseChangesProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  var tick = 0;
  final controller = StreamController<int>();
  controller.add(tick);
  final sub = db.changes.listen((_) {
    tick++;
    if (!controller.isClosed) {
      controller.add(tick);
    }
  });
  ref.onDispose(() async {
    await sub.cancel();
    await controller.close();
  });
  return controller.stream;
});

/// Host device model, Android release, and app version metadata.
final deviceMetadataProvider = FutureProvider<DeviceMetadata>((ref) {
  return const DeviceMetadataService().load();
});

/// Pure-Dart ML reflection classifier loaded from `assets/ml/best_model.json`.
/// Returns null if loading fails so other modules remain unaffected.
final reflectionClassifierProvider =
    FutureProvider<ReflectionClassifier?>((ref) async {
  try {
    return await ReflectionClassifier.loadFromAsset();
  } catch (_) {
    return null;
  }
});

/// All locally stored scan sessions ordered newest first.
final scanSessionsProvider = FutureProvider<List<ScanSessionRecord>>((ref) {
  ref.watch(databaseChangesProvider);
  return ref.watch(databaseProvider).getScanSessions();
});

/// All locally stored location profiles.
final locationProfilesProvider =
    FutureProvider<List<LocationProfileRecord>>((ref) {
  ref.watch(databaseChangesProvider);
  return ref.watch(databaseProvider).getLocationProfiles();
});

/// Currently selected location profile ID for baseline comparisons.
final activeProfileIdProvider = FutureProvider<String?>((ref) {
  ref.watch(databaseChangesProvider);
  return ref.watch(databaseProvider).getSetting('active_profile_id');
});

/// Authorised local-network discovery consent flag.
final networkDiscoveryConsentProvider = FutureProvider<bool>((ref) async {
  ref.watch(databaseChangesProvider);
  final raw = await ref
      .watch(databaseProvider)
      .getSetting('authorised_network_consent');
  return raw == 'true';
});
