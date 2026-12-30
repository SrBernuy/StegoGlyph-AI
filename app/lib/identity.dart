import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

const ink = Color(0xff070710);
const panel = Color(0xff151523);
const light = Color(0xfffaf9ff);
const dim = Color(0xffb3b1cb);
const line = Color(0xff84829c);
const violet = Color(0xffbba9ff);
const alert = Color(0xffffd09a);
const paper = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xff090914), Color(0xff060610), Color(0xff090912)],
);
TextStyle headline(double size, {Color color = light, int weight = 600}) =>
    TextStyle(
      fontFamily: 'Sora',
      fontSize: size,
      letterSpacing: -.025 * size,
      fontVariations: [ui.FontVariation('wght', weight.toDouble())],
      fontWeight: FontWeight.values[(weight ~/ 100 - 1).clamp(0, 8)],
      color: color,
      height: 1.26,
    );
const caption = TextStyle(fontSize: 13.5, color: dim, height: 1.42);

class Glyph extends CustomPainter {
  const Glyph();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 42, size.height / 46);
    final top = Path()
      ..moveTo(40, 1)
      ..cubicTo(39, 9, 30, 12, 20, 15)
      ..cubicTo(11, 17, 10, 20, 20.7, 24.3)
      ..cubicTo(7.5, 23, 2, 19.5, 3.6, 13.6)
      ..cubicTo(5.7, 6.3, 23, 7.4, 40, 1)
      ..close();
    final bottom = Path()
      ..moveTo(2, 45)
      ..cubicTo(4, 36, 13, 34, 22, 31)
      ..cubicTo(33, 27, 30, 23, 18.5, 18.4)
      ..cubicTo(34, 20.6, 41.3, 25.3, 37.4, 33.1)
      ..cubicTo(34, 39.9, 18.4, 39.1, 2, 45)
      ..close();
    canvas.drawPath(
      top,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(4, 20),
          const Offset(39, 2),
          const [Color(0xff8561e3), Color(0xffe3d3ff), Color(0xffa680fa)],
          const [0, .46, 1],
        ),
    );
    canvas.drawPath(
      bottom,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(36, 18),
          const Offset(5, 43),
          const [
            Color(0xff765bd8),
            Color(0xffaa96ff),
            Color(0xffd2c0ff),
            Color(0xffb096ff),
          ],
          const [0, .45, .86, 1],
        ),
    );
    final hair = Paint()
      ..color = violet.withValues(alpha: .77)
      ..strokeWidth = .65;
    canvas.drawLine(const Offset(18, 16), const Offset(28, 20.2), hair);
    canvas.drawLine(const Offset(14, 25), const Offset(23.4, 29.1), hair);
    canvas.restore();
  }

  @override
  bool shouldRepaint(Glyph old) => false;
}

// The wave is decorative. Its only inputs are UI state and tap events.
class Pulse extends StatefulWidget {
  const Pulse({
    super.key,
    required this.reverse,
    required this.busy,
    required this.calm,
    required this.beat,
    required this.compact,
    required this.height,
    required this.motion,
  });
  final bool reverse, busy, calm, compact, motion;
  final double height;
  final ValueNotifier<int> beat;
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _clock = _WaveClock();
  Duration? _last;
  bool _animated = false;
  @override
  void initState() {
    super.initState();
    widget.beat.addListener(_beat);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Pulse old) {
    super.didUpdateWidget(old);
    if (old.beat != widget.beat) {
      old.beat.removeListener(_beat);
      widget.beat.addListener(_beat);
    }
    _sync();
    if (widget.compact != old.compact ||
        widget.reverse != old.reverse ||
        widget.busy != old.busy) {
      _beat();
    }
  }

