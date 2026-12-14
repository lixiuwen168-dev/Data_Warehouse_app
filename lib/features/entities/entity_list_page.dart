import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_preferences.dart';
import '../../core/app_theme.dart';
import '../../core/glass_widgets.dart';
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
  Map<String, num> _orderedByPoItem = {};
  Map<String, num> _receivedByPoItem = {};
  Map<int, Map<String, dynamic>> _itemsById = {};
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

      // Keep the user on the last page that still has results after deletion.
      if (nextRows.isEmpty && nextTotal > 0 && page > 0) {
        page = (nextTotal - 1) ~/ _size;
        return await _load();
      }
      rows = nextRows;
      total = nextTotal;
      lookups = await ApiClient.lookups(metadata);

      if (widget.entity == 'goods_receipts' ||
          widget.entity == 'purchase_order_items') {
        await _loadReceivingMetrics();
      }
    } catch (e) {
      error = '$e';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _loadReceivingMetrics() async {
    _orderedByPoItem = {};
    _receivedByPoItem = {};
    _itemsById = {};

    final futures = <Future<void>>[];
    if (ApiClient.can('purchase_order_items', 'r')) {
      futures.add(
        ApiClient.listRows('/purchase_order_items?page=0&size=500').then((list) {
          for (final line in list) {
            final key = '${line['po_id']}~${line['item_id']}';
            final qty = line['quantity'];
            if (qty is num) _orderedByPoItem[key] = qty;
          }
        }).catchError((_) {}),
      );
    }
    if (ApiClient.can('goods_receipts', 'r')) {
      futures.add(
        ApiClient.listRows('/goods_receipts?page=0&size=500').then((list) {
          for (final receipt in list) {
            final key = '${receipt['po_id']}~${receipt['item_id']}';
            final qty = receipt['received_qty'];
            if (qty is num) {
              _receivedByPoItem[key] = (_receivedByPoItem[key] ?? 0) + qty;
            }
          }
        }).catchError((_) {}),
      );
    }
    if (ApiClient.can('items', 'r')) {
      futures.add(
        ApiClient.listRows('/items?page=0&size=500').then((list) {
          for (final item in list) {
            final id = item['item_id'];
            if (id is int) _itemsById[id] = item;
          }
        }).catchError((_) {}),
      );
    }
    await Future.wait(futures);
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

  Future<void> _openForm([Map? row, String? heroTag]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EntityFormPage(
          widget.entity,
          row,
          heroTag: heroTag,
        ),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _delete(Map row) async {
    final isItem = widget.entity == 'items';
    final confirm = await showGlassConfirmDialog(
      context,
      title: isItem ? 'Archive or delete product?' : 'Delete record?',
      message: isItem
          ? 'Products with inventory history will be archived; unused products will be removed.'
          : 'This action cannot be undone.',
      confirmLabel: isItem ? 'Continue' : 'Delete',
    );
    if (!confirm) return;
    try {
      await ApiClient.call('DELETE', '/${widget.entity}/${_key(row)}');
      if (mounted) {
        showToast(
          context,
          isItem ? 'Product updated' : 'Record deleted',
          isError: false,
        );
        await _load();
      }
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    }
  }

  String _titleText() {
    if (widget.entity == 'items') return AppPreferences.text('Products');
    return AppPreferences.text(widget.entity
        .split('_')
        .map((part) => part.isEmpty
            ? part
            : '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' '));
  }

  String _cardTitle(Map<String, dynamic> selections, Map row) {
    if (widget.entity == 'purchase_orders') {
      return '${row['po_number'] ?? 'PO-${row['po_id']}'}';
    }
    if (widget.entity == 'items') {
      return '${row['name'] ?? row['sku'] ?? 'Product'}';
    }
    if (widget.entity == 'goods_receipts') {
      final po = _cell(selections, 'po_id', row);
      return 'Receipt #${row['receipt_id']} · $po';
    }
    if (row.containsKey('name')) return '${row['name']}';
    if (row.containsKey('username')) return '${row['username']}';
    if (row.containsKey('code')) return '${row['code']}';
    return '${_titleText()} #${_key(row)}';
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
    final canEdit = ApiClient.can(widget.entity, 'u');
    final canDelete = ApiClient.can(widget.entity, 'd');

    return GlassPageScaffold(
      titleText: _titleText(),
      actions: [
        if (columns.isNotEmpty)
          PopupMenuButton<String>(
            tooltip: 'Sort records',
            icon: const Icon(Icons.sort_rounded),
            onSelected: (col) {
              setState(() {
                if (sort == col) {
                  direction = direction == 'asc' ? 'desc' : 'asc';
                } else {
                  sort = col;
                  direction = 'asc';
                }
              });
              _load();
            },
            itemBuilder: (_) => [
              for (final col in columns)
                PopupMenuItem(
                  value: col,
                  child: Row(
                    children: [
                      Expanded(child: Text(col.replaceAll('_', ' '))),
                      if (sort == col)
                        Icon(
                          direction == 'asc'
                              ? Icons.arrow_upward_rounded
                              : Icons.arrow_downward_rounded,
                          size: 16,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        IconButton(
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: loading ? null : _load,
        ),
        const SizedBox(width: 4),
      ],
      floatingActionButton: ApiClient.can(widget.entity, 'c')
          ? FloatingActionButton.extended(
              backgroundColor: AppTheme.primaryAmber,
              foregroundColor: const Color(0xFF1A1400),
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'New',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: GlassCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 260,
                        child: GlassTextField(
                          controller: searchController,
                          label: 'Search ${_titleText().toLowerCase()}',
                          prefixIcon: Icons.search_rounded,
                          suffixIcon: searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded),
                                  onPressed: () {
                                    searchController.clear();
                                    search = '';
                                    page = 0;
                                    _load();
                                  },
                                )
                              : null,
                          onSubmitted: (value) {
                            search = value.trim();
                            page = 0;
                            _load();
                          },
                        ),
                      ),
                      if (widget.entity == 'purchase_orders' &&
                          ApiClient.can('suppliers', 'r'))
                        SizedBox(
                          width: 220,
                          child: GlassDropdown<int?>(
                            value: supplierId,
                            label: 'Supplier',
                            items: [
                              const DropdownMenuItem<int?>(
                                value: null,
                                child: Text('All suppliers'),
                              ),
                              for (final entry
                                  in (lookups['suppliers'] ?? {}).entries)
                                DropdownMenuItem<int?>(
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
                        ),
                      if (_hasDateFilter)
                        SizedBox(
                          width: 155,
                          child: GlassTextField(
                            label: 'From YYYY-MM-DD',
                            onChanged: (v) => dateFrom = v.trim(),
                          ),
                        ),
                      if (_hasDateFilter)
                        SizedBox(
                          width: 155,
                          child: GlassTextField(
                            label: 'To YYYY-MM-DD',
                            onChanged: (v) => dateTo = v.trim(),
                          ),
                        ),
                      if (_hasDateFilter)
                        SizedBox(
                          width: 112,
                          child: GlassButton(
                            secondary: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            onPressed: () {
                              search = searchController.text.trim();
                              page = 0;
                              _load();
                            },
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.filter_alt_outlined),
                                SizedBox(width: 6),
                                Text('Filter'),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (widget.entity == 'purchase_orders') ...[
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final s in [
                            '',
                            'Draft',
                            'Pending Approval',
                            'Approved',
                            'Ordered',
                            'Partially Received',
                            'Received',
                            'Cancelled',
                            'Rejected',
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GlassChip(
                                label: s.isEmpty ? 'All' : s,
                                color: s.isEmpty
                                    ? AppTheme.infoTeal
                                    : AppTheme.statusColor(s),
                                selected: status == s,
                                onTap: () {
                                  status = s;
                                  page = 0;
                                  _load();
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _buildContent(
                selections: selections,
                canEdit: canEdit,
                canDelete: canDelete,
              ),
            ),
          ),
          _paginationBar(),
        ],
      ),
    );
  }

  Widget _buildContent({
    required Map<String, dynamic> selections,
    required bool canEdit,
    required bool canDelete,
  }) {
    if (loading) {
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 90),
        itemCount: 5,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => const GlassSkeletonCard(),
      );
    }

    if (error != null) {
      return GlassEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Unable to load records',
        subtitle: error!,
        action: GlassButton(
          onPressed: _load,
          child: const Text('Retry'),
        ),
      );
    }

    if (rows.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 40),
          GlassEmptyState(
            icon: Icons.inbox_outlined,
            title: 'No ${_titleText().toLowerCase()} found',
            subtitle: search.isNotEmpty || status.isNotEmpty
                ? 'Try clearing your search or status filters.'
                : 'Create a new entry to get started.',
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cols = width >= 1100
            ? 3
            : width >= 680
                ? 2
                : 1;

        if (cols == 1) {
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) => AnimatedEntry(
              index: index,
              child: _recordCard(
                rows[index],
                selections: selections,
                canEdit: canEdit,
                canDelete: canDelete,
              ),
            ),
          );
        }

        // Responsive multi-column wrap/grid for tablet & desktop
        final cardWidth = (width - 32 - (cols - 1) * 14) / cols;
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (var i = 0; i < rows.length; i++)
                SizedBox(
                  width: cardWidth,
                  child: AnimatedEntry(
                    index: i,
                    child: _recordCard(
                      rows[i],
                      selections: selections,
                      canEdit: canEdit,
                      canDelete: canDelete,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _recordCard(
    Map<String, dynamic> row, {
    required Map<String, dynamic> selections,
    required bool canEdit,
    required bool canDelete,
  }) {
    final pkKey = _key(row);
    final heroTag = 'entity-${widget.entity}-$pkKey';
    final statusVal = row['status']?.toString();
    final fieldLabels = <String, String>{
      for (final f in metadata['fields']) f['c'] as String: f['label'] as String,
    };

    final displayCols = row.keys
        .where((c) =>
            c != 'status' &&
            c != 'password_hash' &&
            c != 'is_active' &&
            c != 'image_url')
        .take(5)
        .toList();

    Widget? receivingWidget;
    if (widget.entity == 'items') {
      final stock = (row['stock_qty'] as num?) ?? 0;
      final cap = (row['capacity'] as num?) ?? 0;
      if (cap > 0) {
        receivingWidget = Padding(
          padding: const EdgeInsets.only(top: 12),
          child: StockCapacityGauge(stockQty: stock, capacity: cap),
        );
      }
    } else if (widget.entity == 'goods_receipts' ||
        widget.entity == 'purchase_order_items') {
      final poId = row['po_id'];
      final itemId = row['item_id'];
      final key = '$poId~$itemId';
      final ordered = _orderedByPoItem[key] ?? 0;
      final received = _receivedByPoItem[key] ?? 0;
      final item = itemId is int ? _itemsById[itemId] : null;
      final stock = (item?['stock_qty'] as num?) ?? 0;
      final cap = (item?['capacity'] as num?) ?? 0;

      if (ordered > 0 || cap > 0) {
        receivingWidget = Column(
          children: [
            if (ordered > 0) ...[
              const SizedBox(height: 10),
              GlassProgressBar(
                current: received,
                total: ordered,
                label: 'Received / ordered',
              ),
            ],
            if (cap > 0) ...[
              const SizedBox(height: 10),
              StockCapacityGauge(
                stockQty: stock,
                capacity: cap,
                title: 'Item stock / capacity',
              ),
            ],
          ],
        );
      }
    }

    return Hero(
      tag: heroTag,
      child: Material(
        color: Colors.transparent,
        child: GlassCard(
          enableBlur: false,
          onTap: canEdit ? () => _openForm(row, heroTag) : null,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      _cardTitle(selections, row),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (statusVal != null && statusVal.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    GlassChip(
                      label: statusVal,
                      color: AppTheme.statusColor(statusVal),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  for (final col in displayCols)
                    if ('${row[col] ?? ''}'.isNotEmpty)
                      Text(
                        '${fieldLabels[col] ?? col.replaceAll('_', ' ')}: ${_cell(selections, col, row)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                ],
              ),
              if (receivingWidget != null) receivingWidget,
              if (canEdit || canDelete) ...[
                const SizedBox(height: 10),
                const Divider(height: 1),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (canEdit)
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () => _openForm(row, heroTag),
                      ),
                    if (canDelete)
                      IconButton(
                        tooltip:
                            widget.entity == 'items' ? 'Archive' : 'Delete',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: AppTheme.errorCoral,
                        ),
                        onPressed: () => _delete(row),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _paginationBar() => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: AppTheme.glassFill(context, opacity: 0.14),
                    border: Border.all(color: AppTheme.glassBorder(context)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: page > 0 && !loading
                            ? () {
                                setState(() => page--);
                                _load();
                              }
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Text(
                        '${total == 0 ? 0 : page * _size + 1}–'
                        '${(page * _size + rows.length).clamp(0, total)} of $total',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      IconButton(
                        onPressed: (page + 1) * _size < total && !loading
                            ? () {
                                setState(() => page++);
                                _load();
                              }
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
