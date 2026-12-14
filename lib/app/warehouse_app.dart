import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/app_preferences.dart';
import '../core/app_theme.dart';
import '../features/auth/login_page.dart';

class WarehouseApp extends StatelessWidget {
  const WarehouseApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
        valueListenable: AppPreferences.themeMode,
        builder: (_, mode, __) => ValueListenableBuilder<Locale>(
          valueListenable: AppPreferences.locale,
          builder: (_, locale, __) => MaterialApp(
            title: 'Warehouse Purchasing',
            debugShowCheckedModeBanner: false,
            themeMode: mode,
            locale: locale,
            supportedLocales: const [Locale('en'), Locale('km')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: AppTheme.buildTheme(Brightness.light),
            darkTheme: AppTheme.buildTheme(Brightness.dark),
            home: const LoginPage(),
          ),
        ),
      );
}
