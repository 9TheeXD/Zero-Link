import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'android.dart';
import 'app_state.dart';
import 'l10n/l10n.dart';
import 'src/rust/api/notices.dart';
import 'widgets.dart';

/// Notifications of the linked devices that let this one read them. They are only here in memory,
/// and only while the two are linked. Rust shows them as this computer's own.
class Notices extends ChangeNotifier {
  Notices(this._state) {
    _state.addListener(_look);
  }

  static const _retry = Duration(seconds: 2);

  final AppState _state;

  /// By fingerprint, then by id.
  final _of = <String, Map<String, NoticeInfo>>{};
  final _watches = <String, StreamSubscription<NoticeEvent>>{};
  final _retries = <String, Timer>{};

  /// One that this computer showed was clicked.
  ValueChanged<Peer>? onOpened;

  /// Whether this device can read those of [peer] now.
  static bool canRead(Peer peer) =>
      peer.status == PeerStatus.connected &&
      peer.allowed.notices &&
      peer.minor >= 3;

  /// The newest first.
  List<NoticeInfo> of(Peer peer) =>
      [...?_of[peer.fingerprint]?.values]
        ..sort((a, b) => b.time.compareTo(a.time));

  void _look() {
    final read = {
      for (final peer in _state.peers.where(canRead)) peer.fingerprint: peer,
    };
    for (final fingerprint in _of.keys.toList()) {
      if (!read.containsKey(fingerprint)) _stop(fingerprint);
    }
    read.forEach((fingerprint, peer) {
      if (!_of.containsKey(fingerprint)) _watch(peer);
    });
  }

  void _watch(Peer peer) {
    final fingerprint = peer.fingerprint;
    final there = _of[fingerprint] = {};
    void again() => _retries[fingerprint] = Timer(_retry, () {
      _stop(fingerprint);
      _look();
    });
    _watches[fingerprint] = watchNotices(fingerprint: fingerprint).listen(
      (event) {
        switch (event) {
          case NoticeEvent_Shown(:final notice):
            there[notice.id] = notice;
          case NoticeEvent_Gone(:final id):
            there.remove(id);
          case NoticeEvent_Opened():
            return onOpened?.call(peer);
        }
        notifyListeners();
      },
      onError: (_) {},
      onDone: again,
    );
  }

  void _stop(String fingerprint) {
    _watches.remove(fingerprint)?.cancel();
    _retries.remove(fingerprint)?.cancel();
    if (_of.remove(fingerprint)?.isNotEmpty ?? false) notifyListeners();
  }

  @override
  void dispose() {
    _state.removeListener(_look);
    _of.keys.toList().forEach(_stop);
    super.dispose();
  }
}

/// The notifications of [peer].
class NoticesPage extends StatefulWidget {
  const NoticesPage({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  static final _open = <String>{};

  /// Unless it is there already, as for a second click on a notification.
  static void open(NavigatorState navigator, AppState state, Peer peer) {
    if (_open.contains(peer.fingerprint)) return;
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => NoticesPage(state: state, peer: peer),
      ),
    );
  }

  @override
  State<NoticesPage> createState() => _NoticesPageState();
}

class _NoticesPageState extends State<NoticesPage> {
  @override
  void initState() {
    super.initState();
    NoticesPage._open.add(widget.peer.fingerprint);
  }

  @override
  void dispose() {
    NoticesPage._open.remove(widget.peer.fingerprint);
    super.dispose();
  }

  Future<void> _do(Future<bool> Function() work) async {
    final failed = L10n.of(context).noticeFailed;
    final messenger = ScaffoldMessenger.of(context);
    final done = await work().onError((_, _) => false);
    if (!done) messenger.showSnackBar(SnackBar(content: Text(failed)));
  }

  Future<void> _answer(NoticeInfo notice) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _AnswerDialog(notice),
    );
    if (text == null || !mounted) return;
    final to = widget.peer.fingerprint;
    await _do(() => answerNotice(fingerprint: to, id: notice.id, text: text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final peer = widget.peer, state = widget.state;
    return PanelPage(
      title: l10n.noticesOf(peer.name),
      child: ListenableBuilder(
        listenable: Listenable.merge([state, state.notices]),
        builder: (context, _) {
          final notices = state.notices.of(peer);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!Notices.canRead(peer))
                Text(l10n.notConnected)
              else ...[
                if (notices.isEmpty) Text(l10n.noticesNone),
                if (!state.isMobile)
                  Text(
                    l10n.noticesHere,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
              const SizedBox(height: 8),
              for (final notice in notices) _notice(context, notice),
            ],
          );
        },
      ),
    );
  }

  Widget _notice(BuildContext context, NoticeInfo notice) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final time = DateTime.fromMillisecondsSinceEpoch(notice.time);
    final at = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(time));
    return Card(
      key: ValueKey(notice.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Image.memory(
                    notice.icon,
                    width: 20,
                    height: 20,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.notifications_outlined, size: 20),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('${notice.app} · $at', style: text.bodySmall),
                ),
                if (notice.canDismiss)
                  IconButton(
                    onPressed: () => _do(
                      () => dismissNotice(
                        fingerprint: widget.peer.fingerprint,
                        id: notice.id,
                      ),
                    ),
                    tooltip: l10n.noticeDismiss,
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            if (notice.title.isNotEmpty)
              Text(notice.title, style: text.titleSmall),
            if (notice.text.isNotEmpty) SelectableText(notice.text),
            if (notice.canAnswer)
              TextButton.icon(
                onPressed: () => _answer(notice),
                icon: const Icon(Icons.reply),
                label: Text(l10n.noticeAnswer),
              ),
          ],
        ),
      ),
    );
  }
}

