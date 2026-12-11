import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/controller.dart';
import '../domain/study.dart';
import 'style.dart';

class DeskShell extends StatelessWidget {
  final String path;
  final Widget child;
  const DeskShell({super.key, required this.path, required this.child});
  @override
  Widget build(BuildContext context) {
    const labels = ['Today', 'Library', 'Progress'];
    const icons = [
      Icons.wb_sunny_outlined,
      Icons.auto_stories_outlined,
      Icons.insights_rounded,
    ];
    const routes = ['/', '/library', '/progress'];
    final index = routes.indexOf(path);
    final wide = MediaQuery.sizeOf(context).width >= 760;
    void select(int i) => context.go(routes[i]);
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            BrandMark(size: 32),
            SizedBox(width: 10),
            Text(
              'MedRecall',
              style: TextStyle(fontFamily: 'serif', fontSize: 24),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: index,
                  onDestinationSelected: select,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (var i = 0; i < 3; i++)
                      NavigationRailDestination(
                        icon: Icon(icons[i]),
                        label: Text(labels[i]),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            )
          : child,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: select,
              destinations: [
                for (var i = 0; i < 3; i++)
                  NavigationDestination(icon: Icon(icons[i]), label: labels[i]),
              ],
            ),
    );
  }
}

class Welcome extends ConsumerStatefulWidget {
  const Welcome({super.key});
  @override
  ConsumerState<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends ConsumerState<Welcome> {
  final field = TextEditingController();
  bool saving = false;
  String? error;
  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (saving) return;
    final name = field.text.trim();
    if (name.isEmpty) {
      setState(() => error = 'Enter a nickname to begin.');
      return;
    }
    setState(() => saving = true);
    try {
      await ref.read(studyProvider).pref('nickname', name);
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'Could not save your nickname. Try again.';
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BrandMark(size: 68),
              const SizedBox(height: 32),
              Text('Your study journal', style: serif(context, 42)),
              const SizedBox(height: 14),
              const Text(
                'Review your medical texts, one recall at a time. Your library and progress stay on this device.',
                style: TextStyle(fontSize: 17, height: 1.5),
              ),
              const SizedBox(height: 34),
              TextField(
                controller: field,
                maxLength: 40,
                autofillHints: const [],
                onSubmitted: (_) => submit(),
                decoration: InputDecoration(
                  labelText: 'Nickname',
                  errorText: error,
                ),
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: saving ? null : submit,
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Open my journal'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class Today extends ConsumerWidget {
  const Today({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(studyProvider), j = c.journal, now = c.now;
    final plan = j.plan(c.bank, now);
    final due = plan.where((q) => j.memory.containsKey(q.id)).length;
    final done = j.counts[studyDay(now)] ?? 0;
    return PageBody([
      Text(
        MaterialLocalizations.of(context).formatFullDate(now),
        style: Theme.of(context).textTheme.labelLarge,
      ),
      const SizedBox(height: 7),
      Text('Hello, ${j.nickname}.', style: serif(context, 38)),
      const SizedBox(height: 24),
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'DAILY STUDY PLAN',
                        style: TextStyle(
                          color: mint,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        plan.isEmpty
                            ? 'You’re caught up'
                            : '${plan.length} cards',
                        style: const TextStyle(
                          color: Colors.white,
                          fontFamily: 'serif',
                          fontSize: 32,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$due due  ·  ${plan.length - due} new',
                        style: const TextStyle(color: mint),
                      ),
                    ],
                  ),
                ),
                Ring(done, j.goal),
              ],
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: mint,
                foregroundColor: ink,
              ),
              onPressed: plan.isEmpty
                  ? () => context.go('/library')
                  : () => begin(context, 'plan'),
              icon: Icon(
                plan.isEmpty ? Icons.menu_book : Icons.play_arrow_rounded,
              ),
              label: Text(
                plan.isEmpty ? 'Explore library' : 'Start daily review',
              ),
            ),
          ],
        ),
        color: ink,
      ).animate().fadeIn(duration: 260.ms).slideY(begin: .03, end: 0),
      const Section('Practice'),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          _action(context, 'Examination', Icons.fact_check_outlined, 'exam'),
          _action(
            context,
            'Clinical cases',
            Icons.medical_services_outlined,
            'case',
          ),
          _action(
            context,
            'Image occlusion',
            Icons.visibility_off_outlined,
            'visual',
          ),
          _action(
            context,
            'Bookmarks · ${j.saved.length}',
            Icons.bookmark_outline,
            'saved',
          ),
          _action(context, 'Weak topics', Icons.replay_rounded, 'weak'),
        ],
      ),
      const Section('This week'),
      Panel(
        Row(
          children: [
            const Icon(Icons.local_fire_department_outlined),
            const SizedBox(width: 12),
            Expanded(child: Text('${j.streak(now)} day streak')),
            Text(
              '${j.xp} XP  ·  Lv ${j.level}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _action(BuildContext c, String text, IconData icon, String mode) =>
      ActionChip(
        avatar: Icon(icon, size: 19),
        label: Text(text),
        onPressed: () => begin(c, mode),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      );
}

class Library extends ConsumerStatefulWidget {
  const Library({super.key});
  @override
  ConsumerState<Library> createState() => _LibraryState();
}

class _LibraryState extends ConsumerState<Library> {
  String? subject, chapter;
  String search = '';
  final field = TextEditingController();
  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  void change(String? s, String? ch) => setState(() {
    subject = s;
    chapter = ch;
    search = '';
    field.clear();
  });
  @override
  Widget build(BuildContext context) {
    final c = ref.watch(studyProvider);
    final pool = subject == null ? c.bank : c.subjects[subject] ?? [];
    final grouped = <String, int>{};
    for (final q in pool) {
      if (chapter != null && q.chapter != chapter) continue;
      final label = subject == null
          ? q.subject
          : chapter == null
          ? q.chapter
          : q.topic;
      if (label.toLowerCase().contains(search.toLowerCase())) {
        grouped.update(label, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return PageBody([
      if (subject != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.arrow_back),
            onPressed: () =>
                chapter != null ? change(subject, null) : change(null, null),
            label: Text(chapter != null ? subject! : 'All subjects'),
          ),
        ),
      Text(chapter ?? subject ?? 'Study library', style: serif(context, 36)),
      const SizedBox(height: 8),
      Text(
        subject == null
            ? '${c.subjects.length} subjects  ·  ${c.bank.length} source-linked cards'
            : chapter == null
            ? 'Chapters in this subject'
            : 'Topics in this chapter',
      ),
      const SizedBox(height: 18),
      TextField(
        controller: field,
        onChanged: (v) => setState(() => search = v),
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: subject == null
              ? 'Find a subject'
              : chapter == null
              ? 'Find a chapter'
              : 'Find a topic',
        ),
      ),
      if (subject != null) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.style_outlined),
              onPressed: () => begin(
                context,
                'practice',
                subject: subject,
                chapter: chapter,
              ),
              label: const Text('Review all'),
            ),
            TextButton.icon(
              icon: const Icon(Icons.fact_check_outlined),
              onPressed: () =>
                  begin(context, 'exam', subject: subject, chapter: chapter),
              label: const Text('Take exam'),
            ),
          ],
        ),
      ],
      const SizedBox(height: 14),
      if (grouped.isEmpty) const Panel(Text('No matches for this search.')),
      for (final e in grouped.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              leading: Icon(
                subject == null
                    ? Icons.book_outlined
                    : chapter == null
                    ? Icons.bookmark_border
                    : Icons.layers_outlined,
              ),
              title: Text(e.key),
              subtitle: Text('${e.value} cards'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => subject == null
                  ? change(e.key, null)
                  : chapter == null
                  ? change(subject, e.key)
                  : begin(
                      context,
                      'practice',
                      subject: subject,
                      chapter: chapter,
                      topic: e.key,
                    ),
            ),
            padding: EdgeInsets.zero,
          ),
        ),
    ]);
  }
}

