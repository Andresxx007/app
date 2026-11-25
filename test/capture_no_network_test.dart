import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regla del proyecto: INTERNET es solo para el botón del BCB. Nada de la
/// captura automática puede tener código de red. Este test falla si aparece.

/// Señales de red en código Dart.
final _dartNetwork = RegExp(
  r'(package:(http|dio|web_socket_channel|chopper|retrofit)\b'
  r'|\bHttpClient\b|\bWebSocket\b|\bRawSocket\b|\bSocket\.connect\b'
  r'|\bNetworkImage\b|\bUri\.(https?|parse)\(\s*.?https?:)',
);

/// Señales de red en código Kotlin/Java.
final _nativeNetwork = RegExp(
  r'(java\.net\.|javax\.net\.|\bokhttp|\bretrofit|\bHttpURLConnection\b'
  r'|\bHttpsURLConnection\b|\bURLConnection\b|\bSocket\(|\bServerSocket\b'
  r'|android\.net\.|ConnectivityManager|\bvolley\b|\bWebView\b|https?://)',
  caseSensitive: false,
);

List<String> _offenders(Directory dir, String ext, RegExp pattern) {
  if (!dir.existsSync()) return ['(falta la carpeta ${dir.path})'];
  final out = <String>[];
  for (final f in dir.listSync(recursive: true).whereType<File>()) {
    if (!f.path.endsWith(ext)) continue;
    final lines = f.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      if (pattern.hasMatch(lines[i])) {
        out.add('${f.path}:${i + 1}: ${lines[i].trim()}');
      }
    }
  }
  return out;
}

void main() {
  test('el vigilante detecta código de red (prueba del propio test)', () {
    expect(_dartNetwork.hasMatch("import 'package:http/http.dart';"), isTrue);
    expect(_dartNetwork.hasMatch('final c = HttpClient();'), isTrue);
    expect(_nativeNetwork.hasMatch('import java.net.URL'), isTrue);
    expect(_nativeNetwork.hasMatch('val c = OkHttpClient()'), isTrue);
    expect(_nativeNetwork.hasMatch('fetch("https://x.com")'), isTrue);
    expect(_dartNetwork.hasMatch("import 'dart:async';"), isFalse);
    expect(_nativeNetwork.hasMatch('import android.content.Context'), isFalse);
  });

  test('lib/core/capture/ no tiene código de red', () {
    expect(
      _offenders(Directory('lib/core/capture'), '.dart', _dartNetwork),
      isEmpty,
    );
  });

  test('las pantallas de captura no tienen código de red', () {
    expect(
      _offenders(Directory('lib/features/captura'), '.dart', _dartNetwork),
      isEmpty,
    );
  });

  test('el paquete nativo capture/ no tiene código de red', () {
    expect(
      _offenders(
        Directory('android/app/src/main/kotlin/bo/jose/bitacora/capture'),
        '.kt',
        _nativeNetwork,
      ),
      isEmpty,
    );
  });

  test('el manifest no añade permisos para el servicio de captura', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    // Solo INTERNET (botón del BCB) está permitido entre los de red.
    final perms = RegExp(r'<uses-permission android:name="([^"]+)"')
        .allMatches(manifest)
        .map((m) => m.group(1)!)
        .toSet();
    expect(perms, isNot(contains('android.permission.QUERY_ALL_PACKAGES')));
    expect(
      perms,
      isNot(contains('android.permission.BIND_NOTIFICATION_LISTENER_SERVICE')),
    );
    expect(manifest, contains('.capture.CaptureListenerService'));
    expect(
      manifest,
      contains('android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"'),
    );
  });
}
