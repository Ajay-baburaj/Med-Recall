import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/controller.dart';
import '../domain/study.dart';
import 'style.dart';

class Session extends ConsumerStatefulWidget {
  final Map<String, String> query;
  const Session({super.key, required this.query});
  @override
  ConsumerState<Session> createState() => _SessionState();
}

class _SessionState extends ConsumerState<Session>
    with SingleTickerProviderStateMixin {
  late final AnimationController flip;
  final random = Random();
  late final List<Question> eligible;
  late List<Question> deck;
  final runId = DateTime.now().microsecondsSinceEpoch.toString();
  String get mode => widget.query['mode'] ?? 'plan';
  bool get exam => mode == 'exam';
  int index = 0, points = 0, correct = 0, size = 10;
  bool revealed = false, busy = false, configured = false;
  String? choice;
  List<String> options = [];
  final missed = <Question>[];
  @override
  void initState() {
    super.initState();
    flip = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    final c = ref.read(studyProvider), j = c.journal, query = widget.query;
    final weakTopics = {
      for (final q in c.bank)
        if (j.weak(q.id)) (q.subject, q.chapter, q.topic),
    };
    eligible = (mode == 'plan' ? j.plan(c.bank, c.now) : c.bank)
        .where(
          (q) =>
              (query['subject'] == null || query['subject'] == q.subject) &&
              (query['chapter'] == null || query['chapter'] == q.chapter) &&
              (query['topic'] == null || query['topic'] == q.topic) &&
              switch (mode) {
                'saved' => j.saved.contains(q.id),
                'weak' => weakTopics.contains((q.subject, q.chapter, q.topic)),
                'case' || 'visual' => q.kind == mode,
                _ => true,
              },
        )
        .toList();
    if (mode == 'weak') {
      eligible.sort((a, b) => (j.weak(b.id) ? 1 : 0) - (j.weak(a.id) ? 1 : 0));
    }
    deck = eligible;
    size = min(size, eligible.length);
  }

  @override
  void dispose() {
    flip.dispose();
    super.dispose();
  }

  void prepare() {
    options = examOptions(deck[index], ref.read(studyProvider).bank, random);
    choice = null;
  }

  void startExam() {
    setState(() {
      deck = (eligible.toList()..shuffle(random)).take(size).toList();
      configured = true;
      prepare();
    });
  }

  void turn() {
    if (revealed || busy) return;
    HapticFeedback.selectionClick();
    setState(() => revealed = true);
    flip.forward();
  }

  Future<void> save(int grade, {String? selected}) async {
    if (busy || (exam && choice != null)) return;
    setState(() => busy = true);
    final c = ref.read(studyProvider), before = c.journal;
    try {
      final q = deck[index];
      final earned = await c.record(q, grade, '$runId/$index', exam);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      points += earned;
      final previous = before.achievements;
      final gained = c.journal.achievements.entries
          .where((e) => e.value && previous[e.key] != true)
          .map((e) => e.key)
          .toList();
      if (c.journal.level > before.level) {
        gained.add('Level ${c.journal.level}');
      }
      if (gained.isNotEmpty) {
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ink,
            behavior: SnackBarBehavior.floating,
            content: Row(
              children: [
                const Icon(
                  Icons.workspace_premium,
                  color: gold,
                ).animate().scale(duration: 350.ms, curve: Curves.easeOutBack),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${gained.join(" · ")} unlocked',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      if (exam) {
        setState(() {
          choice = selected;
          revealed = true;
          if (grade == 3) {
            correct++;
          } else {
            missed.add(q);
          }
          busy = false;
        });
      } else {
        advance();
      }
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        notice(context, 'Could not record this answer. Tap to retry.');
      }
    }
  }

  void advance() {
    setState(() {
      index++;
      busy = false;
      revealed = false;
      choice = null;
      flip.reset();
      if (exam && index < deck.length) prepare();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(studyProvider);
    final title = switch (mode) {
      'plan' => 'Daily review',
      'case' => 'Clinical cases',
      'exam' => 'Examination',
      'weak' => 'Weak topics',
      'saved' => 'Bookmarks',
      'visual' => 'Image occlusion',
      _ => 'Review',
    };
    final q = index < deck.length ? deck[index] : null;
    final body = <Widget>[];
    if (eligible.isEmpty) {
      body.addAll([
        const Icon(Icons.check_circle_outline, size: 55),
        const SizedBox(height: 20),
        Text(switch (mode) {
          'saved' => 'No bookmarks yet',
          'weak' => 'No weak topics yet',
          _ => 'No cards to review',
        }, style: serif(context)),
        const SizedBox(height: 10),
        Text(switch (mode) {
          'saved' => 'Use the bookmark on a study card to save it here.',
          'weak' =>
            'Rate a scheduled card Again or Hard to revisit its topic here.',
          _ => 'Visit your library to choose a different set.',
        }),
      ]);
    } else if (exam && !configured) {
      body.addAll([
        Text('Build your exam', style: serif(context, 36)),
        const SizedBox(height: 12),
        Text(
          '${eligible.length} eligible questions · ${widget.query['subject'] ?? "All subjects"}',
        ),
        const Section('Question count'),
        Wrap(
          spacing: 8,
          children: [
            for (final n in (<int>{
              min(5, eligible.length),
              min(10, eligible.length),
              min(25, eligible.length),
              eligible.length,
            }.toList()..sort()))
              ChoiceChip(
                label: Text(n == eligible.length ? 'All ($n)' : '$n'),
                selected: n == size,
                onSelected: (_) => setState(() => size = n),
              ),
          ],
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: startExam, child: const Text('Begin exam')),
      ]);
    } else if (q == null) {
      body.addAll([
        const Icon(
          Icons.workspace_premium_rounded,
          color: Color(0xffb68539),
          size: 72,
        ),
        const SizedBox(height: 16),
        Text('Session complete', style: serif(context, 36)),
        const SizedBox(height: 12),
        Text(
          exam
              ? '$correct / ${deck.length} correct  ·  +$points XP'
              : '$index cards reviewed  ·  +$points XP',
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => context.go('/'),
          child: const Text('Back to today'),
        ),
        if (missed.isNotEmpty) ...[
          const Section('Review missed answers'),
          for (final m in missed)
            ListTile(
              title: Text(m.prompt),
              subtitle: Text('${m.answer}\n${m.citation}'),
              onTap: () => _source(context, m, false),
            ),
        ],
      ]);
    } else {
      body.addAll([
        Row(
          children: [
            Expanded(
              child: Text('${q.subject}  ·  ${index + 1} of ${deck.length}'),
            ),
            IconButton(
              tooltip: c.journal.saved.contains(q.id)
                  ? 'Remove bookmark'
                  : 'Bookmark card',
              icon: Icon(
                c.journal.saved.contains(q.id)
                    ? Icons.bookmark
                    : Icons.bookmark_border,
              ),
              onPressed: () async {
                await c.mark(q.id);
              },
            ),
          ],
        ),
        LinearProgressIndicator(value: index / deck.length),
        const SizedBox(height: 16),
        Text(
          q.kind == 'case' ? q.chapter : q.topic,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
      ]);
      Widget face(bool back) => Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              back
                  ? 'SOURCE ANSWER'
                  : switch (q.kind) {
                      'case' => 'CLINICAL RECALL',
                      'visual' => 'FIGURE STUDY',
                      _ => 'COMPLETE THE SOURCE LINE',
                    },
              style: const TextStyle(
                fontSize: 11,
                letterSpacing: 1.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 18),
            Text(back ? q.answer : q.prompt, style: serif(context, 26)),
            if (back && q.evidence != q.answer) ...[
              const SizedBox(height: 14),
              Text(q.evidence, style: const TextStyle(height: 1.5)),
            ],
            if (q.kind != 'case') ...[
              const SizedBox(height: 14),
              _Excerpt(q: q, hidden: !back),
            ],
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: q.kind == 'case' && !back
                  ? null
                  : () => _source(context, q, !back),
              icon: const Icon(Icons.find_in_page_outlined, size: 18),
              label: Text(q.citation),
            ),
          ],
        ),
      );
      if (exam) {
        body.add(face(revealed));
        if (choice != null) {
          body.addAll([
            const SizedBox(height: 14),
            Text(choice == q.answer ? 'Correct' : 'Your answer: $choice'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: advance,
              child: Text(
                index + 1 == deck.length ? 'See results' : 'Next question',
              ),
            ),
          ]);
        } else {
          body.addAll([
            const SizedBox(height: 12),
            for (final o in options)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => save(o == q.answer ? 3 : 1, selected: o),
                  child: Text(o),
                ),
              ),
          ]);
        }
      } else {
        body.add(
          GestureDetector(
            onTap: turn,
            child: AnimatedBuilder(
              animation: flip,
              builder: (_, _) {
                final back = flip.value >= .5;
                final angle = pi * (back ? flip.value - 1 : flip.value);
                return Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0012)
                    ..rotateY(angle),
                  child: face(back),
                );
              },
            ),
          ),
        );
        body.add(const SizedBox(height: 16));
        if (!revealed) {
          body.add(
            FilledButton.icon(
              onPressed: turn,
              icon: const Icon(Icons.flip),
              label: const Text('Reveal answer'),
            ),
          );
        } else {
          final now = c.now, mem = c.journal.memory[q.id];
          final due = mem == null || !mem.card.due.isAfter(now);
          if (!due) {
            body.add(
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Extra practice · already scheduled'),
              ),
            );
          }
          body.add(
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 1; i <= 4; i++)
                  OutlinedButton(
                    onPressed: busy ? null : () => save(i),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(['Again', 'Hard', 'Good', 'Easy'][i - 1]),
                        if (due)
                          Text(
                            _interval(
                              Recall.next(
                                q.id,
                                mem?.card,
                                i,
                                now,
                              ).due.difference(now),
                            ),
                            style: const TextStyle(fontSize: 11),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        }
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: PageBody(body),
    );
  }

  String _interval(Duration d) => d.inDays > 0
      ? '${d.inDays}d'
      : d.inHours > 0
      ? '${d.inHours}h'
      : '${max(1, d.inMinutes)}m';
}

