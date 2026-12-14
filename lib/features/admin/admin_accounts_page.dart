import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/glass_widgets.dart';
import '../../core/ui_feedback.dart';

class AdminAccountsPage extends StatefulWidget {
  const AdminAccountsPage({super.key});
  @override
  State<AdminAccountsPage> createState() => _AdminAccountsPageState();
}

class _AdminAccountsPageState extends State<AdminAccountsPage> {
  List users = [], accounts = [], roles = [], suppliers = [];
  bool loading = true;
  final selected = <int, int?>{};
  final supplierFor = <int, int?>{};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      users = await ApiClient.call('GET', '/admin/users/pending') as List;
      accounts = await ApiClient.listRows('/users?page=0&size=500');
      roles = await ApiClient.call('GET', '/lookup/roles') as List;
      suppliers = await ApiClient.call('GET', '/lookup/suppliers') as List;
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  bool isSupplier(int? id) =>
      roles.any((r) => r['id'] == id && r['label'] == 'Supplier');

  Future<void> approve(Map user) async {
    final id = user['user_id'] as int;
    final roleId = selected[id];
    if (roleId == null) {
      showToast(context, 'Select a role first', isError: true);
      return;
    }
    if (isSupplier(roleId) && supplierFor[id] == null) {
      showToast(context, 'Select a supplier for this account', isError: true);
      return;
    }
    try {
      await ApiClient.call('POST', '/admin/users/$id/approve', {
        'role_id': roleId,
        if (isSupplier(roleId)) 'supplier_id': supplierFor[id]
      });
      if (mounted) showToast(context, 'Account approved', isError: false);
      await load();
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    }
  }

  Future<void> setStatus(Map user, String status) async {
    try {
      await ApiClient.call(
          'PUT', '/admin/users/${user['user_id']}/status', {'status': status});
      if (mounted) showToast(context, 'Status updated', isError: false);
      await load();
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    }
  }

  Future<void> resetPassword(Map user) async {
    final c = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (context) => GlassDialog(
        title: 'Reset ${user['username']} password',
        icon: Icons.password_rounded,
        content: GlassTextField(
          controller: c,
          obscureText: true,
          label: 'New password (8+ characters)',
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, c.text),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (password == null || password.isEmpty) {
      c.dispose();
      return;
    }
    try {
      await ApiClient.call(
        'POST',
        '/admin/users/${user['user_id']}/reset-password',
        {'password': password},
      );
      if (mounted) showToast(context, 'Password reset', isError: false);
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    } finally {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => GlassPageScaffold(
        titleText: 'Account administration',
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 880),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Pending approval',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          if (users.isEmpty)
                            const GlassEmptyState(
                              icon: Icons.verified_user_outlined,
                              title: 'No pending accounts',
                              subtitle:
                                  'All user registrations have been reviewed.',
                            ),
                          for (final u in users) ...[
                            GlassCard(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        '${u['username']}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const Spacer(),
                                      const GlassChip(
                                        label: 'Pending',
                                        color: AppTheme.warningAmber,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  GlassDropdown<int?>(
                                    value: selected[u['user_id']],
                                    label: 'Assign role',
                                    items: [
                                      const DropdownMenuItem<int?>(
                                        value: null,
                                        child: Text('Select role'),
                                      ),
                                      for (final r in roles)
                                        DropdownMenuItem<int?>(
                                          value: r['id'] as int,
                                          child: Text('${r['label']}'),
                                        ),
                                    ],
                                    onChanged: (v) => setState(() =>
                                        selected[u['user_id'] as int] = v),
                                  ),
                                  if (isSupplier(selected[u['user_id']])) ...[
                                    const SizedBox(height: 12),
                                    GlassDropdown<int?>(
                                      value: supplierFor[u['user_id']],
                                      label: 'Supplier',
                                      items: [
                                        for (final s in suppliers)
                                          DropdownMenuItem<int?>(
                                            value: s['id'] as int,
                                            child: Text('${s['label']}'),
                                          ),
                                      ],
                                      onChanged: (v) => setState(() =>
                                          supplierFor[u['user_id'] as int] = v),
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                  GlassButton(
                                    onPressed: selected[u['user_id']] == null
                                        ? null
                                        : () => approve(u),
                                    child: const Text('Approve account'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          const SizedBox(height: 16),
                          Text(
                            'User accounts',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          for (var i = 0; i < accounts.length; i++) ...[
                            AnimatedEntry(
                              index: i,
                              child: GlassCard(
                                enableBlur: false,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    '${accounts[i]['username']}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                  subtitle: Text(
                                    'Role ID: ${accounts[i]['role_id'] ?? 'Unassigned'}',
                                    style: TextStyle(
                                      color: AppTheme.textSecondary(context),
                                    ),
                                  ),
                                  trailing: Wrap(
                                    spacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      GlassChip(
                                        label: '${accounts[i]['status']}',
                                        color: AppTheme.statusColor(
                                            '${accounts[i]['status']}'),
                                      ),
                                      IconButton(
                                        tooltip: 'Reset password',
                                        icon: const Icon(Icons.password_rounded),
                                        onPressed: () =>
                                            resetPassword(accounts[i]),
                                      ),
                                      IconButton(
                                        tooltip:
                                            accounts[i]['status'] == 'Active'
                                                ? 'Disable'
                                                : 'Activate',
                                        icon: Icon(
                                          accounts[i]['status'] == 'Active'
                                              ? Icons.block_rounded
                                              : Icons.check_circle_outline,
                                        ),
                                        onPressed: () => setStatus(
                                          accounts[i],
                                          accounts[i]['status'] == 'Active'
                                              ? 'Disabled'
                                              : 'Active',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      );
}
