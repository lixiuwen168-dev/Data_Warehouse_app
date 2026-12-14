import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/api_client.dart';
import '../../core/glass_widgets.dart';
import '../../core/ui_feedback.dart';

class StockToolsPage extends StatefulWidget {
  const StockToolsPage({super.key});
  @override
  State<StockToolsPage> createState() => _StockToolsPageState();
}

class _StockToolsPageState extends State<StockToolsPage> {
  List items = [];
  int? itemId;
  final quantity = TextEditingController();
  final reason = TextEditingController();
  bool loading = true, saving = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    quantity.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      items = await ApiClient.listRows('/items?page=0&size=500');
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> scan() async {
    final barcode = await Navigator.push<String>(context,
        MaterialPageRoute(builder: (_) => const _BarcodeScannerPage()));
    if (barcode == null || !mounted) return;
    try {
      final item = await ApiClient.call(
          'GET', '/items/barcode/${Uri.encodeComponent(barcode)}');
      if (!mounted) return;
      setState(() => itemId = item['item_id'] as int);
      showToast(context, 'Found ${item['name']}', isError: false);
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    }
  }

  Future<void> submit(bool count) async {
    if (itemId == null || quantity.text.isEmpty || reason.text.trim().isEmpty) {
      showToast(context, 'Choose a product, quantity, and reason',
          isError: true);
      return;
    }
    setState(() => saving = true);
    try {
      await ApiClient.call('POST', count ? '/stock/count' : '/stock/adjust', {
        'item_id': itemId,
        count ? 'counted_qty' : 'quantity': int.parse(quantity.text),
        'reason': reason.text.trim()
      });
      if (!mounted) return;
      showToast(context, count ? 'Stock count saved' : 'Adjustment saved',
          isError: false);
      quantity.clear();
      reason.clear();
      await load();
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedItem = itemId == null
        ? null
        : items.cast<Map?>().firstWhere(
              (item) => item?['item_id'] == itemId,
              orElse: () => null,
            );
    final itemOptions = <int, String>{
      for (final item in items)
        item['item_id'] as int:
            '${item['sku']} · ${item['name']} (${item['stock_qty']})',
    };

    return GlassPageScaffold(
      titleText: 'Stock tools',
      actions: [
        IconButton(
          tooltip: 'Scan barcode',
          onPressed: scan,
          icon: const Icon(Icons.qr_code_scanner_rounded),
        ),
      ],
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: GlassCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          GlassSearchableDropdown<int>(
                            value: itemId,
                            label: 'Product',
                            options: itemOptions,
                            onChanged: (v) => setState(() => itemId = v),
                          ),
                          if (selectedItem != null &&
                              (selectedItem['capacity'] as num? ?? 0) > 0) ...[
                            const SizedBox(height: 14),
                            StockCapacityGauge(
                              stockQty:
                                  (selectedItem['stock_qty'] as num?) ?? 0,
                              capacity: (selectedItem['capacity'] as num?) ?? 0,
                            ),
                          ],
                          const SizedBox(height: 14),
                          GlassTextField(
                            controller: quantity,
                            keyboardType: TextInputType.number,
                            label:
                                'Quantity change (adjust) or counted quantity',
                          ),
                          const SizedBox(height: 14),
                          GlassTextField(
                            controller: reason,
                            label: 'Reason (required)',
                          ),
                          const SizedBox(height: 20),
                          GlassButton(
                            loading: saving,
                            onPressed: () => submit(false),
                            child: const Text('Post adjustment'),
                          ),
                          const SizedBox(height: 12),
                          GlassButton(
                            secondary: true,
                            loading: saving,
                            onPressed: () => submit(true),
                            child: const Text('Submit stock count'),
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
}

class _BarcodeScannerPage extends StatelessWidget {
  const _BarcodeScannerPage();
  @override
  Widget build(BuildContext context) => GlassPageScaffold(
        titleText: 'Scan barcode',
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassCard(
            padding: const EdgeInsets.all(8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: MobileScanner(onDetect: (capture) {
                final value = capture.barcodes.isEmpty
                    ? null
                    : capture.barcodes.first.rawValue;
                if (value != null) Navigator.pop(context, value);
              }),
            ),
          ),
        ),
      );
}
