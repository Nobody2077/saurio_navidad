import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/memory.dart';
import '../utils/memory_style.dart';

/// Árbol con las esferas de recuerdos. Las esferas de foto muestran la foto en
/// miniatura; tocar una esfera abre ese recuerdo y tocar el resto del árbol
/// abre la lista.
class ChristmasTreeView extends StatefulWidget {
  const ChristmasTreeView({
    super.key,
    required this.progress,
    required this.memories,
    required this.lit,
    this.onMemoryTap,
    this.onTreeTap,
  });

  static const size = Size(330, 420);

  final double progress;
  final List<Memory> memories;
  final bool lit;
  final ValueChanged<Memory>? onMemoryTap;
  final VoidCallback? onTreeTap;

  @override
  State<ChristmasTreeView> createState() => _ChristmasTreeViewState();
}

class _ChristmasTreeViewState extends State<ChristmasTreeView> {
  /// Miniaturas ya decodificadas, por id de recuerdo.
  final Map<String, ui.Image> _thumbs = {};
  final Set<String> _loading = {};

  @override
  void initState() {
    super.initState();
    _loadThumbs();
  }

  @override
  void didUpdateWidget(covariant ChristmasTreeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.memories, widget.memories)) {
      _loadThumbs();
    }
  }

  @override
  void dispose() {
    for (final image in _thumbs.values) {
      image.dispose();
    }
    super.dispose();
  }

  /// Decodifica cada foto en miniatura (120 px de ancho). Así cada esfera
  /// ocupa unos 60–80 KB de memoria en vez de los ~8 MB de la foto completa.
  Future<void> _loadThumbs() async {
    for (final memory in widget.memories) {
      final path = memory.photoPath;
      if (path == null ||
          path.isEmpty ||
          _thumbs.containsKey(memory.id) ||
          _loading.contains(memory.id)) {
        continue;
      }
      _loading.add(memory.id);
      try {
        final file = File(path);
        if (!await file.exists()) {
          continue;
        }
        final bytes = await file.readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 120);
        final frame = await codec.getNextFrame();
        if (!mounted) {
          frame.image.dispose();
          return;
        }
        setState(() => _thumbs[memory.id] = frame.image);
      } catch (_) {
        // Si una foto no se puede leer, la esfera se dibuja con su color.
      } finally {
        _loading.remove(memory.id);
      }
    }
  }

  void _handleTap(TapUpDetails details) {
    final layout = layoutOrnaments(ChristmasTreeView.size, widget.memories);
    Memory? hit;
    var best = double.infinity;
    for (final ornament in layout) {
      final distance = (ornament.center - details.localPosition).distance;
      // Margen extra para que sea fácil acertar con el dedo.
      if (distance <= ornament.radius + 10 && distance < best) {
        best = distance;
        hit = ornament.memory;
      }
    }
    if (hit != null) {
      widget.onMemoryTap?.call(hit);
    } else {
      widget.onTreeTap?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapUp: _handleTap,
      child: CustomPaint(
        size: ChristmasTreeView.size,
        painter: ChristmasTreePainter(
          progress: widget.progress,
          memories: widget.memories,
          lit: widget.lit,
          thumbs: Map.of(_thumbs),
        ),
      ),
    );
  }
}

/// Dónde cuelga cada esfera. La usan el pintor y el toque, así coinciden.
class OrnamentPlacement {
  const OrnamentPlacement(this.memory, this.center, this.radius, this.index);

  final Memory memory;
  final Offset center;
  final double radius;
  final int index;
}

// Silueta del árbol (fracciones del alto): punta y base de las ramas.
const _apexY = .10;
const _baseY = .80;
const _baseHalfWidth = .45; // fracción del ancho

double _halfWidthAt(Size size, double y) {
  final t = ((y - _apexY) / (_baseY - _apexY)).clamp(0.0, 1.0);
  return size.width * _baseHalfWidth * t;
}

