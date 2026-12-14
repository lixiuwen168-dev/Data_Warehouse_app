import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/glass_widgets.dart';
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
      showToast(context, 'Paste CSV content first', isError: true);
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
          isError: errors.isNotEmpty,
        );
        if (errors.isNotEmpty) {
          await showDialog<void>(
            context: context,
            builder: (context) => GlassDialog(
              title: 'Rows that could not be imported',
              icon: Icons.warning_amber_rounded,
              iconColor: AppTheme.errorCoral,
              content: SizedBox(
                width: 440,
                height: 240,
                child: SingleChildScrollView(
                  child: SelectableText(errors.join('\n')),
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => GlassPageScaffold(
        titleText: 'CSV import',
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Items need sku, name, category_id, unit, capacity, and reorder_level; '
                        'stock_qty is optional. Suppliers need name and contact_email; phone is optional.',
                        style:
                            TextStyle(color: AppTheme.textSecondary(context)),
                      ),
                      const SizedBox(height: 16),
                      GlassDropdown<String>(
                        value: entity,
                        label: 'Target workspace',
                        items: const [
                          DropdownMenuItem(
                              value: 'items', child: Text('Products')),
                          DropdownMenuItem(
                              value: 'suppliers', child: Text('Suppliers')),
                        ],
                        onChanged: busy
                            ? null
                            : (value) => setState(() => entity = value!),
                      ),
                      const SizedBox(height: 16),
                      GlassTextField(
                        controller: csv,
                        minLines: 10,
                        maxLines: 18,
                        label: 'CSV contents',
                      ),
                      const SizedBox(height: 18),
                      GlassButton(
                        loading: busy,
                        onPressed: upload,
                        child: const Text('Import'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}
