import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/session.dart';

class _Slide {
  const _Slide(this.emoji, this.orbit, this.color, this.title, this.body);
  final String emoji;
  final List<String> orbit;
  final Color color;
  final String title;
  final String body;
}

const _slides = [
  _Slide('🍔', ['🍕', '🍣', '🍛', '🥗'], Color(0xFFFF8A3D), 'Every craving,\none app',
      'Biryani at midnight or sushi for lunch — discover the best restaurants around you.'),
  _Slide('🛵', ['📍', '⏱️', '🏠', '🔥'], Color(0xFFFF4B3A), 'Tracked live,\ndelivered fast',
      'Follow your order from the kitchen to your door, with real-time rider tracking.'),
  _Slide('🎉', ['💸', '🎁', '💳', '⭐'], Color(0xFF5B7CFA), 'Offers on\nevery order',
      'Apply promo codes, save on delivery, and pay your way — cash, UPI or card.'),
];

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _slides.length - 1) {
      context.read<Session>().finishOnboarding();
    } else {
      _controller.nextPage(duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final last = _index == _slides.length - 1;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
              child: Row(
                children: [
                  const AppLogo(size: 20),
                  const Spacer(),
                  if (!last)
                    TextButton(
                      onPressed: () => context.read<Session>().finishOnboarding(),
                      style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                      child: const Text('Skip'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final s = _slides[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _Illustration(slide: s),
                        const SizedBox(height: 44),
                        Text(
                          s.title,
                          textAlign: TextAlign.center,
                          style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, height: 1.2),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          s.body,
                          textAlign: TextAlign.center,
                          style: t.bodyLarge?.copyWith(color: AppColors.muted, height: 1.55),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_slides.length, (i) {
                final active = i == _index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: active ? 26 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: active ? AppColors.primary : AppColors.line,
                    borderRadius: BorderRadius.circular(8),
                  ),
                );
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: GradientButton(
                label: last ? 'Get started' : 'Next',
                icon: Icons.arrow_forward_rounded,
                onPressed: _next,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Illustration extends StatelessWidget {
  const _Illustration({required this.slide});
  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    const size = 260.0;
    const positions = [
      Alignment(-0.95, -0.7),
      Alignment(0.95, -0.55),
      Alignment(-0.85, 0.85),
      Alignment(0.9, 0.8),
    ];
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Center(
            child: Container(
              width: size * 0.82,
              height: size * 0.82,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  slide.color.withValues(alpha: 0.28),
                  slide.color.withValues(alpha: 0.06),
                ]),
              ),
            ),
          ),
          Center(
            child: TweenAnimationBuilder<double>(
              key: ValueKey(slide.emoji),
              tween: Tween(begin: 0.6, end: 1),
              duration: const Duration(milliseconds: 650),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Text(slide.emoji, style: const TextStyle(fontSize: 110)),
            ),
          ),
          for (var i = 0; i < slide.orbit.length; i++)
            Align(
              alignment: positions[i],
              child: Container(
                width: 58,
                height: 58,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: kSoftShadow),
                alignment: Alignment.center,
                child: Text(slide.orbit[i], style: const TextStyle(fontSize: 28)),
              ),
            ),
        ],
      ),
    );
  }
}
