import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../widgets.dart';
import 'files.dart';
import 'folders.dart';
import 'hosts_page.dart';
import 'ssh.dart';

// shortcut: these are the sentences of core-ssh's messages.rs, matched as text; use an error enum once the bridge has one.
String explainSshFailure(L10n l10n, String error) =>
    switch (error.split('\n').first) {
      'No address was found for this SSH server' => l10n.sshNoAddress,
      'No answer from the SSH server' => l10n.sshNoAnswer,
      'Nothing listens for SSH at this address' => l10n.sshNotListening,
      'Could not connect to the SSH server' => l10n.sshCannotConnect,
      'The proxy could not reach the SSH server' => l10n.sshProxyRefused,
      'The SSH server refused the login' => l10n.sshLoginRefused,
      'The SSH connection was closed' => l10n.sshClosed,
      'The other side does not allow this' => l10n.sshNotAllowed,
      'The data of Zero Link on this device could not be read or saved' =>
        l10n.saveFailed,
      'These SSH settings cannot be used' => l10n.sshWrongSettings,
      'This SSH server needs a user name' => l10n.sshNoUser,
      'This device has no place to keep secrets' => l10n.sshNoKeystore,
      'The saved SSH servers cannot be opened with the key this device keeps' =>
        l10n.sshVaultLocked,
      'This is not a private key Zero Link can read' => l10n.sshBadKey,
      'This private key needs its passphrase' => l10n.sshKeyLocked,
      'The passphrase of this private key is wrong' => l10n.sshBadPassphrase,
      'This device could not start listening' => l10n.sshCannotListen,
      'The file or folder does not exist' => l10n.fileNotFound,
      'You may not open or change this file or folder' => l10n.fileDenied,
      alreadyExists => l10n.fileExists,
      otherDrive => l10n.fileOtherDrive,
      NotHere.sentence => l10n.fileNotHere,
      'This name cannot be used on this device' => l10n.fileBadName,
      'The file changed while it was copied' => l10n.fileChanged,
      'The other side could not do this with its files' => l10n.filesOther,
      'This device could not read or write its files' => l10n.filesHere,
      final other => l10n.linkFailed(other),
    };

/// One slim line above the terminal, in the terminal's own surroundings.
class StripBox extends StatelessWidget {
  const StripBox({super.key, required this.text, this.actions = const []});

  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.only(left: 14, right: 4),
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(text, style: theme.textTheme.bodyMedium),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// What happened to the connection, over output that stays readable. Empty while all is well.
class SessionStrip extends StatelessWidget {
  const SessionStrip({super.key, required this.session, required this.onClose});

  final SshLink session;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    switch (session.state) {
      case SshConnecting(:final address):
        return StripBox(text: l10n.sshConnecting(formatAddress(address)));
      case SshReconnecting(:final attempt, :final next):
        return _Seconds(
          until: next,
          builder: (left) => StripBox(
            text: left == null
                ? l10n.sshReconnectingNow(attempt)
                : l10n.sshReconnectingIn(attempt, left),
            actions: [
              TextButton(
                onPressed: left == null ? null : session.retry,
                child: Text(l10n.tryNow),
              ),
            ],
          ),
        );
      case SshEnded(:final code, :final error):
        return StripBox(
          text: error != null
              ? explainSshFailure(l10n, error)
              : code == null || code == 0
              ? l10n.sshEnded
              : l10n.sshEndedCode('$code'),
          actions: [
            TextButton(onPressed: session.retry, child: Text(l10n.reconnect)),
            TextButton(onPressed: onClose, child: Text(l10n.close)),
          ],
        );
      case SshConnected(answers: false):
        return StripBox(text: l10n.unsteady);
      case SshConnected() || SshAskTrust() || SshAskLogin():
        return const SizedBox.shrink();
    }
  }
}

/// Counts down to [until]; null once it is reached or there is nothing to wait for.
class _Seconds extends StatefulWidget {
  const _Seconds({required this.until, required this.builder});

