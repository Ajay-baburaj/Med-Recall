import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:medrecall/data/controller.dart';
import 'package:medrecall/data/store.dart';
import 'package:medrecall/main.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'offline learner reviews a source card and persists progress on Android',
    (tester) async {
      final root = await getApplicationSupportDirectory();
      final scratch = await root.createTemp('study-test-');
      final file = File('${scratch.path}/study.sqlite');
      final store = StudyStore(NativeDatabase(file)), bank = await loadBank();
      expect(bank.map((q) => q.pdf).toSet(), hasLength(19));
      final c = StudyController(store, bank);
      await c.refresh();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [studyProvider.overrideWith((ref) => c)],
          child: const MedRecall(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Android reader');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start daily review'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Bookmark card'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Reveal answer'));
      await tester.tap(find.text('Reveal answer'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Good'));
      await tester.tap(find.text('Good'));
      await tester.pumpAndSettle();
      expect(c.journal.xp, 10);
      await tester.pageBack();
      await tester.pumpAndSettle();
      Future<void> tapLabel(String label) async {
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tapLabel('Bookmarks · 1');
      expect(find.byTooltip('Remove bookmark'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapLabel('Image occlusion');
      expect(
        find.text('Identify the covered label in this figure.'),
        findsOneWidget,
      );
      await tapLabel('Reveal answer');
      final source = find.byIcon(Icons.find_in_page_outlined);
      await tester.ensureVisible(source);
      await tester.tap(source);
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapLabel('Clinical cases');
      expect(find.text('CLINICAL RECALL'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapLabel('Examination');
      await tapLabel('5');
      await tapLabel('Begin exam');
      for (var i = 0; i < 5; i++) {
        final option = find.byType(OutlinedButton).first;
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();
        await tapLabel(i == 4 ? 'See results' : 'Next question');
      }
      expect(find.text('Session complete'), findsOneWidget);
      final points = c.journal.xp;
      final archive = await c.store.backup();
      await c.store.restore(archive, bank.map((q) => q.id).toSet());
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      final reopened = StudyStore(NativeDatabase(file));
      final state = await reopened.load();
      expect(state.nickname, 'Android reader');
      expect(state.saved, hasLength(1));
      expect(state.memory, hasLength(1));
      expect(state.xp, points);
      await reopened.close();
      final now = TimeOfDay.now(),
          minute = (now.hour * 60 + now.minute + 1) % 1440;
      expect(await device.invokeMethod<bool>('setReminder', minute), isTrue);
      expect(await device.invokeMethod<int>('reminderTime'), minute);
      await scratch.delete(recursive: true);
    },
  );
}
