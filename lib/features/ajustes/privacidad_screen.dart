import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/security/lock_timeout.dart';
import '../../core/security/secure_screen.dart';

class PrivacidadScreen extends ConsumerStatefulWidget {
  const PrivacidadScreen({super.key});

  @override
  ConsumerState<PrivacidadScreen> createState() => _PrivacidadScreenState();
}

class _PrivacidadScreenState extends ConsumerState<PrivacidadScreen> {
  bool? _secure;
  LockTimeout _timeout = LockTimeout.defaultValue;
  var _loading = true;
  Map<String, String> _snap = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await SecureScreen.isEnabled();
    final snap = await ref.read(userAuthServiceProvider).securitySnapshot();
    final timeout = await LockTimeout.load();
    if (!mounted) return;
    setState(() {
      _timeout = timeout;
      _secure = v;
      _snap = snap;
      _loading = false;
    });
  }

  Future<void> _toggle(bool value) async {
    setState(() => _secure = value);
    await SecureScreen.setEnabled(value);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          value
              ? 'Capturas y vista previa bloqueadas'
              : 'Puedes capturar pantalla otra vez',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = dark ? const Color(0xFF0A3366) : Colors.white;
    final accent = dark ? AppColors.teal : AppColors.royal;

    return Scaffold(
      appBar: AppBar(title: const Text('Privacidad y seguridad')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                _card(
                  context,
                  color: cardColor,
                  child: Row(
                    children: [
                      Icon(Icons.phonelink_lock_rounded, color: accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Bitácora es offline-first: tus datos viven en este '
                          'teléfono. No enviamos finanzas ni contraseñas a '
                          'ningún servidor.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(
                    Icons.screenshot_monitor_outlined,
                    color: accent,
                  ),
                  title: const Text('Bloquear capturas'),
                  subtitle: const Text(
                    'FLAG_SECURE: oculta la app en recientes y evita screenshots',
                  ),
                  value: _secure ?? true,
                  onChanged: _toggle,
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.lock_clock_outlined, color: accent),
                  title: const Text('Bloquear al salir de la app'),
                  subtitle: Text(
                    'Pide la contraseña si pasas más de este tiempo fuera: '
                    '${_timeout.label.toLowerCase()}.',
                  ),
                  trailing: DropdownButton<LockTimeout>(
                    value: _timeout,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final t in LockTimeout.values)
                        DropdownMenuItem(value: t, child: Text(t.label)),
                    ],
                    onChanged: (t) async {
                      if (t == null) return;
                      setState(() => _timeout = t);
                      await LockTimeout.save(t);
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Protecciones activas',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                _card(
                  context,
                  color: cardColor,
                  child: Column(
                    children: [
                      _row('Contraseña', _snap['hash'] ?? '—'),
                      const Divider(height: 20),
                      _row('Almacenamiento', _snap['storage'] ?? '—'),
                      const Divider(height: 20),
                      _row('Biometría', _snap['biometric'] ?? '—'),
                      const Divider(height: 20),
                      _row('Anti fuerza bruta', _snap['lockout'] ?? '—'),
                      const Divider(height: 20),
                      _row('Backup Android', 'Desactivado / excluye datos'),
                      const Divider(height: 20),
                      _row('Base de datos', 'SQLCipher (cifrada en el teléfono)'),
                      const Divider(height: 20),
                      _row(
                        'Internet',
                        'Solo si pulsas «Consultar BCB» en Tipo de cambio. '
                            'Sin servidor propio ni envío de tus datos.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Política de privacidad',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                _card(
                  context,
                  color: cardColor,
                  child: const Text(
                    'Responsable: el desarrollador de Bitácora (uso personal / '
                    'publicación en Google Play).\n\n'
                    '1. Datos que tratamos\n'
                    'Solo en el dispositivo: perfil local (nombre, usuario), '
                    'hash de contraseña/PIN, movimientos, cuentas, notas, '
                    'agenda e inversiones que tú registres. No hay cuenta en '
                    'la nube ni identificadores publicitarios.\n\n'
                    '2. Finalidad\n'
                    'Gestionar tu bitácora financiera y personal offline.\n\n'
                    '3. Cesiones\n'
                    'No compartimos datos con terceros. El micrófono solo se '
                    'usa si activas dictado (speech-to-text del sistema). '
                    'La app solo usa Internet si pulsas «Consultar BCB» para '
                    'leer el tipo de cambio oficial publicado; no envía '
                    'ninguno de tus datos.\n\n'
                    '4. Conservación\n'
                    'Hasta que desinstales la app o borres datos. Los '
                    'respaldos (cifrados con tu código de recuperación) los '
                    'controlas tú: se guardan en la carpeta que elijas.\n\n'
                    '5. Seguridad (resumen técnico)\n'
                    'PBKDF2-HMAC-SHA256, Android Keystore, SQLCipher '
                    '(base de datos cifrada en reposo), FLAG_SECURE '
                    'opcional, R8/ProGuard en release, sin backup automático '
                    'de la base de datos.\n\n'
                    '6. Derechos\n'
                    'Puedes exportar/borrar tus datos desde Respaldo o '
                    'desinstalando la app.\n\n'
                    'Contacto: indica tu correo en Play Console '
                    '(Data safety / Privacy policy URL).',
                    style: TextStyle(height: 1.45),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'No protege frente a fotos con otra cámara. En algunos '
                  'Xiaomi la vista previa de recientes puede mostrar un frame '
                  'genérico.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
    );
  }

  Widget _card(
    BuildContext context, {
    required Color color,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: color,
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.45),
        ),
      ),
      child: child,
    );
  }

  Widget _row(String k, String v) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            k,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(child: Text(v)),
      ],
    );
  }
}
