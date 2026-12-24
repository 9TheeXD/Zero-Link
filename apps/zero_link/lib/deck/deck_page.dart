import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../app_state.dart';
import '../l10n/l10n.dart';
import '../src/rust/api/deck.dart';
import '../src/rust/api/link.dart' show DeviceOs;
import '../src/rust/api/system.dart' show PowerAction;
import '../system/computer_page.dart' show Watch;
import '../widgets.dart';
import 'deck.dart';
import 'deck_editor.dart';
import 'deck_import.dart';
import 'runner.dart';

/// Opens the deck for a linked computer that lets this device do something of it.
class DeckSection extends StatelessWidget {
  const DeckSection({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  @override
  Widget build(BuildContext context) {
    final offered =
        peer.status == PeerStatus.connected &&
        peer.minor >= 3 &&
        const {DeviceOs.windows, DeviceOs.linux}.contains(peer.os) &&
        const {
          Permission.control,
          Permission.media,
          Permission.system,
          Permission.terminal,
        }.any(peer.allowed.has);
    if (!offered) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: FilledButton.tonalIcon(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DeckScreen(state: state, peer: peer),
          ),
        ),
        icon: const Icon(Icons.grid_view),
        label: Text(L10n.of(context).deckOpen),
      ),
    );
  }
}

String permissionName(L10n l10n, Permission permission) => switch (permission) {
  Permission.control => l10n.controlTitle,
  Permission.terminal => l10n.terminalTitle,
  Permission.media => l10n.mediaTitle,
  _ => l10n.systemTitle,
};

/// What a deck starts with, in the language of the app.
MacroDeck firstDeck(L10n l10n) {
  DeckButton button(String label, String icon, String color, DeckAct act) =>
      DeckButton(label: label, icon: icon, color: color, acts: [act]);
  return MacroDeck(
    pages: [
      DeckPage(
        name: l10n.pageNumber(1),
        buttons: [
          button(
            l10n.previousTrack,
            'previous',
            'violet',
            const DeckAct(Do.player, 'previous'),
          ),
          button(l10n.play, 'play', 'violet', const DeckAct(Do.player, 'play')),
          button(
            l10n.nextTrack,
            'next',
            'violet',
            const DeckAct(Do.player, 'next'),
          ),
          button(
            l10n.deckQuieter,
            'quieter',
            'teal',
            const DeckAct(Do.volume, '-5'),
          ),
          button(
            l10n.deckMute,
            'mute',
            'teal',
            const DeckAct(Do.volume, 'mute'),
          ),
          button(
            l10n.deckLouder,
            'louder',
            'teal',
            const DeckAct(Do.volume, '+5'),
          ),
          button(l10n.copy, 'copy', 'blue', const DeckAct(Do.keys, 'Ctrl+C')),
          button(l10n.paste, 'paste', 'blue', const DeckAct(Do.keys, 'Ctrl+V')),
          button(
            l10n.powerLock,
            'lock',
            'grey',
            const DeckAct(Do.power, 'lock'),
          ),
        ],
      ),
    ],
  );
}

enum _More { grid, save, add }

