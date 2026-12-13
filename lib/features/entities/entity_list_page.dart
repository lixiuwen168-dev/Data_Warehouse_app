import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/ui_feedback.dart';
import 'entity_form_page.dart';

class EntityListPage extends StatefulWidget {
  final String entity;

  const EntityListPage(this.entity, {super.key});

  @override
  State<EntityListPage> createState() => _EntityListPageState();
}

class _EntityListPageState extends State<EntityListPage> {
  List rows = [];
  Map<String, Map> lookups = {};
  String? error;
  bool loading = true;
  late final Map<String, dynamic> metadata = ApiClient.entity(widget.entity);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await ApiClient.call('GET', '/${widget.entity}') as List;
      final references = await ApiClient.lookups(metadata);
      rows = result;
      lookups = references;
    } catch (exception) {
      error = '$exception';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String _key(Map row) =>
      (metadata['pk'] as List).map((column) => row[column]).join('~');

  String _cell(Map<String, dynamic> selections, String column, Map row) {
    final reference = selections[column];
    final value = reference == null
        ? row[column]
        : (lookups[reference]?[row[column]] ?? row[column]);
    return '${value ?? ''}';
  }

  Future<void> _openForm([Map? row]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EntityFormPage(widget.entity, row),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _delete(Map row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this record?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ApiClient.call('DELETE', '/${widget.entity}/${_key(row)}');
      if (mounted) await _load();
    } catch (exception) {
      if (mounted) showToast(context, exception);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selections = <String, dynamic>{
      for (final field in metadata['fields'])
        if (field['kind'] == 'select') field['c']: field['ref'],
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entity.replaceAll('_', ' ')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: loading ? null : _load,
          ),
        ],
      ),
      floatingActionButton: ApiClient.can(widget.entity, 'c')
          ? FloatingActionButton(
              onPressed: () => _openForm(),
              child: const Icon(Icons.add),
            )
          : null,
      body: _body(selections),
    );
  }

  Widget _body(Map<String, dynamic> selections) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) return Center(child: Text(error!));
    if (rows.isEmpty) return const Center(child: Text('No records'));

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: DataTable(
          columns: [
            for (final column in rows.first.keys)
              DataColumn(label: Text('$column')),
            const DataColumn(label: Text('Actions')),
          ],
          rows: [
            for (final row in rows)
              DataRow(
                cells: [
                  for (final column in row.keys)
                    DataCell(Text(_cell(selections, '$column', row))),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (ApiClient.can(widget.entity, 'u'))
                          IconButton(
                            tooltip: 'Edit',
                            icon: const Icon(Icons.edit),
                            onPressed: () => _openForm(row),
                          ),
                        if (ApiClient.can(widget.entity, 'd'))
                          IconButton(
                            tooltip: 'Delete',
                            icon: const Icon(Icons.delete),
                            onPressed: () => _delete(row),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
