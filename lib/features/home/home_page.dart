import 'package:flutter/material.dart';

import 'widgets/home_header.dart';
import 'widgets/home_overview_grid.dart';
import 'widgets/home_section_title.dart';

import '../../core/api_client.dart';
import '../../core/app_preferences.dart';
import '../../core/ui_feedback.dart';
import '../auth/login_page.dart';
import '../entities/entity_list_page.dart';
import '../entities/entity_form_page.dart';
import '../account/profile_page.dart';
import '../admin/admin_accounts_page.dart';
import '../admin/permission_matrix_page.dart';
import '../admin/audit_log_page.dart';
import '../reports/reports_page.dart';
import '../inventory/stock_tools_page.dart';
import '../admin/import_page.dart';
import '../admin/settings_page.dart';

class HomePage extends StatefulWidget {
  final String user;
  final String role;

  const HomePage(this.user, this.role, {super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _suppliers = [];
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _summary = {};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<List<Map<String, dynamic>>> _loadRows(String entity) async {
    if (!ApiClient.can(entity, 'r')) return [];
    return ApiClient.listRows('/$entity?page=0&size=200');
  }

  Future<void> _refresh() async {
    if (ApiClient.metadata['entities'] == null) {
      setState(() {
        _loading = false;
        _error = 'Sign in to load your warehouse dashboard.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        _loadRows('items'),
        _loadRows('purchase_orders'),
        _loadRows('suppliers'),
        ApiClient.call('GET', '/dashboard'),
      ]);
      _items = List<Map<String, dynamic>>.from(results[0] as List);
      _orders = List<Map<String, dynamic>>.from(results[1] as List);
      _suppliers = List<Map<String, dynamic>>.from(results[2] as List);
      _summary = Map<String, dynamic>.from(results[3] as Map);
    } catch (error) {
      _error = '$error';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _lowStockItems => _items.where((item) {
        final current = item['stock_qty'];
        final reorder = item['reorder_level'];
        return current is num && reorder is num && current <= reorder;
      }).toList();

  List<Map<String, dynamic>> get _recentOrders {
    final orders = [..._orders];
    orders.sort((a, b) => '${b['order_date']}'.compareTo('${a['order_date']}'));
    return orders.take(4).toList();
  }

  void _openEntity(String entity) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EntityListPage(entity)),
    );
  }

  Future<void> _addProduct() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const EntityFormPage('items', null)),
    );
    if (saved == true && mounted) await _refresh();
  }

  Future<void> _suggestReorder() async {
    try {
      final result =
          await ApiClient.call('POST', '/orders/suggest-reorder', {}) as List;
      if (!mounted) return;
      showToast(context, 'Created ${result.length} draft order(s)');
      await _refresh();
    } catch (error) {
      if (mounted) showToast(context, error);
    }
  }

  void _logout() {
    ApiClient.token = null;
    ApiClient.roleName = null;
    ApiClient.metadata = {};
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final compactAppBar = MediaQuery.sizeOf(context).width < 900;
    final readableEntities = [
      for (final entity in (ApiClient.metadata['entities'] as List? ?? []))
        if (ApiClient.can(entity['name'], 'r')) entity['name'] as String,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          AppPreferences.text('Warehouse'),
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (compactAppBar) ...[
            if (ApiClient.can('items', 'c'))
              IconButton(
                tooltip: 'Add product',
                onPressed: _addProduct,
                icon: const Icon(Icons.add_box_outlined),
              ),
            PopupMenuButton<String>(
              tooltip: 'More actions',
              icon: const Icon(Icons.more_vert),
              itemBuilder: (_) => _compactMenuItems(),
              onSelected: _onCompactMenuSelected,
            ),
          ] else ...[
            if (ApiClient.can('items', 'c'))
              IconButton(
                tooltip: 'Add product',
                onPressed: _addProduct,
                icon: const Icon(Icons.add_box_outlined),
              ),
            IconButton(
              tooltip: 'My profile',
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const ProfilePage())),
              icon: const Icon(Icons.account_circle_outlined),
            ),
            if (ApiClient.roleName == 'Admin')
              PopupMenuButton<String>(
                tooltip: 'Administration',
                onSelected: (value) {
                  final page = switch (value) {
                    'accounts' => const AdminAccountsPage(),
                    'permissions' => const PermissionMatrixPage(),
                    'import' => const ImportPage(),
                    'audit' => const AuditLogPage(),
                    'reports' => const ReportsPage(),
                    'settings' => const SettingsPage(),
                    _ => const StockToolsPage(),
                  };
                  Navigator.push(
                      context, MaterialPageRoute(builder: (_) => page));
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'accounts', child: Text('Account approvals')),
                  PopupMenuItem(
                      value: 'permissions', child: Text('Permission matrix')),
                  PopupMenuItem(value: 'audit', child: Text('Audit log')),
                  PopupMenuItem(value: 'reports', child: Text('Reports')),
                  PopupMenuItem(value: 'stock', child: Text('Stock tools')),
                  PopupMenuItem(value: 'import', child: Text('CSV import')),
                  PopupMenuItem(
                      value: 'settings', child: Text('Purchasing settings')),
                ],
                icon: const Icon(Icons.admin_panel_settings_outlined),
              ),
            if (ApiClient.roleName == 'Auditor')
              IconButton(
                  tooltip: 'Audit log',
                  icon: const Icon(Icons.manage_search),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const AuditLogPage()))),
            if (ApiClient.roleName == 'Approver' ||
                ApiClient.roleName == 'Purchasing Manager')
              Badge(
                  isLabelVisible:
                      (_summary['awaiting_approval'] as num? ?? 0) > 0,
                  label: Text('${_summary['awaiting_approval'] ?? 0}'),
                  child: IconButton(
                      tooltip: 'Awaiting approval',
                      icon: const Icon(Icons.approval_outlined),
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const EntityListPage(
                                  'purchase_orders',
                                  initialStatus: 'Pending Approval'))))),
            if (['Admin', 'Warehouse Manager', 'Warehouse Clerk']
                .contains(ApiClient.roleName))
              IconButton(
                  tooltip: 'Stock tools',
                  icon: const Icon(Icons.inventory_outlined),
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const StockToolsPage()))),
            if (['Admin', 'Purchasing Manager', 'Auditor']
                .contains(ApiClient.roleName))
              IconButton(
                  tooltip: 'Reports',
                  icon: const Icon(Icons.bar_chart),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const ReportsPage()))),
            if (ApiClient.can('purchase_orders', 'c'))
              IconButton(
                  tooltip: 'Suggest reorder',
                  icon: const Icon(Icons.shopping_cart_checkout),
                  onPressed: _suggestReorder),
            IconButton(
                tooltip: 'Toggle dark mode',
                onPressed: AppPreferences.toggleTheme,
                icon: const Icon(Icons.dark_mode_outlined)),
            IconButton(
                tooltip: 'English / Khmer',
                onPressed: AppPreferences.toggleLocale,
                icon: const Icon(Icons.language)),
            IconButton(
              tooltip: 'Refresh dashboard',
              onPressed: _loading ? null : _refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              tooltip: 'Sign out',
              onPressed: _logout,
              icon: const Icon(Icons.logout_rounded),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      body: _dashboardBody(readableEntities),
    );
  }

  List<PopupMenuEntry<String>> _compactMenuItems() {
    final entries = <PopupMenuEntry<String>>[
      const PopupMenuItem(value: 'profile', child: Text('My profile')),
    ];
    if (ApiClient.roleName == 'Admin') {
      entries.addAll(const [
        PopupMenuDivider(),
        PopupMenuItem(value: 'accounts', child: Text('Account approvals')),
        PopupMenuItem(value: 'permissions', child: Text('Permission matrix')),
        PopupMenuItem(value: 'audit', child: Text('Audit log')),
        PopupMenuItem(value: 'reports', child: Text('Reports')),
        PopupMenuItem(value: 'stock', child: Text('Stock tools')),
        PopupMenuItem(value: 'import', child: Text('CSV import')),
        PopupMenuItem(value: 'settings', child: Text('Purchasing settings')),
      ]);
    } else {
      if (ApiClient.roleName == 'Auditor') {
        entries
            .add(const PopupMenuItem(value: 'audit', child: Text('Audit log')));
      }
      if (['Approver', 'Purchasing Manager'].contains(ApiClient.roleName)) {
        entries.add(PopupMenuItem(
          value: 'approval',
          child:
              Text('Awaiting approval (${_summary['awaiting_approval'] ?? 0})'),
        ));
      }
      if (['Warehouse Manager', 'Warehouse Clerk']
          .contains(ApiClient.roleName)) {
        entries.add(
            const PopupMenuItem(value: 'stock', child: Text('Stock tools')));
      }
      if (['Purchasing Manager', 'Auditor'].contains(ApiClient.roleName)) {
        entries
            .add(const PopupMenuItem(value: 'reports', child: Text('Reports')));
      }
    }
    if (ApiClient.can('purchase_orders', 'c')) {
      entries.add(const PopupMenuItem(
          value: 'reorder', child: Text('Suggest reorder')));
    }
    entries.addAll(const [
      PopupMenuDivider(),
      PopupMenuItem(value: 'theme', child: Text('Toggle dark mode')),
      PopupMenuItem(value: 'language', child: Text('English / Khmer')),
      PopupMenuItem(value: 'refresh', child: Text('Refresh dashboard')),
      PopupMenuItem(value: 'logout', child: Text('Sign out')),
    ]);
    return entries;
  }

  void _onCompactMenuSelected(String action) {
    final page = switch (action) {
      'profile' => const ProfilePage(),
      'accounts' => const AdminAccountsPage(),
      'permissions' => const PermissionMatrixPage(),
      'audit' => const AuditLogPage(),
      'reports' => const ReportsPage(),
      'stock' => const StockToolsPage(),
      'import' => const ImportPage(),
      'settings' => const SettingsPage(),
      'approval' => const EntityListPage('purchase_orders',
          initialStatus: 'Pending Approval'),
      _ => null,
    };
    if (page != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));
      return;
    }
    switch (action) {
      case 'reorder':
        _suggestReorder();
      case 'theme':
        AppPreferences.toggleTheme();
      case 'language':
        AppPreferences.toggleLocale();
      case 'refresh':
        if (!_loading) _refresh();
      case 'logout':
        _logout();
    }
  }

  Widget _dashboardBody(List<String> readableEntities) => LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1100;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HomeHeader(user: widget.user, role: widget.role),
                        const SizedBox(height: 20),
                        if (_loading) const LinearProgressIndicator(),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          _errorCard(_error!),
                        ],
                        const SizedBox(height: 16),
                        HomeSectionTitle(
                          'Overview',
                          subtitle: 'Your warehouse at a glance',
                        ),
                        const SizedBox(height: 12),
                        _buildOverviewGrid(),
                        const SizedBox(height: 24),
                        HomeSectionTitle(
                          'Quick access',
                          subtitle: 'Open a workspace',
                          trailing: readableEntities.length > 4
                              ? TextButton(
                                  onPressed: () =>
                                      _showAllEntities(readableEntities),
                                  child: const Text('See all'),
                                )
                              : null,
                        ),
                        const SizedBox(height: 12),
                        _quickAccess(readableEntities),
                        const SizedBox(height: 24),
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _lowStockPanel()),
                              const SizedBox(width: 20),
                              Expanded(child: _recentOrdersPanel()),
                            ],
                          )
                        else ...[
                          _lowStockPanel(),
                          const SizedBox(height: 24),
                          _recentOrdersPanel(),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );

  Widget _lowStockPanel() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeSectionTitle(
            'Low stock',
            subtitle: 'Items at or below their reorder level',
            trailing: Badge(
              isLabelVisible: (_summary['low_stock'] as num? ?? 0) > 0,
              label: Text('${_summary['low_stock'] ?? 0}'),
              child: TextButton(
                onPressed: ApiClient.can('items', 'r')
                    ? () => _openEntity('items')
                    : null,
                child: Text(AppPreferences.text('Products')),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _lowStockSection(),
        ],
      );

  Widget _recentOrdersPanel() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeSectionTitle(
            'Recent purchase orders',
            subtitle: 'Latest activity',
            trailing: TextButton(
              onPressed: ApiClient.can('purchase_orders', 'r')
                  ? () => _openEntity('purchase_orders')
                  : null,
              child: const Text('View all'),
            ),
          ),
          const SizedBox(height: 12),
          _recentOrdersSection(),
        ],
      );

  Widget _buildOverviewGrid() => HomeOverviewGrid(
        metrics: [
          OverviewMetric(
            label: 'Inventory items',
            value: _loading ? '—' : '${_items.length}',
            icon: Icons.inventory_2_outlined,
            color: const Color(0xFF5265CF),
            onTap:
                ApiClient.can('items', 'r') ? () => _openEntity('items') : null,
          ),
          OverviewMetric(
            label: 'Low stock',
            value: _loading ? '—' : '${_summary['low_stock'] ?? 0}',
            icon: Icons.warning_amber_rounded,
            color: const Color(0xFFE69A35),
            onTap:
                ApiClient.can('items', 'r') ? () => _openEntity('items') : null,
          ),
          OverviewMetric(
            label: 'Open orders',
            value: _loading ? '—' : '${_summary['open_orders'] ?? 0}',
            icon: Icons.receipt_long_outlined,
            color: const Color(0xFF2A9D8F),
            onTap: ApiClient.can('purchase_orders', 'r')
                ? () => _openEntity('purchase_orders')
                : null,
          ),
          OverviewMetric(
            label: 'Suppliers',
            value: _loading ? '—' : '${_suppliers.length}',
            icon: Icons.local_shipping_outlined,
            color: const Color(0xFF8A5BC7),
            onTap: ApiClient.can('suppliers', 'r')
                ? () => _openEntity('suppliers')
                : null,
          ),
          OverviewMetric(
            label: 'Awaiting approval',
            value: '${_summary['awaiting_approval'] ?? 0}',
            icon: Icons.pending_actions,
            color: const Color(0xFFE69A35),
          ),
          OverviewMetric(
            label: 'Overdue deliveries',
            value: '${_summary['overdue_deliveries'] ?? 0}',
            icon: Icons.event_busy_outlined,
            color: const Color(0xFFE05A5A),
          ),
          OverviewMetric(
            label: 'Stock value',
            value: '${_summary['stock_value'] ?? 0}',
            icon: Icons.payments_outlined,
            color: const Color(0xFF2A9D8F),
          ),
          OverviewMetric(
            label: 'Spend this month',
            value: '${_summary['spend_month'] ?? 0}',
            icon: Icons.trending_up,
            color: const Color(0xFF8A5BC7),
          ),
        ],
      );

  Widget _quickAccess(List<String> entities) {
    final preferred = [
      'items',
      'purchase_orders',
      'goods_receipts',
      'suppliers',
    ];
    final available = preferred.where(entities.contains).toList();
    if (available.isEmpty) {
      return _emptyCard('No workspaces are available for this account.');
    }
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final entity in available)
          ActionChip(
            avatar: Icon(_entityIcon(entity), size: 18),
            label: Text(_label(entity)),
            onPressed: () => _openEntity(entity),
            backgroundColor: Theme.of(context).colorScheme.surface,
            side: const BorderSide(color: Color(0xFFE5E8EF)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
      ],
    );
  }

  Widget _lowStockSection() {
    if (_loading) return _loadingCard();
    final items = _lowStockItems;
    if (items.isEmpty) {
      return _emptyCard('Everything is above its reorder level.');
    }
    return _surfaceCard(
      Column(
        children: [
          for (final item in items.take(5))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFFFF2DD),
                child: Icon(
                  Icons.inventory_2_outlined,
                  color: Color(0xFFE69A35),
                  size: 20,
                ),
              ),
              title: Text(
                '${item['name'] ?? item['sku'] ?? 'Unnamed item'}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('SKU ${item['sku'] ?? '—'}'),
              trailing: Text(
                '${item['stock_qty']} / ${item['reorder_level']}',
                style: const TextStyle(
                  color: Color(0xFFB56B13),
                  fontWeight: FontWeight.w800,
                ),
              ),
              onTap: () => _openEntity('items'),
            ),
        ],
      ),
    );
  }

  Widget _recentOrdersSection() {
    if (!ApiClient.can('purchase_orders', 'r')) {
      return _emptyCard(
          'Purchase order access is not available for this role.');
    }
    if (_loading) return _loadingCard();
    final orders = _recentOrders;
    if (orders.isEmpty) return _emptyCard('No purchase orders yet.');
    return _surfaceCard(
      Column(
        children: [
          for (final order in orders)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFE8EBFF),
                child: Icon(Icons.receipt_long, color: Color(0xFF5265CF)),
              ),
              title: Text(
                'PO-${order['po_id']}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('${order['order_date'] ?? 'No date'}'),
              trailing: _statusPill('${order['status'] ?? 'Unknown'}'),
              onTap: () => _openEntity('purchase_orders'),
            ),
        ],
      ),
    );
  }

  Widget _statusPill(String status) {
    final color = switch (status) {
      'Received' => const Color(0xFF25845A),
      'Cancelled' => const Color(0xFF737B8C),
      'Partially Received' => const Color(0xFFB77818),
      'Ordered' => const Color(0xFF5265CF),
      _ => const Color(0xFF727C8F),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _surfaceCard(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE9ECF2)),
        ),
        child: child,
      );

  Widget _emptyCard(String message) => _surfaceCard(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 22),
          child: Center(
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
        ),
      );

  Widget _loadingCard() => _surfaceCard(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );

  Widget _errorCard(String message) => _surfaceCard(
        ListTile(
          leading:
              const Icon(Icons.cloud_off_outlined, color: Colors.redAccent),
          title: const Text('Dashboard data could not be loaded'),
          subtitle: Text(message),
          trailing: IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ),
      );

  void _showAllEntities(List<String> entities) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final entity in entities)
              ListTile(
                leading: Icon(_entityIcon(entity)),
                title: Text(_label(entity)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(context);
                  _openEntity(entity);
                },
              ),
          ],
        ),
      ),
    );
  }

  String _label(String entity) {
    if (entity == 'items') return AppPreferences.text('Products');
    return AppPreferences.text(entity
        .split('_')
        .map((part) => part.isEmpty
            ? part
            : '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' '));
  }

  IconData _entityIcon(String entity) => switch (entity) {
        'items' => Icons.inventory_2_outlined,
        'purchase_orders' => Icons.receipt_long_outlined,
        'purchase_order_items' => Icons.list_alt_rounded,
        'goods_receipts' => Icons.move_to_inbox_outlined,
        'suppliers' => Icons.local_shipping_outlined,
        'employees' => Icons.people_outline_rounded,
        'categories' => Icons.category_outlined,
        'users' => Icons.manage_accounts_outlined,
        'roles' => Icons.admin_panel_settings_outlined,
        'permissions' => Icons.key_outlined,
        _ => Icons.folder_outlined,
      };
}
