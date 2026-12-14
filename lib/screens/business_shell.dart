import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';
import '../i18n/i18n.dart';
import '../navigation/admin_nav_generated.dart';
import '../navigation/admin_nav_icons.dart';
import 'seller_orders_screen.dart';
import 'seller_onboarding_screen.dart';
import 'advertising_screen.dart';
import 'audit_logs_screen.dart';
import 'customer_segments_screen.dart';
import 'expenses_screen.dart';
import 'menus_screen.dart';
import 'meta_tags_screen.dart';
import 'pos_screen.dart';
import 'product_translations_screen.dart';
import 'profile_screen.dart';
import 'secrets_screen.dart';
import 'seller_shipping_screen.dart';
import 'cms_hero_screen.dart';
import 'cms_pages_screen.dart';
import 'cms_seo_screen.dart';
import 'cms_tiles_screen.dart';
import 'cms_trust_badges_screen.dart';
import 'parity_screens.dart';
import 'dashboard_screen.dart';
import 'campaigns_screen.dart';
import 'catalog_data_screen.dart';
import 'attributes_screen.dart';
import 'customers_screen.dart';
import 'inventory_screen.dart';
import 'notifications_screen.dart';
import 'orders_screen.dart';
import 'payouts_screen.dart';
import 'products_screen.dart';
import 'promotions_screen.dart';
import 'reviews_screen.dart';
import 'shipping_screen.dart';
import 'users_screen.dart';
import 'seller_requests_screen.dart';
import 'seller_stores_screen.dart';
import 'settings_screen.dart';
import 'store_content_screen.dart';

class BusinessShell extends StatefulWidget {
  const BusinessShell({super.key, required this.session});

  final AdminSession session;

  @override
  State<BusinessShell> createState() => _BusinessShellState();
}

class _BusinessShellState extends State<BusinessShell> {
  static const _platformWorkspace = '__platform__';

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _selectedIndex = 0;
  bool _loadingSellerContext = false;
  String? _sellerContextError;
  Map<String, dynamic>? _seller;
  List<Map<String, dynamic>> _stores = [];
  AdminNavSection? _navSection;
  List<AdminNavLink> _navTrail = const <AdminNavLink>[];

  @override
  void initState() {
    super.initState();
    _loadSellerContext();
  }

