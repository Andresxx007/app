import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import 'close_day_settings.dart';
import 'hoy_banners.dart';
import 'hoy_providers.dart';

/// Ajuste del aviso de cierre del día: encender/apagar y elegir la hora.
class CloseDaySettingsTile extends ConsumerWidget {
  const CloseDaySettingsTile({super.key});

  Future<void> _apply(WidgetRef ref, Future<void> Function() change) async {
    await change();
    ref.invalidate(closeDaySettingsProvider);
    ref.read(moneyReminderSyncProvider).run();
  }

  Future<void> _pickTime(
    BuildContext context,
    WidgetRef ref,
    CloseDaySettings s,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: s.hour, minute: s.minute),
      helpText: 'Hora del aviso',
    );
    if (picked == null) return;
    await _apply(
      ref,
      () => CloseDaySettings.enable(hour: picked.hour, minute: picked.minute),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final s = ref.watch(closeDaySettingsProvider).value ?? const CloseDaySettings();
    final time = closeDayTimeLabel(s.hour, s.minute);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: t.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: t.cardBorder),
      ),
      child: ListTile(
        key: const ValueKey('close-day-tile'),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: t.chipFill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.nights_stay_outlined, color: t.accent),
        ),
        title: Text(
          'Aviso para cerrar el día',
          style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
        ),
        subtitle: Text(
          s.enabled
              ? 'A las $time, solo si anotaste algo. Toca para cambiar la hora.'
              : 'Apagado',
          style: TextStyle(color: t.mutedText),
        ),
        trailing: Switch(
          value: s.enabled,
          onChanged: (on) => _apply(
            ref,
            () => on
                ? CloseDaySettings.enable(hour: s.hour, minute: s.minute)
                : CloseDaySettings.disable(),
          ),
        ),
        onTap: s.enabled ? () => _pickTime(context, ref, s) : null,
      ),
    );
  }
}
