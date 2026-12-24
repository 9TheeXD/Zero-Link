import 'dart:io';

/// The driver of the extra display, which `main.cpp` installs from the folder beside this program.
class ExtraDisplayDriver {
  /// Makes sure that there is a display to turn on. Shows Windows' administrator prompt, and the first
  /// time Windows asks whether to trust who made the driver. Returns when all is answered and done.
  /// Those that are [lent] to a viewer are gone when more had to be made.
  Future<void> install({List<String> lent = const []}) async {
    final system = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    String quoted(String text) => "'${text.replaceAll("'", "''")}'";
    final args = ['--extra-display', 'install', ...lent].map(quoted).join(',');
    await Process.run(
      '$system\\System32\\WindowsPowerShell\\v1.0\\powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        'Start-Process -FilePath ${quoted(Platform.resolvedExecutable)} '
            '-Verb RunAs -Wait -ArgumentList $args',
      ],
    );
  }
}
