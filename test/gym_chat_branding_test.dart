import 'package:fit_body_gym/core/navigation/authenticated_destinations.dart';
import 'package:fit_body_gym/core/theme/app_colors.dart';
import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/membership/widgets/locked_feature_page.dart';
import 'package:fit_body_gym/shared/presentation/atomic_design/atoms/gym_chat_icon.dart';
import 'package:fit_body_gym/shared/presentation/atomic_design/organisms/main_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AuthenticatedDestinations define GymChat con ícono personalizado', () {
    expect(AuthenticatedDestinations.aiChat.label, 'GymChat');
    expect(AuthenticatedDestinations.aiChat.tooltip, 'Ir a GymChat');
    expect(AuthenticatedDestinations.aiChat.iconBuilder, isNotNull);
  });

  testWidgets(
    'MainNavigationBar renderiza GymChatIcon en estado seleccionado y no seleccionado',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            bottomNavigationBar: MainNavigationBar(
              destinations: AuthenticatedDestinations.all,
              selectedIndex: 0,
              onDestinationSelected: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('GymChat'), findsOneWidget);
      final unselectedIcon = tester.widget<GymChatIcon>(
        find.byType(GymChatIcon),
      );
      expect(unselectedIcon.filled, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            bottomNavigationBar: MainNavigationBar(
              destinations: AuthenticatedDestinations.all,
              selectedIndex: 2,
              onDestinationSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      final selectedIcon = tester.widget<GymChatIcon>(find.byType(GymChatIcon));
      expect(selectedIcon.filled, isTrue);
      expect(selectedIcon.color, Colors.white);
    },
  );

  testWidgets(
    'LockedFeaturePage muestra GymChat bloqueado con GymChatIcon',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: LockedFeaturePage(
              title: 'GymChat bloqueado',
              icon: Icons.forum_rounded,
              customIcon: GymChatIcon(
                size: 58,
                color: AppColors.brand,
                filled: true,
              ),
            ),
          ),
        ),
      );
      expect(find.text('GymChat bloqueado'), findsOneWidget);
      final icon = tester.widget<GymChatIcon>(find.byType(GymChatIcon));
      expect(icon.size, 58);
      expect(icon.filled, isTrue);
    },
  );
}
