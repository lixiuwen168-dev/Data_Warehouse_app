import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/ui_feedback.dart';

class EntityFormPage extends StatefulWidget {
  final String entity;
  final Map? row;

  const EntityFormPage(this.entity, this.row, {super.key});

  @override
  State<EntityFormPage> createState() => _EntityFormPageState();
}

class _EntityFormPageState extends State<EntityFormPage> {
  late final Map<String, dynamic> metadata = ApiClient.entity(widget.entity);
  final values = <String, dynamic>{};
  final controllers = <String, TextEditingController>{};
  Map<String, Map> lookups = {};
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
      if (mounted) setState(() => ready = true);
    } catch (error) {
      if (mounted) showToast(context, error);
    }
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
    setState(() => saving = true);
    try {
      final body = <String, dynamic>{};
      for (final field in metadata['fields']) {
        final column = field['c'];
        final kind = field['kind'];
        if (_readOnly(column)) continue;

        dynamic value;
        if (kind == 'select' || kind == 'enum') {
          value = values[column];
        } else if (kind == 'bool') {
          value = values[column] == true;
        } else {
          final text = controllers[column]!.text.trim();
          value = text.isEmpty
              ? null
              : kind == 'int'
                  ? int.parse(text)
                  : kind == 'num'
                      ? double.parse(text)
                      : text;
        }

        if (kind == 'password' && editing && value == null) continue;
        if (field['req'] == true && value == null) {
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
      if (mounted) Navigator.pop(context, true);
    } on FormatException {
      if (mounted) showToast(context, 'Please enter valid numbers');
    } catch (error) {
      if (mounted) showToast(context, error);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _field(Map<String, dynamic> field) {
    final column = field['c'] as String;
    final kind = field['kind'] as String;
    final label = field['label'] as String;

    if (kind == 'select' || kind == 'enum') {
      final List<DropdownMenuItem<dynamic>> options = kind == 'select'
          ? [
              for (final entry in lookups[field['ref']]!.entries)
                DropdownMenuItem(
                    value: entry.key, child: Text('${entry.value}')),
            ]
          : [
              for (final option in field['options'])
                DropdownMenuItem(value: option, child: Text('$option')),
            ];
      return DropdownButtonFormField<dynamic>(
        initialValue: values[column],
        decoration: InputDecoration(labelText: label),
        items: [
          if (field['req'] != true)
            const DropdownMenuItem<dynamic>(value: null, child: Text('-')),
          ...options,
        ],
        onChanged: _readOnly(column)
            ? null
            : (value) => setState(() => values[column] = value),
      );
    }

    if (kind == 'bool') {
      return SwitchListTile(
        title: Text(label),
        value: values[column] == true,
        onChanged: _readOnly(column)
            ? null
            : (value) => setState(() => values[column] = value),
      );
    }

    if (kind == 'date') {
      return TextField(
        controller: controllers[column],
        readOnly: true,
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today),
        ),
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
                  controllers[column]!.text =
                      date.toIso8601String().substring(0, 10);
                }
              },
      );
    }

    return TextField(
      controller: controllers[column],
      obscureText: kind == 'password',
      readOnly: _readOnly(column),
      keyboardType: (kind == 'int' || kind == 'num')
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText:
            label + (kind == 'password' && editing ? ' (blank = keep)' : ''),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(
            '${editing ? 'Edit' : 'New'} ${widget.entity.replaceAll('_', ' ')}',
          ),
        ),
        body: !ready
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final field in metadata['fields'])
                    if (!supplierDateOnly || field['c'] == 'expected_date')
                      _field(field.cast<String, dynamic>()),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: saving ? null : _save,
                    child: saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save'),
                  ),
                ],
              ),
      );
}