  final DateTime? until;
  final Widget Function(int? left) builder;

  @override
  State<_Seconds> createState() => _SecondsState();
}

class _SecondsState extends State<_Seconds> {
  late final _timer = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.until?.difference(DateTime.now()).inMilliseconds;
    return widget.builder(
      left == null || left <= 0 ? null : (left / 1000).ceil(),
    );
  }
}

/// Takes the terminal's place while there is something to wait for, decide or fill in.
class SessionQuestion extends StatelessWidget {
  const SessionQuestion({
    super.key,
    required this.session,
    required this.onClose,
    this.inDialog = false,
  });

  /// Only as tall as it needs.
  final bool inDialog;

  final SshLink session;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    void escape() => switch (session.state) {
      SshAskTrust() => session.trust(false),
      SshAskLogin() => session.answer(null),
      _ => onClose(),
    };
    final question = Center(
      heightFactor: inDialog ? 1 : null,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  placeTile(session.place, size: 48),
                  const SizedBox(width: 14),
                  Expanded(child: Text(session.title, style: text.titleLarge)),
                ],
              ),
              const SizedBox(height: 20),
              ...switch (session.state) {
                SshAskTrust() && final ask => _trust(context, l10n, ask),
                SshAskLogin() && final ask => [
                  _LoginForm(key: ObjectKey(ask), session: session, ask: ask),
                ],
                SshEnded(:final error) => [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error == null
                          ? l10n.sshEnded
                          : explainSshFailure(l10n, error),
                      style: text.bodyLarge,
                    ),
                  ),
                  if (error != null && error.contains('\n')) ...[
                    const SizedBox(height: 8),
                    SelectableText(
                      error.split('\n').skip(1).join('\n'),
                      style: text.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 20),
                  _Buttons(
                    main: FilledButton(
                      autofocus: byKeyboard,
                      onPressed: session.retry,
                      child: Text(l10n.tryAgain),
                    ),
                    other: TextButton(
                      onPressed: onClose,
                      child: Text(l10n.close),
                    ),
                  ),
                ],
                final state => [
                  // For Esc. On the button, an Enter typed too early would cancel.
                  Focus(
                    autofocus: true,
                    skipTraversal: true,
                    child: Semantics(
                      liveRegion: true,
                      child: Text(switch (state) {
                        SshConnecting(:final address, :final through) =>
                          through.isEmpty
                              ? l10n.sshConnecting(formatAddress(address))
                              : l10n.sshConnectingVia(
                                  formatAddress(address),
                                  through.join(', '),
                                ),
                        _ => l10n.sshReconnectingNow(1),
                      }, style: text.bodyLarge),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!MediaQuery.disableAnimationsOf(context))
                    const LinearProgressIndicator(),
                  const SizedBox(height: 20),
                  _Buttons(
                    main: FilledButton.tonal(
                      onPressed: onClose,
                      child: Text(l10n.cancel),
                    ),
                  ),
                ],
              },
            ],
          ),
        ),
      ),
    );
    // Beside other terminals it must not take the focus from the one being typed in.
    return inDialog
        ? FormKeys(onEscape: escape, child: question)
        : EscapeKey(onEscape: escape, child: question);
  }

  List<Widget> _trust(BuildContext context, L10n l10n, SshAskTrust ask) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final address = formatAddress(ask.address);
    final changed = ask.known != null;
    Widget print(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodySmall),
          SelectableText(
            value,
            style: text.bodyMedium?.copyWith(fontFamily: 'Zero Link Mono'),
          ),
        ],
      ),
    );
    return [
      Semantics(
        liveRegion: true,
        child: Text(
          changed ? l10n.trustChanged(address) : l10n.trustNew(address),
          style: text.titleMedium?.copyWith(
            color: changed ? theme.colorScheme.error : null,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        changed ? l10n.trustChangedWhy : l10n.trustNewWhy,
        style: text.bodyMedium,
      ),
      if (ask.known case final known?) print(l10n.trustBefore, known),
      print(changed ? l10n.trustNow : l10n.trustKey, ask.fingerprint),
      const SizedBox(height: 24),
      if (changed)
        _Buttons(
          main: FilledButton(
            autofocus: byKeyboard,
            onPressed: () => session.trust(false),
            child: Text(l10n.trustRefuse),
          ),
          other: TextButton(
            onPressed: () => session.trust(true),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            child: Text(l10n.trustReplace),
          ),
        )
      else
        _Buttons(
          main: FilledButton(
            onPressed: () => session.trust(true),
            child: Text(l10n.trustAccept),
          ),
          other: TextButton(
            autofocus: byKeyboard,
            onPressed: () => session.trust(false),
            child: Text(l10n.cancel),
          ),
        ),
    ];
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons({required this.main, this.other});

  final Widget main;
  final Widget? other;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 4, children: [main, ?other]);
}

