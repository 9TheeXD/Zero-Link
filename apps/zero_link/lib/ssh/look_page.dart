import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart';

import '../l10n/l10n.dart';
import '../widgets.dart';
import 'terminal_prefs.dart';
import 'themes.dart';

/// Colours, font and behaviour of terminals: of all of them, or of one [host].
class LookPage extends StatefulWidget {
  const LookPage({super.key, this.host, this.hostName});

  /// What [TerminalPrefs.look] takes.
  final String? host;
  final String? hostName;

  @override
  State<LookPage> createState() => _LookPageState();
}

enum _Part { colours, text, more }

class _LookPageState extends State<LookPage> {
  _Part _part = _Part.colours;
  String? _fontNote;

  String? get _host => widget.host;

  void _set(String key, Object value, [bool save = true]) =>
      terminalPrefs.setLook(_host, key, value, save: save);

  Future<void> _reset() async {
    final l10n = L10n.of(context);
    final sure = await confirmDelete(
      context,
      l10n.resetLookTitle,
      _host == null ? l10n.resetLookBody : l10n.resetHostLookBody,
      action: l10n.reset,
    );
    if (sure) terminalPrefs.resetLook(_host);
  }

  Future<void> _openFont() async {
    final l10n = L10n.of(context);
    String? note;
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'TTF, OTF',
            extensions: ['ttf', 'otf'],
            mimeTypes: ['font/ttf', 'font/otf', 'application/octet-stream'],
            uniformTypeIdentifiers: ['public.font'],
          ),
        ],
      );
      if (file == null) return;
      final fits = await file.length() <= TerminalPrefs.maxFontBytes;
      final bytes = fits ? await file.readAsBytes() : Uint8List(0);
      if (TerminalPrefs.isFont(bytes)) {
        await terminalPrefs.saveOwnFont(file.name, bytes);
        _set('font', ownFont);
        if (!_isEven(terminalPrefs.fontFamily(ownFont))) {
          note = l10n.fontUneven;
        }
      } else {
        note = l10n.fontUnreadable;
      }
    } catch (_) {
      note = l10n.fontUnreadable;
    }
    if (mounted) setState(() => _fontNote = note);
  }

  /// All letters take the same room, or columns would not line up.
  static bool _isEven(String family) {
    double width(String text) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(fontFamily: family, fontSize: 40),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    return (width('iiiiiiii') - width('mmmmmmmm')).abs() < 2;
  }

  Future<void> _duplicate(TermColors colors) async {
    final id = terminalPrefs.newThemeId();
    terminalPrefs.saveTheme(
      id,
      colors.named(L10n.of(context).copyOf(colors.name)),
    );
    _set('theme', id);
    _edit(id);
  }

  void _edit(String id) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ThemeEditor(id: id, host: _host),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: terminalPrefs,
    builder: (context, _) {
      final l10n = L10n.of(context);
      final look = terminalPrefs.look(_host);
      final changed = _host == null || terminalPrefs.hasOwnLook(_host!);
      return PreviewScaffold(
        title: _host == null
            ? l10n.terminalLook
            : l10n.lookOf(widget.hostName ?? ''),
        actions: [
          if (changed) TextButton(onPressed: _reset, child: Text(l10n.reset)),
          const SizedBox(width: 8),
        ],
        look: look,
        bar: _themeBar(l10n, look),
        children: [
          if (_host != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                l10n.hostLookHow,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          SegmentedButton(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: _Part.colours, label: Text(l10n.colours)),
              ButtonSegment(value: _Part.text, label: Text(l10n.font)),
              ButtonSegment(value: _Part.more, label: Text(l10n.moreLook)),
            ],
            selected: {_part},
            onSelectionChanged: (part) => setState(() => _part = part.single),
          ),
          const SizedBox(height: 18),
          ...switch (_part) {
            _Part.colours => _colours(l10n, look),
            _Part.text => _text(l10n, look),
            _Part.more => _more(l10n, look),
          },
        ],
      );
    },
  );

  Widget _themeBar(L10n l10n, TermLook look) {
    final theme = terminalPrefs.colors(
      look.theme,
      Theme.of(context).colorScheme,
    );
    final isOwn = terminalPrefs.ownThemes.containsKey(look.theme);
    return Row(
      children: [
        Expanded(
          child: Text(
            theme.name,
            style: Theme.of(context).textTheme.titleSmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        if (isOwn)
          FilledButton.tonal(
            onPressed: () => _edit(look.theme),
            child: Text(l10n.editTheme),
          )
        else
          FilledButton.tonal(
            onPressed: () => _duplicate(theme),
            child: Text(l10n.duplicateTheme),
          ),
      ],
    );
  }

  List<Widget> _colours(L10n l10n, TermLook look) {
    final own = terminalPrefs.ownThemes;
    Widget tile(String id, TermColors colors, [String? name]) => _ThemeTile(
      colors: colors,
      name: name ?? colors.name,
      selected: id == look.theme,
      onTap: () => _set('theme', id),
    );
    return [
      _Tiles(l10n.ownThemes, [
        tile(
          likeApp,
          terminalPrefs.colors(likeApp, Theme.of(context).colorScheme),
          l10n.themeLikeApp,
        ),
        for (final MapEntry(:key, :value) in own.entries) tile(key, value),
      ]),
      _Tiles(l10n.darkThemes, [
        for (final theme in themes.values)
          if (theme.isDark) tile(theme.name, theme),
      ]),
      _Tiles(l10n.lightThemes, [
        for (final theme in themes.values)
          if (!theme.isDark) tile(theme.name, theme),
      ]),
    ];
  }

  List<Widget> _text(L10n l10n, TermLook look) {
    final ownName = terminalPrefs.ownFontName;
    return [
      RadioGroup(
        groupValue: look.font == ownFont && ownName == null
            ? terminalFonts.first
            : look.font,
        onChanged: (font) => _set('font', font!),
        child: Column(
          children: [
            for (final font in [...terminalFonts, if (ownName != null) ownFont])
              RadioListTile(
                contentPadding: EdgeInsets.zero,
                value: font,
                title: Text(
                  font == ownFont ? ownName! : font,
                  style: TextStyle(
                    fontFamily: terminalPrefs.fontFamily(font),
                    fontFamilyFallback: [terminalFonts.first],
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 6),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.tonalIcon(
          onPressed: _openFont,
          icon: const Icon(Icons.file_open_outlined),
          label: Text(l10n.openFont),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        _fontNote ?? l10n.openFontHow,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 18),
      SettingSlider(
        label: l10n.textSize,
        value: look.size,
        min: 8,
        max: 32,
        divisions: 24,
        onChanged: (value, save) => _set('size', value, save),
      ),
      SettingSlider(
        label: l10n.lineHeight,
        value: look.height,
        min: 1,
        max: 2,
        divisions: 50,
        format: (value) => value.toStringAsFixed(2),
        onChanged: (value, save) => _set('height', value, save),
      ),
      SettingSlider(
        label: l10n.letterSpacing,
        value: look.spacing,
        min: -1,
        max: 4,
        divisions: 50,
        format: (value) => value.toStringAsFixed(1),
        onChanged: (value, save) => _set('spacing', value, save),
      ),
    ];
  }

  List<Widget> _more(L10n l10n, TermLook look) => [
    _Labelled(
      l10n.cursorShape,
      SegmentedButton(
        showSelectedIcon: false,
        segments: [
          for (final shape in TerminalCursorType.values)
            ButtonSegment(
              value: shape,
              label: Text(switch (shape) {
                TerminalCursorType.block => l10n.cursorBlock,
                TerminalCursorType.underline => l10n.cursorUnderline,
                TerminalCursorType.verticalBar => l10n.cursorBar,
              }),
            ),
        ],
        selected: {look.cursor},
        onSelectionChanged: (shape) => _set('cursor', shape.single.name),
      ),
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: look.blink,
      onChanged: (on) => _set('blink', on),
      title: Text(l10n.cursorBlinks),
    ),
    const SizedBox(height: 10),
    SettingSlider(
      label: l10n.terminalPadding,
      value: look.padding,
      min: 0,
      max: 32,
      divisions: 16,
      onChanged: (value, save) => _set('padding', value, save),
    ),
    _Labelled(
      l10n.bell,
      SegmentedButton(
        showSelectedIcon: false,
        segments: [
          for (final bell in Bell.values)
            if (bell != Bell.vibrate || _vibrates)
              ButtonSegment(
                value: bell,
                label: Text(switch (bell) {
                  Bell.off => l10n.bellOff,
                  Bell.flash => l10n.bellFlash,
                  Bell.sound => l10n.bellSound,
                  Bell.vibrate => l10n.bellVibrate,
                }),
              ),
        ],
        selected: {
          if (look.bell == Bell.vibrate && !_vibrates) Bell.off else look.bell,
        },
        onSelectionChanged: (bell) => _set('bell', bell.single.name),
      ),
    ),
    const SizedBox(height: 8),
    DropdownButtonFormField(
      isExpanded: true,
      initialValue: _scrollbacks.contains(look.scrollback)
          ? look.scrollback
          : null,
      decoration: InputDecoration(
        labelText: l10n.scrollback,
        helperText: l10n.scrollbackHow,
        hintText: '${look.scrollback}',
      ),
      items: [
        for (final lines in _scrollbacks)
          DropdownMenuItem(value: lines, child: Text(l10n.lineCount('$lines'))),
      ],
      onChanged: (lines) => _set('scrollback', lines!),
    ),
  ];

  static const _scrollbacks = [1000, 5000, 10000, 50000, 100000];

  static bool get _vibrates => defaultTargetPlatform == TargetPlatform.android;
}

class _Labelled extends StatelessWidget {
  const _Labelled(this.label, this.child);

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 8),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: child),
      ],
    ),
  );
}

class _Tiles extends StatelessWidget {
  const _Tiles(this.title, this.tiles);

  final String title;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(title, style: Theme.of(context).textTheme.titleSmall),
      ),
      LayoutBuilder(
        builder: (context, box) {
          final columns = (box.maxWidth / 168).floor().clamp(2, 6);
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final tile in tiles)
                SizedBox(
                  width: (box.maxWidth - 10 * (columns - 1)) / columns - 0.01,
                  child: tile,
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.colors,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final TermColors colors;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final app = Theme.of(context).colorScheme;
    final all = colors.all;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      child: Material(
        color: all[TermColors.background],
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: selected ? app.primary : app.outline,
            width: selected ? 3 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    // Its own text colour, unless that would hide the name.
                    color: colors.textContrast >= 4.5
                        ? all[TermColors.text]
                        : colors.isDark
                        ? Colors.white
                        : Colors.black,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = 5; i < 11; i++)
                      Expanded(
                        child: Container(
                          height: 8,
                          margin: const EdgeInsets.only(right: 3),
                          decoration: BoxDecoration(
                            color: all[i],
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Settings with a terminal that shows them: beside them on wide windows, else above.
class PreviewScaffold extends StatelessWidget {
  const PreviewScaffold({
    super.key,
    required this.title,
    required this.actions,
    required this.look,
    required this.children,
    this.bar,
  });

  final String title;
  final List<Widget> actions;
  final TermLook look;

  /// Below the preview.
  final Widget? bar;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final colors = terminalPrefs.colors(
      look.theme,
      Theme.of(context).colorScheme,
    );
    final preview = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: colors.all[TermColors.background],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Theme.of(context).colorScheme.outline),
            ),
            child: _Preview(look: look, colors: colors),
          ),
        ),
        if (colors.textContrast < 4.5)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                const Icon(Icons.visibility_off_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.hardToRead)),
              ],
            ),
          ),
        if (bar case final bar?)
          Padding(padding: const EdgeInsets.only(top: 6), child: bar),
      ],
    );
    return FormKeys(
      child: Scaffold(
        appBar: AppBar(title: Text(title), actions: actions),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth >= 900;
              final list = ListView(
                padding: EdgeInsets.fromLTRB(16, wide ? 8 : 16, 16, 24),
                children: children,
              );
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: list),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 8, 16, 24),
                            child: preview,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: SizedBox(
                            height: (box.maxHeight * 0.36).clamp(150, 310),
                            child: preview,
                          ),
                        ),
                        Expanded(child: list),
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatefulWidget {
  const _Preview({required this.look, required this.colors});

  final TermLook look;
  final TermColors colors;

  @override
  State<_Preview> createState() => _PreviewState();
}

