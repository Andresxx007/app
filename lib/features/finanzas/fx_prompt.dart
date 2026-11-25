import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Texto de la primera cuenta en dólares (1.10 B1).
const fxPromptText =
    'Para ver tus dólares en bolivianos, guarda el tipo de cambio de hoy.';

/// Una sola vez por sesión: si se avisó al crear la cuenta, Resumen no lo
/// repite al volver.
bool fxPromptShownThisSession = false;

/// Pregunta si guarda el tipo de cambio ahora. Devuelve `true` si el usuario
/// fue a guardarlo.
Future<bool> showFxPrompt(BuildContext context) async {
  fxPromptShownThisSession = true;
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('fx-prompt'),
      title: const Text('Tipo de cambio'),
      content: const Text(fxPromptText),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Más tarde'),
        ),
        FilledButton(
          key: const Key('fx-prompt-guardar'),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Guardar tipo de cambio'),
        ),
      ],
    ),
  );
  if (go == true && context.mounted) {
    await context.push('/ajustes/tipo-cambio');
    return true;
  }
  return false;
}

/// Tarjeta de Resumen para quien ya tiene cuenta pero ningún movimiento.
const firstExpenseText = 'Registra tu primer gasto. Puedes escribirlo o dictarlo.';
