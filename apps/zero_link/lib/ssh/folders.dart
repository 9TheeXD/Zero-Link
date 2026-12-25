import 'dart:io';

import 'package:flutter/services.dart';

/// Folders outside this app that the owner of an iPhone or iPad opened for it. `Folders.swift` keeps the
/// right to them.
abstract final class Folders {
  static const _channel = MethodChannel('zero_link/folders');

  /// By the path, with the name to show.
  static Future<Map<String, String>> list() async => {
    for (final [path as String, name as String]
        in await _channel.invokeListMethod<List<Object?>>('list') ?? const [])
      path: name,
  };

  /// Lets the owner choose one. Null for none.
  static Future<String?> add() => _channel.invokeMethod<String>('add');

  /// The folder itself stays as it is.
  static Future<void> remove(String path) =>
      _channel.invokeMethod<void>('remove', path);

  /// Waits until all of [path] is on this device and not only in a cloud.
  static Future<void> fetch(String path) async {
    if (!Platform.isIOS) return;
    try {
      await _channel.invokeMethod<void>('fetch', path);
    } on PlatformException catch (e) {
      throw NotHere(e.message);
    }
  }
}

class NotHere implements Exception {
  const NotHere(this.why);

  final String? why;

  static const sentence = 'This is only in the cloud and could not be fetched';

  @override
  String toString() => '$sentence\n${why ?? ''}';
}
