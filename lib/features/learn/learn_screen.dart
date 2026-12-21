import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';

enum LearnTab { protein, tips, warmup, kerala }

const String _wellnessDisclaimer =
    'Fit One estimates calories, macros, and exercise guidance for general fitness education only. '
    'It is not medical advice and does not diagnose, treat, or prevent any health condition.';

class LearnScreen extends ConsumerStatefulWidget {
  const LearnScreen({super.key, this.initialTab = LearnTab.protein});

  final LearnTab initialTab;

  @override
  ConsumerState<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends ConsumerState<LearnScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String _tipGoalFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTab.index,
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Learn'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          indicatorColor: colors.primary,
          labelColor: fit.accentText,
          unselectedLabelColor: colors.onSurfaceVariant,
          tabs: const [
            Tab(text: 'Protein guide'),
            Tab(text: 'All tips'),
            Tab(text: 'Warm-up & stretch'),
            Tab(text: 'Kerala plate'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          const _ProteinGuideTab(),
          _AllTipsTab(
            selectedGoal: _tipGoalFilter,
            onGoalChanged: (v) => setState(() => _tipGoalFilter = v),
          ),
          const _WarmupGuideTab(),
          const _KeralaGuideTab(),
        ],
      ),
    );
  }
}

class _ProteinGuideTab extends StatelessWidget {
  const _ProteinGuideTab();

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;

    const keralaSources = [
      ('Boiled eggs (2)', '12.6 g', 'Eggs'),
      ('Meen curry (1 bowl)', '22.5 g', 'Fish'),
      ('Mathi / sardines (2 fried)', '20.5 g', 'Fish'),
      ('Karimeen pollichathu (1)', '26.0 g', 'Fish'),
      ('Chemmeen curry (1 bowl)', '21.0 g', 'Prawn'),
      ('Nadan chicken curry (1 bowl)', '23.0 g', 'Poultry'),
      ('Beef ularthiyathu (140 g)', '27.5 g', 'Meat'),
      ('Soya chunks roast (1 bowl)', '18.2 g', 'Plant complete'),
      ('Kerala pepper paneer (1 bowl)', '14.5 g', 'Dairy'),
      ('Homemade curd (1 cup)', '5.2 g', 'Dairy'),
      ('Spiced moru (1 glass)', '3.5 g', 'Dairy'),
    ];

