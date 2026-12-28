import 'package:flutter/material.dart';

import '../atoms/supporting_text.dart';
import '../molecules/feature_list_item.dart';

class FeaturePlaceholderPanel extends StatelessWidget {
  const FeaturePlaceholderPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.items,
  });

  final IconData icon;
  final String title;
  final String description;
  final List<FeatureListItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
          ],
        ),
        const SizedBox(height: 8),
        SupportingText(description),
        const SizedBox(height: 8),
        ...items,
      ],
    );
  }
}
