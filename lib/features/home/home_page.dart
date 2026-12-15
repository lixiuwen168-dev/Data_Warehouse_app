import 'package:flutter/material.dart';

import 'widgets/home_header.dart';
import 'widgets/home_overview_grid.dart';
import 'widgets/home_section_title.dart';

import '../../core/api_client.dart';
import '../../core/app_preferences.dart';
import '../../core/app_theme.dart';
import '../../core/glass_widgets.dart';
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
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Sign in to load your warehouse dashboard.';
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        _loadRows('items'),
        _loadRows('purchase_orders'),
        ApiClient.call('GET', '/dashboard'),
      ]);
      _items = List<Map<String, dynamic>>.from(results[0] as List);
      _orders = List<Map<String, dynamic>>.from(results[1] as List);
      _summary = Map<String, dynamic>.from(results[2] as Map);
    } catch (error) {
      _error = '$error';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _lowStockItems => _items.where((item) {
        final current = _tryNum(item['stock_qty']);
        final reorder = _tryNum(item['reorder_level']);
        return current != null && reorder != null && current <= reorder;
      }).toList();

  num? _tryNum(Object? value) {
    if (value is num) return value;
    return num.tryParse('${value ?? ''}');
  }

  List<Map<String, dynamic>> get _recentOrders {
    final orders = [..._orders];
    orders.sort((a, b) => '${b['order_date']}'.compareTo('${a['order_date']}'));
    return orders.take(4).toList();
  }

  void _openEntity(String entity, {String? initialStatus}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EntityListPage(entity, initialStatus: initialStatus),
      ),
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
      showToast(
        context,
        'Created ${result.length} draft order(s)',
        isError: false,
      );
      await _refresh();
    } catch (error) {
      if (mounted) showToast(context, error, isError: true);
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

  num _numVal(Object? v) {
    if (v is num) return v;
    return num.tryParse('${v ?? 0}') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isPhone = width < 600;
    final dark = AppTheme.isDark(context);

    final readableEntities = [
      for (final entity in (ApiClient.metadata['entities'] as List? ?? []))
        if (ApiClient.can(entity['name'], 'r')) entity['name'] as String,
    ];

    final sidebarItems = _buildSidebarItems(readableEntities);

    return GlassPageScaffold(
      title: Text(
        AppPreferences.text('Warehouse'),
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      actions: [
        if (ApiClient.can('items', 'c'))
          IconButton(
            tooltip: 'Add product',
            onPressed: _addProduct,
            icon: const Icon(Icons.add_box_outlined),
          ),
        if (ApiClient.roleName == 'Approver' ||
            ApiClient.roleName == 'Purchasing Manager')
          Badge(
            isLabelVisible: _numVal(_summary['awaiting_approval']) > 0,
            label: Text('${_summary['awaiting_approval'] ?? 0}'),
            child: IconButton(
              tooltip: 'Awaiting approval',
              icon: const Icon(Icons.approval_outlined),
              onPressed: () => _openEntity(
                'purchase_orders',
                initialStatus: 'Pending Approval',
              ),
            ),
          ),
        if (ApiClient.can('purchase_orders', 'c'))
          IconButton(
            tooltip: 'Suggest reorder',
            icon: const Icon(Icons.shopping_cart_checkout_rounded),
            onPressed: _suggestReorder,
          ),
        IconButton(
          tooltip: 'Toggle light / dark glass',
          onPressed: AppPreferences.toggleTheme,
          icon: Icon(
            dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
        ),
        IconButton(
          tooltip: 'English / Khmer',
          onPressed: AppPreferences.toggleLocale,
          icon: const Icon(Icons.language_rounded),
        ),
        IconButton(
          tooltip: 'Refresh dashboard',
          onPressed: _loading ? null : _refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
        if (isPhone)
          PopupMenuButton<String>(
            tooltip: 'More actions',
            icon: const Icon(Icons.more_vert_rounded),
            itemBuilder: (_) => _compactMenuItems(),
            onSelected: _onCompactMenuSelected,
          )
        else
          IconButton(
            tooltip: 'Sign out',
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded),
          ),
        const SizedBox(width: 6),
      ],
      bottomNavigationBar: isPhone
          ? GlassBottomNav(
              currentIndex: 0,
              items: const [
                (icon: Icons.dashboard_rounded, label: 'Home'),
                (icon: Icons.receipt_long_outlined, label: 'Orders'),
                (icon: Icons.move_to_inbox_outlined, label: 'Receiving'),
                (icon: Icons.inventory_2_outlined, label: 'Products'),
                (icon: Icons.grid_view_rounded, label: 'More'),
              ],
              onTap: (index) {
                switch (index) {
                  case 0:
                    _refresh();
                  case 1:
                    if (readableEntities.contains('purchase_orders')) {
                      _openEntity('purchase_orders');
                    } else {
                      _showAllEntities(readableEntities);
                    }
                  case 2:
                    if (readableEntities.contains('goods_receipts')) {
                      _openEntity('goods_receipts');
                    } else {
                      _showAllEntities(readableEntities);
                    }
                  case 3:
                    if (readableEntities.contains('items')) {
                      _openEntity('items');
                    } else {
                      _showAllEntities(readableEntities);
                    }
                  case 4:
                    _showMoreSheet(readableEntities);
                }
              },
            )
          : null,
      body: isPhone
          ? _dashboardBody(readableEntities, isPhone: true)
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GlassSidebar(
                  title: AppPreferences.text('Warehouse'),
                  subtitle: widget.role,
                  selectedIndex: 0,
                  items: sidebarItems,
                  footer: ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: const Icon(Icons.account_circle_outlined),
                    title: Text(
                      widget.user,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(AppPreferences.text('My profile')),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ProfilePage()),
                    ),
                  ),
                ),
                Expanded(
                  child: _dashboardBody(readableEntities, isPhone: false),
                ),
              ],
            ),
    );
  }

  List<({IconData icon, String label, String? badge, VoidCallback onTap})>
      _buildSidebarItems(List<String> readableEntities) {
    final items =
        <({IconData icon, String label, String? badge, VoidCallback onTap})>[
      (
        icon: Icons.dashboard_rounded,
        label: AppPreferences.text('Overview'),
        badge: null,
        onTap: () => _refresh(),
      ),
    ];

    for (final entity in readableEntities) {
      String? badge;
      if (entity == 'purchase_orders' &&
          _numVal(_summary['awaiting_approval']) > 0) {
        badge = '${_summary['awaiting_approval']}';
      }
      items.add((
        icon: _entityIcon(entity),
        label: _label(entity),
        badge: badge,
        onTap: () => _openEntity(entity),
      ));
    }

    if (['Admin', 'Warehouse Manager', 'Warehouse Clerk']
        .contains(ApiClient.roleName)) {
      items.add((
        icon: Icons.inventory_outlined,
        label: 'Stock tools',
        badge: null,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const StockToolsPage()),
        ),
      ));
    }
    if (['Admin', 'Purchasing Manager', 'Auditor']
        .contains(ApiClient.roleName)) {
      items.add((
        icon: Icons.bar_chart_rounded,
        label: 'Reports',
        badge: null,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ReportsPage()),
        ),
      ));
    }
    if (ApiClient.roleName == 'Admin' || ApiClient.roleName == 'Auditor') {
      items.add((
        icon: Icons.manage_search_rounded,
        label: 'Audit log',
        badge: null,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AuditLogPage()),
        ),
      ));
    }
    if (ApiClient.roleName == 'Admin') {
      items.addAll([
        (
          icon: Icons.admin_panel_settings_outlined,
          label: 'Account approvals',
          badge: null,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AdminAccountsPage()),
          ),
        ),
        (
          icon: Icons.key_outlined,
          label: 'Permission matrix',
          badge: null,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PermissionMatrixPage()),
          ),
        ),
        (
          icon: Icons.upload_file_outlined,
          label: 'CSV import',
          badge: null,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ImportPage()),
          ),
        ),
        (
          icon: Icons.tune_rounded,
          label: 'Purchasing settings',
          badge: null,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SettingsPage()),
          ),
        ),
      ]);
    }
    return items;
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
        entries.add(
            const PopupMenuItem(value: 'audit', child: Text('Audit log')));
      }
      if (['Approver', 'Purchasing Manager'].contains(ApiClient.roleName)) {
        entries.add(PopupMenuItem(
          value: 'approval',
          child: Text(
              'Awaiting approval (${_summary['awaiting_approval'] ?? 0})'),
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

  Widget _dashboardBody(
    List<String> readableEntities, {
    required bool isPhone,
  }) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 960;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                isPhone ? 104 : 32,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1360),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HomeHeader(user: widget.user, role: widget.role),
                        const SizedBox(height: 18),
                        if (_loading)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: const LinearProgressIndicator(minHeight: 4),
                            ),
                          ),
                        if (_error != null) ...[
                          _errorCard(_error!),
                          const SizedBox(height: 16),
                        ],
                        const HomeSectionTitle(
                          'Overview',
                          subtitle: 'Live warehouse metrics',
                        ),
                        const SizedBox(height: 12),
                        _buildOverviewGrid(),
                        const SizedBox(height: 26),
                        HomeSectionTitle(
                          'Workspaces',
                          subtitle: 'Modules available for your role',
                          trailing: readableEntities.length > 8
                              ? TextButton(
                                  onPressed: () =>
                                      _showAllEntities(readableEntities),
                                  child: const Text('See all'),
                                )
                              : null,
                        ),
                        const SizedBox(height: 12),
                        _moduleGrid(readableEntities),
                        const SizedBox(height: 26),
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

  Widget _buildOverviewGrid() => HomeOverviewGrid(
        metrics: [
          OverviewMetric(
            label: 'Open orders',
            numericValue: _numVal(_summary['open_orders']),
            icon: Icons.receipt_long_outlined,
            color: AppTheme.infoTeal,
            loading: _loading,
            onTap: ApiClient.can('purchase_orders', 'r')
                ? () => _openEntity('purchase_orders')
                : null,
          ),
          OverviewMetric(
            label: 'Awaiting approval',
            numericValue: _numVal(_summary['awaiting_approval']),
            icon: Icons.pending_actions_rounded,
            color: AppTheme.primaryAmber,
            loading: _loading,
            onTap: ApiClient.can('purchase_orders', 'r')
                ? () => _openEntity(
                      'purchase_orders',
                      initialStatus: 'Pending Approval',
                    )
                : null,
          ),
          OverviewMetric(
            label: 'Low stock',
            numericValue: _numVal(_summary['low_stock']),
            icon: Icons.warning_amber_rounded,
            color: AppTheme.errorCoral,
            loading: _loading,
            onTap: ApiClient.can('items', 'r')
                ? () => _openEntity('items')
                : null,
          ),
          OverviewMetric(
            label: 'Stock value',
            numericValue: _numVal(_summary['stock_value']),
            formattedValue: '${_summary['stock_value'] ?? 0}',
            icon: Icons.payments_outlined,
            color: AppTheme.successGreen,
            loading: _loading,
          ),
        ],
      );

  Widget _moduleGrid(List<String> entities) {
    if (entities.isEmpty) {
      return const GlassEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'No workspaces available',
        subtitle: 'Contact an Administrator to request module permissions.',
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cols = width >= 1000
            ? 4
            : width >= 620
                ? 3
                : 2;

        return GridView.count(
          crossAxisCount: cols,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: width < 420 ? 1.55 : 2.15,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < entities.length; i++)
              AnimatedEntry(
                index: i,
                child: GlassCard(
                  enableBlur: false,
                  onTap: () => _openEntity(entities[i]),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: _entityColor(entities[i])
                              .withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: _entityColor(entities[i])
                                .withValues(alpha: 0.42),
                          ),
                        ),
                        child: Icon(
                          _entityIcon(entities[i]),
                          color: _entityColor(entities[i]),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _label(entities[i]),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _lowStockPanel() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeSectionTitle(
            'Low stock',
            subtitle: 'Items at or below reorder level',
            trailing: Badge(
              isLabelVisible: _numVal(_summary['low_stock']) > 0,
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

  Widget _lowStockSection() {
    if (_loading) return const GlassSkeletonCard(height: 140);
    final items = _lowStockItems;
    if (items.isEmpty) {
      return const GlassEmptyState(
        icon: Icons.check_circle_outline_rounded,
        title: 'Stock levels healthy',
        subtitle: 'Everything is above its reorder level.',
      );
    }
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (var i = 0; i < items.take(5).length; i++) ...[
            if (i > 0) const Divider(height: 18),
            _LowStockRow(
              item: items[i],
              onTap: () => _openEntity('items'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _recentOrdersSection() {
    if (!ApiClient.can('purchase_orders', 'r')) {
      return const GlassEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Purchase orders unavailable',
        subtitle: 'Purchase order access is not enabled for this role.',
      );
    }
    if (_loading) return const GlassSkeletonCard(height: 140);
    final orders = _recentOrders;
    if (orders.isEmpty) {
      return const GlassEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'No purchase orders yet',
        subtitle: 'Orders created by your team will appear here.',
      );
    }
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (var i = 0; i < orders.length; i++) ...[
            if (i > 0) const Divider(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppTheme.infoTeal.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  color: AppTheme.infoTeal,
                ),
              ),
              title: Text(
                '${orders[i]['po_number'] ?? 'PO-${orders[i]['po_id']}'}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${orders[i]['order_date'] ?? 'No date'}',
                style: TextStyle(color: AppTheme.textSecondary(context)),
              ),
              trailing: GlassChip(
                label: '${orders[i]['status'] ?? 'Unknown'}',
                color: AppTheme.statusColor('${orders[i]['status'] ?? ''}'),
              ),
              onTap: () => _openEntity('purchase_orders'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _errorCard(String message) => GlassCard(
        padding: const EdgeInsets.all(12),
        borderColor: AppTheme.errorCoral.withValues(alpha: 0.65),
        child: ListTile(
          leading: const Icon(
            Icons.cloud_off_rounded,
            color: AppTheme.errorCoral,
          ),
          title: const Text(
            'Dashboard data could not be loaded',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(message),
          trailing: IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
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
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            for (final entity in entities)
              ListTile(
                leading: Icon(_entityIcon(entity), color: _entityColor(entity)),
                title: Text(_label(entity)),
                trailing: const Icon(Icons.chevron_right_rounded),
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

  void _showMoreSheet(List<String> entities) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            for (final item in _buildSidebarItems(entities).skip(1))
              ListTile(
                leading: Icon(item.icon),
                title: Text(item.label),
                trailing: item.badge != null
                    ? GlassChip(label: item.badge!, color: AppTheme.primaryAmber)
                    : const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(context);
                  item.onTap();
                },
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(AppPreferences.text('My profile')),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  this.context,
                  MaterialPageRoute(builder: (_) => const ProfilePage()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout_rounded,
                  color: AppTheme.errorCoral),
              title: Text(AppPreferences.text('Sign out')),
              onTap: () {
                Navigator.pop(context);
                _logout();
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

  Color _entityColor(String entity) => switch (entity) {
        'items' => AppTheme.primaryAmber,
        'purchase_orders' => AppTheme.infoTeal,
        'goods_receipts' => AppTheme.successGreen,
        'suppliers' => const Color(0xFFA78BFA),
        'supplier_returns' => AppTheme.errorCoral,
        _ => AppTheme.infoTeal,
      };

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
        'locations' => Icons.warehouse_outlined,
        'item_locations' => Icons.shelves,
        'supplier_items' => Icons.price_change_outlined,
        'supplier_returns' => Icons.assignment_return_outlined,
        'stock_movements' => Icons.swap_vert_rounded,
        'audit_log' => Icons.manage_search_rounded,
        _ => Icons.folder_outlined,
      };
}

class _LowStockRow extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;

  const _LowStockRow({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final stock = _readNum(item['stock_qty']);
    final reorder = _readNum(item['reorder_level']);
    final capacity = _readNum(item['capacity']);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppTheme.errorCoral.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    color: AppTheme.errorCoral,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item['name'] ?? item['sku'] ?? 'Unnamed item'}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'SKU ${item['sku'] ?? '—'} · Reorder at $reorder',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                GlassChip(
                  label: '$stock left',
                  color: AppTheme.errorCoral,
                ),
              ],
            ),
            if (capacity > 0) ...[
              const SizedBox(height: 8),
              StockCapacityGauge(
                stockQty: stock,
                capacity: capacity,
                title: 'Stock / capacity',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

num _readNum(Object? value) {
  if (value is num) return value;
  return num.tryParse('${value ?? ''}') ?? 0;
}
