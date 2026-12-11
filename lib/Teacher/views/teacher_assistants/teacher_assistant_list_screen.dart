import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/skeleton/skeleton_loader.dart';
import '../../../shared/widgets/skeleton/skeleton_list.dart';
import '../../viewmodels/teacher_assistant/teacher_assistant_cubit.dart';
import '../../viewmodels/teacher_assistant/teacher_assistant_state.dart';
import '../widgets/custom_app_bar.dart';

class TeacherAssistantListScreen extends StatefulWidget {
  final String? departmentCode;
  final String? courseCode;

  const TeacherAssistantListScreen({
    super.key,
    this.departmentCode,
    this.courseCode,
  });

  @override
  State<TeacherAssistantListScreen> createState() =>
      _TeacherAssistantListScreenState();
}

class _TeacherAssistantListScreenState
    extends State<TeacherAssistantListScreen> {
  String _sortBy = 'name_asc';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadTeacherAssistants();
    });
  }

  void _loadTeacherAssistants() {
    if (widget.courseCode != null) {
      context
          .read<TeacherAssistantCubit>()
          .loadTeacherAssistantsByCourse(widget.courseCode!);
    } else if (widget.departmentCode != null) {
      context
          .read<TeacherAssistantCubit>()
          .loadTeacherAssistantsByDepartment(widget.departmentCode!);
    } else {
      context.read<TeacherAssistantCubit>().loadAllTeacherAssistants();
    }
  }

  String get _title {
    if (widget.courseCode != null) return 'Course T.As';
    if (widget.departmentCode != null) return 'Department T.As';
    return 'Teacher Assistants';
  }

  String _getInitials(String fullName) {
    return fullName
        .split(' ')
        .map((n) => n.isNotEmpty ? n[0] : '')
        .take(2)
        .join()
        .toUpperCase();
  }

  // ─── Sort Helper ──────────────────────────────────────────────────

  List<dynamic> _sortList(List<dynamic> list) {
    final sorted = List<dynamic>.from(list);
    switch (_sortBy) {
      case 'name_asc':
        sorted.sort((a, b) =>
            a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
        break;
      case 'name_desc':
        sorted.sort((a, b) =>
            b.fullName.toLowerCase().compareTo(a.fullName.toLowerCase()));
        break;
      case 'department':
        sorted.sort((a, b) {
          final aDep = a.depCode ?? '';
          final bDep = b.depCode ?? '';
          return aDep.toLowerCase().compareTo(bDep.toLowerCase());
        });
        break;
    }
    return sorted;
  }

  // ─── Copy to Clipboard ───────────────────────────────────────────

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text)).then((_) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded,
                    color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Text('$label copied to clipboard'),
              ],
            ),
            backgroundColor: Colors.green.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    });
  }

  // ─── Launch Email ─────────────────────────────────────────────────

  Future<void> _launchEmail(String taName, String taEmail) async {
    final String subject =
    Uri.encodeComponent('Inquiry - $taName (Teacher Assistant)');
    final String body = Uri.encodeComponent(
      'Dear $taName,\n\n'
          'I hope this message finds you well.\n\n'
          '\nBest regards,\n[Your Name]',
    );

    final Uri emailUri =
    Uri.parse('mailto:$taEmail?subject=$subject&body=$body');

    try {
      final bool launched = await launchUrl(
        emailUri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched && mounted) {
        final bool fallbackLaunched = await launchUrl(emailUri);
        if (!fallbackLaunched && mounted) {
          _showEmailFallbackDialog(taName, taEmail);
        }
      }
    } catch (e) {
      if (mounted) {
        _showEmailFallbackDialog(taName, taEmail);
      }
    }
  }

  // ─── Email Fallback Dialog ────────────────────────────────────────

  void _showEmailFallbackDialog(String taName, String taEmail) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Icon(Icons.email_rounded, color: AppColors.primaryBlue),
            const SizedBox(width: 10),
            const Text('Email Address'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Could not open email app automatically. '
                  'You can copy the email address and send manually:',
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.primaryBlue.withOpacity(0.2),
                ),
              ),
              child: SelectableText(
                taEmail,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              _copyToClipboard(taEmail, 'Email');
              Navigator.pop(ctx);
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy Email'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: CustomAppBar(title: _title),
      body: Column(
        children: [
          // ── Sticky Search Bar ──
          Container(
            color: colorScheme.surface,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: _buildSearchBar(colorScheme, isDark),
          ),

          // ── Content ──
          Expanded(
            child: BlocBuilder<TeacherAssistantCubit, TeacherAssistantState>(
              builder: (context, state) {
                if (state is TeacherAssistantLoading) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: ShimmerSkeleton(
                      child: const SkeletonList(
                        itemCount: 8,
                        showHeader: true,
                        cardHeight: 76,
                      ),
                    ),
                  );
                } else if (state is TeacherAssistantLoaded) {
                  if (state.teacherAssistants.isEmpty) {
                    return _buildEmptyState(colorScheme, isDark);
                  }
                  return _buildTAList(state, colorScheme, isDark);
                } else if (state is TeacherAssistantError) {
                  return _buildErrorState(
                      state.message, colorScheme, isDark);
                }
                return _buildInitialState(colorScheme, isDark);
              },
            ),
          ),
        ],
      ),
    );
  }

  // ─── Search Bar ───────────────────────────────────────────────────

  Widget _buildSearchBar(ColorScheme colorScheme, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: TextField(
        decoration: InputDecoration(
          prefixIcon:
          Icon(Icons.search_rounded, color: AppColors.primaryBlue),
          hintText: 'Search by name or email...',
          hintStyle: TextStyle(
            color: colorScheme.onSurface.withOpacity(0.45),
            fontSize: 14,
          ),
          filled: true,
          fillColor: isDark ? colorScheme.surface : Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide:
            BorderSide(color: AppColors.primaryBlue, width: 2),
          ),
          contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        style: TextStyle(color: colorScheme.onSurface, fontSize: 14),
        onChanged: (value) {
          context
              .read<TeacherAssistantCubit>()
              .searchTeacherAssistants(value);
        },
      ),
    );
  }

  // ─── Result Header with Count & Sort ──────────────────────────────

  Widget _buildResultHeader(
      TeacherAssistantLoaded state, ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 4),
      child: Row(
        children: [
          Container(
            padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.people_rounded,
                    size: 14, color: AppColors.primaryBlue),
                const SizedBox(width: 6),
                Text(
                  '${state.teacherAssistants.length} T.As found',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          _buildSortButton(colorScheme),
        ],
      ),
    );
  }

  // ─── Sort Button ──────────────────────────────────────────────────

  Widget _buildSortButton(ColorScheme colorScheme) {
    return PopupMenuButton<String>(
      onSelected: (value) {
        setState(() => _sortBy = value);
      },
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      offset: const Offset(0, 40),
      itemBuilder: (context) => [
        _buildSortMenuItem(
            'name_asc', 'Name (A-Z)', Icons.arrow_upward_rounded),
        _buildSortMenuItem(
            'name_desc', 'Name (Z-A)', Icons.arrow_downward_rounded),
        _buildSortMenuItem(
            'department', 'Department', Icons.business_rounded),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          border: Border.all(
              color: colorScheme.onSurface.withOpacity(0.15)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sort_rounded,
                size: 18,
                color: colorScheme.onSurface.withOpacity(0.6)),
            const SizedBox(width: 6),
            Text(
              _sortLabel,
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurface.withOpacity(0.7),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded,
                size: 16,
                color: colorScheme.onSurface.withOpacity(0.5)),
          ],
        ),
      ),
    );
  }

  String get _sortLabel {
    switch (_sortBy) {
      case 'name_desc':
        return 'Z-A';
      case 'department':
        return 'Dept';
      default:
        return 'A-Z';
    }
  }

  PopupMenuItem<String> _buildSortMenuItem(
      String value, String label, IconData icon) {
    final isSelected = _sortBy == value;
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon,
              size: 18,
              color: isSelected
                  ? AppColors.primaryBlue
                  : Colors.grey),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontWeight:
              isSelected ? FontWeight.w600 : FontWeight.normal,
              color: isSelected ? AppColors.primaryBlue : null,
            ),
          ),
          if (isSelected) ...[
            const Spacer(),
            Icon(Icons.check_rounded,
                size: 18, color: AppColors.primaryBlue),
          ],
        ],
      ),
    );
  }

  // ─── TA List ──────────────────────────────────────────────────────

  Widget _buildTAList(
      TeacherAssistantLoaded state, ColorScheme colorScheme, bool isDark) {
    final sortedList = _sortList(state.teacherAssistants);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          // Offline Banner
          if (state.isOffline)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12, top: 8),
              padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.offlineOrange.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: AppColors.offlineOrange.withOpacity(0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.wifi_off_rounded,
                      size: 16, color: AppColors.offlineOrange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Showing cached data — you're offline",
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.offlineOrange,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Result Header
          _buildResultHeader(state, colorScheme),

          // List
          Expanded(
            child: ListView.builder(
              physics: const BouncingScrollPhysics(),
              itemCount: sortedList.length,
              itemBuilder: (context, index) {
                final ta = sortedList[index];
                return KeyedSubtree(
                  key: ValueKey('ta_${ta.taId}_$index'),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration:
                    Duration(milliseconds: 180 + (index * 40)),
                    builder: (context, value, child) =>
                        Transform.translate(
                          offset: Offset(0, 16 * (1 - value)),
                          child: Opacity(opacity: value, child: child),
                        ),
                    child:
                    _buildSwipeableTACard(ta, colorScheme, isDark),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ─── Swipeable TA Card ────────────────────────────────────────────

  Widget _buildSwipeableTACard(
      dynamic ta, ColorScheme colorScheme, bool isDark) {
    return Dismissible(
      key: ValueKey('swipe_${ta.taId}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        _launchEmail(ta.fullName, ta.email);
        return false;
      },
      background: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.email_rounded, color: Colors.white, size: 28),
            SizedBox(height: 4),
            Text(
              'Email',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
      child: _buildTACard(ta, colorScheme, isDark),
    );
  }

  // ─── TA Card ──────────────────────────────────────────────────────

  Widget _buildTACard(
      dynamic ta, ColorScheme colorScheme, bool isDark) {
    final initials = _getInitials(ta.fullName);
    final hasDepartment =
        ta.depCode != null && ta.depCode!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue
                .withOpacity(isDark ? 0.12 : 0.07),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(
          color: AppColors.primaryBlue.withOpacity(0.08),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showTADetails(context, ta, colorScheme),
          borderRadius: BorderRadius.circular(20),
          splashColor: AppColors.primaryBlue.withOpacity(0.1),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                // Avatar
                Container(
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color:
                        AppColors.primaryBlue.withOpacity(0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: CircleAvatar(
                    radius: 28,
                    backgroundColor: Colors.transparent,
                    child: Text(
                      initials,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),

                // Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ta.fullName,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Icon(
                            Icons.email_rounded,
                            size: 15,
                            color: colorScheme.onSurface
                                .withOpacity(0.55),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              ta.email,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: colorScheme.onSurface
                                    .withOpacity(0.65),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      if (hasDepartment) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              Icons.business_rounded,
                              size: 15,
                              color: colorScheme.onSurface
                                  .withOpacity(0.55),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primaryBlue
                                    .withOpacity(0.1),
                                borderRadius:
                                BorderRadius.circular(8),
                              ),
                              child: Text(
                                ta.depCode!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.primaryBlue,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                // Arrow
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue
                        .withOpacity(isDark ? 0.18 : 0.09),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Bottom Sheet ─────────────────────────────────────────────────

  void _showTADetails(
      BuildContext context, dynamic ta, ColorScheme colorScheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.55,
          minChildSize: 0.35,
          maxChildSize: 0.85,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28)),
              ),
              child: Column(
                children: [
                  // ── Drag Handle ──
                  Container(
                    width: 40,
                    height: 5,
                    margin:
                    const EdgeInsets.only(top: 12, bottom: 8),
                    decoration: BoxDecoration(
                      color:
                      colorScheme.onSurface.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),

                  // ── Profile Header ──
                  Container(
                    width: double.infinity,
                    margin:
                    const EdgeInsets.symmetric(horizontal: 20),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryBlue
                              .withOpacity(0.3),
                          blurRadius: 15,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor:
                          Colors.white.withOpacity(0.2),
                          child: Text(
                            _getInitials(ta.fullName),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                            CrossAxisAlignment.start,
                            children: [
                              Text(
                                ta.fullName,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding:
                                const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white
                                      .withOpacity(0.2),
                                  borderRadius:
                                  BorderRadius.circular(20),
                                ),
                                child: const Text(
                                  'Teacher Assistant',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── Scrollable Content ──
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20),
                      children: [
                        // Info Grid
                        _buildInfoGrid(
                            ta, colorScheme, isDark),

                        const SizedBox(height: 24),

                        // Quick Actions
                        _buildQuickActions(
                            ctx, ta, colorScheme, isDark),

                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ─── Info Grid ────────────────────────────────────────────────────

  Widget _buildInfoGrid(
      dynamic ta, ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Information',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),

        // Two-column row
        Row(
          children: [
            Expanded(
              child: _buildInfoCard(
                icon: Icons.badge_rounded,
                label: 'TA ID',
                value: ta.taId,
                colorScheme: colorScheme,
                isDark: isDark,
                color: AppColors.primaryBlue,
                onLongPress: () =>
                    _copyToClipboard(ta.taId, 'TA ID'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildInfoCard(
                icon: Icons.business_rounded,
                label: 'Department',
                value: ta.depCode ?? 'N/A',
                colorScheme: colorScheme,
                isDark: isDark,
                color: AppColors.accentPurple,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Full-width email card
        _buildInfoCard(
          icon: Icons.email_rounded,
          label: 'Email Address',
          value: ta.email,
          colorScheme: colorScheme,
          isDark: isDark,
          color: Colors.teal,
          fullWidth: true,
          onLongPress: () =>
              _copyToClipboard(ta.email, 'Email'),
        ),
      ],
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String label,
    required String value,
    required ColorScheme colorScheme,
    required bool isDark,
    required Color color,
    bool fullWidth = false,
    VoidCallback? onLongPress,
  }) {
    return GestureDetector(
      onLongPress: onLongPress,
      child: Container(
        width: fullWidth ? double.infinity : null,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withOpacity(isDark ? 0.12 : 0.06),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.15)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: color.withOpacity(0.8),
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                if (onLongPress != null)
                  Icon(
                    Icons.copy_rounded,
                    size: 12,
                    color: color.withOpacity(0.4),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ],
        ),
      ),
    );
  }

  // ─── Quick Actions ────────────────────────────────────────────────

  Widget _buildQuickActions(BuildContext ctx, dynamic ta,
      ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Actions',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildActionButton(
                icon: Icons.email_rounded,
                label: 'Email',
                color: AppColors.primaryBlue,
                isDark: isDark,
                onTap: () {
                  Navigator.pop(ctx);
                  _launchEmail(ta.fullName, ta.email);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildActionButton(
                icon: Icons.copy_rounded,
                label: 'Copy ID',
                color: AppColors.accentPurple,
                isDark: isDark,
                onTap: () =>
                    _copyToClipboard(ta.taId, 'TA ID'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildActionButton(
                icon: Icons.alternate_email_rounded,
                label: 'Copy Email',
                color: Colors.teal,
                isDark: isDark,
                onTap: () =>
                    _copyToClipboard(ta.email, 'Email'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        splashColor: color.withOpacity(0.2),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: color.withOpacity(isDark ? 0.15 : 0.08),
            borderRadius: BorderRadius.circular(16),
            border:
            Border.all(color: color.withOpacity(0.2)),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Empty State ──────────────────────────────────────────────────

  Widget _buildEmptyState(ColorScheme colorScheme, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primaryBlue
                        .withOpacity(isDark ? 0.2 : 0.1),
                    AppColors.accentPurple
                        .withOpacity(isDark ? 0.15 : 0.08),
                  ],
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person_search_rounded,
                size: 64,
                color: AppColors.primaryBlue,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No teacher assistants found',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Try adjusting your search or filters',
              style: TextStyle(
                color: colorScheme.onSurface.withOpacity(0.65),
                fontSize: 15,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _loadTeacherAssistants,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryBlue,
                side: BorderSide(color: AppColors.primaryBlue),
                padding: const EdgeInsets.symmetric(
                    horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Initial State ────────────────────────────────────────────────

  Widget _buildInitialState(ColorScheme colorScheme, bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primaryBlue
                      .withOpacity(isDark ? 0.2 : 0.1),
                  AppColors.accentPurple
                      .withOpacity(isDark ? 0.15 : 0.08),
                ],
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.people_rounded,
              size: 64,
              color: AppColors.primaryBlue,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Loading teacher assistants...',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Error State ──────────────────────────────────────────────────

  Widget _buildErrorState(
      String message, ColorScheme colorScheme, bool isDark) {
    final isOffline = ErrorMessages.isNetworkError(message);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: (isOffline
                    ? AppColors.offlineOrange
                    : AppColors.accentRed)
                    .withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isOffline
                    ? Icons.wifi_off_rounded
                    : Icons.error_outline_rounded,
                color: isOffline
                    ? AppColors.offlineOrange
                    : AppColors.accentRed,
                size: 56,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              isOffline
                  ? ErrorMessages.offlineEmptyTitle
                  : ErrorMessages.somethingWentWrong,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colorScheme.onSurface.withOpacity(0.7),
                fontSize: 14.5,
              ),
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              onPressed: _loadTeacherAssistants,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text(ErrorMessages.tryAgain),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 32, vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}