/// Lugares repartidos por todo el árbol. Cada fila lleva tantas esferas como
/// quepan con `spacing` px entre centros, así nunca se pisan.
List<Offset> _slots(Size size, double spacing) {
  final slots = <Offset>[];
  final rowStep = spacing * .84 / size.height;
  var row = 0;
  for (var yFrac = .26; yFrac <= .73; yFrac += rowStep, row++) {
    final half = _halfWidthAt(size, yFrac) * .82;
    final count = (half * 2 / spacing).floor() + 1;
    final width = (count - 1) * spacing;
    // Filas alternas corridas medio lugar, como ladrillos.
    final shift = row.isOdd && count > 1 ? spacing * .25 : 0.0;
    for (var c = 0; c < count; c++) {
      final x = size.width / 2 - width / 2 + c * spacing + shift;
      slots.add(Offset(x, size.height * yFrac));
    }
  }
  return slots;
}

/// Hash FNV-1a: igual en cada ejecución (String.hashCode no lo garantiza).
int _stableHash(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

/// Asigna a cada recuerdo un lugar estable según su id: al salir uno nuevo
/// del cofre, los demás no cambian de sitio.
List<OrnamentPlacement> layoutOrnaments(Size size, List<Memory> memories) {
  // Con pocos recuerdos, esferas grandes; si no caben, modo denso.
  final roomy = _slots(size, 46);
  final dense = memories.length > roomy.length;
  final slots = dense ? _slots(size, 30) : roomy;
  // Abajo a la izquierda está Saurio: esos lugares se usan al final.
  bool behindSaurio(Offset p) =>
      p.dx < size.width * .38 && p.dy > size.height * .48;
  final front = [
    for (var i = 0; i < slots.length; i++)
      if (!behindSaurio(slots[i])) i,
  ];
  final back = [
    for (var i = 0; i < slots.length; i++)
      if (behindSaurio(slots[i])) i,
  ];

  final sorted = [...memories]..sort((a, b) => a.id.compareTo(b.id));
  final taken = <int>{};
  final result = <OrnamentPlacement>[];
  for (final memory in sorted) {
    if (taken.length >= slots.length) {
      break;
    }
    final group = front.every(taken.contains) ? back : front;
    var pick = _stableHash(memory.id) % group.length;
    while (taken.contains(group[pick])) {
      pick = (pick + 1) % group.length;
    }
    final slot = group[pick];
    taken.add(slot);
    final radius = dense
        ? (memory.hasPhoto ? 13.0 : 10.0)
        : (memory.hasPhoto ? 20.0 : 14.0);
    result.add(OrnamentPlacement(memory, slots[slot], radius, slot));
  }
  return result;
}

class ChristmasTreePainter extends CustomPainter {
  ChristmasTreePainter({
    required this.progress,
    required this.memories,
    required this.lit,
    required this.thumbs,
  });

  final double progress;
  final List<Memory> memories;
  final bool lit;
  final Map<String, ui.Image> thumbs;

  double get _phase => progress * math.pi * 2;

  @override
  void paint(Canvas canvas, Size size) {
    _drawShadow(canvas, size);
    _drawTrunk(canvas, size);
    _drawBranches(canvas, size);
    _drawGarland(canvas, size);
    _drawOrnaments(canvas, size);
    _drawStar(canvas, Offset(size.width / 2, size.height * .085));
  }

  void _drawShadow(Canvas canvas, Size size) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * .9),
        width: size.width * .78,
        height: 34,
      ),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
  }

  void _drawTrunk(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      size.width * .44,
      size.height * .76,
      size.width * .12,
      size.height * .14,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(6)),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF8A5737), Color(0xFF5E3822)],
        ).createShader(rect),
    );
  }

  /// Cinco capas de ramas, cada una con su borde nevado abajo.
  void _drawBranches(Canvas canvas, Size size) {
    for (var i = 0; i < 5; i++) {
      final top = size.height * (_apexY + i * .115);
      final width = size.width * (.36 + i * .135);
      final height = size.height * .235;
      final cx = size.width / 2;
      final left = Offset(cx - width / 2, top + height);
      final right = Offset(cx + width / 2, top + height);
      final path = Path()
        ..moveTo(cx, top)
        ..quadraticBezierTo(
          cx - width * .42,
          top + height * .45,
          left.dx,
          left.dy,
        )
        ..quadraticBezierTo(cx, top + height * .82, right.dx, right.dy)
        ..quadraticBezierTo(cx + width * .42, top + height * .45, cx, top)
        ..close();

      final bounds = path.getBounds();
      canvas.drawPath(
        path.shift(const Offset(8, 7)),
        Paint()..color = const Color(0x26000000),
      );
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(
                const Color(0xFF15463A),
                const Color(0xFF2E8C61),
                lit ? .85 : .4,
              )!,
              Color.lerp(
                const Color(0xFF071B18),
                const Color(0xFF0F3E2D),
                lit ? .75 : .25,
              )!,
            ],
          ).createShader(bounds),
      );

      // Nieve sobre el borde inferior de la capa.
      final snow = Path()
        ..moveTo(left.dx + 6, left.dy - 2)
        ..quadraticBezierTo(cx, top + height * .80, right.dx - 6, right.dy - 2);
      canvas.drawPath(
        snow,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4
          ..color = const Color(0xFFEFF6FF).withValues(alpha: .55),
      );
    }
  }

  /// Guirnalda en espiral con bombillas que titilan a destiempo.
  void _drawGarland(Canvas canvas, Size size) {
    const turns = 3.2;
    const steps = 140;
    final cx = size.width / 2;
    final wire = Path();
    final bulbs = <Offset>[];
    for (var s = 0; s <= steps; s++) {
      final t = s / steps;
      final yFrac = .17 + t * .6;
      final y = size.height * yFrac;
      final half = _halfWidthAt(size, yFrac) * .9;
      final angle = t * turns * math.pi * 2;
      // Solo la mitad de la vuelta que da «al frente» lleva bombillas.
      final x = cx + math.sin(angle) * half;
      final sag = math.cos(angle) * 6;
      final point = Offset(x, y + sag);
      if (s == 0) {
        wire.moveTo(point.dx, point.dy);
      } else {
        wire.lineTo(point.dx, point.dy);
      }
      if (s % 5 == 0 && math.cos(angle) > -.2) {
        bulbs.add(point);
      }
    }
    canvas.drawPath(
      wire,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF0B1F18).withValues(alpha: .8),
    );

    const colors = [
      Color(0xFFFFD86B),
      Color(0xFFFF7A70),
      Color(0xFF7BE0B0),
      Color(0xFF8FB7FF),
      Color(0xFFF7A6FF),
    ];
    final glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    for (var k = 0; k < bulbs.length; k++) {
      final twinkle = .5 + .5 * math.sin(_phase * 3 + k * 1.7);
      final strength = lit ? .45 + .55 * twinkle : .18 + .12 * twinkle;
      final color = colors[k % colors.length];
      glow.color = color.withValues(alpha: strength * .9);
      canvas.drawCircle(bulbs[k], lit ? 7 : 4, glow);
      canvas.drawCircle(
        bulbs[k],
        2.6,
        Paint()..color = color.withValues(alpha: .35 + strength * .65),
      );
    }
  }

  void _drawOrnaments(Canvas canvas, Size size) {
    for (final ornament in layoutOrnaments(size, memories)) {
      // Cada esfera se mece un poco, cada una a su ritmo.
      final sway = math.sin(_phase + ornament.index * 1.3) * .07;
      final hook = ornament.center.translate(0, -ornament.radius - 9);
      canvas.save();
      canvas.translate(hook.dx, hook.dy);
      canvas.rotate(sway);
      canvas.translate(-hook.dx, -hook.dy);
      _drawOrnament(canvas, ornament, hook);
      canvas.restore();
    }
  }

  void _drawOrnament(Canvas canvas, OrnamentPlacement o, Offset hook) {
    final c = o.center;
    final r = o.radius;
    final color = typeColor(o.memory.type);

    // Hilo y tapita dorada.
    canvas.drawLine(
      hook,
      c.translate(0, -r - 2),
      Paint()
        ..strokeWidth = 1
        ..color = const Color(0xCCE9D18A),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: c.translate(0, -r - 1),
          width: r * .55,
          height: 5,
        ),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFFE0C073),
    );

    // Sombra y halo del color del tipo.
    canvas.drawCircle(
      c.translate(1.5, 3),
      r,
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(
      c,
      r + 6,
      Paint()
        ..color = color.withValues(alpha: lit ? .32 : .16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );

    final circle = Rect.fromCircle(center: c, radius: r);
    final thumb = thumbs[o.memory.id];
    if (thumb != null) {
      // La foto recortada en círculo (centrada, como BoxFit.cover).
      canvas.save();
      canvas.clipPath(Path()..addOval(circle));
      final side = math.min(thumb.width, thumb.height).toDouble();
      final src = Rect.fromCenter(
        center: Offset(thumb.width / 2, thumb.height / 2),
        width: side,
        height: side,
      );
      canvas.drawImageRect(
        thumb,
        src,
        circle,
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
    } else {
      // Esfera de vidrio de color: más clara arriba a la izquierda.
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-.35, -.4),
            radius: 1.1,
            colors: [
              Color.lerp(color, Colors.white, .45)!,
              color,
              Color.lerp(color, Colors.black, .45)!,
            ],
            stops: const [0, .45, 1],
          ).createShader(circle),
      );
      _drawIcon(canvas, typeIcon(o.memory.type), c, r * .95);
    }

    // Reflejo de vidrio encima de todo y aro dorado.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.45, -.55),
          radius: .9,
          colors: [
            Colors.white.withValues(alpha: .55),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, .55],
        ).createShader(circle),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = thumb != null ? 2.2 : 1.2
        ..color = thumb != null
            ? const Color(0xFFE9D18A)
            : Colors.white.withValues(alpha: .35),
    );
  }

  void _drawIcon(Canvas canvas, IconData icon, Offset center, double size) {
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size,
          color: Colors.white.withValues(alpha: .92),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  /// Estrella con rayos que giran despacio y un brillo que late.
  void _drawStar(Canvas canvas, Offset center) {
    final beat = .5 + .5 * math.sin(_phase * 2);
    if (lit) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(_phase / 4);
      final ray = Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x99FFE9A8), Color(0x00FFE9A8)],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 52));
      for (var i = 0; i < 8; i++) {
        final angle = i * math.pi / 4;
        final length = i.isEven ? 52.0 : 36.0;
        final dir = Offset(math.cos(angle), math.sin(angle));
        final side = Offset(-dir.dy, dir.dx) * 3.2;
        canvas.drawPath(
          Path()
            ..moveTo(side.dx, side.dy)
            ..lineTo(dir.dx * length, dir.dy * length)
            ..lineTo(-side.dx, -side.dy)
            ..close(),
          ray,
        );
      }
      canvas.restore();
      canvas.drawCircle(
        center,
        22 + beat * 6,
        Paint()
          ..color = const Color(0xFFFFE08A).withValues(alpha: .25 + beat * .2)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
    }

    const outer = 24.0;
    const inner = 10.5;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final radius = i.isEven ? outer : inner;
      final angle = -math.pi / 2 + i * math.pi / 5;
      final point = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    final bounds = path.getBounds();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: lit
              ? const [Color(0xFFFFF4C2), Color(0xFFF2C14E)]
              : const [Color(0xFF9A8C5C), Color(0xFF6F6440)],
        ).createShader(bounds),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x66FFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant ChristmasTreePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.memories != memories ||
        oldDelegate.lit != lit ||
        oldDelegate.thumbs.length != thumbs.length;
  }
}
