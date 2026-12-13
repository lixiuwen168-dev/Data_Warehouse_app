import 'package:flutter/material.dart';
import '../../core/api_client.dart';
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
      if (mounted) showToast(context, e);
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
      showToast(context, 'Select a role first');
      return;
    }
    if (isSupplier(roleId) && supplierFor[id] == null) {
      showToast(context, 'Select a supplier for this account');
      return;
    }
    try {
      await ApiClient.call('POST', '/admin/users/$id/approve', {
        'role_id': roleId,
        if (isSupplier(roleId)) 'supplier_id': supplierFor[id]
      });
      if (mounted) showToast(context, 'Account approved');
      await load();
    } catch (e) {
      if (mounted) showToast(context, e);
    }
  }

  Future<void> setStatus(Map user, String status) async {
    try {
      await ApiClient.call(
          'PUT', '/admin/users/${user['user_id']}/status', {'status': status});
      await load();
    } catch (e) {
      if (mounted) showToast(context, e);
    }
  }

  Future<void> resetPassword(Map user) async {
    final c = TextEditingController();
    final password = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text('Reset ${user['username']} password'),
                content: TextField(
                    controller: c,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'New password (8+ characters)')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, c.text),
                      child: const Text('Reset'))
                ]));
    if (password == null || password.isEmpty) return;
    try {
      await ApiClient.call(
          'POST',
          '/admin/users/${user['user_id']}/reset-password',
          {'password': password});
      if (mounted) showToast(context, 'Password reset');
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Account administration')),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                const Text('Pending approval',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                if (users.isEmpty)
                  const ListTile(title: Text('No pending accounts')),
                for (final u in users)
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text('${u['username']}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                DropdownButtonFormField<int>(
                                    initialValue: selected[u['user_id']],
                                    decoration: const InputDecoration(
                                        labelText: 'Assign role'),
                                    items: [
                                      const DropdownMenuItem<int>(
                                          value: null,
                                          child: Text('Select role')),
                                      for (final r in roles)
                                        DropdownMenuItem<int>(
                                            value: r['id'] as int,
                                            child: Text('${r['label']}'))
                                    ],
                                    onChanged: (v) => setState(() =>
                                        selected[u['user_id'] as int] = v)),
                                if (isSupplier(selected[u['user_id']]))
                                  DropdownButtonFormField<int>(
                                      initialValue: supplierFor[u['user_id']],
                                      decoration: const InputDecoration(
                                          labelText: 'Supplier'),
                                      items: [
                                        for (final s in suppliers)
                                          DropdownMenuItem<int>(
                                              value: s['id'] as int,
                                              child: Text('${s['label']}'))
                                      ],
                                      onChanged: (v) => setState(() =>
                                          supplierFor[u['user_id'] as int] =
                                              v)),
                                FilledButton(
                                    onPressed: selected[u['user_id']] == null
                                        ? null
                                        : () => approve(u),
                                    child: const Text('Approve account')),
                              ]))),
                const Divider(height: 32),
                const Text('User accounts',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                for (final u in accounts)
                  ListTile(
                      title: Text('${u['username']}'),
                      subtitle: Text(
                          'Status: ${u['status']} · Role ID: ${u['role_id'] ?? 'Unassigned'}'),
                      trailing: Wrap(children: [
                        IconButton(
                            tooltip: 'Reset password',
                            icon: const Icon(Icons.password),
                            onPressed: () => resetPassword(u)),
                        IconButton(
                            tooltip: u['status'] == 'Active'
                                ? 'Disable'
                                : 'Activate',
                            icon: Icon(u['status'] == 'Active'
                                ? Icons.block
                                : Icons.check_circle_outline),
                            onPressed: () => setStatus(
                                u,
                                u['status'] == 'Active'
                                    ? 'Disabled'
                                    : 'Active'))
                      ])),
              ]),
      );
}
