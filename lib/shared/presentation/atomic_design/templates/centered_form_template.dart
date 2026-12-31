import 'package:flutter/material.dart';

import '../atoms/gym_backdrop.dart';

class CenteredFormTemplate extends StatelessWidget {
  const CenteredFormTemplate({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.all(26),
    this.maxWidth = 420,
    this.showGymBackdrop = false,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final double maxWidth;
  final bool showGymBackdrop;

  @override
  Widget build(BuildContext context) {
    final content = SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: padding,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(children: children),
          ),
        ),
      ),
    );

    return Scaffold(
      body: showGymBackdrop ? GymBackdrop(darker: true, child: content) : content,
    );
  }
}
