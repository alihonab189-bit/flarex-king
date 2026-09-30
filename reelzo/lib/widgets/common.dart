import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/reelzo_theme.dart';

/// Auth-style input with optional prefix icon & visibility toggle support.
class AppTextField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final IconData? prefix;
  final bool obscure;
  final TextInputType? keyboard;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final String? Function(String?)? validator;
  final bool filled;

  const AppTextField({
    super.key,
    required this.controller,
    required this.hint,
    this.prefix,
    this.obscure = false,
    this.keyboard,
    this.maxLines = 1,
    this.maxLength,
    this.onChanged,
    this.validator,
    this.filled = true,
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: widget.obscure && !_show,
      keyboardType: widget.keyboard,
      maxLines: widget.maxLines,
      maxLength: widget.maxLength,
      onChanged: widget.onChanged,
      validator: widget.validator,
      style: const TextStyle(
          fontFamily: ReelzoTheme.fontFamily,
          fontSize: 14.5,
          color: RzColors.textPrimary),
      decoration: InputDecoration(
        hintText: widget.hint,
        counterText: '',
        prefixIcon: widget.prefix != null
            ? Icon(widget.prefix, size: 20, color: RzColors.textTertiary)
            : null,
        suffixIcon: widget.obscure
            ? IconButton(
                icon: Icon(
                  _show ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 19,
                  color: RzColors.textTertiary,
                ),
                onPressed: () => setState(() => _show = !_show),
              )
            : null,
      ),
    );
  }
}

/// Section header with optional action.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;

  const SectionHeader({super.key, required this.title, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
      child: Row(
        children: [
          Text(title,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: RzColors.textPrimary,
                  letterSpacing: -0.2)),
          const Spacer(),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Text(action!,
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: RzColors.accent)),
            ),
        ],
      ),
    );
  }
}

/// Empty state with big friendly iconography.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? cta;
  final VoidCallback? onCta;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.cta,
    this.onCta,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                gradient: RzColors.brandTint(0.16),
                borderRadius: BorderRadius.circular(RzTheme.rXl),
                border: Border.all(color: RzColors.stroke),
              ),
              child: Icon(icon, size: 38, color: RzColors.accent),
            ),
            const SizedBox(height: 18),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
            const SizedBox(height: 6),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 12.5,
                    color: RzColors.textSecondary,
                    height: 1.5)),
            if (cta != null) ...[
              const SizedBox(height: 18),
              _CtaPill(label: cta!, onTap: onCta),
            ],
          ],
        ),
      ),
    );
  }
}

class _CtaPill extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _CtaPill({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
        decoration: BoxDecoration(
          gradient: RzColors.brandGradient,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(label,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800)),
      ),
    );
  }
}

/// Shimmer skeleton block.
class Shimmer extends StatefulWidget {
  final double width;
  final double height;
  final double radius;

  const Shimmer({
    super.key,
    required this.width,
    required this.height,
    this.radius = 12,
  });

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(-1 + 2 * t, 0),
              end: Alignment(0 + 2 * t, 0),
              colors: [
                RzColors.surfaceHigh,
                RzColors.surfaceHigh.withValues(alpha: 0.55),
                RzColors.surfaceHigh,
              ],
            ),
          ),
        );
      },
    );
  }
}
