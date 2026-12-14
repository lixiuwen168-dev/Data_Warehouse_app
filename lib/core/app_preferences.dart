import 'package:flutter/material.dart';

class AppPreferences {
  // Dark theme first, with light glass theme toggle saved in memory.
  static final themeMode = ValueNotifier(ThemeMode.dark);
  static final locale = ValueNotifier(const Locale('en'));

  static void toggleTheme() => themeMode.value =
      themeMode.value == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;

  static void toggleLocale() => locale.value = locale.value.languageCode == 'en'
      ? const Locale('km')
      : const Locale('en');

  static String text(String english) => locale.value.languageCode == 'km'
      ? (_khmer[english] ?? english)
      : english;

  static const _khmer = <String, String>{
    'Warehouse': 'ឃ្លាំង',
    'Products': 'ផលិតផល',
    'Suppliers': 'អ្នកផ្គត់ផ្គង់',
    'My profile': 'ប្រវត្តិរូបរបស់ខ្ញុំ',
    'Purchase Orders': 'ការបញ្ជាទិញ',
    'Goods Receipts': 'ការទទួលទំនិញ',
    'Sign out': 'ចាកចេញ',
    'Overview': 'ទិដ្ឋភាពទូទៅ',
    'Low stock': 'ស្តុកទាប',
    'Open orders': 'ការបញ្ជាទិញកំពុងដំណើរការ',
    'Login': 'ចូលគណនី',
    'Save': 'រក្សាទុក',
    'Inventory items': 'មុខទំនិញក្នុងស្តុក',
    'Awaiting approval': 'រង់ចាំការអនុម័ត',
    'Overdue deliveries': 'ការដឹកជញ្ជូនយឺត',
  };
}
