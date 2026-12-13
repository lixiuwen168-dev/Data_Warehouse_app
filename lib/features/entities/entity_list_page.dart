import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_preferences.dart';
import '../../core/ui_feedback.dart';
import 'entity_form_page.dart';

class EntityListPage extends StatefulWidget {
  final String entity;
  final String? initialStatus;

  const EntityListPage(this.entity, {super.key, this.initialStatus});

  @override
  State<EntityListPage> createState() => _EntityListPageState();
}

class _EntityListPageState extends State<EntityListPage> {
  static const int _size = 25;

  List<Map<String, dynamic>> rows = [];
  Map<String, Map> lookups = {};
  String? error;
  bool loading = true;
  int page = 0;
  int total = 0;
  String search = '';
  String status = '';
  String dateFrom = '';
  String dateTo = '';
  int? supplierId;
  String? sort;
  String direction = 'asc';
  final searchController = TextEditingController();

  late final Map<String, dynamic> metadata = ApiClient.entity(widget.entity);

  bool get _hasDateFilter => [
        'purchase_orders',
        'goods_receipts',
        'supplier_returns'
      ].contains(widget.entity);

  @override
  void initState() {
    super.initState();
    status = widget.initialStatus ?? '';
    _load();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final params = <String, String>{
        'page': '$page',
        'size': '$_size',
        'search': search,
        'direction': direction,
        if (status.isNotEmpty) 'status': status,
        if (supplierId != null) 'supplier': '$supplierId',
        if (dateFrom.isNotEmpty) 'dateFrom': dateFrom,
        if (dateTo.isNotEmpty) 'dateTo': dateTo,
        if (sort != null) 'sort': sort!,
      };
      final result = await ApiClient.call(
        'GET',
        '/${widget.entity}?${Uri(queryParameters: params).query}',
      ) as Map;
      final nextTotal = result['total'] as int;
      final nextRows = List<Map<String, dynamic>>.from(
        (result['rows'] as List)
            .map((row) => Map<String, dynamic>.from(row as Map)),
      );

      // After deleting the last row on a page, keep the user on the last page
      // that still has results instead of leaving an empty table stranded.
      if (nextRows.isEmpty && nextTotal > 0 && page > 0) {
        page = (nextTotal - 1) ~/ _size;
        return await _load();
      }
      rows = nextRows;
      total = nextTotal;
      lookups = await ApiClient.lookups(metadata);
    } catch (e) {
      error = '$e';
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
      MaterialPageRoute(builder: (_) => EntityFormPage(widget.entity, row)),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _delete(Map row) async {
    final isItem = widget.entity == 'items';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
            isItem ? 'Archive or delete this product?' : 'Delete this record?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ApiClient.call('DELETE', '/${widget.entity}/${_key(row)}');
      if (mounted) await _load();
    } catch (e) {
      if (mounted) showToast(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selections = <String, dynamic>{
      for (final field in metadata['fields'])
        if (field['kind'] == 'select') field['c']: field['ref'],
    };
    final columns = rows.isEmpty
        ? const <String>[]
        : rows.first.keys.cast<String>().toList();
    final hasActions =
        ApiClient.can(widget.entity, 'u') || ApiClient.can(widget.entity, 'd');
    final sortIndex = sort == null ? -1 : columns.indexOf(sort!);
    final title = widget.entity == 'items'
        ? AppPreferences.text('Products')
        : widget.entity
            .split('_')
            .map((part) => part.isEmpty
                ? part
                : '${part[0].toUpperCase()}${part.substring(1)}')
            .join(' ');

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 250,
                  child: TextField(
                    controller: searchController,
                    decoration: InputDecoration(
                      labelText: 'Search',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: () {
                          search = searchController.text.trim();
                          page = 0;
                          _load();
                        },
                      ),
                    ),
                    onSubmitted: (value) {
                      search = value.trim();
                      page = 0;
                      _load();
                    },
                  ),
                ),
                if (widget.entity == 'purchase_orders')
                  DropdownButton<String>(
                    value: status.isEmpty ? null : status,
                    hint: const Text('All statuses'),
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('All statuses'),
                      ),
                      for (final value in [
                        'Draft',
                        'Pending Approval',
                        'Approved',
                        'Rejected',
                        'Ordered',
                        'Partially Received',
                        'Received',
                        'Cancelled',
                      ])
                        DropdownMenuItem(value: value, child: Text(value)),
                    ],
                    onChanged: (value) {
                      status = value ?? '';
                      page = 0;
                      _load();
                    },
                  ),
                if (widget.entity == 'purchase_orders' &&
                    ApiClient.can('suppliers', 'r'))
                  DropdownButton<int>(
                    value: supplierId,
                    hint: const Text('All suppliers'),
                    items: [
                      const DropdownMenuItem<int>(
                        value: null,
                        child: Text('All suppliers'),
                      ),
                      for (final entry in (lookups['suppliers'] ?? {}).entries)
                        DropdownMenuItem<int>(
                          value: entry.key as int,
                          child: Text('${entry.value}'),
                        ),
                    ],
                    onChanged: (value) {
                      supplierId = value;
                      page = 0;
                      _load();
                    },
                  ),
                if (_hasDateFilter)
                  SizedBox(
                    width: 145,
                    child: TextField(
                      decoration:
                          const InputDecoration(labelText: 'From YYYY-MM-DD'),
                      onChanged: (value) => dateFrom = value.trim(),
                    ),
                  ),
                if (_hasDateFilter)
                  SizedBox(
                    width: 145,
                    child: TextField(
                      decoration:
                          const InputDecoration(labelText: 'To YYYY-MM-DD'),
                      onChanged: (value) => dateTo = value.trim(),
                    ),
                  ),
                if (_hasDateFilter)
                  IconButton(
                    tooltip: 'Apply date range',
                    icon: const Icon(Icons.filter_alt),
                    onPressed: () {
                      page = 0;
                      _load();
                    },
                  ),
              ],
            ),
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? Center(child: Text(error!))
                    : rows.isEmpty
                        ? const Center(child: Text('No records'))
                        : SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SingleChildScrollView(
                              child: DataTable(
                                sortColumnIndex:
                                    sortIndex < 0 ? null : sortIndex,
                                sortAscending: direction == 'asc',
                                columns: [
                                  for (final column in columns)
                                    DataColumn(
                                      label: Text(column),
                                      onSort: (_, ascending) {
                                        setState(() {
                                          sort = column;
                                          direction =
                                              ascending ? 'asc' : 'desc';
                                        });
                                        _load();
                                      },
                                    ),
                                  if (hasActions)
                                    const DataColumn(label: Text('Actions')),
                                ],
                                rows: [
                                  for (final row in rows)
                                    DataRow(
                                      cells: [
                                        for (final column in columns)
                                          DataCell(Text(
                                              _cell(selections, column, row))),
                                        if (hasActions)
                                          DataCell(
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (ApiClient.can(
                                                    widget.entity, 'u'))
                                                  IconButton(
                                                    tooltip: 'Edit',
                                                    icon:
                                                        const Icon(Icons.edit),
                                                    onPressed: () =>
                                                        _openForm(row),
                                                  ),
                                                if (ApiClient.can(
                                                    widget.entity, 'd'))
                                                  IconButton(
                                                    tooltip:
                                                        widget.entity == 'items'
                                                            ? 'Archive'
                                                            : 'Delete',
                                                    icon: const Icon(
                                                        Icons.delete),
                                                    onPressed: () =>
                                                        _delete(row),
                                                  ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: page > 0 && !loading
                      ? () {
                          setState(() => page--);
                          _load();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  '${total == 0 ? 0 : page * _size + 1}–'
                  '${(page * _size + rows.length).clamp(0, total)} of $total',
                ),
                IconButton(
                  onPressed: (page + 1) * _size < total && !loading
                      ? () {
                          setState(() => page++);
                          _load();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
