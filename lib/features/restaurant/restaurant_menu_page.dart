import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/catalog.dart';
import '../../state/session.dart';

const _emojiChoices = [
  '🍛', '🍚', '🍗', '🥘', '🍲', '🫓', '🍔', '🍟', '🌭', '🍕', '🥖', '🍝', '🍜', '🥡', '🥟', '🌶️',
  '🍣', '🍱', '🥑', '🥗', '🐟', '🌯', '🌮', '🥞', '🥥', '🍰', '🧁', '🍩', '🍫', '🍨', '🧇', '🍮',
  '🥤', '🧋', '☕', '🍵', '🧃', '🥛',
];

class RestaurantMenuPage extends StatelessWidget {
  const RestaurantMenuPage({super.key});

  Future<void> _edit(BuildContext context, String restaurantId, [FoodItem? existing]) async {
    final repo = context.read<AppRepository>();
    final result = await showModalBottomSheet<_EditResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DishEditor(restaurantId: restaurantId, existing: existing),
    );
    if (result == null || !context.mounted) return;
    try {
      if (result.delete) {
        await repo.deleteFood(existing!.id);
        if (context.mounted) showSnack(context, '${existing.name} removed from menu');
      } else {
        await repo.saveFood(result.food!);
        if (context.mounted) showSnack(context, existing == null ? '${result.food!.name} added to menu' : 'Dish updated');
      }
    } on AppException catch (e) {
      if (context.mounted) showSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Null while signing out (this screen is still fading away).
    final rid = context.watch<Session>().user?.restaurantId;
    if (rid == null) return const SizedBox.shrink();
    final catalog = context.watch<Catalog>();
    final repo = context.read<AppRepository>();
    final menu = catalog.menuOf(rid);
    final groups = <FoodCategory, List<FoodItem>>{};
    for (final f in menu) {
      groups.putIfAbsent(categoryById(f.category), () => []).add(f);
    }
    final available = menu.where((f) => f.isAvailable).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Menu'), automaticallyImplyLeading: false),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, rid),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add dish'),
      ),
      body: menu.isEmpty
          ? EmptyState(
              emoji: '🍳',
              title: 'Your menu is empty',
              message: 'Add your first dish so customers can start ordering.',
              actionLabel: 'Add a dish',
              onAction: () => _edit(context, rid),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
              children: [
                InfoBanner(
                  icon: Icons.inventory_2_outlined,
                  text: '$available of ${menu.length} dishes are in stock. Toggle a dish off when you run out — customers see it instantly.',
                ),
                for (final entry in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
                    child: Text('${entry.key.emoji}  ${entry.key.name}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                  for (final f in entry.value)
                    AppCard(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      onTap: () => _edit(context, rid, f),
                      child: Row(
                        children: [
                          Opacity(
                            opacity: f.isAvailable ? 1 : 0.4,
                            child: FoodArt(emoji: f.emoji, color: f.colorValue, width: 58, height: 58, radius: 16),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    VegMark(isVeg: f.isVeg, size: 12),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(f.name,
                                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Text(money(f.price), style: const TextStyle(fontWeight: FontWeight.w700)),
                                    if (f.isPopular) ...[
                                      const SizedBox(width: 8),
                                      const Text('★ Bestseller', style: TextStyle(color: AppColors.accent, fontSize: 11.5, fontWeight: FontWeight.w600)),
                                    ],
                                  ],
                                ),
                                Text(
                                  f.isAvailable ? 'In stock' : 'Out of stock',
                                  style: TextStyle(fontSize: 11.5, color: f.isAvailable ? AppColors.success : AppColors.nonVeg),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: f.isAvailable,
                            onChanged: (v) => repo.saveFood(f.copyWith(isAvailable: v)),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}

class _EditResult {
  const _EditResult.save(FoodItem this.food) : delete = false;
  const _EditResult.delete()
      : food = null,
        delete = true;
  final FoodItem? food;
  final bool delete;
}

class _DishEditor extends StatefulWidget {
  const _DishEditor({required this.restaurantId, this.existing});
  final String restaurantId;
  final FoodItem? existing;

  @override
  State<_DishEditor> createState() => _DishEditorState();
}

class _DishEditorState extends State<_DishEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _desc = TextEditingController(text: widget.existing?.description);
  late final _price = TextEditingController(text: widget.existing == null ? '' : widget.existing!.price.toStringAsFixed(0));
  late String _category = widget.existing?.category ?? kCategories.first.id;
  late String _emoji = widget.existing?.emoji ?? categoryById(_category).emoji;
  late bool _veg = widget.existing?.isVeg ?? true;
  late bool _popular = widget.existing?.isPopular ?? false;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _price.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final price = double.parse(_price.text.trim());
    final cat = categoryById(_category);
    final existing = widget.existing;
    final food = existing == null
        ? FoodItem(
            id: 'f_${DateTime.now().millisecondsSinceEpoch}',
            restaurantId: widget.restaurantId,
            name: _name.text.trim(),
            description: _desc.text.trim(),
            price: price,
            category: cat.id,
            emoji: _emoji,
            color: cat.color,
            isVeg: _veg,
            isPopular: _popular,
            rating: 4.5,
          )
        : existing.copyWith(
            name: _name.text.trim(),
            description: _desc.text.trim(),
            price: price,
            category: cat.id,
            emoji: _emoji,
            color: cat.color,
            isVeg: _veg,
            isPopular: _popular,
          );
    Navigator.pop(context, _EditResult.save(food));
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(
      context,
      title: 'Delete dish?',
      message: '"${widget.existing!.name}" will be removed from your menu.',
      confirm: 'Delete',
      destructive: true,
    );
    if (ok && mounted) Navigator.pop(context, const _EditResult.delete());
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Form(
          key: _form,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(widget.existing == null ? 'Add a dish' : 'Edit dish',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  ),
                  if (widget.existing != null)
                    IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded, color: AppColors.nonVeg)),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: FoodArt(emoji: _emoji, color: Color(categoryById(_category).color), width: 96, height: 96, radius: 24),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'Dish name'),
                validator: (v) => (v == null || v.trim().length < 2) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(hintText: 'Price', prefixText: '₹ '),
                validator: (v) {
                  final p = double.tryParse(v?.trim() ?? '');
                  return (p == null || p <= 0) ? 'Enter a valid price' : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _desc,
                maxLines: 3,
                minLines: 2,
                decoration: const InputDecoration(hintText: 'Description (ingredients, portion size)'),
              ),
              const SizedBox(height: 16),
              const Text('Category', style: TextStyle(fontWeight: FontWeight.w600)),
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
                      labelStyle: TextStyle(color: _category == c.id ? AppColors.primary : AppColors.body, fontSize: 12.5),
                      side: BorderSide(color: _category == c.id ? AppColors.primary : AppColors.line),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Picture', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final e in _emojiChoices)
                    GestureDetector(
                      onTap: () => setState(() => _emoji = e),
                      child: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _emoji == e ? AppColors.primary.withValues(alpha: 0.12) : AppColors.field,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _emoji == e ? AppColors.primary : Colors.transparent, width: 1.5),
                        ),
                        child: Text(e, style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Vegetarian', style: TextStyle(fontWeight: FontWeight.w600)),
                value: _veg,
                onChanged: (v) => setState(() => _veg = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mark as bestseller', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Shown in "Popular right now" on the customer home screen'),
                value: _popular,
                onChanged: (v) => setState(() => _popular = v),
              ),
              const SizedBox(height: 12),
              GradientButton(label: widget.existing == null ? 'Add to menu' : 'Save changes', onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
