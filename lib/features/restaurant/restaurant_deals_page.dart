import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/catalog.dart';
import '../../state/session.dart';

/// Restaurant partners post end-of-day surplus as discounted pickup bags.
class RestaurantDealsPage extends StatelessWidget {
  const RestaurantDealsPage({super.key});

  Future<void> _edit(BuildContext context, Restaurant r, [SurplusDeal? existing]) async {
    final deal = await showModalBottomSheet<SurplusDeal>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DealEditor(restaurant: r, existing: existing),
    );
    if (deal == null || !context.mounted) return;
    try {
      await context.read<AppRepository>().saveDeal(deal);
      if (context.mounted) showSnack(context, existing == null ? 'Surplus deal posted 🌱' : 'Deal updated');
    } on AppException catch (e) {
      if (context.mounted) showSnack(context, e.message, error: true);
    }
  }

  Future<void> _end(BuildContext context, SurplusDeal d) async {
    final ok = await confirmDialog(
      context,
      title: 'End this deal?',
      message: 'Customers will no longer see "${d.title}". Reservations already made stay valid.',
      confirm: 'End deal',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await context.read<AppRepository>().deleteDeal(d.id);
  }

  @override
  Widget build(BuildContext context) {
    final rid = context.watch<Session>().user?.restaurantId;
    if (rid == null) return const SizedBox.shrink();
    final catalog = context.watch<Catalog>();
    final r = catalog.restaurant(rid);
    if (r == null) return const Center(child: CircularProgressIndicator());
    final mine = catalog.deals.where((d) => d.restaurantId == rid).toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    final live = mine.where((d) => d.isLive).toList();
    final ended = mine.where((d) => !d.isLive).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Surplus deals'), automaticallyImplyLeading: false),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, r),
        backgroundColor: AppColors.success,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.eco_rounded),
        label: const Text('Post surplus'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          const InfoBanner(
            icon: Icons.eco_rounded,
            color: AppColors.success,
            text: "Got food left at closing? Post it as a discounted bag. Nearby customers reserve it and collect it from you, so it doesn't go to waste and you still earn.",
          ),
          const SizedBox(height: 14),
          if (mine.isEmpty)
            const EmptyState(
              emoji: '🥡',
              title: 'No deals yet',
              message: 'Post your first surplus bag tonight. It takes 20 seconds.',
            ),
          for (final d in live) _DealRow(deal: d, onEdit: () => _edit(context, r, d), onEnd: () => _end(context, d)),
          if (ended.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('Ended or sold out', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted)),
            const SizedBox(height: 8),
            for (final d in ended.take(10)) _DealRow(deal: d, onEdit: () => _edit(context, r, d), onEnd: () => _end(context, d)),
          ],
        ],
      ),
    );
  }
}

class _DealRow extends StatelessWidget {
  const _DealRow({required this.deal, required this.onEdit, required this.onEnd});
  final SurplusDeal deal;
  final VoidCallback onEdit;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final d = deal;
    return Opacity(
      opacity: d.isLive ? 1 : 0.6,
      child: AppCard(
        margin: const EdgeInsets.only(bottom: 12),
        onTap: onEdit,
        child: Row(
          children: [
            const Text('🥡', style: TextStyle(fontSize: 30)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                    '${money(d.price)} (was ${money(d.originalPrice)}) · ${d.qtyLeft} left',
                    style: const TextStyle(color: AppColors.body, fontSize: 12.5),
                  ),
                  Text('Pickup until ${clockTime(d.pickupUntil)}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ],
              ),
            ),
            IconButton(onPressed: onEnd, icon: const Icon(Icons.delete_outline_rounded), color: AppColors.nonVeg, tooltip: 'End deal'),
          ],
        ),
      ),
    );
  }
}

class _DealEditor extends StatefulWidget {
  const _DealEditor({required this.restaurant, this.existing});
  final Restaurant restaurant;
  final SurplusDeal? existing;

  @override
  State<_DealEditor> createState() => _DealEditorState();
}

class _DealEditorState extends State<_DealEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title ?? 'Surprise bag');
  late final _desc = TextEditingController(text: widget.existing?.description ?? '');
  late final _was = TextEditingController(text: widget.existing?.originalPrice.round().toString() ?? '');
  late final _price = TextEditingController(text: widget.existing?.price.round().toString() ?? '');
  late int _qty = widget.existing?.qtyLeft ?? 3;
  late int _hours = 2;
  late bool _veg = widget.existing?.isVeg ?? widget.restaurant.isPureVeg;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _was.dispose();
    _price.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final r = widget.restaurant;
    final now = DateTime.now().millisecondsSinceEpoch;
    final e = widget.existing;
    Navigator.pop(
      context,
      SurplusDeal(
        id: e?.id ?? 'd_${r.id}_$now',
        restaurantId: r.id,
        restaurantName: r.name,
        restaurantEmoji: r.emoji,
        color: r.color,
        title: _title.text.trim(),
        description: _desc.text.trim(),
        originalPrice: double.parse(_was.text),
        price: double.parse(_price.text),
        qtyLeft: _qty,
        pickupFromMs: e?.pickupFromMs ?? now,
        pickupUntilMs: now + _hours * 3600000,
        isVeg: _veg,
        latitude: r.latitude,
        longitude: r.longitude,
        address: r.address,
        createdAtMs: e?.createdAtMs ?? now,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.existing == null ? 'Post surplus food' : 'Edit deal',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(hintText: 'Title, e.g. Bakery surprise bag', prefixIcon: Icon(Icons.shopping_bag_outlined)),
                  validator: (v) => (v == null || v.trim().length < 3) ? 'Give it a short title' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _desc,
                  maxLines: 2,
                  decoration: const InputDecoration(hintText: "What's likely inside (optional)", prefixIcon: Icon(Icons.notes_rounded)),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _was,
                        keyboardType: TextInputType.number,
                        inputFormatters: digits,
                        decoration: const InputDecoration(hintText: 'Normal ₹', prefixIcon: Icon(Icons.sell_outlined)),
                        validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0 ? 'Enter a price' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _price,
                        keyboardType: TextInputType.number,
                        inputFormatters: digits,
                        decoration: const InputDecoration(hintText: 'Deal ₹', prefixIcon: Icon(Icons.local_offer_outlined)),
                        validator: (v) {
                          final p = int.tryParse(v ?? '') ?? 0;
                          final was = int.tryParse(_was.text) ?? 0;
                          if (p <= 0) return 'Enter a price';
                          if (was > 0 && p >= was) return 'Must be lower';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(child: Text('Bags available', style: TextStyle(fontWeight: FontWeight.w600))),
                    IconButton(onPressed: _qty > 1 ? () => setState(() => _qty--) : null, icon: const Icon(Icons.remove_circle_outline)),
                    Text('$_qty', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    IconButton(onPressed: () => setState(() => _qty++), icon: const Icon(Icons.add_circle_outline)),
                  ],
                ),
                const Text('Customers can collect for the next', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final h in [1, 2, 3, 4])
                      ChoiceChip(label: Text(plural(h, 'hour')), selected: _hours == h, onSelected: (_) => setState(() => _hours = h)),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Vegetarian'),
                  value: _veg,
                  onChanged: (v) => setState(() => _veg = v),
                ),
                const SizedBox(height: 8),
                GradientButton(label: widget.existing == null ? 'Post deal' : 'Save', icon: Icons.eco_rounded, onPressed: _save),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
