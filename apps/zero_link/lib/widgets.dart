import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';
import 'update_check.dart';

// shortcut: these are the sentences of core-net's messages.rs, matched as text; use an error enum once the bridge has one.
const _noAnswer = 'No answer from the other device';
const _noAnswerOutside = 'The other device does not answer over the internet';
const _unreachable = 'The other device cannot be reached from this network';
const _wrongDigits = 'The digits are wrong';
const _digitsLocked = 'Too many wrong digits';

/// The digits need typing again, but the address was right.
bool isDigitsFailure(String error) =>
    const {_wrongDigits, _digitsLocked}.contains(error.split('\n').first);

/// Says in the user's language why something failed.
String explainFailure(L10n l10n, String error) =>
    switch (error.split('\n').first) {
      _noAnswer => l10n.noAnswer,
      _noAnswerOutside => l10n.noAnswerOutside,
      _unreachable => l10n.unreachable,
      _wrongDigits => l10n.wrongDigits,
      _digitsLocked => l10n.lockedThere,
      forgottenThere => l10n.unpairedThere,
      'The device at this address is not the one you paired with' =>
        l10n.wrongDevice,
      'This code or address belongs to this device' => l10n.ownDevice,
      'No address is known for the other device' => l10n.noAddress,
      'Zero Link is not open on the other device' => l10n.notOpen,
      'Could not connect to the other device' => l10n.cannotConnect,
      'The other device closed the connection' => l10n.closedThere,
      'The other device could not accept the connection' => l10n.refusedThere,
      'The two devices run incompatible versions of Zero Link' =>
        l10n.versionMismatch,
      'This device is not paired' => l10n.unpairedHere,
      'This code was already used or has expired' => l10n.codeRefused,
      'This is not a valid Zero Link pairing code' => l10n.notOurCode,
      'The code must be six digits' => l10n.digitsMissing,
      'This is not a valid address' => l10n.ipAddressInvalid,
      'The address needs a port' => l10n.portMissing,
      'This device is not on a network' => l10n.noNetwork,
      'This device could not start listening' => l10n.cannotHost,
      'The data of Zero Link on this device could not be read or saved' =>
        l10n.dataError,
      'The link is not started' => l10n.notStarted,
      final other => l10n.linkFailed(other),
    };

/// Why it failed, what to look at next when nothing answered, and the details.
class Failure extends StatelessWidget {
  const Failure(this.error, {super.key});

  final String error;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final details = error.split('\n').skip(1).join('\n').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            explainFailure(l10n, error),
            style: text.bodyMedium?.copyWith(color: theme.colorScheme.error),
          ),
        ),
        for (final step in [
          if (error.startsWith(_noAnswer)) ...[
            l10n.noAnswerOpen,
            l10n.noAnswerFirewall,
          ],
          if (error.startsWith(_noAnswer) ||
              error.startsWith(_unreachable)) ...[
            if (error.startsWith(_unreachable) &&
                defaultTargetPlatform == TargetPlatform.iOS)
              l10n.localNetworkSetting,
            l10n.noAnswerWifi,
            l10n.noAnswerVpn,
          ],
        ])
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Text('–', style: text.bodyMedium)),
                const SizedBox(width: 8),
                Expanded(child: Text(step, style: text.bodyMedium)),
              ],
            ),
          ),
        if (details.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SelectableText(details, style: text.bodySmall),
          ),
      ],
    );
  }
}

/// One centred column under a title, for a step on its own screen.
class PanelPage extends StatelessWidget {
  const PanelPage({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => FormKeys(
    child: Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(child: PanelBody(child: child)),
    ),
  );
}

class PanelBody extends StatelessWidget {
  const PanelBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: child,
      ),
    ),
  );
}

