import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/glass_widgets.dart';
import '../../core/ui_feedback.dart';

class EntityFormPage extends StatefulWidget {
  final String entity;
  final Map? row;
  final String? heroTag;

  const EntityFormPage(
    this.entity,
    this.row, {
    super.key,
    this.heroTag,
  });

  @override
  State<EntityFormPage> createState() => _EntityFormPageState();
}

class _EntityFormPageState extends State<EntityFormPage> {
  late final Map<String, dynamic> metadata = ApiClient.entity(widget.entity);
  final values = <String, dynamic>{};
  final controllers = <String, TextEditingController>{};
  final fieldErrors = <String, String?>{};
  Map<String, Map> lookups = {};
  Map<String, num> _orderedByPoItem = {};
  Map<String, num> _receivedByPoItem = {};
  Map<int, Map<String, dynamic>> _itemsById = {};
  bool ready = false;
  bool saving = false;

  bool get editing => widget.row != null;
  bool get supplierDateOnly =>
      editing &&
      ApiClient.roleName == 'Supplier' &&
      widget.entity == 'purchase_orders';
  bool _readOnly(String column) =>
      editing &&
      ((metadata['ro'] as List).contains(column) ||
          (supplierDateOnly && column != 'expected_date'));

  @override
  void initState() {
    super.initState();
    for (final field in metadata['fields']) {
      final column = field['c'] as String;
      final value = widget.row?[column];
      values[column] = value;
      controllers[column] = TextEditingController(
        text: field['kind'] == 'password'
            ? ''
            : '${value ?? (widget.entity == 'items' && column == 'stock_qty' ? 0 : '')}',
      );
    }
    _loadLookups();
  }

  Future<void> _loadLookups() async {
    try {
      lookups = await ApiClient.lookups(metadata);
      if (widget.entity == 'goods_receipts') {
        await _loadReceivingContext();
      }
      if (mounted) setState(() => ready = true);
    } catch (error) {
      if (mounted) showToast(context, error, isError: true);
    }
  }

