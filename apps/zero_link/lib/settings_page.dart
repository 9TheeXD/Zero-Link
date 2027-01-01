import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'android.dart';
import 'app_state.dart';
import 'cards.dart';
import 'checks_page.dart';
import 'extra_display.dart';
import 'guard.dart';
import 'l10n/l10n.dart';
import 'outside.dart';
import 'shortcuts_page.dart';
import 'src/rust/api/screen.dart'
    show ExtraDisplay, OwnExtra, OwnExtras, ownExtraDisplays;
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
        if (state.update case final update? when hasGitHub)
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
                      'en': 'English',
                      'th': 'ไทย',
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
                      'black': l10n.themeBlack,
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
                _Setting(
                  title: l10n.outsideTitle,
                  child: OutsideSetting(state),
                ),
                _Setting(
                  title: l10n.wayCable,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.cableHow, style: text.bodySmall),
                      TextButton(
                        onPressed: () => openPage(
                          context,
                          Uri.https(
                            'zerolink.yumistack.net',
                            l10n.localeName == 'th'
                                ? '/th/docs/cable/'
                                : '/docs/cable/',
                          ),
                        ),
                        child: Text(l10n.cableGuide),
                      ),
                    ],
                  ),
                ),
                if (state.tray?.shown ?? false)
                  _Setting(
                    title: l10n.inTray,
                    child: Text(l10n.inTrayHow, style: text.bodySmall),
                  ),
                if (state.extraDisplay != null ||
                    defaultTargetPlatform == TargetPlatform.linux)
                  _Setting(
                    title: l10n.extraDisplay,
                    child: _ExtraDisplay(state.extraDisplay),
                  ),
                // Only on Windows.
                if (state.extraDisplay != null)
                  _Setting(title: l10n.guardTitle, child: GuardSetting(state)),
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
                  title: l10n.checkDevice,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.checkDeviceHow, style: text.bodySmall),
                      const SizedBox(height: 10),
                      FilledButton.tonal(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ChecksPage(state: state),
                          ),
                        ),
                        child: Text(l10n.checkNow),
                      ),
                    ],
                  ),
                ),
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
                          if (hasGitHub && !fromPlay)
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
                          FilledButton.tonal(
                            onPressed: () => openPage(
                              context,
                              Uri.https(
                                'zerolink.yumistack.net',
                                '/privacy/',
                              ).replace(fragment: l10n.localeName),
                            ),
                            child: Text(l10n.privacyPolicy),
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

  /// Only Windows needs one.
  final ExtraDisplayDriver? driver;

  @override
  State<_ExtraDisplay> createState() => _ExtraDisplayState();
}

class _ExtraDisplayState extends State<_ExtraDisplay> {
  /// Null until it is known.
  OwnExtras? _now;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run(() => ownExtraDisplays(add: false));
  }

  Future<void> _run(Future<OwnExtras> Function() change) async {
    _busy = true;
    _error = null;
    try {
      _now = await change();
    } catch (e) {
      _error = errorText(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<OwnExtras> _add(L10n l10n) async {
    var now = await ownExtraDisplays(add: false);
    if (now.spare == 0) {
      await widget.driver?.fit(add: true);
      now = await ownExtraDisplays(add: false);
      if (now.spare == 0) {
        _error = now.extra == ExtraDisplay.notInstalled
            ? l10n.extraNotAdded
            : l10n.extraNoMore;
        return now;
      }
    }
    return _try(l10n, add: true);
  }

  Future<OwnExtras> _remove(L10n l10n, String display) async {
    final now = await _try(l10n, remove: display);
    // Only off, it would be back when Windows starts again.
    return _error == null && widget.driver != null ? _fit() : now;
  }

  Future<OwnExtras> _fit() async {
    await widget.driver?.fit();
    return ownExtraDisplays(add: false);
  }

  Future<OwnExtras> _try(L10n l10n, {bool add = false, String? remove}) async {
    try {
      return await ownExtraDisplays(add: add, remove: remove);
    } catch (e) {
      _error = l10n.displayNotChanged(errorText(e));
      return ownExtraDisplays(add: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final now = _now;
    void change(Future<OwnExtras> Function() change) {
      _run(change);
      setState(() {});
    }

    if (now?.extra == ExtraDisplay.unsupported) {
      return Text(l10n.extraUnsupported, style: text.bodySmall);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.extraDisplayHow, style: text.bodySmall),
        const SizedBox(height: 8),
        for (final display in now?.displays ?? const <OwnExtra>[])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.monitor),
            title: Text('${display.width} × ${display.height}'),
            subtitle: Text(display.label),
            trailing: IconButton(
              onPressed: _busy
                  ? null
                  : () => change(() => _remove(l10n, display.name)),
              tooltip: l10n.removeThisDisplay,
              icon: const Icon(Icons.delete_outline),
            ),
          ),
        FilledButton.tonalIcon(
          onPressed: _busy || now == null
              ? null
              : () => change(() => _add(l10n)),
          icon: const Icon(Icons.add),
          label: Text(l10n.addOneDisplay),
        ),
        const SizedBox(height: 8),
        if (now?.extra == ExtraDisplay.notInstalled)
          Text(l10n.extraDisplayFirst, style: text.bodySmall)
        else if (now?.displays.isNotEmpty ?? false)
          Text(l10n.extraPlace, style: text.bodySmall),
        if (widget.driver != null && (now?.spare ?? 0) > 0) ...[
          const SizedBox(height: 8),
          Text(l10n.extraSpare(now!.spare), style: text.bodySmall),
          TextButton(
            onPressed: _busy ? null : () => change(_fit),
            child: Text(l10n.extraRemoveSpare),
          ),
        ],
        if (now?.lacksSizes ?? false) ...[
          const SizedBox(height: 8),
          Text(l10n.extraLacksSizes, style: text.bodySmall),
          TextButton(
            onPressed: _busy ? null : () => change(_fit),
            child: Text(l10n.extraAddSizes),
          ),
        ],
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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Large text needs the whole width for each.
      final fits =
          box.maxWidth / options.length >=
          MediaQuery.textScalerOf(context).scale(72);
      return SegmentedButton<String?>(
        direction: fits ? Axis.horizontal : Axis.vertical,
        showSelectedIcon: false,
        segments: [
          for (final MapEntry(:key, :value) in options.entries)
            ButtonSegment(value: key, label: Text(value)),
        ],
        selected: {value},
        onSelectionChanged: (selected) => onChanged(selected.single),
      );
    },
  );
}