  Future<void> _loadSellerContext() async {
    setState(() {
      _loadingSellerContext = true;
      _sellerContextError = null;
    });
    try {
      final isAdmin = widget.session.user?.role == 'admin';
      final result = await widget.session.api.get('/api/sellers/me/stores');
      final stores = result is List
          ? result.map(asJsonMap).toList()
          : <Map<String, dynamic>>[];
      Map<String, dynamic>? selected;
      for (final store in stores) {
        if (store['_id']?.toString() == widget.session.sellerStoreId) {
          selected = store;
          break;
        }
      }
      if (!isAdmin) {
        selected ??=
            stores.where((store) => store['status'] == 'approved').isNotEmpty
            ? stores.firstWhere((store) => store['status'] == 'approved')
            : stores.isNotEmpty
            ? stores.first
            : null;
      }

      if (selected == null) {
        await widget.session.selectSellerStore(null);
      } else {
        await widget.session.selectSellerStore(selected['_id']?.toString());
      }
      final seller = selected == null
          ? null
          : asJsonMap(
              await widget.session.api.get(
                '/api/sellers/me',
                query: {'storeId': selected['_id']?.toString() ?? ''},
              ),
            );
      // A legacy customer account can already own a completed store. The API
      // promotes that account to seller while loading its store, so refresh
      // the current-user response before building role-gated tabs such as
      // Products and Orders.
      if (seller != null &&
          ['approved', 'suspended'].contains(seller['status']) &&
          widget.session.user?.role == 'customer') {
        await widget.session.refreshUser();
      }
      if (!mounted) return;
      setState(() {
        _stores = stores;
        _seller = seller;
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _sellerContextError = exception.message);
    } finally {
      if (mounted) setState(() => _loadingSellerContext = false);
    }
  }

  void _sellerUpdated(Map<String, dynamic>? seller) {
    final storeId = seller?['_id']?.toString();
    setState(() {
      _seller = seller;
      if (storeId != null && storeId.isNotEmpty) {
        _stores = [
          for (final store in _stores)
            if (store['_id']?.toString() != storeId) store,
          seller!,
        ];
      }
    });
    if (storeId != null && storeId.isNotEmpty) {
      unawaited(widget.session.selectSellerStore(storeId));
    }
  }

  Future<void> _selectWorkspace(String workspaceId) async {
    await widget.session.selectSellerStore(
      workspaceId == _platformWorkspace ? null : workspaceId,
    );
    await _loadSellerContext();
  }

  String get _navLocale => normalizeLocale(widget.session.user?.language);

  String _navTr(String key, String fallback) =>
      tr(_navLocale, key, fallback: fallback);

  Future<void> _openProfile() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(session: widget.session),
      ),
    );
    if (!mounted) return;
    await widget.session.refreshUser();
    await _loadSellerContext();
  }

  Future<void> _startSellerOnboarding() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SellerOnboardingScreen(
          session: widget.session,
          onCompleted: () async {
            await widget.session.refreshUser();
            await _loadSellerContext();
          },
        ),
      ),
    );
    if (!mounted) return;
    await widget.session.refreshUser();
    await _loadSellerContext();
  }

  Future<void> _createStore() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add a store'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Store name'),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.length < 2) return;
    try {
      final result = asJsonMap(
        await widget.session.api.post(
          '/api/sellers/me/stores',
          body: {'businessName': name},
        ),
      );
      final id = result['_id']?.toString();
      if (id == null || id.isEmpty) return;
      await widget.session.selectSellerStore(id);
      await _loadSellerContext();
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.session.user;
    final isAdmin = user?.role == 'admin';
    final isCustomer = user?.role == 'customer';
    final sellerStatus = _seller?['status']?.toString();
    final sellerApproved = sellerStatus == 'approved';
    final sellerSuspended = sellerStatus == 'suspended';

    final screens = isAdmin
        ? <Widget>[
            DashboardScreen(
              key: ValueKey('dashboard-${widget.session.sellerStoreId}'),
              session: widget.session,
              onNavigate: _navigateDashboard,
              seller: _seller,
              onSellerChanged: _sellerUpdated,
            ),
            OrdersScreen(
              key: ValueKey('orders-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            ProductsScreen(
              key: ValueKey('products-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            SellerStoresScreen(session: widget.session),
            SellerRequestsScreen(session: widget.session),
            _AccountScreen(session: widget.session, onStartOnboarding: _startSellerOnboarding),
            StoreContentScreen(
              key: ValueKey('store-content-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            InventoryScreen(
              key: ValueKey('inventory-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            CustomersScreen(
              key: ValueKey('customers-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            PromotionsScreen(
              key: ValueKey('promotions-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            ReviewsScreen(
              key: ValueKey('reviews-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            NotificationsScreen(
              key: ValueKey('notifications-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            UsersScreen(
              key: ValueKey('users-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            ShippingScreen(
              key: ValueKey('shipping-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            PayoutsScreen(
              key: ValueKey('payouts-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            CampaignsScreen(
              key: ValueKey('campaigns-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            CatalogDataScreen(
              key: ValueKey('catalog-data-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            AttributesScreen(
              key: ValueKey('attributes-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            SettingsScreen(
              key: ValueKey('settings-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
          ]
        : isCustomer || !sellerApproved && !sellerSuspended
        ? <Widget>[
            DashboardScreen(
              session: widget.session,
              onNavigate: _navigateDashboard,
              seller: _seller,
              onSellerChanged: _sellerUpdated,
            ),
            _AccountScreen(session: widget.session, seller: _seller, onStartOnboarding: _startSellerOnboarding),
          ]
        : sellerSuspended
        ? <Widget>[
            DashboardScreen(
              key: ValueKey('dashboard-${widget.session.sellerStoreId}'),
              session: widget.session,
              onNavigate: _selectTab,
              seller: _seller,
              onSellerChanged: _sellerUpdated,
            ),
            OrdersScreen(
              key: ValueKey('orders-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            _AccountScreen(session: widget.session, seller: _seller, onStartOnboarding: _startSellerOnboarding),
          ]
        : <Widget>[
            DashboardScreen(
              key: ValueKey('dashboard-${widget.session.sellerStoreId}'),
              session: widget.session,
              onNavigate: _selectTab,
              seller: _seller,
              onSellerChanged: _sellerUpdated,
            ),
            ProductsScreen(
              key: ValueKey('products-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            OrdersScreen(
              key: ValueKey('orders-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
            _AccountScreen(session: widget.session, seller: _seller, onStartOnboarding: _startSellerOnboarding),
            StoreContentScreen(
              key: ValueKey('store-content-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
          ];

    final destinations = isAdmin
        ? <NavigationDestination>[
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: _navTr('shell.home', 'Home'),
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: _navTr('shell.orders', 'Orders'),
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2_rounded),
              label: _navTr('shell.products', 'Products'),
            ),
            NavigationDestination(
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront_rounded),
              label: _navTr('shell.stores', 'Stores'),
            ),
            NavigationDestination(
              icon: Icon(Icons.sell_outlined),
              selectedIcon: Icon(Icons.sell_rounded),
              label: _navTr('shell.requests', 'Requests'),
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: _navTr('shell.account', 'Account'),
            ),
            NavigationDestination(
              icon: Icon(Icons.view_carousel_outlined),
              selectedIcon: Icon(Icons.view_carousel_rounded),
              label: _navTr('shell.storeContent', 'Store content'),
            ),
            NavigationDestination(
              icon: Icon(Icons.warehouse_outlined),
              selectedIcon: Icon(Icons.warehouse_rounded),
              label: _navTr('shell.inventory', 'Inventory'),
            ),
            NavigationDestination(
              icon: Icon(Icons.people_outline_rounded),
              selectedIcon: Icon(Icons.people_rounded),
              label: _navTr('shell.customers', 'Customers'),
            ),
            NavigationDestination(
              icon: Icon(Icons.percent_outlined),
              selectedIcon: Icon(Icons.percent_rounded),
              label: _navTr('shell.promotions', 'Promotions'),
            ),
            NavigationDestination(
              icon: Icon(Icons.rate_review_outlined),
              selectedIcon: Icon(Icons.rate_review_rounded),
              label: _navTr('shell.reviews', 'Reviews'),
            ),
            NavigationDestination(
              icon: Icon(Icons.notifications_none_rounded),
              selectedIcon: Icon(Icons.notifications_rounded),
              label: _navTr('shell.notifications', 'Notifications'),
            ),
            NavigationDestination(
              icon: Icon(Icons.manage_accounts_outlined),
              selectedIcon: Icon(Icons.manage_accounts_rounded),
              label: _navTr('shell.users', 'Users'),
            ),
            NavigationDestination(
              icon: Icon(Icons.local_shipping_outlined),
              selectedIcon: Icon(Icons.local_shipping_rounded),
              label: _navTr('shell.shipping', 'Shipping'),
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet_rounded),
              label: _navTr('shell.payouts', 'Payouts'),
            ),
            NavigationDestination(
              icon: Icon(Icons.campaign_outlined),
              selectedIcon: Icon(Icons.campaign_rounded),
              label: _navTr('shell.campaigns', 'Campaigns'),
            ),
            NavigationDestination(
              icon: Icon(Icons.account_tree_outlined),
              selectedIcon: Icon(Icons.account_tree_rounded),
              label: _navTr('shell.catalogData', 'Catalog data'),
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded),
              label: _navTr('shell.attributes', 'Attributes'),
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded),
              label: _navTr('shell.settings', 'Settings'),
            ),
          ]
        : isCustomer || !sellerApproved && !sellerSuspended
        ? <NavigationDestination>[
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: _navTr('shell.home', 'Home'),
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: _navTr('shell.account', 'Account'),
            ),
          ]
        : sellerSuspended
        ? <NavigationDestination>[
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: _navTr('shell.home', 'Home'),
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: _navTr('shell.orders', 'Orders'),
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: _navTr('shell.account', 'Account'),
            ),
          ]
        : <NavigationDestination>[
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: _navTr('shell.home', 'Home'),
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2_rounded),
              label: _navTr('shell.products', 'Products'),
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: _navTr('shell.orders', 'Orders'),
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: _navTr('shell.account', 'Account'),
            ),
            NavigationDestination(
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront_rounded),
              label: 'Content',
            ),
          ];

    if (_selectedIndex >= destinations.length) _selectedIndex = 0;
    final mainTabIndices = isAdmin
        ? const [0, 1, 2]
        : isCustomer || !sellerApproved && !sellerSuspended
        ? const [0]
        : sellerSuspended
        ? const [0, 1]
        : const [0, 2, 1];
    final mainTabSet = mainTabIndices.toSet();
    final menuTabIndices = List<int>.generate(
      destinations.length,
      (i) => i,
    ).where((index) => !mainTabSet.contains(index)).toList();
    final titles = destinations
        .map((destination) => destination.label)
        .toList();

    return Scaffold(
      key: _scaffoldKey,
      extendBody: true,
      drawer: _navDrawer(),
      appBar: AppBar(
        titleSpacing: 20,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Novaorizon',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
            Text(
              isAdmin
                  ? '${_seller?['businessName']?.toString() ?? 'Platform'} · ${titles[_selectedIndex]}'
                  : '${_seller?['businessName']?.toString() ?? 'Store'} · ${titles[_selectedIndex]}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.blueGrey.shade600,
              ),
            ),
          ],
        ),
        actions: [
          if (isAdmin || _stores.length > 1)
            PopupMenuButton<String>(
              tooltip: isAdmin
                  ? _navTr('shell.switchWorkspace', 'Switch workspace')
                  : _navTr('shell.switchStore', 'Switch store'),
              icon: Icon(
                isAdmin ? Icons.domain_rounded : Icons.swap_horiz_rounded,
              ),
              onSelected: _selectWorkspace,
              itemBuilder: (context) => [
                if (isAdmin)
                  PopupMenuItem<String>(
                    value: _platformWorkspace,
                    child: Row(
                      children: [
                        const Icon(Icons.admin_panel_settings_outlined),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _navTr(
                              'shell.platformWorkspace',
                              'Platform workspace',
                            ),
                          ),
                        ),
                        if (widget.session.sellerStoreId == null)
                          Icon(
                            Icons.check_rounded,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                      ],
                    ),
                  ),
                ..._stores.map((store) {
                  final id = store['_id']?.toString() ?? '';
                  final name = store['businessName']?.toString() ?? 'Store';
                  final status = store['status']?.toString() ?? '';
                  final statusLabel = status == 'draft'
                      ? ' · ${_navTr('seller.status.draft', 'Setup incomplete')}'
                      : status == 'suspended'
                      ? ' · ${_navTr('seller.status.suspended', 'Suspended')}'
                      : '';
                  return PopupMenuItem<String>(
                    value: id,
                    child: Row(
                      children: [
                        const Icon(Icons.storefront_outlined),
                        const SizedBox(width: 12),
                        Expanded(child: Text('$name$statusLabel')),
                        if (widget.session.sellerStoreId == id)
                          Icon(
                            Icons.check_rounded,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          if (user?.role == 'seller' || isAdmin)
            IconButton(
              tooltip: _navTr('shell.addStore', 'Add store'),
              onPressed: _createStore,
              icon: const Icon(Icons.add_business_outlined),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 18),
            child: Tooltip(
              message: _navTr('profile.title', 'Profile'),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _openProfile,
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primaryContainer,
                  child: Text(
                    ((user?.name?.isNotEmpty ?? false)
                            ? user!.name![0]
                            : user?.email[0] ?? 'N')
                        .toUpperCase(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: _loadingSellerContext
          ? const Center(child: CircularProgressIndicator())
          : _sellerContextError != null && !isAdmin && _seller == null
          ? LoadError(
              message: _sellerContextError!,
              onRetry: _loadSellerContext,
            )
          : IndexedStack(index: _selectedIndex, children: screens),
      bottomNavigationBar: _FloatingNavigationBar(
        destinations: destinations,
        mainTabIndices: mainTabIndices,
        selectedIndex: _selectedIndex,
        menuSelected: menuTabIndices.contains(_selectedIndex),
        onDestinationSelected: _selectTab,
        onMenu: () => _scaffoldKey.currentState?.openDrawer(),
      ),
    );
  }

  /* ------------------------------------------------------------------ */
  /* Drill-down navigation — mirrors shared/admin-navigation.json        */
  /* ------------------------------------------------------------------ */

  List<AdminNavSection> _visibleNavSections() {
    final role = widget.session.user?.role;
    if (role == null) return const <AdminNavSection>[];
    final visible = <AdminNavSection>[];
    for (final section in adminNavSections) {
      final sectionRoles = section.roles.isEmpty
          ? const <String>['admin']
          : section.roles;
      if (!sectionRoles.contains(role)) continue;
      final links = _filterNavLinks(section.links, sectionRoles, role);
      if (links.isEmpty) continue;
      visible.add(
        AdminNavSection(
          id: section.id,
          title: section.title,
          icon: section.icon,
          roles: section.roles,
          links: links,
        ),
      );
    }
    return visible;
  }

  List<AdminNavLink> _filterNavLinks(
    List<AdminNavLink> links,
    List<String> inheritedRoles,
    String role,
  ) {
    final result = <AdminNavLink>[];
    for (final link in links) {
      final roles = link.roles.isEmpty ? inheritedRoles : link.roles;
      if (!roles.contains(role)) continue;
      result.add(
        AdminNavLink(
          id: link.id,
          label: link.label,
          icon: link.icon,
          web: link.web,
          mobile: link.mobile,
          roles: link.roles,
          badge: link.badge,
          children: _filterNavLinks(link.children, roles, role),
        ),
      );
    }
    return result;
  }

  int? _tabIndexForKey(String key) {
    final role = widget.session.user?.role;
    if (role == 'admin') {
      const map = <String, int>{
        'dashboard': 0,
        'orders': 1,
        'products': 2,
        'sellerStores': 3,
        'sellerRequests': 4,
        'account': 5,
        'storeContent': 6,
        'placements': 6,
        'inventory': 7,
        'customers': 8,
        'promotions': 9,
        'reviews': 10,
        'users': 12,
        'shipping': 13,
        'payouts': 14,
        'campaigns': 15,
        'catalogData': 16,
        'attributes': 17,
        'notifications': 11,
        'settings': 18,
      };
      return map[key];
    }
    final sellerApproved = _seller?['status'] == 'approved';
    if (role == 'seller' && sellerApproved) {
      const map = <String, int>{
        'dashboard': 0,
        'products': 1,
        'orders': 2,
        'account': 3,
        'storeContent': 4,
        'placements': 4,
      };
      return map[key];
    }
    if (role == 'seller') {
      const map = <String, int>{'dashboard': 0, 'orders': 1, 'account': 2};
      return map[key];
    }
    if (role == 'customer') {
      return key == 'account' ? 1 : null;
    }
    return null;
  }

  Widget? _pushedScreenForKey(String key) {
    final session = widget.session;
    switch (key) {
      case 'finance':
        return FinanceScreen(session: session);
      case 'invoices':
        return InvoicesScreen(session: session);
      case 'contactMessages':
        return ContactMessagesScreen(session: session);
      case 'paymentSettings':
        return PaymentSettingsScreen(session: session);
      case 'analytics':
        return AnalyticsScreen(session: session);
      case 'cmsHero':
        return CmsHeroScreen(session: session);
      case 'cmsTiles':
        return CmsTilesScreen(session: session);
      case 'cmsTrustBadges':
        return CmsTrustBadgesScreen(session: session);
      case 'cmsSeo':
        return CmsSeoScreen(session: session);
      case 'cmsPages':
        return CmsPagesScreen(session: session);
      case 'sellerShipping':
        return SellerShippingScreen(session: session);
      case 'segments':
        return CustomerSegmentsScreen(session: session);
      case 'expenses':
        return ExpensesScreen(session: session);
      case 'advertising':
        return AdvertisingScreen(session: session);
      case 'menus':
        return MenusScreen(session: session);
      case 'metaTags':
        return MetaTagsScreen(session: session);
      case 'pos':
        return PosScreen(session: session);
      case 'productTranslations':
        return ProductTranslationsScreen(session: session);
      case 'auditLogs':
        return AuditLogsScreen(session: session);
      case 'secrets':
        return SecretsScreen(session: session);
      case 'notifications':
        return NotificationsScreen(
          key: ValueKey('notifications-${session.sellerStoreId}'),
          session: session,
        );
      case 'customers':
        return CustomersScreen(
          key: ValueKey('customers-${session.sellerStoreId}'),
          session: session,
        );
      case 'users':
        return UsersScreen(
          key: ValueKey('users-${session.sellerStoreId}'),
          session: session,
        );
      case 'shipping':
        return ShippingScreen(
          key: ValueKey('shipping-${session.sellerStoreId}'),
          session: session,
        );
      case 'payouts':
        if (session.user?.role != 'admin') {
          return SellerOrdersScreen(
            key: ValueKey('seller-payouts-${session.sellerStoreId}'),
            session: session,
          );
        }
        return PayoutsScreen(
          key: ValueKey('payouts-${session.sellerStoreId}'),
          session: session,
        );
      case 'campaigns':
        return CampaignsScreen(
          key: ValueKey('campaigns-${session.sellerStoreId}'),
          session: session,
        );
      case 'catalogData':
      case 'categoryProperty':
        return CatalogDataScreen(
          key: ValueKey('catalog-data-${session.sellerStoreId}'),
          session: session,
        );
      case 'attributes':
        return AttributesScreen(
          key: ValueKey('attributes-${session.sellerStoreId}'),
          session: session,
        );
      case 'storeContent':
      case 'placements':
        return StoreContentScreen(
          key: ValueKey('store-content-${session.sellerStoreId}'),
          session: session,
        );
      case 'sellerStores':
        return SellerStoresScreen(session: session);
      case 'sellerRequests':
        return SellerRequestsScreen(session: session);
      case 'promotions':
        return PromotionsScreen(
          key: ValueKey('promotions-${session.sellerStoreId}'),
          session: session,
        );
      case 'reviews':
        return ReviewsScreen(
          key: ValueKey('reviews-${session.sellerStoreId}'),
          session: session,
        );
      case 'inventory':
        return InventoryScreen(
          key: ValueKey('inventory-${session.sellerStoreId}'),
          session: session,
        );
      case 'settings':
        return SettingsScreen(
          key: ValueKey('settings-${session.sellerStoreId}'),
          session: session,
        );
      default:
        return null;
    }
  }

  void _openNavLink(AdminNavLink link) {
    final mobileKey = link.mobile;
    if (mobileKey == null) {
      _showWebOnly(link);
      return;
    }
    final tab = _tabIndexForKey(mobileKey);
    if (tab != null) {
      _scaffoldKey.currentState?.closeDrawer();
      setState(() {
        _navSection = null;
        _navTrail = const <AdminNavLink>[];
      });
      _selectTab(tab);
      return;
    }
    final screen = _pushedScreenForKey(mobileKey);
    if (screen == null) {
      _showWebOnly(link);
      return;
    }
    _scaffoldKey.currentState?.closeDrawer();
    setState(() {
      _navSection = null;
      _navTrail = const <AdminNavLink>[];
    });
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _showWebOnly(AdminNavLink link) {
    _scaffoldKey.currentState?.closeDrawer();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${link.label} is on the web admin'),
        content: Text(
          'This section is not available in the mobile app yet. '
          'Open it in the web admin${link.web != null ? ' at ${link.web}' : ''}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _navBack() {
    setState(() {
      if (_navTrail.isNotEmpty) {
        _navTrail = _navTrail.sublist(0, _navTrail.length - 1);
      } else {
        _navSection = null;
      }
    });
  }

  Widget _navLinkTile(AdminNavLink link) {
    final hasChildren = link.children.isNotEmpty;
    final webOnly = !hasChildren && link.mobile == null;
    final label = _navTr('nav.link.${link.id}', link.label);
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Icon(adminNavIcon(link.icon)),
      title: Text(label),
      subtitle: hasChildren
          ? Text('${link.children.length}')
          : webOnly
          ? Text(_navTr('nav.webAdminOnly', 'Web admin only'))
          : null,
      trailing: Icon(
        hasChildren
            ? Icons.chevron_right_rounded
            : webOnly
            ? Icons.open_in_new_rounded
            : Icons.arrow_forward_rounded,
        size: 18,
      ),
      onTap: () {
        if (hasChildren) {
          setState(() => _navTrail = [..._navTrail, link]);
        } else {
          _openNavLink(link);
        }
      },
    );
  }

  Widget _navDrawer() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final user = widget.session.user;
    final sections = _visibleNavSections();
    final atRoot = _navSection == null;
    final links = atRoot
        ? const <AdminNavLink>[]
        : _navTrail.isNotEmpty
        ? _navTrail.last.children
        : _navSection!.links;
    final title = atRoot
        ? _navTr('nav.adminMenu', 'Admin menu')
        : _navTrail.isNotEmpty
        ? _navTr('nav.link.${_navTrail.last.id}', _navTrail.last.label)
        : _navTr('nav.${_navSection!.id}', _navSection!.title);
    final breadcrumbs = atRoot
        ? (user?.email ?? 'Novaorizon')
        : [
            _navTr('nav.${_navSection!.id}', _navSection!.title),
            ..._navTrail.map((link) => _navTr('nav.link.${link.id}', link.label)),
          ].join(' › ');
    return Drawer(
      width: screenWidth < 440 ? screenWidth * 0.88 : 380,
      elevation: 8,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 18),
              child: Row(
                children: [
                  if (atRoot)
                    CircleAvatar(
                      radius: 23,
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.primaryContainer,
                      child: Icon(
                        user?.role == 'admin'
                            ? Icons.admin_panel_settings_rounded
                            : Icons.storefront_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    )
                  else
                    IconButton(
                      tooltip: _navTr('common.back', 'Back'),
                      onPressed: _navBack,
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          breadcrumbs,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: _navTr('common.close', 'Close'),
                    onPressed: () => _scaffoldKey.currentState?.closeDrawer(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                children: [
                  if (atRoot)
                    for (final section in sections)
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        leading: Icon(adminNavIcon(section.icon)),
                        title: Text(
                          _navTr('nav.${section.id}', section.title),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${section.links.length} '
                          '${_navTr('nav.sectionsCount', 'sections')}',
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                        ),
                        onTap: () => setState(() {
                          _navSection = section;
                          _navTrail = const <AdminNavLink>[];
                        }),
                      )
                  else ...[
                    for (final link in links) _navLinkTile(link),
                    if (links.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Nothing here yet.'),
                      ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'NOVAORIZON',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _selectTab(int index) => setState(() => _selectedIndex = index);

  void _navigateDashboard(int index) {
    final isAdminStoreWorkspace =
        widget.session.user?.role == 'admin' &&
        widget.session.sellerStoreId != null;
    if (!isAdminStoreWorkspace) {
      _selectTab(index);
      return;
    }

    if (_seller?['status'] == 'suspended') {
      _selectTab(index == 1 ? 1 : index);
      return;
    }

    _selectTab(switch (index) {
      1 => 2, // Seller overview's catalog action; admin tabs put Products at 2.
      2 => 1, // Seller overview's orders action; admin tabs put Orders at 1.
      _ => index,
    });
  }
}

class _FloatingNavigationBar extends StatelessWidget {
  const _FloatingNavigationBar({
    required this.destinations,
    required this.mainTabIndices,
    required this.selectedIndex,
    required this.menuSelected,
    required this.onDestinationSelected,
    required this.onMenu,
  });

  final List<NavigationDestination> destinations;
  final List<int> mainTabIndices;
  final int selectedIndex;
  final bool menuSelected;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shadow = Colors.black.withValues(alpha: 0.12);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
        child: Row(
          children: [
            Expanded(
              child: Material(
                color: colors.surface,
                elevation: 8,
                shadowColor: shadow,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  height: 64,
                  child: Row(
                    children: [
                      for (final index in mainTabIndices)
                        Expanded(
                          child: _FloatingNavigationItem(
                            destination: destinations[index],
                            selected: selectedIndex == index,
                            onTap: () => onDestinationSelected(index),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 7),
            Tooltip(
              message: 'Open menu',
              child: Material(
                color: menuSelected ? colors.primary : colors.surface,
                elevation: 8,
                shadowColor: shadow,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onMenu,
                  customBorder: const StadiumBorder(),
                  child: SizedBox(
                    width: 62,
                    height: 64,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.menu_rounded,
                          size: 22,
                          color: menuSelected
                              ? colors.onPrimary
                              : colors.onSurfaceVariant,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Menu',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: menuSelected
                                ? colors.onPrimary
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloatingNavigationItem extends StatelessWidget {
  const _FloatingNavigationItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final NavigationDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? colors.primaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  selected
                      ? _iconData(destination.selectedIcon ?? destination.icon)
                      : _iconData(destination.icon),
                  size: 20,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    destination.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData _iconData(Widget icon) {
  if (icon is Icon) return icon.icon ?? Icons.circle_outlined;
  return Icons.circle_outlined;
}

class _AccountScreen extends StatelessWidget {
  const _AccountScreen({
    required this.session,
    this.seller,
    this.onStartOnboarding,
  });

  final AdminSession session;
  final Map<String, dynamic>? seller;
  final VoidCallback? onStartOnboarding;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final user = session.user;
    final role = user?.role ?? 'user';
    final isAdmin = role == 'admin';
    final locale = normalizeLocale(user?.language);
    final status = seller?['status']?.toString() ?? '';
    final sellerApproved = status == 'approved' || status == 'suspended';
    final needsOnboarding =
        !isAdmin &&
        (role == 'customer' || (role == 'seller' && !sellerApproved));
    final statusLabel = status.isEmpty
        ? tr(locale, 'seller.status.draft')
        : tr(locale, 'seller.status.$status', fallback: status);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  isAdmin ? Icons.person_rounded : Icons.storefront_rounded,
                  size: 34,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                seller?['businessName']?.toString() ??
                    user?.name ??
                    tr(locale, 'profile.account'),
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(user?.email ?? ''),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  role.toUpperCase(),
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(16),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            leading: Icon(Icons.person_outline_rounded, color: colors.primary),
            title: Text(
              tr(locale, 'profile.title'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(tr(locale, 'profile.subtitle')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ProfileScreen(session: session),
                ),
              );
              await session.refreshUser();
            },
          ),
        ),
        if (!isAdmin && (status.isNotEmpty || needsOnboarding)) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(Icons.storefront_outlined, color: colors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        seller?['businessName']?.toString() ??
                            tr(locale, 'seller.title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        status.isEmpty
                            ? tr(locale, 'seller.status.draft')
                            : statusLabel,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        if (needsOnboarding) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(locale, 'seller.cta'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(locale, 'seller.ctaSubtitle'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onStartOnboarding,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      role == 'customer'
                          ? tr(locale, 'seller.apply')
                          : tr(locale, 'common.continue'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (isAdmin) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user_outlined, color: colors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(locale, 'profile.adminAccess'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(locale, 'profile.adminAccessHint'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(locale, 'support.title'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                tr(locale, 'support.body'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Text(
                tr(locale, 'support.emailLabel'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: colors.primary,
                ),
              ),
              Text(tr(locale, 'common.supportEmail')),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextButton.icon(
          onPressed: session.signOut,
          icon: const Icon(Icons.logout_rounded),
          label: Text(tr(locale, 'common.signOut')),
          style: TextButton.styleFrom(
            foregroundColor: colors.error,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    );
  }
}