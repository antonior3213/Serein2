import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_phase0/main.dart';

void main() {
  testWidgets('Pasar a segundo plano cierra el diálogo de contraseña',
      (tester) async {
    const channel = MethodChannel('serein/file_dialogs');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => 'prueba.kdbx');
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const SereinApp());
    await tester.tap(find.text('Abrir una bóveda'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'clave ficticia');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('Abrir una bóveda'), findsOneWidget);
  });
}
