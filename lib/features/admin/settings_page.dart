import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/ui_feedback.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final value = TextEditingController();
  bool loading = true;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final result = await ApiClient.call('GET', '/settings/approval-limit');
      value.text = '${result['approval_limit']}';
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await ApiClient.call(
        'PUT',
        '/settings/approval-limit',
        {'approval_limit': value.text.trim()},
      );
      if (mounted) showToast(context, 'Approval limit saved');
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Purchasing settings')),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  TextField(
                    controller: value,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Approval limit',
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: busy ? null : save,
                    child: busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save setting'),
                  ),
                ],
              ),
      );
}
