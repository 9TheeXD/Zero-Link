import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'cards.dart';
import 'checks.dart';
import 'l10n/l10n.dart';
import 'widgets.dart';

/// What the features need from this device, and whether it is there.
class ChecksPage extends StatefulWidget {
  const ChecksPage({super.key, required this.state});

  final AppState state;

  @override
  State<ChecksPage> createState() => _ChecksPageState();
}

class _ChecksPageState extends State<ChecksPage> {
  /// From the settings of the system.
  late final _lifecycle = AppLifecycleListener(
    onResume: () => setState(() => _looked++),
  );
  int _looked = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return FormKeys(
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.checkDevice)),
        body: SafeArea(
          child: PageBody(
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    children: [
                      for (final check in deviceChecks(
                        widget.state,
                        l10n,
                        context,
                      ))
                        _Check(check, looked: _looked),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Check extends StatefulWidget {
  const _Check(this.check, {required this.looked});

  final DeviceCheck check;

  /// It looks again when this changes.
  final int looked;

  @override
  State<_Check> createState() => _CheckState();
}

class _CheckState extends State<_Check> {
  bool _known = false, _busy = false;
  bool? _there;
  String? _error;

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void didUpdateWidget(_Check old) {
    super.didUpdateWidget(old);
    if (old.looked != widget.looked) _look();
  }

  Future<void> _look() async {
    bool? there;
    try {
      there = await widget.check.look();
    } catch (_) {
      // As good as not told.
    }
    if (!mounted) return;
    setState(() {
      _known = true;
      _there = there;
    });
  }

  Future<void> _fix(Future<void> Function() fix) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await fix();
    } catch (e) {
      _error = errorText(e);
    }
    await _look();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, color, said) = switch (_there) {
      _ when !_known => (
        Icons.hourglass_empty,
        colors.onSurfaceVariant,
        l10n.checkLooking,
      ),
      true => (Icons.check_circle_outline, colors.primary, l10n.checkReady),
      false => (Icons.error_outline, colors.error, l10n.checkMissing),
      null => (Icons.help_outline, colors.onSurfaceVariant, l10n.checkUnknown),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.check.title, style: theme.textTheme.titleSmall),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        said,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: color,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(widget.check.what, style: theme.textTheme.bodyMedium),
                    if (widget.check.hint case final hint?
                        when _known && _there != true)
                      Text(hint, style: theme.textTheme.bodySmall),
                    if (_error case final error?)
                      ErrorLine(l10n.checkFailed(error)),
                    if (widget.check.fix case (final label, final fix)
                        when _known && _there != true) ...[
                      const SizedBox(height: 10),
                      FilledButton.tonal(
                        onPressed: _busy ? null : () => _fix(fix),
                        child: Text(
                          label,
                          semanticsLabel: '$label ${widget.check.title}',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
