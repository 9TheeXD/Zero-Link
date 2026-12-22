import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'cards.dart';
import 'l10n/l10n.dart';
import 'ssh/known_hosts.dart';
import 'ssh/ssh.dart';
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
                if (ssh case final ssh?)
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

class _Setting extends StatelessWidget {
  const _Setting({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 10),
        child,
      ],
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
