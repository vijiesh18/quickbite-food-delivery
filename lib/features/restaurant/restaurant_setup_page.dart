import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/location.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/catalog.dart';
import '../../state/session.dart';

/// First screen for a restaurant partner without a restaurant: create a new
/// one, or claim one of the unclaimed sample restaurants.
class RestaurantSetupPage extends StatefulWidget {
  const RestaurantSetupPage({super.key});

  @override
  State<RestaurantSetupPage> createState() => _RestaurantSetupPageState();
}

class _RestaurantSetupPageState extends State<RestaurantSetupPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _tagline = TextEditingController();
  final _cuisines = TextEditingController();
  final _address = TextEditingController();
  String _category = kCategories.first.id;
  bool _busy = false;
  String? _claiming;
  bool _seeding = false;
  bool _locating = false;
  ({double lat, double lng})? _pin; // pickup point from GPS

  @override
  void dispose() {
    _name.dispose();
    _tagline.dispose();
    _cuisines.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    }
  }

  /// Fills the pickup address from the device location (GPS).
  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    try {
      final loc = await LocationService.detect();
      if (!mounted) return;
      setState(() {
        _pin = (lat: loc.latitude, lng: loc.longitude);
        if (loc.hasAddress) _address.text = [loc.line1, loc.line2].where((p) => p.isNotEmpty).join(', ');
      });
      showSnack(context, loc.hasAddress ? 'Pickup location set from GPS' : 'Location pinned. Please type the street address too.');
    } on LocationException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    final user = context.read<Session>().user!;
    final repo = context.read<AppRepository>();
    final cat = categoryById(_category);
    final cuisines = _cuisines.text.split(',').map((c) => c.trim()).where((c) => c.isNotEmpty).toList();
    setState(() => _busy = true);
    // Pin the pickup point for the delivery map: GPS if used, else look up the typed address.
    var pin = _pin;
    if (pin == null) {
      final hit = await LocationService.geocode(_address.text);
      if (hit != null) pin = (lat: hit.latitude, lng: hit.longitude);
    }
    if (!mounted) return;
    await _run(() => repo.createRestaurant(
          user,
          Restaurant(
            id: 'r_${DateTime.now().millisecondsSinceEpoch}',
            name: _name.text.trim(),
            tagline: _tagline.text.trim(),
            cuisines: cuisines.isEmpty ? [cat.name] : cuisines,
            rating: 4.5,
            emoji: cat.emoji,
            color: cat.color,
            address: _address.text.trim(),
            deliveryMinutes: 30,
            deliveryFee: 29,
            distanceKm: 2.5,
            latitude: pin?.lat,
            longitude: pin?.lng,
          ),
        ));
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _claim(Restaurant r) async {
    final user = context.read<Session>().user!;
    final repo = context.read<AppRepository>();
    setState(() => _claiming = r.id);
    await _run(() => repo.claimRestaurant(user, r));
    if (mounted) setState(() => _claiming = null);
  }

  Future<void> _seed() async {
    final repo = context.read<AppRepository>();
    setState(() => _seeding = true);
    await _run(repo.loadSampleCatalog);
    if (mounted) setState(() => _seeding = false);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    if (user == null) return const SizedBox.shrink();
    final catalog = context.watch<Catalog>();
    final repo = context.read<AppRepository>();
    final unclaimed = catalog.restaurants.where((r) => r.ownerId == null).toList();
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Partner setup'),
        automaticallyImplyLeading: false,
        actions: [
          TextButton(onPressed: () => signOutEverywhere(context), child: const Text('Sign out')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Text('Welcome, ${user.firstName}! 👨‍🍳', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text(
            'Set up your restaurant to start receiving orders.',
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 20),
          AppCard(
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Create a new restaurant', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(hintText: 'Restaurant name', prefixIcon: Icon(Icons.storefront_outlined)),
                    validator: (v) => (v == null || v.trim().length < 2) ? 'Enter a name' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _tagline,
                    decoration: const InputDecoration(hintText: 'Tagline (e.g. Home-style thalis)', prefixIcon: Icon(Icons.short_text_rounded)),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _cuisines,
                    decoration: const InputDecoration(hintText: 'Cuisines, comma separated', prefixIcon: Icon(Icons.restaurant_menu_rounded)),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _address,
                    decoration: const InputDecoration(hintText: 'Pickup address', prefixIcon: Icon(Icons.location_on_outlined)),
                    validator: (v) => (v == null || v.trim().length < 3) ? 'Enter the pickup address' : null,
                    onChanged: (_) => _pin = null,
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _locating ? null : _useMyLocation,
                      icon: _locating
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(_pin == null ? Icons.my_location_rounded : Icons.where_to_vote_rounded, size: 18),
                      label: Text(_pin == null ? "I'm at the restaurant: use my current location" : 'Pickup pinned from GPS'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('Main category', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in kCategories)
                        ChoiceChip(
                          label: Text('${c.emoji} ${c.name}'),
                          selected: _category == c.id,
                          onSelected: (_) => setState(() => _category = c.id),
                          labelStyle: TextStyle(color: _category == c.id ? AppColors.primary : AppColors.body),
                          side: BorderSide(color: _category == c.id ? AppColors.primary : AppColors.line),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  GradientButton(label: 'Create restaurant', onPressed: _create, loading: _busy),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Or manage a sample restaurant', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Great for trying the partner tools with a ready-made menu.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(height: 12),
          if (unclaimed.isEmpty)
            repo.isDemo
                ? const InfoBanner(icon: Icons.info_outline_rounded, text: 'All sample restaurants are already managed by other partner accounts.')
                : InfoBanner(
                    icon: Icons.cloud_download_outlined,
                    text: 'Your Firebase project has no unclaimed restaurants. Load the sample catalog (8 restaurants, 48 dishes) to get started.',
                    action: _seeding ? 'Loading…' : 'Load',
                    onAction: _seeding ? null : _seed,
                  )
          else
            for (final r in unclaimed)
              AppCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    FoodArt(emoji: r.emoji, color: r.colorValue, width: 52, height: 52, radius: 16),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(r.cuisineLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    _claiming == r.id
                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4))
                        : TextButton(onPressed: _claiming == null ? () => _claim(r) : null, child: const Text('Manage')),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
