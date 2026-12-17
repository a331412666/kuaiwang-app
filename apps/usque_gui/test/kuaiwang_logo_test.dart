import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaiwang/core/kuaiwang_theme.dart';
import 'package:kuaiwang/widgets/kuaiwang_logo.dart';

void main() {
  testWidgets('logo follows explicit and system themes without changing size', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    Future<void> host(ThemeMode mode) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: KuaiwangTheme.light(),
          darkTheme: KuaiwangTheme.dark(),
          themeMode: mode,
          home: const Scaffold(body: KuaiwangLogo(size: 17)),
        ),
      );
      await tester.pumpAndSettle();
    }

    void expectAsset(String asset) {
      final image = tester.widget<Image>(find.byType(Image));
      expect((image.image as AssetImage).assetName, asset);
      expect(tester.getSize(find.byType(Image)), const Size(17, 17));
      expect(image.excludeFromSemantics, isTrue);
    }

    await host(ThemeMode.light);
    expectAsset(KuaiwangLogo.lightAsset);
    await host(ThemeMode.dark);
    expectAsset(KuaiwangLogo.darkAsset);
    await host(ThemeMode.system);
    expectAsset(KuaiwangLogo.lightAsset);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expectAsset(KuaiwangLogo.darkAsset);
  });

  testWidgets('standalone logo supplies exactly one accessible label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: KuaiwangTheme.light(),
          home: const KuaiwangLogo(size: 40, semanticLabel: 'Usque'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Usque'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });
}
