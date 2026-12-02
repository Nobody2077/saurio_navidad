import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/memory.dart';
import '../services/sound_service.dart';
import '../utils/memory_style.dart';

/// Ceremonia de diciembre: el cofre se abre y cada recuerdo del día sale
/// volando como una tarjeta grande, se muestra con un zoom lento (Ken Burns)
/// y se encoge hasta colgarse como esfera en el árbol.
///
/// Cada tarjeta usa un único controlador de 0 a 1 dividido en tramos:
///   0.00–0.22 sale del cofre · 0.22–0.80 se muestra · 0.80–1.00 vuela al árbol
class ChestRevealOverlay extends StatefulWidget {
  const ChestRevealOverlay({
    super.key,
    required this.memories,
    required this.intro,
    required this.onRevealed,
    required this.onFinished,
  });

  final List<Memory> memories;
  final String intro;

  /// Se llama cuando una tarjeta llega al árbol (o al saltar).
  final void Function(Memory memory) onRevealed;
  final VoidCallback onFinished;

  @override
  State<ChestRevealOverlay> createState() => _ChestRevealOverlayState();
}

class _ChestRevealOverlayState extends State<ChestRevealOverlay>
    with TickerProviderStateMixin {
  static const _outEnd = .22;
  static const _holdEnd = .80;

  late final AnimationController _intro;
  late final AnimationController _card;
  late final AnimationController _outro;
  late final AnimationController _ambient;

  // Copia propia: la pantalla principal achica su lista a medida que salen.
  late final List<Memory> _queue = List.of(widget.memories);
  int _index = -1;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _card = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6200),
    )..addStatusListener(_onCardStatus);
    _outro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );
    _ambient = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    _start();
  }

  @override
  void dispose() {
    _intro.dispose();
    _card.dispose();
    _outro.dispose();
    _ambient.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    SoundService.instance.play(Sfx.cofreAbrir);
    HapticFeedback.mediumImpact();
    await _intro.forward();
    if (mounted) {
      _nextCard();
    }
  }

  Future<void> _nextCard() async {
    if (_finishing) {
      return;
    }
    final next = _index + 1;
    if (next >= _queue.length) {
      await _finish();
      return;
    }
    final memory = _queue[next];
    // Carga la foto antes de que salga, para que no aparezca de golpe.
    final file = _photoFile(memory);
    if (file != null) {
      try {
        await precacheImage(ResizeImage(FileImage(file), width: 1000), context);
      } catch (_) {
        // Si la foto no carga, la tarjeta igual sale con su ícono.
      }
    }
    if (!mounted || _finishing) {
      return;
    }
    setState(() => _index = next);
    SoundService.instance.play(Sfx.diaDesbloquear);
    HapticFeedback.lightImpact();
    _card.forward(from: 0);
  }

  void _onCardStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _index < 0) {
      return;
    }
    final memory = _queue[_index];
    SoundService.instance.play(Sfx.esferaGuardar);
    widget.onRevealed(memory);
    _nextCard();
  }

  /// Tocar adelanta: si sale, se planta; si se muestra, vuela al árbol.
  void _advance() {
    if (_index < 0 || _finishing) {
      return;
    }
    final v = _card.value;
    if (v < _outEnd) {
      _card.value = _outEnd;
      _card.forward();
    } else if (v < _holdEnd) {
      _card.value = _holdEnd;
      _card.forward();
    }
  }

  Future<void> _skipAll() async {
    if (_finishing) {
      return;
    }
    _card.stop();
    final from = _index < 0 ? 0 : _index;
    for (var i = from; i < _queue.length; i++) {
      widget.onRevealed(_queue[i]);
    }
    await _finish();
  }

  Future<void> _finish() async {
    if (_finishing) {
      return;
    }
    _finishing = true;
    await _outro.forward();
    if (mounted) {
      widget.onFinished();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_intro, _card, _outro, _ambient]),
      builder: (context, _) {
        final size = MediaQuery.sizeOf(context);
        final chest = Offset(size.width / 2, size.height * .90);
        final tree = Offset(size.width / 2, size.height * .56);
        final fadeIn = Curves.easeOut.transform(
          const Interval(0, .35).transform(_intro.value),
        );
        final fadeOut = 1 - Curves.easeIn.transform(_outro.value);
        final presence = fadeIn * fadeOut;

        final memory = _index >= 0 ? _queue[_index] : null;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _advance,
          child: Opacity(
            opacity: presence,
            child: Stack(
              children: [
                // Velo oscuro para que la tarjeta sea protagonista.
                Positioned.fill(
                  child: ColoredBox(
                    color: const Color(0xFF05070D).withValues(alpha: .78),
                  ),
                ),
                // Resplandor del cofre abierto.
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ChestGlowPainter(
                      center: chest,
                      intensity: _glowIntensity(),
                      pulse: _ambient.value,
                    ),
                  ),
                ),
                // Chispas: estallido al abrir y al salir cada tarjeta.
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _SparklePainter(
                        origin: chest,
                        introSeconds: _intro.value * 2.4,
                        cardSeconds: _index >= 0 ? _card.value * 6.2 : -1,
                        seed: _index + 1,
                        accent: memory != null
                            ? typeColor(memory.type)
                            : const Color(0xFFFFE08A),
                      ),
                    ),
                  ),
                ),
                if (memory != null)
                  _FlyingCard(
                    key: ValueKey(memory.id),
                    memory: memory,
                    t: _card.value,
                    from: chest,
                    to: tree,
                    screen: size,
                    ambient: _ambient.value,
                  ),
                // Texto de Saurio arriba.
                Positioned(
                  left: 20,
                  right: 20,
                  top: MediaQuery.paddingOf(context).top + 18,
                  child: _Header(
                    intro: widget.intro,
                    index: _index,
                    total: _queue.length,
                    introProgress: _intro.value,
                  ),
                ),
                Positioned(
                  right: 16,
                  bottom: MediaQuery.paddingOf(context).bottom + 20,
                  child: TextButton.icon(
                    onPressed: _skipAll,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFE9D9A8),
                      backgroundColor: const Color(0x22FFFFFF),
                    ),
                    icon: const Icon(Icons.fast_forward_rounded, size: 18),
                    label: const Text('Saltar'),
                  ),
                ),
                if (_index >= 0)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: MediaQuery.paddingOf(context).bottom + 30,
                    child: const IgnorePointer(
                      child: Text(
                        'Toca para seguir',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0x99FFFFFF),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  double _glowIntensity() {
    final intro = math.sin(
      const Interval(.1, 1).transform(_intro.value) * math.pi / 2,
    );
    if (_index < 0) {
      return intro;
    }
    // Brilla fuerte cuando sale cada tarjeta y baja mientras se muestra.
    final burst = 1 - const Interval(0, .35).transform(_card.value);
    return .55 + burst * .45;
  }
}

