import 'package:flutter/material.dart';

void showToast(BuildContext context, Object message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('$message')),
  );
}
