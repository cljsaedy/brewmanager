import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// small caramel title above each category group in the tables, like "SYRUPS"
// count is optional: when given, a grey "· 2" after it says how many items the group has
class CategoryTitle extends StatelessWidget {
  const CategoryTitle(this.category, {super.key, this.count});

  final String category;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final count = this.count;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 6),
      child: Row(
        children: [
          Text(
            category.toUpperCase(),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: AppColors.caramel,
            ),
          ),
          // its own Text so the title alone can still be found and read
          if (count != null)
            Text(
              '  ·  $count',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}