class StartFailed extends StatelessWidget {
  const StartFailed({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.startFailed, style: text.headlineSmall),
        const SizedBox(height: 8),
        Failure(state.startError!),
        const SizedBox(height: 20),
        FilledButton(onPressed: state.start, child: Text(l10n.tryAgain)),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.text,
    required this.onClose,
    this.detail,
    this.action,
  });

  final String text;
  final String? detail;
  final Widget? action;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(text, style: theme.textTheme.bodyMedium),
                        if (detail case final detail?)
                          Text(detail, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
                ?action,
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            tooltip: L10n.of(context).close,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

class FirewallNotice extends StatelessWidget {
  const FirewallNotice({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final status = state.firewallStatus;
    final asking = status == FirewallStatus.asking;
    final done = status == FirewallStatus.allowed;
    return _Notice(
      text: switch (status) {
        FirewallStatus.allowed => l10n.firewallAllowed,
        FirewallStatus.refused => l10n.firewallRefused,
        _ => l10n.firewallBlocked,
      },
      detail: done ? null : l10n.firewallWhat,
      action: done
          ? null
          : FilledButton(
              onPressed: asking ? null : state.allowFirewall,
              child: Text(asking ? l10n.firewallAsking : l10n.firewallAllow),
            ),
      onClose: state.closeFirewallNotice,
    );
  }
}

class UpdateNotice extends StatelessWidget {
  const UpdateNotice({super.key, required this.state, required this.release});

  final AppState state;
  final Release release;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final progress = state.updateProgress;
    return _Notice(
      text: l10n.updateAvailable(release.tag.substring(1)),
      detail: state.updateInstallFailed
          ? l10n.updateInstallFailed
          : state.updateDeclined
          ? l10n.updateDeclined
          : null,
      action: release.file != null && !state.updateInstallFailed
          ? FilledButton(
              onPressed: progress == null ? state.installUpdate : null,
              child: Text(
                progress == null
                    ? l10n.updateNow
                    : l10n.updateDownloading((progress * 100).floor()),
              ),
            )
          : TextButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final opened = await launchUrl(
                  release.page,
                  mode: LaunchMode.externalApplication,
                ).catchError((_) => false);
                if (!opened) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(l10n.openFailed)),
                  );
                }
              },
              child: Text(l10n.viewRelease),
            ),
      onClose: state.dismissUpdate,
    );
  }
}

class RoundTrip extends StatelessWidget {
  const RoundTrip(
    this.micros, {
    super.key,
    this.align = CrossAxisAlignment.end,
  });

  final int? micros;
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final micros = this.micros;
    if (micros == null) return Text(l10n.measuring, style: text.bodySmall);
    final time = formatMillis(micros);
    return Semantics(
      label: l10n.roundTripSpoken(time),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: align,
        children: [
          Text.rich(
            TextSpan(
              text: time,
              children: [TextSpan(text: ' ms', style: text.bodyMedium)],
            ),
            style: text.displaySmall,
          ),
          Text(l10n.roundTrip, style: text.bodySmall),
        ],
      ),
    );
  }
}

/// Three significant digits, so the width holds still between pings.
String formatMillis(int micros) => (micros / 1000).toStringAsFixed(
  micros < 9995
      ? 2
      : micros < 99950
      ? 1
      : 0,
);

/// Two ends and the line between them: whole when linked, dashed while trying, open when not.
class LinkGlyph extends StatelessWidget {
  const LinkGlyph(this.status, {super.key});

  final PeerStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CustomPaint(
      size: const Size(32, 8),
      painter: _LinkPainter(
        status,
        status == PeerStatus.disconnected ? colors.outline : colors.primary,
      ),
    );
  }
}

class _LinkPainter extends CustomPainter {
  _LinkPainter(this.status, this.color);

  final PeerStatus status;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    final end = Size.square(size.height);
    canvas.drawRect(Offset.zero & end, fill);
    canvas.drawRect(Offset(size.width - end.width, 0) & end, fill);
    final line = Paint()
      ..color = color
      ..strokeWidth = 2;
    final y = size.height / 2;
    final from = end.width, to = size.width - end.width;
    switch (status) {
      case PeerStatus.connected:
        canvas.drawLine(Offset(from, y), Offset(to, y), line);
      case PeerStatus.connecting:
        for (var x = from + 2; x < to; x += 5) {
          canvas.drawLine(Offset(x, y), Offset(x + 3, y), line);
        }
      case PeerStatus.disconnected:
    }
  }

  @override
  bool shouldRepaint(_LinkPainter old) =>
      old.status != status || old.color != color;
}

/// A field with a list to choose from.
class Choice<T> extends StatelessWidget {
  const Choice({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.helper,
    this.error,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T?> onChanged;
  final String? helper, error;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    initialValue: value,
    isExpanded: true,
    borderRadius: BorderRadius.circular(12),
    style: Theme.of(context).textTheme.bodyLarge,
    decoration: InputDecoration(
      labelText: label,
      // An empty value would otherwise drop the label onto it.
      floatingLabelBehavior: FloatingLabelBehavior.always,
      helperText: helper,
      errorText: error,
      helperMaxLines: 3,
    ),
    items: [
      for (final MapEntry(:key, :value) in options.entries)
        DropdownMenuItem(
          value: key,
          child: Text(value, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: onChanged,
  );
}

/// On a touch screen a focused button would only look chosen.
bool get byKeyboard =>
    FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

/// Goes on to the next field of a form, past the buttons and lists between them.
/// False in the last one.
bool nextField() {
  final from = FocusManager.instance.primaryFocus;
  final below = [
    for (final node
        in from?.nearestScope?.traversalDescendants ?? <FocusNode>[])
      if (node.rect.top > from!.rect.top &&
          node.context
                  ?.findAncestorWidgetOfExactType<EditableText>()
                  ?.readOnly ==
              false)
        node,
  ]..sort((a, b) => a.rect.top.compareTo(b.rect.top));
  below.firstOrNull?.requestFocus();
  return below.isNotEmpty;
}

/// Esc runs [onEscape] while the focus is somewhere in [child].
class EscapeKey extends StatelessWidget {
  const EscapeKey({super.key, required this.onEscape, required this.child});

  final VoidCallback onEscape;
  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) => onEscape()),
    },
    child: child,
  );
}

