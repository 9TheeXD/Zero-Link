import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'android.dart';
import 'app_state.dart';
import 'background.dart';
import 'l10n/l10n.dart';
import 'src/rust/api/link.dart' show DeviceOs;
import 'src/rust/api/share.dart';
import 'src/rust/api/share.dart' as rust show sendClipboard;

bool isOver(TransferState state) => switch (state) {
  TransferState.asked || TransferState.running || TransferState.paused => false,
  _ => true,
};

/// Which files, in one line.
String filesTitle(L10n l10n, TransferInfo transfer) => transfer.count == 1
    ? transfer.names.first
    : l10n.filesAndMore(transfer.names.first, transfer.count - 1);

/// Files and what is copied, which linked devices give each other. Rust does the work.
class Sharing extends ChangeNotifier {
  Sharing(this._state);

  static const _channel = MethodChannel('zero_link/sharing');

  /// As many bytes as the other side takes.
  static const _maxText = 1 << 20, _maxPicture = 32 << 20;

  final AppState _state;

  /// By id, until they are closed. Those that nobody accepted here are not kept.
  final _transfers = <int, TransferInfo>{};
  final _answered = <int>{}, _closed = <int>{};

  /// By id, the copies that Android made of what is sent.
  final _copies = <int, List<String>>{};

  /// Where files arrive, if that is not a place that everybody knows.
  String? folder;

  /// Tells of a transfer that ended without its owner ending it here.
  ValueChanged<TransferInfo>? onEnded;

  StreamSubscription<ShareEvent>? _events;
  AppLifecycleListener? _lifecycle;

  /// Came while iOS did not let this app write it.
  VoidCallback? _held;
  bool _noticed = false, _watching = false;

