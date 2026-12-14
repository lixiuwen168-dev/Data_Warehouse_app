import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/glass_widgets.dart';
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
      if (mounted) showToast(context, e, isError: true);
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
      if (mounted) showToast(context, 'Approval limit saved', isError: false);
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => GlassPageScaffold(
        titleText: 'Purchasing settings',
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: GlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            GlassTextField(
                              controller: value,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              label: 'Approval limit',
                              prefixIcon: Icons.payments_outlined,
                            ),
                            const SizedBox(height: 16),
                            GlassButton(
                              loading: busy,
                              onPressed: save,
                              child: const Text('Save setting'),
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
