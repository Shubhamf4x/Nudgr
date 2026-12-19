import '../../core/theme/app_text_styles.dart';

import 'package:flutter/material.dart';

import '../../core/constants/color_constants.dart';

class CategoryChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback? onTap;
  final int colorIndex;

  final bool monochrome;

  const CategoryChip({
    super.key,
    required this.label,
    this.isSelected = false,
    this.onTap,
    this.colorIndex = 0,
    this.monochrome = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = ColorConstants
        .categoryColors[colorIndex % ColorConstants.categoryColors.length];
    return Semantics(
      button: true,
      selected: isSelected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: isSelected ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(30),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!monochrome) ...[
                Icon(Icons.circle, size: 8, color: accent),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: AppTextStyles.googleSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? colors.onPrimary : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
