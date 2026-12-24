import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart' show TerminalTheme;

/// The 20 colours of a terminal: background, text, cursor, selection, then the 16 of programs.
class TermColors {
  const TermColors(this.name, this.all);

  final String name;
  final List<Color> all;

  static const background = 0, text = 1, cursor = 2, selection = 3, first = 4;

  /// Null unless [value] holds 20 colours written as `rrggbb`.
  static TermColors? read(String name, Object? value) {
    if (value is! String) return null;
    final all = [for (final hex in value.split(' ')) ?parseHex(hex)];
    return all.length == 20 ? TermColors(name, all) : null;
  }

  String write() => all.map(formatHex).join(' ');

  bool get isDark => all[background].computeLuminance() < 0.2;

  double get textContrast => contrast(all[text], all[background]);

  /// The program colours that are hard to see. The one nearest to the background is made to be.
  List<int> get faint => [
    for (var i = first; i < 20; i++)
      if (i != (isDark ? first : first + 7) &&
          (isDark || i != 19) &&
          contrast(all[i], all[background]) < 2)
        i,
  ];

  TermColors withColor(int at, Color color) =>
      TermColors(name, List.of(all)..[at] = color);

  TermColors named(String name) => TermColors(name, all);

  TerminalTheme get theme => TerminalTheme(
    background: all[0],
    foreground: all[1],
    cursor: all[2],
    selection: all[3],
    black: all[4],
    red: all[5],
    green: all[6],
    yellow: all[7],
    blue: all[8],
    magenta: all[9],
    cyan: all[10],
    white: all[11],
    brightBlack: all[12],
    brightRed: all[13],
    brightGreen: all[14],
    brightYellow: all[15],
    brightBlue: all[16],
    brightMagenta: all[17],
    brightCyan: all[18],
    brightWhite: all[19],
    searchHitBackground: all[7],
    searchHitBackgroundCurrent: all[2],
    searchHitForeground: all[0],
  );
}

/// From 1 to 21, as WCAG counts it. Text needs 4.5.
double contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

Color? parseHex(String text) {
  final match = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(text.trim());
  return match == null
      ? null
      : Color(0xFF000000 | int.parse(match[1]!, radix: 16));
}

