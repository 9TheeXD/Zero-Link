import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart' show errorText;
import '../cards.dart';
import '../l10n/l10n.dart';
import '../widgets.dart';
import 'deck.dart';
import 'deck_editor.dart';
import 'runner.dart';

/// Shows all that the buttons of a file would do, before anything of it is kept. Pops with the deck.
class DeckImport extends StatefulWidget {
  const DeckImport({super.key});

  @override
  State<DeckImport> createState() => _DeckImportState();
}

class _DeckImportState extends State<DeckImport> {
  MacroDeck? _found;
  String? _failure;

  Future<void> _choose() async {
    final l10n = L10n.of(context);
    MacroDeck? found;
    String? failure;
    try {
      final file = await openFile();
      if (file == null) return;
      if (await file.length() > MacroDeck.maxBytes) {
        throw const DeckRefused(Refusal.tooBig);
      }
      found = MacroDeck.read(await file.readAsString());
    } on DeckRefused catch (e) {
      failure = refusalText(l10n, e);
    } on FormatException {
      // Not even a text.
      failure = l10n.deckNotOne;
    } catch (e) {
      failure = errorText(e);
    }
    if (!mounted) return;
    setState(() {
      _found = found;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final found = _found;
    final text = Theme.of(context).textTheme;
    // Keys can open a terminal and type into it, too.
    final risky =
        found != null &&
        found.pages.any(
          (page) => page.buttons.any(
            (button) => button.acts.any(
              (act) => const {
                Do.keys,
                Do.text,
                Do.open,
                Do.script,
              }.contains(act.kind),
            ),
          ),
        );
    return PanelPage(
      title: l10n.deckImport,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.deckImportHow),
          if (_failure case final failure?) ErrorLine(failure),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.tonalIcon(
              onPressed: _choose,
              icon: const Icon(Icons.file_open_outlined),
              label: Text(
                found == null ? l10n.chooseFile : l10n.chooseOtherFile,
              ),
            ),
          ),
          if (found != null) ...[
            if (risky) ErrorLine(l10n.deckImportRisky),
            for (final page in found.pages) ...[
              SectionTitle(
                [
                  page.name,
                  if (page.program.isNotEmpty) page.program,
                ].join(' · '),
              ),
              if (page.buttons.isEmpty) Text(l10n.deckImportEmpty),
              for (final button in page.buttons)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Icon(deckIcons[button.icon]),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              button.label.isEmpty
                                  ? l10n.deckNoName
                                  : button.label,
                              style: text.titleSmall,
                            ),
                            // All of it, however long: it is what is decided on.
                            Text(
                              button.acts
                                  .map((act) => sayAct(l10n, act, whole: true))
                                  .join('\n'),
                              style: text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              autofocus: byKeyboard,
              onPressed: () => Navigator.pop(context, found),
              child: Text(l10n.deckImportAdd(found.pages.length)),
            ),
          ],
        ],
      ),
    );
  }
}
