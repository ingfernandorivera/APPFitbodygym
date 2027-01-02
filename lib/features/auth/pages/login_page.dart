import 'package:flutter/material.dart';

import '../../../shared/presentation/atomic_design/organisms/login_form.dart';
import '../../../shared/presentation/atomic_design/templates/centered_form_template.dart';
import '../widgets/login_gym_info_section.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CenteredFormTemplate(
      showGymBackdrop: true,
      children: [
        LoginForm(),
        SizedBox(height: 24),
        LoginGymInfoSection(),
      ],
    );
  }
}
