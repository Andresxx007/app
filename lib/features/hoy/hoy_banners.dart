import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../core/security/lock_timeout.dart';
import '../agenda/agenda_providers.dart';
import '../cuenta/module_settings.dart';
import '../../core/db/database.dart';
import '../garaje/garaje_providers.dart';
import '../garaje/garaje_repository.dart';
import '../libreta/libreta_providers.dart';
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

/// Fiados cuyo cierre es hoy o mañana.
class FiadosPorCerrarBanner extends ConsumerWidget {
  const FiadosPorCerrarBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(libretaModuleEnabledProvider).value == false) {
      return const SizedBox.shrink();
    }
    final pending = ref.watch(tabsClosingSoonProvider).value;
    if (pending == null || pending.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: tokens.warningSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.warning.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Fiados por cerrar',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: tokens.text,
            ),
          ),
          const SizedBox(height: 6),
          for (final t in pending)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                t.closesToday
                    ? 'Hoy cierras en ${t.tab.name}'
                    : 'Mañana cierras en ${t.tab.name}',
                style: TextStyle(color: tokens.text),
              ),
              subtitle: Text(
                'Debes ${Money.format(t.balanceCents, t.tab.currency)}',
                style: TextStyle(color: tokens.mutedText),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tokens.mutedText,
              ),
              onTap: () => context.push('/cuenta/libreta/fiado/${t.tab.id}'),
            ),
        ],
      ),
    );
  }
}

String _docLine(VehicleDocument doc, String vehicleName, DateTime day0) {
  final label = doc.title?.trim().isNotEmpty == true
      ? doc.title!
      : documentKindLabel(doc.kind);
  final due = doc.dueDate.toLocal();
  final n = DateTime(due.year, due.month, due.day).difference(day0).inDays;
  if (n <= 0) return '$label · $vehicleName: hoy';
  if (n == 1) return '$label · $vehicleName: mañana';
  return '$label · $vehicleName: en $n días';
}

/// Documentos del auto que vencen en los próximos 7 días.
class VenceEstaSemanaBanner extends ConsumerWidget {
  const VenceEstaSemanaBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(garajeModuleEnabledProvider).value == false) {
      return const SizedBox.shrink();
    }
    final pending = ref.watch(docsDueThisWeekProvider).value;
    if (pending == null || pending.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    final today = DateTime.now();
    final day0 = DateTime(today.year, today.month, today.day);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: tokens.warningSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.warning.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Vence esta semana',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: tokens.text,
            ),
          ),
          const SizedBox(height: 6),
          for (final row in pending)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                _docLine(row.doc, row.vehicle.name, day0),
                style: TextStyle(color: tokens.text),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tokens.mutedText,
              ),
              onTap: () =>
                  context.push('/cuenta/garaje/${row.vehicle.id}'),
            ),
        ],
      ),
    );
  }
}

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