class Progress extends ConsumerWidget {
  const Progress({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(studyProvider),
        j = c.journal,
        now = c.now,
        counts = j.counts;
    final dates = List.generate(7, (i) => dayOffset(now, i - 6));
    final week = List.generate(
      now.weekday,
      (i) => counts[studyDay(dayOffset(now, -i))] ?? 0,
    ).fold(0, (a, b) => a + b);
    final days = dates.map((d) => counts[studyDay(d)] ?? 0).toList();
    final unlocked = j.achievements;
    return PageBody([
      Text('Study progress', style: serif(context, 36)),
      const SizedBox(height: 20),
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Level ${j.level}  ·  ${j.xp} XP', style: serif(context, 24)),
            const SizedBox(height: 8),
            Text('${250 - j.xp % 250} XP to level ${j.level + 1}'),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: (j.xp % 250) / 250),
            const SizedBox(height: 16),
            Text('${j.examPoints} exam points · one per unique correct answer'),
          ],
        ),
      ),
      const Section('Last seven days'),
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$week / ${j.weekly} cards this calendar week'),
            const SizedBox(height: 16),
            Semantics(
              label:
                  'Cards credited in the last seven days: ${days.join(", ")}',
              child: SizedBox(
                height: 155,
                child: BarChart(
                  BarChartData(
                    maxY: (days.reduce((a, b) => a > b ? a : b) + 1).toDouble(),
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      leftTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      topTitles: const AxisTitles(),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (x, _) => Text(
                            [
                              'M',
                              'T',
                              'W',
                              'T',
                              'F',
                              'S',
                              'S',
                            ][dates[x.toInt()].weekday - 1],
                          ),
                        ),
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < 7; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: days[i].toDouble(),
                              width: 16,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      const Section('Achievements'),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final e in unlocked.entries)
            Chip(
              avatar: Icon(
                e.value ? Icons.workspace_premium : Icons.lock_outline,
                size: 18,
              ),
              label: Text(e.key),
            ),
        ],
      ),
      const Section('Subject mastery'),
      const Text(
        'Mature cards have reached review with at least 21 days of FSRS stability.',
      ),
      const SizedBox(height: 12),
      for (final e in c.subjects.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            Builder(
              builder: (context) {
                final n = e.value.where((q) => j.mastered(q.id)).length;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${e.key}  ·  $n/${e.value.length}'),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: n / e.value.length),
                  ],
                );
              },
            ),
          ),
        ),
    ]);
  }
}
