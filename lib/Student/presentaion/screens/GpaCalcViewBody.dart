import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fl_chart/fl_chart.dart';

import '../../../helpers/LocalDatabase GPA calculator.dart';
import '../../../helpers/gradeToPoints.dart';
import '../../../helpers/supabase_remote_data_source.dart';
import '../../../services/auth_service.dart';
import '../../data/models/Course.dart';
import '../../data/models/Semester.dart';
import '../blocs/gpa cubit.dart';
import '../blocs/gpa state.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/widgets/hover_scale_widget.dart';
import '../../../shared/widgets/skeleton/skeleton_screens.dart';
import '../../../shared/widgets/logout_button.dart';
import '../../../shared/widgets/theme_toggle_button.dart';

// ─── Chart filter enum ────────────────────────────────────────────────────────
enum ChartFilter { all, last4, last2 }

// ─── Rank data model ──────────────────────────────────────────────────────────
class _RankData {
  final int? semesterRank;
  final int? semesterTotal;
  final int? cumulativeRank;
  final int? cumulativeTotal;

  const _RankData({
    this.semesterRank,
    this.semesterTotal,
    this.cumulativeRank,
    this.cumulativeTotal,
  });
}

class GpaCalcPage extends StatefulWidget {
  const GpaCalcPage({super.key});

  @override
  State<GpaCalcPage> createState() => _GpaCalcPageState();
}

class _GpaCalcPageState extends State<GpaCalcPage> {
  late GpaCubit cubit;

  // ── Chart filter state ───────────────────────────────────────────────────
  ChartFilter _chartFilter = ChartFilter.all;

  // ── Rank state ───────────────────────────────────────────────────────────
  _RankData? _rankData;
  bool _rankLoading = false;

