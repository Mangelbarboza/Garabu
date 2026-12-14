import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:garabu/main.dart';

void main() {
  testWidgets('GarabuApp inicializa correctamente y bloquea vista vertical en pantallas horizontales', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: GarabuApp(),
      ),
    );
    await tester.pump();
    expect(find.byType(GarabuApp), findsOneWidget);

    // El contenido interno debe quedar acotado a un marco vertical (< 500px de ancho)
    final routerSize = tester.getSize(find.byType(AppRouter));
    expect(routerSize.width, lessThan(routerSize.height));
    expect(routerSize.width, lessThanOrEqualTo(440.0));
  });
}
