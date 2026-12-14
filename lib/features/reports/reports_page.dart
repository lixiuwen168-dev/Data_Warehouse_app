import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/glass_widgets.dart';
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
      if (mounted) showToast(context, e, isError: true);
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
    if (mounted) showToast(context, 'CSV copied to clipboard', isError: false);
  }

  @override
  void dispose() {
    from.dispose();
    to.dispose();
    itemId.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GlassPageScaffold(
        titleText: 'Reports',
        actions: [
          IconButton(
            tooltip: 'Copy CSV',
            onPressed: rows.isEmpty ? null : copyCsv,
            icon: const Icon(Icons.download_rounded),
          ),
        ],
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: GlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GlassDropdown<String>(
                      value: report,
                      label: 'Report type',
                      items: const [
                        DropdownMenuItem(
                            value: 'spend',
                            child: Text('Spend by supplier/category/month')),
                        DropdownMenuItem(
                            value: 'valuation', child: Text('Stock valuation')),
                        DropdownMenuItem(
                            value: 'receipts', child: Text('Receipt history')),
                        DropdownMenuItem(
                            value: 'suppliers',
                            child: Text('Supplier performance')),
                        DropdownMenuItem(
                            value: 'movements',
                            child: Text('Item movement history')),
                      ],
                      onChanged: (v) => setState(() => report = v!),
                    ),
                    if (report == 'spend') ...[
                      const SizedBox(height: 12),
                      GlassDropdown<String>(
                        value: group,
                        label: 'Group by',
                        items: const [
                          DropdownMenuItem(
                              value: 'supplier',
                              child: Text('Group by supplier')),
                          DropdownMenuItem(
                              value: 'category',
                              child: Text('Group by category')),
                          DropdownMenuItem(
                              value: 'month', child: Text('Group by month')),
                        ],
                        onChanged: (v) => setState(() => group = v!),
                      ),
                    ],
                    if (report == 'spend' || report == 'receipts') ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: GlassTextField(
                              controller: from,
                              label: 'From YYYY-MM-DD',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GlassTextField(
                              controller: to,
                              label: 'To YYYY-MM-DD',
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (report == 'movements') ...[
                      const SizedBox(height: 12),
                      GlassTextField(
                        controller: itemId,
                        keyboardType: TextInputType.number,
                        label: 'Item ID',
                      ),
                    ],
                    const SizedBox(height: 14),
                    GlassButton(
                      loading: loading,
                      onPressed: load,
                      child: const Text('Run report'),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: loading
                  ? ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: 4,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (_, __) =>
                          const GlassSkeletonCard(height: 82),
                    )
                  : rows.isEmpty
                      ? const GlassEmptyState(
                          icon: Icons.bar_chart_rounded,
                          title: 'No report data yet',
                          subtitle: 'Choose filters and run a report above.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                          itemCount: rows.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final r = rows[index] as Map;
                            return AnimatedEntry(
                              index: index,
                              child: GlassCard(
                                enableBlur: false,
                                padding: const EdgeInsets.all(14),
                                child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    '${r.values.first}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                  subtitle: Text(
                                    r.entries
                                        .skip(1)
                                        .map((e) => '${e.key}: ${e.value}')
                                        .join(' · '),
                                    style: TextStyle(
                                      color: AppTheme.textSecondary(context),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      );
}
