import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medrecall/data/store.dart';

void main() {
  test(
    'retries, adjacent modes and early reviews cannot multiply XP',
    () async {
      final db = StudyStore(NativeDatabase.memory());
      addTearDown(db.close);
      const id = 'abcde0123456789';
      final now = DateTime.utc(2026, 3, 2, 12);
      Future<void> review(
        String token,
        bool exam, {
        int grade = 3,
        DateTime? at,
      }) => db.record(
        id: id,
        grade: grade,
        at: at ?? now,
        token: token,
        exam: exam,
      );
      await Future.wait([
        review('same', false),
        review('same', false),
        review('exam', true),
        review('extra', false),
      ]);
      final j = await db.load();
      expect(j.xp, 10);
      expect(j.examPoints, 1);
      expect(j.memory.length, 1);
      expect(await db.rows('attempts'), hasLength(3));
      await review('miss', true, grade: 1);
      expect((await db.load()).weak(id), true);
      expect((await db.load()).memory[id]!.card.due, j.memory[id]!.card.due);
      await review('next', false, at: now.add(const Duration(days: 1)));
      expect((await db.load()).xp, 20);
      await review('repeat-exam', true, at: now.add(const Duration(days: 2)));
      expect((await db.load()).xp, 20);
    },
  );
  test('file reopen, backup round trip and failed import rollback', () async {
    final dir = await Directory.systemTemp.createTemp('study-store-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/journal.db');
    var db = StudyStore(NativeDatabase(file));
    const id = 'abcde0123456789';
    await db.pref('nickname', 'Reader');
    await db.bookmark(id, true);
    await db.record(
      id: id,
      grade: 4,
      at: DateTime.utc(2026),
      token: 'r',
      exam: false,
    );
    final backup = await db.backup();
    await db.close();
    db = StudyStore(NativeDatabase(file));
    addTearDown(db.close);
    expect((await db.load()).saved, contains(id));
    await db.pref('nickname', 'Changed');
    await db.restore(backup, {id});
    expect(await db.backup(), backup);
    final bad = jsonDecode(backup);
    bad['tables']['marks'].add({'id': id});
    await expectLater(db.restore(jsonEncode(bad), {id}), throwsA(anything));
    expect(await db.backup(), backup);
    await expectLater(db.restore(backup, {}), throwsFormatException);
    expect((await db.load()).xp, 10);
  });
}
