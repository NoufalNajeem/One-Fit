import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/providers/cycle_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../learn/learn_screen.dart';
import '../tour/app_tour.dart';

/// Profile > Guide: how to use each part of the app, what every setting does,
/// and the way into the longer Learn guides.
class GuideTab extends ConsumerWidget {
  const GuideTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
        Card(
          child: ListTile(
            leading: Icon(LucideIcons.map, color: fit.accentText),
            title: const Text('Take the app tour'),
            subtitle: const Text(
              'One minute through every section: Today, Nutrition, Workouts '
              'and Profile',
            ),
            trailing: const Icon(LucideIcons.chevronRight, size: 18),
            onTap: () {
              // The notifier, not this page's ref: the tour's first step
              // leaves Profile, which closes this page.
              final profile = ref.read(userProfileProvider);
              AppTour.start(
                context,
                name: profile.name,
                selectTab: ref.read(navTabProvider.notifier).select,
                cycle: AppTour.cycleShown(
                  profile,
                  trackingOn: ref.read(cycleProvider).settings.enabled,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: Gap.lg),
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
  _Topic(LucideIcons.scale, 'Calorie balance: deficit and surplus', [
    'Today > Daily summary shows, for each day, week and month: what you ate, what you burned, and the difference. Below zero is a deficit (weight going down), above zero a surplus (weight going up).',
    'Burned = base burn + walking + workouts. Base burn is your resting burn (from age, height, weight and sex) times 1.2, for digesting food and everyday life. Walking comes from your steps, workouts from the ones you finish.',
    'Where the deficit comes from: eating below your base burn (food), walking and workouts. The three add up to the deficit.',
    'Week and Month add up the days, show the average day against your plan (for example -500 kcal a day to lose 0.5 kg a week), a bar for each day (green on plan, orange off plan) and your weigh-ins next to what the balance predicts. About 7,700 kcal is 1 kg.',
    'Days with no food logged are left out, so a day you forgot to log does not look like a big deficit. Today counts your base burn only up to now.',
    'Ask Kai "am I in a deficit?" or "my surplus this month" for the numbers and a button to the page.',
  ]),
  _Topic(LucideIcons.activity, 'Today: your day at a glance', [
    'The big ring shows steps, calories and water together. Tap it for steps and Health sync.',
    'The calories bar shows what you have eaten against your daily target.',
    'The robot at the top right is Ask Fit One: it answers from your data on this phone (no internet). Ask about today, yesterday or the week, "calories in porotta", "how to do a lat pulldown", what to train, BMI and maintenance calories, protein or creatine, or say "add 500 ml water".',
    'The three rings show Water, Active minutes and Weight. Tap the +250 ml button under Water to log a glass in one tap, or tap the ring for other amounts.',
    'The flame at the top right is the calories you burned today from walking and workouts.',
    'Daily summary shows your calorie balance (deficit or surplus) by Day, Week and Month, plus steps, protein, carbs, fat, water and workouts.',
    'Ask Kai to take you anywhere: "where is the calculator", "open settings", "show my workout history", "how do I change my goal". Kai answers and gives a button that opens the page.',
    'Profile > Progress starts with a Summary for Today and This week, with what to improve: protein still to eat, water to drink, steps to walk, and fat or carbs over your target.',
  ]),
  _Topic(LucideIcons.utensils, 'Nutrition: log what you eat', [
    'Daily log: the orange Add food button logs to the meal that fits the time. Breakfast is 4 AM to 11 AM, lunch 11 AM to 4 PM, snacks 4 PM to 7 PM (and after midnight), dinner 7 PM to midnight.',
    'A meal logged later is saved at its usual time (breakfast 8 AM, lunch 1 PM, snack 5 PM, dinner 8 PM), so the day reads in order. The food sheet shows the time it will be saved at.',
    'Food search: type in English or Manglish (for example "puttu", "meen curry", "avil milk" or "chicken mandhi"), or scan a barcode. Tap a food, set the amount and log it.',
    'Not in the list? Search online looks in Open Food Facts, trying other spellings and English names too (avil becomes poha, kozhi becomes chicken). It also searches USDA FoodData Central.',
    'Build a meal (the list icon on each meal, or Create diet meal): search, add several foods, set servings and oil, then Log to today or Save as diet meal.',
    'My diet meals: log a saved meal in one tap, or edit or delete it.',
    'Your diet: answer a few questions to get a Kerala-friendly meal plan with swaps.',
    'Calculator: see how your calories and protein target are worked out.',
    'The protein card at the bottom shows how many grams are left today and what to eat to close the gap.',
    'Open a meal and tap a food to change the amount, meal or day, or to delete it. Swiping a food to the left also deletes it. Undo is on the message that appears for 5 seconds.',
    'Forgot to log? Use the arrows or the date at the top of Daily log to go to an earlier day; anything you add there goes to that day. The food sheet also has Today, Yesterday and Other day. The date opens Food log history, a list of every day you logged.',
    'Amounts: type any amount, like 0.25 or 1/4, or tap 1/4, 1/2, 3/4, 1, 1.5, 2 or 3. Build a meal has the same amount box on each food.',
  ]),
  _Topic(LucideIcons.dumbbell, 'Workouts: plan and track sessions', [
    'Pick a routine or build your own, and set a Mon to Sun split.',
    'Build or edit a routine: name, days and time stay at the top; the exercises show as one folded line. Add / edit opens a full-screen search to tick exercises (or search online); Done brings you back.',
    'The round Start button at the bottom right starts a workout. This week shows only today; tap the arrows next to it to see all 7 days.',
    'Each exercise starts with one set. Tap Add set for more. Log reps and weight for each set, and rest between sets with the timer.',
    'In a workout each set is one row: tap the number to mark a warm-up, drop or failure set, tap Previous to copy last time, type kg and reps, tick when done. Swipe a set left to delete it.',
    'A workout shows every exercise on one page, each with its sets and Add set. Add exercise and Finish workout sit in the bar at the bottom; the menu next to an exercise swaps, reorders or removes it. After Finish, the summary suggests stretches for the muscles you trained.',
    'The arrow at the top left minimises a workout: its name, running time and next exercise stay in a bar above the tabs; tap it to go back. If you leave the app, a notification keeps the time and reminds you after 20 minutes.',
    'Plan: Start empty workout, New routine, Starter splits, and My routines, each with its exercises and a small Start button. Tap a routine (or its Start) to open it: drag the handles to change the exercise order (saved to the routine), or tap the pencil at the top to edit it. The round Start button at the bottom right offers a custom workout or any plan.',
    'Exercises come in equipment versions (cable, rope, straight bar, EZ bar, dumbbell, MAG wide/medium/close grips). Search understands dumbell, z bar, tricep and pull down. Not in the list? Tap Search online at the end of the results to look on wger.de; what you add is saved to My exercises.',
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
    'Delete all data clears every log and starts onboarding again. When you are signed in it also deletes your cloud backup. This cannot be undone.',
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
