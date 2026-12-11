import 'package:flutter/material.dart';
import 'skeleton_loader.dart';

/// Professional skeleton for Teacher Dashboard: welcome card, stats row, section + course list.
class TeacherDashboardSkeleton extends StatelessWidget {
  const TeacherDashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = ShimmerSkeleton.of(context);
    final isMobile = MediaQuery.of(context).size.width < 600;
    final padding = isMobile ? 16.0 : 24.0;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.all(padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildWelcomeCard(color),
          const SizedBox(height: 24),
          _buildStatsRow(color, isMobile),
          const SizedBox(height: 24),
          SkeletonSectionTitle(color: color),
          const SizedBox(height: 12),
          SkeletonBox(color: color, height: 48, borderRadius: 14),
          const SizedBox(height: 16),
          SkeletonBox(color: color, height: 88, borderRadius: 20),
          const SizedBox(height: 12),
          SkeletonBox(color: color, height: 88, borderRadius: 20),
          const SizedBox(height: 12),
          SkeletonBox(color: color, height: 88, borderRadius: 20),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildWelcomeCard(Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withOpacity(0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          SkeletonCircle(color: color, size: 64),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(color: color, height: 14, width: 100, borderRadius: 6),
                const SizedBox(height: 10),
                SkeletonBox(color: color, height: 20, width: 180, borderRadius: 6),
                const SizedBox(height: 10),
                Row(
                  children: [
                    SkeletonBox(color: color, height: 14, width: 80, borderRadius: 6),
                    const SizedBox(width: 12),
                    SkeletonBox(color: color, height: 14, width: 60, borderRadius: 6),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow(Color color, bool isMobile) {
    return Row(
      children: [
        Expanded(
          child: SkeletonBox(color: color, height: isMobile ? 82 : 90, borderRadius: 16),
        ),
        SizedBox(width: isMobile ? 10 : 14),
        Expanded(
          child: SkeletonBox(color: color, height: isMobile ? 82 : 90, borderRadius: 16),
        ),
        SizedBox(width: isMobile ? 10 : 14),
        Expanded(
          child: SkeletonBox(color: color, height: isMobile ? 82 : 90, borderRadius: 16),
        ),
      ],
    );
  }
}
