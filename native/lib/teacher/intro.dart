import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../src/core.dart';

/// MEDAD book intro — the same opening animation as the student web portal.
/// Shown once on first launch (shared_preferences `medad.intro.seen`),
/// can be disabled (`medad.intro.off`) and replayed from Settings.
/// Total ~3.15s + 550ms cross-fade, then [onDone] is called.
class BookIntroScreen extends StatefulWidget {
  final VoidCallback onDone;
  const BookIntroScreen({super.key, required this.onDone});

  @override
  State<BookIntroScreen> createState() => _BookIntroScreenState();
}

class _BookIntroScreenState extends State<BookIntroScreen> with TickerProviderStateMixin {
  static const _totalMs = 3150;
  late final AnimationController _c;
  late final AnimationController _exit;
  bool _simple = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: _totalMs));
    _exit = AnimationController(vsync: this, duration: const Duration(milliseconds: 550));
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _exit.forward();
    });
    _exit.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _simple = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      if (_simple) {
        _c.duration = const Duration(milliseconds: 420);
      }
      _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _exit.dispose();
    super.dispose();
  }

  void _skip() {
    _c.stop();
    _exit.forward();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: ReverseAnimation(_exit),
      child: Scaffold(
        backgroundColor: kBg,
        body: SafeArea(
          child: Stack(children: [
            Center(
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) => _simple ? _buildSimple() : _buildBook(),
              ),
            ),
            PositionedDirectional(
              top: 14, start: 16,
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, child) => AnimatedOpacity(
                  // visible until the leaves start turning (~1750ms)
                  opacity: _c.value < 0.52 ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 250),
                  child: child,
                ),
                child: TextButton(
                  onPressed: _skip,
                  style: TextButton.styleFrom(
                    foregroundColor: kText2,
                    backgroundColor: kCream,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  child: const Text('تخطي المقدمة', style: TextStyle(fontFamily: kFont, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _buildSimple() {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _c, curve: Curves.easeIn),
      child: _pageWithMark(),
    );
  }

  // ---- timeline (fractions of 3150ms) ----
  double get _entryT => CurvedAnimation(parent: _c, curve: const Interval(0, 0.222, curve: Curves.easeOutCubic)).value;
  double get _coverT => CurvedAnimation(parent: _c, curve: const Interval(0.222, 0.698, curve: Cubic(0.34, 0.04, 0.2, 1))).value;
  double _leafT(int i) {
    const starts = [1750.0, 1910.0, 2050.0];
    final s = starts[i] / _totalMs;
    final e = (starts[i] + 1150) / _totalMs;
    const curves = [Curves.easeInOutCubic, Curves.easeInOut, Cubic(0.34, 0.04, 0.2, 1)];
    return CurvedAnimation(parent: _c, curve: Interval(s, e.clamp(0.0, 1.0), curve: curves[i])).value;
  }
  double get _glowT => CurvedAnimation(parent: _c, curve: const Interval(0.825, 1.0, curve: Curves.easeOut)).value;

  static const double _w = 170, _h = 230;

  Widget _buildBook() {
    final entry = _entryT;
    final cover = _coverT;
    final glow = _glowT;
    final coverAngle = -math.pi * (168 / 180) * cover;
    // cover + flipped leaves fade out during the glow; leaves also rest at 25%
    final coverOpacity = (1 - glow).clamp(0.0, 1.0);

    return Opacity(
      opacity: entry,
      child: Transform.scale(
        scale: 0.9 + 0.1 * entry,
        child: Transform(
          alignment: Alignment.center,
          // 4° tilt on the closed book, straightens as the cover opens
          transform: Matrix4.identity()..rotateZ(4 * math.pi / 180 * (1 - cover)),
          child: SizedBox(
            width: _w + 60, height: _h + 80,
            child: Stack(alignment: Alignment.center, children: [
              // warm glow blooming behind the book
              if (glow > 0)
                Opacity(
                  opacity: glow * 0.85,
                  child: Transform.scale(
                    scale: 0.6 + 0.5 * glow,
                    child: Container(
                      width: _w + 130, height: _w + 130,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(colors: [Color(0x99F2B6A4), Color(0x00F2B6A4)], radius: 0.62),
                      ),
                    ),
                  ),
                ),
              // inside page with the mark (revealed as the cover opens; stays at the end)
              _pageWithMark(),
              // three leaves flipping after the cover
              for (var i = 0; i < 3; i++)
                _flippingLayer(
                  angle: -math.pi * (150 / 180) * _leafT(i),
                  opacity: coverOpacity * (1 - 0.75 * _leafT(i)),
                  inset: 3.0 + i * 2.5,
                ),
              // espresso hardcover, rotates about the right edge (Arabic spine)
              Opacity(
                opacity: coverOpacity,
                child: _flippingLayer(angle: coverAngle, opacity: 1, cover: true),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _flippingLayer({required double angle, required double opacity, double inset = 0, bool cover = false}) {
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Transform(
        alignment: Alignment.centerRight,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0015)
          ..rotateY(angle),
        child: Container(
          width: _w - inset, height: _h - inset,
          decoration: BoxDecoration(
            color: cover ? kNavy : kCream,
            borderRadius: BorderRadius.circular(14),
            border: cover ? null : Border.all(color: kCream3, width: 1),
            boxShadow: cover
                ? [BoxShadow(color: const Color(0x383A2616).withOpacity(0.16 + 0.14 * _entryT), blurRadius: 18 + 14 * _entryT, offset: const Offset(0, 10))]
                : null,
          ),
          // subtle spine shading on the cover's right edge
          child: cover
              ? Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    width: 10,
                    decoration: const BoxDecoration(
                      color: Color(0x1A000000),
                      borderRadius: BorderRadius.only(topRight: Radius.circular(14), bottomRight: Radius.circular(14)),
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }

  Widget _pageWithMark() {
    return Container(
      width: _w, height: _h,
      decoration: BoxDecoration(
        color: kCream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kCream3, width: 1),
      ),
      child: Center(
        child: CustomPaint(size: const Size(96, 96), painter: OpenBookMarkPainter(stroke: kText1, bookmark: kRose)),
      ),
    );
  }
}

/// The MEDAD mark: an open book drawn with three strokes (two pages + spine)
/// with a rose bookmark on the right page. On light surfaces.
class OpenBookMarkPainter extends CustomPainter {
  final Color? stroke;
  final Color? bookmark;
  const OpenBookMarkPainter({this.stroke, this.bookmark});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = this.stroke ?? kNavy;
    final bookmark = this.bookmark ?? kRose;
    final w = size.width, h = size.height;
    final p = Paint()
      ..color = stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.062
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final cx = w / 2;
    final top = h * 0.18, bottom = h * 0.82;

    // left page + right page + spine: three strokes meeting at the spine
    final book = Path()
      ..moveTo(w * 0.08, top + h * 0.06)
      ..quadraticBezierTo(w * 0.28, top - h * 0.02, cx, top + h * 0.06)
      ..quadraticBezierTo(w * 0.72, top - h * 0.02, w * 0.92, top + h * 0.06)
      ..lineTo(w * 0.92, bottom - h * 0.04)
      ..quadraticBezierTo(w * 0.72, bottom - h * 0.12, cx, bottom - h * 0.02)
      ..quadraticBezierTo(w * 0.28, bottom - h * 0.12, w * 0.08, bottom - h * 0.04)
      ..close();
    canvas.drawPath(book, p);
    canvas.drawLine(Offset(cx, top + h * 0.06), Offset(cx, bottom - h * 0.02), p);

    // rose bookmark on the right page
    final bw = w * 0.10;
    final bx = cx + w * 0.20;
    final bp = Path()
      ..moveTo(bx, top + h * 0.015)
      ..lineTo(bx + bw, top + h * 0.015)
      ..lineTo(bx + bw, top + h * 0.34)
      ..lineTo(bx + bw / 2, top + h * 0.26)
      ..lineTo(bx, top + h * 0.34)
      ..close();
    canvas.drawPath(bp, Paint()..color = bookmark);
  }

  @override
  bool shouldRepaint(covariant OpenBookMarkPainter oldDelegate) =>
      oldDelegate.stroke != stroke || oldDelegate.bookmark != bookmark;
}