/// A terminal shows the cursor's shape and blinking only with the focus.
class _Focused extends FocusNode {
  @override
  bool get hasFocus => true;
}

class _PreviewState extends State<_Preview> {
  final _focus = _Focused();
  final _terminal = Terminal(maxLines: 200)
    ..write(
      '\x1b[1;32mme@server\x1b[0m:\x1b[1;34m~\x1b[0m\$ ls\r\n'
      '\x1b[1;34mapp\x1b[0m  \x1b[1;32mdeploy.sh\x1b[0m  notes.txt  \x1b[1;36mlogs\x1b[0m\r\n'
      '\x1b[33mwarning\x1b[0m: 2 files  \x1b[31merror\x1b[0m: 1\r\n'
      'น้ำ ที่นี่ ผู้ใช้ เชื่อมต่อแล้ว\r\n'
      '0O 1lI {}[]() => != "quote"\r\n'
      '${[for (var i = 0; i < 8; i++) '\x1b[4${i}m  '].join()}\x1b[0m\r\n'
      '${[for (var i = 0; i < 8; i++) '\x1b[10${i}m  '].join()}\x1b[0m\r\n'
      '\x1b[1;32mme@server\x1b[0m:\x1b[1;34m~\x1b[0m\$ ',
    );

  @override
  void dispose() {
    _focus.dispose();
    _terminal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: ExcludeFocus(
        child: TerminalView(
          _terminal,
          theme: widget.colors.theme,
          textStyle: terminalStyle(widget.look),
          textScaler: MediaQuery.textScalerOf(context),
          padding: EdgeInsets.all(widget.look.padding),
          cursorType: widget.look.cursor,
          cursorBlink:
              widget.look.blink && !MediaQuery.disableAnimationsOf(context),
          focusNode: _focus,
          hardwareKeyboardOnly: true,
          readOnly: true,
        ),
      ),
    ),
  );
}

/// Edits a theme of the user. Every change is kept at once.
class ThemeEditor extends StatefulWidget {
  const ThemeEditor({super.key, required this.id, this.host});