/// Saurio arriba: el saludo del día y el contador «2 de 5».
class _Header extends StatelessWidget {
  const _Header({
    required this.intro,
    required this.index,
    required this.total,
    required this.introProgress,
  });

  final String intro;
  final int index;
  final int total;
  final double introProgress;

  @override
  Widget build(BuildContext context) {
    final appear = Curves.easeOutBack.transform(
      const Interval(.15, .55).transform(introProgress),
    );
    return Transform.translate(
      offset: Offset(0, (1 - appear) * -30),
      child: Opacity(
        opacity: appear.clamp(0, 1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Image.asset(
              'assets/saurio/excited/saurio.png',
              width: 64,
              height: 64,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                decoration: BoxDecoration(
                  color: const Color(0xF2FFF8E6),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      intro,
                      style: const TextStyle(
                        color: Color(0xFF2B2416),
                        fontSize: 14,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (index >= 0 && total > 1) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${index + 1} de $total',
                        style: const TextStyle(
                          color: Color(0xFF8A6D2A),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La tarjeta tipo polaroid que sale del cofre y termina como esfera.
class _FlyingCard extends StatelessWidget {
  const _FlyingCard({
    super.key,
    required this.memory,
    required this.t,
    required this.from,
    required this.to,
    required this.screen,
    required this.ambient,
  });

  final Memory memory;
  final double t;
  final Offset from;
  final Offset to;
  final Size screen;
  final double ambient;

  @override
  Widget build(BuildContext context) {
    final cardWidth = math.min(screen.width * .78, 340.0);
    final cardHeight = cardWidth * 1.28;
    final center = Offset(screen.width / 2, screen.height * .47);

    // Tramo 1: sale del cofre. La posición frena suave (sin pasarse, para no
    // tapar a Saurio) y el tamaño hace un pequeño rebote al final.
    final out = const Interval(0, .22).transform(t);
    final moveEase = Curves.easeOutCubic.transform(out);
    final outEase = Curves.easeOutBack.transform(out);
    // Tramo 3: se encoge y vuela a la punta del árbol.
    final away = Curves.easeInCubic.transform(
      const Interval(.80, 1).transform(t),
    );
    // Tramo 2: zoom lento sobre la foto durante todo el recorrido.
    final kenBurns = Curves.easeInOut.transform(
      const Interval(.10, .86).transform(t),
    );

    final arc = math.sin(out * math.pi) * -24;
    final outPos =
        Offset.lerp(from, center, moveEase)! + Offset(arc * 1.2, arc);
    final float = math.sin(ambient * math.pi * 2) * 5 * (1 - away);
    final pos = Offset.lerp(outPos, to, away)! + Offset(0, float);

    final scale = (.12 + .88 * outEase) * (1 - away * .94);
    final tilt = (1 - outEase) * -.5 + math.sin(ambient * math.pi * 2) * .015;
    final roundness = away; // de tarjeta a esfera
    final color = typeColor(memory.type);

    return Positioned(
      left: pos.dx - cardWidth / 2,
      top: pos.dy - cardHeight / 2,
      width: cardWidth,
      height: cardHeight,
      child: IgnorePointer(
        child: Opacity(
          opacity: (out * 3).clamp(0, 1).toDouble(),
          child: Transform.rotate(
            angle: tilt,
            child: Transform.scale(
              scale: scale,
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  12 * (1 - roundness),
                  12 * (1 - roundness),
                  12 * (1 - roundness),
                  10 * (1 - roundness),
                ),
                decoration: BoxDecoration(
                  color: Color.lerp(const Color(0xFFFFFBF2), color, roundness),
                  borderRadius: BorderRadius.circular(
                    6 + roundness * cardWidth / 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: .55),
                      blurRadius: 40,
                      spreadRadius: 4,
                    ),
                    const BoxShadow(
                      color: Color(0x88000000),
                      blurRadius: 18,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Opacity(
                  opacity: (1 - roundness * 1.6).clamp(0, 1).toDouble(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: _CardPicture(
                            memory: memory,
                            kenBurns: kenBurns,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        memory.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF2B2416),
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _caption(memory),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF7D6A45),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _caption(Memory memory) {
    final emoji = emotionEmoji(memory.emotion);
    final date =
        'Guardado el ${memory.date.day} de '
        '${_months[memory.date.month - 1]}';
    return emoji.isEmpty ? date : '$emoji ${memory.emotion} · $date';
  }

  static const _months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
}

/// La foto con efecto Ken Burns; si no hay foto, el color e ícono del tipo.
class _CardPicture extends StatelessWidget {
  const _CardPicture({required this.memory, required this.kenBurns});

  final Memory memory;
  final double kenBurns;

  @override
  Widget build(BuildContext context) {
    final file = _photoFile(memory);
    if (file == null) {
      return _IconPicture(memory: memory);
    }
    // Cada foto recorre una dirección distinta, derivada de su id.
    final seed = memory.id.hashCode;
    final dir = (seed % 4);
    final start = Alignment(dir.isEven ? -.35 : .35, dir < 2 ? -.25 : .25);
    final end = Alignment(-start.x, -start.y);
    return Transform.scale(
      scale: 1.0 + kenBurns * .16,
      alignment: Alignment.lerp(start, end, kenBurns)!,
      child: Image(
        image: ResizeImage(FileImage(file), width: 1000),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) =>
            _IconPicture(memory: memory),
      ),
    );
  }
}

class _IconPicture extends StatelessWidget {
  const _IconPicture({required this.memory});

  final Memory memory;

  @override
  Widget build(BuildContext context) {
    final color = typeColor(memory.type);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, const Color(0xFF101522), .55)!],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(typeIcon(memory.type), size: 64, color: Colors.white),
            const SizedBox(height: 14),
            Text(
              memory.description,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

File? _photoFile(Memory memory) {
  final path = memory.photoPath;
  if (path == null || path.isEmpty) {
    return null;
  }
  final file = File(path);
  return file.existsSync() ? file : null;
}

/// Luz dorada que sale del cofre, con un leve latido.
class _ChestGlowPainter extends CustomPainter {
  _ChestGlowPainter({
    required this.center,
    required this.intensity,
    required this.pulse,
  });

  final Offset center;
  final double intensity;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0) {
      return;
    }
    final beat = 1 + math.sin(pulse * math.pi * 2) * .06;
    final radius = size.width * .75 * beat;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFE6A3).withValues(alpha: .55 * intensity),
            const Color(0xFFFFC768).withValues(alpha: .18 * intensity),
            const Color(0x00FFC768),
          ],
          stops: const [0, .35, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    // Haz de luz hacia arriba.
    final beam = Path()
      ..moveTo(center.dx - 26, center.dy)
      ..lineTo(center.dx + 26, center.dy)
      ..lineTo(center.dx + size.width * .32, 0)
      ..lineTo(center.dx - size.width * .32, 0)
      ..close();
    canvas.drawPath(
      beam,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            const Color(0xFFFFE6A3).withValues(alpha: .28 * intensity),
            const Color(0x00FFE6A3),
          ],
        ).createShader(Rect.fromLTRB(0, 0, size.width, center.dy)),
    );
  }

  @override
  bool shouldRepaint(covariant _ChestGlowPainter old) =>
      old.intensity != intensity || old.pulse != pulse || old.center != center;
}

/// Chispas con física simple: cada una nace en el cofre con una velocidad
/// hacia arriba y cae por gravedad: p = p0 + v·t + ½·g·t².
class _SparklePainter extends CustomPainter {
  _SparklePainter({
    required this.origin,
    required this.introSeconds,
    required this.cardSeconds,
    required this.seed,
    required this.accent,
  });

  final Offset origin;
  final double introSeconds;
  final double cardSeconds;
  final int seed;
  final Color accent;

  static const _gravity = 520.0;
  static const _life = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    _burst(canvas, introSeconds - .25, 0, 46, const Color(0xFFFFE08A));
    if (cardSeconds >= 0) {
      _burst(canvas, cardSeconds, seed * 97, 34, accent);
    }
  }

  void _burst(Canvas canvas, double t, int salt, int count, Color tint) {
    if (t < 0 || t > _life + .4) {
      return;
    }
    final random = math.Random(salt + 7);
    for (var i = 0; i < count; i++) {
      final angle = -math.pi / 2 + (random.nextDouble() - .5) * 1.9;
      final speed = 260 + random.nextDouble() * 420;
      final delay = random.nextDouble() * .25;
      final life = _life * (.6 + random.nextDouble() * .4);
      final radius = 1.4 + random.nextDouble() * 2.6;
      final white = random.nextBool();
      final local = t - delay;
      if (local < 0 || local > life) {
        continue;
      }
      final p =
          origin +
          Offset(
            math.cos(angle) * speed * local,
            math.sin(angle) * speed * local + .5 * _gravity * local * local,
          );
      final fade = 1 - local / life;
      final color = (white ? Colors.white : tint).withValues(alpha: fade);
      canvas.drawCircle(
        p,
        radius * 3,
        Paint()
          ..color = color.withValues(alpha: fade * .35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(p, radius, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklePainter old) =>
      old.introSeconds != introSeconds ||
      old.cardSeconds != cardSeconds ||
      old.seed != seed;
}
