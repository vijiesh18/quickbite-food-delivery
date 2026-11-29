import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/assistant.dart';
import '../../core/taste.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/session.dart';
import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/cart.dart';
import '../../state/catalog.dart';
import 'cart_page.dart';
import 'food_widgets.dart';

/// "QuickBite AI": tell it (or say it) what you feel like, in English,
/// Malayalam or Hindi, and it picks dishes that fit your budget, diet and
/// time, ready to add to the cart in one tap.
class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key});

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _Entry {
  _Entry.user(this.text)
      : fromUser = true,
        reply = null;
  _Entry.ai(AssistantReply this.reply)
      : fromUser = false,
        text = reply.text;
  final bool fromUser;
  final String text;
  final AssistantReply? reply;
}

const _voiceLanguages = [
  ('en_IN', 'English'),
  ('ml_IN', 'മലയാളം'),
  ('hi_IN', 'हिन्दी'),
];

class _AssistantPageState extends State<AssistantPage> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _entries = <_Entry>[];
  final _speech = SpeechToText();
  bool _thinking = false;
  bool _listening = false;
  bool? _speechReady;
  String _locale = 'en_IN';

  static const _starters = [
    'My usual, please 🔁',
    'Spicy veg dinner under ₹300 🌶️',
    'Healthy lunch for 2',
    'Something sweet 🍰',
    'എരിവുള്ള ബിരിയാണി വേണം',
    'എന്റെ പതിവ് ഓർഡർ',
    'कुछ हल्का और जल्दी',
  ];

  @override
  void dispose() {
    _speech.stop();
    _ordersSub?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The customer's past orders, for "my usual" and their favourites.
  List<FoodOrder> _orders = const [];
  StreamSubscription<List<FoodOrder>>? _ordersSub;

  @override
  void initState() {
    super.initState();
    final user = context.read<Session>().user;
    if (user != null) {
      _ordersSub = context.read<AppRepository>().watchCustomerOrders(user.id).listen(
            (list) => _orders = list,
            onError: (Object e) => debugPrint('Order history unavailable: $e'),
          );
    }
  }

  AssistantMemory? _memory() {
    final user = context.read<Session>().user;
    if (user == null) return null;
    final now = DateTime.now();
    return AssistantMemory(user: user, taste: TasteProfile.from(_orders, user.id, now: now), now: now);
  }

  List<MenuEntry> _menu() {
    final catalog = context.read<Catalog>();
    return [
      for (final f in catalog.foods)
        if (catalog.isOrderable(f))
          if (catalog.restaurant(f.restaurantId) case final r?) MenuEntry(food: f, restaurant: r),
    ];
  }

  Future<void> _ask(String message) async {
    final q = message.trim();
    if (q.isEmpty || _thinking) return;
    final history = [
      for (final e in _entries) AssistantTurn(fromUser: e.fromUser, text: e.text),
    ];
    setState(() {
      _entries.add(_Entry.user(q));
      _thinking = true;
      _text.clear();
    });
    _toBottom();
    final reply = await FoodAssistant.ask(message: q, history: history, menu: _menu(), memory: _memory());
    if (!mounted) return;
    setState(() {
      _entries.add(_Entry.ai(reply));
      _thinking = false;
    });
    _toBottom();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent + 200,
              duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
      });

  Future<void> _toggleVoice() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    _speechReady ??= await _speech.initialize(
      onStatus: (s) {
        if ((s == 'done' || s == 'notListening') && mounted) setState(() => _listening = false);
      },
      onError: (e) {
        if (mounted) setState(() => _listening = false);
      },
    );
    if (!mounted) return;
    if (_speechReady != true) {
      showSnack(context, 'Voice needs microphone access. Allow it in settings, or just type instead.', error: true);
      return;
    }
    setState(() => _listening = true);
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: _locale,
        partialResults: true,
        listenFor: const Duration(seconds: 20),
        pauseFor: const Duration(seconds: 3),
      ),
      onResult: (r) {
        if (!mounted) return;
        setState(() => _text.text = r.recognizedWords);
        if (r.finalResult && r.recognizedWords.trim().isNotEmpty) {
          setState(() => _listening = false);
          _ask(r.recognizedWords);
        }
      },
    );
  }

  Future<void> _addAll(AssistantReply reply) async {
    final cart = context.read<CartController>();
    var added = 0;
    for (final p in reply.picks) {
      // addToCart asks once before replacing a cart from another restaurant.
      final ok = await addToCart(context, p.food, qty: p.qty);
      if (!ok) break;
      added++;
      if (!mounted) return;
    }
    if (!mounted || added == 0) return;
    showSnack(context, '${plural(cart.count, 'item')} in your bag · ${money(cart.subtotal)}');
    Navigator.of(context).push(slideRoute(const CartPage(standalone: true)));
  }

  @override
  Widget build(BuildContext context) {
    final claude = FoodAssistant.usesClaude;
    final lastSuggestions = _entries.isNotEmpty && !_entries.last.fromUser ? _entries.last.reply!.suggestions : const <String>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('QuickBite AI ✨'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Voice language',
            icon: const Icon(Icons.translate_rounded),
            initialValue: _locale,
            onSelected: (v) => setState(() => _locale = v),
            itemBuilder: (_) => [
              for (final (id, name) in _voiceLanguages) PopupMenuItem(value: id, child: Text('Speak in $name')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                _Intro(claude: claude),
                if (_entries.isEmpty) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final s in _starters) ActionChip(label: Text(s), onPressed: () => _ask(s))],
                  ),
                ],
                for (final e in _entries)
                  e.fromUser ? _UserBubble(text: e.text) : _AiBubble(reply: e.reply!, onAddAll: () => _addAll(e.reply!)),
                if (_thinking)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Row(
                      children: [
                        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2)),
                        SizedBox(width: 10),
                        Text('Finding the perfect dishes…', style: TextStyle(color: AppColors.muted)),
                      ],
                    ),
                  ),
                if (lastSuggestions.isNotEmpty && !_thinking) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final s in lastSuggestions) ActionChip(label: Text(s), onPressed: () => _ask(s))],
                  ),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: _thinking ? null : _toggleVoice,
                    tooltip: _listening ? 'Stop listening' : 'Speak (${_voiceLanguages.firstWhere((l) => l.$1 == _locale).$2})',
                    style: IconButton.styleFrom(
                      backgroundColor: _listening ? AppColors.primary : AppColors.primary.withValues(alpha: 0.1),
                      foregroundColor: _listening ? Colors.white : AppColors.primary,
                    ),
                    icon: Icon(_listening ? Icons.graphic_eq_rounded : Icons.mic_rounded),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _text,
                      minLines: 1,
                      maxLines: 3,
                      maxLength: 300,
                      textInputAction: TextInputAction.send,
                      decoration: InputDecoration(
                        hintText: _listening ? 'Listening…' : 'What are you craving?',
                        counterText: '',
                      ),
                      onSubmitted: _ask,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _thinking ? null : () => _ask(_text.text),
                    style: IconButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                    icon: const Icon(Icons.arrow_upward_rounded),
                    tooltip: 'Ask',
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

