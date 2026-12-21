import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../learn/learn_screen.dart';

/// Profile > Guide: how to use each part of the app, what every setting does,
/// and the way into the longer Learn guides.
class GuideTab extends StatelessWidget {
  const GuideTab({super.key});

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Gap.lg,
        Gap.sm,
        Gap.lg,
        Gap.huge + Gap.xl,
      ),
      children: [
        Text('Using Fit One', style: text.titleLarge),
        const SizedBox(height: Gap.xxs),
        Text('Tap a topic to open it.', style: text.bodyMedium),
        const SizedBox(height: Gap.sm),
        _GuideGroup(
          children: [
            for (final t in _appTopics)
              _GuideTile(topic: t, color: fit.accentText),
          ],
        ),
        const SizedBox(height: Gap.lg),
        Text('What each setting does', style: text.titleLarge),
        const SizedBox(height: Gap.xs),
        _GuideGroup(
          children: [
            for (final t in _settingTopics)
              _GuideTile(topic: t, color: fit.steps),
          ],
        ),
        const SizedBox(height: Gap.lg),
        Card(
          child: ListTile(
            leading: Icon(LucideIcons.bookOpen, color: fit.protein),
            title: const Text('Learn & guides'),
            subtitle: const Text(
              'Protein guide, daily tips, warm-up & Kerala plate',
            ),
            trailing: const Icon(LucideIcons.chevronRight, size: 18),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const LearnScreen()),
            ),
          ),
        ),
      ],
    );
  }
}

class _Topic {
  const _Topic(this.icon, this.title, this.steps);

  final IconData icon;
  final String title;
  final List<String> steps;
}

const _appTopics = <_Topic>[
  _Topic(LucideIcons.activity, 'Today: your day at a glance', [
    'The big ring shows steps, calories and water together. Tap it for steps and Health sync.',
    'The calories bar shows what you have eaten against your daily target.',
    'The three rings show Water, Active minutes and Weight. Tap the +250 ml button under Water to log a glass in one tap, or tap the ring for other amounts.',
    'The flame at the top right is the calories you burned today from walking and workouts.',
    'Switch to Daily summary for steps, calories eaten and burned, protein, carbs, fat, water and workouts in one list.',
  ]),
  _Topic(LucideIcons.utensils, 'Nutrition: log what you eat', [
    'Daily log: the button at the top logs to the meal that fits the time (breakfast, lunch, dinner or snacks).',
    'Food search: type in English or Manglish (for example "puttu", "meen curry", "avil milk" or "chicken mandhi"), or scan a barcode. Tap a food, set the amount and log it.',
    'Not in the list? Search online looks in Open Food Facts, trying other spellings and English names too (avil becomes poha, kozhi becomes chicken). Add a free USDA key in Settings to search USDA as well.',
    'Build a meal (the list icon on each meal, or Create diet meal): search, add several foods, set servings and oil, then Log to today or Save as diet meal.',
    'My diet meals: log a saved meal in one tap, or edit or delete it.',
    'Your diet: answer a few questions to get a Kerala-friendly meal plan with swaps.',
    'Calculator: see how your calories and protein target are worked out.',
    'The protein card at the bottom shows how many grams are left today and what to eat to close the gap.',
    'Swipe a logged food to the left to remove it. Undo is on the message that appears.',
  ]),
  _Topic(LucideIcons.dumbbell, 'Workouts: plan and track sessions', [
    'Pick a routine or build your own, and set a Mon to Sun split.',
    'The round Start button at the bottom right starts a workout. This week shows only today; tap the arrows next to it to see all 7 days.',
    'Each exercise starts with one set. Tap Add set for more. Log reps and weight for each set, and rest between sets with the timer.',
    'Names (workout, routine, exercise) open a small pop-up: type and press Done.',
    'Adding an exercise has a search box and body-part chips (Chest, Back, Legs...).',
    'Finish a session to save it. It shows in your history with the calories it burned.',
    'With a Bluetooth heart rate strap connected, the workout shows your live heart rate and zone, and saves the average and peak.',
    'A session has a warm-up, your workout and a cool-down, in that order.',
  ]),
  _Topic(LucideIcons.user, 'Profile: progress and recomp', [
    'Progress shows your steps, weight and workouts over time.',
    'Recomp tracks waist, other measurements and progress photos, so you can see change even when the scale does not move.',
    'The pencil at the top changes your name, weight, height, age, activity and goal. Your targets recalculate straight away.',
    'Tap your picture to change it.',
  ]),
];

const _settingTopics = <_Topic>[
  _Topic(LucideIcons.ruler, 'Display and units', [
    'Metric or Imperial changes kg and cm to lb and ft/in everywhere in the app.',
    'Dark theme switches the whole app between dark and light.',
    'Switch by time of day turns dark on and off by the clock. Set the hours with Dark from and Light from.',
    'Food preference decides which foods are suggested first (Kerala, South Indian, North Indian or Other).',
  ]),
  _Topic(LucideIcons.footprints, 'Daily step goal', [
    'Slide to set your target. The big ring and your streak use it. A streak day is a day at 60% of the goal or more.',
  ]),
  _Topic(LucideIcons.watch, 'Watch and devices', [
    'Health Connect (Apple Health on iPhone): one switch. On, Fit One reads (never writes) steps, sleep, heart rate and distance that your watch app saved there. They show on Today (tap Active) and in Progress, with the time of the latest reading and the app it came from.',
    'What Health Connect shares lists what your watch app really sends. If a row shows 0, turn on that data in the watch app\'s Health Connect settings and sync the watch.',
    'Bluetooth devices: pair a standard heart rate strap or a smart scale while the app is open. A connected scale shows its reading in Log weight; tap Save.',
  ]),
  _Topic(LucideIcons.bell, 'Reminders', [
    'Water, Move, Weekly check-in and Daily summary are normal notifications with your phone\'s own sound.',
    'Water reminders stop for the day once you reach your water goal. Water reminder times sets how often and between which hours.',
    'Move reminds you after 45 to 60 minutes of sitting, only in waking hours.',
    'Daily summary comes at 10 PM. Weekly check-in is Sunday at 9 AM.',
    'Reminders not arriving? Allow notifications, on-time reminders and no battery limits there.',
  ]),
  _Topic(LucideIcons.vibrate, 'Haptic feedback', [
    'A small vibration when you tap important buttons like water, food and start session. Turn it off here.',
  ]),
  _Topic(LucideIcons.database, 'Export and delete', [
    'Export data shows everything stored on this device as JSON that you can copy.',
    'Delete all data clears every log and starts onboarding again. This cannot be undone.',
  ]),
];

class _GuideGroup extends StatelessWidget {
  const _GuideGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _GuideTile extends StatelessWidget {
  const _GuideTile({required this.topic, required this.color});

  final _Topic topic;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        leading: Icon(topic.icon, color: color),
        title: Text(topic.title, style: text.titleMedium),
        childrenPadding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.sm),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final step in topic.steps)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7, right: Gap.xs),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Expanded(child: Text(step, style: text.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
