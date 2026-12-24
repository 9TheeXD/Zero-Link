import 'dart:io';

import 'package:zero_link/firewall.dart';

/// Prints what the app runs elevated, ready for `powershell -EncodedCommand`. The program, then
/// `outside` to let the internet in.
void main(List<String> args) => stdout.writeln(
  Firewall.encode(
    Firewall.script(args.first, outside: args.skip(1).contains('outside')),
  ),
);
