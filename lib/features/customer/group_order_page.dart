import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/live.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/catalog.dart';
import '../../state/session.dart';
import '../shared/order_widgets.dart';
import 'addresses_page.dart';
import 'order_tracking_page.dart';

/// Starts a group order at [restaurant] and opens it.
Future<void> startGroupOrder(BuildContext context, Restaurant restaurant) async {
  final user = context.read<Session>().user;
  if (user == null) return;
  final nav = Navigator.of(context);
  try {
    final group = await context.read<AppRepository>().createGroup(user, restaurant);
    nav.push(slideRoute(GroupOrderPage(code: group.code)));
  } on AppException catch (e) {
    if (context.mounted) showSnack(context, e.message, error: true);
  }
}

/// Asks for a group code and opens that group order.
Future<void> showJoinGroupDialog(BuildContext context) async {
  final code = await showDialog<String>(
    context: context,
    builder: (ctx) {
      final ctrl = TextEditingController();
      return AlertDialog(
        title: const Text('Join a group order'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          maxLength: 6,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 6),
          decoration: const InputDecoration(hintText: 'CODE', counterText: ''),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Join')),
        ],
      );
    },
  );
  final c = code?.trim().toUpperCase() ?? '';
  if (c.length != 6 || !context.mounted) return;
  Navigator.of(context).push(slideRoute(GroupOrderPage(code: c)));
}

class GroupOrderPage extends StatefulWidget {
  const GroupOrderPage({super.key, required this.code});
  final String code;

  @override
  State<GroupOrderPage> createState() => _GroupOrderPageState();
}

class _GroupOrderPageState extends State<GroupOrderPage> {
  bool _joined = false;
  bool _placing = false;
  String? _joinError;

  @override
  void initState() {
    super.initState();
    _join();
  }

  Future<void> _join() async {
    final user = context.read<Session>().user;
    if (user == null) return;
    try {
      await context.read<AppRepository>().joinGroup(widget.code, user);
      if (mounted) setState(() => _joined = true);
    } on AppException catch (e) {
      if (mounted) setState(() => _joinError = e.message);
    }
  }

  Future<void> _setQty(GroupCart g, FoodItem f, int qty) async {
    final user = context.read<Session>().user!;
    try {
      await context.read<AppRepository>().setGroupItem(g.code, user, f, qty);
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    }
  }

  void _share(GroupCart g) {
    final text = 'Join my QuickBite group order from ${g.restaurantName}! Add what you want and we\'ll split the bill. '
        'Code: ${g.code}  ${g.shareLink}';
    launchUrl(Uri.https('wa.me', '/', {'text': text}), mode: LaunchMode.externalApplication);
  }

