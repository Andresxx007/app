import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import 'module_settings.dart';

/// Enciende o apaga módulos opcionales (Libreta, Garaje).
class ModulosScreen extends ConsumerWidget {
  const ModulosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final libreta = ref.watch(libretaModuleEnabledProvider);
    final garaje = ref.watch(garajeModuleEnabledProvider);

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(title: const Text('Módulos')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text(
            'Puedes esconder lo que no uses. Al apagar un módulo no se ven '
            'sus pantallas ni sus avisos.',
            style: TextStyle(color: tokens.mutedText),
          ),
          const SizedBox(height: 16),
          Card(
            elevation: 0,
            color: tokens.cardSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: tokens.cardBorder),
            ),
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  title: const Text('Libreta'),
                  subtitle: const Text('Listas de compra y fiados'),
                  value: libreta.asData?.value ?? true,
                  onChanged: libreta.isLoading
                      ? null
                      : (v) async {
                          await ModuleSettings.setLibretaEnabled(v);
                          ref.invalidate(libretaModuleEnabledProvider);
                        },
                ),
                Divider(height: 1, color: tokens.cardBorder),
                SwitchListTile.adaptive(
                  title: const Text('Garaje'),
                  subtitle: const Text('Vehículos y combustible'),
                  value: garaje.asData?.value ?? true,
                  onChanged: garaje.isLoading
                      ? null
                      : (v) async {
                          await ModuleSettings.setGarajeEnabled(v);
                          ref.invalidate(garajeModuleEnabledProvider);
                        },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
