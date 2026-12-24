import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../cards.dart';
import '../l10n/l10n.dart';
import '../src/rust/api/system.dart';
import '../ssh/files.dart' show formatSize;
import '../widgets.dart';

/// What a paired device offers as a computer: the page below, or waking it.
class ComputerSection extends StatelessWidget {
  const ComputerSection({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    if (peer.status == PeerStatus.connected &&
        (peer.allowed.media || peer.allowed.system)) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FilledButton.tonalIcon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ComputerPage(state: state, peer: peer),
            ),
          ),
          icon: const Icon(Icons.tune),
          label: Text(l10n.computerOpen),
        ),
      );
    }
    // iOS lets only apps send broadcasts that Apple gave an entitlement, which none without a paid
    // account gets.
    if (peer.status != PeerStatus.disconnected ||
        !peer.wakes ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.tonalIcon(
            onPressed: () => _wake(context, l10n),
            icon: const Icon(Icons.power_settings_new),
            label: Text(l10n.wake),
          ),
          const SizedBox(height: 6),
          Text(l10n.wakeHow, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  Future<void> _wake(BuildContext context, L10n l10n) async {
    final messenger = ScaffoldMessenger.of(context);
    var said = l10n.wakeSent(peer.name);
    try {
      await wake(fingerprint: peer.fingerprint);
    } catch (_) {
      said = l10n.wakeFailed;
    }
    messenger.showSnackBar(SnackBar(content: Text(said)));
  }
}

/// Media, volumes, load and power of a linked computer, whichever its owner allows. The computer
/// tells them only while this is open.
class ComputerPage extends StatefulWidget {
  const ComputerPage({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  @override
  State<ComputerPage> createState() => _ComputerPageState();
}

class _ComputerPageState extends State<ComputerPage> {
  late final _media = _Watch(watchMedia, _changed, _ended);
  late final _system = _Watch(watchSystem, _changed, _ended);
  late final AppLifecycleListener _lifecycle;
  Timer? _retry;
  bool _hidden = false;

  Peer get _peer => widget.peer;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_sync);
    _lifecycle = AppLifecycleListener(
      onHide: () => _show(false),
      onShow: () => _show(true),
    );
    _sync();
  }

  @override
  void dispose() {
    widget.state.removeListener(_sync);
    _lifecycle.dispose();
    _retry?.cancel();
    _media.stop();
    _system.stop();
    super.dispose();
  }

  void _show(bool shown) {
    _hidden = !shown;
    _sync();
  }

  void _changed() => setState(() {});

  /// Perhaps for another reason than those of [_sync], so it is worth another try.
  void _ended() {
    _changed();
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 2), _sync);
  }

  void _sync() {
    final on = !_hidden && _peer.status == PeerStatus.connected;
    _media.keep(_peer.fingerprint, on && _peer.allowed.media);
    _system.keep(_peer.fingerprint, on && _peer.allowed.system);
    _changed();
  }

  /// Says so when the computer did not do it.
  Future<bool> _do(Future<void> command) async {
    final l10n = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await command;
      return true;
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('${l10n.computerFailed(_peer.name)}\n${errorText(e)}'),
        ),
      );
      return false;
    }
  }

  Future<void> _power(PowerAction action) async {
    final l10n = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final question = switch (action) {
      PowerAction.lock || PowerAction.sleep => null,
      PowerAction.restart => l10n.powerRestartAsk(_peer.name),
      PowerAction.shutDown => l10n.powerOffAsk(_peer.name),
    };
    if (question != null) {
      final sure = await confirmDelete(
        context,
        question,
        l10n.powerAskHow,
        action: _named(l10n, action).$1,
      );
      if (!sure) return;
    }
    final done = setPower(fingerprint: _peer.fingerprint, action: action);
    if (await _do(done)) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.commandSent(_peer.name))),
      );
    }
  }

  static (String, IconData) _named(L10n l10n, PowerAction action) =>
      switch (action) {
        PowerAction.lock => (l10n.powerLock, Icons.lock_outline),
        PowerAction.sleep => (l10n.powerSleep, Icons.bedtime_outlined),
        PowerAction.restart => (l10n.powerRestart, Icons.restart_alt),
        PowerAction.shutDown => (l10n.powerOff, Icons.power_settings_new),
      };

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final connected = _peer.status == PeerStatus.connected;
    final media = connected && _peer.allowed.media;
    final system = connected && _peer.allowed.system;
    return PanelPage(
      title: _peer.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!media && !system) Text(l10n.computerGone(_peer.name)),
          if (media) ...[
            SectionTitle(l10n.mediaTitle),
            if (_media.value case final value?)
              ..._mediaParts(l10n, value)
            else
              const LinearProgressIndicator(),
          ],
          if (system) ...[
            SectionTitle(l10n.loadTitle),
            if (_system.value case final value?) ...[
              _Load(value),
              SectionTitle(l10n.powerTitle),
              if (value.can.isEmpty) Text(l10n.powerNone),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final action in value.can)
                    if (_named(l10n, action) case (final name, final icon))
                      FilledButton.tonalIcon(
                        onPressed: () => _power(action),
                        icon: Icon(icon),
                        label: Text(name),
                      ),
                ],
              ),
            ] else
              const LinearProgressIndicator(),
          ],
        ],
      ),
    );
  }

  List<Widget> _mediaParts(L10n l10n, MediaState media) => [
    if (media.players.isEmpty) Text(l10n.nothingPlays),
    for (final player in media.players)
      _PlayerCard(
        key: ValueKey('player ${player.id}'),
        player: player,
        press: (key) => _do(
          pressPlayerKey(
            fingerprint: _peer.fingerprint,
            player: player.id,
            key: key,
          ),
        ),
      ),
    const SizedBox(height: 16),
    if (media.main == null) Text(l10n.volumeNone),
    for (final (name, volume) in [
      if (media.main case final main?) (l10n.volumeMain, main),
      for (final program in media.programs)
        (program.name.isEmpty ? l10n.volumeSystem : program.name, program),
    ])
      _VolumeRow(
        key: ValueKey('volume ${volume.id}'),
        name: name,
        volume: volume,
        change: (change) => _do(
          changeVolume(
            fingerprint: _peer.fingerprint,
            program: volume.id,
            change: change,
          ),
        ),
      ),
  ];
}

