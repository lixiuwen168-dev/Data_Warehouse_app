import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/ui_feedback.dart';

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({super.key});
  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final username = TextEditingController();
  final password = TextEditingController();
  bool saving = false;

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> register() async {
    setState(() => saving = true);
    try {
      final result = await ApiClient.call('POST', '/auth/register', {
        'username': username.text.trim(),
        'password': password.text,
      });
      if (mounted) {
        showToast(context, result['message'] ?? 'Registration submitted');
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) showToast(context, error);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Create account')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Text(
              'Your account will be pending until an Admin approves it and assigns a role.'),
          const SizedBox(height: 16),
          TextField(
              controller: username,
              decoration: const InputDecoration(labelText: 'Username')),
          TextField(
              controller: password,
              obscureText: true,
              decoration:
                  const InputDecoration(labelText: 'Password (8+ characters)')),
          const SizedBox(height: 18),
          FilledButton(
              onPressed: saving ? null : register,
              child: Text(saving ? 'Submitting…' : 'Register')),
        ]),
      );
}
