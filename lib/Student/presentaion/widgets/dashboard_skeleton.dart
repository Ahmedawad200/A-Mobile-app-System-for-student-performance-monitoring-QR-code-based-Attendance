import 'package:flutter/material.dart';

import '../../../shared/widgets/skeleton/skeleton_loader.dart';

/// Professional skeleton loader for the student dashboard.
/// Uses shared shimmer for smooth, consistent animation across the app.
class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = ShimmerSkeleton.of(context);
    final isMobile = MediaQuery.of(context).size.width < 600;
    final padding = EdgeInsets.all(isMobile ? 18 : 24);
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: constraints.maxHeight - padding.top - padding.bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                SkeletonBox(
                  color: color,
                  height: 120,
                  borderRadius: 20,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        SkeletonBox(
                          color: color.withOpacity(0.8),
                          width: 72,
                          height: 72,
                          borderRadius: 36,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SkeletonBox(
                                color: color,
                                height: 18,
                                width: 160,
                                borderRadius: 6,
                              ),
                              const SizedBox(height: 10),
                              SkeletonBox(
                                color: color,
                                height: 14,
                                width: 100,
                                borderRadius: 6,
                              ),
                              const SizedBox(height: 8),
                              SkeletonBox(
                                color: color,
                                height: 14,
                                width: 80,
                                borderRadius: 6,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: SkeletonBox(
                        color: color,
                        height: 76,
                        borderRadius: 16,
                      ),
                    ),
                    SizedBox(width: isMobile ? 10 : 14),
                    Expanded(
                      child: SkeletonBox(
                        color: color,
                        height: 76,
                        borderRadius: 16,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                SkeletonSectionTitle(color: color),
                const SizedBox(height: 12),
                SkeletonBox(color: color, height: 180, borderRadius: 16),
                const SizedBox(height: 28),
                SkeletonSectionTitle(color: color),
                const SizedBox(height: 12),
                SkeletonBox(color: color, height: 56, borderRadius: 12),
                const SizedBox(height: 10),
                SkeletonBox(color: color, height: 56, borderRadius: 12),
                const SizedBox(height: 10),
                SkeletonBox(color: color, height: 56, borderRadius: 12),
                const SizedBox(height: 10),
                SkeletonBox(color: color, height: 56, borderRadius: 12),
                const SizedBox(height: 24),
              ],
            ),
          ),
        );
      },
    );
  }
}