/// The newest of what a computer tells, for as long as it is wanted.
class _Watch<T> {
  _Watch(this._open, this._onChange, this._onEnd);

  final Stream<T> Function({required String fingerprint}) _open;
  final VoidCallback _onChange, _onEnd;
  StreamSubscription<T>? _events;
  T? value;

  void keep(String fingerprint, bool wanted) {
    if (!wanted) return stop();
    _events ??= _open(fingerprint: fingerprint).listen(
      (now) {
        value = now;
        _onChange();
      },
      onError: (_) {},
      onDone: () {
        stop();
        _onEnd();
      },
    );
  }

  void stop() {
    _events?.cancel();
    _events = null;
    value = null;
  }
}

/// A slider that follows the computer, except while a finger or its last word is ahead of it.
class _FollowingSlider extends StatefulWidget {
  const _FollowingSlider({
    required this.label,
    required this.value,
    required this.max,
    required this.format,
    required this.send,
    this.live = false,
  });

  final String label;
  final int value, max;
  final String Function(int) format;

  /// Null while it cannot be moved.
  final Future<bool> Function(int)? send;

  /// Sends on the way, too, one after the other.
  final bool live;

  @override
  State<_FollowingSlider> createState() => _FollowingSliderState();
}

class _FollowingSliderState extends State<_FollowingSlider> {
  int? _own;
  int? _next;
  bool _moving = false, _sending = false;

  @override
  void didUpdateWidget(_FollowingSlider old) {
    super.didUpdateWidget(old);
    if (!_moving && !_sending) _own = null;
  }

  Future<void> _send(int value) async {
    _next = value;
    if (_sending) return;
    _sending = true;
    while (_next != null) {
      final now = _next!;
      _next = null;
      // Where it was, if the computer did not take it.
      if (!await widget.send!(now) && mounted) setState(() => _own = null);
    }
    _sending = false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final max = widget.max;
    final value = (_own ?? widget.value).clamp(0, max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(widget.label, style: theme.textTheme.bodyMedium),
            Text(
              widget.format(_own ?? widget.value),
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Semantics(
          label: widget.label,
          child: Slider(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            value: value.toDouble(),
            max: max.toDouble(),
            semanticFormatterCallback: (value) => widget.format(value.round()),
            onChangeStart: (_) => _moving = true,
            onChanged: widget.send == null
                ? null
                : (value) {
                    setState(() => _own = value.round());
                    if (widget.live) _send(value.round());
                  },
            onChangeEnd: (value) {
              _moving = false;
              _send(value.round());
            },
          ),
        ),
      ],
    );
  }
}

