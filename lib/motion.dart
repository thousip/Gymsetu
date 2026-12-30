import 'package:material_ui/material_ui.dart';

const accent = Color(0xffc4fb65);
Duration speed(BuildContext c, int ms) =>
    Duration(milliseconds: MediaQuery.disableAnimationsOf(c) ? 0 : ms);

class Mark extends StatelessWidget {
  final double size;
  final bool square;
  const Mark({super.key, this.size = 44, this.square = false});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xffe3ffa4), accent],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(square ? 0 : size * .32),
    ),
    child: CustomPaint(painter: _Glyph()),
  );
}

class _Glyph extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 48);
    final paint = Paint()
      ..color = const Color(0xff10291f)
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 3; i++) {
      final x = 11.0 + 10 * i;
      c.drawLine(Offset(x, 32 - i * 4), Offset(x + 6, 20 - i * 4), paint);
    }
    c.drawLine(const Offset(14, 26), const Offset(34, 18), paint);
  }

  @override
  bool shouldRepaint(_Glyph old) => false;
}

class Intro extends StatelessWidget {
  final VoidCallback finish;
  final bool busy;
  const Intro({super.key, required this.finish, required this.busy});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff091c17),
    body: Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: speed(context, 1050),
        onEnd: finish,
        builder: (ctx, t, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.scale(
              scale: Curves.easeOutBack.transform((t * 2.4).clamp(0, 1)),
              child: const Mark(size: 82),
            ),
            const SizedBox(height: 24),
            Semantics(
              label: 'GymSetu',
              excludeSemantics: true,
              child: Text(
                'GymSetu'.substring(0, ((t - .2) * 10).floor().clamp(0, 7)),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 37,
                  letterSpacing: -1.8,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 30),
            SizedBox(
              width: 126,
              child: LinearProgressIndicator(
                value: t == 1 && busy ? null : t,
                color: accent,
                backgroundColor: Colors.white12,
                minHeight: 3,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class Press extends StatefulWidget {
  final Widget child;
  const Press({super.key, required this.child});
  @override
  State<Press> createState() => _Press();
}

class _Press extends State<Press> {
  bool down = false;
  void change(bool value) {
    if (value != down) setState(() => down = value);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => change(true),
    onPointerCancel: (_) => change(false),
    onPointerUp: (_) => change(false),
    child: AnimatedScale(
      scale: down ? 0.968 : 1,
      duration: speed(context, down ? 80 : 180),
      curve: Curves.easeOutQuart,
      child: widget.child,
    ),
  );
}

class Reveal extends StatelessWidget {
  final Widget child;
  const Reveal({super.key, required this.child});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: speed(context, 340),
    curve: Curves.easeOutCubic,
    builder: (_, v, w) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: w),
    ),
    child: child,
  );
}

class PulseChart extends StatelessWidget {
  final List<int> counts;
  final List<String> labels;
  const PulseChart(this.counts, this.labels, {super.key});
  @override
  Widget build(BuildContext context) {
    final peak = counts.reduce((a, b) => a > b ? a : b);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: speed(context, 830),
      builder: (_, t, child) => Row(
        children: [
          for (int i = 0; i < 7; i++)
            Expanded(
              child: Semantics(
                label: '${labels[i]} ${counts[i]} check-ins',
                child: Column(
                  children: [
                    SizedBox(
                      height: 78,
                      width: 25,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .055),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            height:
                                3 +
                                75 *
                                    counts[i] /
                                    (peak == 0 ? 1 : peak) *
                                    Curves.easeOutCubic.transform(
                                      ((t - i * .055) / .67).clamp(0, 1),
                                    ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(9),
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: i == 6
                                    ? const [Color(0xffe3ffa4), accent]
                                    : const [
                                        Color(0xff66aa96),
                                        Color(0xff327567),
                                      ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      labels[i],
                      style: TextStyle(
                        color: i == 6 ? accent : Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