    const vegPairs = [
      ('Matta or white rice + parippu curry', 'Cereal + green gram'),
      ('Puttu + kadala curry', 'Rice flour + black chickpeas'),
      ('Idli or dosa', 'Fermented rice + urad dal'),
      ('Kanji + cherupayar', 'Rice gruel + mung bean'),
      ('Whole wheat chapati + dal / sambar', 'Wheat + toor/moong dal'),
    ];

    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Card(
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.award, color: fit.protein, size: 20),
                    const SizedBox(width: Gap.xs),
                    Text(
                      'What first-class protein means',
                      style: text.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  'Proteins are built from amino acids. Nine of them are "essential", meaning your body must get them from food. '
                  'First-class (complete) proteins supply all nine essential amino acids in well-balanced amounts, making each meal efficient for muscle repair and daily satiety.',
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        Text('Best Kerala complete sources', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        Card(
          child: Column(
            children: keralaSources.map((s) {
              return ListTile(
                dense: true,
                title: Text(s.$1, style: text.bodyLarge),
                subtitle: Text(s.$3, style: text.bodyMedium),
                trailing: Text(
                  s.$2,
                  style: text.labelLarge?.copyWith(color: fit.protein),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: Gap.md),
        Text('Vegetarian complete pairings', style: text.titleMedium),
        const SizedBox(height: Gap.xxs),
        Text(
          'Individual grains and pulses are lower in one or two amino acids, but eating them together fills every gap.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: Gap.xs),
        Card(
          child: Column(
            children: vegPairs.map((p) {
              return ListTile(
                dense: true,
                leading: Icon(
                  LucideIcons.sparkles,
                  size: 16,
                  color: fit.accentText,
                ),
                title: Text(p.$1, style: text.bodyLarge),
                subtitle: Text(p.$2, style: text.bodyMedium),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: Gap.lg),
        const _DisclaimerFooter(),
      ],
    );
  }
}

class _AllTipsTab extends ConsumerWidget {
  const _AllTipsTab({required this.selectedGoal, required this.onGoalChanged});

  final String selectedGoal;
  final ValueChanged<String> onGoalChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    final tipsAsync = ref.watch(bundledTipsProvider);
    final text = context.text;
    final fit = context.fit;
    final isUnder18 = profile.age < 18;

    final options = isUnder18
        ? const [('all', 'All'), ('maintain', 'Maintain')]
        : const [
            ('all', 'All'),
            ('lose', 'Lose'),
            ('gain', 'Gain'),
            ('maintain', 'Maintain'),
          ];

    return tipsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Could not load tips.')),
      data: (tips) {
        final safeTips = tips.where((t) {
          if (isUnder18 && (t.goal == 'lose' || t.goal == 'gain')) {
            return false;
          }
          if (selectedGoal == 'all') return true;
          return t.goal == selectedGoal || t.goal == 'all';
        }).toList();

        return ListView(
          padding: const EdgeInsets.all(Gap.lg),
          children: [
            Wrap(
              spacing: Gap.xs,
              children: options.map((opt) {
                return ChoiceChip(
                  label: Text(opt.$2),
                  selected: selectedGoal == opt.$1,
                  // Tap the active filter again to go back to All.
                  onSelected: (_) => onGoalChanged(
                    selectedGoal == opt.$1 && opt.$1 != 'all' ? 'all' : opt.$1,
                  ),
                );
              }).toList(),
            ),
            if (isUnder18) ...[
              const SizedBox(height: Gap.xs),
              Text(
                'Showing balanced, maintenance-focused habits for users under 18.',
                style: text.bodyMedium?.copyWith(color: fit.accentText),
              ),
            ],
            const SizedBox(height: Gap.md),
            ...safeTips.map(
              (tip) => Padding(
                padding: const EdgeInsets.only(bottom: Gap.xs),
                child: Card(
                  child: ListTile(
                    leading: Icon(
                      LucideIcons.lightbulb,
                      color: fit.accentText,
                      size: 20,
                    ),
                    title: Text(tip.text, style: text.bodyLarge),
                    subtitle: Text(
                      '${tip.goal.toUpperCase()} • ${tip.contextTag}',
                      style: text.labelSmall,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: Gap.md),
            const _DisclaimerFooter(),
          ],
        );
      },
    );
  }
}

class _WarmupGuideTab extends StatelessWidget {
  const _WarmupGuideTab();

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;

    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Card(
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.flame, color: fit.calories, size: 20),
                    const SizedBox(width: Gap.xs),
                    Text(
                      'Why warm up dynamically first?',
                      style: text.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  'Five to seven minutes of light cardio, arm or hip circles, leg swings, and 1–2 light ramp-up sets (~50% load) raise muscle temperature and sharpen joint coordination before heavy lifts. '
                  'Avoid long held static stretches right before lifting, as prolonged passive stretching can briefly reduce strength output.',
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        Card(
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.wind, color: fit.water, size: 20),
                    const SizedBox(width: Gap.xs),
                    Text(
                      'Why stretch statically after?',
                      style: text.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  'Holding calm 20–30 second static stretches after your final working set takes advantage of warm tissues to preserve mobility, calm heart rate, and ease post-session stiffness.',
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.lg),
        const _DisclaimerFooter(),
      ],
    );
  }
}

class _KeralaGuideTab extends StatelessWidget {
  const _KeralaGuideTab();

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;

    const points = [
      (
        'Half-plate vegetables first',
        'Load thoran, avial, olan, or salad first before rice—volume increases satiety without extra cooking oil.',
      ),
      (
        'Measure coconut oil & coconut',
        'One teaspoon of coconut oil adds ~40 kcal. Use Light / Normal / Rich oil picks when logging curries and fries so your tracking stays honest.',
      ),
      (
        'Include a complete protein anchor',
        'Pair breakfast carbs (puttu, appam, pathiri) with egg roast, kadala, fish curry, soya roast, or curd.',
      ),
      (
        'Celebrate without guilt',
        'Sadya, payasam, and banana chips fit comfortably into long-term progress when kept for special occasions rather than every snack.',
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Text('Building a balanced Kerala plate', style: text.headlineMedium),
        const SizedBox(height: Gap.xs),
        Text(
          'Nutrition values in Fit One for home dishes combine IFCT 2017 (NIN Hyderabad) and USDA FDC data using standard home recipes.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: Gap.md),
        ...points.map(
          (p) => Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Card(
              child: ListTile(
                leading: Icon(LucideIcons.leaf, color: fit.steps, size: 20),
                title: Text(p.$1, style: text.titleMedium),
                subtitle: Text(p.$2, style: text.bodyMedium),
              ),
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        const _DisclaimerFooter(),
      ],
    );
  }
}

class _DisclaimerFooter extends StatelessWidget {
  const _DisclaimerFooter();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: Insets.card,
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerHigh,
        borderRadius: Radii.cardBorder,
      ),
      child: Text(_wellnessDisclaimer, style: context.text.bodyMedium),
    );
  }
}
