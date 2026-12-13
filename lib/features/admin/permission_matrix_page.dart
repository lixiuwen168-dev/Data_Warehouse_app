import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/ui_feedback.dart';

class PermissionMatrixPage extends StatefulWidget {
  const PermissionMatrixPage({super.key});
  @override
  State<PermissionMatrixPage> createState() => _PermissionMatrixPageState();
}

class _PermissionMatrixPageState extends State<PermissionMatrixPage> {
  List roles = [];
  List entities = [];
  int? roleId;
  List<Map<String, dynamic>> rows = [];
  bool busy = true, saving = false;
  @override
  void initState() {
    super.initState();
    init();
  }

  Future<void> init() async {
    try {
      roles = await ApiClient.call('GET', '/lookup/roles') as List;
      entities = (ApiClient.metadata['entities'] as List)
          .map((e) => e['name'] as String)
          .toList();
      roleId = roles.first['id'] as int;
      if (roleId != null) await loadRole();
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> loadRole() async {
    final data =
        await ApiClient.call('GET', '/admin/roles/$roleId/permissions') as List;
    final old = {for (final x in data) x['entity']: x};
    rows = [
      for (final entity in entities)
        Map<String, dynamic>.from(old[entity] ??
            {
              'entity': entity,
              'can_create': false,
              'can_read': false,
              'can_update': false,
              'can_delete': false,
              'own_only': false
            })
    ];
    if (mounted) setState(() {});
  }

  Future<void> save() async {
    setState(() => saving = true);
    try {
      await ApiClient.call('PUT', '/admin/roles/$roleId/permissions', rows);
      if (!mounted) return;
      showToast(context, 'Permissions saved');
      await loadRole();
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Permission matrix'), actions: [
        IconButton(
            onPressed: saving ? null : save, icon: const Icon(Icons.save))
      ]),
      body: busy
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              DropdownButtonFormField<int>(
                  initialValue: roleId,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: [
                    for (final r in roles)
                      DropdownMenuItem(
                          value: r['id'] as int, child: Text('${r['label']}'))
                  ],
                  onChanged: (v) async {
                    setState(() => roleId = v);
                    await loadRole();
                  }),
              for (final row in rows)
                Card(
                    child: ExpansionTile(
                        title: Text('${row['entity']}'),
                        children: [
                      for (final key in [
                        'can_create',
                        'can_read',
                        'can_update',
                        'can_delete',
                        'own_only'
                      ])
                        CheckboxListTile(
                            title: Text(key
                                .replaceAll('can_', '')
                                .replaceAll('_', ' ')),
                            value: row[key] == true,
                            onChanged: (v) =>
                                setState(() => row[key] = v ?? false))
                    ]))
            ]));
}
