import 'dart:math';
import 'dart:ui';

import 'package:fsrs/fsrs.dart' as fs;

typedef Json = Map<String, dynamic>;

class Question {
  final String id,
      subject,
      pdf,
      chapter,
      topic,
      prompt,
      answer,
      evidence,
      image,
      kind;
  final int page;
  final int? printed;
  String get citation =>
      '$pdf · PDF p. $page${printed == null ? "" : " · print p. $printed"}';
  final double aspect;
  final Rect box;
  final Rect? figure;
  Question(Json j, this.subject, this.pdf)
    : id = j['id'],
      chapter = j['chapter'],
      topic = j['topic'],
      prompt = j['prompt'],
      answer = j['answer'],
      evidence = j['evidence'],
      image = j['image'],
      kind = j['kind'],
      aspect = (j['aspect'] as num?)?.toDouble() ?? .8,
      printed = j['printed'],
      page = j['page'],
      box = _rect(j['box']),
      figure = j['figure'] == null ? null : _rect(j['figure']);
  static Rect _rect(List v) => Rect.fromLTRB(
    v[0].toDouble(),
    v[1].toDouble(),
    v[2].toDouble(),
    v[3].toDouble(),
  );
}

class Memory {
  final fs.Card card;
  final int rating;
  Memory(this.card, this.rating);
}

class Recall {
  static final scheduler = fs.Scheduler(enableFuzzing: false);
  static fs.Card next(String id, fs.Card? old, int grade, DateTime at) {
    final time = at.toUtc();
    final card =
        old ??
        fs.Card(cardId: int.parse(id.substring(0, 12), radix: 16), due: time);
    return scheduler
        .reviewCard(card, fs.Rating.values[grade - 1], reviewDateTime: time)
        .card;
  }
}

String studyDay(DateTime date) =>
    date.toLocal().toIso8601String().substring(0, 10);
DateTime dayOffset(DateTime date, int offset) =>
    DateTime(date.year, date.month, date.day + offset);

class Activity {
  final String id, day;
  final int xp;
  Activity(this.id, this.day, this.xp);
}

class Journal {
  final Map<String, String> prefs;
  final Map<String, Memory> memory;
  final Set<String> saved;
  final List<Activity> activity;
  final Map<String, int> latestGrades;
  final int examPoints;
  Journal(
    this.prefs,
    this.memory,
    this.saved,
    this.activity, [
    this.latestGrades = const {},
    this.examPoints = 0,
  ]);
  String get nickname => prefs['nickname'] ?? '';
  int get goal => int.tryParse(prefs['goal'] ?? '') ?? 20;
  int get weekly => int.tryParse(prefs['weekly'] ?? '') ?? 100;
  int get xp => activity.fold(0, (n, e) => n + e.xp);
  int get level => 1 + xp ~/ 250;
  Map<String, bool> get achievements => {
    'First recall': activity.isNotEmpty,
    '100 cards reviewed': memory.length >= 100,
    '1,000 XP': xp >= 1000,
    'Seven study days': counts.length >= 7,
  };
  Map<String, int> get counts {
    final result = <String, int>{};
    for (final a in activity) {
      result.update(a.day, (v) => v + 1, ifAbsent: () => 1);
    }
    return result;
  }

  int streak(DateTime now) {
    final days = counts;
    var i = days.containsKey(studyDay(now)) ? 0 : 1;
    var total = 0;
    while (days.containsKey(studyDay(dayOffset(now, -i)))) {
      total++;
      i++;
    }
    return total;
  }

  bool weak(String id) => (latestGrades[id] ?? memory[id]?.rating ?? 4) <= 2;
  bool mastered(String id) =>
      memory[id]?.card.state == fs.State.review &&
      (memory[id]?.card.stability ?? 0) >= 21;
  List<Question> plan(List<Question> bank, DateTime now) {
    final pending =
        bank
            .where(
              (q) =>
                  memory[q.id] != null && !memory[q.id]!.card.due.isAfter(now),
            )
            .toList()
          ..sort(
            (a, b) => memory[a.id]!.card.due.compareTo(memory[b.id]!.card.due),
          );
    final remaining = max(
      0,
      goal - (counts[studyDay(now)] ?? 0) - pending.length,
    );
    // Interleave subjects so a new library does not default to a single textbook.
    final pools = <String, List<Question>>{};
    for (final q in bank.where((q) => !memory.containsKey(q.id))) {
      (pools[q.subject] ??= []).add(q);
    }
    final studied = <String, int>{};
    for (final q in bank) {
      if (memory.containsKey(q.id)) {
        studied.update(q.subject, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    final subjects = pools.keys.toList()
      ..sort((a, b) {
        final order = (studied[a] ?? 0).compareTo(studied[b] ?? 0);
        return order != 0 ? order : a.compareTo(b);
      });
    final fresh = <Question>[];
    for (var i = 0; fresh.length < remaining; i++) {
      final prior = fresh.length;
      for (final subject in subjects) {
        final pool = pools[subject]!;
        if (i < pool.length && fresh.length < remaining) fresh.add(pool[i]);
      }
      if (prior == fresh.length) break;
    }
    return [...pending, ...fresh];
  }
}

List<String> examOptions(
  Question question,
  List<Question> bank,
  Random random,
) {
  String norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^\w]+'), ' ').trim();
  final seen = {norm(question.answer)};
  final options = [question.answer];
  final pool =
      bank
          .where((q) => q.subject == question.subject && q.id != question.id)
          .toList()
        ..shuffle(random);
  for (final candidate in [
    ...pool.where(
      (q) => q.kind == question.kind && q.chapter == question.chapter,
    ),
    ...pool,
  ]) {
    final answer = norm(candidate.answer);
    if (answer.isEmpty ||
        norm(question.evidence).contains(answer) ||
        !seen.add(answer)) {
      continue;
    }
    options.add(candidate.answer);
    if (options.length == 4) break;
  }
  return options..shuffle(random);
}