  Future<void> _loadReceivingContext() async {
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

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (saving) return;
    setState(() {
      saving = true;
      fieldErrors.clear();
    });
    try {
      final body = <String, dynamic>{};
      for (final field in metadata['fields']) {
        final column = field['c'] as String;
        final kind = field['kind'] as String;
        if (_readOnly(column)) continue;

        dynamic value;
        if (kind == 'select' || kind == 'enum') {
          value = values[column];
        } else if (kind == 'bool') {
          value = values[column] == true;
        } else {
          final text = controllers[column]!.text.trim();
          if (text.isEmpty) {
            value = null;
          } else if (kind == 'int') {
            final parsed = int.tryParse(text);
            if (parsed == null) {
              fieldErrors[column] = 'Enter a whole number';
              throw 'Please enter valid numbers';
            }
            value = parsed;
          } else if (kind == 'num') {
            final parsed = double.tryParse(text);
            if (parsed == null) {
              fieldErrors[column] = 'Enter a valid decimal number';
              throw 'Please enter valid numbers';
            }
            value = parsed;
          } else {
            value = text;
          }
        }

        if (kind == 'password' && editing && value == null) continue;
        if (field['req'] == true && value == null) {
          fieldErrors[column] = '${field['label']} is required';
          throw '${field['label']} is required';
        }
        body[column] = value;
      }

      final key = editing
          ? (metadata['pk'] as List)
              .map((column) => widget.row![column])
              .join('~')
          : '';
      await ApiClient.call(
        editing ? 'PUT' : 'POST',
        editing ? '/${widget.entity}/$key' : '/${widget.entity}',
        body,
      );
      if (mounted) {
        showToast(context, 'Saved successfully', isError: false);
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        setState(() {});
        showToast(context, error, isError: true);
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _field(Map<String, dynamic> field) {
    final column = field['c'] as String;
    final kind = field['kind'] as String;
    final label = field['label'] as String;
    final err = fieldErrors[column];

    if (kind == 'select') {
      final rawMap = lookups[field['ref']] ?? {};
      final options = <dynamic, String>{
        for (final entry in rawMap.entries) entry.key: '${entry.value}',
      };
      return GlassSearchableDropdown<dynamic>(
        value: values[column],
        label: label,
        options: options,
        allowNull: field['req'] != true,
        errorText: err,
        onChanged: _readOnly(column)
            ? null
            : (value) => setState(() {
                  values[column] = value;
                  fieldErrors.remove(column);
                }),
      );
    }

    if (kind == 'enum') {
      return GlassDropdown<dynamic>(
        value: values[column],
        label: label,
        errorText: err,
        items: [
          if (field['req'] != true)
            const DropdownMenuItem<dynamic>(value: null, child: Text('-')),
          for (final option in field['options'])
            DropdownMenuItem(value: option, child: Text('$option')),
        ],
        onChanged: _readOnly(column)
            ? null
            : (value) => setState(() {
                  values[column] = value;
                  fieldErrors.remove(column);
                }),
      );
    }

    if (kind == 'bool') {
      return SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        title: Text(label),
        value: values[column] == true,
        onChanged: _readOnly(column)
            ? null
            : (value) => setState(() => values[column] = value),
      );
    }

    if (kind == 'date') {
      return GlassTextField(
        controller: controllers[column],
        label: label,
        errorText: err,
        readOnly: true,
        suffixIcon: const Icon(Icons.calendar_today_rounded),
        onTap: _readOnly(column)
            ? null
            : () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: DateTime.tryParse(controllers[column]!.text) ??
                      DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (date != null) {
                  setState(() {
                    controllers[column]!.text =
                        date.toIso8601String().substring(0, 10);
                    fieldErrors.remove(column);
                  });
                }
              },
      );
    }

    return GlassTextField(
      controller: controllers[column],
      obscureText: kind == 'password',
      readOnly: _readOnly(column),
      label: label + (kind == 'password' && editing ? ' (blank = keep)' : ''),
      errorText: err,
      keyboardType: (kind == 'int' || kind == 'num')
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      onChanged: (_) {
        if (fieldErrors.containsKey(column) ||
            (widget.entity == 'goods_receipts' && column == 'received_qty')) {
          setState(() => fieldErrors.remove(column));
        }
      },
    );
  }

  Widget? _receivingProgressCard() {
    if (widget.entity != 'goods_receipts') return null;
    final poId = values['po_id'];
    final itemId = values['item_id'];
    if (poId == null || itemId == null) return null;

    final key = '$poId~$itemId';
    final ordered = _orderedByPoItem[key] ?? 0;
    final existingReceived = _receivedByPoItem[key] ?? 0;
    final priorRowQty =
        editing ? (widget.row?['received_qty'] as num? ?? 0) : 0;
    final enteredQty =
        int.tryParse(controllers['received_qty']?.text.trim() ?? '') ?? 0;
    final projectedReceived =
        (existingReceived - priorRowQty + enteredQty).clamp(0, 999999);

    final item = itemId is int ? _itemsById[itemId] : null;
    final currentStock = (item?['stock_qty'] as num?) ?? 0;
    final capacity = (item?['capacity'] as num?) ?? 0;
    final projectedStock =
        (currentStock - priorRowQty + enteredQty).clamp(0, 999999);

    if (ordered <= 0 && capacity <= 0) return null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Receiving preview',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (ordered > 0)
              GlassProgressBar(
                current: projectedReceived,
                total: ordered,
                label: 'Order line received / ordered',
              ),
            if (ordered > 0 && capacity > 0) const SizedBox(height: 14),
            if (capacity > 0)
              StockCapacityGauge(
                stockQty: projectedStock,
                capacity: capacity,
                title: 'Projected warehouse stock / capacity',
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fields = [
      for (final field in metadata['fields'])
        if (!supplierDateOnly || field['c'] == 'expected_date')
          field.cast<String, dynamic>(),
    ];
    final title =
        '${editing ? 'Edit' : 'New'} ${widget.entity.replaceAll('_', ' ')}';
    final receivingPreview = _receivingProgressCard();

    return GlassPageScaffold(
      titleText: title,
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.heroTag != null)
                              Hero(
                                tag: widget.heroTag!,
                                child: Material(
                                  color: Colors.transparent,
                                  child: GlassCard(
                                    padding: const EdgeInsets.all(18),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.edit_note_rounded,
                                          color: AppTheme.primaryAmber,
                                          size: 26,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            title,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            if (widget.heroTag != null)
                              const SizedBox(height: 16),
                            if (receivingPreview != null) receivingPreview,
                            GlassCard(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Record details',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 16),
                                  for (var i = 0; i < fields.length; i++) ...[
                                    if (i > 0) const SizedBox(height: 14),
                                    _field(fields[i]),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Sticky frosted glass save bar
                RepaintBoundary(
                  child: ClipRect(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: AppTheme.blurSigma,
                        sigmaY: AppTheme.blurSigma,
                      ),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                        decoration: BoxDecoration(
                          color: AppTheme.glassFill(context, opacity: 0.16),
                          border: Border(
                            top: BorderSide(
                              color: AppTheme.glassBorder(context),
                            ),
                          ),
                        ),
                        child: SafeArea(
                          top: false,
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 720),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: GlassButton(
                                      secondary: true,
                                      onPressed: saving
                                          ? null
                                          : () => Navigator.pop(context),
                                      child: const Text('Cancel'),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 2,
                                    child: GlassButton(
                                      loading: saving,
                                      onPressed: _save,
                                      child: const Text('Save'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
