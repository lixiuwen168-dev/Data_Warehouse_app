import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/ui_feedback.dart';

class ImportPage extends StatefulWidget {
  const ImportPage({super.key});

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  String entity = 'items';
  bool busy = false;
  final csv = TextEditingController();

  @override
  void dispose() {
    csv.dispose();
    super.dispose();
  }

  Future<void> upload() async {
    if (csv.text.trim().isEmpty) {
      showToast(context, 'Paste CSV content first');
      return;
    }
    setState(() => busy = true);
    try {
      final result = await ApiClient.call(
        'POST',
        '/import/$entity',
        {'csv': csv.text},
      ) as Map;
      final errors = result['errors'] as List? ?? [];
      if (mounted) {
        showToast(
          context,
          'Imported ${result['imported']} rows. ${errors.length} errors.',
        );
        if (errors.isNotEmpty) {
          await showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Rows that could not be imported'),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: SelectableText(errors.join('\n')),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('CSV import')),
        body: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const Text(
              'Items need sku, name, category_id, unit, capacity, and reorder_level; '
              'stock_qty is optional. Suppliers need name and contact_email; phone is optional.',
            ),
            DropdownButtonFormField<String>(
              initialValue: entity,
              items: const [
                DropdownMenuItem(value: 'items', child: Text('Products')),
                DropdownMenuItem(value: 'suppliers', child: Text('Suppliers')),
              ],
              onChanged:
                  busy ? null : (value) => setState(() => entity = value!),
            ),
            TextField(
              controller: csv,
              minLines: 10,
              maxLines: 18,
              decoration: const InputDecoration(
                labelText: 'CSV contents',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            FilledButton(
              onPressed: busy ? null : upload,
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Import'),
            ),
          ],
        ),
      );
}
