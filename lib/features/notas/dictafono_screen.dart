import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import 'data/notes_repository.dart';
import 'notes_providers.dart';
import 'voice_service.dart';

/// Pantalla tipo dictáfono: habla → texto grande en vivo → guardar.
class DictafonoScreen extends ConsumerStatefulWidget {
  const DictafonoScreen({super.key, this.noteId});

  final int? noteId;

  @override
  ConsumerState<DictafonoScreen> createState() => _DictafonoScreenState();
}

class _DictafonoScreenState extends ConsumerState<DictafonoScreen>
    with TickerProviderStateMixin {
  late final VoiceService _voice;
  late final TextEditingController _body;
  late final ScrollController _scroll;
  late final AnimationController _pulse;
  late final AnimationController _wave;

  var _listening = false;
  var _busy = false;
  var _reviewing = false;
  double _level = 0;
  Duration _elapsed = Duration.zero;
  Timer? _ticker;
  DateTime? _startedAt;
  DateTime? _reminderAt;
  var _important = false;
  String? _error;
  var _loaded = false;

  @override
  void initState() {
    super.initState();
    _voice = ref.read(voiceServiceProvider);
    _body = TextEditingController();
    _scroll = ScrollController();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
    _body.addListener(_autoScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    final id = widget.noteId;
    if (id != null) {
      final notes = await ref.read(notesProvider.future);
      NoteView? found;
      for (final n in notes) {
        if (n.note.id == id) found = n;
      }
      if (found != null && mounted) {
        _body.text = found.note.body;
        _reminderAt = found.reminder?.start.toLocal();
        _important = found.reminder?.isImportant ?? false;
        _reviewing = true;
      }
    }
    if (!mounted) return;
    setState(() => _loaded = true);
    if (widget.noteId == null) {
      await _start();
    }
  }

  void _autoScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _voice.cancel();
    _body.removeListener(_autoScroll);
    _body.dispose();
    _scroll.dispose();
    _pulse.dispose();
    _wave.dispose();
    super.dispose();
  }

  void _startTicker() {
    _ticker?.cancel();
    _startedAt = DateTime.now().subtract(_elapsed);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _startedAt == null) return;
      setState(() => _elapsed = DateTime.now().difference(_startedAt!));
    });
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _listening = true;
      _reviewing = false;
    });
    HapticFeedback.mediumImpact();
    _pulse.repeat(reverse: true);
    _startTicker();

    await _voice.start(
      seed: _body.text,
      onText: (text) {
        if (!mounted) return;
        setState(() {
          _body.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        });
      },
      onLevel: (level) {
        if (!mounted) return;
        setState(() => _level = level);
      },
      onStatus: (_) {
        if (mounted) setState(() {});
      },
    );

    if (!mounted) return;
    if (!_voice.isAvailable || _voice.lastError != null) {
      _pulse.stop();
      _ticker?.cancel();
      setState(() {
        _listening = false;
        _error = _voice.lastError ?? 'No se pudo iniciar el micrófono';
      });
    }
  }

  Future<void> _stop({bool keepReview = true}) async {
    final text = await _voice.stop();
    _pulse.stop();
    _ticker?.cancel();
    HapticFeedback.selectionClick();
    if (!mounted) return;
    setState(() {
      _listening = false;
      _level = 0;
      _body.text = text;
      _reviewing = keepReview && text.trim().isNotEmpty;
    });
  }

  Future<void> _toggle() async {
    if (_busy) return;
    if (_listening) {
      await _stop();
    } else {
      await _start();
    }
  }

  Future<void> _pickReminder() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _reminderAt ?? now.add(const Duration(hours: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 2)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _reminderAt ?? now.add(const Duration(hours: 1)),
      ),
    );
    if (time == null || !mounted) return;
    setState(() {
      _reminderAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_listening) await _stop();
    final text = _body.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Dicta o escribe algo antes de guardar');
      return;
    }
    setState(() => _busy = true);
    try {
      final repo = ref.read(notesRepositoryProvider);
      final id = widget.noteId;
      if (id == null) {
        await repo.createNote(
          body: text,
          reminderAt: _reminderAt,
          importantReminder: _important,
        );
      } else {
        await repo.updateNote(id: id, body: text);
        if (_reminderAt != null) {
          await repo.attachReminder(
            noteId: id,
            reminderAt: _reminderAt!,
            important: _important,
          );
        } else {
          await repo.removeReminder(id);
        }
      }
      ref.invalidate(notesProvider);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nota guardada')),
      );
      context.pop();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo guardar la nota');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _timerLabel {
    final m = _elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = _elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? AppColors.cyan : AppColors.teal;
    final recording = _listening;

    if (!_loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const [Color(0xFF021526), AppColors.navyDeep, Color(0xFF031A2E)]
                : const [Color(0xFFEAF4F7), AppColors.bgLight, Color(0xFFD9E8F0)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () async {
                        if (_listening) await _stop(keepReview: false);
                        if (context.mounted) context.pop();
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            'Dictáfono',
                            style: GoogleFonts.fraunces(
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: dark ? Colors.white : AppColors.navy,
                            ),
                          ),
                          Text(
                            recording
                                ? 'Grabando texto en vivo'
                                : (_reviewing
                                    ? 'Revisa y guarda'
                                    : 'Listo para dictar'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // Estado REC + timer
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: recording
                      ? AppColors.expense.withValues(alpha: 0.14)
                      : (dark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.white.withValues(alpha: 0.7)),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: recording
                        ? AppColors.expense.withValues(alpha: 0.45)
                        : Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (recording)
                      FadeTransition(
                        opacity: _pulse,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: AppColors.expense,
                            shape: BoxShape.circle,
                          ),
                        ),
                      )
                    else
                      Icon(Icons.mic_none_rounded, size: 16, color: accent),
                    const SizedBox(width: 8),
                    Text(
                      recording ? 'REC  $_timerLabel' : _timerLabel,
                      style: GoogleFonts.manrope(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: recording
                            ? AppColors.expense
                            : (dark ? Colors.white : AppColors.navy),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Transcripción grande
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      color: dark
                          ? const Color(0xFF0A2748).withValues(alpha: 0.92)
                          : Colors.white.withValues(alpha: 0.92),
                      border: Border.all(
                        color: recording
                            ? accent.withValues(alpha: 0.55)
                            : Theme.of(context)
                                .colorScheme
                                .outline
                                .withValues(alpha: 0.4),
                        width: recording ? 1.6 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: recording ? 0.18 : 0.06),
                          blurRadius: 28,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.subject_rounded,
                              size: 18,
                              color: accent,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Texto',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: accent,
                              ),
                            ),
                            const Spacer(),
                            if (_body.text.trim().isNotEmpty)
                              Text(
                                '${_body.text.trim().split(RegExp(r'\s+')).length} palabras',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: TextField(
                            controller: _body,
                            scrollController: _scroll,
                            expands: true,
                            maxLines: null,
                            minLines: null,
                            textAlignVertical: TextAlignVertical.top,
                            textCapitalization: TextCapitalization.sentences,
                            style: GoogleFonts.manrope(
                              fontSize: 20,
                              height: 1.45,
                              fontWeight: FontWeight.w500,
                              color: dark ? Colors.white : AppColors.navy,
                            ),
                            cursorColor: accent,
                            decoration: InputDecoration(
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                              hintText: recording
                                  ? 'Habla… el texto aparece aquí'
                                  : 'El texto de tu nota se verá aquí',
                              hintStyle: TextStyle(
                                color: dark
                                    ? AppColors.inkMutedDark
                                    : AppColors.inkMutedLight,
                                fontSize: 20,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Waveform
              SizedBox(
                height: 56,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_wave, _pulse]),
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _WavePainter(
                        level: recording ? _level : 0.08,
                        t: _wave.value,
                        active: recording,
                        color: recording ? AppColors.expense : accent,
                      ),
                      size: Size(MediaQuery.sizeOf(context).width, 56),
                    );
                  },
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.expense,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              // Controles
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _SideAction(
                      icon: Icons.alarm_add_rounded,
                      label: _reminderAt == null ? 'Recordar' : 'Alarma',
                      onTap: _pickReminder,
                      active: _reminderAt != null,
                    ),
                    _RecordButton(
                      listening: recording,
                      pulse: _pulse,
                      onPressed: _busy ? null : _toggle,
                    ),
                    _SideAction(
                      icon: Icons.check_rounded,
                      label: 'Guardar',
                      onTap: _busy ? null : _save,
                      emphasized: true,
                    ),
                  ],
                ),
              ),
              if (_reminderAt != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          DateFormat("d MMM · HH:mm", 'es_BO')
                              .format(_reminderAt!),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _reminderAt = null),
                        child: const Text('Quitar'),
                      ),
                      Switch.adaptive(
                        value: _important,
                        onChanged: (v) => setState(() => _important = v),
                      ),
                      const Text('Importante', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  recording
                      ? 'Toca el botón rojo para detener'
                      : 'Toca el micrófono para seguir dictando · Guardar conserva solo el texto',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({
    required this.listening,
    required this.pulse,
    required this.onPressed,
  });

  final bool listening;
  final Animation<double> pulse;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scale = listening ? 1 + (pulse.value * 0.06) : 1.0;
    return GestureDetector(
      onTap: onPressed,
      child: Transform.scale(
        scale: scale,
        child: Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: listening
                  ? const [Color(0xFFE85D5D), AppColors.expense]
                  : const [AppColors.teal, Color(0xFF007A9E)],
            ),
            boxShadow: [
              BoxShadow(
                color: (listening ? AppColors.expense : AppColors.teal)
                    .withValues(alpha: 0.4),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Icon(
            listening ? Icons.stop_rounded : Icons.mic_rounded,
            color: Colors.white,
            size: 40,
          ),
        ),
      ),
    );
  }
}

class _SideAction extends StatelessWidget {
  const _SideAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.emphasized = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = emphasized
        ? (dark ? AppColors.cyan : AppColors.royal)
        : (active ? AppColors.teal : (dark ? Colors.white70 : AppColors.navy));

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: dark ? 0.18 : 0.12),
                border: Border.all(color: color.withValues(alpha: 0.35)),
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.level,
    required this.t,
    required this.active,
    required this.color,
  });

  final double level;
  final double t;
  final bool active;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: active ? 0.85 : 0.35)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    const bars = 28;
    final gap = size.width / (bars + 1);
    for (var i = 0; i < bars; i++) {
      final x = gap * (i + 1);
      final wave = math.sin((i / bars) * math.pi * 2 + t * math.pi * 2);
      final h = (10 + (level * 36) + wave.abs() * (active ? 14 : 4))
          .clamp(6.0, size.height);
      canvas.drawLine(
        Offset(x, size.height / 2 - h / 2),
        Offset(x, size.height / 2 + h / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter oldDelegate) =>
      oldDelegate.level != level ||
      oldDelegate.t != t ||
      oldDelegate.active != active;
}
