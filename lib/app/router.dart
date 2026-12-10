import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../features/agenda/agenda_screen.dart';
import '../features/agenda/alarma_ring_screen.dart';
import '../features/agenda/evento_form_screen.dart';
import '../features/ajustes/acerca_screen.dart';
import '../features/ajustes/privacidad_screen.dart';
import '../features/ajustes/respaldo_screen.dart';
import '../features/ajustes/salud_alarmas_screen.dart';
import '../features/cuenta/categorias_screen.dart';
import '../features/cuenta/modulos_screen.dart';
import '../features/cuenta/personalizar_screen.dart';
import '../features/grupos/grupo_detail_screen.dart';
import '../features/grupos/grupo_join_screen.dart';
import '../features/grupos/grupos_list_screen.dart';
import '../features/dolares/dolares_screen.dart';
import '../features/espacios/espacios_screen.dart';
import '../features/pasanaku/pasanaku_detail_screen.dart';
import '../features/pasanaku/pasanaku_form_screen.dart';
import '../features/pasanaku/pasanaku_list_screen.dart';
import '../features/cuenta/mi_cuenta_screen.dart';
import '../features/garaje/document_form_screen.dart';
import '../features/garaje/fuel_fill_screen.dart';
import '../features/garaje/garaje_list_screen.dart';
import '../features/garaje/service_form_screen.dart';
import '../features/garaje/vehicle_detail_screen.dart';
import '../features/libreta/fiado_detail_screen.dart';
import '../features/libreta/libreta_screen.dart';
import '../features/libreta/lista_detail_screen.dart';
import '../features/search/search_screen.dart';
import '../features/finanzas/compras_screen.dart';
import '../features/finanzas/cuenta_detail_screen.dart';
import '../features/finanzas/cuenta_form_screen.dart';
import '../features/finanzas/cuentas_list_screen.dart';
import '../features/finanzas/dictado/dictation_logic.dart';
import '../features/finanzas/fx_settings_screen.dart';
import '../features/finanzas/inversion_detail_screen.dart';
import '../features/finanzas/inversion_form_screen.dart';
import '../features/finanzas/inversiones_screen.dart';
import '../features/finanzas/movimiento_form_screen.dart';
import '../features/finanzas/movimientos_list_screen.dart';
import '../features/finanzas/prestamo_detail_screen.dart';
import '../features/finanzas/prestamo_form_screen.dart';
import '../features/finanzas/prestamo_pago_screen.dart';
import '../features/finanzas/prestamos_historial_screen.dart';
import '../features/finanzas/prestamos_screen.dart';
import '../features/finanzas/recurrentes/recurrente_form_screen.dart';
import '../features/finanzas/recurrentes/recurrentes_screen.dart';
import '../features/finanzas/reportes_screen.dart';
import '../features/finanzas/resumen_screen.dart';
import '../features/finanzas/transfer_screen.dart';
import '../features/home/home_shell.dart';
import '../features/hoy/cierre_screen.dart';
import '../features/hoy/hoy_screen.dart';
import '../features/mi_plata/mi_plata_screen.dart';
import '../features/lock/db_error_screen.dart';
import '../features/lock/login_screen.dart';
import '../features/lock/recovery_code_screen.dart';
import '../features/lock/register_screen.dart';
import '../features/notas/dictafono_screen.dart';
import '../features/notas/nota_escribir_screen.dart';
import '../features/notas/notas_screen.dart';
import '../features/splash/splash_screen.dart';

final _rootKey = GlobalKey<NavigatorState>();

Widget _badId() => const Scaffold(
      body: Center(child: Text('Enlace inválido')),
    );

int? _routeId(GoRouterState state) =>
    int.tryParse(state.pathParameters['id'] ?? '');

class RouterRefresh extends ChangeNotifier {
  void ping() => notifyListeners();
}

final routerRefreshProvider = Provider<RouterRefresh>((ref) {
  final refresh = RouterRefresh();
  ref.listen<AuthState>(authControllerProvider, (previous, next) {
    refresh.ping();
  });
  return refresh;
});

final goRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ref.watch(routerRefreshProvider);

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;

      switch (auth.phase) {
        case AuthPhase.splash:
          // Alarmas a pantalla completa no deben quedar atrapadas en splash.
          if (loc == '/splash' || loc == '/alarma') return null;
          return '/splash';
        case AuthPhase.needsSetup:
          if (loc == '/setup' || loc == '/alarma') return null;
          return '/setup';
        case AuthPhase.dbError:
          if (loc == '/recuperar' || loc == '/alarma') return null;
          return '/recuperar';
        case AuthPhase.locked:
          if (loc == '/lock' || loc == '/alarma') return null;
          return '/lock';
        case AuthPhase.unlocked:
          if (loc == '/alarma') return null;
          // Código de recuperación sin confirmar: no se puede avanzar.
          if (auth.recoveryPending) {
            return loc == '/codigo' ? null : '/codigo';
          }
          if (loc == '/splash' ||
              loc == '/setup' ||
              loc == '/lock' ||
              loc == '/recuperar' ||
              loc == '/codigo') {
            return '/resumen';
          }
          return null;
      }
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/setup',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/recuperar',
        builder: (context, state) => const DbErrorScreen(),
      ),
      GoRoute(
        path: '/lock',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/codigo',
        builder: (context, state) => const RecoveryCodeScreen(),
      ),
      GoRoute(
        path: '/alarma',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is! AlarmSettings) return const AlarmaRecoverScreen();
          return AlarmaRingScreen(settings: extra);
        },
      ),
      GoRoute(
        path: '/ajustes/salud-alarmas',
        builder: (context, state) => const SaludAlarmasScreen(),
      ),
      GoRoute(
        path: '/ajustes/respaldo',
        builder: (context, state) => const RespaldoScreen(),
      ),
      GoRoute(
        path: '/ajustes/privacidad',
        builder: (context, state) => const PrivacidadScreen(),
      ),
      GoRoute(
        path: '/ajustes/acerca',
        builder: (context, state) => const AcercaScreen(),
      ),
      GoRoute(
        path: '/buscar',
        builder: (context, state) => SearchScreen(
          scope: state.uri.queryParameters['scope'],
        ),
      ),
      GoRoute(
        path: '/notas/dictar',
        builder: (context, state) {
          final id = int.tryParse(state.uri.queryParameters['id'] ?? '');
          return DictafonoScreen(noteId: id);
        },
      ),
      GoRoute(
        path: '/notas/escribir',
        builder: (context, state) => const NotaEscribirScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            HomeShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/resumen',
              builder: (context, state) => const ResumenScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/prestamos',
              builder: (context, state) => const PrestamosScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/agenda',
              builder: (context, state) => const AgendaScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/notas',
              builder: (context, state) => const NotasScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/mi-cuenta',
              builder: (context, state) => const MiCuentaScreen(),
            ),
          ]),
        ],
      ),
      GoRoute(
        path: '/cuentas',
        builder: (context, state) => const CuentasListScreen(),
      ),
      GoRoute(
        path: '/cuentas/nueva',
        builder: (context, state) => const CuentaFormScreen(),
      ),
      GoRoute(
        path: '/cuentas/:id',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return CuentaDetailScreen(accountId: id);
        },
      ),
      GoRoute(
        path: '/movimientos',
        builder: (context, state) => const MovimientosListScreen(),
      ),
      GoRoute(
        path: '/movimientos/nuevo',
        builder: (context, state) {
          final kind = state.uri.queryParameters['kind'] ?? 'expense';
          final accountId = int.tryParse(
            state.uri.queryParameters['accountId'] ?? '',
          );
          return MovimientoFormScreen(
            initialKind: kind,
            initialAccountId: accountId,
          );
        },
      ),
      GoRoute(
        path: '/movimientos/editar/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return _badId();
          return MovimientoFormScreen(editId: id);
        },
      ),
      GoRoute(
        path: '/transferir',
        builder: (context, state) => TransferScreen(
          prefill: state.extra is TransferPrefill
              ? state.extra! as TransferPrefill
              : null,
        ),
      ),
      GoRoute(
        path: '/ajustes/tipo-cambio',
        builder: (context, state) => const FxSettingsScreen(),
      ),
      GoRoute(
        path: '/dolares',
        builder: (context, state) => const DolaresScreen(),
      ),
      GoRoute(
        path: '/mi-plata',
        builder: (context, state) {
          final tab = state.uri.queryParameters['tab'];
          final initial = tab == 'ahorros' ? 1 : 0;
          return MiPlataScreen(initialTab: initial);
        },
      ),
      GoRoute(
        path: '/cuenta/espacios',
        builder: (context, state) => const EspaciosScreen(),
      ),
      GoRoute(
        path: '/cuenta/pasanaku',
        builder: (context, state) => const PasanakuListScreen(),
      ),
      GoRoute(
        path: '/cuenta/pasanaku/nuevo',
        builder: (context, state) => const PasanakuFormScreen(),
      ),
      GoRoute(
        path: '/cuenta/pasanaku/:id',
        builder: (context, state) => PasanakuDetailScreen(
          groupId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/cuenta/categorias',
        builder: (context, state) => const CategoriasScreen(),
      ),
      GoRoute(
        path: '/cuenta/personalizar',
        builder: (context, state) => const PersonalizarScreen(),
      ),
      GoRoute(
        path: '/cuenta/modulos',
        builder: (context, state) => const ModulosScreen(),
      ),
      GoRoute(
        path: '/cuenta/grupos',
        builder: (context, state) => const GruposListScreen(),
      ),
      GoRoute(
        path: '/cuenta/grupos/unirse',
        builder: (context, state) => const GrupoJoinScreen(),
      ),
      GoRoute(
        path: '/cuenta/grupos/:id',
        builder: (context, state) => GrupoDetailScreen(
          groupId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/cuenta/libreta',
        builder: (context, state) => const LibretaScreen(),
      ),
      GoRoute(
        path: '/cuenta/libreta/lista/:id',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return ListaDetailScreen(listId: id);
        },
      ),
      GoRoute(
        path: '/cuenta/libreta/lista/:id/terminar',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return TerminarListaScreen(listId: id);
        },
      ),
      GoRoute(
        path: '/cuenta/libreta/fiado/:id',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return FiadoDetailScreen(tabId: id);
        },
      ),
      GoRoute(
        path: '/cuenta/garaje',
        builder: (context, state) => const GarajeListScreen(),
      ),
      GoRoute(
        path: '/cuenta/garaje/:id',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return VehicleDetailScreen(vehicleId: id);
        },
      ),
      GoRoute(
        path: '/cuenta/garaje/:id/carga',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          final extra = state.extra;
          int? prefill;
          if (extra is int) {
            prefill = extra;
          } else if (extra is Map && extra['prefillCents'] is int) {
            prefill = extra['prefillCents'] as int;
          }
          return FuelFillScreen(vehicleId: id, prefillCents: prefill);
        },
      ),
      GoRoute(
        path: '/cuenta/garaje/:id/servicio',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          final taskRaw = state.uri.queryParameters['task'];
          final taskId = taskRaw == null ? null : int.tryParse(taskRaw);
          return ServiceFormScreen(vehicleId: id, taskId: taskId);
        },
      ),
      GoRoute(
        path: '/cuenta/garaje/:id/documento',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return DocumentFormScreen(vehicleId: id);
        },
      ),
      GoRoute(
        path: '/cuenta/garaje/:id/documento/:docId',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          final docId = int.tryParse(state.pathParameters['docId'] ?? '');
          if (docId == null) return _badId();
          return DocumentFormScreen(vehicleId: id, documentId: docId);
        },
      ),
      GoRoute(
        path: '/compras',
        builder: (context, state) => const ComprasScreen(),
      ),
      GoRoute(
        path: '/inversiones',
        builder: (context, state) => const InversionesScreen(),
      ),
      GoRoute(
        path: '/inversiones/nueva',
        builder: (context, state) => const InversionFormScreen(),
      ),
      GoRoute(
        path: '/inversiones/:id',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return InversionDetailScreen(investmentId: id);
        },
      ),
      GoRoute(
        path: '/reportes',
        builder: (context, state) => const ReportesScreen(),
      ),
      GoRoute(
        path: '/hoy',
        builder: (context, state) => const HoyScreen(),
      ),
      GoRoute(
        path: '/cierre',
        builder: (context, state) => const CierreScreen(),
      ),
      GoRoute(
        path: '/recurrentes',
        builder: (context, state) => const RecurrentesScreen(),
      ),
      GoRoute(
        path: '/recurrentes/nuevo',
        builder: (context, state) => const RecurrenteFormScreen(),
      ),
      GoRoute(
        path: '/recurrentes/:id',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return RecurrenteFormScreen(editId: id);
        },
      ),
      GoRoute(
        path: '/agenda/nuevo',
        builder: (context, state) {
          final dayRaw = state.uri.queryParameters['day'];
          final day = dayRaw != null ? DateTime.tryParse(dayRaw) : null;
          return EventoFormScreen(initialDay: day);
        },
      ),
      GoRoute(
        path: '/agenda/:id',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return EventoFormScreen(eventId: id);
        },
      ),
      GoRoute(
        path: '/prestamos/nuevo',
        builder: (context, state) => PrestamoFormScreen(
          prefill:
              state.extra is LoanPrefill ? state.extra! as LoanPrefill : null,
        ),
      ),
      GoRoute(
        path: '/prestamos/historial',
        builder: (context, state) => const PrestamosHistorialScreen(),
      ),
      GoRoute(
        path: '/prestamos/:id/pago',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return PrestamoPagoScreen(loanId: id);
        },
      ),
      GoRoute(
        path: '/prestamos/:id',
        builder: (context, state) {
          final id = _routeId(state);
          if (id == null) return _badId();
          return PrestamoDetailScreen(loanId: id);
        },
      ),
    ],
  );
});
