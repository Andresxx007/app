import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../shared/widgets/soft_ui.dart';
import '../../shared/widgets/visible_text_field.dart';
import '../finanzas/providers.dart';
import '../hoy/close_day_tile.dart';
import 'module_settings.dart';

/// Perfil, seguridad y ajustes del usuario.
class MiCuentaScreen extends ConsumerWidget {
  const MiCuentaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final name = auth.displayName ?? 'Usuario';
    final user = auth.username ?? '—';
    final tokens = context.tokens;
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final activeAccounts =
        accounts.where((b) => !b.account.archived).length;
    final libretaOn =
        ref.watch(libretaModuleEnabledProvider).value ?? true;
    final garajeOn =
        ref.watch(garajeModuleEnabledProvider).value ?? true;

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom + 72,
        ),
        children: [
          SoftAmbientBackground(
            colors: tokens.heroGradient.length >= 2
                ? tokens.heroGradient
                : [tokens.accent, tokens.accent],
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Mi cuenta',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        color: AppColors.heroText,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.heroText.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: AppColors.heroText.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 30,
                            backgroundColor:
                                AppColors.heroText.withValues(alpha: 0.22),
                            child: Text(
                              name.isEmpty ? '?' : name[0].toUpperCase(),
                              style: const TextStyle(
                                color: AppColors.heroText,
                                fontSize: 26,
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
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '@$user',
                                  style: TextStyle(
                                    color: AppColors.heroMuted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        AppColors.cyan.withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    'Privado · en este teléfono',
                                    style: TextStyle(
                                      color: AppColors.heroText,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Material(
                            color: AppColors.heroText.withValues(alpha: 0.18),
                            shape: const CircleBorder(),
                            child: IconButton(
                              tooltip: 'Editar nombre',
                              onPressed: () => _editName(context, ref, name),
                              icon: const Icon(
                                Icons.edit_rounded,
                                color: AppColors.heroText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(
              children: [
                SoftStatChip(
                  value: '$activeAccounts',
                  label: activeAccounts == 1 ? 'Cuenta' : 'Cuentas',
                ),
                const SizedBox(width: 10),
                SoftStatChip(
                  value: libretaOn || garajeOn ? 'On' : 'Off',
                  label: 'Módulos',
                ),
                const SizedBox(width: 10),
                const SoftStatChip(
                  value: 'Local',
                  label: 'Sin nube',
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SoftSectionLabel(
                  'Perfil',
                  subtitle: 'Cómo te reconocemos en Bitácora',
                ),
                _SettingsGroup(
                  children: [
                    _SettingsRow(
                      icon: Icons.badge_outlined,
                      title: 'Editar nombre',
                      subtitle: 'Saludo en el resumen y al entrar',
                      onTap: () => _editName(context, ref, name),
                    ),
                  ],
                ),
                SoftSectionLabel(
                  'Seguridad y acceso',
                  subtitle: 'Protegé tus datos en este teléfono',
                ),
                _SettingsGroup(
                  children: [
                    _SettingsRow(
                      icon: Icons.password_rounded,
                      title: 'Cambiar contraseña',
                      subtitle: 'Actualiza tu acceso',
                      onTap: () => _changePassword(context, ref),
                    ),
                    const _BioRow(),
                    _SettingsRow(
                      icon: Icons.privacy_tip_outlined,
                      title: 'Privacidad y bloqueo',
                      subtitle: 'Capturas y bloqueo de pantalla',
                      onTap: () => context.push('/ajustes/privacidad'),
                    ),
                    _SettingsRow(
                      icon: Icons.lock_outline_rounded,
                      title: 'Cerrar sesión / bloquear',
                      subtitle: 'Pide usuario y contraseña otra vez',
                      onTap: () =>
                          ref.read(authControllerProvider.notifier).lock(),
                      destructive: true,
                    ),
                  ],
                ),
                SoftSectionLabel(
                  'Mis finanzas',
                  subtitle: 'Cuentas, categorías y tipo de cambio',
                ),
                _SettingsGroup(
                  children: [
                    _SettingsRow(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'Cuentas y tarjetas',
                      subtitle: 'Crear, editar o archivar',
                      onTap: () => context.push('/cuentas'),
                    ),
                    _SettingsRow(
                      icon: Icons.category_outlined,
                      title: 'Categorías',
                      subtitle: 'Gastos e ingresos',
                      onTap: () => context.push('/cuenta/categorias'),
                    ),
                    _SettingsRow(
                      icon: Icons.currency_exchange_rounded,
                      title: 'Tipo de cambio',
                      subtitle: 'Oficial y paralelo (Bs / USD)',
                      onTap: () => context.push('/ajustes/tipo-cambio'),
                    ),
                    _SettingsRow(
                      icon: Icons.savings_rounded,
                      title: 'Mi plata',
                      subtitle: 'Plan del mes y ahorros',
                      onTap: () => context.push('/mi-plata'),
                    ),
                  ],
                ),
                SoftSectionLabel(
                  'Parámetros de finanzas',
                  subtitle: 'Herramientas y reportes opcionales',
                ),
                _SettingsGroup(
                  children: [
                    _SettingsRow(
                      icon: Icons.folder_copy_outlined,
                      title: 'Espacios',
                      subtitle: 'Personal, negocio u otros',
                      onTap: () => context.push('/cuenta/espacios'),
                    ),
                    _SettingsRow(
                      icon: Icons.attach_money_rounded,
                      title: 'Dólares',
                      subtitle: 'Libro de costo y ganancia',
                      onTap: () => context.push('/dolares'),
                    ),
                    _SettingsRow(
                      icon: Icons.show_chart_rounded,
                      title: 'Inversiones',
                      subtitle: 'Portafolio y patrimonio',
                      onTap: () => context.push('/inversiones'),
                    ),
                    _SettingsRow(
                      icon: Icons.insights_rounded,
                      title: 'Reportes',
                      subtitle: 'Gastos, flujo y patrimonio',
                      onTap: () => context.push('/reportes'),
                    ),
                    _SettingsRow(
                      icon: Icons.shopping_bag_outlined,
                      title: 'Compras planificadas',
                      subtitle: 'Metas de ahorro hacia una compra',
                      onTap: () => context.push('/compras'),
                    ),
                  ],
                ),
                SoftSectionLabel(
                  'Módulos',
                  subtitle: 'Activá o abrí lo que usás',
                ),
                _SettingsGroup(
                  children: [
                    _SettingsRow(
                      icon: Icons.extension_outlined,
                      title: 'Activar o desactivar',
                      subtitle: 'Libreta y Garaje',
                      onTap: () => context.push('/cuenta/modulos'),
                    ),
                    if (libretaOn)
                      _SettingsRow(
                        icon: Icons.menu_book_rounded,
                        title: 'Libreta',
                        subtitle: 'Listas de compra y fiados',
                        onTap: () => context.push('/cuenta/libreta'),
                      ),
                    if (garajeOn)
                      _SettingsRow(
                        icon: Icons.directions_car_outlined,
                        title: 'Garaje',
                        subtitle: 'Combustible y mantenimiento',
                        onTap: () => context.push('/cuenta/garaje'),
                      ),
                    _SettingsRow(
                      icon: Icons.groups_outlined,
                      title: 'Pasanaku',
                      subtitle: 'Cuotas, turno y cobro',
                      onTap: () => context.push('/cuenta/pasanaku'),
                    ),
                    _SettingsRow(
                      icon: Icons.diversity_3_rounded,
                      title: 'Grupos',
                      subtitle: 'Gastos compartidos (experimental)',
                      onTap: () => context.push('/cuenta/grupos'),
                    ),
                  ],
                ),
                SoftSectionLabel(
                  'Apariencia',
                  subtitle: 'Tema, colores y atajos del resumen',
                ),
                _SettingsGroup(
                  children: [
                    _SettingsRow(
                      icon: Icons.palette_outlined,
                      title: 'Personalizar',
                      subtitle: 'Tema, colores y acciones rápidas',
                      onTap: () => context.push('/cuenta/personalizar'),
                    ),
                  ],
                ),
                SoftSectionLabel(
                  'Avisos',
                  subtitle: 'Recordatorios del día a día',
                ),
                const CloseDaySettingsTile(),
                SoftSectionLabel(
                  'Datos y sistema',
                  subtitle: 'Respaldo, alarmas y versión',
                ),
                _SettingsGroup(
                  children: [
                    _SettingsRow(
                      icon: Icons.backup_outlined,
                      title: 'Respaldo',
                      subtitle: 'Exportar e importar datos',
                      onTap: () => context.push('/ajustes/respaldo'),
                    ),
                    _SettingsRow(
                      icon: Icons.phonelink_setup_rounded,
                      title: 'Salud de alarmas',
                      subtitle: 'Permisos y prueba en el Poco',
                      onTap: () => context.push('/ajustes/salud-alarmas'),
                    ),
                    _SettingsRow(
                      icon: Icons.info_outline_rounded,
                      title: 'Acerca de',
                      subtitle: 'Versión y tips',
                      onTap: () => context.push('/ajustes/acerca'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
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
                  VisibleTextField(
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
                      const SizedBox(height: 14),
                      VisibleTextField(
                        controller: current,
                        obscureText: obscureCurrent,
                        decoration: InputDecoration(
                          labelText: 'Contraseña actual',
                          suffixIcon: IconButton(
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
                      const SizedBox(height: 10),
                      VisibleTextField(
                        controller: next,
                        obscureText: obscureNext,
                        decoration: InputDecoration(
                          labelText: 'Nueva contraseña',
                          suffixIcon: IconButton(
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
                      const SizedBox(height: 10),
                      VisibleTextField(
                        controller: next2,
                        obscureText: obscureConfirm,
                        decoration: InputDecoration(
                          labelText: 'Repetir nueva',
                          suffixIcon: IconButton(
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
                    final msg = await ref
                        .read(userAuthServiceProvider)
                        .changePassword(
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

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: tokens.cardBorder),
            boxShadow: [
              BoxShadow(
                color: tokens.text.withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(height: 1, color: tokens.cardBorder),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final tint = destructive ? tokens.expense : tokens.accent;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: tint, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: destructive ? tokens.expense : tokens.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: tokens.mutedText,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: tokens.mutedText),
          ],
        ),
      ),
    );
  }
}

class _BioRow extends ConsumerStatefulWidget {
  const _BioRow();

  @override
  ConsumerState<_BioRow> createState() => _BioRowState();
}

class _BioRowState extends ConsumerState<_BioRow> {
  bool? _enabled;
  bool _available = false;
  var _loaded = false;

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
        _loaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ready = _loaded && _available;
    return SwitchListTile.adaptive(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      secondary: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: t.accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(Icons.fingerprint_rounded, color: t.accent, size: 22),
      ),
      title: Text(
        'Huella o rostro',
        style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
      ),
      subtitle: Text(
        ready
            ? 'Entrar sin escribir la contraseña'
            : 'No disponible en este teléfono',
        style: TextStyle(color: t.mutedText, fontSize: 12.5),
      ),
      value: ready && (_enabled ?? false),
      onChanged: !ready
          ? null
          : (v) async {
              await ref
                  .read(authControllerProvider.notifier)
                  .setBiometricEnabled(v);
              setState(() => _enabled = v);
            },
    );
  }
}