class _Intro extends StatelessWidget {
  const _Intro({required this.claude});
  final bool claude;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(22)),
      child: Row(
        children: [
          const Text('🤖', style: TextStyle(fontSize: 34)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Tell me what you feel like',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                Text(
                  'Budget, diet, spice, how hungry, how fast: type it or tap the mic, in English, Malayalam or Hindi. '
                  '${claude ? 'Powered by Claude.' : 'Running on this device.'}',
                  style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
          decoration: const BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(text, style: const TextStyle(color: Colors.white, height: 1.35)),
        ),
      );
}

class _AiBubble extends StatelessWidget {
  const _AiBubble({required this.reply, required this.onAddAll});
  final AssistantReply reply;
  final VoidCallback onAddAll;

  @override
  Widget build(BuildContext context) {
    final total = reply.picks.fold<double>(0, (s, p) => s + p.food.price * p.qty);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
                bottomRight: Radius.circular(18),
              ),
              boxShadow: kSoftShadow,
            ),
            child: Text(reply.text, style: const TextStyle(height: 1.4)),
          ),
          if (reply.picks.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final p in reply.picks)
              AppCard(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                onTap: () => openFood(context, p.food),
                child: Row(
                  children: [
                    FoodArt(emoji: p.food.emoji, color: p.food.colorValue, width: 50, height: 50, radius: 14),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              VegMark(isVeg: p.food.isVeg, size: 11),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text('${p.qty > 1 ? '${p.qty} × ' : ''}${p.food.name}',
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                          if (p.reason.isNotEmpty)
                            Text(p.reason, maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(money(p.food.price * p.qty), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            GradientButton(
              label: 'Add all to cart',
              trailing: money(total),
              icon: Icons.shopping_bag_rounded,
              height: 48,
              onPressed: onAddAll,
            ),
          ],
        ],
      ),
    );
  }
}
