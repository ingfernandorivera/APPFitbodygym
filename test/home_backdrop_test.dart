import 'package:fit_body_gym/core/navigation/authenticated_destinations.dart';
import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/assessment/data/training_profile_store.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:fit_body_gym/features/assessment/widgets/assessment_entry.dart';
import 'package:fit_body_gym/features/auth/pages/login_page.dart';
import 'package:fit_body_gym/features/auth/widgets/login_gym_info_section.dart';
import 'package:fit_body_gym/features/gym_info/widgets/gym_info_section.dart';
import 'package:fit_body_gym/features/home/pages/home_page.dart';
import 'package:fit_body_gym/features/membership/models/membership_status.dart';
import 'package:fit_body_gym/features/profile/pages/profile_page.dart';
import 'package:fit_body_gym/shared/presentation/atomic_design/atoms/brand_icon.dart';
import 'package:fit_body_gym/shared/presentation/atomic_design/atoms/glass_panel.dart';
import 'package:fit_body_gym/shared/presentation/atomic_design/atoms/gym_backdrop.dart';
import 'package:fit_body_gym/shared/presentation/atomic_design/molecules/auth_header.dart';
import 'package:fit_body_gym/shared/presentation/atomic_design/templates/main_navigation_template.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'HomePage muestra vidrio en capas con Evaluar atención debajo de membresía',
    (tester) async {
      final store = TrainingProfileStore(storageUserId: 'preview');
      await store.save(
        const TrainingProfile(
          weightKg: 76,
          heightCm: 175,
          age: 28,
          goal: 'Ganar masa muscular',
          experience: 'Intermedio',
          daysPerWeek: 4,
          minutesPerSession: 60,
          preferences: '',
          limitations: '',
          equipment: 'Gimnasio completo',
        ),
      );
      final membership = MembershipStatus(
        name: 'Atleta',
        end: DateTime(2027, 2, 28),
        days: 59,
        active: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: HomePage(
              membership: membership,
              previewMode: true,
              assessmentStore: store,
              onOpenAiChat: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final backdrop = tester.widget<GymBackdrop>(find.byType(GymBackdrop));
      expect(backdrop.darker, isFalse);
      expect(GymBackdrop.assetPath, 'assets/images/home_gym_background.jpg');
      expect(find.byType(GlassPanel), findsAtLeastNWidgets(3));
      expect(find.text('Membresía activa'), findsOneWidget);
      expect(find.text('Evaluar atención'), findsOneWidget);
      expect(find.text('Ver mi evaluación'), findsOneWidget);

      final memY = tester.getTopLeft(find.text('Membresía activa')).dy;
      final evalY = tester.getTopLeft(find.text('Evaluar atención')).dy;
      final assessY = tester.getTopLeft(find.text('Tu punto de partida')).dy;
      expect(evalY, greaterThan(memY));
      expect(assessY, greaterThan(evalY));
    },
  );

  testWidgets('HomePage muestra aviso cuando la membresía está inactiva', (
    tester,
  ) async {
    final membership = MembershipStatus(
      name: 'Atleta',
      end: DateTime(2026, 1, 1),
      days: -10,
      active: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: HomePage(
            membership: membership,
            previewMode: true,
            assessmentStore: TrainingProfileStore(storageUserId: 'preview'),
            onOpenAiChat: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Membresía inactiva'), findsOneWidget);
  });

  testWidgets('LoginScreen muestra GymBackdrop más oscuro y el logo oficial', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark, home: const LoginScreen()),
    );
    await tester.pump();
    final backdrop = tester.widget<GymBackdrop>(find.byType(GymBackdrop));
    expect(backdrop.darker, isTrue);
    expect(find.byType(BrandIcon), findsNothing);
    final logo = tester.widget<Image>(find.byType(Image).last);
    expect(logo.image, const AssetImage(AuthHeader.brandLogoAsset));
  });

  testWidgets(
    'MainNavigationTemplate extiende el cuerpo detrás del AppBar solo en Inicio y Perfil',
    (tester) async {
      for (final index in [0, 4]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: MainNavigationTemplate(
              destinations: AuthenticatedDestinations.all,
              selectedIndex: index,
              onDestinationSelected: (_) {},
              onSignOut: () {},
              pages: List.filled(5, const SizedBox.shrink()),
            ),
          ),
        );
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).extendBodyBehindAppBar,
          isTrue,
          reason: 'Índice $index debe tener AppBar transparente',
        );
      }

      for (final index in [1, 2, 3]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: MainNavigationTemplate(
              destinations: AuthenticatedDestinations.all,
              selectedIndex: index,
              onDestinationSelected: (_) {},
              onSignOut: () {},
              pages: List.filled(5, const SizedBox.shrink()),
            ),
          ),
        );
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).extendBodyBehindAppBar,
          isFalse,
          reason: 'Índice $index debe mantener AppBar sólido',
        );
      }
    },
  );

  testWidgets(
    'ProfilePage muestra fondo nocturno y vidrio en capas sin overflow a 360x720',
    (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = TrainingProfileStore(storageUserId: 'preview');
      await store.save(
        const TrainingProfile(
          weightKg: 76,
          heightCm: 175,
          age: 28,
          goal: 'Ganar masa muscular',
          experience: 'Intermedio',
          daysPerWeek: 4,
          minutesPerSession: 60,
          preferences: '',
          limitations: '',
          equipment: 'Gimnasio completo',
        ),
      );
      final membership = MembershipStatus(
        name: 'Fernando Rivera',
        end: DateTime(2027, 2, 28),
        days: 59,
        active: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: ProfilePage(
              membership: membership,
              previewMode: true,
              assessmentStore: store,
              onOpenAiChat: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final backdrop = tester.widget<GymBackdrop>(find.byType(GymBackdrop));
      expect(backdrop.darker, isFalse);
      expect(find.byType(GlassPanel), findsAtLeastNWidgets(3));
      expect(find.byType(AssessmentEntry), findsNothing);

      final gymInfo = tester.widget<GymInfoSection>(
        find.byType(GymInfoSection),
      );
      expect(gymInfo.glassStyle, isTrue);

      for (final label in [
        'Cuenta',
        'Membresía',
        'Nombre',
        'Fecha de nacimiento',
        'Objetivo',
        'Limitaciones',
        'Editar datos',
        'Horarios',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
    },
  );

  testWidgets(
    'LoginScreen muestra horarios, precios, Instagram oficial y valida campos vacíos',
    (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.dark, home: const LoginScreen()),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final label in [
        'Horarios',
        'Precios y membresías',
        'Pase diario',
        r'$2',
        'Membresía mensual',
        r'$20',
        r'Inscripción de $10 una sola vez',
        'Instagram oficial',
        '@fitbodygym.bernal',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(
        LoginGymInfoSection.instagramUrl,
        'https://www.instagram.com/fitbodygym.bernal/?hl=es',
      );

      await tester.tap(find.text('INGRESAR'));
      await tester.pumpAndSettle();
      expect(
        find.text('Ingresa tu correo y contraseña para continuar.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
