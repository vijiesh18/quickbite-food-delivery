import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/customer_nav.dart';
import 'order_tracking_page.dart';

class OrderPlacedPage extends StatelessWidget {
  const OrderPlacedPage({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _home(context);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              children: [
                const Spacer(),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      gradient: AppColors.brandGradient,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 40, offset: const Offset(0, 16)),
                      ],
                    ),
                    child: const Icon(Icons.check_rounded, color: Colors.white, size: 80),
                  ),
                ),
                const SizedBox(height: 36),
                Text('Order placed! 🎉', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('Order #$orderId', style: t.titleMedium?.copyWith(color: AppColors.primary, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                Text(
                  'The restaurant will confirm your order shortly.\nYou can follow every step live.',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium?.copyWith(color: AppColors.muted, height: 1.6),
                ),
                const Spacer(),
                GradientButton(
                  label: 'Track my order',
                  icon: Icons.delivery_dining_rounded,
                  // Drop the checkout screens so Back from tracking returns home.
                  onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                    slideRoute(OrderTrackingPage(orderId: orderId)),
                    (r) => r.isFirst,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(onPressed: () => _home(context), child: const Text('Back to home')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _home(BuildContext context) {
    context.read<CustomerNav>().go(CustomerNav.home);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}
