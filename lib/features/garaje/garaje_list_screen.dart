import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../shared/friendly_error.dart';
import '../../shared/widgets/app_form_sheet.dart';
import '../../shared/widgets/friendly_empty.dart';
import '../../shared/widgets/visible_text_field.dart';
import 'garaje_providers.dart';
import 'garaje_repository.dart';
import 'garaje_vehicle_art.dart';

class GarajeListScreen extends ConsumerWidget {
  const GarajeListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final vehicles = ref.watch(vehiclesProvider);
    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(title: const Text('Garaje')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _newVehicle(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Agregar vehículo'),
      ),
      body: vehicles.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(loadErrorText)),
        data: (list) {
          if (list.isEmpty) {
            return FriendlyEmpty(
              message:
                  'Agrega tu vehículo para llevar combustible y mantenimiento.',
              icon: Icons.directions_car_outlined,
              asset: 'assets/illustrations/garaje_car.jpg',
              actionLabel: 'Agregar vehículo',
              onAction: () => _newVehicle(context, ref),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            itemCount: list.length,
            itemBuilder: (context, i) {
              final v = list[i];
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 14),
                color: tokens.cardSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: tokens.cardBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.push('/cuenta/garaje/${v.id}'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GarajeVehicleArt(
                        kind: v.kind,
                        artKey: v.artKey,
                        height: 132,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    v.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 17,
                                      color: tokens.text,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${vehicleKindLabel(v.kind, artKey: v.artKey)} · ${fuelTypeLabel(v.fuelType)}',
                                    style: TextStyle(color: tokens.mutedText),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: tokens.mutedText,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _newVehicle(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    var fuel = 'gasolina';
    var typeId = 'sedan';
    var kind = 'auto';
    var artKey = 'sedan';
    final odo = TextEditingController(text: '0');
    final ok = await showAppFormSheet<bool>(
      context: context,
      title: 'Nuevo vehículo',
      subtitle: 'Elige el tipo de auto y anota el kilometraje del tablero.',
      initialChildSize: 0.88,
      builder: (ctx, scroll) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            final tokens = context.tokens;
            return ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
              children: [
                VisibleTextField(
                  controller: name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    hintText: 'Ej. Chery Tiggo 2 Pro',
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Tipo de auto',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: tokens.text,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final o in vehicleTypeOptions)
                      ChoiceChip(
                        label: Text(o.label),
                        selected: typeId == o.id,
                        onSelected: (_) => setLocal(() {
                          typeId = o.id;
                          kind = o.kind;
                          artKey = o.artKey;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: fuel,
                  decoration: const InputDecoration(labelText: 'Combustible'),
                  items: const [
                    DropdownMenuItem(
                      value: 'gasolina',
                      child: Text('Gasolina (Especial+ / Súper)'),
                    ),
                    DropdownMenuItem(
                      value: 'diesel',
                      child: Text('Diésel'),
                    ),
                    DropdownMenuItem(value: 'gnv', child: Text('GNV')),
                  ],
                  onChanged: (v) => setLocal(() => fuel = v ?? 'gasolina'),
                ),
                if (kind != 'moto') ...[
                  const SizedBox(height: 14),
                  VehicleArtPicker(
                    value: artKey,
                    kind: kind,
                    onChanged: (v) => setLocal(() {
                      artKey = v;
                      typeId = vehicleTypeIdFor(kind: kind, artKey: v);
                    }),
                  ),
                ],
                const SizedBox(height: 12),
                VisibleTextField(
                  controller: odo,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Kilometraje actual',
                  ),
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
          child: const Text('Crear'),
        ),
      ],
    );
    if (ok != true || !context.mounted) {
      name.dispose();
      odo.dispose();
      return;
    }
    try {
      final id = await ref.read(garajeRepositoryProvider).createVehicle(
            name: name.text,
            fuelType: fuel,
            kind: kind,
            artKey: artKey,
            initialOdometerKm: int.tryParse(odo.text.trim()) ?? 0,
          );
      if (context.mounted) context.push('/cuenta/garaje/$id');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      name.dispose();
      odo.dispose();
    }
  }
}
