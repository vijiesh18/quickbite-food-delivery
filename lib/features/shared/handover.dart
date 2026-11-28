import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

/// Shown to the customer: the code that proves they received the order.
class HandoverCodeCard extends StatelessWidget {
  const HandoverCodeCard({super.key, required this.order});
  final FoodOrder order;

  @override
  Widget build(BuildContext context) {
    final code = order.handoverCode;
    if (code.isEmpty) return const SizedBox.shrink();
    final pickup = order.isPickup;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: AppColors.success.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
            child: Icon(pickup ? Icons.storefront_rounded : Icons.verified_user_rounded, color: AppColors.success),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(pickup ? 'Pickup code' : 'Delivery code', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  pickup
                      ? 'Show this at the counter to collect your order.'
                      : 'Tell it to your rider only when you have your food.',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            children: [
              for (final ch in code.split(''))
                Container(
                  margin: const EdgeInsets.only(left: 4),
                  width: 26,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: AppColors.field, borderRadius: BorderRadius.circular(8)),
                  child: Text(ch, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Asks for the customer's 4-digit code. Returns true when it matches
/// [expected] (orders created before codes existed have none and pass).
Future<bool> askHandoverCode(BuildContext context, {required String expected, required String title}) async {
  if (expected.isEmpty) return true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _CodeDialog(expected: expected, title: title),
  );
  return ok ?? false;
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog({required this.expected, required this.title});
  final String expected;
  final String title;

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _check() {
    if (_code.text.trim() == widget.expected) {
      HapticFeedback.mediumImpact();
      Navigator.pop(context, true);
    } else {
      HapticFeedback.heavyImpact();
      setState(() => _error = "That code doesn't match. Ask the customer to check their app.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Ask the customer for the 4-digit code shown in their app.", style: TextStyle(color: AppColors.body)),
          const SizedBox(height: 14),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 14),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(counterText: '', errorText: _error, hintText: '••••'),
            onSubmitted: (_) => _check(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _check, child: const Text('Verify')),
      ],
    );
  }
}

/// Opens the camera (or a file picker on the web) and returns a small JPEG
/// as base64, small enough to store with the order. Null if cancelled.
Future<String?> takeProofPhoto(BuildContext context) async {
  try {
    final shot = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 480,
      maxHeight: 480,
      imageQuality: 55,
    );
    if (shot == null) return null;
    final bytes = await shot.readAsBytes();
    return base64Encode(bytes);
  } catch (e) {
    if (context.mounted) showSnack(context, "Couldn't open the camera: $e", error: true);
    return null;
  }
}

/// The rider's photo of where the order was left.
class ProofPhoto extends StatelessWidget {
  const ProofPhoto({super.key, required this.base64Jpeg, this.height = 180});
  final String base64Jpeg;
  final double height;

  @override
  Widget build(BuildContext context) {
    try {
      final bytes = base64Decode(base64Jpeg);
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.memory(bytes, height: height, width: double.infinity, fit: BoxFit.cover, gaplessPlayback: true),
      );
    } catch (_) {
      return const SizedBox.shrink();
    }
  }
}

/// "OTP verified at 8:42 PM" / "Left at the door (photo)" for delivered orders.
String handoverLabel(FoodOrder o) {
  final at = o.timeOf(OrderStatus.delivered);
  final when = at == null ? '' : ' at ${clockTime(at)}';
  return switch (o.handover) {
    'otp' => 'Delivered$when · code verified',
    'photo' => 'Delivered$when · photo proof',
    'code' => 'Collected$when · code verified',
    _ => o.isPickup ? 'Collected$when' : 'Delivered$when',
  };
}