/// The buttons of this device for [peer].
class DeckScreen extends StatefulWidget {
  const DeckScreen({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  @override
  State<DeckScreen> createState() => _DeckScreenState();
}

class _DeckScreenState extends State<DeckScreen> {
  late final _runner = DeckRunner(
    peer: widget.peer,
    agrees: _agrees,
    goTo: (name) {
      final at = _deck.pages.indexWhere((page) => page.name == name);
      if (at >= 0 && mounted) _go(at);
      return at >= 0;
    },
    nameOf: (permission) => permissionName(_l10n, permission),
  );
  late final _front = Watch(watchFront, _onFront, _ended);
  late final AppLifecycleListener _lifecycle;
  late L10n _l10n;
  Timer? _retry;
  bool _hidden = false, _editing = false;
  int _at = 0;

  /// Where to go back to once no page is for the program in front.
  int? _before;
  String? _seen;
  final _seenLately = <String>[];

  Peer get _peer => widget.peer;
  MacroDeck get _deck => deckStore.deck ?? firstDeck(_l10n);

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _runner.l10n = _l10n = L10n.of(context);
  }

  @override
  void dispose() {
    widget.state.removeListener(_sync);
    _lifecycle.dispose();
    _retry?.cancel();
    _front.stop();
    _runner.dispose();
    super.dispose();
  }

  void _show(bool shown) {
    _hidden = !shown;
    _sync();
  }

  void _sync() {
    final on = !_hidden && _peer.status == PeerStatus.connected;
    _front.keep(_peer.fingerprint, on && _peer.allowed.system);
    setState(() {});
  }

  /// Perhaps for another reason than those of [_sync], so it is worth another try.
  void _ended() {
    _seen = null;
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 2), _sync);
  }

  void _onFront() {
    final name = _front.value;
    setState(() {});
    // A menu or the desktop has no page, and the program is still what is worked on.
    if (name == null || name.isEmpty || name == _seen) return;
    _seen = name;
    _seenLately
      ..remove(name)
      ..insert(0, name);
    if (_seenLately.length > 5) _seenLately.removeLast();
    if (_editing) return;
    final at = _deck.pages.indexWhere((p) => p.isFor(name));
    if (at >= 0) {
      if (at == _at) return;
      final before = _before ?? _at;
      _go(at);
      _before = before;
    } else if (_before case final before?) {
      _go(min(before, _deck.pages.length - 1));
    }
  }

  void _go(int at) => setState(() {
    _at = at;
    _before = null;
  });

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<bool> _agrees(PowerAction action) async {
    final ask = switch (action) {
      PowerAction.lock || PowerAction.sleep => null,
      PowerAction.restart => (
        _l10n.powerRestartAsk(_peer.name),
        _l10n.powerRestart,
      ),
      PowerAction.shutDown => (_l10n.powerOffAsk(_peer.name), _l10n.powerOff),
    };
    if (ask == null) return true;
    if (!mounted) return false;
    return confirmDelete(context, ask.$1, _l10n.powerAskHow, action: ask.$2);
  }

  Future<void> _press(DeckButton button) async {
    final why = await _runner.press(button);
    if (why != null && mounted) {
      _say('${_l10n.computerFailed(_peer.name)}\n$why');
    }
  }

  bool _save(MacroDeck deck) {
    try {
      deckStore.save(deck);
      setState(() {
        _at = min(_at, deck.pages.length - 1);
        _before = null;
      });
      return true;
    } on FileSystemException {
      _say(_l10n.saveFailed);
    } on DeckRefused catch (e) {
      _say(refusalText(_l10n, e));
    }
    return false;
  }

  void _savePage(DeckPage page) => _save(_deck.withPage(_at, page));

  void _move(int from, int to) {
    final page = _deck.pages[_at];
    if (from == to || to < 0 || to >= page.buttons.length) return;
    final buttons = [...page.buttons];
    buttons.insert(to, buttons.removeAt(from));
    _savePage(page.copy(buttons: buttons));
  }

  Future<void> _editButton([int? at]) async {
    final page = _deck.pages[_at];
    if (at == null && page.buttons.length >= DeckPage.maxButtons) {
      return _say(_l10n.deckTooBig);
    }
    final edited = await Navigator.of(context).push(
      MaterialPageRoute<ButtonEdited>(
        builder: (_) => ButtonEditor(
          was: at == null ? null : page.buttons[at],
          pages: [for (final page in _deck.pages) page.name],
        ),
      ),
    );
    if (edited == null || !mounted) return;
    final buttons = [...page.buttons];
    switch ((edited.button, at)) {
      case (final button?, null):
        buttons.add(button);
      case (final button?, final at?):
        buttons[at] = button;
      case (null, final at?):
        buttons.removeAt(at);
      case (null, null):
        return;
    }
    _savePage(page.copy(buttons: buttons));
  }

  Future<void> _editPage({required bool add}) async {
    final deck = _deck;
    if (add && deck.pages.length >= MacroDeck.maxPages) {
      return _say(_l10n.deckTooBig);
    }
    final page = add
        ? DeckPage(name: deck.freeName(_l10n.pageNumber(deck.pages.length + 1)))
        : deck.pages[_at];
    final edited = await showDialog<PageEdited>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PageDialog(
        page: page,
        isNew: add,
        others: {
          for (final p in deck.pages)
            if (!identical(p, page)) p.name,
        },
        tells: _front.value != null,
        seen: _seenLately,
      ),
    );
    if (edited == null || !mounted) return;
    final next = edited.page;
    if (next == null) {
      _save(deck.copy(pages: [...deck.pages]..removeAt(_at)));
    } else if (add) {
      if (_save(deck.copy(pages: [...deck.pages, next]))) {
        _go(deck.pages.length);
      }
    } else {
      _savePage(next);
    }
  }

  Future<void> _more(_More what) async {
    switch (what) {
      case _More.grid:
        await showDialog<void>(
          context: context,
          builder: (_) => GridDialog(deck: _deck, onChanged: _save),
        );
      case _More.save:
        await _export();
      case _More.add:
        final added = await Navigator.of(context).push(
          MaterialPageRoute<MacroDeck>(builder: (_) => const DeckImport()),
        );
        if (added == null || !mounted) return;
        final first = _deck.pages.length;
        try {
          if (_save(_deck.adding(added))) _go(first);
        } on DeckRefused catch (e) {
          _say(refusalText(_l10n, e));
        }
    }
  }

  /// Phones have no dialog to save a file with, so there it goes to the computer.
  Future<void> _export() async {
    const name = 'Zero-Link-deck.json';
    final text = _deck.write();
    try {
      if (widget.state.isMobile) {
        final file = File('${(await getTemporaryDirectory()).path}/$name');
        await file.writeAsString(text);
        final failed = await widget.state.sharing.send(_l10n, _peer, [
          file.path,
        ]);
        if (mounted) _say(failed ?? _l10n.shareAsked(_peer.name));
        return;
      }
      final place = await getSaveLocation(suggestedName: name);
      if (place == null) return;
      await File(place.path).writeAsString(text);
      if (mounted) _say(_l10n.deckExported);
    } on FileSystemException {
      if (mounted) _say(_l10n.deckExportFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = _l10n;
    return FormKeys(
      child: ListenableBuilder(
        listenable: Listenable.merge([deckStore, _runner]),
        builder: (context, _) {
          final deck = _deck;
          final page = deck.pages[_at];
          final connected = _peer.status == PeerStatus.connected;
          final missing = connected && !_editing
              ? _runner.missing({
                  for (final button in page.buttons) ...button.needs,
                })
              : null;
          return Scaffold(
            appBar: AppBar(
              title: Text(l10n.deckOf(_peer.name)),
              actions: [
                if (_runner.canStop)
                  IconButton(
                    onPressed: _runner.stop,
                    tooltip: l10n.deckStop,
                    color: Theme.of(context).colorScheme.error,
                    icon: const Icon(Icons.stop_circle_outlined),
                  ),
                IconButton(
                  onPressed: () => setState(() => _editing = !_editing),
                  tooltip: _editing ? l10n.done : l10n.deckEdit,
                  icon: Icon(_editing ? Icons.check : Icons.edit_outlined),
                ),
                PopupMenuButton(
                  tooltip: l10n.deckMore,
                  onSelected: _more,
                  itemBuilder: (_) => [
                    for (final (what, text) in [
                      (_More.grid, l10n.deckGrid),
                      if (!widget.state.isMobile)
                        (_More.save, l10n.deckExport)
                      else if (connected && _peer.shares)
                        (_More.save, l10n.deckExportTo(_peer.name)),
                      (_More.add, l10n.deckImport),
                    ])
                      PopupMenuItem(value: what, child: Text(text)),
                  ],
                ),
              ],
            ),
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_editing || deck.pages.length > 1) _pages(deck),
                  if (!connected)
                    _Line(l10n.deckAway(_peer.name))
                  else if (_editing)
                    _Line(l10n.deckMoveHow)
                  else if (missing != null)
                    _Line(missing, icon: Icons.lock_outline),
                  if (page.buttons.isEmpty && !_editing) _Line(l10n.deckEmpty),
                  Expanded(child: _grid(deck, page, connected)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _pages(MacroDeck deck) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Row(
      spacing: 8,
      children: [
        for (final (i, page) in deck.pages.indexed)
          ChoiceChip(
            label: Text(page.name),
            selected: i == _at,
            onSelected: (_) => _go(i),
          ),
        if (_editing) ...[
          IconButton(
            onPressed: () => _editPage(add: false),
            tooltip: _l10n.deckEditPage,
            icon: const Icon(Icons.drive_file_rename_outline),
          ),
          IconButton(
            onPressed: () => _editPage(add: true),
            tooltip: _l10n.addPage,
            icon: const Icon(Icons.add),
          ),
        ],
      ],
    ),
  );

  Widget _grid(MacroDeck deck, DeckPage page, bool connected) => LayoutBuilder(
    builder: (context, box) {
      const gap = 8.0, edge = 12.0;
      final width = box.maxWidth - 2 * edge;
      // Never narrower than a thumb.
      final columns = min(deck.columns, max(1, (width + gap) ~/ (52 + gap)));
      final rows = deck.rows;
      final height = max(
        46 + MediaQuery.textScalerOf(context).scale(36),
        (box.maxHeight - 2 * edge - gap * (rows - 1)) / rows,
      );
      final cell = Size((width - gap * (columns - 1)) / columns, height);
      final count = page.buttons.length;
      return GridView.builder(
        padding: const EdgeInsets.all(edge),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisExtent: height,
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
        ),
        itemCount: _editing ? count + 1 : count,
        itemBuilder: (context, i) {
          if (i == count) {
            return OutlinedButton(
              onPressed: _editButton,
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Icon(Icons.add, semanticLabel: _l10n.deckNewButton),
            );
          }
          final button = page.buttons[i];
          return _editing
              ? _movable(i, button, cell)
              : DeckCell(
                  button,
                  runs: button.isLong && _runner.runs(button),
                  locked: _runner.missing(button.needs),
                  onTap: connected ? () => _press(button) : null,
                );
        },
      );
    },
  );

  Widget _movable(int at, DeckButton button, Size size) {
    final cell = DeckCell(
      button,
      onTap: () => _editButton(at),
      actions: {
        CustomSemanticsAction(label: _l10n.deckEarlier): () =>
            _move(at, at - 1),
        CustomSemanticsAction(label: _l10n.deckLater): () => _move(at, at + 1),
      },
    );
    return DragTarget<int>(
      onAcceptWithDetails: (from) => _move(from.data, at),
      builder: (context, over, _) => AnimatedScale(
        scale: over.isEmpty ? 1 : 0.88,
        duration: const Duration(milliseconds: 120),
        child: LongPressDraggable(
          data: at,
          delay: const Duration(milliseconds: 250),
          feedback: SizedBox.fromSize(size: size, child: DeckCell(button)),
          childWhenDragging: Opacity(opacity: 0.3, child: cell),
          child: cell,
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
    child: Row(
      children: [
        if (icon case final icon?) ...[
          Icon(icon, size: 18),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    ),
  );
}

/// One button as it is on the deck.
class DeckCell extends StatelessWidget {
  const DeckCell(
    this.button, {
    super.key,
    this.onTap,
    this.runs = false,
    this.locked,
    this.actions,
  });

  final DeckButton button;
  final VoidCallback? onTap;
  final bool runs;

  /// Why it cannot be used.
  final String? locked;
  final Map<CustomSemanticsAction, VoidCallback>? actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final color = deckColors[button.color]!;
    final strong = dark ? Color.lerp(color, Colors.white, 0.62)! : color;
    final label = button.label.isEmpty
        ? L10n.of(context).deckNoName
        : button.label;
    final tap = locked == null ? onTap : null;
    final face = Material(
      color: Color.alphaBlend(
        color.withValues(alpha: dark ? 0.32 : 0.14),
        theme.colorScheme.surface,
      ),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: tap,
        focusColor: strong.withValues(alpha: 0.35),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: const EdgeInsets.all(6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(deckIcons[button.icon], size: 26, color: strong),
                  if (button.label.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Flexible(
                      child: Text(
                        button.label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                          height: 1.3,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (runs)
              const Align(
                alignment: Alignment.bottomCenter,
                child: LinearProgressIndicator(minHeight: 3),
              ),
            if (locked != null)
              const Positioned(
                top: 6,
                right: 6,
                child: Icon(Icons.lock_outline, size: 14),
              ),
          ],
        ),
      ),
    );
    return Semantics(
      container: true,
      button: true,
      enabled: tap != null,
      label: label,
      hint: locked,
      onTap: tap,
      customSemanticsActions: actions,
      child: ExcludeSemantics(
        child: locked == null
            ? face
            : Tooltip(
                message: locked,
                // There is nothing else that a tap does.
                triggerMode: TooltipTriggerMode.tap,
                child: Opacity(opacity: 0.5, child: face),
              ),
      ),
    );
  }
}
