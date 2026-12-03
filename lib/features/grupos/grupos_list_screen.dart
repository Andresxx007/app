import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../shared/friendly_error.dart';
import 'grupos_providers.dart';

/// Lista de grupos compartidos por archivo (2.0, experimental).
class GruposListScreen extends ConsumerWidget {
  const GruposListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final groups = ref.watch(shareGroupsProvider);

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(title: const Text('Grupos')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo grupo'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.chipFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tokens.cardBorder),
            ),
            child: Text(
              'Experimental. Cada quien anota gastos del grupo y se intercambian '
              'por un archivo (WhatsApp u otro). No es en tiempo real y no mueve '
              'tus cuentas privadas.',
              style: TextStyle(
                color: tokens.mutedText,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push('/cuenta/grupos/unirse'),
            icon: const Icon(Icons.link_rounded),
            label: const Text('Unirse con un paquete'),
          ),
          const SizedBox(height: 16),
          groups.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text(loadErrorText, style: TextStyle(color: tokens.expense)),
            data: (list) {
              if (list.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(top: 32),
                  child: Text(
                    'Aún no tienes grupos. Crea uno y comparte el código '
                    'en persona; el otro importa tu paquete.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: tokens.mutedText),
                  ),
                );
              }
              return Column(
                children: [
                  for (final g in list)
                    Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 10),
                      color: tokens.cardSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: tokens.cardBorder),
                      ),
                      child: ListTile(
                        title: Text(
                          g.name,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: tokens.text,
                          ),
                        ),
                        subtitle: Text(
                          g.inviteHint == null
                              ? 'Toca para ver saldos y compartir'
                              : 'Código …${g.inviteHint}',
                          style: TextStyle(color: tokens.mutedText),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.mutedText,
                        ),
                        onTap: () => context.push('/cuenta/grupos/${g.id}'),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final auth = ref.read(authControllerProvider);
    final defaultName = auth.displayName ?? 'Yo';
    final meCtrl = TextEditingController(text: defaultName);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final t = ctx.tokens;
        return AlertDialog(
          title: Text(
            'Nuevo grupo',
            style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nombre del grupo',
                  hintText: 'Ej. Casa, Pareja',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: meCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Tu nombre en el grupo',
                ),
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
        );
      },
    );
    if (ok != true || !context.mounted) {
      nameCtrl.dispose();
      meCtrl.dispose();
      return;
    }
    try {
      final created = await ref.read(shareGroupRepositoryProvider).createGroup(
            name: nameCtrl.text,
            myDisplayName: meCtrl.text,
          );
      final group = await ref
          .read(shareGroupRepositoryProvider)
          .getById(created.groupId);
      if (group != null) {
        await ref
            .read(groupInviteStoreProvider)
            .save(group.uuid, created.inviteCode);
      }
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          final t = ctx.tokens;
          return AlertDialog(
            title: Text(
              'Anota este código',
              style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Pásalo en persona. Sin él no se puede abrir el paquete del grupo.',
                  style: TextStyle(color: t.mutedText),
                ),
                const SizedBox(height: 16),
                SelectableText(
                  created.inviteCode,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                    letterSpacing: 1.2,
                    color: t.text,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: created.inviteCode),
                  );
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Código copiado')),
                    );
                  }
                },
                child: const Text('Copiar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Ya lo anoté'),
              ),
            ],
          );
        },
      );
      if (context.mounted) {
        context.push('/cuenta/grupos/${created.groupId}');
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      nameCtrl.dispose();
      meCtrl.dispose();
    }
  }
}
