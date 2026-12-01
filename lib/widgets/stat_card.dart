import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// a small summary card with an icon, a title and 1 big number, like the cards on top of a dashboard
// used on top of the owner tabs (analytics, stock items)
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final String title;
  final int value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            // the icon in a soft cream square, like the reference dashboard
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
              ),
              child: Icon(icon, color: AppColors.espresso, size: 22),
            ),
            const SizedBox(width: 12),
            // Expanded = long titles wrap instead of pushing the card wider
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.bodySmall),
                  Text(
                    '$value',
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMain,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// puts the cards side by side with the same gap, each one gets an equal share of the width
class StatRow extends StatelessWidget {
  const StatRow({super.key, required this.cards});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: cards[i]),
        ],
      ],
    );
  }
}
