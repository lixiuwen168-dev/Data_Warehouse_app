import 'package:flutter/material.dart';

import '../features/auth/login_page.dart';

class WarehouseApp extends StatelessWidget {
  const WarehouseApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Warehouse Purchasing',
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: Colors.indigo,
        ),
        home: const LoginPage(),
      );
}
