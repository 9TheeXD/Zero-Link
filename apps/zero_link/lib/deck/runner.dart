import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../l10n/l10n.dart';
import '../src/rust/api/deck.dart';
import '../src/rust/api/system.dart';
import 'deck.dart';

class _Stopped implements Exception {
  const _Stopped();
}

/// Why something was not done, for whoever pressed.
class DeckFailure implements Exception {
  const DeckFailure(this.why);

  final String why;

  @override
  String toString() => why;
}

class _Run {
  _Run(this.button);

  static int _runs = 0;

  final int id = ++_runs;
  final DeckButton button;
  final stopped = Completer<void>();
}

/// Does what the buttons say on a linked computer, one act after the other.
class DeckRunner extends ChangeNotifier {
  DeckRunner({
    required this.peer,
    required this.agrees,
    required this.goTo,
    required this.nameOf,
  });

  final Peer peer;

  /// Asks before what loses work.
  final Future<bool> Function(PowerAction action) agrees;

  /// False when there is no such page.
  final bool Function(String page) goTo;
  final String Function(Permission) nameOf;
  late L10n l10n;

  final _runs = <_Run>[];

  bool runs(DeckButton button) => _runs.any((r) => r.button == button);
  bool get canStop => _runs.any((run) => run.button.isLong);

  /// Null when it was done, or stopped.
  Future<String?> press(DeckButton button) async {
    if (button.isLong && runs(button)) return null;
    final run = _Run(button);
    _runs.add(run);
    notifyListeners();
    try {
      for (final act in button.acts) {
        await _do(act, run);
      }
    } on _Stopped {
      // As it was asked to.
    } catch (e) {
      return errorText(e);
    } finally {
      _runs.remove(run);
      if (!_disposed) notifyListeners();
    }
    return null;
  }

  void stop() {
    for (final run in [..._runs]) {
      if (run.stopped.isCompleted) continue;
      run.stopped.complete();
      if (run.button.isLong) stopScript(run: run.id);
    }
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }

  /// What the computer does not allow of it, in one line.
  String? missing(Set<Permission> needs) {
    final not = needs.where((need) => !peer.allowed.has(need));
    return not.isEmpty
        ? null
        : l10n.deckNotAllowed(peer.name, not.map(nameOf).join(', '));
  }

  Future<void> _do(DeckAct act, _Run run) async {
    if (run.stopped.isCompleted) throw const _Stopped();
    // Only to say why. The computer checks for itself.
    if (act.kind != Do.script) {
      if (missing(act.needs) case final why?) throw DeckFailure(why);
    }
    final fingerprint = peer.fingerprint;
    final value = act.value;
    switch (act.kind) {
      case Do.keys:
        await pressKeys(fingerprint: fingerprint, usages: readKeys(value)!);
      case Do.text:
        await typeText(fingerprint: fingerprint, text: value);
      case Do.player:
        await pressPlayerKey(
          fingerprint: fingerprint,
          player: '',
          key: switch (value) {
            'next' => const PlayerKey.next(),
            'previous' => const PlayerKey.previous(),
            _ => const PlayerKey.playPause(),
          },
        );
      case Do.volume:
        final percent = int.tryParse(value);
        await changeVolume(
          fingerprint: fingerprint,
          program: act.extra,
          change: percent == null
              ? const VolumeChange.toggleMute()
              : value.startsWith(RegExp('[+-]'))
              ? VolumeChange.by(percent: percent)
              : VolumeChange.to(percent: percent),
        );
      case Do.power:
        final action = PowerAction.values.byName(value);
        if (!await agrees(action) || run.stopped.isCompleted) {
          throw const _Stopped();
        }
        await setPower(fingerprint: fingerprint, action: action);
      case Do.open:
        await openThere(
          fingerprint: fingerprint,
          what: value,
          arguments: act.extra,
        );
      case Do.page:
        if (!goTo(value)) throw DeckFailure(l10n.deckNoPage(value));
      case Do.wait:
        await _wait(double.parse(value), run);
      case Do.script:
        final failure = await runScript(
          run: run.id,
          fingerprint: fingerprint,
          script: value,
          act: (json) => _fromScript(json, run),
        );
        if (failure != null) throw DeckFailure(scriptError(l10n, failure));
    }
  }

  Future<void> _wait(double seconds, _Run run) async {
    final over = Completer<void>();
    final timer = Timer(
      Duration(milliseconds: (seconds * 1000).round()),
      over.complete,
    );
    await Future.any([over.future, run.stopped.future]);
    timer.cancel();
  }

  /// Why not, or nothing once it is done.
  Future<String> _fromScript(String json, _Run run) async {
    try {
      await _do(DeckAct.read(jsonDecode(json)), run);
      return '';
    } on _Stopped {
      // It was stopped, or its owner said no, and the rest was for after that.
      if (!run.stopped.isCompleted) run.stopped.complete();
      stopScript(run: run.id);
      return 'stopped';
    } on DeckRefused catch (e) {
      return refusalText(l10n, e);
    } catch (e) {
      return errorText(e);
    }
  }
}

String scriptError(L10n l10n, ScriptFailure failure) => switch (failure.line) {
  final line? => l10n.scriptLine(line, failure.why),
  null => failure.why,
};

String refusalText(L10n l10n, DeckRefused refused) => switch (refused.why) {
  Refusal.notOne => l10n.deckNotOne,
  Refusal.tooBig => l10n.deckTooBig,
  Refusal.unknownAct => l10n.deckUnknownAct(refused.what),
  Refusal.wrongAct => l10n.deckWrongAct(refused.what),
  Refusal.samePage => l10n.deckSamePage(refused.what),
};
