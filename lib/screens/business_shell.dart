import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';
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
            _AccountScreen(session: widget.session),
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
            _AccountScreen(session: widget.session, seller: _seller),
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
            _AccountScreen(session: widget.session, seller: _seller),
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
            _AccountScreen(session: widget.session, seller: _seller),
            StoreContentScreen(
              key: ValueKey('store-content-${widget.session.sellerStoreId}'),
              session: widget.session,
            ),
          ];

    final destinations = isAdmin
        ? const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Orders',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2_rounded),
              label: 'Products',
            ),
            NavigationDestination(
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront_rounded),
              label: 'Stores',
            ),
            NavigationDestination(
              icon: Icon(Icons.sell_outlined),
              selectedIcon: Icon(Icons.sell_rounded),
              label: 'Requests',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Account',
            ),
            NavigationDestination(
              icon: Icon(Icons.view_carousel_outlined),
              selectedIcon: Icon(Icons.view_carousel_rounded),
              label: 'Store content',
            ),
            NavigationDestination(
              icon: Icon(Icons.warehouse_outlined),
              selectedIcon: Icon(Icons.warehouse_rounded),
              label: 'Inventory',
            ),
            NavigationDestination(
              icon: Icon(Icons.people_outline_rounded),
              selectedIcon: Icon(Icons.people_rounded),
              label: 'Customers',
            ),
            NavigationDestination(
              icon: Icon(Icons.percent_outlined),
              selectedIcon: Icon(Icons.percent_rounded),
              label: 'Promotions',
            ),
            NavigationDestination(
              icon: Icon(Icons.rate_review_outlined),
              selectedIcon: Icon(Icons.rate_review_rounded),
              label: 'Reviews',
            ),
            NavigationDestination(
              icon: Icon(Icons.notifications_none_rounded),
              selectedIcon: Icon(Icons.notifications_rounded),
              label: 'Notifications',
            ),
            NavigationDestination(
              icon: Icon(Icons.manage_accounts_outlined),
              selectedIcon: Icon(Icons.manage_accounts_rounded),
              label: 'Users',
            ),
            NavigationDestination(
              icon: Icon(Icons.local_shipping_outlined),
              selectedIcon: Icon(Icons.local_shipping_rounded),
              label: 'Shipping',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet_rounded),
              label: 'Payouts',
            ),
            NavigationDestination(
              icon: Icon(Icons.campaign_outlined),
              selectedIcon: Icon(Icons.campaign_rounded),
              label: 'Campaigns',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_tree_outlined),
              selectedIcon: Icon(Icons.account_tree_rounded),
              label: 'Catalog data',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded),
              label: 'Attributes',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded),
              label: 'Settings',
            ),
          ]
        : isCustomer || !sellerApproved && !sellerSuspended
        ? const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Account',
            ),
          ]
        : sellerSuspended
        ? const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Orders',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Account',
            ),
          ]
        : const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2_rounded),
              label: 'Products',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Orders',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Account',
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
    final menuSections = isAdmin
        ? const <(String, List<int>)>[
            ('Sellers', [3, 4]),
            ('Storefront', [6]),
            ('Catalog', [16, 17]),
            ('Operations', [7, 8, 13]),
            ('Marketing', [9, 10, 11, 15]),
            ('Finance', [14]),
            ('Admin', [5, 12, 18]),
          ]
        : <(String, List<int>)>[('More', menuTabIndices)];

    return Scaffold(
      key: _scaffoldKey,
      extendBody: true,
      drawer: _menuDrawer(destinations, menuSections),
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
              tooltip: isAdmin ? 'Switch workspace' : 'Switch store',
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
                        const Expanded(child: Text('Platform workspace')),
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
                      ? ' · Setup incomplete'
                      : status == 'suspended'
                      ? ' · Suspended'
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
              tooltip: 'Add store',
              onPressed: _createStore,
              icon: const Icon(Icons.add_business_outlined),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 18),
            child: CircleAvatar(
              radius: 18,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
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

  Widget _menuDrawer(
    List<NavigationDestination> destinations,
    List<(String, List<int>)> sections,
  ) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final user = widget.session.user;
    final isAdmin = user?.role == 'admin';
    return Drawer(
      width: screenWidth < 440 ? screenWidth * 0.84 : 360,
      elevation: 8,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 20),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 23,
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .primaryContainer,
                    child: Icon(
                      isAdmin
                          ? Icons.admin_panel_settings_rounded
                          : Icons.storefront_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Workspace menu',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user?.email ?? 'Novaorizon',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close menu',
                    onPressed: () => _scaffoldKey.currentState?.closeDrawer(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
                children: [
                  for (final section in sections) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
                      child: Text(
                        section.$1.toUpperCase(),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    for (final index in section.$2)
                      _MenuDestinationTile(
                        destination: destinations[index],
                        selected: _selectedIndex == index,
                        onTap: () {
                          _scaffoldKey.currentState?.closeDrawer();
                          _selectTab(index);
                        },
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

class _MenuDestinationTile extends StatelessWidget {
  const _MenuDestinationTile({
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        selected: selected,
        selectedColor: colors.primary,
        selectedTileColor: colors.primaryContainer.withValues(alpha: 0.7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Icon(
          _iconData(
            selected
                ? destination.selectedIcon ?? destination.icon
                : destination.icon,
          ),
        ),
        title: Text(
          destination.label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        trailing: const Icon(Icons.chevron_right_rounded, size: 20),
        onTap: onTap,
      ),
    );
  }
}

class _AccountScreen extends StatelessWidget {
  const _AccountScreen({required this.session, this.seller});

  final AdminSession session;
  final Map<String, dynamic>? seller;

  @override
  Widget build(BuildContext context) {
    final user = session.user;
    final role = user?.role ?? 'user';
    final isAdmin = role == 'admin';
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .primaryContainer,
                  child: Icon(
                    isAdmin ? Icons.person_rounded : Icons.storefront_rounded,
                    size: 34,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  seller?['businessName']?.toString() ??
                      user?.name ??
                      'Account',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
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
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    role.toUpperCase(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!isAdmin) ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: Text(seller?['businessName']?.toString() ?? 'Store setup'),
              subtitle: Text(
                'Store status: ${seller?['status']?.toString() ?? 'not set up'}',
              ),
            ),
          ),
        ] else ...[
          const SizedBox(height: 12),
          const Card(
            child: ListTile(
              leading: Icon(Icons.verified_user_outlined),
              title: Text('Administrator access'),
              subtitle: Text('Platform-wide business management.'),
            ),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: session.signOut,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Sign out'),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFB42318),
            side: const BorderSide(color: Color(0xFFF1C5C2)),
            padding: const EdgeInsets.symmetric(vertical: 15),
          ),
        ),
      ],
    );
  }
}
