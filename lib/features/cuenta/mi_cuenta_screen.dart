import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../hoy/close_day_tile.dart';

/// Perfil, seguridad y ajustes del usuario.
class MiCuentaScreen extends ConsumerWidget {
  const MiCuentaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final name = auth.displayName ?? 'Usuario';
    final user = auth.username ?? '—';

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                20,
                MediaQuery.paddingOf(context).top + 16,
                20,
                28,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: context.tokens.heroGradient,
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(28),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Mi cuenta',
                    style: const TextStyle(
                      fontFamily: 'Manrope',
                      color: AppColors.heroText,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: AppColors.heroText.withValues(alpha: 0.2),
                        child: Text(
                          name.isEmpty ? '?' : name[0].toUpperCase(),
                          style: const TextStyle(
                            color: AppColors.heroText,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                color: AppColors.heroText,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '@$user',
                              style: TextStyle(
                                color: AppColors.heroMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ).animate().fadeIn().slideY(begin: -0.04, end: 0),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              20,
              18,
              20,
              24 + MediaQuery.paddingOf(context).bottom + 72,
            ),
            sliver: SliverList.list(
              children: [
                _section(context, 'Perfil y seguridad'),
                _tile(
                  context,
                  icon: Icons.badge_outlined,
                  title: 'Editar nombre',
                  subtitle: 'Cómo te saludamos en el resumen',
                  onTap: () => _editName(context, ref, name),
                ),
                _tile(
                  context,
                  icon: Icons.password_rounded,
                  title: 'Cambiar contraseña',
                  subtitle: 'Actualiza tu acceso',
                  onTap: () => _changePassword(context, ref),
                ),
                _BioTile(),
                _tile(
                  context,
                  icon: Icons.lock_outline_rounded,
                  title: 'Cerrar sesión / bloquear',
                  subtitle: 'Pide usuario y contraseña otra vez',
                  onTap: () =>
                      ref.read(authControllerProvider.notifier).lock(),
                ),
                const SizedBox(height: 16),
                _section(context, 'Mis finanzas'),
                _tile(
                  context,
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Cuentas y tarjetas',
                  subtitle: 'Crear, editar o eliminar',
                  onTap: () => context.push('/cuentas'),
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
                  icon: Icons.category_outlined,
                  title: 'Categorías',
                  subtitle: 'Gastos e ingresos personalizados',
                  onTap: () => context.push('/cuenta/categorias'),
                ),
                _tile(
                  context,
                  icon: Icons.event_repeat_rounded,
                  title: 'Pagos recurrentes',
                  subtitle: 'Alquiler, sueldo, internet…',
                  onTap: () => context.push('/recurrentes'),
                ),
                _tile(
                  context,
                  icon: Icons.show_chart_rounded,
                  title: 'Inversiones',
                  subtitle: 'Portafolio y rendimiento',
                  onTap: () => context.push('/inversiones'),
                ),
                _tile(
                  context,
                  icon: Icons.insights_rounded,
                  title: 'Reportes',
                  subtitle: 'Gastos, flujo y patrimonio',
                  onTap: () => context.push('/reportes'),
                ),
                _tile(
                  context,
                  icon: Icons.attach_money_rounded,
                  title: 'Dólares',
                  subtitle: 'Libro de compras, costo y ganancia por el cambio',
                  onTap: () => context.push('/dolares'),
                ),
                _tile(
                  context,
                  icon: Icons.folder_copy_outlined,
                  title: 'Espacios',
                  subtitle: 'Personal, negocio u otros',
                  onTap: () => context.push('/cuenta/espacios'),
                ),
                _tile(
                  context,
                  icon: Icons.groups_outlined,
                  title: 'Pasanaku',
                  subtitle: 'Cuaderno opcional: cuotas, turno y cobro',
                  onTap: () => context.push('/cuenta/pasanaku'),
                ),
                _tile(
                  context,
                  icon: Icons.diversity_3_rounded,
                  title: 'Grupos',
                  subtitle: 'Gastos compartidos por archivo (experimental)',
                  onTap: () => context.push('/cuenta/grupos'),
                ),
                _tile(
                  context,
                  icon: Icons.savings_outlined,
                  title: 'Compras planificadas',
                  subtitle: 'Metas de ahorro',
                  onTap: () => context.push('/compras'),
                ),
                const SizedBox(height: 16),
                _section(context, 'App y privacidad'),
                _tile(
                  context,
                  icon: Icons.palette_outlined,
                  title: 'Personalizar',
                  subtitle: 'Tema, colores y aspecto de la app',
                  onTap: () => context.push('/cuenta/personalizar'),
                ),
                _tile(
                  context,
                  icon: Icons.backup_outlined,
                  title: 'Respaldo',
                  subtitle: 'Exportar e importar datos',
                  onTap: () => context.push('/ajustes/respaldo'),
                ),
                const CloseDaySettingsTile(),
                _tile(
                  context,
                  icon: Icons.notifications_active_outlined,
                  title: 'Captura automática',
                  subtitle: 'Leer avisos de tus apps de banco',
                  onTap: () => context.push('/ajustes/captura'),
                ),
                _tile(
                  context,
                  icon: Icons.phonelink_setup_rounded,
                  title: 'Salud de alarmas',
                  subtitle: 'Permisos y prueba',
                  onTap: () => context.push('/ajustes/salud-alarmas'),
                ),
                _tile(
                  context,
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacidad y seguridad',
                  subtitle: 'Política, capturas y protecciones',
                  onTap: () => context.push('/ajustes/privacidad'),
                ),
                _tile(
                  context,
                  icon: Icons.info_outline_rounded,
                  title: 'Acerca de',
                  subtitle: 'Versión y tips',
                  onTap: () => context.push('/ajustes/acerca'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 15,
          color: context.tokens.text,
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final t = context.tokens;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: t.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: t.cardBorder),
      ),
      child: ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: t.chipFill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: t.accent),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: t.text,
          ),
        ),
        subtitle: Text(subtitle, style: TextStyle(color: t.mutedText)),
        trailing: Icon(Icons.chevron_right_rounded, color: t.mutedText),
        onTap: onTap,
      ),
    );
  }

  Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final ctrl = TextEditingController(text: current);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final inset = MediaQuery.viewInsetsOf(ctx).bottom;
        return AlertDialog(
          title: Text(
            'Tu nombre',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: ctx.tokens.text,
            ),
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          content: SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(bottom: inset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Así te saludaremos en el resumen y en la pantalla de acceso.',
                    style: TextStyle(color: ctx.tokens.mutedText),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: ctrl,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nombre',
                      hintText: 'Ej. María',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await ref.read(userAuthServiceProvider).setDisplayName(ctrl.text);
      await ref.read(authControllerProvider.notifier).refreshProfile();
    }
    ctrl.dispose();
  }

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final current = TextEditingController();
    final next = TextEditingController();
    final next2 = TextEditingController();
    final err = await showDialog<String?>(
      context: context,
      builder: (ctx) {
        var obscureCurrent = true;
        var obscureNext = true;
        var obscureConfirm = true;
        final inset = MediaQuery.viewInsetsOf(ctx).bottom;

        return StatefulBuilder(
          builder: (context, setLocal) {
            return AlertDialog(
              title: Text(
                'Cambiar contraseña',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: context.tokens.text,
                ),
              ),
              contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
              content: SafeArea(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(bottom: inset),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Tu contraseña protege la base cifrada de Bitácora.',
                        style: TextStyle(color: context.tokens.mutedText),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: current,
                        obscureText: obscureCurrent,
                        decoration: InputDecoration(
                          labelText: 'Contraseña actual',
                          suffixIcon: IconButton(
                            tooltip: obscureCurrent ? 'Mostrar' : 'Ocultar',
                            onPressed: () => setLocal(
                              () => obscureCurrent = !obscureCurrent,
                            ),
                            icon: Icon(
                              obscureCurrent
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: next,
                        obscureText: obscureNext,
                        decoration: InputDecoration(
                          labelText: 'Nueva contraseña',
                          helperText: 'Mín. 8 caracteres, letra y número',
                          suffixIcon: IconButton(
                            tooltip: obscureNext ? 'Mostrar' : 'Ocultar',
                            onPressed: () =>
                                setLocal(() => obscureNext = !obscureNext),
                            icon: Icon(
                              obscureNext
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: next2,
                        obscureText: obscureConfirm,
                        decoration: InputDecoration(
                          labelText: 'Confirmar nueva',
                          suffixIcon: IconButton(
                            tooltip: obscureConfirm ? 'Mostrar' : 'Ocultar',
                            onPressed: () => setLocal(
                              () => obscureConfirm = !obscureConfirm,
                            ),
                            icon: Icon(
                              obscureConfirm
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () async {
                    if (next.text != next2.text) {
                      Navigator.pop(ctx, 'Las contraseñas no coinciden');
                      return;
                    }
                    final msg =
                        await ref.read(userAuthServiceProvider).changePassword(
                              current: current.text,
                              next: next.text,
                            );
                    if (ctx.mounted) Navigator.pop(ctx, msg ?? '');
                  },
                  child: const Text('Guardar'),
                ),
              ],
            );
          },
        );
      },
    );
    current.dispose();
    next.dispose();
    next2.dispose();
    if (!context.mounted) return;
    if (err == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err.isEmpty ? 'Contraseña actualizada' : err),
      ),
    );
  }
}

class _BioTile extends ConsumerStatefulWidget {
  @override
  ConsumerState<_BioTile> createState() => _BioTileState();
}

class _BioTileState extends ConsumerState<_BioTile> {
  bool? _enabled;
  bool _available = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final avail = await ref.read(biometricServiceProvider).available();
    final en = await ref.read(userAuthServiceProvider).isBiometricEnabled();
    if (mounted) {
      setState(() {
        _available = avail;
        _enabled = en;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) return const SizedBox.shrink();
    final t = context.tokens;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: t.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: t.cardBorder),
      ),
      child: SwitchListTile.adaptive(
        secondary: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: t.chipFill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.fingerprint_rounded, color: t.accent),
        ),
        title: Text(
          'Huella o rostro',
          style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
        ),
        subtitle: Text(
          'Entrar sin escribir la contraseña',
          style: TextStyle(color: t.mutedText),
        ),
        value: _enabled ?? false,
        onChanged: (v) async {
          await ref.read(authControllerProvider.notifier).setBiometricEnabled(v);
          setState(() => _enabled = v);
        },
      ),
    );
  }
}
