import 'package:bayhop/shell_page.dart';
import 'package:bayhop/theme/bayhop_theme.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    final fTheme = buildBayHopForuiTheme();
    final materialTheme = buildBayHopMaterialTheme(fTheme);

    return MaterialApp(
      title: 'BayHop',
      debugShowCheckedModeBanner: false,
      theme: materialTheme,
      localizationsDelegates: FLocalizations.localizationsDelegates,
      supportedLocales: FLocalizations.supportedLocales,
      builder: (context, child) => FTheme(
        data: fTheme,
        child: FToaster(
          child: FTooltipGroup(
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: 0.85,
              maxScaleFactor: 1.2,
              child: child!,
            ),
          ),
        ),
      ),
      home: const BayHopShellPage(),
    );
  }
}
