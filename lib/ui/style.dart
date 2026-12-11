import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

const ink = Color(0xff153e36),
    mint = Color(0xffbde3c7),
    gold = Color(0xfff6c676);
ThemeData paperTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final surface = dark ? const Color(0xff14221e) : const Color(0xfff7f6ef);
  final scheme = ColorScheme.fromSeed(seedColor: ink, brightness: b).copyWith(
    surface: surface,
    primary: dark ? mint : ink,
    secondary: dark ? gold : const Color(0xff86532a),
    surfaceContainerLow: dark
        ? const Color(0xff1d3028)
        : const Color(0xfffffef9),
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: b,
  );
  return base.copyWith(
    scaffoldBackgroundColor: surface,
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: dark ? const Color(0xff354d40) : const Color(0xffdcebdd),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

TextStyle serif(BuildContext c, [double size = 32]) => TextStyle(
  fontFamily: 'serif',
  fontSize: size,
  height: 1.12,
  letterSpacing: -.7,
  color: Theme.of(c).colorScheme.onSurface,
);

class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 54});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: ink,
      borderRadius: BorderRadius.circular(size * .28),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        Transform.rotate(
          angle: -.16,
          child: Container(
            width: size * .45,
            height: size * .52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: mint, width: 2),
            ),
          ),
        ),
        Transform.translate(
          offset: Offset(size * .07, -size * .02),
          child: Container(
            width: size * .44,
            height: size * .54,
            decoration: BoxDecoration(
              color: mint,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(Icons.add_rounded, size: size * .36, color: ink),
          ),
        ),
      ],
    ),
  );
}

class Panel extends StatelessWidget {
  final Widget child;
  final Color? color;
  final EdgeInsets padding;
  const Panel(
    this.child, {
    super.key,
    this.color,
    this.padding = const EdgeInsets.all(18),
  });
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: Theme.of(
          context,
        ).colorScheme.outlineVariant.withValues(alpha: .5),
      ),
    ),
    child: child,
  );
}

class PageBody extends StatelessWidget {
  final List<Widget> children;
  const PageBody(this.children, {super.key});
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}

class Section extends StatelessWidget {
  final String title;
  const Section(this.title, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Text(title, style: serif(context, 24)),
  );
}

void begin(
  BuildContext c,
  String mode, {
  String? subject,
  String? chapter,
  String? topic,
}) => c.push(
  Uri(
    path: '/session',
    queryParameters: {
      'mode': mode,
      'subject': ?subject,
      'chapter': ?chapter,
      'topic': ?topic,
    },
  ).toString(),
);
void notice(BuildContext c, String message) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));

class Ring extends StatelessWidget {
  final int value, target;
  final double size;
  const Ring(this.value, this.target, {super.key, this.size = 85});
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: (value / target).clamp(0, 1).toDouble()),
      duration: const Duration(milliseconds: 550),
      builder: (_, v, _) => Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: v,
              strokeWidth: 7,
              strokeCap: StrokeCap.round,
              backgroundColor: Colors.white24,
              color: gold,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$value',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '/ $target',
                style: const TextStyle(color: mint, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
