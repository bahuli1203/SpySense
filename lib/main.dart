import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:spy_sense/app/app.dart';

/// Entry point for SpySense – Smart Privacy Scanner.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const ProviderScope(
      child: SpySenseApp(),
    ),
  );
}
