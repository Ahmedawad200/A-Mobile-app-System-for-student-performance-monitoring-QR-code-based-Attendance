import 'package:flutter/material.dart';

/// Smooth shimmer duration used across all skeleton loaders for a consistent feel.
const Duration kSkeletonShimmerDuration = Duration(milliseconds: 1600);

/// Reusable skeleton primitives with smooth shimmer. Use [ShimmerSkeleton] as ancestor.
class SkeletonBox extends StatelessWidget {
  final Color color;
  final double? width;
  final double height;
  final double borderRadius;
  final Widget? child;

  const SkeletonBox({
    super.key,
    required this.color,
    this.width,
    required this.height,
    this.borderRadius = 8,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: child,
    );
  }
}

/// Section title placeholder: icon + line.
class SkeletonSectionTitle extends StatelessWidget {
  final Color color;

  const SkeletonSectionTitle({super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SkeletonBox(color: color, width: 24, height: 24, borderRadius: 8),
        const SizedBox(width: 10),
        SkeletonBox(color: color, height: 18, width: 120, borderRadius: 6),
      ],
    );
  }
}

/// Circle placeholder (avatar, icon).
class SkeletonCircle extends StatelessWidget {
  final Color color;
  final double size;

  const SkeletonCircle({super.key, required this.color, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return SkeletonBox(
      color: color,
      width: size,
      height: size,
      borderRadius: size / 2,
    );
  }
}

/// Provides shimmer animation and current blend color to descendants.
/// Use [ShimmerSkeleton.of(context)] to get the current skeleton color.
class ShimmerSkeleton extends StatefulWidget {
  final Widget child;

  const ShimmerSkeleton({super.key, required this.child});

  static Color of(BuildContext context) {
    final state = context.dependOnInheritedWidgetOfExactType<_ShimmerInherited>();
    return state?.color ?? Colors.grey;
  }

  @override
  State<ShimmerSkeleton> createState() => _ShimmerSkeletonState();
}

class _ShimmerSkeletonState extends State<ShimmerSkeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: kSkeletonShimmerDuration,
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.32, end: 0.62).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? Colors.grey.shade800 : Colors.grey.shade300;
    final highlight = isDark ? Colors.grey.shade600 : Colors.grey.shade200;
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, _) {
        final color = Color.lerp(base, highlight, _animation.value)!;
        return _ShimmerInherited(
          color: color,
          child: widget.child,
        );
      },
    );
  }
}

class _ShimmerInherited extends InheritedWidget {
  final Color color;

  const _ShimmerInherited({required this.color, required super.child});

  @override
  bool updateShouldNotify(_ShimmerInherited old) => color != old.color;
}
