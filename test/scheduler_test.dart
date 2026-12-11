import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsrs/fsrs.dart' as fs;
import 'package:medrecall/domain/study.dart';

void main() {
  const id = 'abcdef1234567890';
  final at = DateTime.utc(2026, 2, 1, 12);
  test('four FSRS grades, graduation, long-term lapse and relearning', () {
    final grades = [for (var g = 1; g <= 4; g++) Recall.next(id, null, g, at)];
    expect(grades[0].due.difference(at), const Duration(minutes: 1));
    expect(grades[1].due.isAfter(grades[0].due), isTrue);
    expect(grades[2].due.difference(at), const Duration(minutes: 10));
    expect(grades[3].state, fs.State.review);
    expect(grades[3].stability, closeTo(16.1507, .00001));
    final good = Recall.next(id, grades[2], 3, grades[2].due);
    expect(good.state, fs.State.review);
    final elapsed = good.due.add(const Duration(days: 32));
    final fail = Recall.next(id, good, 1, elapsed);
    expect(fail.state, fs.State.relearning);
    expect(fail.due.difference(elapsed), const Duration(minutes: 10));
    expect(fail.difficulty, greaterThan(good.difficulty!));
    final recovered = Recall.next(
      id,
      fs.Card.fromMap(jsonDecode(jsonEncode(fail.toMap()))),
      3,
      fail.due,
    );
    expect(recovered.state, fs.State.review);
    expect(recovered.lastReview!.isUtc, isTrue);
    expect(good.state, fs.State.review);
  });
  test(
    'planner prioritizes overdue work, interleaves subjects, respects day goal',
    () {
      final rows =
          (jsonDecode(File('assets/bank/anatomy.json').readAsStringSync())
                  as List)
              .take(4)
              .toList();
      final q = [
        for (var i = 0; i < rows.length; i++)
          Question(rows[i], i < 2 ? 'A' : 'B', 'anatomy.pdf'),
      ];
      final due = Recall.next(
        q[0].id,
        null,
        1,
        at.subtract(const Duration(days: 2)),
      );
      final later = Recall.next(q[1].id, null, 4, at);
      final j = Journal(
        {'goal': '3'},
        {q[0].id: Memory(due, 1), q[1].id: Memory(later, 4)},
        {},
        [Activity(q[1].id, studyDay(at), 10)],
      );
      expect(j.plan(q, at), [q[0], q[2]]);
      expect(j.weak(q[0].id), true);
      final samples = [for (final r in rows) Question(r, 'A', 'anatomy.pdf')];
      final options = examOptions(samples[0], samples, Random(8));
      expect(options.where((s) => s == samples[0].answer), hasLength(1));
      expect(options.every((o) => samples.any((q) => q.answer == o)), true);
    },
  );
}
