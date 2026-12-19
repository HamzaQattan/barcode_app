import 'package:barcode_app_mywork/theme/app_theme.dart';
import 'package:barcode_app_mywork/theme/app_theme_pack.dart';
import 'package:barcode_app_mywork/theme/theme_controller.dart';
import 'package:barcode_app_mywork/widgets/app_chrome.dart';
import 'package:barcode_app_mywork/widgets/qr_card_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('ThemeController defaults to studio and persists all 4 theme packs', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = ThemeController();
    await controller.restore();
    expect(controller.pack, AppThemePack.studio);

    for (final pack in AppThemePack.values) {
      await controller.setPack(pack);
      expect(controller.pack, pack);

      final restored = ThemeController();
      await restored.restore();
      expect(restored.pack, pack);
    }
  });

  test('pickQrArtVariant cycles 0..3 without repeating until all 4 are shown', () {
    resetQrArtSequence();
    final cycle1 = <int>[
      for (var i = 0; i < 4; i++) pickQrArtVariant(10 + i, 'tok-$i-xyz'),
    ];
    expect(cycle1, [0, 1, 2, 3]);
    // Same (sessionId, token) must remain stable across rebuilds
    expect(pickQrArtVariant(10, 'tok-0-xyz'), 0);
    expect(pickQrArtVariant(12, 'tok-2-xyz'), 2);
    // Next 4 new tokens repeat the clean full cycle 0..3
    final cycle2 = <int>[
      for (var i = 4; i < 8; i++) pickQrArtVariant(10 + i, 'tok-$i-xyz'),
    ];
    expect(cycle2, [0, 1, 2, 3]);
  });

  testWidgets('all 4 theme packs x 4 QR art variants and Option D render cleanly', (
    tester,
  ) async {
    for (final pack in AppThemePack.values) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(pack, brightness),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    for (var v = 0; v < 4; v++)
                      QrArtCard(
                        pack: pack,
                        variant: v,
                        cardSize: 160,
                        qrChild: const SizedBox.square(dimension: 96),
                      ),
                    EditorialOptionCard(
                      icon: Icons.assignment_outlined,
                      label: 'سجل المحاضرات',
                      metric: '12',
                      onTap: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        expect(find.byType(QrArtCard), findsNWidgets(4));
        expect(find.byType(EditorialOptionCard), findsOneWidget);
      }
    }
  });
}
