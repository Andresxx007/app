import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../app/theme.dart';

class AcercaScreen extends StatefulWidget {
  const AcercaScreen({super.key});

  @override
  State<AcercaScreen> createState() => _AcercaScreenState();
}

class _AcercaScreenState extends State<AcercaScreen> {
  String _version = '…';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (!mounted) return;
      setState(() => _version = '${info.version} (${info.buildNumber})');
    }).catchError((_) {
      if (mounted) setState(() => _version = '1.0.0');
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Acerca de')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                'assets/brand/logo.jpg',
                width: 96,
                height: 96,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Bitácora',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 4),
          const Text(
            'Tu dinero, tu tiempo, tu historia',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.tealDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Versión $_version',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          Text(
            'Finanzas, agenda, notas e inversiones offline. Sin permiso de internet en la versión de instalación. Hecha para uso personal en Bolivia (BOB/USD, FX dual).',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          _tip(
            context,
            dark,
            Icons.alarm_rounded,
            'Xiaomi / HyperOS',
            'En Más → Salud de alarmas activa alarmas exactas y desactiva optimización de batería para que suenen los recordatorios.',
          ),
          _tip(
            context,
            dark,
            Icons.backup_outlined,
            'Respaldo',
            'Exporta de vez en cuando. El archivo .db no incluye tu PIN.',
          ),
          _tip(
            context,
            dark,
            Icons.mic_rounded,
            'Notas de voz',
            'Se guarda solo el texto. La calidad depende del motor de Google en el teléfono.',
          ),
        ],
      ),
    );
  }

  Widget _tip(
    BuildContext context,
    bool dark,
    IconData icon,
    String title,
    String body,
  ) {
    final tokens = context.tokens;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: tokens.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.45),
        ),
      ),
      child: ListTile(
        leading: Icon(icon, color: tokens.accent),
        title: Text(title),
        subtitle: Text(body),
      ),
    );
  }
}
