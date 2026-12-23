import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'cards.dart';
import 'extra_display.dart';
import 'l10n/l10n.dart';
import 'shortcuts_page.dart';
import 'src/rust/api/screen.dart' show ExtraDisplay, ownExtraDisplay;
import 'ssh/keys_page.dart';
import 'ssh/known_hosts.dart';
import 'ssh/look_page.dart';
import 'ssh/ssh.dart';
import 'ssh/terminal_prefs.dart';
import 'update_check.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.state, this.ssh});

  final AppState state;
  final SshBackend? ssh;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final result = switch (state.updateStatus) {
      UpdateStatus.idle => null,
      UpdateStatus.checking => l10n.checkingUpdate,
      UpdateStatus.upToDate => l10n.upToDate,
      UpdateStatus.failed => l10n.updateFailed,
    };
    return PageBody(
      children: [
        if (state.update case final update?)
          UpdateNotice(state: state, release: update),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Setting(
                  title: l10n.language,
                  child: _Choice(
                    value: state.language,
                    options: {
                      null: l10n.likeSystem,
                      'th': 'ไทย',
                      'en': 'English',
                    },
                    onChanged: state.setLanguage,
                  ),
                ),
                _Setting(
                  title: l10n.appearance,
                  child: _Choice(
                    value: state.theme,
                    options: {
                      null: l10n.likeSystem,
                      'light': l10n.themeLight,
                      'dark': l10n.themeDark,
                    },
                    onChanged: state.setTheme,
                  ),
                ),
                if (state.background != null)
                  _Setting(
                    title: l10n.stayConnected,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.stayConnectedHow, style: text.bodySmall),
                      value: state.stayConnected,
                      onChanged: state.setStayConnected,
                    ),
                  ),
                if (state.tray?.shown ?? false)
                  _Setting(
                    title: l10n.inTray,
                    child: Text(l10n.inTrayHow, style: text.bodySmall),
                  ),
                if (state.extraDisplay case final driver?)
                  _Setting(
                    title: l10n.extraDisplay,
                    child: _ExtraDisplay(driver),
                  ),
                if (ssh case final ssh?) ...[
                  _Setting(title: l10n.terminal, child: _Terminal(ssh)),
                  _Setting(
                    title: l10n.knownHosts,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.knownHostsHow, style: text.bodySmall),
                        const SizedBox(height: 10),
                        FilledButton.tonal(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => KnownHostsPage(ssh: ssh),
                            ),
                          ),
                          child: Text(l10n.knownHostsOpen),
                        ),
                      ],
                    ),
                  ),
                ],
                _Setting(
                  title: 'Zero Link',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          [
                            switch (parseVersion(appVersion)) {
                              null => l10n.versionDev,
                              (0, _, _) => l10n.versionBeta(appVersion),
                              _ => l10n.version(appVersion),
                            },
                            ?result,
                          ].join(' · '),
                          style: text.bodySmall,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          FilledButton.tonal(
                            onPressed:
                                state.updateStatus == UpdateStatus.checking
                                ? null
                                : () => state.checkForUpdate(manual: true),
                            child: Text(l10n.checkUpdate),
                          ),
                          FilledButton.tonal(
                            onPressed: () => showLicensePage(
                              context: context,
                              applicationName: 'Zero Link',
                              applicationVersion: appVersion,
                            ),
                            child: Text(l10n.licences),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ExtraDisplay extends StatefulWidget {
  const _ExtraDisplay(this.driver);

  final ExtraDisplayDriver driver;

  @override
  State<_ExtraDisplay> createState() => _ExtraDisplayState();
}

class _ExtraDisplayState extends State<_ExtraDisplay> {
  /// Null until it is known.
  ExtraDisplay? _now;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run(ownExtraDisplay);
  }

  Future<void> _run(Future<ExtraDisplay> Function() change) async {
    _busy = true;
    _error = null;
    try {
      _now = await change();
    } catch (e) {
      _error = errorText(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _set(bool on) {
    final l10n = L10n.of(context);
    setState(() {
      _run(() async {
        if (on && _now == ExtraDisplay.notInstalled) {
          await widget.driver.install();
          final now = await ownExtraDisplay();
          if (now == ExtraDisplay.notInstalled) {
            _error = l10n.extraNotAdded;
            return now;
          }
        }
        try {
          return await ownExtraDisplay(wanted: on);
        } catch (e) {
          _error = l10n.displayNotChanged(errorText(e));
          return ownExtraDisplay();
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.extraDisplayHow, style: text.bodySmall),
          value: _now == ExtraDisplay.present,
          onChanged: _busy ? null : _set,
        ),
        if (_now == ExtraDisplay.notInstalled)
          Text(l10n.extraDisplayFirst, style: text.bodySmall),
        if (_error case final error?) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: text.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Terminal extends StatelessWidget {
  const _Terminal(this.ssh);

  final SshBackend ssh;

  Future<void> _forget(BuildContext context) async {
    final l10n = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sure = await confirmDelete(
      context,
      l10n.forgetCommandsTitle,
      l10n.forgetCommandsBody,
      action: l10n.forget,
    );
    if (!sure) return;
    try {
      await ssh.forgetHistory(null);
      messenger.showSnackBar(SnackBar(content: Text(l10n.commandsForgotten)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.saveFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    Widget open(String title, Widget page) => FilledButton.tonal(
      onPressed: () =>
          Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => page)),
      child: Text(title),
    );
    return ListenableBuilder(
      listenable: terminalPrefs,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              open(l10n.terminalLook, const LookPage()),
              open(l10n.editKeys, KeysPage(ssh: ssh)),
              // Phones have no keyboard to press them on.
              if (MediaQuery.sizeOf(context).shortestSide >= 600)
                open(l10n.shortcuts, const ShortcutsPage()),
            ],
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: terminalPrefs.suggests,
            onChanged: terminalPrefs.setSuggests,
            title: Text(l10n.suggestCommands),
            subtitle: Text(l10n.suggestCommandsHow),
          ),
          TextButton(
            onPressed: () => _forget(context),
            child: Text(l10n.forgetCommands),
          ),
        ],
      ),
    );
  }
}

class _Setting extends StatelessWidget {
  const _Setting({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String? value;
  final Map<String?, String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<String?>(
    showSelectedIcon: false,
    segments: [
      for (final MapEntry(:key, :value) in options.entries)
        ButtonSegment(value: key, label: Text(value)),
    ],
    selected: {value},
    onSelectionChanged: (selected) => onChanged(selected.single),
  );
}
