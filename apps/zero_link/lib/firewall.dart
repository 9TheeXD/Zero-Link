import 'dart:convert';
import 'dart:io';

/// Windows Firewall access for this program. Free of Flutter, so CI can run the real script.
class Firewall {
  /// The installer and CI use this exact name.
  static String ruleName(String exe) => 'Zero Link ($exe)';

  /// The second rule, which is there while paired devices may come in over the internet.
  static String outsideRuleName(String exe) => 'Zero Link outside ($exe)';

  /// Must run elevated. Exits 0 once the rules are in place.
  static String script(String exe, {bool outside = false}) {
    final path = exe.replaceAll("'", "''");
    // Blocking beats allowing, and cancelling Windows' own prompt leaves block rules behind.
    return '''
\$exe = '$path'
\$netsh = "\$env:SystemRoot\\System32\\netsh.exe"
& \$netsh advfirewall firewall delete rule name=all dir=in "program=\$exe" | Out-Null
& \$netsh advfirewall firewall add rule "name=Zero Link (\$exe)" dir=in action=allow protocol=UDP profile=any remoteip=localsubnet "program=\$exe" | Out-Null
${outside ? '& \$netsh advfirewall firewall add rule "name=Zero Link outside (\$exe)" dir=in action=allow protocol=UDP profile=any remoteip=any "program=\$exe" | Out-Null\n' : ''}exit \$LASTEXITCODE
''';
  }

  /// For PowerShell's -EncodedCommand, which takes base64 of UTF-16LE.
  static String encode(String script) => base64Encode([
    for (final unit in script.codeUnits) ...[unit & 0xff, unit >> 8],
  ]);

  static String _system(String path) =>
      '${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\System32\\$path';

  Future<bool> isAllowed() => _has(ruleName(Platform.resolvedExecutable));

  Future<bool> isOpenOutside() =>
      _has(outsideRuleName(Platform.resolvedExecutable));

  Future<bool> _has(String rule) async {
    final result = await Process.run(_system('netsh.exe'), [
      'advfirewall',
      'firewall',
      'show',
      'rule',
      'name=$rule',
    ]);
    return result.exitCode == 0;
  }

  /// Shows Windows' administrator prompt and returns when it is answered and done. Without [outside]
  /// only the devices of the same network are let in from then on.
  Future<void> allow({bool outside = false}) async {
    final powershell = _system(r'WindowsPowerShell\v1.0\powershell.exe');
    final command = encode(
      script(Platform.resolvedExecutable, outside: outside),
    );
    await Process.run(powershell, [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      "Start-Process -FilePath '$powershell' -Verb RunAs -Wait -WindowStyle Hidden "
          "-ArgumentList '-NoProfile','-NonInteractive','-EncodedCommand','$command'",
    ]);
  }
}
