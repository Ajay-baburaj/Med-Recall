import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'data/controller.dart';
import 'ui/desk.dart';
import 'ui/session.dart';
import 'ui/settings.dart';
import 'ui/style.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Launch());
}

class Launch extends StatefulWidget {
  const Launch({super.key});
  @override
  State<Launch> createState() => _LaunchState();
}

class _LaunchState extends State<Launch> {
  late Future<StudyController> open = StudyController.open();
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: open,
    builder: (context, s) {
      if (s.hasData) {
        return ProviderScope(
          overrides: [studyProvider.overrideWith((ref) => s.requireData)],
          child: const MedRecall(),
        );
      }
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: paperTheme(Brightness.light),
        darkTheme: paperTheme(Brightness.dark),
        home: Scaffold(
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandMark(),
                  const SizedBox(height: 22),
                  const Text(
                    'MedRecall',
                    style: TextStyle(fontFamily: 'serif', fontSize: 36),
                  ),
                  const SizedBox(height: 24),
                  if (s.hasError) ...[
                    const Text('Your journal could not be opened.'),
                    TextButton(
                      onPressed: () =>
                          setState(() => open = StudyController.open()),
                      child: const Text('Try again'),
                    ),
                  ] else ...[
                    ExcludeSemantics(
                      child:
                          Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: ink,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final fraction in [.32, .7, .5])
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        child: FractionallySizedBox(
                                          widthFactor: fraction,
                                          child: Container(
                                            height: 9,
                                            decoration: BoxDecoration(
                                              color: mint.withValues(
                                                alpha: .35,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              )
                              .animate(
                                onPlay: (controller) => controller.repeat(),
                              )
                              .shimmer(
                                duration: 1250.ms,
                                color: Colors.white24,
                              ),
                    ),
                    const SizedBox(height: 12),
                    const Text('Opening your study library…'),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class MedRecall extends ConsumerStatefulWidget {
  const MedRecall({super.key});
  @override
  ConsumerState<MedRecall> createState() => _MedRecallState();
}

class _MedRecallState extends ConsumerState<MedRecall> {
  late final router = GoRouter(
    refreshListenable: ref.read(studyProvider),
    redirect: (context, s) {
      final fresh = ref.read(studyProvider).journal.nickname.isEmpty;
      if (fresh && s.uri.path != '/welcome') return '/welcome';
      if (!fresh && s.uri.path == '/welcome') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const Welcome()),
      ShellRoute(
        builder: (_, s, child) => DeskShell(path: s.uri.path, child: child),
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Today()),
          GoRoute(path: '/library', builder: (_, _) => const Library()),
          GoRoute(path: '/progress', builder: (_, _) => const Progress()),
        ],
      ),
      GoRoute(path: '/settings', builder: (_, _) => const Settings()),
      GoRoute(
        path: '/session',
        builder: (_, s) => Session(query: s.uri.queryParameters),
      ),
    ],
  );
  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(
      studyProvider.select((s) => s.journal.prefs['theme']),
    );
    return MaterialApp.router(
      title: 'MedRecall',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: paperTheme(Brightness.light),
      darkTheme: paperTheme(Brightness.dark),
      themeMode: ThemeMode.values.firstWhere(
        (t) => t.name == mode,
        orElse: () => ThemeMode.system,
      ),
    );
  }
}