  @override
  void initState() {
    super.initState();
    cubit = context.read<GpaCubit>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      cubit.loadAll();
      _loadRankData();
    });
  }

  // ─── Load rank data from Supabase ─────────────────────────────────────────

  Future<void> _loadRankData() async {
    debugPrint('🔄 [RANK] _loadRankData() STARTED');
    setState(() => _rankLoading = true);

    try {
      final loginData = await AuthService.getLoginData();
      debugPrint('📋 [RANK] Login data received: $loginData');

      final studentId = loginData['studentId'] ?? loginData['userId'];
      debugPrint('🆔 [RANK] Extracted studentId: "$studentId"');

      if (studentId == null || studentId.toString().isEmpty) {
        debugPrint('⚠️ [RANK] No studentId found → aborting');
        if (mounted) setState(() => _rankLoading = false);
        return;
      }

      final remote = SupabaseRemoteDataSource();
      debugPrint('🌐 [RANK] Calling Supabase getStudentRank(studentId: $studentId)');

      final rankMap = await remote.getStudentRank(studentId.toString());

      debugPrint('✅ [RANK] getStudentRank returned raw map: $rankMap');

      // ← FIXED: Proper mapping instead of dangerous cast
      final newRankData = _RankData(
        semesterRank: rankMap['semesterRank'],
        semesterTotal: rankMap['semesterTotal'],
        cumulativeRank: rankMap['cumulativeRank'],
        cumulativeTotal: rankMap['cumulativeTotal'],
      );

      if (mounted) {
        setState(() {
          _rankData = newRankData;
          _rankLoading = false;
        });
        debugPrint('📊 [RANK] _rankData successfully set → $_rankData');
      }
    } catch (e, stack) {
      debugPrint('❌ [RANK] CRITICAL ERROR in _loadRankData: $e\n$stack');
      if (mounted) setState(() => _rankLoading = false);
    }
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  double _gradePoints(String grade) => gradeToPoints(grade);

  String _standingLabel(double gpa) {
    if (gpa >= 3.6) return 'Excellent';
    if (gpa >= 3.0) return 'Very Good';
    if (gpa >= 2.4) return 'Good';
    if (gpa >= 2.0) return 'Sufficient';
    return 'Weak';
  }

  int _totalCredits(List<Semester> semesters) {
    return semesters.fold(0, (sum, s) => sum + s.totalCredits);
  }

  int _totalCourses(List<Semester> semesters) {
    return semesters.fold(0, (sum, s) => sum + s.courses.length);
  }

  Semester? _bestSemester(List<Semester> semesters) {
    if (semesters.isEmpty) return null;
    return semesters.reduce((a, b) => a.gpa >= b.gpa ? a : b);
  }

  String _nextSemesterName(List<Semester> existing) {
    const ordered = [
      'Semester 1', 'Semester 2', 'Semester 3', 'Semester 4',
      'Semester 5', 'Semester 6', 'Semester 7', 'Semester 8',
      'Summer Semester',
    ];
    final titles = existing.map((s) => s.title).toSet();
    for (final t in ordered) {
      if (!titles.contains(t)) return t;
    }
    return 'New Semester';
  }

  int _remainingSemesterCount(List<Semester> existing) {
    const regularOnly = [
      'Semester 1', 'Semester 2', 'Semester 3', 'Semester 4',
      'Semester 5', 'Semester 6', 'Semester 7', 'Semester 8',
    ];
    final titles = existing.map((s) => s.title).toSet();
    return regularOnly.where((t) => !titles.contains(t)).length;
  }

  List<Semester> _filteredSemesters(List<Semester> semesters) {
    final reversed = semesters.reversed.toList();
    switch (_chartFilter) {
      case ChartFilter.last2:
        return reversed.length > 2 ? reversed.sublist(0, 2) : reversed;
      case ChartFilter.last4:
        return reversed.length > 4 ? reversed.sublist(0, 4) : reversed;
      case ChartFilter.all:
        return reversed;
    }
  }

  Map<String, int> _gradeDistribution(Semester s) {
    final map = <String, int>{};
    for (final c in s.courses) {
      map[c.grade] = (map[c.grade] ?? 0) + 1;
    }
    return map;
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 700;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {},
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          elevation: 0,
          backgroundColor: Colors.transparent,
          automaticallyImplyLeading: false,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.calculate_rounded,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Text(
                'GPA Calculator',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          actions: [
            const ThemeToggleButton(),
            LogoutButton(showAsIcon: true),
          ],
        ),
        body: AnimatedGradientBackground(
          child: SafeArea(
            child: BlocBuilder<GpaCubit, GpaState>(
              builder: (context, state) {
                if (state is GpaLoading || state is GpaInitial) {
                  return ShimmerSkeleton(
                    child: Builder(
                      builder: (_) => const SkeletonGpa(),
                    ),
                  );
                } else if (state is GpaError) {
                  return _buildErrorView(context, isDark, state.message);
                } else if (state is GpaLoaded) {
                  return _buildLoaded(context, state, isDark, isWide);
                }
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    );
  }

  // ─── Error view ───────────────────────────────────────────────────────────

  Widget _buildErrorView(BuildContext context, bool isDark, String message) {
    final theme = Theme.of(context);
    return Center(
      child: Container(
        padding: const EdgeInsets.all(24),
        margin: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.accentRed.withOpacity(0.1),
              blurRadius: 15,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded,
                size: 48, color: AppColors.accentRed),
            const SizedBox(height: 12),
            Text(
              'Unable to load',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              ErrorMessages.toUserMessage(message),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.85),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // ─── Loaded view ──────────────────────────────────────────────────────────

  Widget _buildLoaded(
      BuildContext context, GpaLoaded state, bool isDark, bool isWide) {
    final semesters = state.semesters;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: EdgeInsets.all(isWide ? 28 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ① Enhanced summary card
          _summaryCard(context, state.cumulativeGpa, semesters, isDark, isWide),
          const SizedBox(height: 20),

          // ② Rank section with progress bars
          _buildRankingSection(context, isDark),
          const SizedBox(height: 20),

          // ③ Chart with filter tabs
          if (semesters.isNotEmpty) ...[
            RepaintBoundary(
              child: _buildGpaChart(context, semesters, isDark, isWide),
            ),
            const SizedBox(height: 20),
          ],

          // ⑤ Smart add semester CTA
          _buildSmartAddButton(context, semesters),
          const SizedBox(height: 24),

          // ④ Enhanced semester cards
          ...semesters.map((s) => _semesterCard(context, s, isDark, isWide)),
        ],
      ),
    );
  }

  // ─── ① Enhanced Summary Card ──────────────────────────────────────────────

  Widget _summaryCard(BuildContext context, double cumulative,
      List<Semester> semesters, bool isDark, bool isWide) {
    final theme = Theme.of(context);
    final semCount = semesters.length;
    final totalCredits = _totalCredits(semesters);
    final totalCourses = _totalCourses(semesters);
    final best = _bestSemester(semesters);
    final standing = _standingLabel(cumulative);

    double? delta;
    if (semesters.length >= 2) {
      final sorted = semesters.reversed.toList();
      delta = sorted[0].gpa - sorted[1].gpa;
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Transform.scale(
          scale: 0.94 + (0.06 * value),
          child: Opacity(
            opacity: value,
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.all(isWide ? 28 : 20),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryBlue.withOpacity(0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.star_rounded,
                                    color: Colors.white70, size: 16),
                                const SizedBox(width: 6),
                                Text(
                                  'Cumulative GPA',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Text(
                                  cumulative.toStringAsFixed(2),
                                  style:
                                  theme.textTheme.displayMedium?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (delta != null) ...[
                                  const SizedBox(width: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.18),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          delta >= 0
                                              ? Icons.arrow_upward_rounded
                                              : Icons.arrow_downward_rounded,
                                          color: delta >= 0
                                              ? Colors.greenAccent
                                              : Colors.redAccent,
                                          size: 13,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          delta.abs().toStringAsFixed(2),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(20),
                          border:
                          Border.all(color: Colors.white.withOpacity(0.35)),
                        ),
                        child: Text(
                          standing,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                      height: 1, color: Colors.white.withOpacity(0.2)),
                  const SizedBox(height: 16),
                  isWide
                      ? Row(
                    children: [
                      _summaryStatItem(context, 'Semesters',
                          '$semCount', Icons.calendar_today_rounded),
                      _summaryVerticalDivider(),
                      _summaryStatItem(context, 'Total Credits',
                          '$totalCredits', Icons.credit_score_rounded),
                      _summaryVerticalDivider(),
                      _summaryStatItem(context, 'Courses',
                          '$totalCourses', Icons.menu_book_rounded),
                      if (best != null) ...[
                        _summaryVerticalDivider(),
                        _summaryStatItem(
                          context,
                          'Best semester',
                          best.title.replaceAll('Semester ', 'S'),
                          Icons.emoji_events_rounded,
                          subtitle: best.gpa.toStringAsFixed(2),
                        ),
                      ],
                    ],
                  )
                      : Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _summaryStatItem(context, 'Semesters',
                                '$semCount', Icons.calendar_today_rounded),
                          ),
                          _summaryVerticalDivider(),
                          Expanded(
                            child: _summaryStatItem(context, 'Credits',
                                '$totalCredits', Icons.credit_score_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _summaryStatItem(context, 'Courses',
                                '$totalCourses', Icons.menu_book_rounded),
                          ),
                          if (best != null) ...[
                            _summaryVerticalDivider(),
                            Expanded(
                              child: _summaryStatItem(
                                context,
                                'Best',
                                best.title.replaceAll('Semester ', 'S'),
                                Icons.emoji_events_rounded,
                                subtitle: best.gpa.toStringAsFixed(2),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _summaryVerticalDivider() => Container(
    width: 1,
    height: 40,
    color: Colors.white.withOpacity(0.25),
    margin: const EdgeInsets.symmetric(horizontal: 12),
  );

  Widget _summaryStatItem(
      BuildContext context, String label, String value, IconData icon,
      {String? subtitle}) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: Colors.white70, size: 14),
            const SizedBox(width: 5),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (subtitle != null)
          Text(
            'GPA $subtitle',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
            ),
          ),
      ],
    );
  }

  // ─── ② Ranking Section with Real Data ────────────────────────────────────

  Widget _buildRankingSection(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Determine display values
    final semRank = _rankData?.semesterRank;
    final semTotal = _rankData?.semesterTotal;
    final cumRank = _rankData?.cumulativeRank;
    final cumTotal = _rankData?.cumulativeTotal;

    final hasSemData = semRank != null && semTotal != null && semTotal > 0;
    final hasCumData = cumRank != null && cumTotal != null && cumTotal > 0;

    final semProgress = hasSemData
        ? ((semTotal - semRank + 1) / semTotal).clamp(0.0, 1.0)
        : 0.0;
    final cumProgress = hasCumData
        ? ((cumTotal - cumRank + 1) / cumTotal).clamp(0.0, 1.0)
        : 0.0;

    final semValueText = hasSemData ? '#$semRank / $semTotal' : '—';
    final semSubtitleText = hasSemData ? _rankPercentileLabel(semRank, semTotal) : 'pending upload';

    final cumValueText = hasCumData ? '#$cumRank / $cumTotal' : '—';
    final cumSubtitleText = hasCumData ? _rankPercentileLabel(cumRank, cumTotal) : 'pending upload';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.primaryBlue.withOpacity(0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(isDark ? 0.05 : 0.1),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.leaderboard_rounded,
                  color: AppColors.primaryBlue, size: 22),
              const SizedBox(width: 10),
              Text(
                'My rank in the batch',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface,
                ),
              ),
              const Spacer(),
              // Refresh button
              if (!_rankLoading)
                GestureDetector(
                  onTap: _loadRankData,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.refresh_rounded,
                        color: AppColors.primaryBlue, size: 16),
                  ),
                ),
              const SizedBox(width: 8),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _rankLoading
                      ? Colors.grey.withOpacity(0.15)
                      : (hasSemData || hasCumData)
                      ? AppColors.accentGreen.withOpacity(0.12)
                      : AppColors.primaryBlue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: _rankLoading
                    ? SizedBox(
                  width: 40,
                  height: 14,
                  child: LinearProgressIndicator(
                    backgroundColor: Colors.grey.withOpacity(0.2),
                    valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.primaryBlue),
                    borderRadius: BorderRadius.circular(4),
                  ),
                )
                    : Text(
                  (hasSemData || hasCumData) ? 'Live' : 'Server data',
                  style: TextStyle(
                    fontSize: 11,
                    color: (hasSemData || hasCumData)
                        ? AppColors.accentGreen
                        : AppColors.primaryBlue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _rankProgressRow(
            context: context,
            isDark: isDark,
            label: 'This semester',
            value: semValueText,
            subtitle: semSubtitleText,
            progress: semProgress,
            color: AppColors.primaryBlue,
            isLoading: _rankLoading,
          ),
          const SizedBox(height: 14),
          _rankProgressRow(
            context: context,
            isDark: isDark,
            label: 'All years (cumulative)',
            value: cumValueText,
            subtitle: cumSubtitleText,
            progress: cumProgress,
            color: AppColors.accentGreen,
            isLoading: _rankLoading,
          ),
          const SizedBox(height: 12),
          Text(
            hasSemData || hasCumData
                ? 'Rank among your batch based on transcript records.'
                : 'Ranking updates when your faculty uploads grades to the server.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurface.withOpacity(0.55),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  /// Returns a friendly percentile label e.g. "Top 10%"
  String _rankPercentileLabel(int rank, int total) {
    if (total <= 0) return '';
    if (rank <= 1) return 'Top';

    final pct = (rank / total * 100).round();
    if (pct <= 5) return 'Top 5%';
    if (pct <= 10) return 'Top 10%';
    if (pct <= 25) return 'Top 25%';
    if (pct <= 50) return 'Top 50%';
    return 'Bottom 50%';
  }

  Widget _rankProgressRow({
    required BuildContext context,
    required bool isDark,
    required String label,
    required String value,
    required String subtitle,
    required double progress,
    required Color color,
    bool isLoading = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurface.withOpacity(0.7),
                fontSize: 12,
              ),
            ),
            Row(
              children: [
                isLoading
                    ? Container(
                  width: 60,
                  height: 18,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withOpacity(0.08)
                        : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(6),
                  ),
                )
                    : Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                const SizedBox(width: 6),
                if (!isLoading)
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurface.withOpacity(0.45),
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: isLoading
              ? LinearProgressIndicator(
            minHeight: 7,
            backgroundColor: isDark
                ? Colors.white.withOpacity(0.08)
                : Colors.grey.shade200,
            valueColor: AlwaysStoppedAnimation<Color>(
                color.withOpacity(0.4)),
          )
              : TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: progress),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, animVal, _) {
              return LinearProgressIndicator(
                value: animVal,
                minHeight: 7,
                backgroundColor: isDark
                    ? Colors.white.withOpacity(0.08)
                    : Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              );
            },
          ),
        ),
      ],
    );
  }

  // ─── ③ GPA Chart with Filter Tabs ────────────────────────────────────────

  Widget _buildGpaChart(BuildContext context, List<Semester> semesters,
      bool isDark, bool isWide) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final filtered = _filteredSemesters(semesters);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? colorScheme.outline.withOpacity(0.15)
              : AppColors.primaryBlue.withOpacity(0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(isDark ? 0.06 : 0.12),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryBlue.withOpacity(0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.trending_up_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'GPA Trend',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'By semester',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface.withOpacity(0.55),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chartFilterChip(
                    context, isDark, 'All', ChartFilter.all, semesters.length),
                const SizedBox(width: 8),
                _chartFilterChip(
                    context, isDark, 'Last 4', ChartFilter.last4, null),
                const SizedBox(width: 8),
                _chartFilterChip(
                    context, isDark, 'Last 2', ChartFilter.last2, null),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: isWide ? 240 : 200,
            child: filtered.length < 2
                ? Center(
              child: Text(
                'Add at least 2 semesters to see the trend.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface.withOpacity(0.5),
                ),
              ),
            )
                : LineChart(
              LineChartData(
                minX: 0,
                maxX: (filtered.length - 1).clamp(0, 999).toDouble(),
                minY: 0,
                maxY: 4.0,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 1.0,
                  getDrawingHorizontalLine: (value) {
                    return FlLine(
                      color: isDark
                          ? Colors.white.withOpacity(0.08)
                          : AppColors.primaryBlue.withOpacity(0.1),
                      strokeWidth: 1,
                    );
                  },
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: filtered.length > 5 ? 22 : 32,
                      interval: filtered.length > 6 ? 2 : 1,
                      getTitlesWidget: (value, meta) {
                        final i = value.round();
                        if (i >= 0 &&
                            i < filtered.length &&
                            (value - i).abs() < 0.001) {
                          final useShort = filtered.length > 4;
                          final label = useShort
                              ? 'S${i + 1}'
                              : (filtered[i].title.length > 10
                              ? '${filtered[i].title.substring(0, 8)}…'
                              : filtered[i].title);
                          return Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              label,
                              style: TextStyle(
                                color: isDark
                                    ? theme.colorScheme.onSurface
                                    .withOpacity(0.85)
                                    : AppColors.primaryBlue,
                                fontSize: useShort ? 10 : 11,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final v = value.toInt();
                        if (v >= 0 && v <= 4) {
                          return Text(
                            value.toStringAsFixed(1),
                            style: TextStyle(
                              color: isDark
                                  ? theme.colorScheme.onSurface
                                  .withOpacity(0.7)
                                  : AppColors.primaryBlue.withOpacity(0.9),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                  topTitles: AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border(
                    left: BorderSide(
                      color: isDark
                          ? Colors.white.withOpacity(0.1)
                          : AppColors.primaryBlue.withOpacity(0.18),
                      width: 1,
                    ),
                    bottom: BorderSide(
                      color: isDark
                          ? Colors.white.withOpacity(0.1)
                          : AppColors.primaryBlue.withOpacity(0.18),
                      width: 1,
                    ),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: filtered.asMap().entries.map((entry) {
                      return FlSpot(
                          entry.key.toDouble(), entry.value.gpa);
                    }).toList(),
                    isCurved: true,
                    gradient: AppColors.primaryGradient,
                    barWidth: 4,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, barData, index) {
                        return FlDotCirclePainter(
                          radius: 5,
                          color: AppColors.primaryBlue,
                          strokeWidth: 2.5,
                          strokeColor: isDark
                              ? const Color(0xFF1E1E1E)
                              : Colors.white,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          AppColors.primaryBlue.withOpacity(0.12),
                          AppColors.primaryBlue.withOpacity(0.02),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartFilterChip(BuildContext context, bool isDark, String label,
      ChartFilter filter, int? count) {
    final theme = Theme.of(context);
    final isActive = _chartFilter == filter;
    return GestureDetector(
      onTap: () => setState(() => _chartFilter = filter),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isActive
              ? AppColors.primaryBlue
              : (isDark
              ? Colors.white.withOpacity(0.07)
              : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive
                ? AppColors.primaryBlue
                : AppColors.primaryBlue.withOpacity(0.2),
          ),
        ),
        child: Text(
          count != null ? '$label ($count)' : label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: isActive
                ? Colors.white
                : theme.colorScheme.onSurface.withOpacity(0.7),
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // ─── ⑤ Smart Add Semester Button ─────────────────────────────────────────

  Widget _buildSmartAddButton(
      BuildContext context, List<Semester> semesters) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final nextName = _nextSemesterName(semesters);
    final remaining = _remainingSemesterCount(semesters);

    return HoverScaleWidget(
      onTap: _showAddSemesterDialog,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.primaryBlue.withOpacity(0.5),
            width: 2,
            style: BorderStyle.solid,
          ),
          color: AppColors.primaryBlue.withOpacity(0.05),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add $nextName',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryBlue,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    remaining == 0
                        ? '${semesters.length} recorded · Summer semesters available'
                        : '${semesters.length} recorded · $remaining remaining',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurface.withOpacity(0.5),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded,
                size: 16, color: AppColors.primaryBlue.withOpacity(0.7)),
          ],
        ),
      ),
    );
  }

  // ─── ④ Enhanced Semester Card ─────────────────────────────────────────────

  Widget _semesterCard(
      BuildContext context, Semester s, bool isDark, bool isWide) {
    final theme = Theme.of(context);
    final gpaColor = s.gpa >= 3.6
        ? AppColors.accentGreen
        : s.gpa >= 3.0
        ? AppColors.primaryBlue
        : s.gpa >= 2.4
        ? Colors.orange
        : s.gpa >= 2.0
        ? Colors.amber
        : AppColors.accentRed;

    final gradeDistrib = _gradeDistribution(s);
    final gradeSorted = gradeDistrib.entries.toList()
      ..sort((a, b) => _gradePoints(a.key).compareTo(_gradePoints(b.key)) * -1);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Transform.translate(
          offset: Offset(0, 20 * (1 - value)),
          child: Opacity(
            opacity: value,
            child: Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: gpaColor.withOpacity(0.2),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: gpaColor.withOpacity(isDark ? 0.05 : 0.1),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${s.courses.length} courses · ${s.totalCredits} credits',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface
                                    .withOpacity(0.5),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [gpaColor, gpaColor.withOpacity(0.85)],
                          ),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: gpaColor.withOpacity(0.25),
                              blurRadius: 6,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Text(
                          'GPA: ${s.gpa.toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: () => _showEditSemesterDialog(s),
                        iconSize: 22,
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(
                            minWidth: 36, minHeight: 36),
                        icon: Icon(Icons.edit_rounded,
                            color: AppColors.primaryBlue),
                        tooltip: 'Edit',
                      ),
                      IconButton(
                        onPressed: () => _confirmDeleteSemester(s),
                        iconSize: 22,
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(
                            minWidth: 36, minHeight: 36),
                        icon: const Icon(Icons.delete_rounded,
                            color: AppColors.accentRed),
                        tooltip: 'Delete',
                      ),
                    ],
                  ),

                  if (gradeSorted.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: gradeSorted.map((entry) {
                          final badgeColor = _gradeColor(entry.key);
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: badgeColor.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                    color: badgeColor.withOpacity(0.35)),
                              ),
                              child: Text(
                                '${entry.key} × ${entry.value}',
                                style: TextStyle(
                                  color: badgeColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),

                  HoverScaleWidget(
                    onTap: () => _showAddCourseDialog(s),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          vertical: 14, horizontal: 20),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.primaryBlue
                              .withOpacity(isDark ? 0.65 : 0.55),
                          width: 2.5,
                        ),
                        color: AppColors.primaryBlue.withOpacity(0.06),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_circle_outline_rounded,
                              color: AppColors.primaryBlue, size: 22),
                          const SizedBox(width: 10),
                          Text(
                            'Add Course',
                            style: TextStyle(
                              color: AppColors.primaryBlue,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (s.courses.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withOpacity(0.06)
                            : AppColors.backgroundLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              '#',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryBlue,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'Course',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryBlue,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            flex: 1,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Credits',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryBlue,
                                  fontSize: 11,
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            flex: 1,
                            child: Text(
                              'Grade',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryBlue,
                                fontSize: 11,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(width: 36),
                        ],
                      ),
                    ),

                  const SizedBox(height: 10),
                  ...s.courses.asMap().entries.map(
                          (e) => _courseRow(context, e.value, e.key + 1, isDark)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ─── Grade color ──────────────────────────────────────────────────────────

  Color _gradeColor(String grade) {
    switch (grade) {
      case 'A+':
        return const Color(0xFF046C4E);
      case 'A':
        return const Color(0xFF057A55);
      case 'A-':
        return const Color(0xFF0D9662);
      case 'B+':
        return const Color(0xFF9A5B0A);
      case 'B':
        return const Color(0xFFB8860B);
      case 'B-':
        return const Color(0xFFD4A017);
      case 'C+':
        return const Color(0xFFA63C0A);
      case 'C':
        return const Color(0xFFC45A12);
      case 'C-':
        return const Color(0xFFE07B2C);
      case 'D+':
        return const Color(0xFF92400E);
      case 'D':
        return const Color(0xFFA65D26);
      case 'F':
        return const Color(0xFFB91C1C);
      default:
        return AppColors.tertiaryLightGray;
    }
  }

  // ─── Course row ───────────────────────────────────────────────────────────

  Widget _courseRow(BuildContext context, Course c, int index, bool isDark) {
    final theme = Theme.of(context);
    final gradeColor = _gradeColor(c.grade);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '$index',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: theme.colorScheme.onSurface.withOpacity(0.8),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            flex: 3,
            child: _inputBox(
              initialValue: c.name,
              isDark: isDark,
              onTap: () => _showEditCourseDialog(c),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            flex: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 40),
              child: _inputBox(
                initialValue: '${c.credits}',
                isDark: isDark,
                onTap: () => _showEditCourseDialog(c),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            flex: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _showEditCourseDialog(c),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: gradeColor,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: gradeColor.withOpacity(0.4),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      c.grade,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          SizedBox(
            width: 36,
            height: 40,
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: Icon(Icons.delete_outline_rounded,
                  color: AppColors.accentRed, size: 20),
              onPressed: () => _confirmDeleteCourse(c),
              tooltip: 'Delete course',
            ),
          ),
        ],
      ),
    );
  }

  // ─── Snack bar helper ─────────────────────────────────────────────────────

  void _showGpaSnackBar(BuildContext context, String message,
      {bool isError = true}) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.info_outline_rounded
                  : Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: isError
            ? AppColors.accentRed.withOpacity(0.95)
            : AppColors.accentGreen.withOpacity(0.95),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        padding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }

  // ─── Dialogs ──────────────────────────────────────────────────────────────

  Future<void> _showAddSemesterDialog() async {
    const allSemesterOptions = [
      'Semester 1', 'Semester 2', 'Semester 3', 'Semester 4',
      'Semester 5', 'Semester 6', 'Semester 7', 'Semester 8',
      'Summer Semester',
    ];
    final state = cubit.state;
    final existingTitles = state is GpaLoaded
        ? state.semesters.map((s) => s.title).toSet()
        : <String>{};
    final availableOptions = allSemesterOptions
        .where((title) =>
            title == 'Summer Semester' || !existingTitles.contains(title))
        .toList();
    if (availableOptions.isEmpty) {
      if (mounted) {
        _showGpaSnackBar(
          context,
          'All semesters are already added. You cannot add more.',
          isError: true,
        );
      }
      return;
    }
    String selectedSemester = availableOptions.first;

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.add_circle_outline_rounded,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              const Text('Add Semester'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedSemester,
                decoration: InputDecoration(
                  labelText: 'Select Semester',
                  labelStyle: TextStyle(color: AppColors.primaryBlue),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: AppColors.primaryBlue,
                      width: 2,
                    ),
                  ),
                  prefixIcon: Icon(Icons.calendar_today_rounded,
                      color: AppColors.primaryBlue),
                ),
                items: availableOptions.map((semester) {
                  return DropdownMenuItem(
                    value: semester,
                    child: Text(semester),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) setState(() => selectedSemester = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel',
                  style: TextStyle(color: AppColors.primaryBlue)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(
                    horizontal: 24, vertical: 12),
              ),
              onPressed: () {
                cubit.addSemester(selectedSemester, rank: 0);
                Navigator.pop(context);
              },
              child:
              const Text('Add', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditSemesterDialog(Semester s) async {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final titleCtrl = TextEditingController(text: s.title);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: colorScheme.surface,
        icon: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withOpacity(0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.edit_calendar_rounded,
              color: AppColors.primaryBlue, size: 28),
        ),
        title: Text(
          'Edit Semester',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
          textAlign: TextAlign.center,
        ),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextField(
            controller: titleCtrl,
            style: TextStyle(color: colorScheme.onSurface),
            decoration: InputDecoration(
              labelText: 'Semester name',
              labelStyle: TextStyle(
                color: colorScheme.onSurface.withOpacity(0.7),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                BorderSide(color: AppColors.primaryBlue, width: 2),
              ),
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
            Text('Cancel', style: TextStyle(color: colorScheme.primary)),
          ),
          FilledButton.icon(
            onPressed: () async {
              final title = titleCtrl.text.trim();
              if (title.isEmpty) {
                if (ctx.mounted) {
                  _showGpaSnackBar(ctx, 'Please enter a semester name.');
                }
                return;
              }
              final updated = Semester(
                id: s.id,
                title: title,
                gpa: s.gpa,
                rank: s.rank,
                totalCredits: s.totalCredits,
              );
              await LocalDb.updateSemester(updated);
              await cubit.loadAll(silent: true);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteSemester(Semester s) async {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: colorScheme.surface,
        icon: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.accentRed.withOpacity(0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.delete_forever_rounded,
              color: AppColors.accentRed, size: 28),
        ),
        title: Text(
          'Delete Semester',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
          textAlign: TextAlign.center,
        ),
        content: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Are you sure you want to delete "${s.title}" and all its courses? This cannot be undone.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurface.withOpacity(0.85),
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child:
            Text('Cancel', style: TextStyle(color: colorScheme.primary)),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.delete_rounded, size: 18),
            label: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true && s.id != null) {
      await cubit.deleteSemester(s.id!);
    }
  }

  Future<void> _showAddCourseDialog(Semester s) async {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final loginData = await AuthService.getLoginData();
    final studentId = loginData['studentId'] ?? loginData['userId'];
    List<Map<String, dynamic>> courseOptions = [];
    if (studentId != null && studentId.toString().isNotEmpty) {
      courseOptions = await SupabaseRemoteDataSource()
          .getGpaCourseOptions(studentId.toString());
    }
    if (!mounted) return;
    final nameCtrl = TextEditingController();
    int selectedCredits = 3;
    String selectedGrade = 'A';
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            backgroundColor: colorScheme.surface,
            title: Text('Add Course',
                style: TextStyle(color: colorScheme.onSurface)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(color: colorScheme.onSurface),
                    decoration: InputDecoration(
                      labelText: 'Course name',
                      hintText: 'Select from list or type',
                      labelStyle: TextStyle(
                          color: colorScheme.onSurface.withOpacity(0.7)),
                      suffixIcon: courseOptions.isNotEmpty
                          ? IconButton(
                        icon: Icon(Icons.arrow_drop_down,
                            color: AppColors.primaryBlue),
                        tooltip: 'Choose from database',
                        onPressed: () => _showCoursePicker(
                          context: context,
                          options: courseOptions,
                          theme: theme,
                          onSelect: (name, credits) {
                            nameCtrl.text = name;
                            setState(() => selectedCredits = credits);
                            Navigator.pop(context);
                          },
                        ),
                      )
                          : null,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: selectedCredits,
                    decoration: InputDecoration(
                      labelText: 'Credits',
                      labelStyle: TextStyle(
                          color: colorScheme.onSurface.withOpacity(0.7)),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    dropdownColor: colorScheme.surfaceContainerHigh,
                    items: mtiCreditHours
                        .map((c) =>
                        DropdownMenuItem(value: c, child: Text('$c')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => selectedCredits = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedGrade,
                    decoration: InputDecoration(
                      labelText: 'Grade',
                      labelStyle: TextStyle(
                          color: colorScheme.onSurface.withOpacity(0.7)),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    dropdownColor: colorScheme.surfaceContainerHigh,
                    items: mtiGrades
                        .map((g) =>
                        DropdownMenuItem(value: g, child: Text(g)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => selectedGrade = v);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Cancel',
                    style: TextStyle(color: AppColors.primaryBlue)),
              ),
              FilledButton(
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(ErrorMessages.courseNameRequired),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                    return;
                  }
                  if (s.id != null) {
                    await cubit.addCourse(
                        s.id!, name, selectedCredits, selectedGrade);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue),
                child: const Text('Add'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showCoursePicker({
    required BuildContext context,
    required List<Map<String, dynamic>> options,
    required ThemeData theme,
    required void Function(String name, int credits) onSelect,
  }) {
    final colorScheme = theme.colorScheme;
    final filterCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      backgroundColor: colorScheme.surface,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) {
          final query = filterCtrl.text.toLowerCase();
          final filtered = query.isEmpty
              ? options
              : options
              .where((o) =>
              (o['name'] as String).toLowerCase().contains(query) ||
              (o['code']?.toString().toLowerCase().contains(query) ?? false))
              .toList();
          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    controller: filterCtrl,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(color: colorScheme.onSurface),
                    decoration: InputDecoration(
                      hintText: 'Search for course...',
                      prefixIcon: Icon(Icons.search,
                          color: colorScheme.onSurface.withOpacity(0.6)),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final o = filtered[i];
                      final code = o['code']?.toString() ?? '';
                      final name = o['name'] as String;
                      final credits = o['credits'] as int;
                      return ListTile(
                        title: Text(name,
                            style:
                            TextStyle(color: colorScheme.onSurface)),
                        subtitle: Text(
                            code.isEmpty
                                ? '$credits credits'
                                : '$code • $credits credits',
                            style: TextStyle(
                                color: colorScheme.onSurface
                                    .withOpacity(0.7))),
                        onTap: () => onSelect(name, credits),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showEditCourseDialog(Course c) async {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final loginData = await AuthService.getLoginData();
    final studentId = loginData['studentId'] ?? loginData['userId'];
    List<Map<String, dynamic>> courseOptions = [];
    if (studentId != null && studentId.toString().isNotEmpty) {
      courseOptions = await SupabaseRemoteDataSource()
          .getGpaCourseOptions(studentId.toString());
    }
    if (!mounted) return;
    final nameCtrl = TextEditingController(text: c.name);
    int selectedCredits =
    mtiCreditHours.contains(c.credits) ? c.credits : 3;
    String selectedGrade = mtiGrades.contains(c.grade) ? c.grade : 'A';
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            backgroundColor: colorScheme.surface,
            title: Text('Edit Course',
                style: TextStyle(color: colorScheme.onSurface)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(color: colorScheme.onSurface),
                    decoration: InputDecoration(
                      labelText: 'Course name',
                      hintText: 'Select from list or type',
                      labelStyle: TextStyle(
                          color: colorScheme.onSurface.withOpacity(0.7)),
                      suffixIcon: courseOptions.isNotEmpty
                          ? IconButton(
                        icon: Icon(Icons.arrow_drop_down,
                            color: AppColors.primaryBlue),
                        tooltip: 'Choose from database',
                        onPressed: () => _showCoursePicker(
                          context: context,
                          options: courseOptions,
                          theme: theme,
                          onSelect: (name, credits) {
                            nameCtrl.text = name;
                            setState(() => selectedCredits = credits);
                            Navigator.pop(context);
                          },
                        ),
                      )
                          : null,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: selectedCredits,
                    decoration: InputDecoration(
                      labelText: 'Credits (3 or 6)',
                      labelStyle: TextStyle(
                          color: colorScheme.onSurface.withOpacity(0.7)),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    dropdownColor: colorScheme.surfaceContainerHigh,
                    items: mtiCreditHours
                        .map((cr) =>
                        DropdownMenuItem(value: cr, child: Text('$cr')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => selectedCredits = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedGrade,
                    decoration: InputDecoration(
                      labelText: 'Grade',
                      labelStyle: TextStyle(
                          color: colorScheme.onSurface.withOpacity(0.7)),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    dropdownColor: colorScheme.surfaceContainerHigh,
                    items: mtiGrades
                        .map((g) =>
                        DropdownMenuItem(value: g, child: Text(g)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => selectedGrade = v);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Cancel',
                    style: TextStyle(color: AppColors.primaryBlue)),
              ),
              FilledButton(
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) {
                    if (context.mounted) {
                      _showGpaSnackBar(
                          context, ErrorMessages.courseNameRequired);
                    }
                    return;
                  }
                  final updated = Course(
                    id: c.id,
                    semesterId: c.semesterId,
                    name: name,
                    credits: selectedCredits,
                    grade: selectedGrade,
                  );
                  await cubit.updateCourse(updated);
                  if (context.mounted) Navigator.pop(context);
                },
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteCourse(Course c) async {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: colorScheme.surface,
        icon: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.accentRed.withOpacity(0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.remove_circle_outline_rounded,
              color: AppColors.accentRed, size: 28),
        ),
        title: Text(
          'Delete Course',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
          textAlign: TextAlign.center,
        ),
        content: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Remove "${c.name}" from this semester? This action cannot be undone.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurface.withOpacity(0.85),
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child:
            Text('Cancel', style: TextStyle(color: colorScheme.primary)),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.delete_rounded, size: 18),
            label: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true && c.id != null) {
      await cubit.deleteCourse(c.id!, c.semesterId);
    }
  }
}

// ─── Read-only input-like box ─────────────────────────────────────────────────

Widget _inputBox({
  required String initialValue,
  required bool isDark,
  VoidCallback? onTap,
  bool centerLabel = false,
}) {
  return GestureDetector(
    onTap: onTap,
    child: Container(
      height: 48,
      alignment: centerLabel ? Alignment.center : Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.18)
              : const Color(0xFFE5E0D9),
          width: 1.5,
        ),
        color: isDark ? const Color(0xFF2A2A2A) : Colors.white,
      ),
      child: Text(
        initialValue,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: centerLabel ? TextAlign.center : TextAlign.left,
        style: TextStyle(
          fontSize: centerLabel ? 16 : 15,
          fontWeight: centerLabel ? FontWeight.w700 : FontWeight.w500,
          color: isDark
              ? Colors.white.withOpacity(0.95)
              : const Color(0xFF374151),
        ),
      ),
    ),
  );
}