void _source(BuildContext context, Question q, bool hidden) => showDialog(
  context: context,
  builder: (c) => Dialog.fullscreen(
    child: Scaffold(
      appBar: AppBar(
        leading: CloseButton(onPressed: () => Navigator.pop(c)),
        title: Text(q.citation),
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 8,
          child: AspectRatio(aspectRatio: q.aspect, child: _Paper(q, hidden)),
        ),
      ),
    ),
  ),
);

class _Paper extends StatelessWidget {
  final Question q;
  final bool hidden;
  const _Paper(this.q, this.hidden);
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, s) => Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/pages/${q.image}',
          fit: BoxFit.fill,
          excludeFromSemantics: true,
        ),
        Positioned(
          left: q.box.left * s.maxWidth - 1,
          top: q.box.top * s.maxHeight - 1,
          width: q.box.width * s.maxWidth + 2,
          height: q.box.height * s.maxHeight + 2,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: hidden ? ink : Colors.transparent,
              border: Border.all(
                color: hidden ? gold : Colors.deepOrange,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Excerpt extends StatelessWidget {
  final Question q;
  final bool hidden;
  const _Excerpt({required this.q, required this.hidden});
  @override
  Widget build(BuildContext context) {
    final mark = q.figure ?? q.box;
    final width = max(mark.width + .08, .62).clamp(.0, 1.0);
    final height = max(mark.height + .08, .22).clamp(.0, 1.0);
    final left = (mark.center.dx - width / 2).clamp(0.0, 1 - width);
    final top = (mark.center.dy - height / 2).clamp(0.0, 1 - height);
    return Semantics(
      button: true,
      label: 'Open source page ${q.page}',
      child: InkWell(
        onTap: () => _source(context, q, hidden),
        child: AspectRatio(
          aspectRatio: q.aspect * width / height,
          child: LayoutBuilder(
            builder: (_, box) {
              final w = box.maxWidth / width, h = box.maxHeight / height;
              return ClipRect(
                child: Stack(
                  children: [
                    Positioned(
                      left: -left * w,
                      top: -top * h,
                      width: w,
                      height: h,
                      child: _Paper(q, hidden),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
