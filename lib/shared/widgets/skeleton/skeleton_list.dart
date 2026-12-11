import 'package:flutter/material.dart';
import 'skeleton_loader.dart';

/// Generic list/card skeleton: optional header block + N card rows. Smooth and reusable.
class SkeletonList extends StatelessWidget {
  final int itemCount;
  final bool showHeader;
  final double cardHeight;
  final double horizontalPadding;

  const SkeletonList({
    super.key,
    this.itemCount = 6,
    this.showHeader = true,
    this.cardHeight = 72,
    this.horizontalPadding = 16,
  });

  @override
  Widget build(BuildContext context) {
    final color = ShimmerSkeleton.of(context);
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 12),
      itemCount: (showHeader ? 1 : 0) + itemCount,
      itemBuilder: (context, index) {
        if (showHeader && index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonSectionTitle(color: color),
                const SizedBox(height: 16),
                SkeletonBox(color: color, height: 44, borderRadius: 12),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _SkeletonCardRow(color: color, height: cardHeight),
        );
      },
    );
  }
}

class _SkeletonCardRow extends StatelessWidget {
  final Color color;
  final double height;

  const _SkeletonCardRow({required this.color, this.height = 72});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          SkeletonCircle(color: color, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SkeletonBox(color: color, height: 16, width: 140, borderRadius: 6),
                const SizedBox(height: 8),
                SkeletonBox(color: color, height: 12, width: 100, borderRadius: 6),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
