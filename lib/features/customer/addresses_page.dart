import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/session.dart';

/// Saved addresses. With [selectMode], tapping one selects it for delivery.
class AddressesPage extends StatelessWidget {
  const AddressesPage({super.key, this.selectMode = false});
  final bool selectMode;

  Future<void> _edit(BuildContext context, [Address? existing]) async {
    final session = context.read<Session>();
    final result = await showModalBottomSheet<Address>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddressForm(existing: existing),
    );
    if (result == null) return;
    await session.saveAddress(result);
    if (selectMode && existing == null && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final addresses = session.user?.addresses ?? const <Address>[];
    final selected = session.selectedAddress?.id;

    return Scaffold(
      appBar: AppBar(title: Text(selectMode ? 'Choose delivery address' : 'Saved addresses')),
      body: addresses.isEmpty
          ? EmptyState(
              emoji: '📍',
              title: 'No saved addresses',
              message: 'Add your home or work address to start ordering.',
              actionLabel: 'Add address',
              onAction: () => _edit(context),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
              children: [
                for (final a in addresses)
                  AppCard(
                    margin: const EdgeInsets.only(bottom: 12),
                    onTap: () {
                      session.selectAddress(a.id);
                      if (selectMode) Navigator.pop(context);
                    },
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: a.id == selected ? AppColors.primary : AppColors.field,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(a.icon, color: a.id == selected ? Colors.white : AppColors.body),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  if (a.id == selected) ...[
                                    const SizedBox(width: 8),
                                    const Text('DELIVERING HERE',
                                        style: TextStyle(color: AppColors.success, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(a.full, style: const TextStyle(color: AppColors.body, fontSize: 13, height: 1.4)),
                              if (a.instructions.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text('📝 ${a.instructions}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                                ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert_rounded, color: AppColors.muted),
                          onSelected: (v) async {
                            if (v == 'edit') {
                              _edit(context, a);
                            } else {
                              final ok = await confirmDialog(
                                context,
                                title: 'Delete address?',
                                message: 'Remove "${a.label}" from your saved addresses?',
                                confirm: 'Delete',
                                destructive: true,
                              );
                              if (ok) await session.deleteAddress(a.id);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(value: 'delete', child: Text('Delete')),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
      floatingActionButton: addresses.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _edit(context),
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_location_alt_rounded),
              label: const Text('Add new address'),
            ),
    );
  }
}

class _AddressForm extends StatefulWidget {
  const _AddressForm({this.existing});
  final Address? existing;

  @override
  State<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<_AddressForm> {
  final _form = GlobalKey<FormState>();
  late String _label = widget.existing?.label ?? 'Home';
  late final _line1 = TextEditingController(text: widget.existing?.line1);
  late final _line2 = TextEditingController(text: widget.existing?.line2);
  late final _notes = TextEditingController(text: widget.existing?.instructions);

  @override
  void dispose() {
    _line1.dispose();
    _line2.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      Address(
        id: widget.existing?.id ?? 'a_${DateTime.now().millisecondsSinceEpoch}',
        label: _label,
        line1: _line1.text.trim(),
        line2: _line2.text.trim(),
        instructions: _notes.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.existing == null ? 'Add address' : 'Edit address',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  for (final l in const ['Home', 'Work', 'Other'])
                    ChoiceChip(
                      label: Text(l),
                      selected: _label == l,
                      onSelected: (_) => setState(() => _label = l),
                      labelStyle: TextStyle(color: _label == l ? AppColors.primary : AppColors.body, fontWeight: FontWeight.w600),
                      side: BorderSide(color: _label == l ? AppColors.primary : AppColors.line),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _line1,
                decoration: const InputDecoration(hintText: 'House / flat no., building', prefixIcon: Icon(Icons.home_work_outlined)),
                validator: (v) => (v == null || v.trim().length < 3) ? 'Enter your house or flat details' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _line2,
                decoration: const InputDecoration(hintText: 'Area, city, PIN code', prefixIcon: Icon(Icons.map_outlined)),
                validator: (v) => (v == null || v.trim().length < 3) ? 'Enter the area and city' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                decoration: const InputDecoration(hintText: 'Directions for the rider (optional)', prefixIcon: Icon(Icons.directions_outlined)),
              ),
              const SizedBox(height: 20),
              GradientButton(label: 'Save address', onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