/// The keys of a page, or of a dialog that a tap beside it does not close.
/// It takes the focus when it comes up, and keeps it when a field is left.
class FormKeys extends StatefulWidget {
  const FormKeys({
    super.key,
    this.onEscape,
    this.onSubmit,
    required this.child,
  });

  /// Without it Esc goes back, asking first where Back would.
  final VoidCallback? onEscape;

  /// For Enter while no field or button has the focus, and for Ctrl or Cmd+Enter anywhere, as Enter
  /// makes a new line in some fields.
  final VoidCallback? onSubmit;
  final Widget child;

  @override
  State<FormKeys> createState() => _FormKeysState();
}

class _FormKeysState extends State<FormKeys> {
  // Tab still reaches what is beside it.
  final _scope = FocusScopeNode(
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scope.requestFocus();
    });
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  void _escape() => switch (widget.onEscape) {
    final escape? => escape(),
    null => Navigator.of(context).maybePop(),
  };

  /// A Scaffold without an open drawer, or a closed menu, keeps Esc from all that is above it.
  static bool _swallowsEscape(BuildContext focused) {
    final field = focused.findAncestorStateOfType<EditableTextState>();
    // Nothing else tells that the menu of a field is open, which Esc closes first.
    // ignore: invalid_use_of_visible_for_testing_member
    if (field?.selectionOverlay?.toolbarIsVisible ?? false) return false;
    // A field hands it on to what is above.
    final next = Actions.maybeFind<DismissIntent>(field?.context ?? focused);
    return next != null && !next.isEnabled(const DismissIntent());
  }

  @override
  Widget build(BuildContext context) => EscapeKey(
    onEscape: _escape,
    child: CallbackShortcuts(
      bindings: {
        if (widget.onSubmit case final submit?)
          for (final enter in [
            LogicalKeyboardKey.enter,
            LogicalKeyboardKey.numpadEnter,
          ]) ...{
            SingleActivator(enter, control: true, includeRepeats: false):
                submit,
            SingleActivator(enter, meta: true, includeRepeats: false): submit,
          },
      },
      child: FocusScope(
        node: _scope,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape &&
              _swallowsEscape(FocusManager.instance.primaryFocus!.context!)) {
            _escape();
            return KeyEventResult.handled;
          }
          final enter =
              event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter);
          final submit = widget.onSubmit;
          if (!enter || submit == null || !node.hasPrimaryFocus) {
            return KeyEventResult.ignored;
          }
          submit();
          return KeyEventResult.handled;
        },
        child: widget.child,
      ),
    ),
  );
}

/// Enter alone does no harm: the safe answer has the focus.
Future<bool> confirmDelete(
  BuildContext context,
  String title,
  String body, {
  String? action,
}) async {
  final l10n = L10n.of(context);
  final sure = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          autofocus: byKeyboard,
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          child: Text(action ?? l10n.delete),
        ),
      ],
    ),
  );
  return sure ?? false;
}

/// Turns into a check mark once [text] is in the clipboard.
class CopyButton extends StatefulWidget {
  const CopyButton(this.text, {super.key, required this.label});

  final String text;
  final String label;

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  String? _copied;

  @override
  Widget build(BuildContext context) {
    final done = _copied == widget.text;
    return IconButton(
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: widget.text));
        if (mounted) setState(() => _copied = widget.text);
      },
      tooltip: done ? L10n.of(context).copied : widget.label,
      icon: Icon(done ? Icons.check : Icons.copy, size: 20),
    );
  }
}

class ErrorLine extends StatelessWidget {
  const ErrorLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );
}

/// A slider that says its value. [onChanged] is told when the finger lets go, to save it then.
class SettingSlider extends StatelessWidget {
  const SettingSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.format,
  });

  final String label;
  final double value, min, max;
  final int divisions;
  final void Function(double value, bool save) onChanged;
  final String Function(double)? format;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final said = format?.call(value) ?? value.toStringAsFixed(0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
            Text(
              said,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Semantics(
          label: label,
          child: Slider(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            semanticFormatterCallback: format ?? (v) => v.toStringAsFixed(0),
            onChanged: (value) => onChanged(value, false),
            onChangeEnd: (value) => onChanged(value, true),
          ),
        ),
      ],
    );
  }
}
