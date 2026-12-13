import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class AuditLogPage extends StatefulWidget {
  const AuditLogPage({super.key});
  @override
  State<AuditLogPage> createState() => _AuditLogPageState();
}

class _AuditLogPageState extends State<AuditLogPage> {
  List rows = [];
  String? entity, action;
  int page = 0;
  bool loading = true;
  final entities = [
    'users',
    'items',
    'purchase_orders',
    'goods_receipts',
    'stock_movements',
    'settings'
  ];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final params = <String, String>{
        'page': '$page',
        'size': '50',
        if (entity != null) 'entity': entity!,
        if (action != null) 'action': action!
      };
      final result = await ApiClient.call(
          'GET', '/audit?${Uri(queryParameters: params).query}') as List;
      rows = result;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Audit log')),
      body: Column(children: [
        Wrap(children: [
          DropdownButton<String>(
              hint: const Text('All entities'),
              value: entity,
              items: [
                const DropdownMenuItem(
                    value: null, child: Text('All entities')),
                ...entities
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              ],
              onChanged: (v) {
                setState(() => entity = v);
                load();
              }),
          DropdownButton<String>(
              hint: const Text('All actions'),
              value: action,
              items: [
                const DropdownMenuItem(value: null, child: Text('All actions')),
                for (final value in [
                  'LOGIN',
                  'LOGIN_FAILED',
                  'LOGIN_BLOCKED',
                  'CREATE',
                  'UPDATE',
                  'DELETE',
                  'REGISTER',
                  'APPROVE_USER',
                ])
                  DropdownMenuItem(
                    value: value,
                    child: Text(value),
                  ),
              ],
              onChanged: (v) {
                setState(() => action = v);
                load();
              })
        ]),
        Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(children: [
                    for (final r in rows)
                      ListTile(
                          title: Text('${r['action']} · ${r['entity'] ?? ''}'),
                          subtitle: Text(
                              '${r['username'] ?? 'system'} · ${r['details'] ?? ''}'),
                          trailing: Text('${r['created_at'] ?? ''}'))
                  ])),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
              onPressed: page > 0
                  ? () {
                      setState(() => page--);
                      load();
                    }
                  : null,
              icon: const Icon(Icons.chevron_left)),
          Text('Page ${page + 1}'),
          IconButton(
              onPressed: rows.length == 50
                  ? () {
                      setState(() => page++);
                      load();
                    }
                  : null,
              icon: const Icon(Icons.chevron_right))
        ])
      ]));
}
