import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_preferences.dart';
import '../../core/app_theme.dart';
import '../../core/glass_widgets.dart';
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
      if (mounted) showToast(context, e, isError: true);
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
      showToast(context, 'Profile saved', isError: false);
      await load();
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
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
      showToast(context, r['message'], isError: false);
      oldPassword.clear();
      newPassword.clear();
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => GlassPageScaffold(
        titleText: AppPreferences.text('My profile'),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          GlassCard(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  children: [
                                    GlassChip(
                                      label: 'Role: ${ApiClient.roleName ?? ''}',
                                      color: AppTheme.primaryAmber,
                                    ),
                                    GlassChip(
                                      label:
                                          'Status: ${profile['status'] ?? ''}',
                                      color: AppTheme.statusColor(
                                          '${profile['status'] ?? ''}'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Last login: ${profile['last_login'] ?? '—'}',
                                  style: TextStyle(
                                    color: AppTheme.textSecondary(context),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                GlassTextField(
                                  controller: username,
                                  label: 'Username',
                                  prefixIcon: Icons.person_outline_rounded,
                                ),
                                const SizedBox(height: 16),
                                GlassButton(
                                  loading: busy,
                                  onPressed: saveProfile,
                                  child: Text(AppPreferences.text('Save')),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          GlassCard(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Security',
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 14),
                                GlassTextField(
                                  controller: oldPassword,
                                  obscureText: true,
                                  label: 'Current password',
                                  prefixIcon: Icons.lock_outline_rounded,
                                ),
                                const SizedBox(height: 14),
                                GlassTextField(
                                  controller: newPassword,
                                  obscureText: true,
                                  label: 'New password (8+ characters)',
                                  prefixIcon: Icons.password_rounded,
                                ),
                                const SizedBox(height: 16),
                                GlassButton(
                                  secondary: true,
                                  loading: busy,
                                  onPressed: changePassword,
                                  child: const Text('Change password'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      );
}
