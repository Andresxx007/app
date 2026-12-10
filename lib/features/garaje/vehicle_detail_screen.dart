import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/money.dart';
import '../../shared/friendly_error.dart';
import '../../shared/widgets/app_form_sheet.dart';
import '../../shared/widgets/visible_text_field.dart';
import 'garaje_providers.dart';
import 'garaje_repository.dart';
import 'garaje_vehicle_art.dart';

class VehicleDetailScreen extends ConsumerWidget {
  const VehicleDetailScreen({super.key, required this.vehicleId});

  final int vehicleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final view = ref.watch(vehicleProvider(vehicleId));
    final fills = ref.watch(vehicleFillsProvider(vehicleId));
    final tasks = ref.watch(vehicleTasksProvider(vehicleId));
    final docs = ref.watch(vehicleDocumentsProvider(vehicleId));

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(
        title: Text(
          view.when(
            data: (v) => v?.vehicle.name ?? 'Vehículo',
            loading: () => 'Vehículo',
            error: (_, _) => 'Vehículo',
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'archive') _archive(context, ref);
              if (v == 'doc') {
                context.push('/cuenta/garaje/$vehicleId/documento');
              }
              if (v == 'task') _addTask(context, ref);
              if (v == 'service') {
                context.push('/cuenta/garaje/$vehicleId/servicio');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'service',
                child: Text('Anotar mantenimiento'),
              ),
              PopupMenuItem(
                value: 'task',
                child: Text('Agregar tarea'),
              ),
              PopupMenuItem(
                value: 'doc',
                child: Text('Agregar documento'),
              ),
              PopupMenuItem(
                value: 'archive',
                child: Text('Archivar vehículo'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/cuenta/garaje/$vehicleId/carga'),
        icon: const Icon(Icons.local_gas_station_rounded),
        label: const Text('Cargar combustible'),
      ),
      body: view.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(loadErrorText)),
        data: (v) {
          if (v == null) {
            return Center(child: Text(loadErrorText));
          }
          final fuel = fuelTypeLabel(v.vehicle.fuelType);
          final unit = fuelUnitLabel(v.vehicle.fuelType);
          final kind = vehicleKindLabel(
            v.vehicle.kind,
            artKey: v.vehicle.artKey,
          );
          final dateFmt = DateFormat('d MMM yyyy', 'es');
          final shortDate = DateFormat('d MMM', 'es');
          final kmPerUnit = v.month.kmPerUnitE2;
          final per100 = unitsPer100KmE2(kmPerUnit);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            children: [
              Card(
                elevation: 0,
                color: tokens.cardSurface,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: BorderSide(color: tokens.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GarajeVehicleArt(
                      kind: v.vehicle.kind,
                      artKey: v.vehicle.artKey,
                      height: 150,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            v.vehicle.name,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: tokens.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$kind · $fuel · ${v.odometerKm} km',
                            style: TextStyle(
                              color: tokens.mutedText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.accent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _HeroStat(
                                    label: 'Este mes',
                                    value: Money.format(
                                      v.month.spendCents,
                                      'BOB',
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: _HeroStat(
                                    label: 'Cargado',
                                    value: formatVolumeMilli(
                                      v.month.volumeMilli,
                                      v.vehicle.fuelType,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: _HeroStat(
                                    label: 'Consumo',
                                    value: per100 == null
                                        ? '—'
                                        : formatBoardConsumption(
                                            kmPerUnit,
                                            v.vehicle.fuelType,
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (kmPerUnit == null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                'Para medir el consumo como en el tablero '
                                '(L/100 km): marca «tanque lleno» en dos cargas '
                                'seguidas y anota el km. Número más bajo = '
                                'mejor ahorro.',
                                style: TextStyle(
                                  color: tokens.mutedText,
                                  fontSize: 12,
                                  height: 1.35,
                                ),
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                'Equivale a ${formatKmPerUnit(kmPerUnit, v.vehicle.fuelType)} '
                                '· entre tanques llenos',
                                style: TextStyle(
                                  color: tokens.mutedText,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: _ActionTile(
                                  icon: Icons.local_gas_station_rounded,
                                  label: 'Combustible',
                                  onTap: () => context.push(
                                    '/cuenta/garaje/$vehicleId/carga',
                                  ),
                                  filled: true,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ActionTile(
                                  icon: Icons.build_rounded,
                                  label: 'Mantenim.',
                                  onTap: () => context.push(
                                    '/cuenta/garaje/$vehicleId/servicio',
                                  ),
                                  filled: false,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          TextButton.icon(
                            onPressed: () => _changeArt(
                              context,
                              ref,
                              v.vehicle.kind,
                              v.vehicle.artKey,
                            ),
                            icon: const Icon(Icons.palette_outlined),
                            label: const Text('Cambiar dibujo'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _SectionTitle(
                title: 'Mantenimiento',
                action: 'Anotar',
                onAction: () =>
                    context.push('/cuenta/garaje/$vehicleId/servicio'),
              ),
              Text(
                'Controla qué se hizo y cuándo toca de nuevo. '
                'El costo es opcional.',
                style: TextStyle(color: tokens.mutedText, fontSize: 12),
              ),
              const SizedBox(height: 8),
              tasks.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => Text(loadErrorText),
                data: (list) {
                  if (list.isEmpty) {
                    return Text(
                      'Sin tareas. Agrega una desde el menú.',
                      style: TextStyle(color: tokens.mutedText),
                    );
                  }
                  final dues = ref
                      .read(garajeRepositoryProvider)
                      .taskDueInfos(list, v.odometerKm);
                  return Column(
                    children: [
                      for (final d in dues)
                        Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 8),
                          color: tokens.cardSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: d.overdue
                                  ? tokens.expense.withValues(alpha: 0.45)
                                  : tokens.cardBorder,
                            ),
                          ),
                          child: ListTile(
                            isThreeLine: true,
                            title: Text(
                              d.task.name,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: tokens.text,
                              ),
                            ),
                            subtitle: Text(
                              _taskSubtitle(d, dateFmt),
                              style: TextStyle(
                                color: d.overdue
                                    ? tokens.expense
                                    : tokens.mutedText,
                                height: 1.35,
                              ),
                            ),
                            trailing: TextButton(
                              onPressed: () => context.push(
                                '/cuenta/garaje/$vehicleId/servicio'
                                '?task=${d.task.id}',
                              ),
                              child: Text(d.overdue ? 'Hecho' : 'Anotar'),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              _SectionTitle(
                title: 'Documentos',
                action: 'Agregar',
                onAction: () =>
                    context.push('/cuenta/garaje/$vehicleId/documento'),
              ),
              const SizedBox(height: 8),
              docs.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => Text(loadErrorText),
                data: (list) {
                  if (list.isEmpty) {
                    return Text(
                      'SOAT, inspección, impuesto… anota sus vencimientos.',
                      style: TextStyle(color: tokens.mutedText),
                    );
                  }
                  final today = DateTime.now();
                  final day0 = DateTime(today.year, today.month, today.day);
                  return Column(
                    children: [
                      for (final doc in list)
                        Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 8),
                          color: tokens.cardSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: tokens.cardBorder),
                          ),
                          child: ListTile(
                            title: Text(
                              doc.title?.trim().isNotEmpty == true
                                  ? doc.title!
                                  : documentKindLabel(doc.kind),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: tokens.text,
                              ),
                            ),
                            subtitle: Text(
                              _docSubtitle(doc, day0, shortDate),
                              style: TextStyle(
                                color: doc.dueDate.toLocal().isBefore(day0)
                                    ? tokens.expense
                                    : tokens.mutedText,
                              ),
                            ),
                            trailing: TextButton(
                              onPressed: () => context.push(
                                '/cuenta/garaje/$vehicleId/documento/${doc.id}',
                              ),
                              child: const Text('Renovar'),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              Text(
                'Cargas de combustible',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: tokens.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Cada carga con tanque lleno sirve para calcular $unit/100 km.',
                style: TextStyle(color: tokens.mutedText, fontSize: 12),
              ),
              const SizedBox(height: 8),
              fills.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => Text(loadErrorText),
                data: (list) {
                  if (list.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'Todavía no hay cargas. Anota lo que cargaste en estación.',
                        style: TextStyle(color: tokens.mutedText),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final f in list.take(20))
                        Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 8),
                          color: tokens.cardSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: tokens.cardBorder),
                          ),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: tokens.chipFill,
                              child: Icon(
                                f.fullTank
                                    ? Icons.local_gas_station_rounded
                                    : Icons.opacity_rounded,
                                color: tokens.accent,
                                size: 20,
                              ),
                            ),
                            title: Text(
                              '${formatVolumeMilli(f.volumeMilli, f.fuelType)} · '
                              '${Money.format(f.totalCents, 'BOB')}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: tokens.text,
                              ),
                            ),
                            subtitle: Text(
                              '${shortDate.format(f.date.toLocal())} · '
                              '${f.odometerKm} km'
                              '${f.fullTank ? ' · tanque lleno' : ' · carga parcial'}'
                              '${f.station == null || f.station!.trim().isEmpty ? '' : ' · ${f.station}'}',
                              style: TextStyle(color: tokens.mutedText),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  String _taskSubtitle(TaskDueInfo d, DateFormat dateFmt) {
    final t = d.task;
    final lines = <String>[];

    if (t.lastDoneDate != null || t.lastDoneKm != null) {
      final parts = <String>[];
      if (t.lastDoneDate != null) {
        parts.add(dateFmt.format(t.lastDoneDate!.toLocal()));
      }
      if (t.lastDoneKm != null) {
        parts.add('${t.lastDoneKm} km');
      }
      lines.add('Hecho: ${parts.join(' · ')}');
    } else {
      lines.add('Hecho: todavía no anotado');
    }

    final nextParts = <String>[];
    if (t.everyKm != null &&
        t.everyKm! > 0 &&
        t.lastDoneKm != null) {
      nextParts.add('a los ${t.lastDoneKm! + t.everyKm!} km');
    }
    if (t.everyMonths != null &&
        t.everyMonths! > 0 &&
        t.lastDoneDate != null) {
      final base = t.lastDoneDate!.toLocal();
      final due = DateTime(base.year, base.month + t.everyMonths!, base.day);
      nextParts.add('antes del ${dateFmt.format(due)}');
    }
    if (nextParts.isEmpty) {
      if (d.overdue) {
        lines.add('Próximo: ya toca hacerlo');
      } else if (d.kmLeft != null || d.daysLeft != null) {
        lines.add('Próximo: ${_soonHint(d)}');
      } else {
        lines.add('Próximo: sin intervalo definido');
      }
    } else {
      final status = d.overdue ? ' (ya toca)' : '';
      lines.add('Próximo: ${nextParts.join(' · ')}$status');
    }
    return lines.join('\n');
  }

  String _soonHint(TaskDueInfo d) {
    final parts = <String>[];
    if (d.kmLeft != null) {
      parts.add(
        d.kmLeft! <= 0 ? 'ya tocó por km' : 'faltan ${d.kmLeft} km',
      );
    }
    if (d.daysLeft != null) {
      if (d.daysLeft! <= 0) {
        parts.add('ya tocó por tiempo');
      } else if (d.daysLeft! < 14) {
        parts.add('unas ${((d.daysLeft! + 6) ~/ 7)} sem.');
      } else {
        parts.add('en ${d.daysLeft} días');
      }
    }
    return parts.join(' · ');
  }

  String _docSubtitle(
    VehicleDocument doc,
    DateTime day0,
    DateFormat dateFmt,
  ) {
    final due = doc.dueDate.toLocal();
    final dueDay = DateTime(due.year, due.month, due.day);
    final n = dueDay.difference(day0).inDays;
    if (n < 0) return 'Venció el ${dateFmt.format(due)}';
    if (n == 0) return 'Vence hoy';
    if (n == 1) return 'Vence mañana';
    return 'Vence en $n días · ${dateFmt.format(due)}';
  }

  Future<void> _addTask(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final km = TextEditingController(text: '5000');
    final months = TextEditingController(text: '6');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva tarea'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VisibleTextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
            const SizedBox(height: 10),
            VisibleTextField(
              controller: km,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Cada cuántos km',
                hintText: 'Opcional',
              ),
            ),
            const SizedBox(height: 10),
            VisibleTextField(
              controller: months,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Cada cuántos meses',
                hintText: 'Opcional',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Referencia típica. Ajusta según el manual de tu auto.',
              style: TextStyle(color: ctx.tokens.mutedText, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) {
      name.dispose();
      km.dispose();
      months.dispose();
      return;
    }
    try {
      await ref.read(garajeRepositoryProvider).addTask(
            vehicleId: vehicleId,
            name: name.text,
            everyKm: int.tryParse(km.text.trim()),
            everyMonths: int.tryParse(months.text.trim()),
          );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      name.dispose();
      km.dispose();
      months.dispose();
    }
  }

  Future<void> _changeArt(
    BuildContext context,
    WidgetRef ref,
    String kind,
    String current,
  ) async {
    var art = current;
    final ok = await showAppFormSheet<bool>(
      context: context,
      title: 'Dibujo del vehículo',
      subtitle: 'Elige el que más se parezca a tu auto.',
      initialChildSize: 0.5,
      builder: (ctx, scroll) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            return ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
              children: [
                VehicleArtPicker(
                  value: art,
                  kind: kind,
                  onChanged: (v) => setLocal(() => art = v),
                ),
              ],
            );
          },
        );
      },
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Guardar'),
        ),
      ],
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(garajeRepositoryProvider).updateVehicleArt(
            vehicleId,
            art,
          );
      ref.invalidate(vehicleProvider(vehicleId));
      ref.invalidate(vehiclesProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    }
  }

  Future<void> _archive(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Archivar vehículo'),
        content: const Text(
          'Dejará de verse en la lista. Las cargas quedan guardadas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Archivar'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(garajeRepositoryProvider).archiveVehicle(vehicleId);
      if (context.mounted) context.pop();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    }
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.filled,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final child = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: filled ? tokens.accent : tokens.text),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: filled ? tokens.accent : tokens.text,
              ),
            ),
          ),
        ],
      ),
    );
    if (filled) {
      return Material(
        color: tokens.chipFill,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: child,
        ),
      );
    }
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: child,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    required this.action,
    required this.onAction,
  });
  final String title;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: tokens.text,
            ),
          ),
        ),
        TextButton(onPressed: onAction, child: Text(action)),
      ],
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: tokens.onAccent.withValues(alpha: 0.78),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: tokens.onAccent,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
