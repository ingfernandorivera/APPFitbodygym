import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/gym_info/widgets/gym_info_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'GymInfoSection muestra datos oficiales sin marcadores y copia el enlace al compartir',
    (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: SingleChildScrollView(child: GymInfoSection()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Fit Body Gym'), findsOneWidget);
      expect(find.text('Horarios'), findsOneWidget);
      expect(find.text('Información del gimnasio'), findsOneWidget);
      expect(find.text('Compartir app'), findsOneWidget);

      expect(find.textContaining('Aquí se mostrarán avisos'), findsNothing);
      expect(find.textContaining('Espacio reservado'), findsNothing);

      await tester.tap(find.text('Compartir app'));
      await tester.pumpAndSettle();

      expect(copiedText, 'https://ingfernandorivera.github.io/APPFitbodygym/');
      expect(
        find.text('Enlace de Fit Body Gym copiado para compartir.'),
        findsOneWidget,
      );
    },
  );
}
