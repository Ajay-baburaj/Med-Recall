import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/study.dart';
import 'store.dart';

Future<List<Question>> loadBank() async {
  final index =
      jsonDecode(await rootBundle.loadString('assets/bank/index.json')) as List;
  final modules = <List<String>>[];
  for (final m in index) {
    modules.add([
      m['name'],
      m['pdf'],
      await rootBundle.loadString('assets/bank/${m['module']}.json'),
    ]);
  }
  return compute(_parse, modules);
}

List<Question> _parse(List<List<String>> modules) => [
  for (final m in modules)
    for (final q in jsonDecode(m[2])) Question(q, m[0], m[1]),
];

class StudyController extends ChangeNotifier {
  final StudyStore store;
  final List<Question> bank;
  late Journal journal;
  late final Map<String, List<Question>> subjects;
  Timer? _clock;
  DateTime get now => DateTime.now();
  StudyController(this.store, this.bank) {
    subjects = {};
    for (final q in bank) {
      (subjects[q.subject] ??= []).add(q);
    }
  }
  static Future<StudyController> open() async {
    final store = await StudyStore.open();
    try {
      final c = StudyController(store, await loadBank());
      await c.refresh();
      c._clock = Timer.periodic(
        const Duration(minutes: 1),
        (_) => c.notifyListeners(),
      );
      return c;
    } catch (_) {
      await store.close();
      rethrow;
    }
  }

  Future<void> refresh() async {
    journal = await store.load();
    notifyListeners();
  }

  Future<void> pref(String k, String v) async {
    await store.pref(k, v);
    await refresh();
  }

  Future<void> mark(String id) async {
    await store.bookmark(id, !journal.saved.contains(id));
    await refresh();
  }

  Future<int> record(Question q, int grade, String token, bool exam) async {
    final before = journal.xp;
    await store.record(
      id: q.id,
      grade: grade,
      at: now,
      token: token,
      exam: exam,
    );
    await refresh();
    return journal.xp - before;
  }

  @override
  void dispose() {
    _clock?.cancel();
    unawaited(store.close());
    super.dispose();
  }
}

final studyProvider = ChangeNotifierProvider<StudyController>(
  (ref) => throw StateError('Study journal has not opened'),
);
const device = MethodChannel('app.medrecall/local');
