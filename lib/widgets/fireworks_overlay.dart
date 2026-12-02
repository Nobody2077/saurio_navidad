import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/sound_service.dart';

/// Gran final del 31 de diciembre: fuegos artificiales sobre el árbol y un
/// mensaje de Saurio. Se cierra solo o al tocar.
class FireworksOverlay extends StatefulWidget {
  const FireworksOverlay({
    super.key,
    required this.message,
    required this.onDone,
  });

  final String message;
  final VoidCallback onDone;

  @override
  State<FireworksOverlay> createState() => _FireworksOverlayState();
}

class _FireworksOverlayState extends State<FireworksOverlay>
    with SingleTickerProviderStateMixin {
  static const _seconds = 9.0;

  late final AnimationController _controller;
  late final List<_Rocket> _rockets;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    final random = math.Random(31);
    const palette = [
      Color(0xFFFFD86B),
      Color(0xFFFF7A70),
      Color(0xFF7BE0B0),
      Color(0xFF8FB7FF),
      Color(0xFFF7A6FF),
      Color(0xFFFFFFFF),
    ];
    // Lanzamientos escalonados, con un remate de tres juntos al final.
    const launches = [0.2, 1.3, 2.3, 3.3, 4.3, 5.4, 5.55, 5.7];
    _rockets = [
      for (var i = 0; i < launches.length; i++)
        _Rocket(
          launch: launches[i],
          x: .18 + random.nextDouble() * .64,
          apex: .13 + random.nextDouble() * .2,
          color: palette[i % palette.length],
          seed: i * 13 + 5,
        ),
    ];
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (_seconds * 1000).round()),
    )..forward().whenComplete(_close);
    SoundService.instance.play(Sfx.diciembreInicio);
    HapticFeedback.mediumImpact();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close() {
    if (_closing) {
      return;
    }
    _closing = true;
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _close,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value * _seconds;
          final fadeIn = (t / .5).clamp(0.0, 1.0);
          final fadeOut = ((_seconds - t) / .8).clamp(0.0, 1.0);
          final textIn = Curves.easeOutBack.transform(
            ((t - .6) / .8).clamp(0.0, 1.0),
          );
          return Opacity(
            opacity: fadeIn * fadeOut,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(
                    color: const Color(0xFF03050B).withValues(alpha: .55),
                  ),
                ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _FireworksPainter(rockets: _rockets, time: t),
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: MediaQuery.paddingOf(context).bottom + 120,
                  child: Transform.scale(
                    scale: .6 + .4 * textIn,
                    child: Opacity(
                      opacity: textIn.clamp(0.0, 1.0),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                        decoration: BoxDecoration(
                          color: const Color(0xF2FFF8E6),
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: const [
                            BoxShadow(color: Color(0x88FFD86B), blurRadius: 30),
                          ],
                        ),
                        child: Text(
                          widget.message,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF2B2416),
                            fontSize: 17,
                            height: 1.35,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Rocket {
  const _Rocket({
    required this.launch,
    required this.x,
    required this.apex,
    required this.color,
    required this.seed,
  });

  final double launch; // segundo en que sale
  final double x; // fracción del ancho
  final double apex; // fracción del alto donde estalla
  final Color color;
  final int seed;
}

class _FireworksPainter extends CustomPainter {
  _FireworksPainter({required this.rockets, required this.time});

  final List<_Rocket> rockets;
  final double time;

  static const _rise = 1.0; // segundos de subida
  static const _life = 1.8; // segundos que vive cada chispa
  static const _gravity = 45.0;
  static const _drag = 1.25; // resistencia del aire

  @override
  void paint(Canvas canvas, Size size) {
    for (final rocket in rockets) {
      final local = time - rocket.launch;
      if (local < 0) {
        continue;
      }
      final start = Offset(size.width * rocket.x, size.height * 1.02);
      final apex = Offset(size.width * rocket.x, size.height * rocket.apex);
      if (local < _rise) {
        _drawRising(canvas, start, apex, local / _rise, rocket.color);
      } else {
        _drawBurst(canvas, apex, local - _rise, rocket);
      }
    }
  }

  /// El cohete sube frenando (easeOut) y deja una estela corta.
  void _drawRising(Canvas canvas, Offset from, Offset to, double p, Color c) {
    Offset at(double q) =>
        Offset.lerp(from, to, Curves.easeOutCubic.transform(q.clamp(0, 1)))!;
    final head = at(p);
    final tail = at(p - .12);
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [c.withValues(alpha: 0), c],
        ).createShader(Rect.fromPoints(tail, head)),
    );
    canvas.drawCircle(head, 2.8, Paint()..color = Colors.white);
  }

  /// Estallido: cada chispa sale en círculo, frena con el aire
  /// (v·e^(−k·t)) y cae por la gravedad.
  void _drawBurst(Canvas canvas, Offset center, double t, _Rocket rocket) {
    if (t > _life) {
      return;
    }
    // Destello del estallido.
    if (t < .25) {
      canvas.drawCircle(
        center,
        40 * (1 - t / .25) + 10,
        Paint()
          ..color = rocket.color.withValues(alpha: .55 * (1 - t / .25))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    }
    final random = math.Random(rocket.seed);
    const count = 70;
    for (var i = 0; i < count; i++) {
      final angle = (i / count) * math.pi * 2 + random.nextDouble() * .12;
      final speed = 210 + random.nextDouble() * 90;
      final life = _life * (.7 + random.nextDouble() * .3);
      if (t > life) {
        continue;
      }
      // Posición con resistencia del aire: ∫ v·e^(−k·t) dt.
      Offset at(double s) {
        final travel = speed * (1 - math.exp(-_drag * s)) / _drag;
        return center +
            Offset(
              math.cos(angle) * travel,
              math.sin(angle) * travel + .5 * _gravity * s * s,
            );
      }

      final fade = 1 - t / life;
      final twinkle = .75 + .25 * math.sin(t * 30 + i);
      final color = (i.isEven ? rocket.color : Colors.white).withValues(
        alpha: (fade * twinkle).clamp(0, 1),
      );
      final p = at(t);
      // Estela solo al principio, cuando la chispa todavía va rápido.
      if (t < .7) {
        canvas.drawLine(
          at(math.max(0, t - .07)),
          p,
          Paint()
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: color.a * .5),
        );
      }
      canvas.drawCircle(
        p,
        5,
        Paint()
          ..color = color.withValues(alpha: color.a * .3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawCircle(p, 2.3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _FireworksPainter old) => old.time != time;
}
