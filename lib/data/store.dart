import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:fsrs/fsrs.dart' as fs;
import 'package:path_provider/path_provider.dart';
import '../domain/study.dart';

class StudyStore extends GeneratedDatabase {
  StudyStore(super.e);
  static Future<StudyStore> open() async {
    final dir = await getApplicationSupportDirectory();
    return StudyStore(
      NativeDatabase.createInBackground(File('${dir.path}/journal.sqlite')),
    );
  }

  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement(
        'CREATE TABLE prefs (k TEXT PRIMARY KEY, v TEXT NOT NULL)',
      );
      await customStatement(
        'CREATE TABLE memory (id TEXT PRIMARY KEY, card TEXT NOT NULL, rating INTEGER NOT NULL CHECK(rating BETWEEN 1 AND 4))',
      );
      await customStatement('CREATE TABLE marks (id TEXT PRIMARY KEY)');
      await customStatement(
        'CREATE TABLE credits (id TEXT NOT NULL, day TEXT NOT NULL, xp INTEGER NOT NULL CHECK(xp=10), PRIMARY KEY(id,day))',
      );
      await customStatement(
        'CREATE TABLE attempts (token TEXT PRIMARY KEY, id TEXT NOT NULL, mode TEXT NOT NULL, grade INTEGER NOT NULL, at TEXT NOT NULL)',
      );
    },
  );
  Future<List<Json>> rows(String table) async => (await customSelect(
    'SELECT * FROM $table',
  ).get()).map((r) => r.data).toList();
  Future<Journal> load() async => transaction(
    () async => Journal(
      {for (final r in await rows('prefs')) r['k']: r['v']},
      {
        for (final r in await rows('memory'))
          r['id']: Memory(fs.Card.fromMap(jsonDecode(r['card'])), r['rating']),
      },
      {for (final r in await rows('marks')) r['id'] as String},
      [
        for (final r in await rows('credits'))
          Activity(r['id'], r['day'], r['xp']),
      ],
      {
        for (final r in await customSelect(
          'SELECT id, grade, MAX(rowid) FROM attempts GROUP BY id',
        ).get())
          r.read<String>('id'): r.read<int>('grade'),
      },
      (await customSelect(
        "SELECT COUNT(DISTINCT id) AS points FROM attempts WHERE mode='exam' AND grade=3",
      ).getSingle()).read<int>('points'),
    ),
  );
  Future<void> pref(String k, String v) =>
      customStatement('INSERT OR REPLACE INTO prefs VALUES (?,?)', [k, v]);
  Future<void> bookmark(String id, bool on) => on
      ? customStatement('INSERT OR IGNORE INTO marks VALUES (?)', [id])
      : customStatement('DELETE FROM marks WHERE id=?', [id]);
  Future<void> record({
    required String id,
    required int grade,
    required DateTime at,
    required String token,
    required bool exam,
  }) => transaction(() async {
    final exists = await customSelect(
      'SELECT 1 FROM attempts WHERE token=?',
      variables: [Variable(token)],
    ).getSingleOrNull();
    if (exists != null) return;
    final time = at.toUtc();
    final existing = await customSelect(
      'SELECT card FROM memory WHERE id=?',
      variables: [Variable(id)],
    ).getSingleOrNull();
    final old = existing == null
        ? null
        : fs.Card.fromMap(jsonDecode(existing.read<String>('card')));
    final due = old == null || !old.due.isAfter(time);
    await customStatement('INSERT INTO attempts VALUES (?,?,?,?,?)', [
      token,
      id,
      exam ? 'exam' : 'recall',
      grade,
      time.toIso8601String(),
    ]);
    if (due && !exam) {
      final card = Recall.next(id, old, grade, time);
      await customStatement('INSERT OR REPLACE INTO memory VALUES (?,?,?)', [
        id,
        jsonEncode(card.toMap()),
        grade,
      ]);
    }
    if (exam && grade == 3) {
      await customStatement(
        'INSERT INTO credits SELECT ?,?,10 WHERE NOT EXISTS (SELECT 1 FROM credits WHERE id=?)',
        [id, studyDay(at), id],
      );
    } else if (!exam && due) {
      await customStatement('INSERT OR IGNORE INTO credits VALUES (?,?,10)', [
        id,
        studyDay(at),
      ]);
    }
  });
  static const columns = {
    'prefs': ['k', 'v'],
    'marks': ['id'],
    'memory': ['id', 'card', 'rating'],
    'attempts': ['token', 'id', 'mode', 'grade', 'at'],
    'credits': ['id', 'day', 'xp'],
  };
  Future<String> backup() async => transaction(
    () async => jsonEncode({
      'format': 'MedRecall',
      'version': 1,
      'tables': {for (final k in columns.keys) k: await rows(k)},
    }),
  );
  Future<void> restore(String raw, Set<String> ids) async {
    final doc = jsonDecode(raw);
    if (doc is! Map ||
        doc['format'] != 'MedRecall' ||
        doc['version'] != 1 ||
        doc['tables'] is! Map) {
      throw const FormatException('Unsupported backup');
    }
    final tables = doc['tables'] as Map;
    for (final entry in columns.entries) {
      final records = tables[entry.key];
      if (records is! List) throw const FormatException('Incomplete backup');
      for (final r in records) {
        if (r is! Map ||
            entry.value.any((k) => r[k] is! String && r[k] is! int) ||
            (r.containsKey('id') && !ids.contains(r['id']))) {
          throw const FormatException('Invalid record');
        }
        switch (entry.key) {
          case 'prefs':
            final k = r['k'], v = r['v'];
            if (v is! String ||
                !{'nickname', 'goal', 'weekly', 'theme'}.contains(k) ||
                (k == 'nickname' && (v.trim().isEmpty || v.length > 40)) ||
                ((k == 'goal' || k == 'weekly') &&
                    ((int.tryParse(v) ?? 0) < 1 || int.parse(v) > 999)) ||
                (k == 'theme' && !{'system', 'light', 'dark'}.contains(v))) {
              throw const FormatException('Invalid settings');
            }
          case 'memory':
            final c = fs.Card.fromMap(jsonDecode(r['card']));
            if (c.cardId !=
                    int.parse(
                      (r['id'] as String).substring(0, 12),
                      radix: 16,
                    ) ||
                !c.due.isUtc ||
                c.lastReview == null ||
                !c.lastReview!.isUtc ||
                !c.due.isAfter(c.lastReview!) ||
                (c.state != fs.State.review &&
                    (c.step == null ||
                        c.step! < 0 ||
                        c.step! >=
                            (c.state == fs.State.learning
                                ? Recall.scheduler.learningSteps.length
                                : Recall.scheduler.relearningSteps.length))) ||
                c.stability == null ||
                c.difficulty == null ||
                !c.stability!.isFinite ||
                !c.difficulty!.isFinite ||
                c.stability! <= 0 ||
                c.difficulty! < 1 ||
                c.difficulty! > 10) {
              throw const FormatException('Invalid schedule');
            }
          case 'credits':
            if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(r['day']) ||
                DateTime.tryParse(r['day']) == null ||
                r['xp'] != 10) {
              throw const FormatException('Invalid credit');
            }
          case 'attempts':
            if (!{'exam', 'recall'}.contains(r['mode']) ||
                ![1, 2, 3, 4].contains(r['grade']) ||
                DateTime.tryParse(r['at']) == null) {
              throw const FormatException('Invalid review');
            }
        }
      }
    }
    await transaction(() async {
      for (final entry in columns.entries) {
        await customStatement('DELETE FROM ${entry.key}');
        final params = List.filled(entry.value.length, '?').join(',');
        for (final r in tables[entry.key]) {
          await customStatement('INSERT INTO ${entry.key} VALUES ($params)', [
            for (final k in entry.value) r[k],
          ]);
        }
      }
    });
  }
}
