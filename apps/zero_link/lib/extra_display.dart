import 'dart:io';

/// The driver of the extra display, which `main.cpp` installs from the folder beside this program.
class ExtraDisplayDriver {
  /// Leaves it the displays that are on, with one more to turn on when it is to `add`, and gives them the
  /// sizes of tablets. Shows Windows' administrator prompt, and the first time Windows asks whether to
  /// trust who made the driver. Returns when all is answered and done.
  Future<void> fit({bool add = false}) async {
    final system = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    String quoted(String text) => "'${text.replaceAll("'", "''")}'";
    await Process.run(
      '$system\\System32\\WindowsPowerShell\\v1.0\\powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        'Start-Process -FilePath ${quoted(Platform.resolvedExecutable)} '
            "-Verb RunAs -Wait -ArgumentList '--extra-display','${add ? 'install' : 'fit'}'",
      ],
    );
  }
}
