import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medrecall/data/controller.dart';
import 'package:medrecall/data/store.dart';
import 'package:medrecall/main.dart';

void main() {
  testWidgets('nickname onboarding opens the offline journal', (tester) async {
    final db = StudyStore(NativeDatabase.memory());
    final study = StudyController(db, []);
    await tester.runAsync(study.refresh);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [studyProvider.overrideWith((ref) => study)],
        child: const MedRecall(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open my journal'));
    await tester.pump();
    expect(find.text('Enter a nickname to begin.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Reader');
    await tester.tap(find.text('Open my journal'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Reader.'), findsOneWidget);
    await tester.tap(find.text('Library').last);
    await tester.pumpAndSettle();
    expect(find.text('Study library'), findsOneWidget);
  });
}