  static bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  static bool get inFront => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed => true,
    _ => false,
  };

  Future<void> start() async {
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _held?.call();
        _held = null;
      },
    );
    if (_isAndroid) _state.addListener(_watch);
    try {
      _events = shareEvents(folder: await _findFolder()).listen(_onEvent);
    } catch (_) {
      // The rest of the app works without it, and senders hear that nobody can be asked.
    }
  }

  @override
  void dispose() {
    _state.removeListener(_watch);
    _events?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  /// Android tells of copies only while a device gets them by itself.
  void _watch() {
    final on = _state.peers.any(
      (peer) =>
          peer.status == PeerStatus.connected &&
          peer.granted.clipboard &&
          peer.allowed.clipboard,
    );
    if (on == _watching) return;
    _watching = on;
    AndroidSharing.watchClipboard(on).ignore();
  }

  Future<String> _findFolder() async {
    if (Platform.isIOS) return (await getApplicationDocumentsDirectory()).path;
    if (Platform.isAndroid) {
      final own = (await getExternalStorageDirectory())!.path;
      // Later ones have Downloads that this app may write to, and Rust uses them.
      final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      if (sdk < 29) folder = own;
      return own;
    }
    try {
      if (await getDownloadsDirectory() case final downloads?) {
        return downloads.path;
      }
    } catch (_) {
      // A desktop without folders of its own for each kind of file.
    }
    return '${Platform.environment['HOME']}/Downloads';
  }

  List<TransferInfo> of(Peer peer) => [
    for (final transfer in _transfers.values)
      if (transfer.fingerprint == peer.fingerprint && !_isQuestion(transfer))
        transfer,
  ];

  /// The next one to ask the owner of this device about.
  TransferInfo? get offer => _transfers.values
      .where((t) => _isQuestion(t) && !_answered.contains(t.id))
      .firstOrNull;

  bool isAsked(int id) => switch (_transfers[id]) {
    final transfer? => _isQuestion(transfer),
    null => false,
  };

  static bool _isQuestion(TransferInfo transfer) =>
      transfer.incoming && transfer.state == TransferState.asked;

  String nameOf(TransferInfo transfer) =>
      _state.peers
          .where((peer) => peer.fingerprint == transfer.fingerprint)
          .firstOrNull
          ?.name ??
      '';

  void _onEvent(ShareEvent event) {
    switch (event) {
      case ShareEvent_Transfer(:final transfer):
        _onTransfer(transfer);
      case ShareEvent_Text(:final text):
        _write(
          () =>
              (_isAndroid
                      ? AndroidSharing.writeText(text)
                      : Clipboard.setData(ClipboardData(text: text)))
                  .ignore(),
        );
      case ShareEvent_Picture(:final png):
        _write(() => _channel.invokeMethod<void>('writePicture', png).ignore());
    }
  }

  void _write(VoidCallback write) =>
      Platform.isIOS && !inFront ? _held = write : write();

  void _onTransfer(TransferInfo transfer) {
    if (_closed.contains(transfer.id)) return;
    final before = _transfers[transfer.id];
    final over = isOver(transfer.state);
    if (over) deleteCopies(_copies.remove(transfer.id));
    if (over && (before == null || _isQuestion(before))) {
      _transfers.remove(transfer.id);
    } else {
      _transfers[transfer.id] = transfer;
      if (over) onEnded?.call(transfer);
    }
    _notice(before == null && _isQuestion(transfer) ? transfer : null);
    notifyListeners();
  }

  /// Calls the owner of this device to [question] if the app is not in front.
  void _notice(TransferInfo? question) {
    final l10n = Background.l10nFor(_state.language);
    if (question != null && !inFront) {
      final title = l10n.offerTitle(nameOf(question));
      final text = l10n.offerNotice(filesTitle(l10n, question));
      if (_state.background case final background?) {
        _noticed = true;
        background.offer(l10n, (title, text));
      } else {
        callOwner(title: title, text: text).ignore();
      }
    } else if (_noticed && offer == null) {
      _noticed = false;
      _state.background?.offer(l10n, null);
    }
  }

  void answer(int id, bool accept) {
    _answered.add(id);
    answerFiles(id: id, accept: accept).ignore();
    notifyListeners();
  }

  /// Stops it if it still goes on, and takes it off the list.
  void close(TransferInfo transfer) {
    if (!isOver(transfer.state)) cancelFiles(id: transfer.id).ignore();
    _closed.add(transfer.id);
    _transfers.remove(transfer.id);
    deleteCopies(_copies.remove(transfer.id));
    notifyListeners();
  }

  /// Null when they are offered, else what is wrong.
  Future<String?> send(L10n l10n, Peer peer, List<String> paths) async {
    try {
      final id = await sendFiles(fingerprint: peer.fingerprint, paths: paths);
      _copies[id] = paths;
      return null;
    } catch (e) {
      deleteCopies(paths);
      final error = errorText(e);
      return error.startsWith('Too many files')
          ? l10n.tooManyFiles(1000)
          : '${l10n.shareUnreadable}\n$error';
    }
  }

  static Future<void> deleteCopies(List<String>? paths) async {
    if (paths == null || !Platform.isAndroid) return;
    try {
      final cache = (await getTemporaryDirectory()).path;
      for (final path in paths) {
        if (path.startsWith('$cache/')) await File(path).delete();
      }
    } catch (_) {
      // Android empties that folder when it needs the space.
    }
  }

  /// By hand, so only [peer] has to allow it. Says how it went.
  Future<String> sendClipboard(L10n l10n, Peer peer) async {
    if (!peer.allowed.clipboard) {
      return l10n.clipboardNotAllowed(
        peer.name,
        peer.os == DeviceOs.ios ? l10n.clipboardTitleIos : l10n.clipboardTitle,
      );
    }
    try {
      if (!_state.isMobile) {
        return switch (await rust.sendClipboard(
          fingerprint: peer.fingerprint,
        )) {
          ClipboardSent.sent => l10n.clipboardSent(peer.name),
          ClipboardSent.notSent => l10n.clipboardNotSent(peer.name),
          ClipboardSent.nothing => l10n.clipboardNothing,
          ClipboardSent.tooOld => l10n.sharingNeedsUpdate(peer.name),
        };
      }
      final copied = Platform.isAndroid
          ? await AndroidSharing.readClipboard()
          : (await Clipboard.getData(Clipboard.kTextPlain))?.text ??
                await _channel.invokeMethod<Object>('readPicture');
      if (copied is Uint8List && peer.minor < 3) {
        return l10n.sharingNeedsUpdate(peer.name);
      }
      if (copied is String && utf8.encode(copied).length > _maxText ||
          copied is Uint8List && copied.length > _maxPicture) {
        return l10n.clipboardTooLong;
      }
      final to = peer.fingerprint;
      final bool sent;
      switch (copied) {
        case final String text when text.isNotEmpty:
          sent = await sendText(fingerprint: to, text: text);
        case final Uint8List png:
          sent = await sendPicture(fingerprint: to, png: png);
        default:
          return l10n.clipboardEmpty;
      }
      return sent
          ? l10n.clipboardSent(peer.name)
          : l10n.clipboardNotSent(peer.name);
    } on PlatformException catch (e) {
      return switch (e.code) {
        'secret' => l10n.clipboardSecret,
        'large' => l10n.clipboardTooLong,
        _ => l10n.clipboardEmpty,
      };
    } catch (_) {
      return l10n.clipboardNotSent(peer.name);
    }
  }
}
