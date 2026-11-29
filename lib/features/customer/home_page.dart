import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/live.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/catalog.dart';
import '../../state/customer_nav.dart';
import '../../state/session.dart';
import '../../core/config.dart';
import '../../core/nutrition.dart';
import '../../core/taste.dart';
import 'package:url_launcher/url_launcher.dart';
import '../shared/order_widgets.dart';
import 'nutrition_page.dart';
import 'reorder.dart';
import 'addresses_page.dart';
import 'assistant_page.dart';
import 'group_order_page.dart';
import 'surplus_page.dart';
import 'food_widgets.dart';
import 'order_tracking_page.dart';
import 'restaurant_page.dart';

enum _Sort {
  relevance('Relevance'),
  rating('Rating: high to low'),
  fastest('Delivery time'),
  nearest('Distance'),
  cheapest('Delivery fee: low to high');

  const _Sort(this.label);
  final String label;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  _Sort _sort = _Sort.relevance;
  bool _veg = false;
  bool _offers = false;
  bool _topRated = false;
  bool _fast = false;

  List<Restaurant> _apply(List<Restaurant> all) {
    final list = all.where((r) {
      if (_veg && !r.isPureVeg) return false;
      if (_offers && r.offer == null) return false;
      if (_topRated && r.rating < 4.5) return false;
      if (_fast && r.deliveryMinutes > 30) return false;
      return true;
    }).toList();
    int open(Restaurant a, Restaurant b) => (b.isOpen ? 1 : 0) - (a.isOpen ? 1 : 0);
    list.sort((a, b) {
      // Restaurants that deliver here first, then open ones.
      if (a.tooFar != b.tooFar) return a.tooFar ? 1 : -1;
      final o = open(a, b);
      if (o != 0) return o;
      return switch (_sort) {
        _Sort.relevance => (b.rating * 10 - b.distanceKm).compareTo(a.rating * 10 - a.distanceKm),
        _Sort.rating => b.rating.compareTo(a.rating),
        _Sort.fastest => a.deliveryMinutes.compareTo(b.deliveryMinutes),
        _Sort.nearest => a.distanceKm.compareTo(b.distanceKm),
        _Sort.cheapest => a.deliveryFee.compareTo(b.deliveryFee),
      };
    });
    return list;
  }