class _VolumeRow extends StatelessWidget {
  const _VolumeRow({
    super.key,
    required this.name,
    required this.volume,
    required this.change,
  });

  final String name;
  final Volume volume;
  final Future<bool> Function(VolumeChange) change;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final muted = volume.muted;
    return Row(
      children: [
        IconButton(
          onPressed: () => change(VolumeChange.mute(muted: !muted)),
          tooltip: muted ? l10n.unmute(name) : l10n.mute(name),
          color: muted ? Theme.of(context).colorScheme.error : null,
          icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: _FollowingSlider(
            label: name,
            value: volume.percent,
            max: 100,
            format: (percent) => '$percent%',
            live: true,
            send: (percent) => change(VolumeChange.to(percent: percent)),
          ),
        ),
      ],
    );
  }
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({super.key, required this.player, required this.press});

  final Player player;
  final Future<bool> Function(PlayerKey) press;

  static String _time(int millis) {
    final time = Duration(milliseconds: millis);
    String two(int n) => '$n'.padLeft(2, '0');
    final rest = '${two(time.inMinutes % 60)}:${two(time.inSeconds % 60)}';
    return time.inHours == 0 ? rest : '${time.inHours}:$rest';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final Player(:title, :artist, :name, :playing, :length) = player;
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.isEmpty ? name : title,
              style: text.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              [
                if (artist.isNotEmpty) artist,
                if (title.isNotEmpty) name,
              ].join(' · '),
              style: text.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            if (length > 0)
              _FollowingSlider(
                label: l10n.playPosition,
                value: player.position,
                max: length,
                format: (at) => '${_time(at)} / ${_time(length)}',
                send: player.canSeek
                    ? (to) => press(PlayerKey.seek(to: to))
                    : null,
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: player.canPrevious
                      ? () => press(const PlayerKey.previous())
                      : null,
                  tooltip: l10n.previousTrack,
                  icon: const Icon(Icons.skip_previous),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: () => press(const PlayerKey.playPause()),
                  tooltip: playing ? l10n.pause : l10n.play,
                  iconSize: 32,
                  icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: player.canNext
                      ? () => press(const PlayerKey.next())
                      : null,
                  tooltip: l10n.nextTrack,
                  icon: const Icon(Icons.skip_next),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Load extends StatelessWidget {
  const _Load(this.system);

  final SystemState system;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final SystemState(:cpu, :gpu, :memoryUsed, :memoryTotal) = system;
    String? both(String first, int? a, String second, int? b) =>
        a == null || b == null
        ? null
        : '$first ${formatSize(a)}/s · $second ${formatSize(b)}/s';
    final heat = [
      for (final (name, celsius) in [
        (l10n.loadCpu, system.cpuHeat),
        (l10n.loadGpu, system.gpuHeat),
        (l10n.loadDisk, system.diskHeat),
        (l10n.loadBoard, system.otherHeat),
      ])
        if (celsius != null) '$name $celsius °C',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row(context, l10n.loadCpu, cpu == null ? null : '$cpu%', cpu),
        _row(context, l10n.loadGpu, gpu == null ? null : '$gpu%', gpu),
        _row(
          context,
          l10n.loadMemory,
          '${formatSize(memoryUsed)} / ${formatSize(memoryTotal)}',
          memoryTotal == 0 ? 0 : memoryUsed * 100 ~/ memoryTotal,
        ),
        _row(context, l10n.loadHeat, heat.isEmpty ? null : heat.join('\n')),
        _row(
          context,
          l10n.loadNetwork,
          both('↓', system.netDown, '↑', system.netUp),
        ),
        _row(
          context,
          l10n.loadDisk,
          both(
            l10n.loadRead,
            system.diskRead,
            l10n.loadWrite,
            system.diskWrite,
          ),
        ),
      ],
    );
  }

  static Widget _row(
    BuildContext context,
    String name,
    String? value, [
    int? percent,
  ]) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 16,
              children: [
                Text(name, style: text.bodyMedium),
                Text(
                  value ?? L10n.of(context).loadUnknown,
                  textAlign: TextAlign.end,
                  style: value == null
                      ? text.bodySmall
                      : text.bodyMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                ),
              ],
            ),
            if (percent != null)
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: LinearProgressIndicator(
                    value: percent / 100,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
