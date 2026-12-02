import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:spy_sense/app/router/app_router.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/constants/app_constants.dart';

/// Root SpySense Flutter application configured with Material 3 and GoRouter.
class SpySenseApp extends ConsumerWidget {
  const SpySenseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: SpySenseTheme.light(),
      routerConfig: router,
    );
  }
}
