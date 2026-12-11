import 'package:flutter/material.dart';
import '../utils/app_colors.dart';

/// Modern TextField with professional animations
///
/// Features:
/// - Smooth focus transitions
/// - Animated icon with rotation and pulse
/// - Elegant glow effect
/// - Subtle scale animation
/// - Professional appearance
class AnimatedTextField extends StatefulWidget {
  final TextEditingController? controller;
  final String? labelText;
  final String? hintText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final Color? primaryColor;
  final Color? secondaryColor;
  final int? maxLength;
  final TextAlign textAlign;
  final TextStyle? style;
  final bool useGradientIcon;
  final bool showLabel;

  const AnimatedTextField({
    super.key,
    this.controller,
    this.labelText,
    this.hintText,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.keyboardType,
    this.validator,
    this.onChanged,
    this.primaryColor,
    this.secondaryColor,
    this.maxLength,
    this.textAlign = TextAlign.start,
    this.style,
    this.useGradientIcon = true,
    this.showLabel = false,
  });

  @override
  State<AnimatedTextField> createState() => _AnimatedTextFieldState();
}

class _AnimatedTextFieldState extends State<AnimatedTextField>
    with TickerProviderStateMixin {
  late FocusNode _focusNode;
  late AnimationController _animationController;
  late AnimationController _iconController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _glowAnimation;
  late Animation<double> _iconScaleAnimation;
  late Animation<double> _iconRotationAnimation;
  late Animation<double> _iconPulseAnimation;
  late Animation<Color?> _borderColorAnimation;
  late Animation<Color?> _glowColorAnimation;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChange);

    // Main animation controller
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    // Icon animation controller (continuous when focused)
    _iconController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 1.01,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    ));

    _glowAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    ));

    _iconScaleAnimation = Tween<double>(
      begin: 1.0,
      end: 1.12,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutBack,
    ));

    // Subtle rotation animation for icon
    _iconRotationAnimation = Tween<double>(
      begin: 0.0,
      end: 0.1, // Small rotation (about 5.7 degrees)
    ).animate(CurvedAnimation(
      parent: _iconController,
      curve: Curves.easeInOut,
    ));

    // Pulse effect for icon
    _iconPulseAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.05),
        weight: 1.0,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.05, end: 1.0),
        weight: 1.0,
      ),
    ]).animate(CurvedAnimation(
      parent: _iconController,
      curve: Curves.easeInOut,
    ));

    final primaryColor = widget.primaryColor ?? AppColors.primaryBlue;

    _borderColorAnimation = ColorTween(
      begin: primaryColor.withOpacity(0.2),
      end: primaryColor,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));

    _glowColorAnimation = ColorTween(
      begin: primaryColor.withOpacity(0.0),
      end: primaryColor.withOpacity(0.15),
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));

    // Listen to icon controller to repeat animation
    _iconController.addStatusListener((status) {
      if (status == AnimationStatus.completed && _isFocused) {
        _iconController.reverse();
      } else if (status == AnimationStatus.dismissed && _isFocused) {
        _iconController.forward();
      }
    });
  }

  void _onFocusChange() {
    setState(() {
      _isFocused = _focusNode.hasFocus;
    });

    if (_isFocused) {
      _animationController.forward();
      _iconController.forward();
    } else {
      _animationController.reverse();
      _iconController.stop();
      _iconController.reset();
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _animationController.dispose();
    _iconController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final primaryColor = widget.primaryColor ?? AppColors.primaryBlue;
    final secondaryColor = widget.secondaryColor ?? AppColors.secondaryOrange;

    return AnimatedBuilder(
      animation: Listenable.merge([_animationController, _iconController]),
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                // Subtle outer glow
                BoxShadow(
                  color: _glowColorAnimation.value ?? Colors.transparent,
                  blurRadius: 20 * _glowAnimation.value,
                  spreadRadius: 2 * _glowAnimation.value,
                  offset: const Offset(0, 4),
                ),
                // Soft shadow for depth
                BoxShadow(
                  color: Colors.black.withOpacity(0.05 * _glowAnimation.value),
                  blurRadius: 10 * _glowAnimation.value,
                  spreadRadius: 1 * _glowAnimation.value,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextFormField(
              controller: widget.controller,
              focusNode: _focusNode,
              obscureText: widget.obscureText,
              keyboardType: widget.keyboardType,
              validator: widget.validator,
              onChanged: widget.onChanged,
              maxLength: widget.maxLength,
              textAlign: widget.textAlign,
              style: widget.style ??
                  theme.textTheme.bodyLarge?.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
              cursorColor: primaryColor,
              decoration: InputDecoration(
                labelText: widget.showLabel ? widget.labelText : null,
                labelStyle: TextStyle(
                  color: _isFocused
                      ? primaryColor
                      : colorScheme.onSurface.withOpacity(0.6),
                  fontWeight: FontWeight.w600,
                ),
                hintText: widget.hintText,
                hintStyle: TextStyle(
                  color: colorScheme.onSurface.withOpacity(0.4),
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                ),
                prefixIcon: widget.prefixIcon != null
                    ? Transform.scale(
                  scale: _iconScaleAnimation.value,
                  child: Transform.rotate(
                    angle: _iconRotationAnimation.value,
                    child: Transform.scale(
                      scale: _iconPulseAnimation.value,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: widget.useGradientIcon
                              ? LinearGradient(
                            colors: _isFocused
                                ? [primaryColor, secondaryColor]
                                : [
                              primaryColor.withOpacity(0.8),
                              secondaryColor.withOpacity(0.6),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                              : null,
                          color: widget.useGradientIcon
                              ? null
                              : (_isFocused
                              ? primaryColor
                              : primaryColor.withOpacity(0.7)),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(24),
                            bottomLeft: Radius.circular(24),
                          ),
                          boxShadow: _isFocused
                              ? [
                            BoxShadow(
                              color: primaryColor.withOpacity(0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                              : null,
                        ),
                        child: Icon(
                          widget.prefixIcon,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                )
                    : null,
                suffixIcon: widget.suffixIcon,
                filled: true,
                fillColor: colorScheme.surface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(
                    color: _borderColorAnimation.value ??
                        primaryColor.withOpacity(0.2),
                    width: 2.0,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(
                    color: _borderColorAnimation.value ??
                        primaryColor.withOpacity(0.2),
                    width: 2.0,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(
                    color: _borderColorAnimation.value ?? primaryColor,
                    width: 2.5,
                  ),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(
                    color: colorScheme.error,
                    width: 2.0,
                  ),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(
                    color: colorScheme.error,
                    width: 2.5,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}