import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/db/connection.dart';
import 'data/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final db = await openAppDatabase();
    runApp(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const SalesUpApp(),
    ));
  } catch (e) {
    runApp(StartupErrorApp(error: e));
  }
}
