import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'l10n/l10n.dart';

/// Keeps a phone or tablet linked while the app is not on its screen: Android by a foreground
/// service, iOS by an audio session without sound. A silent notification says what goes on.
class Background {
  static const _channel = MethodChannel('zero_link/background');

  (bool, bool, String, String, String)? _told;

  /// When the owner ends it all from the notification.
  set onDisconnect(VoidCallback disconnect) =>
      _channel.setMethodCallHandler((_) async => disconnect());

  /// For permission to show the notification. The link works without it.
  static void ask() => _channel.invokeMethod<void>('ask').ignore();

  void update(
    L10n l10n, {
    required bool stay,
    required bool hidden,
    required String title,
    required String text,
    required String stop,
  }) {
    final told = (stay, hidden, title, text, stop);
    if (_told == told) return;
    _told = told;
    _channel.invokeMethod<void>('update', {
      'stay': stay,
      'hidden': hidden,
      'title': title,
      'text': text,
      'stopSharing': stop,
      'disconnect': l10n.disconnect,
      'channel': l10n.linksChannel,
    }).ignore();
  }

  /// Above other apps, that files wait for an answer. Null when they do not any more.
  void offer(L10n l10n, (String, String)? notice) =>
      _channel.invokeMethod<void>('offer', {
        'title': notice?.$1,
        'text': notice?.$2,
        'channel': l10n.offersChannel,
      }).ignore();

  static L10n l10nFor(String? language) => lookupL10n(
    language != null
        ? Locale(language)
        : basicLocaleListResolution(
            WidgetsBinding.instance.platformDispatcher.locales,
            L10n.supportedLocales,
          ),
  );
}
