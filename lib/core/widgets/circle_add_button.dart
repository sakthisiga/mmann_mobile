import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Standard circular Ink-black "+" action button used across all page headers.
class CircleAddButton extends StatelessWidget {
  final VoidCallback onTap;
  final String? tooltip;
  final double size;

  const CircleAddButton({
    super.key,
    required this.onTap,
    this.tooltip,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final button = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(size / 2),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isDark ? AppColors.darkPrimary : AppColors.navDark,
        ),
        child: Icon(
          Icons.add_rounded,
          size: size * 0.54,
          color: AppColors.white,
        ),
      ),
    );
    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}
