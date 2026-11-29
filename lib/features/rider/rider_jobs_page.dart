import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/batching.dart';
import '../../core/format.dart';
import '../../core/live.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/session.dart';
import 'demand_map.dart';

class RiderJobsPage extends StatelessWidget {
  const RiderJobsPage({
    super.key,
    required this.online,
    required this.onOnlineChanged,
    required this.active,
    required this.onAccepted,
  });

  final bool online;
  final ValueChanged<bool> onOnlineChanged;

  /// The rider's current trip (empty when free).
  final List<FoodOrder> active;
  final VoidCallback onAccepted;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    if (user == null) return const SizedBox.shrink();
    final repo = context.read<AppRepository>();
    final t = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 16, 6),
              child: Row(
                children: [
                  InitialsAvatar(initials: user.initials, size: 46),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Hi, ${user.firstName} 👋', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                        Text(online ? 'You are online and visible to restaurants' : 'You are offline',
                            style: t.bodySmall?.copyWith(color: AppColors.muted)),
                      ],
                    ),
                  ),
                  _OnlineToggle(online: online, onChanged: onOnlineChanged),
                ],
              ),
            ),
            if (repo.isDemo && repo.simulateFulfilment)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: InfoBanner(
                  icon: Icons.smart_toy_outlined,
                  text: 'Demo auto-run is on, so a built-in rider may grab ready orders first. Turn it off in Account to take every job yourself.',
                ),
              ),
            Expanded(
              child: !online
                  ? EmptyState(
                      emoji: '😴',
                      title: 'You are offline',
                      message: 'Go online to start receiving delivery requests near you.',
                      actionLabel: 'Go online',
                      onAction: () => onOnlineChanged(true),
                    )
                  : Live<List<FoodOrder>>(
                      stream: repo.watchAvailableJobs,
                      builder: (context, jobs) {
                        return ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          children: [
                            if (jobs.isEmpty) ...[
                              const AppCard(
                                margin: EdgeInsets.only(bottom: 14),
                                child: Row(
                                  children: [
                                    Text('📭', style: TextStyle(fontSize: 34)),
                                    SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('No requests right now', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                          SizedBox(height: 2),
                                          Text('New delivery requests pop up here automatically. Wait near the busy spots below.',
                                              style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.35)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const DemandMapCard(),
                            ] else ...[
                              if (active.isNotEmpty && active.every((o) => o.eco) && active.length < Batching.maxOrders)
                                const Padding(
                                  padding: EdgeInsets.only(bottom: 12),
                                  child: InfoBanner(
                                    icon: Icons.eco_rounded,
                                    color: AppColors.success,
                                    text: 'You are on an eco trip. Eco orders on your way can join it, up to 3 orders, until you pick up.',
                                  ),
                                ),
                              for (final j in _sorted(jobs))
                                _JobCard(key: ValueKey(j.id), order: j, fit: Batching.fit(active, j), batching: active.isNotEmpty, onAccepted: onAccepted),
                              const DemandMapCard(),
                            ],
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// While on a trip, jobs that fit it come first.
  List<FoodOrder> _sorted(List<FoodOrder> jobs) {
    if (active.isEmpty) return jobs;
    final fits = <FoodOrder>[], rest = <FoodOrder>[];
    for (final j in jobs) {
      (Batching.fit(active, j).ok ? fits : rest).add(j);
    }
    return [...fits, ...rest];
  }
}

class _OnlineToggle extends StatelessWidget {
  const _OnlineToggle({required this.online, required this.onChanged});
  final bool online;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final color = online ? AppColors.success : AppColors.muted;
    return GestureDetector(
      onTap: () => onChanged(!online),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(online ? 'Online' : 'Offline', style: TextStyle(color: color, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

class _JobCard extends StatefulWidget {
  const _JobCard({super.key, required this.order, required this.fit, required this.batching, required this.onAccepted});
  final FoodOrder order;

  /// Whether it can join the rider's trip ([batching]) or be taken at all.
  final BatchFit fit;
  final bool batching;
  final VoidCallback onAccepted;

  @override
  State<_JobCard> createState() => _JobCardState();
}

class _JobCardState extends State<_JobCard> {
  bool _busy = false;

  Future<void> _accept() async {
    final user = context.read<Session>().user!;
    setState(() => _busy = true);
    try {
      await context.read<AppRepository>().acceptJob(widget.order.id, user);
      widget.onAccepted();
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final ready = o.status == OrderStatus.ready;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FoodArt(emoji: o.restaurantEmoji, color: o.restaurantColorValue, width: 46, height: 46, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.restaurantName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                    Text('#${o.id} • ${plural(o.itemCount, 'item')}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(money(o.riderPayout), style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w800, fontSize: 18)),
                  const Text('you earn', style: TextStyle(color: AppColors.muted, fontSize: 11)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          _RoutePoint(
            color: AppColors.primary,
            icon: Icons.storefront_rounded,
            title: 'Pickup',
            text: o.restaurantAddress.isEmpty ? o.restaurantName : o.restaurantAddress,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 13),
            child: Container(width: 2, height: 14, color: AppColors.line),
          ),
          _RoutePoint(color: AppColors.success, icon: Icons.home_rounded, title: 'Drop', text: o.address.full),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              StatusChip(status: o.status, label: ready ? 'Ready now' : 'Being prepared'),
              if (o.eco) _tag('🌿 Eco · can share a trip', AppColors.success),
              if (widget.batching && widget.fit.ok)
                _tag('On your way · +${widget.fit.extraMinutes} min, +${widget.fit.extraKm} km', AppColors.info),
              if (o.payment == PaymentMethod.cod)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                  child: Text('Collect ${money(o.total)} cash',
                      style: const TextStyle(color: AppColors.accent, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: !widget.fit.ok
                ? (o.eco ? widget.fit.reason ?? 'Finish your current trip first' : 'Finish your current delivery first')
                : widget.batching
                    ? 'Add to your trip'
                    : 'Accept delivery',
            icon: !widget.fit.ok ? null : (widget.batching ? Icons.add_road_rounded : Icons.check_rounded),
            height: 48,
            loading: _busy,
            onPressed: widget.fit.ok ? _accept : null,
          ),
        ],
      ),
    );
  }
}

Widget _tag(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );

class _RoutePoint extends StatelessWidget {
  const _RoutePoint({required this.color, required this.icon, required this.title, required this.text});
  final Color color;
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 16),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
              Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13)),
            ],
          ),
        ),
      ],
    );
  }
}
