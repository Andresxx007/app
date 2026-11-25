import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/theme.dart';
import '../../core/security/lock_timeout.dart';
import '../agenda/agenda_providers.dart';
import 'close_day_settings.dart';
import 'hoy_providers.dart';

/// ¿Están permitidas las notificaciones? Nulo si no se sabe (no se muestra nada).
final notificationsEnabledProvider = FutureProvider.autoDispose<bool?>((ref) {
  return ref.read(notificationServiceProvider).areEnabled();
});

final closeDaySettingsProvider =
    FutureProvider.autoDispose<CloseDaySettings>((ref) => CloseDaySettings.load());

/// Franja cuando las notificaciones están apagadas. No insiste: solo informa
/// y ofrece abrir los ajustes.
class NotificationsOffStrip extends ConsumerWidget {
  const NotificationsOffStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(notificationsEnabledProvider).value;
    if (enabled != false) return const SizedBox.shrink();
    final tokens = context.tokens;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: tokens.warningSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.notifications_off_outlined, color: tokens.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Las notificaciones están apagadas: no te llegarán los avisos '
              'de dinero.',
              style: TextStyle(color: tokens.text, fontSize: 13.5),
            ),
          ),
          TextButton(
            onPressed: () async {
              await ExternalActivity.run(() async {
                await openAppSettings();
                await Future<void>.delayed(const Duration(seconds: 1));
              });
              ref.invalidate(notificationsEnabledProvider);
            },
            child: const Text('Ajustes'),
          ),
        ],
      ),
    );
  }
}

String closeDayTimeLabel(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// Pregunta única, tras 3 días de uso: «¿Quieres un aviso para cerrar el día?»
class CloseDayAskCard extends ConsumerStatefulWidget {
  const CloseDayAskCard({super.key});

  @override
  ConsumerState<CloseDayAskCard> createState() => _CloseDayAskCardState();
}

class _CloseDayAskCardState extends ConsumerState<CloseDayAskCard> {
  var _time = const TimeOfDay(
    hour: CloseDaySettings.defaultHour,
    minute: CloseDaySettings.defaultMinute,
  );

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'Hora del aviso',
    );
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _activate() async {
    await CloseDaySettings.enable(hour: _time.hour, minute: _time.minute);
    ref.invalidate(closeDaySettingsProvider);
    ref.read(moneyReminderSyncProvider).run();
  }

  Future<void> _decline() async {
    await CloseDaySettings.decline();
    ref.invalidate(closeDaySettingsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(closeDaySettingsProvider).value;
    if (settings == null || !settings.shouldAsk) return const SizedBox.shrink();
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tokens.accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '¿Quieres un aviso para cerrar el día?',
            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Cada noche te recuerda cuántos movimientos anotaste. Si no '
            'anotaste nada, no te avisa.',
            style: text.bodySmall?.copyWith(color: tokens.mutedText),
          ),
          const SizedBox(height: 8),
          ActionChip(
            avatar: const Icon(Icons.schedule_rounded, size: 18),
            label: Text('A las ${closeDayTimeLabel(_time.hour, _time.minute)}'),
            onPressed: _pickTime,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: _decline,
                  child: const Text('No, gracias'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: _activate,
                  child: const Text('Activar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
