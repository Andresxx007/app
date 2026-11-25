import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../security/lock_timeout.dart';

/// Abre el menú de compartir del teléfono con un texto. Nunca envía nada solo
/// y no usa ninguna API de WhatsApp: el usuario elige la aplicación y envía.
abstract class TextSharer {
  Future<void> share(String text, {String? subject});
}

class SystemTextSharer implements TextSharer {
  const SystemTextSharer();

  @override
  Future<void> share(String text, {String? subject}) async {
    await ExternalActivity.run(
      () => SharePlus.instance.share(ShareParams(text: text, subject: subject)),
    );
  }
}

final textSharerProvider = Provider<TextSharer>(
  (ref) => const SystemTextSharer(),
);
