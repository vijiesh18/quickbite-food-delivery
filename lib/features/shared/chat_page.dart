import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/live.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/session.dart';

/// Chat between a customer and their delivery partner for one order, with
/// one-tap quick replies.
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.order});
  final FoodOrder order;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final body = text.trim();
    final me = context.read<Session>().user;
    if (body.isEmpty || me == null || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<AppRepository>().sendMessage(
            widget.order.id,
            ChatMessage(id: '', fromId: me.id, fromRole: me.role, text: body, atMs: nowMs()),
          );
      _text.clear();
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().user;
    final o = widget.order;
    final repo = context.read<AppRepository>();
    final isRider = me?.role == UserRole.rider;
    final other = isRider ? o.customerName : (o.riderName ?? 'Your rider');
    final quick = isRider ? kRiderQuickReplies : kCustomerQuickReplies;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(other, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text('Order #${o.id}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Live<List<ChatMessage>>(
              stream: () => repo.watchMessages(o.id),
              builder: (context, messages) {
                if (messages.isEmpty) {
                  return EmptyState(
                    emoji: '💬',
                    title: 'Say hello',
                    message: isRider
                        ? 'Let the customer know you are on the way, or ask for directions.'
                        : 'Tell your rider about the gate, the floor or where to leave the order.',
                  );
                }
                _toBottom();
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: messages.length,
                  itemBuilder: (_, i) => _Bubble(message: messages[i], mine: messages[i].fromId == me?.id),
                );
              },
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final q in quick)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(label: Text(q), onPressed: _sending ? null : () => _send(q)),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 500,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(hintText: 'Type a message', counterText: ''),
                      onSubmitted: _send,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : () => _send(_text.text),
                    style: IconButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                    icon: const Icon(Icons.send_rounded),
                    tooltip: 'Send',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine});
  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: mine ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
          boxShadow: kSoftShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(message.text, style: TextStyle(color: mine ? Colors.white : AppColors.ink, height: 1.35)),
            const SizedBox(height: 3),
            Text(
              clockTime(message.at),
              style: TextStyle(color: mine ? Colors.white70 : AppColors.muted, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }
}
