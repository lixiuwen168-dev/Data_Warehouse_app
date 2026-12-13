import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/api_client.dart';
import '../../core/ui_feedback.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  String report = 'spend', group = 'supplier';
  List rows = [];
  bool loading = false;
  final from = TextEditingController(),
      to = TextEditingController(),
      itemId = TextEditingController();
  Future<void> load() async {
    setState(() => loading = true);
    try {
      final params = <String, String>{
        if (from.text.isNotEmpty) 'from': from.text,
        if (to.text.isNotEmpty) 'to': to.text,
        if (report == 'spend') 'group': group
      };
      final suffix =
          params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
      final path = switch (report) {
        'valuation' => '/reports/stock-valuation',
        'receipts' => '/reports/receipts$suffix',
        'suppliers' => '/reports/suppliers',
        'movements' => '/reports/movements/${itemId.text}',
        _ => '/reports/spend$suffix'
      };
      rows = await ApiClient.call('GET', path) as List;
    } catch (e) {
      if (mounted) showToast(context, e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String _csvCell(Object? value) {
    final escaped = '${value ?? ''}'.replaceAll('"', '""');
    return '"$escaped"';
  }

  Future<void> copyCsv() async {
    if (rows.isEmpty) return;
    final cols = (rows.first as Map).keys.toList();
    final csv = [
      cols.map(_csvCell).join(','),
      for (final row in rows) cols.map((c) => _csvCell(row[c])).join(',')
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: csv));
    if (mounted) showToast(context, 'CSV copied to clipboard');
  }

  @override
  void dispose() {
    from.dispose();
    to.dispose();
    itemId.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reports'), actions: [
          IconButton(
              tooltip: 'Copy CSV',
              onPressed: rows.isEmpty ? null : copyCsv,
              icon: const Icon(Icons.download))
        ]),
        body: Column(children: [
          DropdownButton<String>(
              value: report,
              items: const [
                DropdownMenuItem(
                    value: 'spend',
                    child: Text('Spend by supplier/category/month')),
                DropdownMenuItem(
                    value: 'valuation', child: Text('Stock valuation')),
                DropdownMenuItem(
                    value: 'receipts', child: Text('Receipt history')),
                DropdownMenuItem(
                    value: 'suppliers', child: Text('Supplier performance')),
                DropdownMenuItem(
                    value: 'movements', child: Text('Item movement history')),
              ],
              onChanged: (v) => setState(() => report = v!)),
          if (report == 'spend')
            DropdownButton<String>(
                value: group,
                items: const [
                  DropdownMenuItem(
                      value: 'supplier', child: Text('Group by supplier')),
                  DropdownMenuItem(
                      value: 'category', child: Text('Group by category')),
                  DropdownMenuItem(
                      value: 'month', child: Text('Group by month')),
                ],
                onChanged: (v) => setState(() => group = v!)),
          if (report == 'spend' || report == 'receipts')
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Expanded(
                      child: TextField(
                          controller: from,
                          decoration: const InputDecoration(
                              labelText: 'From YYYY-MM-DD'))),
                  Expanded(
                      child: TextField(
                          controller: to,
                          decoration: const InputDecoration(
                              labelText: 'To YYYY-MM-DD')))
                ])),
          if (report == 'movements')
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextField(
                    controller: itemId,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Item ID'))),
          FilledButton(
              onPressed: loading ? null : load,
              child: const Text('Run report')),
          Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : rows.isEmpty
                      ? const Center(child: Text('Run a report to see results'))
                      : ListView(children: [
                          for (final r in rows)
                            Card(
                                child: ListTile(
                                    title: Text('${(r as Map).values.first}'),
                                    subtitle: Text(r.entries
                                        .skip(1)
                                        .map((e) => '${e.key}: ${e.value}')
                                        .join(' · '))))
                        ])),
        ]),
      );
}
