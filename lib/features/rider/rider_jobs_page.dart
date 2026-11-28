import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
    required this.hasActiveJob,
    required this.onAccepted,
  });

  final bool online;
  final ValueChanged<bool> onOnlineChanged;
  final bool hasActiveJob;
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
                              for (final j in jobs)
                                _JobCard(key: ValueKey(j.id), order: j, blocked: hasActiveJob, onAccepted: onAccepted),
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
  const _JobCard({super.key, required this.order, required this.blocked, required this.onAccepted});
  final FoodOrder order;
  final bool blocked;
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
            label: widget.blocked ? 'Finish your current delivery first' : 'Accept delivery',
            icon: widget.blocked ? null : Icons.check_rounded,
            height: 48,
            loading: _busy,
            onPressed: widget.blocked ? null : _accept,
          ),
        ],
      ),
    );
  }
}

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
