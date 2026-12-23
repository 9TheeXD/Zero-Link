import 'dart:io';

/// The driver of the extra display, which `main.cpp` installs from the folder beside this program.
class ExtraDisplayDriver {
  /// Makes sure that there is a display to turn on. Shows Windows' administrator prompt, and the first
  /// time Windows asks whether to trust who made the driver. Returns when all is answered and done.
  Future<void> install() async {
    final system = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    final exe = Platform.resolvedExecutable.replaceAll("'", "''");
    await Process.run(
      '$system\\System32\\WindowsPowerShell\\v1.0\\powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        "Start-Process -FilePath '$exe' -Verb RunAs -Wait "
            "-ArgumentList '--extra-display','install'",
      ],
    );
  }
}
