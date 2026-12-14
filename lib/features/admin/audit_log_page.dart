import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/glass_widgets.dart';
import '../../core/ui_feedback.dart';

class AuditLogPage extends StatefulWidget {
  const AuditLogPage({super.key});
  @override
  State<AuditLogPage> createState() => _AuditLogPageState();
}

class _AuditLogPageState extends State<AuditLogPage> {
  List rows = [];
  String? entity, action;
  int page = 0;
  bool loading = true;
  final entities = [
    'users',
    'items',
    'purchase_orders',
    'goods_receipts',
    'stock_movements',
    'settings'
  ];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final params = <String, String>{
        'page': '$page',
        'size': '50',
        if (entity != null) 'entity': entity!,
        if (action != null) 'action': action!
      };
      final result = await ApiClient.call(
          'GET', '/audit?${Uri(queryParameters: params).query}') as List;
      rows = result;
    } catch (e) {
      if (mounted) showToast(context, e, isError: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => GlassPageScaffold(
        titleText: 'Audit log',
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: GlassCard(
                padding: const EdgeInsets.all(14),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: 220,
                      child: GlassDropdown<String?>(
                        value: entity,
                        label: 'Entity',
                        items: [
                          const DropdownMenuItem(
                              value: null, child: Text('All entities')),
                          ...entities.map(
                              (e) => DropdownMenuItem(value: e, child: Text(e)))
                        ],
                        onChanged: (v) {
                          setState(() => entity = v);
                          load();
                        },
                      ),
                    ),
                    SizedBox(
                      width: 220,
                      child: GlassDropdown<String?>(
                        value: action,
                        label: 'Action',
                        items: [
                          const DropdownMenuItem(
                              value: null, child: Text('All actions')),
                          for (final value in [
                            'LOGIN',
                            'LOGIN_FAILED',
                            'LOGIN_BLOCKED',
                            'CREATE',
                            'UPDATE',
                            'DELETE',
                            'REGISTER',
                            'APPROVE_USER',
                          ])
                            DropdownMenuItem(value: value, child: Text(value)),
                        ],
                        onChanged: (v) {
                          setState(() => action = v);
                          load();
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: loading
                  ? ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: 5,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, __) =>
                          const GlassSkeletonCard(height: 76),
                    )
                  : rows.isEmpty
                      ? const GlassEmptyState(
                          icon: Icons.manage_search_rounded,
                          title: 'No audit events found',
                          subtitle: 'Try another entity or action filter.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                          itemCount: rows.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final r = rows[index] as Map;
                            final act = '${r['action'] ?? ''}';
                            final color = act.contains('FAIL') ||
                                    act.contains('BLOCK') ||
                                    act == 'DELETE'
                                ? AppTheme.errorCoral
                                : act == 'CREATE' || act == 'APPROVE_USER'
                                    ? AppTheme.successGreen
                                    : AppTheme.infoTeal;
                            return GlassCard(
                              enableBlur: false,
                              padding: const EdgeInsets.all(14),
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Row(
                                  children: [
                                    GlassChip(label: act, color: color),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${r['entity'] ?? ''}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    '${r['username'] ?? 'system'} · ${r['details'] ?? ''}',
                                    style: TextStyle(
                                      color: AppTheme.textSecondary(context),
                                    ),
                                  ),
                                ),
                                trailing: Text(
                                  '${r['created_at'] ?? ''}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppTheme.textMuted(context),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: page > 0
                        ? () {
                            setState(() => page--);
                            load();
                          }
                        : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Text('Page ${page + 1}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  IconButton(
                    onPressed: rows.length == 50
                        ? () {
                            setState(() => page++);
                            load();
                          }
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
