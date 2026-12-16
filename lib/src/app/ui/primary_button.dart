import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/tokens.dart';

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.sun = false,
    this.expand = true,
    this.loading = false,
    this.loadingLabel = 'Please wait…',
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool sun;
  final bool expand;
  final bool loading;
  final String loadingLabel;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final background = sun ? context.sun : context.blue;
    final foreground = sun ? context.sunText : AppColors.white;
    final shadow = sun ? AppShadows.sunButton : AppShadows.blueButton;
    final displayLabel = loading ? loadingLabel : label;

    final button = Semantics(
      button: true,
      enabled: enabled,
      label: loading ? loadingLabel : null,
      child: Container(
        width: expand ? double.infinity : null,
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadii.button),
          boxShadow: enabled ? shadow : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: BorderRadius.circular(AppRadii.button),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (loading) ...[
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: foreground,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ] else if (icon != null) ...[
                      Icon(icon, size: 18, color: foreground),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Flexible(
                      child: Text(
                        displayLabel,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Fredoka',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: foreground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (!enabled && !loading) return Opacity(opacity: 0.4, child: button);
    return button;
  }
}
