import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../captura/diagnostic_strip.dart';
import '../recibos/lost_photo.dart';
import '../recibos/receipt_providers.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  StatefulNavigationShell get navigationShell => widget.navigationShell;

  @override
  void initState() {
    super.initState();
    // Limpia fotos de recibos que quedaron sin movimiento (por ejemplo, tras
    // borrar una cuenta). Si falla, no pasa nada: se reintenta la próxima vez.
    Future<void>(() async {
      try {
        await ref.read(receiptRepositoryProvider).purgeOrphans();
      } catch (_) {}
    });
    // Si Android cerró la app con la cámara abierta, ofrece la foto que quedó.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) recoverLostPhoto(context, ref);
    });
  }

  void _goBranch(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Aviso visible mientras el modo diagnóstico esté encendido.
          const DiagnosticStrip(margin: EdgeInsets.fromLTRB(12, 0, 12, 6)),
          NavigationBar(
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: _goBranch,
            height: 72 + (bottom > 0 ? 0 : 0),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.account_balance_wallet_outlined),
                selectedIcon: Icon(Icons.account_balance_wallet_rounded),
                label: 'Resumen',
              ),
              NavigationDestination(
                icon: Icon(Icons.handshake_outlined),
                selectedIcon: Icon(Icons.handshake_rounded),
                label: 'Préstamos',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month_rounded),
                label: 'Agenda',
              ),
              NavigationDestination(
                icon: Icon(Icons.mic_none_rounded),
                selectedIcon: Icon(Icons.mic_rounded),
                label: 'Notas',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Mi cuenta',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