  Future<void> _pickSort() async {
    final picked = await showModalBottomSheet<_Sort>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('Sort restaurants by', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            for (final s in _Sort.values)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(s.label),
                trailing: Icon(
                  s == _sort ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: s == _sort ? AppColors.primary : AppColors.line,
                ),
                onTap: () => Navigator.pop(ctx, s),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _sort = picked);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<Catalog>();
    final nav = context.read<CustomerNav>();
    final t = Theme.of(context).textTheme;

    if (catalog.loading) return const Center(child: CircularProgressIndicator());

    final restaurants = _apply(catalog.restaurants);
    final popular = catalog.popular.take(10).toList();

    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: SafeArea(bottom: false, child: _HomeHeader())),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
            child: Text(
              'What would you like\nto eat today?',
              style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, height: 1.25),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _FakeSearchBar(onTap: () => nav.openSearch()),
          ),
        ),
        const SliverToBoxAdapter(child: _ActiveOrderBanner()),
        const SliverToBoxAdapter(child: _SmartActions()),
        const SliverToBoxAdapter(child: _ForYou()),
        const SliverToBoxAdapter(child: _PromoCarousel()),
        const SliverToBoxAdapter(child: SectionHeader(title: 'Explore by category', padding: EdgeInsets.fromLTRB(20, 22, 12, 12))),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 102,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: kCategories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, i) => _CategoryBubble(
                category: kCategories[i],
                onTap: () => nav.openSearch(category: kCategories[i].id),
              ),
            ),
          ),
        ),
        if (popular.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(title: 'Popular right now 🔥', action: 'See all', onAction: () => nav.openSearch()),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 268,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                itemCount: popular.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, i) => PopularFoodCard(item: popular[i]),
              ),
            ),
          ),
        ],
        if (catalog.nearbyDeals.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              title: 'Save food, save money 🌱',
              action: 'See all',
              onAction: () => Navigator.of(context).push(slideRoute(const SurplusPage())),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 232,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                itemCount: catalog.nearbyDeals.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, i) =>
                    SurplusDealCard(deal: catalog.nearbyDeals[i].deal, km: catalog.nearbyDeals[i].km),
              ),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: SectionHeader(
            title: catalog.deliveryPoint == null
                ? '${catalog.restaurants.length} restaurants near you'
                : '${catalog.inRange.length} ${catalog.inRange.length == 1 ? 'restaurant delivers' : 'restaurants deliver'} to you',
          ),
        ),
        if (catalog.deliveryPoint != null && catalog.inRange.isEmpty && catalog.restaurants.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: InfoBanner(
                icon: Icons.wrong_location_rounded,
                color: AppColors.nonVeg,
                text: "We don't deliver to ${context.watch<Session>().selectedAddress?.label ?? 'this address'} yet: "
                    'the nearest restaurant is ${catalog.restaurants.first.distanceLabel} away. Pick another address to order.',
                action: 'Change',
                onAction: () => Navigator.of(context).push(slideRoute(const AddressesPage(selectMode: true))),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                ActionChip(
                  avatar: const Icon(Icons.tune_rounded, size: 18),
                  label: Text(_sort == _Sort.relevance ? 'Sort' : _sort.label),
                  onPressed: _pickSort,
                ),
                const SizedBox(width: 8),
                _chip('Pure veg', _veg, (v) => setState(() => _veg = v), icon: Icons.eco_rounded),
                _chip('Offers', _offers, (v) => setState(() => _offers = v), icon: Icons.local_offer_outlined),
                _chip('Rating 4.5+', _topRated, (v) => setState(() => _topRated = v), icon: Icons.star_rounded),
                _chip('Under 30 min', _fast, (v) => setState(() => _fast = v), icon: Icons.bolt_rounded),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        if (catalog.restaurants.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              emoji: '🏪',
              title: 'No restaurants yet',
              message: context.read<AppRepository>().isDemo
                  ? 'Reset the demo data from Account to restore the sample restaurants.'
                  : 'Restaurants appear here once a partner signs up. A restaurant partner can load the sample catalog from their setup screen.',
            ),
          )
        else if (restaurants.isEmpty)
          const SliverToBoxAdapter(
            child: EmptyState(emoji: '🔍', title: 'No matches', message: 'Try removing a filter to see more restaurants.'),
          )
        else
          SliverList.builder(
            itemCount: restaurants.length,
            itemBuilder: (context, i) => RestaurantCard(
              restaurant: restaurants[i],
              onTap: () => Navigator.of(context).push(slideRoute(RestaurantPage(restaurantId: restaurants[i].id))),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  Widget _chip(String label, bool selected, ValueChanged<bool> onChanged, {IconData? icon}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: FilterChip(
          avatar: icon == null ? null : Icon(icon, size: 16, color: selected ? AppColors.primary : AppColors.muted),
          label: Text(label),
          selected: selected,
          onSelected: onChanged,
          labelStyle: TextStyle(
            color: selected ? AppColors.primary : AppColors.body,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
          side: BorderSide(color: selected ? AppColors.primary : AppColors.line),
        ),
      );
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final address = session.selectedAddress;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
            child: Icon(address?.icon ?? Icons.location_on_rounded, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _pickAddress(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        address?.label ?? 'Add delivery address',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                      ),
                      const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.primary),
                    ],
                  ),
                  Text(
                    address?.full ?? 'Tap to choose where to deliver',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: () => _showNotifications(context),
            icon: const Icon(Icons.notifications_none_rounded),
            tooltip: 'Order updates',
          ),
        ],
      ),
    );
  }

  void _pickAddress(BuildContext context) {
    final session = context.read<Session>();
    final user = session.user!;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('Deliver to', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            for (final a in user.addresses)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Icon(a.icon, color: AppColors.primary),
                title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(a.full, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: a.id == session.selectedAddress?.id
                    ? const Icon(Icons.check_circle_rounded, color: AppColors.success)
                    : null,
                onTap: () {
                  session.selectAddress(a.id);
                  Navigator.pop(ctx);
                },
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.add_location_alt_outlined, color: AppColors.primary),
              title: const Text('Add or manage addresses', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(slideRoute(const AddressesPage()));
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showNotifications(BuildContext context) {
    final user = context.read<Session>().user!;
    final repo = context.read<AppRepository>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
        child: Live<List<FoodOrder>>(
          stream: () => repo.watchCustomerOrders(user.id),
          builder: (ctx, orders) {
            final events = <(FoodOrder, OrderStatus, DateTime)>[
              for (final o in orders)
                for (final s in OrderStatus.values)
                  if (o.timeOf(s) != null) (o, s, o.timeOf(s)!),
            ]..sort((a, b) => b.$3.compareTo(a.$3));
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text('Order updates', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                if (events.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 8, 24, 32),
                    child: Text('No updates yet. Place an order to see live updates here.', style: TextStyle(color: AppColors.muted)),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 16),
                      itemCount: events.length.clamp(0, 20),
                      itemBuilder: (_, i) {
                        final (order, status, at) = events[i];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                          leading: CircleAvatar(
                            backgroundColor: AppColors.status(status).withValues(alpha: 0.12),
                            child: Icon(status.icon, color: AppColors.status(status), size: 20),
                          ),
                          title: Text('${status.label} • ${order.restaurantName}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                          subtitle: Text('#${order.id} • ${timeAgo(at)}'),
                          onTap: () {
                            Navigator.pop(ctx);
                            Navigator.of(context).push(slideRoute(OrderTrackingPage(orderId: order.id)));
                          },
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FakeSearchBar extends StatelessWidget {
  const _FakeSearchBar({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            children: [
              const Icon(Icons.search_rounded, color: AppColors.primary),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Search dishes or restaurants',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
              Container(width: 1, height: 24, color: AppColors.line),
              const SizedBox(width: 12),
              const Icon(Icons.tune_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryBubble extends StatelessWidget {
  const _CategoryBubble({required this.category, required this.onTap});
  final FoodCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Color(category.color);
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 70,
        child: Column(
          children: [
            Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(22),
              ),
              alignment: Alignment.center,
              child: Text(category.emoji, style: const TextStyle(fontSize: 32)),
            ),
            const SizedBox(height: 8),
            Text(
              category.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.body),
            ),
          ],
        ),
      ),
    );
  }
}

/// The two "next level" shortcuts: the AI food assistant and group orders.
class _SmartActions extends StatelessWidget {
  const _SmartActions();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: _ActionTile(
              gradient: AppColors.brandGradient,
              emoji: '✨',
              title: 'Ask QuickBite AI',
              subtitle: 'Say what you crave',
              light: true,
              onTap: () => Navigator.of(context).push(slideRoute(const AssistantPage())),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: _ActionTile(
              color: AppColors.info.withValues(alpha: 0.12),
              emoji: '👥',
              title: 'Group order',
              subtitle: 'Join with a code',
              onTap: () => showJoinGroupDialog(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.gradient,
    this.color,
    this.light = false,
  });
  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Gradient? gradient;
  final Color? color;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final fg = light ? Colors.white : AppColors.ink;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(gradient: gradient, color: color, borderRadius: BorderRadius.circular(20)),
          child: Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 26)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 14)),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: fg.withValues(alpha: 0.8), fontSize: 11.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the customer's in-progress order with a link to live tracking.
class _ActiveOrderBanner extends StatelessWidget {
  const _ActiveOrderBanner();

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    if (user == null) return const SizedBox.shrink();
    final repo = context.read<AppRepository>();
    return Live<List<FoodOrder>>(
      key: ValueKey('active-${user.id}'),
      stream: () => repo.watchCustomerOrders(user.id),
      loading: const SizedBox.shrink(),
      builder: (context, orders) {
        final active = orders.where((o) => o.status.isActive).toList();
        if (active.isEmpty) return const SizedBox.shrink();
        final o = active.first;
        final eta = etaMinutes(o);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => Navigator.of(context).push(slideRoute(OrderTrackingPage(orderId: o.id))),
              child: Ink(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.status(o.status),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(o.status.icon, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(o.status.headline,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            '${o.restaurantName} • arriving in ~$eta min${active.length > 1 ? ' • +${active.length - 1} more' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const Text('Track', style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.w700)),
                    const Icon(Icons.chevron_right_rounded, color: AppColors.accent),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PromoCarousel extends StatefulWidget {
  const _PromoCarousel();

  @override
  State<_PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<_PromoCarousel> {
  final _controller = PageController(viewportFraction: 0.88);
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_controller.hasClients) return;
      final next = (_page + 1) % kPromos.length;
      _controller.animateToPage(next, duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        children: [
          SizedBox(
            height: 148,
            child: PageView.builder(
              controller: _controller,
              itemCount: kPromos.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _PromoCard(promo: kPromos[i]),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(kPromos.length, (i) {
              final active = i == _page;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active ? AppColors.primary : AppColors.line,
                  borderRadius: BorderRadius.circular(6),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.promo});
  final Promo promo;

  @override
  Widget build(BuildContext context) {
    final c = Color(promo.color);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () {
          Clipboard.setData(ClipboardData(text: promo.code));
          showSnack(context, 'Code ${promo.code} copied. Apply it in your cart.');
        },
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              colors: [c, Color.lerp(c, Colors.black, 0.18)!],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -20,
                bottom: -30,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), shape: BoxShape.circle),
                ),
              ),
              Positioned(right: 18, top: 0, bottom: 0, child: Center(child: Text(promo.emoji, style: const TextStyle(fontSize: 64)))),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 120, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(promo.title, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, height: 1.1)),
                    const SizedBox(height: 4),
                    Text(
                      promo.description,
                      maxLines: 2,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                      child: Text(
                        'Use ${promo.code}',
                        style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// "Your usual" (one tap to reorder what they always have at this time of
/// day) and this week's nutrition, learned from the customer's orders.
class _ForYou extends StatelessWidget {
  const _ForYou();

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    if (user == null) return const SizedBox.shrink();
    final repo = context.read<AppRepository>();
    final catalog = context.watch<Catalog>();
    return Live<List<FoodOrder>>(
      key: ValueKey('foryou-${user.id}'),
      stream: () => repo.watchCustomerOrders(user.id),
      loading: const SizedBox.shrink(),
      builder: (context, orders) {
        final now = DateTime.now();
        final taste = TasteProfile.from(orders, user.id, now: now);
        final usual = taste.usualFor(now);
        final week = Nutrition.week(orders, user.id, now: now, lookup: catalog.food);
        final usualRestaurant = usual == null ? null : catalog.restaurant(usual.order.restaurantId);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Column(
            children: [
              if (usual != null && usualRestaurant != null && usualRestaurant.canOrder)
                _UsualCard(usual: usual, slotNow: MealSlot.of(now)),
              if (week.mealCount > 0 || user.mealCalorieGoal > 0 || user.weeklyProteinGoal > 0) ...[
                const SizedBox(height: 10),
                _NutritionStrip(week: week, user: user),
              ],
              if (AppConfig.whatsappNumber.isNotEmpty) ...[
                const SizedBox(height: 10),
                const _WhatsAppTile(),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _UsualCard extends StatelessWidget {
  const _UsualCard({required this.usual, required this.slotNow});
  final UsualOrder usual;
  final MealSlot slotNow;

  @override
  Widget build(BuildContext context) {
    final o = usual.order;
    final catalog = context.read<Catalog>();
    // Today's prices, not the old order's.
    var total = 0.0;
    for (final l in o.lines) {
      total += (catalog.food(l.foodId)?.price ?? l.price) * l.qty;
    }
    final matchesNow = usual.slot == slotNow;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => fillCart(context, o.restaurantId, {for (final l in o.lines) l.foodId: l.qty}),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: kSoftShadow,
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              FoodArt(emoji: o.lines.first.emoji, color: o.restaurantColorValue, width: 52, height: 52, radius: 16),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      matchesNow ? '${slotNow.emoji} Your usual ${slotNow.label}?' : '🔁 Your usual',
                      style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800, fontSize: 12.5),
                    ),
                    const SizedBox(height: 2),
                    Text(o.itemsSummary, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                    Text('${o.restaurantName} · ordered ${usual.times} times',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(14)),
                child: Column(
                  children: [
                    Text(money(total), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                    const Text('One tap', style: TextStyle(color: Colors.white, fontSize: 10.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NutritionStrip extends StatelessWidget {
  const _NutritionStrip({required this.week, required this.user});
  final WeekNutrition week;
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final proteinGoal = user.weeklyProteinGoal;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(slideRoute(const NutritionPage())),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: AppColors.success.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(18)),
          child: Row(
            children: [
              const Text('🥗', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('This week', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                    Text(
                      '${week.calories} kcal · ${week.protein}${proteinGoal > 0 ? '/$proteinGoal' : ''} g protein · ${plural(week.mealCount, 'meal')}',
                      style: const TextStyle(color: AppColors.body, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _WhatsAppTile extends StatelessWidget {
  const _WhatsAppTile();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => launchUrl(
          Uri.https('wa.me', '/${AppConfig.whatsappNumber}', {'text': 'Hi QuickBite! What can I get for dinner under ₹300?'}),
          mode: LaunchMode.externalApplication,
        ),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: const Color(0xFF25D366).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
          child: const Row(
            children: [
              Text('💬', style: TextStyle(fontSize: 22)),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Order on WhatsApp', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                    Text('Chat in English, Malayalam or Hindi', style: TextStyle(color: AppColors.body, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.open_in_new_rounded, color: AppColors.muted, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
