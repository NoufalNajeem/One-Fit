import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../models/fitness_models.dart';

/// What an online exercise search returned.
class OnlineExerciseLookup {
  const OnlineExerciseLookup(this.exercises, {this.problem});

  final List<Exercise> exercises;

  /// A plain reason when nothing could be fetched (offline, server down).
  final String? problem;
}

/// Turns wger.de exercise data (free, open, CC-BY-SA) into [Exercise]s.
/// Pure, so it is unit-tested.
abstract final class WgerParser {
  static const _english = 2;

  static MuscleGroup muscleFor(String category) =>
      switch (category.toLowerCase()) {
        'abs' => MuscleGroup.core,
        'arms' => MuscleGroup.arms,
        'back' => MuscleGroup.back,
        'chest' => MuscleGroup.chest,
        'shoulders' => MuscleGroup.shoulders,
        'legs' || 'calves' => MuscleGroup.legs,
        _ => MuscleGroup.fullBody,
      };

  /// Instruction steps from wger's HTML description: list items when there
  /// are any, otherwise sentences.
  static List<String> steps(String html) {
    final items = RegExp(r'<li[^>]*>(.*?)</li>', dotAll: true)
        .allMatches(html)
        .map((m) => _plain(m.group(1)!))
        .where((s) => s.isNotEmpty)
        .toList();
    if (items.isNotEmpty) return items;
    final text = _plain(html);
    if (text.isEmpty) return const [];
    return text
        .split(RegExp(r'(?<=[.!?])\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  static String _plain(String html) => html
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Exercises from one `exerciseinfo` page; only those with an English
  /// name, one per name. Saved as the person's own exercises.
  static List<Exercise> parse(Map<String, dynamic> json) {
    final out = <Exercise>[];
    final seen = <String>{};
    for (final r in (json['results'] as List? ?? const []).whereType<Map>()) {
      final translations = (r['translations'] as List? ?? const [])
          .whereType<Map>();
      final en = translations
          .where((t) => t['language'] == _english)
          .firstOrNull;
      final name = (en?['name'] as String?)?.trim();
      if (name == null || name.isEmpty || !seen.add(name.toLowerCase())) {
        continue;
      }
      final category = ((r['category'] as Map?)?['name'] as String?) ?? '';
      final equipment = (r['equipment'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => e['name'] as String? ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
      final bodyOnly =
          equipment.isEmpty ||
          equipment.every((e) => e.toLowerCase().contains('bodyweight'));
      final muscle = muscleFor(category);
      out.add(
        Exercise(
          id: 'custom_ex_wger_${r['id']}',
          name: name,
          category: category.toLowerCase() == 'cardio'
              ? WorkoutCategory.cardio
              : (bodyOnly ? WorkoutCategory.home : WorkoutCategory.gym),
          muscleGroup: muscle,
          difficulty: DifficultyLevel.intermediate,
          equipment: bodyOnly ? 'Body only' : equipment.join(', '),
          defaultSets: 3,
          defaultReps: '10–12 reps',
          restSeconds: 75,
          instructions: [
            ...steps(en?['description'] as String? ?? ''),
            'From wger.de (CC-BY-SA).',
          ],
          targetMuscles: [muscle],
        ),
      );
    }
    return out;
  }
}

/// Looks up exercises online. Swappable in tests.
abstract class OnlineExerciseSource {
  Future<OnlineExerciseLookup> search(String query);
}

class WgerExerciseSource implements OnlineExerciseSource {
  WgerExerciseSource({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<OnlineExerciseLookup> search(String query) async {
    final q = query.trim();
    if (q.length < 2) return const OnlineExerciseLookup([]);
    final uri = Uri.https('wger.de', '/api/v2/exerciseinfo/', {
      'name__search': q,
      'limit': '40',
    });
    try {
      final res = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        return OnlineExerciseLookup(
          const [],
          problem:
              'The exercise site did not answer (${res.statusCode}). '
              'Try again later.',
        );
      }
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        return const OnlineExerciseLookup([]);
      }
      return OnlineExerciseLookup(WgerParser.parse(decoded));
    } on TimeoutException {
      return const OnlineExerciseLookup(
        [],
        problem: 'The search took too long. Check your internet.',
      );
    } on SocketException {
      return const OnlineExerciseLookup([], problem: 'No internet connection.');
    } on http.ClientException {
      return const OnlineExerciseLookup([], problem: 'No internet connection.');
    } on FormatException {
      return const OnlineExerciseLookup(
        [],
        problem: 'The exercise site sent something unexpected.',
      );
    }
  }
}

final onlineExerciseSourceProvider = Provider<OnlineExerciseSource>(
  (ref) => WgerExerciseSource(),
);