String formatHex(Color color) =>
    (color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');

final zeroDark = TermColors.read(
  'Zero Link Dark',
  '0b1411 e0ebe5 5fd6b2 26453c '
      '33473f ff8a80 6fdca8 f0cb6b 85b4ff e29bef 6bd5e1 cfddd6 '
      '82988e ffb0a8 9cebc5 ffe19a b0cfff f1c2f8 a2e9f1 ffffff',
)!;

final zeroBlack = zeroDark
    .withColor(TermColors.background, const Color(0xFF000000))
    .named('Zero Link Black');

final zeroLight = TermColors.read(
  'Zero Link Light',
  'fafcfa 11201b 00664f bedfd5 '
      '11201b b3261e 0b6b3f 7d5700 1f55c4 8e2a9e 00687a 55675f '
      '495c54 c4362c 12784a 8a6100 2a63d4 a23ab3 007689 33453d',
)!;

/// Every ready-made theme by name, ours first.
final Map<String, TermColors> themes = {
  for (final theme in [zeroDark, zeroBlack, zeroLight]) theme.name: theme,
  for (final (name, _, colors) in _presets)
    name: TermColors.read(name, colors)!,
};

/// What the licences page says about them.
Iterable<(List<String>, String)> get themeLicences => [
  for (final MapEntry(key: id, value: by) in _authors.entries)
    (
      [
        for (final (name, author, _) in _presets)
          if (author == id) name,
      ],
      'Copyright (c) ${by.year}${by.year.isEmpty ? '' : ' '}${by.name}\n'
          'https://github.com/${by.project}\n\n$_mit',
    ),
];

// Colours converted from the iTerm2-Color-Schemes and alacritty-theme collections.
const _presets = [
  (
    'Dracula',
    'dracula',
    '282a36 f8f8f2 f8f8f2 44475a 21222c ff5555 50fa7b f1fa8c bd93f9 ff79c6 8be9fd f8f8f2 6272a4 ff6e6e 69ff94 ffffa5 d6acff ff92df a4ffff ffffff',
  ),
  (
    'Nord',
    'nord',
    '2e3440 d8dee9 eceff4 eceff4 3b4252 bf616a a3be8c ebcb8b 81a1c1 b48ead 88c0d0 e5e9f0 596377 bf616a a3be8c ebcb8b 81a1c1 b48ead 8fbcbb eceff4',
  ),
  (
    'Gruvbox Dark',
    'gruvbox',
    '282828 ebdbb2 ebdbb2 665c54 282828 cc241d 98971a d79921 458588 b16286 689d6a a89984 928374 fb4934 b8bb26 fabd2f 83a598 d3869b 8ec07c ebdbb2',
  ),
  (
    'Gruvbox Light',
    'gruvbox',
    'fbf1c7 3c3836 3c3836 3c3836 fbf1c7 cc241d 98971a d79921 458588 b16286 689d6a 7c6f64 928374 9d0006 79740e b57614 076678 8f3f71 427b58 3c3836',
  ),
  (
    'Solarized Dark',
    'solarized',
    '002b36 839496 839496 073642 073642 dc322f 859900 b58900 268bd2 d33682 2aa198 eee8d5 335e69 cb4b16 586e75 657b83 839496 6c71c4 93a1a1 fdf6e3',
  ),
  (
    'Solarized Light',
    'solarized',
    'fdf6e3 657b83 657b83 eee8d5 073642 dc322f 859900 b58900 268bd2 d33682 2aa198 bbb5a2 002b36 cb4b16 586e75 657b83 839496 6c71c4 93a1a1 fdf6e3',
  ),
  (
    'Tokyo Night',
    'tokyo',
    '1a1b26 a9b1d6 a9b1d6 3e4052 32344a f7768e 9ece6a e0af68 7aa2f7 ad8ee6 449dab 787c99 444b6a ff7a93 b9f27c ff9e64 7da6ff bb9af7 0db9d7 acb0d0',
  ),
  (
    'Tokyo Night Storm',
    'tokyo',
    '24283b a9b1d6 a9b1d6 454a62 32344a f7768e 9ece6a e0af68 7aa2f7 ad8ee6 449dab 9699a8 444b6a ff7a93 b9f27c ff9e64 7da6ff bb9af7 0db9d7 acb0d0',
  ),
  (
    'Tokyo Night Light',
    'tokyo',
    'd6d8df 343b58 363c4d bdc0cc 343b58 8c4351 33635c 8f5e15 2959aa 7b43ba 006c86 707280 343b58 8c4351 33635c 8f5e15 2959aa 7b43ba 006c86 707280',
  ),
  (
    'Catppuccin Mocha',
    'catppuccin',
    '1e1e2e cdd6f4 f5e0dc f5e0dc 45475a f38ba8 a6e3a1 f9e2af 89b4fa f5c2e7 94e2d5 bac2de 585b70 f7aec2 c2ecbf fcd682 aeccfc f398da b1eae1 a6adc8',
  ),
  (
    'Catppuccin Macchiato',
    'catppuccin',
    '24273a cad3f5 f4dbd6 f4dbd6 494d64 ed8796 a6da95 eed49f 8aadf4 f5bde6 8bd5ca b8c0e0 5b6078 f2a7b2 bde3b0 f4e3c1 adc5f7 f493da a5ded6 a5adcb',
  ),
  (
    'Catppuccin Frappé',
    'catppuccin',
    '303446 c6d0f5 f2d5cf f2d5cf 51576d e78284 a6d189 e5c890 8caaee f4b8e4 81c8be b5bfe2 626880 eda0a2 b9dba2 ecd7ae adc2f3 f38ed8 98d2ca a5adce',
  ),
  (
    'Catppuccin Latte',
    'catppuccin',
    'eff1f5 4c4f69 dc8a78 dc8a78 bcc0cc d20f39 40a02b df8e1d 1e66f5 ea76cb 179299 5c5f77 acb0be e7103f 46b02f e49931 3878f6 ef95d7 19a1a8 6c6f85',
  ),
  (
    'Rosé Pine',
    'rosepine',
    '191724 e0def4 e0def4 403d52 26233a eb6f92 31748f f6c177 9ccfd8 c4a7e7 ebbcba e0def4 6e6a86 eb6f92 31748f f6c177 9ccfd8 c4a7e7 ebbcba e0def4',
  ),
  (
    'Rosé Pine Moon',
    'rosepine',
    '232136 e0def4 e0def4 44415a 393552 eb6f92 3e8fb0 f6c177 9ccfd8 c4a7e7 ea9a97 e0def4 6e6a86 eb6f92 3e8fb0 f6c177 9ccfd8 c4a7e7 ea9a97 e0def4',
  ),
  (
    'Rosé Pine Dawn',
    'rosepine',
    'faf4ed 575279 575279 dfdad9 f2e9e1 b4637a 286983 ea9d34 56949f 907aa9 d7827e 575279 9893a5 b4637a 286983 ea9d34 56949f 907aa9 d7827e 575279',
  ),
  (
    'Kanagawa Wave',
    'kanagawa',
    '1f1f28 dcd7ba dcd7ba dcd7ba 090618 c34043 76946a c0a36e 7e9cd8 957fb8 6a9589 c8c093 727169 e82424 98bb6c e6c384 7fb4ca 938aa9 7aa89f dcd7ba',
  ),
  (
    'Kanagawa Dragon',
    'kanagawa',
    '181616 c5c9c5 c8c093 c5c9c5 0d0c0c c4746e 8a9a7b c4b28a 8ba4b0 a292a3 8ea4a2 c8c093 a6a69c e46876 87a987 e6c384 7fb4ca 938aa9 7aa89f c5c9c5',
  ),
  (
    'Kanagawa Lotus',
    'kanagawa',
    'f2ecbc 545464 43436c 545464 1f1f28 c84053 6f894e 77713f 4d699b b35b79 597b75 545464 8a8980 d7474b 6e915f 836f4a 6693bf 624c83 5e857a 43436c',
  ),
  (
    'Everforest Dark',
    'everforest',
    '232a2e d3c6aa e69875 543a48 7a8478 e67e80 a7c080 dbbc7f 7fbbb3 d699b6 83c092 f2efdf a6b0a0 f85552 8da101 dfa000 3a94c5 df69ba 35a77c fffbef',
  ),
  (
    'Everforest Light',
    'everforest',
    'efebd4 5c6a72 f57d26 eaedc8 7a8478 e67e80 9ab373 c1a266 7fbbb3 d699b6 83c092 b2af9f a6b0a0 f85552 8da101 dfa000 3a94c5 df69ba 35a77c fffbef',
  ),
  (
    'Ayu Dark',
    'ayu',
    '0b0e14 bfbdb6 e6b450 409fff 11151c ea6c73 7fd962 f9af4f 53bdfa cda1fa 90e1c6 c7c7c7 686868 f07178 aad94c ffb454 59c2ff d2a6ff 95e6cb ffffff',
  ),
  (
    'Ayu Mirage',
    'ayu',
    '1f2430 cccac2 ffcc66 409fff 171b24 ed8274 87d96c facc6e 6dcbfa dabafa 90e1c6 c7c7c7 686868 f28779 d5ff80 ffd173 73d0ff dfbfff 95e6cb ffffff',
  ),
  (
    'Ayu Light',
    'ayu',
    'f8f9fa 5c6166 ffaa33 035bd6 000000 ea6c6d 6cbf43 eca944 3199e1 9e75c7 46ba94 bababa 686868 f07171 86b300 f2ae49 399ee6 a37acc 4cbf99 d1d1d1',
  ),
  (
    'Night Owl',
    'nightowl',
    '011627 d6deeb 7e57c2 5f7e97 011627 ef5350 22da6e addb67 82aaff c792ea 21c7a8 ffffff 575656 ef5350 22da6e ffeb95 82aaff c792ea 7fdbca ffffff',
  ),
  (
    'Light Owl',
    'nightowl',
    'fbfbfb 403f53 403f53 e0e0e0 403f53 de3d3b 08916a e0af02 288ed7 d6438a 2aa298 bdbdbd 989fb1 de3d3b 08916a daaa01 288ed7 d6438a 2aa298 f0f0f0',
  ),
  (
    'Nightfox',
    'nightfox',
    '192330 cdcecf cdcecf 2b3b51 393b44 c94f6d 81b29a dbc074 719cd6 9d79d6 63cdcf dfdfe0 575860 d16983 8ebaa4 e0c989 86abdc baa1e2 7ad5d6 e4e4e5',
  ),
  (
    'Duskfox',
    'nightfox',
    '232136 e0def4 e0def4 433c59 393552 eb6f92 a3be8c f6c177 569fba c4a7e7 9ccfd8 e0def4 544d8a f083a2 b1d196 f9cb8c 65b1cd ccb1ed a6dae3 e2e0f7',
  ),
  (
    'Nordfox',
    'nightfox',
    '2e3440 cdcecf cdcecf 3e4a5b 3b4252 bf616a a3be8c ebcb8b 81a1c1 b48ead 88c0d0 e5e9f0 53648d d06f79 b1d196 f0d399 8cafd2 c895bf 93ccdc e7ecf4',
  ),
  (
    'Terafox',
    'nightfox',
    '152528 e6eaea e6eaea 293e40 2f3239 e85c51 7aa4a1 fda47f 5a93aa ad5c7c a1cdd8 ebebeb 4e5157 eb746b 8eb2af fdb292 73a3b7 b97490 afd4de eeeeee',
  ),
  (
    'Carbonfox',
    'nightfox',
    '161616 f2f4f8 f2f4f8 2a2a2a 282828 ee5396 25be6a 08bdba 78a9ff be95ff 33b1ff dfdfe0 484848 f16da6 46c880 2dc7c4 8cb6ff c8a5ff 52bdff e4e4e5',
  ),
  (
    'Dayfox',
    'nightfox',
    'f6f2ee 3d2b5a 3d2b5a e7d2be 352c24 a5222f 396847 ac5402 2848a9 6e33ce 287980 bfb6ae 534c45 b3434e 577f63 b86e28 4863b6 8452d5 488d93 f4ece6',
  ),
  (
    'Dawnfox',
    'nightfox',
    'faf4ed 575279 575279 d0d8d8 575279 b4637a 618774 ea9d34 286983 907aa9 56949f b2b6bd 5f5695 c26d85 629f81 eea846 2d81a3 9a80b9 5ca7b4 e6ebf3',
  ),
  (
    'Iceberg Dark',
    'iceberg',
    '161821 c6c8d1 c6c8d1 c6c8d1 1e2132 e27878 b4be82 e2a478 84a0c6 a093c7 89b8c2 c6c8d1 6b7089 e98989 c0ca8e e9b189 91acd1 ada0d3 95c4ce d2d4de',
  ),
  (
    'Iceberg Light',
    'iceberg',
    'e8e9ec 33374c 33374c 33374c dcdfe7 cc517a 668e3d c57339 2d539e 7759b4 3f83a6 33374c 8389a3 cc3768 598030 b6662d 22478e 6845ad 327698 262a3f',
  ),
  (
    'GitHub Dark',
    'github',
    '0d1117 f0f6fc 2f81f7 f0f6fc 2f3742 ff7b72 3fb950 d29922 58a6ff be8fff 39c5cf f0f6fc 656c76 ffa198 56d364 e3b341 79c0ff d2a8ff 56d4dd ffffff',
  ),
  (
    'GitHub Dark Dimmed',
    'github',
    '212830 d1d7e0 539bf5 d1d7e0 2f3742 f47067 57ab5a c69026 539bf5 b083f0 39c5cf f0f6fc 656c76 ff938a 6bc46d daaa3f 6cb6ff dcbdfb 56d4dd cdd9e5',
  ),
  (
    'GitHub Light',
    'github',
    'ffffff 1f2328 0969da 1f2328 1f2328 cf222e 116329 4d2d00 0969da 8250df 1b7c83 59636e 393f46 a40e26 1a7f37 633c01 218bff a475f9 3192aa 818b98',
  ),
  (
    'Tomorrow Night',
    'tomorrow',
    '1d1f21 c5c8c6 c5c8c6 373b41 000000 cc6666 b5bd68 f0c674 81a2be b294bb 8abeb7 ffffff 4c4c4c cc6666 b5bd68 f0c674 81a2be b294bb 8abeb7 ffffff',
  ),
  (
    'Tomorrow',
    'tomorrow',
    'ffffff 4d4d4c 4d4d4c d6d6d6 000000 c82829 718c00 eab700 4271ae 8959a8 3e999f bfbfbf 000000 c82829 718c00 eab700 4271ae 8959a8 3e999f ffffff',
  ),
  (
    'Horizon',
    'horizon',
    '1c1e26 d5d8da 6c6f93 6c6f93 000000 e95678 29d398 fab795 26bbd9 ee64ac 59e1e3 e5e5e5 666666 ec6a88 3fdaa4 fbc3a7 3fc4de f075b5 6be4e6 e5e5e5',
  ),
  (
    'Snazzy',
    'snazzy',
    '1e1f29 ebece6 e4e4e4 81aec6 000000 fc4346 50fb7c f0fb8c 49baff fc4cb4 8be9fe ededec 555555 fc4346 50fb7c f0fb8c 49baff fc4cb4 8be9fe ededec',
  ),
  (
    'Oxocarbon',
    'oxocarbon',
    '161616 f2f4f8 ffffff 393939 161616 00dfdb 00b4ff ff4297 00c15a c693ff ff74b8 f2f4f8 585858 00dfdb 00b4ff ff4297 00c15a c693ff ff74b8 f2f4f8',
  ),
  (
    'Moonfly',
    'moonfly',
    '080808 bdbdbd 9e9e9e b2ceee 323437 ff5454 8cc85f e3c78a 80a0ff cf87e8 79dac8 c6c6c6 949494 ff5189 36c692 c6c684 74b2ff ae81ff 85dc85 e4e4e4',
  ),
  (
    'Vesper',
    'vesper',
    '101010 ffffff acb1ab 988049 101010 f5a191 90b99f e6b99d aca1cf e29eca ea83a5 a0a0a0 7e7e7e ff8080 99ffe4 ffc799 b9aeda ecaad6 f591b2 ffffff',
  ),
  (
    'Flexoki Dark',
    'flexoki',
    '100f0f cecdc3 cecdc3 403e3c 100f0f d14d41 879a39 d0a215 4385be ce5d97 3aa99f 878580 575653 af3029 66800b ad8301 205ea6 a02f6f 24837b cecdc3',
  ),
  (
    'Flexoki Light',
    'flexoki',
    'fffcf0 100f0f 100f0f cecdc3 100f0f af3029 66800b ad8301 205ea6 a02f6f 24837b 6f6e69 b7b5ac d14d41 879a39 d0a215 4385be ce5d97 3aa99f cecdc3',
  ),
  (
    'Selenized Dark',
    'selenized',
    '103c48 adbcbc adbcbc 184956 184956 fa5750 75b938 dbb32d 4695f7 f275be 41c7b9 adbcbc 72898f ff665c 84c747 ebc13d 58a3ff ff84cd 53d6c7 cad8d9',
  ),
  (
    'Selenized Black',
    'selenized',
    '181818 b9b9b9 777777 3b3b3b 252525 ed4a46 70b433 dbb32d 368aeb eb6eb7 3fc5b7 b9b9b9 777777 ff5e56 83c746 efc541 4f9cfe ff81ca 56d8c9 dedede',
  ),
  (
    'Selenized Light',
    'selenized',
    'fbf3db 53676d 53676d ece3cc ece3cc d2212d 489100 ad8900 0072d4 ca4898 009c8f 53676d 909995 cc1729 428b00 a78300 006dce c44392 00978a 3a4d53',
  ),
  (
    'Srcery',
    'srcery',
    '1c1b19 fce8c3 fbb829 fce8c3 1c1b19 ef2f27 519f50 fbb829 2c78bf e02c6d 0aaeb3 baa67f 918175 f75341 98bc37 fed06e 68a8e4 ff5c8f 2be4d0 fce8c3',
  ),
  (
    'Melange Dark',
    'melange',
    '292522 ece1d7 ece1d7 ece1d7 34302c bd8183 78997a e49b5d 7f91b2 b380b0 7b9695 c1a78e 867462 d47766 85b695 ebc06d a3a9ce cf9bc2 89b3b6 ece1d7',
  ),
  (
    'Melange Light',
    'melange',
    'f1f1f1 54433a 54433a 54433a e9e1db c77b8b 6e9b72 bc5c00 7892bd be79bb 739797 7d6658 a98a78 bf0021 3a684a a06d00 465aa4 904180 3d6568 54433a',
  ),
  (
    'Poimandres',
    'poimandres',
    '1a1e28 a6accd ffffff a6accd 1a1e28 d0679d 5de4c7 fffac2 89ddff fcc5e9 add7ff ffffff a6accd d0679d 5de4c7 fffac2 add7ff fae4fc 89ddff ffffff',
  ),
  (
    'Sonokai',
    'sonokai',
    '2c2e34 e2e2e3 e2e2e3 414550 181819 fc5d7c 9ed072 e7c664 76cce0 b39df3 f39660 e2e2e3 7f8490 fc5d7c 9ed072 e7c664 76cce0 b39df3 f39660 e2e2e3',
  ),
  (
    'Edge Light',
    'edge',
    'fafafa 4b505b 3a8b84 e3eaf6 fafafa d05858 608e32 be7e05 5079be b05ccc 3a8b84 8790a0 afb8c2 e17373 76af6f deb974 6996e0 bf75d6 5dbbc1 7e869b',
  ),
  (
    'Atom One Dark',
    'atom',
    '21252b abb2bf 528bff 323844 21252b e06c75 98c379 e5c07b 61afef c678dd 56b6c2 abb2bf 767676 e06c75 98c379 e5c07b 61afef c678dd 56b6c2 abb2bf',
  ),
  (
    'Atom One Light',
    'atom',
    'fafafa 383a42 526fff d0dffc 000000 de3e35 3f953a d2b67c 2f5af3 950095 0184bc bbbbbb 000000 de3e35 3f953a d2b67c 2f5af3 a00095 0184bc ffffff',
  ),
  (
    'Synthwave ’84',
    'synthwave',
    '2a2139 f0eff1 72f1b8 181521 fefefe f97e72 72f1b8 fede5d 6d77b3 c792ea f772e0 fefefe fefefe f88414 72f1b8 fff951 36f9f6 e1acff f92aad fefefe',
  ),
  (
    'Vague',
    'vague',
    '141415 cdcdcd cdcdcd 252530 252530 d8647e 7fa563 f3be7c 6e94b2 bb9dbd aeaed1 cdcdcd 606079 e08398 99b782 f5cb96 8ba9c1 c9b1ca bebeda d7d7d7',
  ),
  (
    'Aura',
    'aura',
    '15141b edecee a277ff a277ff 110f18 ff6767 61ffca ffca85 a277ff a277ff 61ffca edecee 4d4d4d ffca85 a277ff ffca85 a277ff a277ff 61ffca edecee',
  ),
  (
    'PaperColor Dark',
    'papercolor',
    '1c1c1c 808080 808080 353535 1c1c1c af005f 5faf00 d7af5f 5fafd7 808080 d7875f d0d0d0 585858 5faf5f afd700 af87d7 ffaf00 ffaf00 00afaf 5f8787',
  ),
  (
    'PaperColor Light',
    'papercolor',
    'eeeeee 444444 444444 c4c4c4 eeeeee af0000 008700 5f8700 0087af 878787 005f87 444444 bcbcbc d70000 d70087 8700af d75f00 d75f00 005faf 005f87',
  ),
];

/// All of these projects are under the MIT licence.
const _authors = {
  'dracula': (
    name: 'Dracula Theme',
    year: '2023',
    project: 'dracula/dracula-theme',
  ),
  'nord': (name: 'Sven Greb', year: '2016', project: 'nordtheme/nord'),
  'gruvbox': (name: 'morhetz', year: '', project: 'morhetz/gruvbox'),
  'solarized': (
    name: 'Ethan Schoonover',
    year: '2011',
    project: 'altercation/solarized',
  ),
  'tokyo': (
    name: 'Enkia',
    year: '2018',
    project: 'tokyo-night/tokyo-night-vscode-theme',
  ),
  'catppuccin': (
    name: 'Catppuccin',
    year: '2021',
    project: 'catppuccin/catppuccin',
  ),
  'rosepine': (
    name: 'Rosé Pine',
    year: '2023',
    project: 'rose-pine/rose-pine-theme',
  ),
  'kanagawa': (
    name: 'Tommaso Laurenzi',
    year: '2021',
    project: 'rebelot/kanagawa.nvim',
  ),
  'everforest': (name: 'sainnhe', year: '2019', project: 'sainnhe/everforest'),
  'ayu': (
    name: 'Konstantin Pschera',
    year: '',
    project: 'ayu-theme/ayu-colors',
  ),
  'nightowl': (
    name: 'Sarah Drasner',
    year: '2018',
    project: 'sdras/night-owl-vscode-theme',
  ),
  'nightfox': (
    name: 'James Simpson',
    year: '2021',
    project: 'EdenEast/nightfox.nvim',
  ),
  'papercolor': (
    name: 'Nikyle Nguyen',
    year: '2015-2020',
    project: 'NLKNguyen/papercolor-theme',
  ),
  'iceberg': (name: 'cocopon', year: '2014', project: 'cocopon/iceberg.vim'),
  'github': (
    name: 'Primer',
    year: '2020',
    project: 'primer/github-vscode-theme',
  ),
  'tomorrow': (
    name: 'Chris Kempson',
    year: '2011',
    project: 'chriskempson/tomorrow-theme',
  ),
  'horizon': (
    name: 'Jonathan Olaleye',
    year: '2018',
    project: 'jolaleye/horizon-theme-vscode',
  ),
  'snazzy': (
    name: 'Sindre Sorhus',
    year: '',
    project: 'sindresorhus/hyper-snazzy',
  ),
  'oxocarbon': (
    name: 'Riccardo Mazzarini',
    year: '2022',
    project: 'nyoom-engineering/oxocarbon.nvim',
  ),
  'moonfly': (
    name: 'vim-moonfly-colors authors',
    year: '2017',
    project: 'bluz71/vim-moonfly-colors',
  ),
  'vesper': (
    name: 'Rauno Freiberg',
    year: '2023',
    project: 'raunofreiberg/vesper',
  ),
  'flexoki': (name: 'Steph Ango', year: '2023', project: 'kepano/flexoki'),
  'selenized': (
    name: 'Jan Warchoł',
    year: '2021',
    project: 'jan-warchol/selenized',
  ),
  'srcery': (
    name: 'morhetz and the Srcery authors',
    year: '2018',
    project: 'srcery-colors/srcery-vim',
  ),
  'melange': (
    name: 'Sergio Alejandro Vargas',
    year: '2021',
    project: 'savq/melange-nvim',
  ),
  'poimandres': (
    name: 'drcmda',
    year: '2023',
    project: 'drcmda/poimandres-theme',
  ),
  'sonokai': (name: 'sainnhe', year: '2020', project: 'sainnhe/sonokai'),
  'edge': (name: 'Sainnhepark', year: '2019', project: 'sainnhe/edge'),
  'atom': (name: 'GitHub Inc.', year: '2016', project: 'atom/one-dark-syntax'),
  'synthwave': (
    name: 'Robb Owen',
    year: '2019',
    project: 'robb0wen/synthwave-vscode',
  ),
  'vague': (
    name: 'Alberto Hernandez',
    year: '2024',
    project: 'vague2k/vague.nvim',
  ),
  'aura': (
    name: 'Dalton Menezes',
    year: '2021',
    project: 'daltonmenezes/aura-theme',
  ),
};

const _mit = '''
Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.''';
