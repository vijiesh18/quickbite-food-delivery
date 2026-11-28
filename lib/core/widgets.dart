import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/models.dart';
import 'config.dart';
import 'theme.dart';

const kSoftShadow = [
  BoxShadow(color: Color(0x12000000), blurRadius: 20, offset: Offset(0, 8)),
];

void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? AppColors.nonVeg : AppColors.ink,
    ));
}

/// White rounded card with a soft shadow.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.radius = 20,
    this.color = Colors.white,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Container(
      margin: margin,
      decoration: BoxDecoration(color: color, borderRadius: r, boxShadow: kSoftShadow),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Gradient "photo" for a dish or restaurant, drawn from its emoji and colour.
/// When [imageUrl] is set (e.g. uploaded to Firebase Storage) it is shown instead.
class FoodArt extends StatelessWidget {
  const FoodArt({
    super.key,
    required this.emoji,
    required this.color,
    this.width,
    this.height,
    this.radius = 20,
    this.circle = false,
    this.emojiScale = 0.5,
    this.imageUrl,
  });

  final String emoji;
  final Color color;
  final double? width;
  final double? height;
  final double radius;
  final bool circle;
  final double emojiScale;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = width ?? (c.maxWidth.isFinite ? c.maxWidth : 120.0);
      final h = height ?? (c.maxHeight.isFinite ? c.maxHeight : w);
      final s = math.min(w, h);
      final light = Color.lerp(color, Colors.white, 0.55)!;
      return Container(
        width: w,
        height: h,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          shape: circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circle ? null : BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [light, color],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -s * 0.18,
              top: -s * 0.22,
              child: _bubble(s * 0.75, 0.20),
            ),
            Positioned(
              left: -s * 0.15,
              bottom: -s * 0.25,
              child: _bubble(s * 0.6, 0.14),
            ),
            if (imageUrl != null)
              Positioned.fill(
                child: Image.network(
                  imageUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _emoji(s),
                ),
              )
            else
              _emoji(s),
          ],
        ),
      );
    });
  }

  Widget _bubble(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: alpha),
        ),
      );

  Widget _emoji(double s) => Center(
        child: Text(
          emoji,
          style: TextStyle(
            fontSize: s * emojiScale,
            height: 1.1,
            shadows: const [Shadow(color: Color(0x40000000), blurRadius: 14, offset: Offset(0, 6))],
          ),
        ),
      );
}

/// Indian-style veg / non-veg marker.
class VegMark extends StatelessWidget {
  const VegMark({super.key, required this.isVeg, this.size = 15});
  final bool isVeg;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = isVeg ? AppColors.veg : AppColors.nonVeg;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 1.5),
        borderRadius: BorderRadius.circular(3),
      ),
      alignment: Alignment.center,
      child: Container(
        width: size * 0.45,
        height: size * 0.45,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}

class RatingPill extends StatelessWidget {
  const RatingPill({super.key, required this.rating, this.count});
  final double rating;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: rating >= 4 ? AppColors.success : AppColors.accent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                rating.toStringAsFixed(1),
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.star_rounded, color: Colors.white, size: 13),
            ],
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 6),
          Text(
            '(${_compact(count!)})',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ],
    );
  }

  static String _compact(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';
}

/// Read-only or tappable row of stars.
class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.value, this.size = 16, this.onChanged});
  final double value;
  final double size;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final filled = value >= i + 1;
        final half = !filled && value > i;
        final icon = Icon(
          filled
              ? Icons.star_rounded
              : half
                  ? Icons.star_half_rounded
                  : Icons.star_outline_rounded,
          color: AppColors.star,
          size: size,
        );
        if (onChanged == null) return icon;
        return GestureDetector(
          onTap: () => onChanged!(i + 1),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: icon),
        );
      }),
    );
  }
}

/// "ADD" button that turns into a − qty + stepper.
class QtyStepper extends StatelessWidget {
  const QtyStepper({
    super.key,
    required this.qty,
    required this.onAdd,
    required this.onRemove,
    this.enabled = true,
    this.width = 92,
    this.height = 36,
  });

