import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:body_labs/core/theme/app_theme.dart';
import 'package:body_labs/shared/widgets/neon_button.dart';
import 'package:body_labs/shared/widgets/glass_card.dart';

void main() {
  testWidgets('Body Labs futuristic core widgets render cleanly', (WidgetTester tester) async {
    bool tapped = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: Scaffold(
            body: GlassCard(
              child: NeonButton(
                label: 'Authenticate',
                icon: Icons.fingerprint_rounded,
                onPressed: () => tapped = true,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('AUTHENTICATE'), findsOneWidget);
    await tester.tap(find.text('AUTHENTICATE'));
    await tester.pump();
    expect(tapped, isTrue);
  });
}
