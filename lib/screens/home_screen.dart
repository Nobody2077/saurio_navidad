import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/memory.dart';
import '../painters/ground_painter.dart';
import '../painters/night_sky.dart';
import '../painters/saurio_painter.dart';
import '../painters/snow_painter.dart';
import '../painters/tree_painter.dart';
import '../services/memory_store.dart';
import '../services/notification_service.dart';
import '../services/reveal_store.dart';
import '../services/sound_service.dart';
import '../services/visit_store.dart';
import '../utils/day_phase.dart';
import '../utils/memory_style.dart';
import '../widgets/add_memory_form.dart';
import '../widgets/capsule_chest_sheet.dart';
import '../widgets/chest_reveal_overlay.dart';
import '../widgets/daily_question.dart';
import '../widgets/december_calendar.dart';
import '../widgets/fireworks_overlay.dart';
import '../widgets/gift_chest.dart';
import '../widgets/home_header.dart';
import '../widgets/memory_detail.dart';
import '../widgets/memory_list.dart';
import '../widgets/notification_settings_sheet.dart';
import '../widgets/saurio_companion.dart';
import '../widgets/settings_sheet.dart';
import '../widgets/sound_settings_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final MemoryStore _store = MemoryStore();
  final VisitStore _visitStore = VisitStore();
  final RevealStore _revealStore = RevealStore();

  /// Recuerdos de diciembre que todavía no salieron del cofre. No se dibujan
  /// en el árbol hasta que su tarjeta llega volando.
  List<Memory> _pendingReveal = [];
  String _revealIntro = '';
  bool _showReveal = false;

  /// Ids que ya salieron del cofre este diciembre.
  Set<String> _revealedIds = {};

  /// Mensaje de la gran final del 31; si no es nulo, hay fuegos artificiales.
  String? _fireworksMessage;

  List<Memory> _memories = [];
  bool _loading = true;
  SaurioMood? _saurioMoodOverride;
  String? _saurioMessageOverride;
  String _baseMessage = '';
  Timer? _greetingTimer;
  Timer? _incentiveTimer;
  Memory? _newSphereMemory;
  int _reactionToken = 0;
  int _sphereFlightToken = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..repeat();
    _loadMemories();
  }

  @override
  void dispose() {
    _greetingTimer?.cancel();
    _incentiveTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  bool get _isDecember => DateTime.now().month == 12;

  List<Memory> get _visibleMemories {
    final now = DateTime.now();
    if (!_isDecember) {
      return _memories.where((memory) => !memory.isCapsule).toList();
    }
    return _memories
        .where((memory) => memory.date.day <= now.day && memory.isUnlocked)
        // Los guardados en diciembre esperan en el cofre hasta el 31, salvo
        // los que ya se vieron (guardados con la versión anterior).
        .where(
          (memory) =>
              !_savedInDecember(memory, now) ||
              now.day == 31 ||
              _revealedIds.contains(memory.id),
        )
        .where((memory) => !_pendingReveal.any((p) => p.id == memory.id))
        .toList();
  }

  static bool _savedInDecember(Memory memory, DateTime now) =>
      memory.date.year == now.year && memory.date.month == 12;

  /// Un recuerdo nuevo guardado en diciembre (antes del 31) entra al cofre en
  /// vez de colgarse: sale el 31 en la gran final.
  bool _goesToChest(Memory memory) {
    final now = DateTime.now();
    return _isDecember &&
        now.day < 31 &&
        !memory.isCapsule &&
        _savedInDecember(memory, now);
  }

  /// Recuerdos que «tocan» hasta hoy en diciembre (los del día N salen el N y
  /// se acumulan los días que no se abrió la app). Los guardados en
  /// diciembre tocan recién el 31, en la gran final.
  List<Memory> _decemberDue(List<Memory> memories, DateTime now) {
    return memories
        .where((memory) => memory.date.day <= now.day && memory.isUnlocked)
        .where((memory) => !_savedInDecember(memory, now) || now.day == 31)
        .toList();
  }

  List<Memory> get _capsules =>
      _memories.where((memory) => memory.isCapsule).toList();

  /// Recuerdos guardados este diciembre que esperan en el cofre al 31.
  int get _decemberWaiting {
    final now = DateTime.now();
    if (!_isDecember || now.day == 31) {
      return 0;
    }
    return _memories
        .where(
          (memory) =>
              !memory.isCapsule &&
              _savedInDecember(memory, now) &&
              !_revealedIds.contains(memory.id),
        )
        .length;
  }

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final phase = dayPhaseForHour(hour);
    final visibleMemories = _visibleMemories;
    final saurioMood = _saurioMoodOverride ?? SaurioMood.cozy;
    final saurioMessage = _saurioMessageOverride ?? _baseMessage;

    return Stack(
      children: [
        _buildScaffold(
          phase: phase,
          visibleMemories: visibleMemories,
          saurioMood: saurioMood,
          saurioMessage: saurioMessage,
        ),
        if (_showReveal)
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: ChestRevealOverlay(
                memories: _pendingReveal,
                intro: _revealIntro,
                onRevealed: _onMemoryRevealed,
                onFinished: _onRevealFinished,
              ),
            ),
          ),
        if (_fireworksMessage != null)
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: FireworksOverlay(
                message: _fireworksMessage!,
                onDone: () {
                  if (mounted) {
                    setState(() => _fireworksMessage = null);
                  }
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildScaffold({
    required DayPhase phase,
    required List<Memory> visibleMemories,
    required SaurioMood saurioMood,
    required String saurioMessage,
  }) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: phase.skyColors,
              ),
            ),
            child: SafeArea(
              child: Stack(
                children: [
                  if (phase == DayPhase.night)
                    const Positioned.fill(child: NightSky()),
                  Positioned.fill(
                    child: SnowField(progress: _controller.value, phase: phase),
                  ),
                  if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else
                    CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 96),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate([
                              HomeHeader(
                                isDecember: _isDecember,
                                memories: _memories.length,
                                phase: phase,
                                onSettings: _openSettings,
                              ),
                              const SizedBox(height: 18),
                              SizedBox(
                                height: 560,
                                child: Stack(
                                  alignment: Alignment.bottomCenter,
                                  clipBehavior: Clip.none,
                                  children: [
                                    // Snowy ground behind everything.
                                    // Bleeds -18 each side to cancel the sliver
                                    // padding and reach the screen edges.
                                    Positioned(
                                      left: -18,
                                      right: -18,
                                      bottom: 0,
                                      height: 150,
                                      child: SnowGround(phase: phase),
                                    ),
                                    // Tree rendered first so Saurio appears in front
                                    Positioned(
                                      bottom: 72,
                                      // Tocar una esfera abre ese recuerdo;
                                      // tocar el resto del árbol, la lista.
                                      // Corrido a la derecha para que Saurio
                                      // tape menos esferas.
                                      child: Transform.translate(
                                        offset: const Offset(24, 0),
                                        child: ChristmasTreeView(
                                          progress: _controller.value,
                                          memories: visibleMemories,
                                          lit: _isDecember,
                                          onMemoryTap: _openMemory,
                                          onTreeTap: () =>
                                              _showMemorySheet(visibleMemories),
                                        ),
                                      ),
                                    ),
                                    if (_newSphereMemory != null)
                                      Positioned.fill(
                                        child: IgnorePointer(
                                          child: _NewSphereFlight(
                                            key: ValueKey(_sphereFlightToken),
                                            memory: _newSphereMemory!,
                                            toChest: _goesToChest(
                                              _newSphereMemory!,
                                            ),
                                          ),
                                        ),
                                      ),
                                    // Saurio at bottom-left, in front of tree
                                    Positioned(
                                      bottom: 90,
                                      left: 2,
                                      child: SaurioCompanion(
                                        mood: saurioMood,
                                        message: saurioMessage,
                                        phase: phase,
                                        onTap: _onSaurioTap,
                                      ),
                                    ),
                                    Positioned(
                                      bottom: 0,
                                      child: GiftChest(
                                        capsules:
                                            _capsules.length + _decemberWaiting,
                                        onTap: _showCapsuleChest,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),
                              DailyQuestion(onAdd: _openAddMemory),
                              const SizedBox(height: 14),
                              DecemberCalendar(
                                isDecember: _isDecember,
                                memories: _memories,
                                revealedCount: visibleMemories
                                    .where((memory) => !memory.isCapsule)
                                    .length,
                              ),
                              const SizedBox(height: 14),
                              MemoryList(
                                memories: visibleMemories,
                                onTap: _openMemory,
                              ),
                            ]),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
      // Durante la ceremonia del cofre no se muestra el botón.
      floatingActionButton: _showReveal
          ? null
          // Botón redondo: el extendido («+ Recuerdo») tapaba el cofre.
          : FloatingActionButton(
              onPressed: _openAddMemory,
              tooltip: 'Agregar recuerdo',
              backgroundColor: const Color(0xFFE0C073),
              foregroundColor: const Color(0xFF17130A),
              shape: const CircleBorder(),
              child: const Icon(Icons.add, size: 30),
            ),
    );
  }

  Future<void> _loadMemories() async {
    final memories = await _store.load();
    final previousVisit = await _visitStore.recordVisitAndGetPrevious();

    final now = DateTime.now();
    var pending = <Memory>[];
    var revealed = <String>{};
    if (now.month == 12) {
      revealed = await _revealStore.load(now.year);
      pending =
          _decemberDue(
              memories,
              now,
            ).where((memory) => !revealed.contains(memory.id)).toList()
            ..sort((a, b) {
              final byDay = a.date.day.compareTo(b.date.day);
              return byDay != 0 ? byDay : a.date.compareTo(b.date);
            });
    }

    if (!mounted) {
      return;
    }
    setState(() {
      _memories = memories;
      _loading = false;
      _revealedIds = revealed;
      _pendingReveal = pending;
      _showReveal = pending.isNotEmpty;
      _revealIntro = _revealIntroFor(pending, previousVisit, now);
    });
    // Avisos de diciembre: se recalculan en cada apertura.
    NotificationService.instance.syncDecember(memories);
    if (pending.isEmpty) {
      _startSaurioSequence(previousVisit);
      if (_isDecember) {
        NotificationService.instance.askDecemberPermissionOnce();
      }
      _maybeGrandFinale();
    } else if (_isFirstDecemberVisit(previousVisit, now)) {
      SoundService.instance.play(Sfx.diciembreInicio);
    }
  }

  bool _isFirstDecemberVisit(DateTime? previousVisit, DateTime now) {
    return previousVisit == null ||
        previousVisit.isBefore(DateTime(now.year, 12, 1));
  }

  String _revealIntroFor(
    List<Memory> pending,
    DateTime? previousVisit,
    DateTime now,
  ) {
    if (pending.isEmpty) {
      return '';
    }
    final days = pending.map((memory) => memory.date.day).toSet();
    final count = pending.length;
    final plural = count == 1 ? 'recuerdo' : 'recuerdos';
    if (now.day == 31) {
      return '¡Gran final! 🎆 Hoy salen del cofre los recuerdos que guardaste '
          'en diciembre y los del día 31: $count $plural.';
    }
    if (_isFirstDecemberVisit(previousVisit, now) && now.day == 1) {
      return '¡Llegó diciembre! Cada día el cofre deja salir los recuerdos '
          'guardados en ese número. Hoy, día 1, salen $count $plural.';
    }
    if (days.length > 1) {
      return '¡Mientras no estabas, el cofre guardó sorpresas para ti! '
          'Salen $count $plural.';
    }
    return '¡Día ${now.day}! Hoy el cofre deja salir $count $plural.';
  }

  void _onMemoryRevealed(Memory memory) {
    if (!mounted) {
      return;
    }
    setState(() {
      _pendingReveal = _pendingReveal
          .where((pending) => pending.id != memory.id)
          .toList();
      _revealedIds = {..._revealedIds, memory.id};
    });
    _revealStore.add(DateTime.now().year, [memory.id]);
  }

  /// El 31 de diciembre, una sola vez: fuegos artificiales y el resumen del año.
  Future<void> _maybeGrandFinale() async {
    final now = DateTime.now();
    if (now.month != 12 || now.day != 31) {
      return;
    }
    if (await _revealStore.grandFinaleShown(now.year)) {
      return;
    }
    await _revealStore.markGrandFinale(now.year);
    final total = _memories
        .where((memory) => !memory.isCapsule && memory.date.year == now.year)
        .length;
    if (!mounted) {
      return;
    }
    setState(() {
      _fireworksMessage = total == 1
          ? '¡Gran final! 🎆\nEste año colgaste 1 recuerdo en el árbol.'
          : '¡Gran final! 🎆\nEste año colgaste $total recuerdos en el árbol. '
                'Gracias por cada uno.';
    });
  }

  void _onRevealFinished() {
    if (!mounted) {
      return;
    }
    setState(() {
      _showReveal = false;
      _pendingReveal = [];
      _baseMessage =
          '¡Listo! Ya están colgados en el árbol. Tócalo para verlos.';
    });
    // Después de la ceremonia, el momento natural para pedir el permiso.
    NotificationService.instance.askDecemberPermissionOnce();
    _maybeGrandFinale();
    _incentiveTimer = Timer(const Duration(seconds: 10), () {
      if (mounted) {
        setState(() => _baseMessage = '');
      }
    });
  }

  /// Secuencia de la burbuja de Saurio al entrar:
  /// saludo (o bienvenida tras varios días) → incentivo → desaparece.
  void _startSaurioSequence(DateTime? previousVisit) {
    setState(() => _baseMessage = _greetingMessage(previousVisit));

    _greetingTimer = Timer(const Duration(seconds: 12), () {
      if (!mounted) {
        return;
      }
      setState(() => _baseMessage = _incentiveMessage());

      _incentiveTimer = Timer(const Duration(seconds: 12), () {
        if (!mounted) {
          return;
        }
        setState(() => _baseMessage = '');
      });
    });
  }

  String _greetingMessage(DateTime? previousVisit) {
    if (previousVisit != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final prev = DateTime(
        previousVisit.year,
        previousVisit.month,
        previousVisit.day,
      );
      final days = today.difference(prev).inDays;
      if (days >= 3) {
        return 'Wow, ¡cuánto tiempo! La última vez que nos vimos fue hace '
            '$days días. Te extrañé.';
      }
    }
    final now = DateTime.now();
    final todayHasMemories = _memories.any(
      (memory) => memory.date.day == now.day && !memory.isCapsule,
    );
    if (now.month == 12 && now.day < 31 && !todayHasMemories) {
      return 'Hoy el cofre no tenía recuerdos del día ${now.day}, '
          'pero mañana puede traer una sorpresa. 🎁';
    }
    return _ambientSaurioMessage(now.hour);
  }

  String _incentiveMessage() {
    if (_memories.isEmpty) {
      return 'El árbol está esperando su primer recuerdo. ¿Colgamos uno?';
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final latest = _memories
        .map((memory) => memory.date)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final days = today
        .difference(DateTime(latest.year, latest.month, latest.day))
        .inDays;

    if (days <= 1) {
      return '¡Qué lindo el recuerdo que agregaste! ¿Sumamos otro al árbol?';
    }
    if (days >= 7) {
      return 'Tu último recuerdo fue hace $days días. ¿Colgamos uno nuevo hoy?';
    }
    return '¿Quieres colgar otro recuerdo en el árbol?';
  }

  void _onSaurioTap() {
    HapticFeedback.selectionClick();
    SoundService.instance.play(Sfx.saurioTocar);
    _setSaurioReaction(
      mood: SaurioMood.excited,
      message: '¡Rawr! Eso hizo cosquillas.',
    );
  }

  void _openMemory(Memory memory) {
    SoundService.instance.play(Sfx.forMemory(memory.type));
    _reactForMemory(memory);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF171B24),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) =>
          MemoryDetail(memory: memory, onDelete: _deleteMemory),
    );
  }

  void _showMemorySheet(List<Memory> memories) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF171B24),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: .72,
          minChildSize: .35,
          maxChildSize: .9,
          builder: (context, scrollController) {
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                MemoryList(
                  memories: memories,
                  onTap: _openMemory,
                  compact: false,
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _openSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF171B24),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SettingsSheet(
        onOpenNotifications: () {
          Navigator.pop(sheetContext);
          _openNotificationSettings();
        },
        onOpenSounds: () {
          Navigator.pop(sheetContext);
          _openSoundSettings();
        },
      ),
    );
  }

  void _openSoundSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF171B24),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => const SoundSettingsSheet(),
    );
  }

  void _openNotificationSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF171B24),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => const NotificationSettingsSheet(),
    );
  }

  void _showCapsuleChest() {
    SoundService.instance.play(Sfx.cofreAbrir);
    _setSaurioReaction(
      mood: SaurioMood.surprise,
      message:
          'El cofre guarda cosas con paciencia. Abrirlo siempre debe sentirse especial.',
    );
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF171B24),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: .68,
          minChildSize: .35,
          maxChildSize: .9,
          builder: (context, _) {
            return CapsuleChestSheet(
              memories: _capsules,
              decemberWaiting: _decemberWaiting,
              onTap: _openMemory,
            );
          },
        );
      },
    );
  }

  Future<void> _deleteMemory(Memory memory) async {
    final updated = _memories
        .where((storedMemory) => storedMemory.id != memory.id)
        .toList();

    HapticFeedback.mediumImpact();
    SoundService.instance.play(Sfx.borrar);
    setState(() => _memories = updated);
    await _store.save(updated);
    await _deleteMemoryFile(memory.photoPath);
    await _deleteMemoryFile(memory.audioPath);

    _setSaurioReaction(
      mood: SaurioMood.cozy,
      message: 'Listo, esa esfera ya no está en el árbol.',
    );

    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Esfera borrada.')));
  }

  Future<void> _deleteMemoryFile(String? path) async {
    if (path == null || path.isEmpty) {
      return;
    }
    final file = File(path);
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on FileSystemException {
      // The memory is already removed from the app even if the old media file
      // cannot be deleted from disk.
    }
  }

  void _openAddMemory() {
    _setSaurioReaction(
      mood: SaurioMood.excited,
      message:
          'Vamos a colgar una esfera nueva. Puede ser pequeña y aun así valer mucho.',
    );
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF171B24),
      showDragHandle: true,
      builder: (context) {
        return AddMemoryForm(
          onTypeChanged: _reactForSelectedType,
          onRecordingChanged: (recording) {
            _setSaurioReaction(
              mood: recording ? SaurioMood.recording : SaurioMood.excited,
              message: recording
                  ? 'Estoy escuchando suavecito. Graba con calma.'
                  : 'Audio guardado. Esa esfera ya tiene voz.',
            );
          },
          onSave: (memory) async {
            final updated = [memory, ..._memories];
            final toChest = _goesToChest(memory);
            HapticFeedback.lightImpact();
            SoundService.instance.play(
              toChest ? Sfx.cofreAbrir : Sfx.esferaGuardar,
            );
            setState(() {
              _memories = updated;
              _newSphereMemory = memory;
              _sphereFlightToken++;
            });
            await _store.save(updated);
            if (toChest) {
              _setSaurioReaction(
                mood: SaurioMood.surprise,
                message:
                    '¡Guardado en el cofre! 🎁 Los recuerdos de diciembre '
                    'salen el 31, en la gran final.',
              );
            } else {
              if (_isDecember) {
                // Ya se vio entrar al árbol: no debe salir otra vez del cofre.
                await _revealStore.add(DateTime.now().year, [memory.id]);
                _revealedIds = {..._revealedIds, memory.id};
              }
              _reactForMemory(memory, saved: true);
            }
            Future.delayed(Duration(milliseconds: toChest ? 1400 : 950), () {
              if (!mounted) {
                return;
              }
              setState(() => _newSphereMemory = null);
            });
            if (mounted) {
              Navigator.pop(context);
            }
          },
        );
      },
    );
  }

  String _ambientSaurioMessage(int hour) {
    if (hour >= 5 && hour < 11) {
      return 'Buenos días. El árbol ya está despierto y yo también.';
    }
    if (hour >= 11 && hour < 18) {
      return '¡Qué bueno verte por aquí! Hoy el árbol está tranquilo y brillante.';
    }
    return 'Llegaste en modo noche. Las luces se ven mejor así.';
  }

  void _reactForMemory(Memory memory, {bool saved = false}) {
    final prefix = saved
        ? 'Listo, esfera guardada.'
        : 'Esta esfera tiene algo especial.';
    switch (memory.type) {
      case MemoryType.photo:
        _setSaurioReaction(
          mood: SaurioMood.photo,
          message: '$prefix Me quedo quietito para la foto.',
        );
        break;
      case MemoryType.audio:
        _setSaurioReaction(
          mood: SaurioMood.recording,
          message: '$prefix Las voces hacen que el árbol suene vivo.',
        );
        break;
      case MemoryType.heart:
        _setSaurioReaction(
          mood: SaurioMood.surprise,
          message: '$prefix Esta tiene brillo de secreto.',
        );
        break;
      case MemoryType.place:
        _setSaurioReaction(
          mood: SaurioMood.excited,
          message: '$prefix Un lugar también puede ser una casa pequeña.',
        );
        break;
      case MemoryType.goal:
        _setSaurioReaction(
          mood: SaurioMood.excited,
          message: '$prefix Las metas quedan lindas cerca de la estrella.',
        );
        break;
      case MemoryType.note:
        _setSaurioReaction(
          mood: SaurioMood.excited,
          message: '$prefix Una nota suave para el árbol.',
        );
        break;
    }
  }

  void _reactForSelectedType(MemoryType type) {
    switch (type) {
      case MemoryType.photo:
        _setSaurioReaction(
          mood: SaurioMood.photo,
          message: 'Foto elegida. Yo pongo mi mejor cara de dino.',
        );
        break;
      case MemoryType.audio:
        _setSaurioReaction(
          mood: SaurioMood.recording,
          message: 'Audio elegido. Puedo quedarme quietito mientras grabas.',
        );
        break;
      case MemoryType.heart:
        _setSaurioReaction(
          mood: SaurioMood.surprise,
          message: 'Los momentos de corazón van con brillo extra.',
        );
        break;
      case MemoryType.place:
        _setSaurioReaction(
          mood: SaurioMood.excited,
          message: 'Un lugar puede vivir dentro del árbol también.',
        );
        break;
      case MemoryType.goal:
        _setSaurioReaction(
          mood: SaurioMood.excited,
          message: 'Una meta cerca de la estrella. Tiene sentido.',
        );
        break;
      case MemoryType.note:
        _setSaurioReaction(
          mood: SaurioMood.cozy,
          message: 'Nota elegida. A veces una frase alcanza.',
        );
        break;
    }
  }

  void _setSaurioReaction({required SaurioMood mood, required String message}) {
    final token = ++_reactionToken;
    setState(() {
      _saurioMoodOverride = mood;
      _saurioMessageOverride = message;
    });
    Future.delayed(const Duration(seconds: 4), () {
      if (!mounted || token != _reactionToken) {
        return;
      }
      setState(() {
        _saurioMoodOverride = null;
        _saurioMessageOverride = null;
      });
    });
  }
}