  final String id;
  final String? host;

  @override
  State<ThemeEditor> createState() => _ThemeEditorState();
}

class _ThemeEditorState extends State<ThemeEditor> {
  late final _name = TextEditingController(
    text: terminalPrefs.ownThemes[widget.id]?.name,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  List<String> _names(L10n l10n) => [
    l10n.colourBackground,
    l10n.colourText,
    l10n.colourCursor,
    l10n.colourSelection,
    for (final bright in [false, true])
      for (final name in [
        l10n.black,
        l10n.red,
        l10n.green,
        l10n.yellow,
        l10n.blue,
        l10n.magenta,
        l10n.cyan,
        l10n.white,
      ])
        bright ? l10n.brightColour(name) : name,
  ];

  Future<void> _pick(TermColors theme, int at, String name) async {
    final color = await showDialog<Color>(
      context: context,
      builder: (_) => _ColorDialog(name: name, was: theme.all[at]),
    );
    if (color != null) {
      terminalPrefs.saveTheme(widget.id, theme.withColor(at, color));
    }
  }

  Future<void> _delete(String name) async {
    final l10n = L10n.of(context);
    final sure = await confirmDelete(
      context,
      l10n.deleteTitle(name),
      l10n.deleteThemeBody,
    );
    if (!sure || !mounted) return;
    Navigator.of(context).pop();
    terminalPrefs.deleteTheme(widget.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: terminalPrefs,
    builder: (context, _) {
      final l10n = L10n.of(context);
      final theme = terminalPrefs.ownThemes[widget.id];
      if (theme == null) return const SizedBox.shrink();
      final names = _names(l10n);
      final faint = theme.faint;
      return PreviewScaffold(
        title: l10n.editTheme,
        actions: [
          IconButton(
            onPressed: () => _delete(theme.name),
            tooltip: l10n.delete,
            icon: const Icon(Icons.delete_outline),
          ),
          const SizedBox(width: 8),
        ],
        look: terminalPrefs.look(widget.host),
        children: [
          const SizedBox(height: 6),
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: l10n.name),
            onChanged: (name) {
              if (name.trim().isNotEmpty) {
                terminalPrefs.saveTheme(widget.id, theme.named(name.trim()));
              }
            },
          ),
          const SizedBox(height: 10),
          if (faint.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                l10n.faintColours(faint.map((i) => names[i]).join(', ')),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          for (final (i, name) in names.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: _Swatch(theme.all[i]),
              title: Text(name),
              trailing: Text(
                '#${formatHex(theme.all[i])}',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontFamily: terminalFonts.first),
              ),
              onTap: () => _pick(theme, i, name),
            ),
        ],
      );
    },
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.color, {this.size = 32});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Theme.of(context).colorScheme.outline),
    ),
  );
}

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({required this.name, required this.was});

  final String name;
  final Color was;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late var _color = HSVColor.fromColor(widget.was);
  late final _hex = TextEditingController(text: formatHex(widget.was));
  bool _wrong = false;

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _slide(HSVColor color) => setState(() {
    _color = color;
    _wrong = false;
    _hex.text = formatHex(color.toColor());
  });

  // The exact code, not what the sliders make of it.
  void _save() {
    // Enter can come before the last letter is drawn.
    if (_wrong) return;
    Navigator.pop(context, parseHex(_hex.text) ?? _color.toColor());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    String percent(double value) => '${(value * 100).round()}%';
    return AlertDialog(
      title: Text(widget.name),
      scrollable: true,
      content: SizedBox(
        width: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _Swatch(_color.toColor(), size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: TextField(
                    controller: _hex,
                    autofocus: byKeyboard,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _save(),
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: l10n.colourCode,
                      prefixText: '#',
                      errorText: _wrong ? l10n.colourCodeWrong : null,
                    ),
                    onChanged: (text) => setState(() {
                      final color = parseHex(text);
                      _wrong = color == null;
                      if (color != null) _color = HSVColor.fromColor(color);
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SettingSlider(
              label: l10n.hue,
              value: _color.hue,
              min: 0,
              max: 360,
              divisions: 360,
              format: (value) => '${value.round()}°',
              onChanged: (value, _) =>
                  _slide(_color.withHue(value.clamp(0, 359.9))),
            ),
            SettingSlider(
              label: l10n.saturation,
              value: _color.saturation,
              min: 0,
              max: 1,
              divisions: 100,
              format: percent,
              onChanged: (value, _) => _slide(_color.withSaturation(value)),
            ),
            SettingSlider(
              label: l10n.lightness,
              value: _color.value,
              min: 0,
              max: 1,
              divisions: 100,
              format: percent,
              onChanged: (value, _) => _slide(_color.withValue(value)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _wrong ? null : _save, child: Text(l10n.save)),
      ],
    );
  }
}
