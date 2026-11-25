import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backup/recovery_code.dart';
import 'backup/recovery_store.dart';
import 'db/database.dart';
import 'security/biometric_service.dart';
import 'security/pin_service.dart';
import 'security/user_auth_service.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final pinServiceProvider = Provider<PinService>((ref) => PinService());

final userAuthServiceProvider =
    Provider<UserAuthService>((ref) => UserAuthService());

final biometricServiceProvider =
    Provider<BiometricService>((ref) => BiometricService());

final recoveryStoreProvider = Provider<RecoveryStore>((ref) => RecoveryStore());

enum AuthPhase { splash, needsSetup, locked, unlocked, dbError }

class AuthState {
  const AuthState({
    required this.phase,
    this.lockUntil,
    this.failMessage,
    this.displayName,
    this.username,
    this.recoveryPending = false,
  });

  final AuthPhase phase;
  final DateTime? lockUntil;
  final String? failMessage;
  final String? displayName;
  final String? username;

  /// Hay un código de recuperación que el usuario aún no confirmó haber anotado.
  final bool recoveryPending;

  AuthState copyWith({
    AuthPhase? phase,
    DateTime? lockUntil,
    String? failMessage,
    String? displayName,
    String? username,
    bool? recoveryPending,
    bool clearFail = false,
    bool clearLockUntil = false,
  }) {
    return AuthState(
      phase: phase ?? this.phase,
      lockUntil: clearLockUntil ? null : (lockUntil ?? this.lockUntil),
      failMessage: clearFail ? null : (failMessage ?? this.failMessage),
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      recoveryPending: recoveryPending ?? this.recoveryPending,
    );
  }
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState(phase: AuthPhase.splash);

  UserAuthService get _user => ref.read(userAuthServiceProvider);
  PinService get _pin => ref.read(pinServiceProvider);
  BiometricService get _bio => ref.read(biometricServiceProvider);

  Future<void> _loadProfile(AuthPhase phase) async {
    final name = await _user.displayName();
    final user = await _user.username();
    var pending = false;
    if (phase == AuthPhase.unlocked) {
      try {
        pending = await ref.read(recoveryStoreProvider).isPending();
      } catch (_) {}
    }
    state = AuthState(
      phase: phase,
      displayName: name,
      username: user,
      lockUntil: state.lockUntil,
      failMessage: state.failMessage,
      recoveryPending: pending,
    );
  }

  /// Crea el código de recuperación si todavía no hay uno. Con un código ya
  /// restaurado desde un respaldo no se genera otro.
  Future<void> _ensureRecoveryCode() async {
    final store = ref.read(recoveryStoreProvider);
    if (await store.hasCode()) return;
    await store.saveCode(generateRecoveryCode(), acked: false);
  }

  /// Para quien ya tenía cuenta: genera el código desde Respaldo y obliga a
  /// confirmarlo (la pantalla del código se abre sola).
  Future<void> createRecoveryCodeForExistingAccount() async {
    await _ensureRecoveryCode();
    state = state.copyWith(
      recoveryPending: await ref.read(recoveryStoreProvider).isPending(),
    );
  }

  /// El usuario escribió los últimos 4 caracteres: ya puede continuar.
  Future<void> confirmRecoveryCode() async {
    await ref.read(recoveryStoreProvider).markAcked();
    state = state.copyWith(recoveryPending: false);
  }

  Future<void> bootstrap() async {
    try {
      // Fuerza apertura + migraciones Drift; falla visible si la DB está rota.
      await ref.read(databaseProvider).customSelect('SELECT 1').get();
      final hasAccount = await _user.hasAccount();
      if (hasAccount) {
        await _loadProfile(AuthPhase.locked);
        final lockUntil = await _user.passwordLockUntil();
        if (lockUntil != null) {
          final secs = lockUntil.difference(DateTime.now()).inSeconds;
          state = state.copyWith(
            lockUntil: lockUntil,
            failMessage: secs > 0
                ? 'Demasiados intentos. Espera $secs s.'
                : state.failMessage,
          );
        }
        return;
      }
      // Migración: PIN antiguo sin cuenta usuario/contraseña.
      if (await _pin.hasPin()) {
        state = const AuthState(
          phase: AuthPhase.needsSetup,
          failMessage:
              'Actualiza tu acceso: crea usuario y contraseña. Tus datos locales se conservan.',
        );
        return;
      }
      state = const AuthState(phase: AuthPhase.needsSetup);
    } catch (e) {
      // Nunca dejar splash infinito ni permitir registro sobre DB rota.
      state = AuthState(
        phase: AuthPhase.dbError,
        failMessage:
            'No se pudo abrir la base cifrada. Restaura un respaldo portable '
            'o vuelve a intentarlo.',
      );
    }
  }