class _NewSphereFlight extends StatelessWidget {
  const _NewSphereFlight({
    super.key,
    required this.memory,
    this.toChest = false,
  });

  final Memory memory;

  /// En diciembre la esfera no va al árbol: cae dentro del cofre y espera
  /// al 31.
  final bool toChest;

  @override
  Widget build(BuildContext context) {
    final half = MediaQuery.sizeOf(context).width / 2 - 14;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: toChest ? 1300 : 850),
      curve: toChest ? Curves.easeInOutCubic : Curves.easeOutCubic,
      builder: (context, value, child) {
        final double bottom;
        final double left;
        final double scale;
        final double opacity;
        if (toChest) {
          // Aparece sobre el árbol, hace un arco y entra al cofre.
          bottom = 300 - value * 270 + math.sin(value * math.pi) * 60;
          left = half + 40 * (1 - value);
          scale = 1.3 - value * .9;
          opacity = value > .85 ? (1 - value) / .15 : 1;
        } else {
          bottom = 34 + value * 258;
          left = half + (value - .5) * 82;
          scale = 1 + value * .28;
          opacity = 1 - value * .15;
        }
        return Stack(
          children: [
            Positioned(
              bottom: bottom,
              left: left,
              child: Opacity(
                opacity: opacity.clamp(0, 1),
                child: Transform.scale(scale: scale, child: child),
              ),
            ),
          ],
        );
      },
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: typeColor(memory.type),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: typeColor(memory.type).withValues(alpha: .65),
              blurRadius: 18,
              spreadRadius: 3,
            ),
          ],
        ),
        child: Icon(typeIcon(memory.type), color: Colors.white, size: 16),
      ),
    );
  }
}
