import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/ssh/ssh.dart';

import 'fakes.dart';

void main() {
  useFakes();
  late FakeSsh ssh;
  setUp(() => ssh = FakeSsh());

  Future<void> openPage(WidgetTester tester) async {
    await pumpApp(tester, desktop, ssh: ssh);
    await tester.tap(find.text('Port forwarding').first);
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String field, String value) async {
    await tester.tap(find.text(field));
    await tester.pumpAndSettle();
    await tester.tap(find.text(value).last);
    await tester.pumpAndSettle();
  }

  testWidgets('a new one needs a host, a destination and its port', (
    tester,
  ) async {
    await openPage(tester);
    await tester.tap(find.text('New forward'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Leads to'),
      'localhost',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Port on this device (optional)'),
      '70000',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a server'), findsOneWidget);
    expect(find.textContaining('with its port'), findsOneWidget);
    expect(find.textContaining('from 1 to 65535'), findsOneWidget);
    expect(ssh.forwards, isEmpty);

    await choose(tester, 'Choose…', 'web-1');
    await tester.enterText(
      find.widgetWithText(TextField, 'Leads to'),
      'localhost:5432',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Port on this device (optional)'),
      '',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = ssh.forwards.single;
    expect(saved.to, (host: 'localhost', port: 5432));
    expect(saved.port, 0);
    expect(ssh.host(saved.through)!.name, 'web-1');
  });

  testWidgets('shows the port that is really open, or why none is', (
    tester,
  ) async {
    ssh.forwards.add(
      SshForward(
        id: 'f',
        name: 'Postgres',
        through: ssh.hosts.first.id,
        kind: SshForwardKind.local,
        port: 5432,
        to: (host: 'localhost', port: 5432),
      ),
    );
    await openPage(tester);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    final tunnel = ssh.tunnels.single..port = 41233;
    tunnel.state = const SshConnected();
    await tester.pumpAndSettle();
    expect(
      find.text('Open at 127.0.0.1:41233, because port 5432 is in use here'),
      findsOneWidget,
    );

    tunnel.state = const SshReconnecting(2, null);
    await tester.pumpAndSettle();
    expect(find.textContaining('41233'), findsNothing);

    tunnel.portError = 'This device could not start listening\nx';
    tunnel.state = const SshConnected();
    await tester.pumpAndSettle();
    expect(find.textContaining("couldn't open a port"), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(ssh.tunnels, isEmpty);
  });

  testWidgets('a question of the server comes up by itself', (tester) async {
    ssh.forwards.add(
      SshForward(
        id: 'f',
        name: 'Proxy',
        through: ssh.hosts.first.id,
        kind: SshForwardKind.dynamic,
      ),
    );
    await openPage(tester);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    final tunnel = ssh.tunnels.single;
    tunnel.state = const SshAskTrust((host: '10.0.0.5', port: 22), 'SHA256:x');
    await tester.pumpAndSettle();
    expect(find.text('SHA256:x'), findsOneWidget);
    await tester.tap(find.text('Trust and connect'));
    expect(tunnel.said, ['trust true']);
    tunnel.state = const SshConnected();
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });
}