class _LoginForm extends StatefulWidget {
  const _LoginForm({super.key, required this.session, required this.ask});

  final SshLink session;
  final SshAskLogin ask;

  @override
  State<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<_LoginForm> {
  late final _answers = [
    for (final _ in widget.ask.questions) TextEditingController(),
  ];

  @override
  void dispose() {
    for (final answer in _answers) {
      answer.dispose();
    }
    super.dispose();
  }

  void _submit() =>
      widget.session.answer([for (final answer in _answers) answer.text]);

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final ask = widget.ask;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ask.wrong) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.sshWrong,
              style: text.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Text(l10n.sshAsks, style: text.titleMedium),
        for (final words in [ask.title, ask.instructions])
          if (words.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(words, style: text.bodyMedium),
          ],
        for (final (i, question) in ask.questions.indexed) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _answers[i],
            autofocus: i == 0,
            obscureText: !question.visible,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: i + 1 < _answers.length
                ? TextInputAction.next
                : TextInputAction.go,
            onSubmitted: i + 1 < _answers.length ? null : (_) => _submit(),
            decoration: InputDecoration(labelText: question.text.trim()),
          ),
        ],
        const SizedBox(height: 20),
        _Buttons(
          main: FilledButton(onPressed: _submit, child: Text(l10n.next)),
          other: TextButton(
            onPressed: () => widget.session.answer(null),
            child: Text(l10n.cancel),
          ),
        ),
      ],
    );
  }
}

/// Closes these sessions, and asks first if programs may still run in one.
Future<void> closeSessions(
  BuildContext context,
  SshBackend ssh,
  List<SshSession> sessions,
) async {
  final running = sessions
      .where((s) => s.state is SshConnected || s.state is SshReconnecting)
      .toList();
  if (running.isNotEmpty) {
    final l10n = L10n.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          running.length == 1
              ? l10n.closeTitle(running.single.title)
              : l10n.closeManyTitle(running.length),
        ),
        content: Text(l10n.closeBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.keepSession),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
    if (sure != true) return;
  }
  sessions.forEach(ssh.close);
}

String sessionStatus(L10n l10n, SshState state) => switch (state) {
  SshConnecting() => l10n.connecting,
  SshAskTrust() || SshAskLogin() => l10n.needsYou,
  SshConnected() => l10n.connected,
  SshReconnecting() => l10n.reconnecting,
  SshEnded() => l10n.sshEnded,
};

/// Anything but a plain connection, for places with no room for words.
class SessionMark extends StatelessWidget {
  const SessionMark(this.session, {super.key});

  final SshLink session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final state = session.state;
      if (state is SshConnected) return const SizedBox.shrink();
      final colors = Theme.of(context).colorScheme;
      final label = sessionStatus(L10n.of(context), state);
      return Tooltip(
        message: label,
        child: Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Icon(
            switch (state) {
              SshAskTrust() || SshAskLogin() => Icons.help_outline,
              SshEnded() => Icons.link_off,
              _ => Icons.sync,
            },
            size: 16,
            semanticLabel: label,
            color: state is SshConnecting
                ? colors.onSurfaceVariant
                : colors.error,
          ),
        ),
      );
    },
  );
}
