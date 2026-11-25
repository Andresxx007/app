import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../app/theme_mode.dart';
import '../../core/providers.dart';

class AjustesScreen extends ConsumerWidget {
  const AjustesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Más')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: tokens.cardSurface,
              border: Border.all(color: scheme.outline),
              boxShadow: [
                BoxShadow(
                  color: AppColors.teal.withValues(alpha: 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: tokens.chipFill,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    'Bitácora 1.3.6',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: scheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/brand/logo.jpg',
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Bitácora',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Botones grandes e iconos claros. Elige el tema que te resulte más cómodo.',
                  style: TextStyle(
                    color: tokens.mutedText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ).animate().fadeIn().slideY(begin: 0.06, end: 0),
          const SizedBox(height: 16),
          Text(
            'Apariencia',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const AppearanceSelector(),
          const SizedBox(height: 16),
          _tile(
            context,
            icon: Icons.show_chart_rounded,
            title: 'Inversiones',
            subtitle: 'Simple, cripto y patrimonio neto',
            onTap: () => context.push('/inversiones'),
          ),
          _tile(
            context,
            icon: Icons.insights_rounded,
            title: 'Reportes',
            subtitle: 'Gráficos de gastos, flujo y portafolio',
            onTap: () => context.push('/reportes'),
          ),
          _tile(
            context,
            icon: Icons.savings_outlined,
            title: 'Compras planificadas',
            subtitle: 'Metas de ahorro hacia una compra',
            onTap: () => context.push('/compras'),
          ),
          _tile(
            context,
            icon: Icons.backup_outlined,
            title: 'Respaldo',
            subtitle: 'Exportar e importar tus datos',
            onTap: () => context.push('/ajustes/respaldo'),
          ),
          _tile(
            context,
            icon: Icons.phonelink_setup_rounded,
            title: 'Salud de alarmas',
            subtitle: 'Xiaomi / HyperOS · permisos y prueba',
            onTap: () => context.push('/ajustes/salud-alarmas'),
          ),
          _tile(
            context,
            icon: Icons.privacy_tip_outlined,
            title: 'Privacidad y seguridad',
            subtitle: 'Bloqueo de capturas',
            onTap: () => context.push('/ajustes/privacidad'),
          ),
          _tile(
            context,
            icon: Icons.currency_exchange_rounded,
            title: 'Tipo de cambio',
            subtitle: 'Oficial y paralelo',
            onTap: () => context.push('/ajustes/tipo-cambio'),
          ),
          _tile(
            context,
            icon: Icons.account_balance_wallet_outlined,
            title: 'Cuentas y tarjetas',
            subtitle: 'Crear, editar o eliminar',
            onTap: () => context.push('/cuentas'),
          ),
          _tile(
            context,
            icon: Icons.lock_outline_rounded,
            title: 'Bloquear ahora',
            subtitle: 'Pantalla de PIN / huella',
            onTap: () => ref.read(authControllerProvider.notifier).lock(),
          ),
          _tile(
            context,
            icon: Icons.info_outline_rounded,
            title: 'Acerca de',
            subtitle: 'Versión y tips de uso',
            onTap: () => context.push('/ajustes/acerca'),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
  }) {
    final tokens = context.tokens;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: tokens.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outline),
      ),
      child: ListTile(
        enabled: onTap != null,
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: tokens.chipFill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppColors.teal),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),
        subtitle: Text(subtitle),
        trailing: onTap == null
            ? null
            : Icon(Icons.chevron_right_rounded, color: scheme.primary),
        onTap: onTap,
      ),
    );
  }
}