class _AnswerDialog extends StatefulWidget {
  const _AnswerDialog(this.notice);

  final NoticeInfo notice;

  @override
  State<_AnswerDialog> createState() => _AnswerDialogState();
}

class _AnswerDialogState extends State<_AnswerDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final text = _text.text.trim();
    if (text.isNotEmpty) Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final notice = widget.notice;
    final to = notice.title.isEmpty ? notice.app : notice.title;
    return AlertDialog(
      title: Text(l10n.noticeAnswerTo(to)),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (notice.text.isNotEmpty) ...[
              Text(notice.text, maxLines: 6, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _text,
              autofocus: true,
              maxLength: 4000,
              buildCounter: (
                _, {
                required currentLength,
                required isFocused,
                maxLength,
              }) => null,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _send, child: Text(l10n.noticeSend)),
      ],
    );
  }
}

/// Below the switch for notifications: what Android has to allow, then which apps are left out.
class NoticesSetup extends StatefulWidget {
  const NoticesSetup({super.key});

  @override
  State<NoticesSetup> createState() => _NoticesSetupState();
}

class _NoticesSetupState extends State<NoticesSetup> {
  late final _lifecycle = AppLifecycleListener(onResume: _look);

  /// Null until it is known.
  bool? _done;
  bool _restricted = false;

  @override
  void initState() {
    super.initState();
    _lifecycle;
    _look();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final done = await AndroidSharing.canReadNotices();
    final restricted = await AndroidSharing.isRestricted();
    if (!mounted) return;
    setState(() {
      _done = done;
      _restricted = restricted;
    });
  }

  /// Google Play wants its owner to agree here before Android's page opens.
  Future<void> _open() async {
    final l10n = L10n.of(context);
    final agreed = await confirmDelete(
      context,
      l10n.noticesConsentTitle,
      l10n.noticesConsentBody,
      action: l10n.consentAgree,
    );
    if (agreed) await AndroidSharing.openNoticeSettings();
  }

  @override
  Widget build(BuildContext context) {
    final done = _done;
    if (done == null) return const SizedBox.shrink();
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!done) ...[
            Text(l10n.controlSetupTitle, style: text.titleSmall),
            const SizedBox(height: 4),
            Text(l10n.noticesSetupWhat, style: text.bodyMedium),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: _open,
              child: Text(l10n.controlSetupOpen),
            ),
            if (_restricted) ...[
              const SizedBox(height: 12),
              Text(l10n.controlRestricted, style: text.bodyMedium),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: AndroidSharing.openAppInfo,
                child: Text(l10n.openAppInfo),
              ),
            ],
            const SizedBox(height: 8),
          ],
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const NoticeAppsPage()),
            ),
            child: Text(l10n.noticesApps),
          ),
        ],
      ),
    );
  }
}

/// Which apps of this Android device linked devices see notifications of.
class NoticeAppsPage extends StatefulWidget {
  const NoticeAppsPage({super.key});

  @override
  State<NoticeAppsPage> createState() => _NoticeAppsPageState();
}

class _NoticeAppsPageState extends State<NoticeAppsPage> {
  List<NoticeApp>? _apps;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final apps = await AndroidSharing.noticeApps();
    apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if (mounted) setState(() => _apps = apps);
  }

  Future<void> _choose(NoticeApp app, bool on) async {
    await AndroidSharing.chooseNoticeApp(app.id, on);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final apps = _apps;
    final codes = apps?.where((app) => app.codes && !app.on).firstOrNull;
    return PanelPage(
      title: l10n.noticesApps,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.noticesAppsHow),
          if (codes != null) ...[
            const SizedBox(height: 8),
            Text(l10n.noticesSmsOff(codes.name)),
          ],
          const SizedBox(height: 8),
          if (apps == null)
            const Center(child: CircularProgressIndicator())
          else
            for (final app in apps)
              SwitchListTile(
                key: ValueKey(app.id),
                contentPadding: EdgeInsets.zero,
                title: Text(app.name),
                value: app.on,
                onChanged: (on) => _choose(app, on),
              ),
        ],
      ),
    );
  }
}

/// Opens the notifications of [peer] while this device may read them.
class NoticesButton extends StatelessWidget {
  const NoticesButton({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  @override
  Widget build(BuildContext context) => !Notices.canRead(peer)
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: FilledButton.tonalIcon(
            onPressed: () =>
                NoticesPage.open(Navigator.of(context), state, peer),
            icon: const Icon(Icons.notifications_outlined),
            label: Text(L10n.of(context).noticesTitle),
          ),
        );
}