  Future<void> _place(GroupCart current, Restaurant r) async {
    final session = context.read<Session>();
    final repo = context.read<AppRepository>();
    final nav = Navigator.of(context);
    final user = session.user!;
    final address = session.selectedAddress;
    if (address == null) {
      nav.push(slideRoute(const AddressesPage(selectMode: true)));
      return;
    }
    if (!r.canOrder) {
      showSnack(context, r.tooFar ? "${r.name} doesn't deliver to ${address.label}." : '${r.name} is closed right now.', error: true);
      return;
    }
    final upi = await _askUpi(current.hostUpi);
    if (upi == null || !mounted) return;
    setState(() => _placing = true);
    try {
      // Use the cart as it is now: friends (or a last tap) may have changed it.
      final g = await repo.watchGroup(current.code).first ?? current;
      if (upi.isNotEmpty) await repo.setGroupDetails(g.code, hostUpi: upi);
      // One line per dish, quantities added up across the group.
      final byFood = <String, OrderLine>{};
      for (final i in g.items) {
        final prev = byFood[i.foodId];
        byFood[i.foodId] = OrderLine(
          foodId: i.foodId,
          name: i.name,
          emoji: i.emoji,
          color: i.color,
          price: i.price,
          qty: (prev?.qty ?? 0) + i.qty,
          isVeg: i.isVeg,
        );
      }
      final subtotal = g.subtotal;
      final taxes = (subtotal * AppConfig.taxRate * 100).round() / 100;
      final fee = r.deliveryFee;
      const platform = AppConfig.platformFee;
      final total = ((subtotal + fee + platform + taxes) * 100).round() / 100;
      final eaters = {for (final i in g.items) i.uid: g.members[i.uid] ?? i.userName};
      final splits = splitBill(
        members: eaters,
        subtotals: {for (final uid in eaters.keys) uid: g.subtotalOf(uid)},
        deliveryFee: fee,
        platformFee: platform,
        taxes: taxes,
        discount: 0,
      );
      final km = r.distanceKm;
      final order = FoodOrder(
        id: newOrderId(),
        customerId: user.id,
        customerName: user.name,
        customerPhone: user.phone,
        restaurantId: r.id,
        restaurantName: r.name,
        restaurantEmoji: r.emoji,
        restaurantColor: r.color,
        restaurantAddress: r.address,
        restaurantLat: r.latitude,
        restaurantLng: r.longitude,
        restaurantOwnerId: r.ownerId,
        lines: byFood.values.toList(),
        subtotal: subtotal,
        deliveryFee: fee,
        platformFee: platform,
        taxes: taxes,
        discount: 0,
        total: total,
        address: address,
        payment: PaymentMethod.cod,
        status: OrderStatus.placed,
        createdAtMs: nowMs(),
        statusTimes: {OrderStatus.placed.name: nowMs()},
        note: 'Group order ${g.code} (${plural(eaters.length, 'person')})',
        prepMinutes: r.prep,
        travelMinutes: math.max(6, r.deliveryMinutes - r.prep),
        distanceKm: km,
        handoverCode: newHandoverCode(),
        groupId: g.code,
        splits: splits,
        memberIds: {user.id, ...eaters.keys}.toList(),
      );
      final id = await repo.placeGroupOrder(g.code, order);
      nav.pushReplacement(slideRoute(OrderTrackingPage(orderId: id)));
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  /// Optional UPI ID so friends can pay their share in one tap. Null = cancelled.
  Future<String?> _askUpi(String current) => showDialog<String>(
        context: context,
        builder: (ctx) {
          final ctrl = TextEditingController(text: current);
          return AlertDialog(
            title: const Text('Get paid back'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'You pay the restaurant (cash on delivery). Add your UPI ID and each friend gets a "Pay by UPI" button for their exact share.',
                  style: TextStyle(color: AppColors.body, height: 1.4),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(hintText: 'yourname@upi (optional)', prefixIcon: Icon(Icons.qr_code_2_rounded)),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
              FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Place order')),
            ],
          );
        },
      );

  Future<void> _payByUpi(GroupCart g, double amount) async {
    final uri = Uri(scheme: 'upi', host: 'pay', queryParameters: {
      'pa': g.hostUpi,
      'pn': g.hostName,
      'am': amount.toStringAsFixed(2),
      'cu': 'INR',
      'tn': 'QuickBite group order ${g.code}',
    });
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && mounted) {
      await Clipboard.setData(ClipboardData(text: g.hostUpi));
      if (mounted) showSnack(context, 'No UPI app found. ${g.hostName}\'s UPI ID was copied, so you can pay ${money(amount)} manually.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<AppRepository>();
    final me = context.watch<Session>().user;
    final catalog = context.watch<Catalog>();
    return Scaffold(
      appBar: AppBar(title: const Text('Group order')),
      body: _joinError != null
          ? EmptyState(emoji: '🔍', title: 'Group not found', message: _joinError!)
          : Live<GroupCart?>(
              stream: () => repo.watchGroup(widget.code),
              builder: (context, g) {
                if (g == null || me == null) {
                  return _joined
                      ? const EmptyState(emoji: '🔍', title: 'Group not found', message: 'Check the code and try again.')
                      : const Center(child: CircularProgressIndicator());
                }
                final isHost = g.hostId == me.id;
                final mine = g.itemsOf(me.id);
                final menu = catalog.menuOf(g.restaurantId).where((f) => f.isAvailable).toList();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                  children: [
                    _Header(group: g, onShare: () => _share(g)),
                    const SizedBox(height: 14),
                    _Members(group: g, me: me.id),
                    const SizedBox(height: 14),
                    if (!g.isOpen)
                      _OrderedCard(group: g, me: me, isHost: isHost, onPay: (a) => _payByUpi(g, a))
                    else ...[
                      if (!isHost)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: InfoBanner(
                            icon: Icons.hourglass_top_rounded,
                            text: 'Add your dishes below. ${g.hostName} will place the order for everyone and you pay back only your share.',
                          ),
                        ),
                      SectionCard(
                        title: 'Everyone\'s picks',
                        trailing: Text(money(g.subtotal), style: const TextStyle(fontWeight: FontWeight.w800)),
                        child: g.items.isEmpty
                            ? const Text('Nothing added yet. Pick your dishes below.', style: TextStyle(color: AppColors.muted))
                            : Column(
                                children: [
                                  for (final uid in g.members.keys)
                                    if (g.itemsOf(uid).isNotEmpty) _PersonItems(group: g, uid: uid, me: me.id),
                                ],
                              ),
                      ),
                      SectionCard(
                        title: mine.isEmpty ? 'Add your dishes' : 'Your dishes · ${money(g.subtotalOf(me.id))}',
                        child: Column(
                          children: [
                            for (final f in menu)
                              _MenuRow(
                                food: f,
                                qty: g.qtyOf(me.id, f.id),
                                onChanged: (q) => _setQty(g, f, q),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
      bottomNavigationBar: _joinError != null
          ? null
          : Live<GroupCart?>(
              stream: () => repo.watchGroup(widget.code),
              loading: const SizedBox.shrink(),
              builder: (context, g) {
                if (g == null || me == null || !g.isOpen || g.hostId != me.id) return const SizedBox.shrink();
                final r = catalog.restaurant(g.restaurantId);
                return SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: GradientButton(
                      label: g.items.isEmpty ? 'Add dishes to order' : 'Place group order',
                      trailing: g.items.isEmpty ? null : money(g.subtotal),
                      icon: Icons.groups_rounded,
                      loading: _placing,
                      onPressed: g.items.isEmpty || r == null ? null : () => _place(g, r),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.group, required this.onShare});
  final GroupCart group;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final g = group;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(g.restaurantEmoji, style: const TextStyle(fontSize: 30)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.restaurantName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
                    Text('Hosted by ${g.hostName}', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: g.code));
                    showSnack(context, 'Code ${g.code} copied');
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                    child: Column(
                      children: [
                        const Text('GROUP CODE', style: TextStyle(color: Colors.white70, fontSize: 10.5, letterSpacing: 1)),
                        Text(g.code, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 22, letterSpacing: 4)),
                      ],
                    ),
                  ),
                ),
              ),
              if (g.isOpen) ...[
                const SizedBox(width: 10),
                Column(
                  children: [
                    _HeaderButton(icon: Icons.share_rounded, label: 'WhatsApp', onTap: onShare),
                    const SizedBox(height: 6),
                    _HeaderButton(
                      icon: Icons.link_rounded,
                      label: 'Copy link',
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: g.shareLink));
                        showSnack(context, 'Invite link copied');
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              children: [
                Icon(icon, size: 16, color: AppColors.primary),
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ],
            ),
          ),
        ),
      );
}

class _Members extends StatelessWidget {
  const _Members({required this.group, required this.me});
  final GroupCart group;
  final String me;

  @override
  Widget build(BuildContext context) {
    final g = group;
    return SizedBox(
      height: 74,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final e in g.members.entries)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      InitialsAvatar(initials: e.value.substring(0, 1).toUpperCase(), size: 46),
                      if (e.key == g.hostId)
                        const Positioned(right: -4, top: -4, child: Text('👑', style: TextStyle(fontSize: 14))),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(e.key == me ? 'You' : e.value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PersonItems extends StatelessWidget {
  const _PersonItems({required this.group, required this.uid, required this.me});
  final GroupCart group;
  final String uid;
  final String me;

  @override
  Widget build(BuildContext context) {
    final items = group.itemsOf(uid);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(uid == me ? 'You' : (group.members[uid] ?? 'Friend'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(money(group.subtotalOf(uid)), style: const TextStyle(color: AppColors.body, fontWeight: FontWeight.w600)),
            ],
          ),
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text('${i.qty} × ${i.name}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.food, required this.qty, required this.onChanged});
  final FoodItem food;
  final int qty;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          FoodArt(emoji: food.emoji, color: food.colorValue, width: 44, height: 44, radius: 12),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    VegMark(isVeg: food.isVeg, size: 11),
                    const SizedBox(width: 6),
                    Expanded(child: Text(food.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                  ],
                ),
                Text(money(food.price), style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              ],
            ),
          ),
          if (qty == 0)
            OutlinedButton(
              onPressed: () => onChanged(1),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('ADD'),
            )
          else
            Row(
              children: [
                IconButton(onPressed: () => onChanged(qty - 1), icon: const Icon(Icons.remove_circle_outline_rounded), color: AppColors.primary),
                Text('$qty', style: const TextStyle(fontWeight: FontWeight.w800)),
                IconButton(onPressed: () => onChanged(qty + 1), icon: const Icon(Icons.add_circle_outline_rounded), color: AppColors.primary),
              ],
            ),
        ],
      ),
    );
  }
}

/// After the host has ordered: your share, paying it back, and tracking.
class _OrderedCard extends StatelessWidget {
  const _OrderedCard({required this.group, required this.me, required this.isHost, required this.onPay});
  final GroupCart group;
  final AppUser me;
  final bool isHost;
  final ValueChanged<double> onPay;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final repo = context.read<AppRepository>();
    final orderId = g.orderId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoBanner(
          icon: Icons.check_circle_rounded,
          color: AppColors.success,
          text: '${isHost ? 'You' : g.hostName} placed the order for everyone.',
          action: orderId == null ? null : 'Track',
          onAction: orderId == null
              ? null
              : () => Navigator.of(context).push(slideRoute(OrderTrackingPage(orderId: orderId))),
        ),
        const SizedBox(height: 14),
        if (orderId != null)
          Live<FoodOrder?>(
            stream: () => repo.watchOrder(orderId),
            loading: const SizedBox.shrink(),
            builder: (context, o) {
              if (o == null) return const SizedBox.shrink();
              final myShare = o.splits.where((s) => s.uid == me.id).firstOrNull;
              return SectionCard(
                title: 'Split bill',
                child: Column(
                  children: [
                    for (final s in o.splits)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(child: Text(s.uid == me.id ? '${s.name} (you)' : s.name)),
                            Text(money(s.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(width: 8),
                            if (isHost && s.uid != g.hostId)
                              Switch(
                                value: g.paid[s.uid] ?? false,
                                onChanged: (v) => repo.markGroupPaid(g.code, s.uid, v),
                              )
                            else
                              Icon(
                                (g.paid[s.uid] ?? false) ? Icons.check_circle_rounded : Icons.schedule_rounded,
                                color: (g.paid[s.uid] ?? false) ? AppColors.success : AppColors.muted,
                              ),
                          ],
                        ),
                      ),
                    if (isHost)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text('Switch a friend on once they have paid you back.',
                            style: TextStyle(color: AppColors.muted, fontSize: 12)),
                      ),
                    if (!isHost && myShare != null) ...[
                      const Divider(),
                      const SizedBox(height: 6),
                      if (g.paid[me.id] ?? false)
                        const InfoBanner(icon: Icons.check_circle_rounded, color: AppColors.success, text: 'You have paid your share. 🙌')
                      else ...[
                        if (g.hostUpi.isNotEmpty)
                          GradientButton(
                            label: 'Pay ${money(myShare.amount)} by UPI',
                            icon: Icons.qr_code_2_rounded,
                            onPressed: () => onPay(myShare.amount),
                          ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: () => repo.markGroupPaid(g.code, me.id, true),
                          child: Text("I've paid ${g.hostName} ${money(myShare.amount)}"),
                        ),
                      ],
                    ],
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