  void _sync() {
    _animated =
        widget.motion &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (_animated && !_ticker.isActive) {
      _last = null;
      _ticker.start();
    }
    if (!_animated && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _beat() {
    if (_animated) _clock.age = 0;
  }

  void _tick(Duration elapsed) {
    final dt = _last == null ? 0.033 : (elapsed - _last!).inMicroseconds / 1e6;
    if (dt < .031) return;
    _last = elapsed;
    _clock.step(math.min(.08, dt), widget.reverse, widget.busy, widget.calm);
  }

  @override
  void dispose() {
    widget.beat.removeListener(_beat);
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: AnimatedContainer(
        duration: Duration(milliseconds: _animated ? 390 : 0),
        curve: Curves.easeOutCubic,
        width: double.infinity,
        height: widget.height,
        child: CustomPaint(
          painter: _Ribbon(_clock, widget.compact, widget.reverse, widget.calm),
          willChange: _animated,
        ),
      ),
    ),
  );
}

class _WaveClock extends ChangeNotifier {
  double phase = 0, age = 10, travel = 0, speed = 0;
  void step(double dt, bool reverse, bool busy, bool calm) {
    age += dt;
    final target =
        (reverse ? -1 : 1) *
        2 *
        math.pi /
        (busy
            ? 3.25
            : calm
            ? 16
            : 10);
    speed += (target - speed) * math.min(1, dt * 7);
    phase = (phase + speed * dt) % (math.pi * 20);
    travel = (travel + dt * speed * 6) % 5;
    notifyListeners();
  }
}

class _Ribbon extends CustomPainter {
  _Ribbon(this.clock, this.compact, this.reverse, this.calm)
    : super(repaint: clock);
  final _WaveClock clock;
  final bool compact, reverse, calm;
  Float32List? _buffer;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    final phase = clock.phase;
    final a = math.sin(phase), b = math.cos(phase);
    final flow = phase + .21 * a;
    final amplitude = (calm ? 0.76 : 1.0) * (compact ? 0.91 : 1.04);
    final ripple = clock.age < 1.1 ? math.exp(-2.2 * clock.age) : 0.0;
    final cx = reverse ? 1 - clock.age * 1.72 : clock.age * 1.72;
    final colors = const [
      Color(0xff8557ef),
      Color(0xffcfafff),
      Color(0xff9d95ff),
      Color(0xffa482fe),
      Color(0xff7fb7ff),
      Color(0xff7069ef),
    ];
    final shader = ui.Gradient.linear(
      Offset.zero,
      Offset(w, 0),
      reverse ? colors.reversed.toList() : colors,
      const [0, .2, .4, .6, .8, 1],
    );
    final dots = Paint()
      ..shader = shader
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.plus;
    final thread = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..blendMode = BlendMode.plus;
    final steps = (w / (compact ? 2.16 : 2.28)).ceil().clamp(80, 380);
    final points = _buffer != null && _buffer!.length == 2 * (steps + 2)
        ? _buffer!
        : (_buffer = Float32List(2 * (steps + 2)));
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (int k = 1; k >= 0; k--) {
      final rows = (compact ? 21 : 32) - (k == 1 ? 10 : 0);
      for (int j = 0; j < rows; j++) {
        final f = j / (rows - 1), z = 2 * f - 1;
        final strength = math.exp(-math.pow((f - .52) * 7.5, 2));
        final offset = .16 * b * z + .08 * a;
        final main = k == 0;
        final withLine = strength > .1 || j % 6 == 0;
        final path = withLine ? Path() : null;
        final shift = (clock.travel + j * .317) % 1;
        for (int i = 0; i < steps + 2; i++) {
          final x = (i - 1 + shift) / steps;
          final theta = x * 7.7 - .26 - flow + offset;
          final v = main
              ? -(.213 + .026 * b) * math.sin(theta + z * .51) +
                    .022 * math.sin(2 * theta + phase + .6 * z) +
                    .19 * z * math.cos(5.7 * x - 1.1 * phase + .26) +
                    .06 *
                        (.55 + .45 * math.cos(10.4 * x - .8 * flow + .6)) *
                        math.sin(1.3 * theta + 2.7 * z + .25 * a)
              : -.114 * math.sin(8.6 * x - .81 * flow + .37 + .92 * z) -
                    .0935 * z * math.cos(theta + .8) +
                    .075 * math.cos(1.65 * theta + 1.25 * z + a) +
                    .025 * math.sin(theta * .5);
          final d = x - cx;
          final pulse = ripple > 0
              ? 0.16 * ripple * math.exp(-29 * d * d) * math.cos(5 * x + flow)
              : 0.0;
          final y = 1.85 * (v + pulse) * amplitude;
          final py = h * (.5 + y * (27 + y * y) / (1.64 * (27 + 9 * y * y)));
          final px = x * w;
          points[2 * i] = px;
          points[2 * i + 1] = py;
          if (i == 0) {
            path?.moveTo(px, py);
          } else {
            path?.lineTo(px, py);
          }
        }
        dots.strokeWidth = (compact ? 0.77 : .95) + .36 * strength;
        dots.color = Colors.white.withValues(
          alpha: (main ? 0.63 : .45) + .22 * strength,
        );
        canvas.drawRawPoints(ui.PointMode.points, points, dots);
        if (path != null) {
          thread.strokeWidth = .4 + .2 * strength;
          thread.color = Colors.white.withValues(alpha: .12 + .26 * strength);
          canvas.drawPath(path, thread);
          if (j == rows ~/ 2) {
            final halo = Paint()
              ..shader = shader
              ..style = PaintingStyle.stroke
              ..strokeWidth = compact ? 5 : 10
              ..blendMode = BlendMode.plus
              ..color = Colors.white.withValues(alpha: .4)
              ..maskFilter = ui.MaskFilter.blur(
                ui.BlurStyle.normal,
                compact ? 4 : 8,
              );
            canvas.drawPath(path, halo);
          }
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Ribbon old) =>
      old.clock != clock ||
      old.compact != compact ||
      old.reverse != reverse ||
      old.calm != calm;
}
