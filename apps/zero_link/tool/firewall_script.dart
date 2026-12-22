import 'dart:io';

import 'package:zero_link/firewall.dart';

/// Prints what the app runs elevated, ready for `powershell -EncodedCommand`.
void main(List<String> args) =>
    stdout.writeln(Firewall.encode(Firewall.script(args.single)));