  final int qty;
  final VoidCallback onAdd;
  final VoidCallback onRemove;
  final bool enabled;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return Container(
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.field,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text('N/A', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, fontSize: 12)),
      );
    }
    if (qty == 0) {
      return SizedBox(
        width: width,
        height: height,
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.primary, width: 1.3),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onAdd,
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('ADD', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                SizedBox(width: 2),
                Icon(Icons.add_rounded, color: AppColors.primary, size: 18),
              ],
            ),
          ),
        ),
      );
    }
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          _btn(Icons.remove_rounded, onRemove),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Text(
                '$qty',
                key: ValueKey(qty),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          _btn(Icons.add_rounded, onAdd),
        ],
      ),
    );
  }

  Widget _btn(IconData icon, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: 30, height: height, child: Icon(icon, color: Colors.white, size: 18)),
      );
}

/// Primary call-to-action with the brand gradient.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.height = 56,
    this.trailing,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final double height;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final r = BorderRadius.circular(18);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled || loading ? 1 : 0.5,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: AppColors.brandGradient,
          borderRadius: r,
          boxShadow: enabled
              ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 8))]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: r,
            onTap: enabled ? onPressed : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: loading
                  ? const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
                      ),
                    )
                  : Row(
                      children: [
                        if (trailing != null)
                          Text(trailing!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: trailing != null ? MainAxisAlignment.end : MainAxisAlignment.center,
                            children: [
                              if (icon != null && trailing == null) ...[
                                Icon(icon, color: Colors.white, size: 20),
                                const SizedBox(width: 8),
                              ],
                              Flexible(
                                child: Text(
                                  label,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16, letterSpacing: 0.2),
                                ),
                              ),
                              if (icon != null && trailing != null) ...[
                                const SizedBox(width: 6),
                                Icon(icon, color: Colors.white, size: 20),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.action, this.onAction, this.padding});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(20, 24, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, fontSize: 19)),
          ),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.emoji,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String emoji;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.08), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(emoji, style: const TextStyle(fontSize: 54)),
            ),
            const SizedBox(height: 20),
            Text(title, textAlign: TextAlign.center, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: AppColors.muted, height: 1.5)),
            if (actionLabel != null) ...[
              const SizedBox(height: 24),
              SizedBox(width: 220, child: GradientButton(label: actionLabel!, onPressed: onAction, height: 50)),
            ],
          ],
        ),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, this.label});
  final OrderStatus status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.status(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 14, color: c),
          const SizedBox(width: 5),
          Text(label ?? status.label, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 30, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.headlineSmall?.copyWith(
          fontSize: size,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          height: 1,
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size * 1.55,
          height: size * 1.55,
          decoration: BoxDecoration(
            gradient: onDark ? null : AppColors.brandGradient,
            color: onDark ? Colors.white : null,
            borderRadius: BorderRadius.circular(size * 0.5),
          ),
          child: Icon(Icons.delivery_dining_rounded, color: onDark ? AppColors.primary : Colors.white, size: size * 0.98),
        ),
        SizedBox(width: size * 0.35),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: AppConfig.brandStart, style: TextStyle(color: onDark ? Colors.white : AppColors.ink)),
            TextSpan(
              text: AppConfig.brandEnd,
              style: TextStyle(color: onDark ? Colors.white.withValues(alpha: 0.85) : AppColors.primary),
            ),
          ]),
          style: base,
        ),
      ],
    );
  }
}

/// Coloured info strip, e.g. "Demo mode" notices.
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.icon, required this.text, this.color = AppColors.info, this.action, this.onAction});
  final IconData icon;
  final String text;
  final Color color;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: AppColors.body, fontSize: 12.5, height: 1.4))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

/// Circle avatar with initials on the brand gradient.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.initials, this.size = 48});
  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(gradient: AppColors.brandGradient, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.36),
      ),
    );
  }
}

/// Small rounded icon tile used in info rows.
class IconStat extends StatelessWidget {
  const IconStat({super.key, required this.icon, required this.label, required this.color});
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
          child: Icon(icon, color: color),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.body, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirm = 'Confirm',
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      content: Text(message, style: const TextStyle(color: AppColors.body, height: 1.4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          style: TextButton.styleFrom(foregroundColor: AppColors.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: destructive ? AppColors.nonVeg : AppColors.primary),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok ?? false;
}
