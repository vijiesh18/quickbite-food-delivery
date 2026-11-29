import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../app_host.dart';
import '../../core/config.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/session.dart';
import '../customer/addresses_page.dart';
import '../customer/favorites_page.dart';
import '../customer/nutrition_page.dart';

/// Account screen shared by every role. [extraTiles] adds role-specific rows.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, this.extraTiles = const []});
  final List<Widget> extraTiles;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Future<void> _editProfile(AppUser user) async {
    final name = TextEditingController(text: user.name);
    final phone = TextEditingController(text: user.phone);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Edit profile', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 18),
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'Full name', prefixIcon: Icon(Icons.person_outline_rounded)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(hintText: 'Mobile number', prefixIcon: Icon(Icons.phone_outlined)),
            ),
            const SizedBox(height: 20),
            GradientButton(label: 'Save changes', onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
    if (saved == true && name.text.trim().isNotEmpty && mounted) {
      await context.read<Session>().updateProfile(name: name.text, phone: phone.text);
      if (mounted) showSnack(context, 'Profile updated');
    }
    name.dispose();
    phone.dispose();
  }

  Future<void> _switchMode(BuildContext context, bool inDemo) async {
    final host = AppHost.of(context);
    final ok = await confirmDialog(
      context,
      title: inDemo ? 'Leave the demo?' : 'Open the demo?',
      message: inDemo
          ? 'The app will switch to the live service, where you sign in with a real account. Demo data stays on this device.'
          : 'The app will switch to sample data on this device, with one-tap demo accounts. Your live account stays signed in for when you come back.',
      confirm: inDemo ? 'Go live' : 'Open demo',
    );
    if (ok) await host.switchTo(demo: !inDemo);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final repo = context.read<AppRepository>();
    final user = session.user;
    if (user == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Account'), automaticallyImplyLeading: false),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          AppCard(
            child: Row(
              children: [
                InitialsAvatar(initials: user.initials, size: 62),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(user.email, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                      if (user.phone.isNotEmpty)
                        Text(user.phone, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(user.role.icon, size: 14, color: AppColors.primary),
                            const SizedBox(width: 5),
                            Text(user.role.label,
                                style: const TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _editProfile(user),
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Edit profile',
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (user.role == UserRole.customer)
            _Group(children: [
              _Tile(
                icon: Icons.location_on_outlined,
                title: 'Saved addresses',
                subtitle: '${user.addresses.length} saved',
                onTap: () => Navigator.of(context).push(slideRoute(const AddressesPage())),
              ),
              _Tile(
                icon: Icons.favorite_border_rounded,
                title: 'Favourites',
                subtitle: '${user.favorites.length} dishes',
                onTap: () => Navigator.of(context).push(slideRoute(const FavoritesPage())),
              ),
              _Tile(
                icon: Icons.monitor_heart_outlined,
                title: 'Nutrition, goals & allergies',
                subtitle: [
                  if (user.mealCalorieGoal > 0) '${user.mealCalorieGoal} kcal per meal',
                  if (user.weeklyProteinGoal > 0) '${user.weeklyProteinGoal} g protein a week',
                  if (user.allergies.isNotEmpty) 'avoiding ${user.allergies.map((a) => allergenById(a)?.label.toLowerCase() ?? a).join(', ')}',
                ].join(' · ').ifEmpty('Track calories and protein, set foods to avoid'),
                onTap: () => Navigator.of(context).push(slideRoute(const NutritionPage())),
              ),
              _Tile(
                icon: Icons.local_offer_outlined,
                title: 'Offers & promo codes',
                subtitle: kPromos.map((p) => p.code).join(', '),
                onTap: () => _showOffers(context),
              ),
            ]),
          ...widget.extraTiles,
          _Group(children: [
            if (repo.isDemo)
              _SwitchTile(
                icon: Icons.smart_toy_outlined,
                title: 'Auto-run restaurant & rider',
                subtitle: 'Demo: orders move forward on their own. Turn off to handle them yourself as a restaurant or rider.',
                value: repo.simulateFulfilment,
                onChanged: (v) => setState(() => repo.simulateFulfilment = v),
              ),
            _Tile(
              icon: Icons.storage_rounded,
              title: 'Data source',
              subtitle: AppHost.of(context).liveAvailable
                  ? '${repo.backendLabel}\nTap to switch to ${repo.isDemo ? 'the live app' : 'the demo'}'
                  : repo.backendLabel,
              onTap: AppHost.of(context).liveAvailable ? () => _switchMode(context, repo.isDemo) : null,
            ),
            if (repo.isDemo)
              _Tile(
                icon: Icons.restart_alt_rounded,
                title: 'Reset demo data',
                subtitle: 'Restore the sample restaurants, accounts and clear orders',
                onTap: () async {
                  final ok = await confirmDialog(
                    context,
                    title: 'Reset demo data?',
                    message: 'All orders and changes made on this device will be erased.',
                    confirm: 'Reset',
                    destructive: true,
                  );
                  if (!ok) return;
                  await repo.resetDemoData();
                  if (context.mounted) showSnack(context, 'Demo data restored');
                },
              ),
            _Tile(
              icon: Icons.info_outline_rounded,
              title: 'About ${AppConfig.appName}',
              subtitle: AppConfig.tagline,
              onTap: () => showAboutDialog(
                context: context,
                applicationName: AppConfig.appName,
                applicationVersion: '2.1.0',
                applicationLegalese: 'Customer, restaurant and delivery partner app in one.',
              ),
            ),
          ]),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => signOutEverywhere(context),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.nonVeg),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  void _showOffers(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const Text('Available offers', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          for (final p in kPromos)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PromoTicket(promo: p),
            ),
        ],
      ),
    );
  }
}

/// Coupon-style card for a promo code.
class PromoTicket extends StatelessWidget {
  const PromoTicket({super.key, required this.promo, this.trailing});
  final Promo promo;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = Color(promo.color);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.withValues(alpha: 0.3)),
        color: c.withValues(alpha: 0.06),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Text(promo.emoji, style: const TextStyle(fontSize: 30)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(promo.title, style: TextStyle(color: c, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(promo.description, style: const TextStyle(color: AppColors.body, fontSize: 12.5)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c, width: 1.2),
                  ),
                  child: Text(promo.code, style: TextStyle(color: c, fontWeight: FontWeight.w700, letterSpacing: 1, fontSize: 12)),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(indent: 68),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, this.subtitle, this.onTap});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: AppColors.field, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: AppColors.body, size: 21),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({required this.icon, required this.title, required this.subtitle, required this.value, required this.onChanged});
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: AppColors.field, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: AppColors.body, size: 21),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
      subtitle: Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
      trailing: Switch(value: value, onChanged: onChanged),
      onTap: () => onChanged(!value),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
