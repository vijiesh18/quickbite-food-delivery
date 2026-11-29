import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/live.dart';
import '../../core/nutrition.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/catalog.dart';
import '../../state/session.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Calories and protein from this week's QuickBite meals, against the
/// customer's goals, plus the ingredients they want to avoid.
class NutritionPage extends StatelessWidget {
  const NutritionPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    if (user == null) return const SizedBox.shrink();
    final repo = context.read<AppRepository>();
    final catalog = context.read<Catalog>();
    return Scaffold(
      appBar: AppBar(title: const Text('Nutrition & preferences')),
      body: Live<List<FoodOrder>>(
        key: ValueKey('nutrition-${user.id}'),
        stream: () => repo.watchCustomerOrders(user.id),
        builder: (context, orders) {
          final week = Nutrition.week(orders, user.id, lookup: catalog.food);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              _WeekCard(week: week, user: user),
              const SizedBox(height: 14),
              _GoalsCard(user: user),
              const SizedBox(height: 14),
              _AllergiesCard(user: user),
              const SizedBox(height: 14),
              if (week.meals.isNotEmpty) _MealsCard(week: week, goal: user.mealCalorieGoal),
              const SizedBox(height: 10),
              const Text(
                'Figures are estimates per portion from the restaurant menu, for QuickBite meals only. '
                'Allergy matching reads dish names and descriptions, so always check with the restaurant if an allergy is serious.',
                style: TextStyle(color: AppColors.muted, fontSize: 11.5, height: 1.4),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.week, required this.user});
  final WeekNutrition week;
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final goal = user.mealCalorieGoal;
    final proteinGoal = user.weeklyProteinGoal;
    final maxCal = week.days.fold<int>(goal, (m, d) => d.calories > m ? d.calories : m);
    final today = DateTime.now().weekday - 1;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('This week', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          Text(
            week.mealCount == 0
                ? 'No QuickBite meals yet this week.'
                : '${plural(week.mealCount, 'meal')} · avg ${week.averageMealCalories} kcal per meal',
            style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _Stat(value: '${week.calories}', unit: 'kcal', label: 'Calories', color: AppColors.accent)),
              Expanded(
                child: _Stat(
                  value: '${week.protein}',
                  unit: proteinGoal > 0 ? '/ $proteinGoal g' : 'g',
                  label: 'Protein',
                  color: AppColors.info,
                ),
              ),
              Expanded(
                child: _Stat(
                  value: goal > 0 ? '${week.mealCount - week.mealsOver(goal)}/${week.mealCount}' : '–',
                  unit: '',
                  label: goal > 0 ? 'Meals on goal' : 'No meal goal',
                  color: AppColors.success,
                ),
              ),
            ],
          ),
          if (proteinGoal > 0) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: (week.protein / proteinGoal).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: AppColors.line,
                color: AppColors.info,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              week.protein >= proteinGoal
                  ? 'Protein goal reached this week 💪'
                  : '${proteinGoal - week.protein} g protein to go this week',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            height: 130,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (week.days[i].calories > 0)
                          Text('${week.days[i].calories}',
                              style: const TextStyle(fontSize: 9.5, color: AppColors.muted)),
                        const SizedBox(height: 3),
                        Container(
                          width: 18,
                          height: maxCal == 0 ? 2 : 2 + 88 * week.days[i].calories / maxCal,
                          decoration: BoxDecoration(
                            color: week.days[i].meals.any((m) => goal > 0 && m.calories > goal)
                                ? AppColors.accent
                                : AppColors.success,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _weekdays[i],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: i == today ? FontWeight.w800 : FontWeight.w500,
                            color: i == today ? AppColors.ink : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (goal > 0)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Orange: a meal that day went over your per-meal goal',
                  style: TextStyle(color: AppColors.muted, fontSize: 11)),
            ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.unit, required this.label, required this.color});
  final String value;
  final String unit;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: value, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 20)),
          if (unit.isNotEmpty) TextSpan(text: ' $unit', style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
        ])),
        Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
      ],
    );
  }
}

class _GoalsCard extends StatelessWidget {
  const _GoalsCard({required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Goals', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 4),
          const Text('Dishes show whether they fit, and QuickBite AI keeps to them.',
              style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 12),
          _GoalPicker(
            title: 'Calories per meal',
            value: user.mealCalorieGoal,
            options: const [0, 500, 600, 700, 800, 1000],
            unit: 'kcal',
            onChanged: (v) => session.savePreferences(mealCalorieGoal: v),
          ),
          const SizedBox(height: 12),
          _GoalPicker(
            title: 'Protein per week (from QuickBite meals)',
            value: user.weeklyProteinGoal,
            options: const [0, 60, 100, 150, 200],
            unit: 'g',
            onChanged: (v) => session.savePreferences(weeklyProteinGoal: v),
          ),
        ],
      ),
    );
  }
}

class _GoalPicker extends StatelessWidget {
  const _GoalPicker({required this.title, required this.value, required this.options, required this.unit, required this.onChanged});
  final String title;
  final int value;
  final List<int> options;
  final String unit;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in options)
              ChoiceChip(
                label: Text(o == 0 ? 'Off' : '$o $unit'),
                selected: value == o,
                onSelected: (_) => onChanged(o),
              ),
          ],
        ),
      ],
    );
  }
}

class _AllergiesCard extends StatelessWidget {
  const _AllergiesCard({required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Avoid these ingredients', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 4),
          const Text("QuickBite AI won't suggest dishes that mention them, and menus show a warning.",
              style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in kAllergens)
                FilterChip(
                  label: Text('${a.emoji} ${a.label}'),
                  selected: user.allergies.contains(a.id),
                  onSelected: (on) {
                    final next = [...user.allergies]..remove(a.id);
                    if (on) next.add(a.id);
                    session.savePreferences(allergies: next);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MealsCard extends StatelessWidget {
  const _MealsCard({required this.week, required this.goal});
  final WeekNutrition week;
  final int goal;

  @override
  Widget build(BuildContext context) {
    final meals = week.meals.reversed.toList();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Meals this week', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 8),
          for (final m in meals)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Text(m.order.restaurantEmoji, style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.order.itemsSummary, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        Text('${_weekdays[m.order.createdAt.weekday - 1]} ${clockTime(m.order.createdAt)} · ${m.order.restaurantName}',
                            style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${m.calories} kcal',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: goal > 0 && m.calories > goal ? AppColors.accent : AppColors.ink,
                          )),
                      Text('${m.protein} g protein', style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
