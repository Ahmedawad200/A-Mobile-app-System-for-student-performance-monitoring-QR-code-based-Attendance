import 'package:flutter/material.dart';
import 'skeleton_loader.dart';

/// One-line export for all skeleton screens. Wrap content with [ShimmerSkeleton].
export 'skeleton_loader.dart';
export 'skeleton_list.dart';
export 'teacher_dashboard_skeleton.dart';

/// Generic page skeleton: title bar + list. Use for notifications, records, etc.
class SkeletonPage extends StatelessWidget {
  final int listItemCount;
  final bool showSearchBar;

  const SkeletonPage({
    super.key,
    this.listItemCount = 8,
    this.showSearchBar = true,
  });

  @override
  Widget build(BuildContext context) {
    final color = ShimmerSkeleton.of(context);
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showSearchBar) ...[
            SkeletonBox(color: color, height: 48, borderRadius: 14),
            const SizedBox(height: 16),
          ],
          SkeletonSectionTitle(color: color),
          const SizedBox(height: 16),
          ...List.generate(
            listItemCount,
            (i) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SkeletonBox(color: color, height: 76, borderRadius: 16),
            ),
          ),
        ],
      ),
    );
  }
}

/// Minimal skeleton for profile/settings: avatar + lines.
class SkeletonProfile extends StatelessWidget {
  const SkeletonProfile({super.key});

  @override
  Widget build(BuildContext context) {
    final color = ShimmerSkeleton.of(context);
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          SkeletonCircle(color: color, size: 96),
          const SizedBox(height: 20),
          SkeletonBox(color: color, height: 22, width: 160, borderRadius: 8),
          const SizedBox(height: 8),
          SkeletonBox(color: color, height: 14, width: 120, borderRadius: 6),
          const SizedBox(height: 32),
          SkeletonBox(color: color, height: 56, borderRadius: 14),
          const SizedBox(height: 12),
          SkeletonBox(color: color, height: 56, borderRadius: 14),
          const SizedBox(height: 12),
          SkeletonBox(color: color, height: 56, borderRadius: 14),
        ],
      ),
    );
  }
}

/// Statistics page: summary cards row + section + course list.
class SkeletonStatistics extends StatelessWidget {
  const SkeletonStatistics({super.key});

  @override
  Widget build(BuildContext context) {
    final color = ShimmerSkeleton.of(context);
    final isMobile = MediaQuery.of(context).size.width < 600;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(color: color, height: 48, width: 180, borderRadius: 14),
          const SizedBox(height: 20),
          Row(
            children: List.generate(4, (_) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: SkeletonBox(color: color, height: isMobile ? 78 : 88, borderRadius: 14),
              ),
            )),
          ),
          const SizedBox(height: 24),
          SkeletonSectionTitle(color: color),
          const SizedBox(height: 12),
          SkeletonBox(color: color, height: 52, borderRadius: 12),
          const SizedBox(height: 16),
          SkeletonBox(color: color, height: 72, borderRadius: 14),
          const SizedBox(height: 10),
          SkeletonBox(color: color, height: 72, borderRadius: 14),
          const SizedBox(height: 10),
          SkeletonBox(color: color, height: 72, borderRadius: 14),
        ],
      ),
    );
  }
}

/// Minimal auth/initial loading: card with logo placeholder + lines.
class SkeletonAuth extends StatelessWidget {
  const SkeletonAuth({super.key});

  @override
  Widget build(BuildContext context) {
    final color = ShimmerSkeleton.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SkeletonBox(color: color, height: 80, width: 80, borderRadius: 20),
            const SizedBox(height: 24),
            SkeletonBox(color: color, height: 14, width: 120, borderRadius: 6),
            const SizedBox(height: 12),
            SkeletonBox(color: color, height: 14, width: 80, borderRadius: 6),
          ],
        ),
      ),
    );
  }
}

/// GPA calculator loading: title + form lines + course rows.
class SkeletonGpa extends StatelessWidget {
  const SkeletonGpa({super.key});

  @override
  Widget build(BuildContext context) {
    final color = ShimmerSkeleton.of(context);
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(color: color, height: 120, borderRadius: 20),
          const SizedBox(height: 16),
          SkeletonBox(color: color, height: 150, borderRadius: 20),
          const SizedBox(height: 16),
          SkeletonBox(color: color, height: 180, borderRadius: 20),
          const SizedBox(height: 16),
          SkeletonBox(color: color, height: 56, borderRadius: 16),
          const SizedBox(height: 18),
          SkeletonSectionTitle(color: color),
          const SizedBox(height: 12),
          SkeletonBox(color: color, height: 110, borderRadius: 16),
          const SizedBox(height: 12),
          SkeletonBox(color: color, height: 110, borderRadius: 16),
          const SizedBox(height: 12),
          SkeletonBox(color: color, height: 110, borderRadius: 16),
        ],
      ),
    );
  }
}
