import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../auth/login_page.dart';
import '../entities/entity_list_page.dart';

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

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<List<Map<String, dynamic>>> _loadRows(String entity) async {
    if (!ApiClient.can(entity, 'r')) return [];
    final result = await ApiClient.call('GET', '/$entity') as List;
    return result.map((row) => Map<String, dynamic>.from(row as Map)).toList();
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
      final results = await Future.wait([
        _loadRows('items'),
        _loadRows('purchase_orders'),
        _loadRows('suppliers'),
      ]);
      _items = results[0];
      _orders = results[1];
      _suppliers = results[2];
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

  List<Map<String, dynamic>> get _openOrders => _orders.where((order) {
        return !['Received', 'Cancelled'].contains(order['status']);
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

  void _logout() {
    ApiClient.token = null;
    ApiClient.metadata = {};
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final readableEntities = [
      for (final entity in (ApiClient.metadata['entities'] as List? ?? []))
        if (ApiClient.can(entity['name'], 'r')) entity['name'] as String,
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F6FA),
        title: const Text(
          'Warehouse',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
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
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            _welcomeCard(),
            const SizedBox(height: 20),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null) ...[
              const SizedBox(height: 12),
              _errorCard(_error!),
            ],
            const SizedBox(height: 16),
            _sectionTitle('Overview', subtitle: 'Your warehouse at a glance'),
            const SizedBox(height: 12),
            _overviewGrid(),
            const SizedBox(height: 24),
            _sectionTitle(
              'Quick access',
              subtitle: 'Open a workspace',
              trailing: readableEntities.length > 4
                  ? TextButton(
                      onPressed: () => _showAllEntities(readableEntities),
                      child: const Text('See all'),
                    )
                  : null,
            ),
            const SizedBox(height: 12),
            _quickAccess(readableEntities),
            const SizedBox(height: 24),
            _sectionTitle(
              'Low stock',
              subtitle: 'Items at or below their reorder level',
              trailing: TextButton(
                onPressed: ApiClient.can('items', 'r')
                    ? () => _openEntity('items')
                    : null,
                child: const Text('Inventory'),
              ),
            ),
            const SizedBox(height: 12),
            _lowStockSection(),
            const SizedBox(height: 24),
            _sectionTitle(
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
        ),
      ),
    );
  }

  Widget _welcomeCard() {
    final firstName = widget.user.trim().split(RegExp(r'\s+')).first;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF273A8A), Color(0xFF5969D8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF3949AB).withOpacity(0.2),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome back, $firstName',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Here is what is happening in your warehouse today.',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.82),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    widget.role,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(
            Icons.inventory_2_rounded,
            color: Colors.white,
            size: 58,
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, {String? subtitle, Widget? trailing}) =>
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1D2433),
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF7B8496),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      );

  Widget _overviewGrid() {
    final metrics = [
      _Metric(
        label: 'Inventory items',
        value: _loading ? '—' : '${_items.length}',
        icon: Icons.inventory_2_outlined,
        color: const Color(0xFF5265CF),
        onTap: ApiClient.can('items', 'r') ? () => _openEntity('items') : null,
      ),
      _Metric(
        label: 'Low stock',
        value: _loading ? '—' : '${_lowStockItems.length}',
        icon: Icons.warning_amber_rounded,
        color: const Color(0xFFE69A35),
        onTap: ApiClient.can('items', 'r') ? () => _openEntity('items') : null,
      ),
      _Metric(
        label: 'Open orders',
        value: _loading ? '—' : '${_openOrders.length}',
        icon: Icons.receipt_long_outlined,
        color: const Color(0xFF2A9D8F),
        onTap: ApiClient.can('purchase_orders', 'r')
            ? () => _openEntity('purchase_orders')
            : null,
      ),
      _Metric(
        label: 'Suppliers',
        value: _loading ? '—' : '${_suppliers.length}',
        icon: Icons.local_shipping_outlined,
        color: const Color(0xFF8A5BC7),
        onTap: ApiClient.can('suppliers', 'r')
            ? () => _openEntity('suppliers')
            : null,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900
            ? 4
            : constraints.maxWidth >= 560
                ? 4
                : 2;
        return GridView.count(
          crossAxisCount: columns,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: constraints.maxWidth < 380 ? 1.35 : 1.55,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [for (final metric in metrics) _metricCard(metric)],
        );
      },
    );
  }

  Widget _metricCard(_Metric metric) => InkWell(
        onTap: metric.onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE9ECF2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: metric.color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(metric.icon, color: metric.color, size: 21),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    metric.value,
                    style: const TextStyle(
                      fontSize: 25,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF20283A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    metric.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF727C8F),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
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
            backgroundColor: Colors.white,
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
      return _emptyCard('Purchase order access is not available for this role.');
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
          color: Colors.white,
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
              style: const TextStyle(color: Color(0xFF727C8F)),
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
          leading: const Icon(Icons.cloud_off_outlined, color: Colors.redAccent),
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

  String _label(String entity) => entity
      .split('_')
      .map((part) => part.isEmpty
          ? part
          : '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');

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

class _Metric {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const _Metric({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
  });
}