  Future<String?> register({
    required String displayName,
    required String username,
    required String password,
    bool enableBiometric = false,
    String? pin,
  }) async {
    if (state.phase == AuthPhase.dbError) {
      return 'La base de datos no está disponible. Restaura un respaldo primero.';
    }
    try {
      await ref.read(databaseProvider).customSelect('SELECT 1').get();
    } catch (_) {
      state = AuthState(
        phase: AuthPhase.dbError,
        failMessage: 'La base de datos no responde. Restaura un respaldo.',
      );
      return 'La base de datos no está disponible. Restaura un respaldo primero.';
    }
    final err = await _user.register(
      displayName: displayName,
      username: username,
      password: password,
    );
    if (err != null) return err;

    if (pin != null && pin.length >= 4) {
      await _pin.setPin(pin);
    }
    if (enableBiometric && await _bio.available()) {
      await _user.setBiometricEnabled(true);
      await _pin.setBiometricEnabled(true);
    }
    try {
      await _ensureRecoveryCode();
    } catch (_) {
      // Sin Keystore no hay código: Respaldo permite crearlo después.
    }
    await _loadProfile(AuthPhase.unlocked);
    return null;
  }

  Future<bool> unlockWithPassword({
    required String username,
    required String password,
  }) async {
    final result =
        await _user.verifyPassword(username: username, password: password);
    if (result == null) {
      await _loadProfile(AuthPhase.unlocked);
      return true;
    }
    if (result > 0) {
      state = AuthState(
        phase: AuthPhase.locked,
        displayName: state.displayName,
        username: state.username,
        lockUntil: DateTime.now().add(Duration(seconds: result)),
        failMessage: 'Demasiados intentos. Espera $result s.',
      );
    } else {
      state = state.copyWith(
        phase: AuthPhase.locked,
        failMessage: 'Usuario o contraseña incorrectos',
      );
    }
    return false;
  }

  Future<bool> unlockWithBiometric() async {
    final enabled = await _user.isBiometricEnabled();
    if (!enabled) return false;
    final lockedSecs = await _user.passwordLockSecondsRemaining();
    if (lockedSecs != null) {
      state = AuthState(
        phase: AuthPhase.locked,
        displayName: state.displayName,
        username: state.username,
        lockUntil: DateTime.now().add(Duration(seconds: lockedSecs)),
        failMessage: 'Demasiados intentos. Espera $lockedSecs s.',
      );
      return false;
    }
    final ok = await _bio.authenticate();
    if (ok) {
      await _loadProfile(AuthPhase.unlocked);
    }
    return ok;
  }

  Future<bool> biometricAvailableAndEnabled() async {
    final enabled = await _user.isBiometricEnabled();
    if (!enabled) return false;
    return _bio.available();
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    await _user.setBiometricEnabled(enabled);
    await _pin.setBiometricEnabled(enabled);
  }

  Future<void> refreshProfile() async {
    final name = await _user.displayName();
    final user = await _user.username();
    state = state.copyWith(displayName: name, username: user);
  }

  void lock() {
    if (state.phase == AuthPhase.unlocked) {
      state = AuthState(
        phase: AuthPhase.locked,
        displayName: state.displayName,
        username: state.username,
      );
    }
  }

  void clearFailMessage() {
    state = state.copyWith(clearFail: true);
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

final hideBalancesProvider =
    NotifierProvider<HideBalancesNotifier, bool>(HideBalancesNotifier.new);

class HideBalancesNotifier extends Notifier<bool> {
  @override
  bool build() {
    Future.microtask(_load);
    return false;
  }

  Future<void> _load() async {
    state = await ref.read(userAuthServiceProvider).hideBalances();
  }

  Future<void> toggle() async {
    final next = !state;
    await ref.read(userAuthServiceProvider).setHideBalances(next);
    state = next;
  }

  Future<void> setValue(bool hide) async {
    await ref.read(userAuthServiceProvider).setHideBalances(hide);
    state = hide;
  }
}
