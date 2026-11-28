import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../core/location.dart';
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
  final _line1Focus = FocusNode();

  // GPS pin for this address (kept even if the text is edited afterwards).
  late double? _lat = widget.existing?.latitude;
  late double? _lng = widget.existing?.longitude;
  late final String _pinnedArea = widget.existing?.line2 ?? '';
  double? _accuracy;
  bool _detecting = false;
  bool _saving = false;
  String? _notice; // inline message under the location button
  bool _noticeIsError = false;

  static const _flatHint = 'Now add your house or flat number.';

  @override
  void initState() {
    super.initState();
    // Drop the "add your flat number" tip once they start typing it.
    _line1.addListener(() {
      if (_notice == _flatHint && _line1.text.trim().isNotEmpty) setState(() => _notice = null);
    });
  }

  @override
  void dispose() {
    _line1.dispose();
    _line2.dispose();
    _notes.dispose();
    _line1Focus.dispose();
    super.dispose();
  }

  Future<void> _detect() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _detecting = true;
      _notice = null;
    });
    try {
      final loc = await LocationService.detect();
      if (!mounted) return;
      setState(() {
        _lat = loc.latitude;
        _lng = loc.longitude;
        _accuracy = loc.accuracyMeters;
        if (loc.hasAddress) _line2.text = loc.line2;
        if (loc.line1.isNotEmpty && _line1.text.trim().isEmpty) _line1.text = loc.line1;
        if (!loc.hasAddress) {
          _notice = "We found your location but couldn't look up the street name. Please type the area and city.";
          _noticeIsError = true;
        } else if (loc.isApproximate) {
          _notice = 'Your phone shared an approximate location. Check the area below, or turn on precise location and detect again.';
          _noticeIsError = true;
        } else {
          _notice = _line1.text.trim().isEmpty ? _flatHint : null;
          _noticeIsError = false;
        }
      });
      if (_line1.text.trim().isEmpty) _line1Focus.requestFocus();
    } on LocationException catch (e) {
      if (!mounted) return;
      setState(() {
        _notice = e.message;
        _noticeIsError = true;
      });
      if (e.canOpenSettings) {
        final open = await confirmDialog(
          context,
          title: e.problem == LocationProblem.serviceOff ? 'Turn on location' : 'Allow location access',
          message: e.message,
          confirm: 'Open settings',
        );
        if (open) {
          e.problem == LocationProblem.serviceOff ? await Geolocator.openLocationSettings() : await Geolocator.openAppSettings();
        }
      }
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    var lat = _lat, lng = _lng;
    final area = _line2.text.trim();
    // Typed address with no GPS pin (or the area was retyped for an old pin):
    // look it up so the delivery map can still show it. Best effort.
    if (lat == null || (_accuracy == null && area != _pinnedArea)) {
      setState(() => _saving = true);
      final hit = await LocationService.geocode('${_line1.text.trim()}, $area') ?? await LocationService.geocode(area);
      if (!mounted) return;
      setState(() => _saving = false);
      lat = hit?.latitude;
      lng = hit?.longitude;
    }
    if (!mounted) return;
    Navigator.pop(
      context,
      Address(
        id: widget.existing?.id ?? 'a_${DateTime.now().millisecondsSinceEpoch}',
        label: _label,
        line1: _line1.text.trim(),
        line2: area,
        instructions: _notes.text.trim(),
        latitude: lat,
        longitude: lng,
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
              const SizedBox(height: 14),
              _DetectLocationButton(
                detecting: _detecting,
                latitude: _lat,
                longitude: _lng,
                accuracy: _accuracy,
                onTap: _detecting ? null : _detect,
              ),
              if (_notice != null) ...[
                const SizedBox(height: 10),
                InfoBanner(
                  icon: _noticeIsError ? Icons.info_outline_rounded : Icons.edit_location_alt_outlined,
                  color: _noticeIsError ? AppColors.accent : AppColors.success,
                  text: _notice!,
                ),
              ],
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
                focusNode: _line1Focus,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'House / flat no., building', prefixIcon: Icon(Icons.home_work_outlined)),
                validator: (v) => (v == null || v.trim().length < 3) ? 'Enter your house or flat details' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _line2,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'Area, city, PIN code', prefixIcon: Icon(Icons.map_outlined)),
                validator: (v) => (v == null || v.trim().length < 3) ? 'Enter the area and city' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                decoration: const InputDecoration(hintText: 'Directions for the rider (optional)', prefixIcon: Icon(Icons.directions_outlined)),
              ),
              const SizedBox(height: 20),
              GradientButton(label: 'Save address', onPressed: _saving ? null : _save, loading: _saving),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Use my current location": GPS + address lookup, with its live state.
class _DetectLocationButton extends StatelessWidget {
  const _DetectLocationButton({
    required this.detecting,
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.onTap,
  });

  final bool detecting;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pinned = latitude != null && longitude != null;
    final color = pinned && !detecting ? AppColors.success : AppColors.primary;
    final String title;
    final String subtitle;
    if (detecting) {
      title = 'Detecting your location…';
      subtitle = 'Getting a GPS fix and looking up the address';
    } else if (pinned) {
      title = accuracy == null ? 'Location pinned' : 'Location detected';
      final acc = accuracy == null
          ? ''
          : accuracy! < 1000
              ? 'Accurate to ±${accuracy!.round()} m · '
              : 'Approx. ±${(accuracy! / 1000).toStringAsFixed(1)} km · ';
      subtitle = '$acc${latitude!.toStringAsFixed(5)}, ${longitude!.toStringAsFixed(5)}';
    } else {
      title = 'Use my current location';
      subtitle = 'Detect your exact address with GPS';
    }

    return Material(
      color: color.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: detecting
                    ? const Padding(
                        padding: EdgeInsets.all(11),
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                      )
                    : Icon(pinned ? Icons.where_to_vote_rounded : Icons.my_location_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              if (pinned && !detecting)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Text('Detect again', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: 12.5)),
                )
              else if (!detecting)
                Icon(Icons.chevron_right_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
