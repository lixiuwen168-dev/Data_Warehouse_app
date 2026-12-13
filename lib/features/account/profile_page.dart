import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_preferences.dart';
import '../../core/ui_feedback.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final username = TextEditingController();
  final oldPassword = TextEditingController();
  final newPassword = TextEditingController();
  Map profile = {};
  bool loading = true;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    username.dispose();
    oldPassword.dispose();
    newPassword.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      profile = await ApiClient.call('GET', '/profile');
      username.text = '${profile['username']}';
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> saveProfile() async {
    setState(() => busy = true);
    try {
      await ApiClient.call(
          'PUT', '/profile', {'username': username.text.trim()});
      if (!mounted) return;
      showToast(context, 'Profile saved');
      await load();
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> changePassword() async {
    setState(() => busy = true);
    try {
      final r = await ApiClient.call('POST', '/auth/change-password',
          {'old_password': oldPassword.text, 'new_password': newPassword.text});
      if (!mounted) return;
      showToast(context, r['message']);
      oldPassword.clear();
      newPassword.clear();
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(AppPreferences.text('My profile'))),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(20), children: [
              Text('Role: ${ApiClient.roleName ?? ''}'),
              Text('Status: ${profile['status'] ?? ''}'),
              Text('Last login: ${profile['last_login'] ?? '—'}'),
              TextField(
                  controller: username,
                  decoration: const InputDecoration(labelText: 'Username')),
              FilledButton(
                  onPressed: busy ? null : saveProfile,
                  child: Text(AppPreferences.text('Save'))),
              const Divider(height: 36),
              TextField(
                  controller: oldPassword,
                  obscureText: true,
                  decoration:
                      const InputDecoration(labelText: 'Current password')),
              TextField(
                  controller: newPassword,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: 'New password (8+ characters)')),
              FilledButton(
                  onPressed: busy ? null : changePassword,
                  child: const Text('Change password'))
            ]));
}
