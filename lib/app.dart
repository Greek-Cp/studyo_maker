import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'editor/home_page.dart';
import 'state/theme_state.dart';

class StudyoMakerApp extends ConsumerWidget {
  const StudyoMakerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeProvider);
    final theme = mode == AppThemeMode.carbon
        ? buildCarbonTheme()
        : buildLightTheme();
    return MaterialApp(
      title: 'Studyo Maker',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: const HomePage(),
    );
  }
}
