import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/api_client.dart';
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
      if (mounted) showToast(context, e);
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
      showToast(context, 'Found ${item['name']}');
    } catch (e) {
      if (mounted) showToast(context, e);
    }
  }

  Future<void> submit(bool count) async {
    if (itemId == null || quantity.text.isEmpty || reason.text.trim().isEmpty) {
      showToast(context, 'Choose a product, quantity, and reason');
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
      showToast(context, count ? 'Stock count saved' : 'Adjustment saved');
      quantity.clear();
      reason.clear();
      await load();
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Stock tools'), actions: [
        IconButton(
            tooltip: 'Scan barcode',
            onPressed: scan,
            icon: const Icon(Icons.qr_code_scanner))
      ]),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(18), children: [
              DropdownButtonFormField<int>(
                  initialValue: itemId,
                  decoration: const InputDecoration(labelText: 'Product'),
                  items: [
                    for (final item in items)
                      DropdownMenuItem(
                          value: item['item_id'] as int,
                          child: Text(
                              '${item['sku']} · ${item['name']} (${item['stock_qty']})'))
                  ],
                  onChanged: (v) => setState(() => itemId = v)),
              TextField(
                  controller: quantity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText:
                          'Quantity change (adjust) or counted quantity')),
              TextField(
                  controller: reason,
                  decoration:
                      const InputDecoration(labelText: 'Reason (required)')),
              const SizedBox(height: 18),
              FilledButton(
                  onPressed: saving ? null : () => submit(false),
                  child: const Text('Post adjustment')),
              OutlinedButton(
                  onPressed: saving ? null : () => submit(true),
                  child: const Text('Submit stock count'))
            ]));
}

class _BarcodeScannerPage extends StatelessWidget {
  const _BarcodeScannerPage();
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Scan barcode')),
      body: MobileScanner(onDetect: (capture) {
        final value =
            capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
        if (value != null) Navigator.pop(context, value);
      }));
}
