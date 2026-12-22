import 'package:material_ui/material_ui.dart';
import 'package:zero_link/src/rust/frb_generated.dart';

Future<void> main() async {
  await RustLib.init();
  runApp(const MaterialApp(home: Scaffold()));
}
