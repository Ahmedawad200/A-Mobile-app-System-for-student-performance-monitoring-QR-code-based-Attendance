import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../shared/utils/app_colors.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/widgets/skeleton/skeleton_loader.dart';
import '../../../shared/widgets/skeleton/skeleton_list.dart';
import '../../models/student_entity.dart';
import '../../viewmodels/students/students_bloc.dart';
import '../../viewmodels/students/students_state.dart';
import '../widgets/custom_app_bar.dart';
import 'widgets/student_card_widget.dart';

/// Responsive breakpoints
class _Breakpoints {
  static const double compact = 600;
  static const double expanded = 1200;

  static bool isCompact(double width) => width < compact;
  static bool isMedium(double width) => width >= compact && width < expanded;
  static bool isExpanded(double width) => width >= expanded;

  static int gridColumns(double width) {
    if (isExpanded(width)) return 3;
    if (isMedium(width)) return 2;
    return 1;
  }

  static double horizontalPadding(double width) {
    if (isExpanded(width)) return width * 0.06;
    if (isMedium(width)) return 24.0;
    return 16.0;
  }
}

class StudentsListScreen extends StatefulWidget {
  final String? facultyId;
  final String? role;

  const StudentsListScreen({
    super.key,
    this.facultyId,
    this.role,
  });

  @override
  State<StudentsListScreen> createState() => _StudentsListScreenState();
}

class _StudentsListScreenState extends State<StudentsListScreen>
    with SingleTickerProviderStateMixin {
  String? _selectedLevel;
  String _sortBy = 'name_asc';
  final TextEditingController _searchController = TextEditingController();

  // ── connectivity ──────────────────────────────────────────────────
  bool _isOnline = true;
  bool _connectivityResolved = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  // ── animation ─────────────────────────────────────────────────────
  late AnimationController _bannerController;
  late Animation<double> _bannerAnimation;

  // ── lifecycle ─────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();

    _bannerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _bannerAnimation = CurvedAnimation(
      parent: _bannerController,
      curve: Curves.easeOutCubic,
    );

    _initConnectivityThenLoad();
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    _searchController.dispose();
    _bannerController.dispose();
    super.dispose();
  }

  Future<void> _initConnectivityThenLoad() async {
    final results = await Connectivity().checkConnectivity();
    _applyConnectivity(results);

    _connectivitySub =
        Connectivity().onConnectivityChanged.listen(_applyConnectivity);

    if (mounted) {
      setState(() => _connectivityResolved = true);
      _triggerLoad();
    }
  }

  void _applyConnectivity(List<ConnectivityResult> results) {
    final nowOnline = results.any((r) => r != ConnectivityResult.none);
    if (!mounted) return;

    final wasOffline = !_isOnline;
    setState(() => _isOnline = nowOnline);

    if (!nowOnline) {
      _bannerController.forward();
    } else {
      _bannerController.reverse();
    }

    if (wasOffline && nowOnline && _connectivityResolved) {
      _triggerLoad();
    }
  }

  void _triggerLoad() {
    if (!mounted) return;
    try {
      context.read<StudentsBloc>().add(LoadStudentsEvent(
        facultyId: widget.facultyId,
        role: widget.role,
        isOnline: _isOnline,
      ));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ StudentsBloc not found — HOT RESTART required.');
        debugPrint('   $e');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please restart the app (Press R in terminal)'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 10),
          ),
        );
      }
    }
  }

  // ─── Initials Helper ──────────────────────────────────────────────

  String _getInitials(String fullName) {
    final parts = fullName.trim().split(' ');
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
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
                Expanded(child: Text('$label copied to clipboard')),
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

  Future<void> _launchEmail(String studentName, String studentEmail) async {
    final String subject =
    Uri.encodeComponent('Inquiry - $studentName (Student)');
    final String body = Uri.encodeComponent(
      'Dear $studentName,\n\n'
          'I hope this message finds you well.\n\n'
          '\nBest regards,\n[Your Name]',
    );

    final Uri emailUri =
    Uri.parse('mailto:$studentEmail?subject=$subject&body=$body');

    try {
      final bool launched = await launchUrl(
        emailUri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched && mounted) {
        final bool fallbackLaunched = await launchUrl(emailUri);
        if (!fallbackLaunched && mounted) {
          _showEmailFallbackDialog(studentName, studentEmail);
        }
      }
    } catch (e) {
      if (mounted) {
        _showEmailFallbackDialog(studentName, studentEmail);
      }
    }
  }

  // ─── Email Fallback Dialog ────────────────────────────────────────

  void _showEmailFallbackDialog(String name, String email) {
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
                email,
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
              _copyToClipboard(email, 'Email');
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

  // ─── GPA Color Helper ────────────────────────────────────────────

  Color _getGpaColor(double? gpa) {
    if (gpa == null) return AppColors.tertiaryLightGray;
    if (gpa >= 3.5) return AppColors.accentGreen;
    if (gpa >= 3.0) return AppColors.primaryBlue;
    if (gpa >= 2.5) return AppColors.secondaryBlue;
    return AppColors.accentRed;
  }

  // ─── Sort Helper ──────────────────────────────────────────────────

  List<StudentEntity> _sortList(List<StudentEntity> list) {
    final sorted = List<StudentEntity>.from(list);
    switch (_sortBy) {
      case 'name_asc':
        sorted.sort((a, b) =>
            a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
        break;
      case 'name_desc':
        sorted.sort((a, b) =>
            b.fullName.toLowerCase().compareTo(a.fullName.toLowerCase()));
        break;
      case 'level':
        sorted.sort((a, b) => a.academicLevelString
            .compareTo(b.academicLevelString));
        break;
      case 'id':
        sorted.sort((a, b) => a.studentId.compareTo(b.studentId));
        break;
      case 'gpa':
        sorted.sort((a, b) {
          final aGpa = a.currentGpa ?? 0.0;
          final bGpa = b.currentGpa ?? 0.0;
          return bGpa.compareTo(aGpa); // highest first
        });
        break;
    }
    return sorted;
  }

  String get _sortLabel {
    switch (_sortBy) {
      case 'name_desc':
        return 'Z-A';
      case 'level':
        return 'Level';
      case 'id':
        return 'ID';
      case 'gpa':
        return 'GPA';
      default:
        return 'A-Z';
    }
  }

  // ═══════════════════════════════════════════════════════════════════
  // ── BUILD ─────────────────────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const CustomAppBar(
        title: 'Students',
        showBackButton: false,
      ),
      body: AnimatedGradientBackground(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final hPad = _Breakpoints.horizontalPadding(width);

            return Column(
              children: [
                _buildConnectivityBanner(),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1400),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
                        child: Column(
                          children: [
                            _buildControlsRow(context, width),
                            const SizedBox(height: 16),
                          Expanded(child: _buildBody(context, width)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ─── Connectivity Banner ──────────────────────────────────────────

  Widget _buildConnectivityBanner() {
    return SizeTransition(
      sizeFactor: _bannerAnimation,
      axisAlignment: -1.0,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.offlineOrange,
              AppColors.offlineOrange.withOpacity(0.85),
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.wifi_off_rounded,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'You\'re offline',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Showing cached student list',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _triggerLoad,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white.withOpacity(0.15),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child:
                const Text('Retry', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Controls Row ─────────────────────────────────────────────────

  Widget _buildControlsRow(BuildContext context, double width) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final searchBar = _buildSearchBar(colorScheme, isDark);
    final filterRow = _buildFilterRow(colorScheme, isDark);

    if (_Breakpoints.isCompact(width)) {
      return Column(
        children: [
          searchBar,
          const SizedBox(height: 12),
          filterRow,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: searchBar),
        const SizedBox(width: 12),
        Expanded(flex: 2, child: filterRow),
      ],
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
        controller: _searchController,
        decoration: InputDecoration(
          prefixIcon:
          Icon(Icons.search_rounded, color: AppColors.primaryBlue),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
            icon: Icon(Icons.close_rounded,
                color: colorScheme.onSurface.withOpacity(0.4),
                size: 20),
            onPressed: () {
              _searchController.clear();
              try {
                context
                    .read<StudentsBloc>()
                    .add(SearchStudentsEvent(
                  '',
                  facultyId: widget.facultyId,
                  role: widget.role,
                ));
              } catch (_) {}
              setState(() {});
            },
          )
              : null,
          hintText: 'Search by Name, ID, or Email...',
          hintStyle: TextStyle(
            color: colorScheme.onSurface.withOpacity(0.4),
            fontSize: 14,
          ),
          filled: true,
          fillColor: isDark ? colorScheme.surface : Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide:
            BorderSide(color: AppColors.primaryBlue, width: 2),
          ),
          contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        style: TextStyle(color: colorScheme.onSurface, fontSize: 14),
        onChanged: (value) {
          setState(() {});
          try {
            context.read<StudentsBloc>().add(SearchStudentsEvent(
              value,
              facultyId: widget.facultyId,
              role: widget.role,
            ));
          } catch (e) {
            if (kDebugMode) debugPrint('❌ Search error: $e');
          }
        },
      ),
    );
  }

  // ─── Filter Row ───────────────────────────────────────────────────

  Widget _buildFilterRow(ColorScheme colorScheme, bool isDark) {
    return Row(
      children: [
        Expanded(child: _buildFilterDropdown(colorScheme, isDark)),
        const SizedBox(width: 10),
        _buildSortButton(colorScheme, isDark),
      ],
    );
  }

  Widget _buildFilterDropdown(ColorScheme colorScheme, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: DropdownButtonFormField<String>(
        value: _selectedLevel,
        decoration: InputDecoration(
          prefixIcon: Icon(Icons.filter_list_rounded,
              color: AppColors.primaryBlue, size: 20),
          labelText: 'Level',
          labelStyle: TextStyle(
            color: colorScheme.onSurface.withOpacity(0.6),
            fontSize: 13,
          ),
          filled: true,
          fillColor: isDark ? colorScheme.surface : Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide:
            BorderSide(color: AppColors.primaryBlue, width: 2),
          ),
          contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
        dropdownColor: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        items: ['All Levels', 'L1', 'L2', 'L3', 'L4'].map((level) {
          return DropdownMenuItem<String>(
            value: level == 'All Levels' ? null : level,
            child: Text(
              level,
              style:
              TextStyle(color: colorScheme.onSurface, fontSize: 13),
            ),
          );
        }).toList(),
        onChanged: (value) {
          setState(() => _selectedLevel = value);
          try {
            context.read<StudentsBloc>().add(FilterStudentsEvent(
              level: value,
              facultyId: widget.facultyId,
              role: widget.role,
            ));
          } catch (e) {
            if (kDebugMode) debugPrint('❌ Filter error: $e');
          }
        },
      ),
    );
  }

  // ─── Sort Button ──────────────────────────────────────────────────

  Widget _buildSortButton(ColorScheme colorScheme, bool isDark) {
    return PopupMenuButton<String>(
      onSelected: (value) {
        setState(() => _sortBy = value);
      },
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      offset: const Offset(0, 48),
      itemBuilder: (context) => [
        _buildSortMenuItem(
            'name_asc', 'Name (A-Z)', Icons.arrow_upward_rounded),
        _buildSortMenuItem(
            'name_desc', 'Name (Z-A)', Icons.arrow_downward_rounded),
        _buildSortMenuItem('level', 'Level', Icons.school_rounded),
        _buildSortMenuItem('id', 'Student ID', Icons.badge_rounded),
        _buildSortMenuItem(
            'gpa', 'GPA (High-Low)', Icons.star_rounded),
      ],
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isDark ? colorScheme.surface : Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.05),
              blurRadius: 15,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sort_rounded,
                size: 18, color: AppColors.primaryBlue),
            const SizedBox(width: 6),
            Text(
              _sortLabel,
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurface.withOpacity(0.7),
                fontWeight: FontWeight.w600,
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

  PopupMenuItem<String> _buildSortMenuItem(
      String value, String label, IconData icon) {
    final isSelected = _sortBy == value;
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon,
              size: 18,
              color:
              isSelected ? AppColors.primaryBlue : Colors.grey),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight:
                isSelected ? FontWeight.w600 : FontWeight.normal,
                color: isSelected ? AppColors.primaryBlue : null,
              ),
            ),
          ),
          if (isSelected)
            Icon(Icons.check_rounded,
                size: 18, color: AppColors.primaryBlue),
        ],
      ),
    );
  }

  // ─── Body ─────────────────────────────────────────────────────────

  Widget _buildBody(BuildContext context, double width) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    try {
      return BlocBuilder<StudentsBloc, StudentsState>(
        builder: (context, state) {
          if (state is StudentsLoading) {
            return _buildLoadingSkeleton(width);
          }
          if (state is StudentsLoaded) {
            if (state.students.isEmpty) {
              return _buildEmptyState(colorScheme, isDark);
            }
            return _buildStudentsList(state, colorScheme, isDark, width);
          }
          if (state is StudentsError) {
            return _buildErrorState(
                state.message, colorScheme, isDark);
          }
          return _buildInitialState(colorScheme, isDark);
        },
      );
    } catch (e) {
      if (kDebugMode) debugPrint('❌ BlocBuilder error: $e');
      return _buildBlocErrorState(colorScheme);
    }
  }

  // ─── Loading Skeleton ─────────────────────────────────────────────

  Widget _buildLoadingSkeleton(double width) {
    final columns = _Breakpoints.gridColumns(width);

    if (columns == 1) {
      return ShimmerSkeleton(
        child: const SkeletonList(
          itemCount: 8,
          showHeader: true,
          cardHeight: 80,
        ),
      );
    }

    return ShimmerSkeleton(
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: _cardAspectRatio(width, columns),
        ),
        itemCount: 6,
        itemBuilder: (context, index) {
          return Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
          );
        },
      ),
    );
  }

  // ─── Students List ────────────────────────────────────────────────

  Widget _buildStudentsList(
      StudentsLoaded state,
      ColorScheme colorScheme,
      bool isDark,
      double width,
      ) {
    final sortedStudents = _sortList(state.students);
    final columns = _Breakpoints.gridColumns(width);

    return Column(
      children: [
        _buildResultHeader(
            state, sortedStudents.length, colorScheme),
        const SizedBox(height: 12),
        Expanded(
          child: columns == 1
              ? ListView.builder(
            physics: const BouncingScrollPhysics(),
            itemCount: sortedStudents.length,
            itemBuilder: (context, index) {
              final student = sortedStudents[index];
              return KeyedSubtree(
                key: ValueKey(
                    'student_${student.studentId}_$index'),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: Duration(
                      milliseconds:
                      200 + (index * 40).clamp(0, 600)),
                  builder: (context, value, child) =>
                      Transform.translate(
                        offset: Offset(0, 16 * (1 - value)),
                        child:
                        Opacity(opacity: value, child: child),
                      ),
                  child: _buildSwipeableStudentCard(
                      student, colorScheme, isDark),
                ),
              );
            },
          )
              : GridView.builder(
            physics: const BouncingScrollPhysics(),
            gridDelegate:
            SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio:
              _cardAspectRatio(width, columns),
            ),
            itemCount: sortedStudents.length,
            itemBuilder: (context, index) {
              final student = sortedStudents[index];
              return KeyedSubtree(
                key: ValueKey(
                    'student_${student.studentId}_$index'),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: Duration(
                      milliseconds:
                      200 + (index * 40).clamp(0, 600)),
                  builder: (context, value, child) =>
                      Transform.translate(
                        offset: Offset(0, 16 * (1 - value)),
                        child:
                        Opacity(opacity: value, child: child),
                      ),
                  // ✅ Pass onTap directly to StudentCard
                  child: StudentCard(
                    student: student,
                    onTap: () => _showStudentDetails(
                        context, student, colorScheme),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ─── Swipeable Student Card ───────────────────────────────────────

  Widget _buildSwipeableStudentCard(
      StudentEntity student, ColorScheme colorScheme, bool isDark) {
    return Dismissible(
      key: ValueKey('swipe_${student.studentId}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        _launchEmail(student.fullName, student.email);
        return false;
      },
      background: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 28),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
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
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        // ✅ Pass onTap directly — no GestureDetector wrapper needed
        child: StudentCard(
          student: student,
          onTap: () =>
              _showStudentDetails(context, student, colorScheme),
        ),
      ),
    );
  }

  // ─── Result Header ────────────────────────────────────────────────

  Widget _buildResultHeader(
      StudentsLoaded state, int count, ColorScheme colorScheme) {
    return Row(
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
                '$count student${count == 1 ? '' : 's'} found',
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
        if (_selectedLevel != null)
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.accentPurple.withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: AppColors.accentPurple.withOpacity(0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.filter_alt_rounded,
                    size: 13, color: AppColors.accentPurple),
                const SizedBox(width: 4),
                Text(
                  _selectedLevel!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accentPurple,
                  ),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedLevel = null);
                    try {
                      context
                          .read<StudentsBloc>()
                          .add(FilterStudentsEvent(
                        level: null,
                        facultyId: widget.facultyId,
                        role: widget.role,
                      ));
                    } catch (_) {}
                  },
                  child: Icon(Icons.close_rounded,
                      size: 14, color: AppColors.accentPurple),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  // ── ENHANCED STUDENT DETAILS BOTTOM SHEET ─────────────────────────
  // ═══════════════════════════════════════════════════════════════════

  void _showStudentDetails(BuildContext context,
      StudentEntity student, ColorScheme colorScheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.35,
          maxChildSize: 0.9,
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
                  _buildProfileHeader(student, colorScheme),

                  const SizedBox(height: 20),

                  // ── Scrollable Content ──
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20),
                      children: [
                        _buildInfoGrid(
                            student, colorScheme, isDark),
                        const SizedBox(height: 24),
                        _buildQuickActions(
                            ctx, student, colorScheme, isDark),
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

  // ─── Profile Header ───────────────────────────────────────────────

  Widget _buildProfileHeader(
      StudentEntity student, ColorScheme colorScheme) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: Colors.white.withOpacity(0.2),
            child: Text(
              _getInitials(student.fullName),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  student.fullName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _buildHeaderBadge('Student'),
                    _buildHeaderBadge(
                        student.academicLevelString),
                    if (student.major != null)
                      _buildHeaderBadge(student.major!,
                          opacity: 0.15),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderBadge(String text,
      {double opacity = 0.2}) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(opacity),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  // ─── Info Grid ────────────────────────────────────────────────────

  Widget _buildInfoGrid(StudentEntity student,
      ColorScheme colorScheme, bool isDark) {
    final gpaColor = _getGpaColor(student.currentGpa);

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

        // Row 1: Student ID + Level
        Row(
          children: [
            Expanded(
              child: _buildInfoCard(
                icon: Icons.badge_rounded,
                label: 'Student ID',
                value: student.studentId,
                colorScheme: colorScheme,
                isDark: isDark,
                color: AppColors.primaryBlue,
                onLongPress: () => _copyToClipboard(
                    student.studentId, 'Student ID'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildInfoCard(
                icon: Icons.school_rounded,
                label: 'Level',
                value: student.academicLevelString,
                colorScheme: colorScheme,
                isDark: isDark,
                color: AppColors.accentPurple,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Row 2: GPA + Credits
        Row(
          children: [
            Expanded(
              child: _buildInfoCard(
                icon: Icons.star_rounded,
                label: 'GPA',
                value: student.currentGpa?.toStringAsFixed(2) ??
                    'N/A',
                colorScheme: colorScheme,
                isDark: isDark,
                color: gpaColor,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildInfoCard(
                icon: Icons.credit_score_rounded,
                label: 'Credits Earned',
                value:
                '${student.totalCreditHoursEarned} hrs',
                colorScheme: colorScheme,
                isDark: isDark,
                color: Colors.indigo,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Row 3: Full-width Email
        _buildInfoCard(
          icon: Icons.email_rounded,
          label: 'Email Address',
          value: student.email,
          colorScheme: colorScheme,
          isDark: isDark,
          color: Colors.teal,
          fullWidth: true,
          onLongPress: () =>
              _copyToClipboard(student.email, 'Email'),
        ),

        // Row 4: Major (if available)
        if (student.major != null) ...[
          const SizedBox(height: 12),
          _buildInfoCard(
            icon: Icons.menu_book_rounded,
            label: 'Major',
            value: student.major!,
            colorScheme: colorScheme,
            isDark: isDark,
            color: Colors.deepOrange,
            fullWidth: true,
          ),
        ],

        // Row 5: Entry Year (if available)
        if (student.entryYear != null) ...[
          const SizedBox(height: 12),
          _buildInfoCard(
            icon: Icons.calendar_today_rounded,
            label: 'Entry Year',
            value: student.entryYear!,
            colorScheme: colorScheme,
            isDark: isDark,
            color: Colors.brown,
            fullWidth: true,
          ),
        ],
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
                  Tooltip(
                    message: 'Long press to copy',
                    child: Icon(
                      Icons.copy_rounded,
                      size: 12,
                      color: color.withOpacity(0.4),
                    ),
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

  Widget _buildQuickActions(BuildContext ctx,
      StudentEntity student, ColorScheme colorScheme, bool isDark) {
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
            // Send Email
            Expanded(
              child: _buildActionButton(
                icon: Icons.email_rounded,
                label: 'Email',
                color: AppColors.primaryBlue,
                isDark: isDark,
                onTap: () {
                  Navigator.pop(ctx);
                  _launchEmail(student.fullName, student.email);
                },
              ),
            ),
            const SizedBox(width: 10),

            // Copy ID
            Expanded(
              child: _buildActionButton(
                icon: Icons.copy_rounded,
                label: 'Copy ID',
                color: AppColors.accentPurple,
                isDark: isDark,
                onTap: () => _copyToClipboard(
                    student.studentId, 'Student ID'),
              ),
            ),
            const SizedBox(width: 10),

            // Copy Email
            Expanded(
              child: _buildActionButton(
                icon: Icons.alternate_email_rounded,
                label: 'Copy Email',
                color: Colors.teal,
                isDark: isDark,
                onTap: () => _copyToClipboard(
                    student.email, 'Email'),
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
            border: Border.all(color: color.withOpacity(0.2)),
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

  // ═══════════════════════════════════════════════════════════════════
  // ── STATE WIDGETS ─────────────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildEmptyState(ColorScheme colorScheme, bool isDark) {
    final hasFilters = _selectedLevel != null ||
        _searchController.text.isNotEmpty;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _iconCircle(
              hasFilters
                  ? Icons.search_off_rounded
                  : Icons.people_outline_rounded,
              isDark,
              colorScheme,
            ),
            const SizedBox(height: 24),
            Text(
              hasFilters
                  ? 'No matching students'
                  : 'No students found',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                hasFilters
                    ? 'Try adjusting your search or filters'
                    : _isOnline
                    ? 'No student records available yet'
                    : 'No cached data available.\nOpen this screen while online first.',
                style: TextStyle(
                  color:
                  colorScheme.onSurface.withOpacity(0.6),
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 28),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                if (hasFilters)
                  OutlinedButton.icon(
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _selectedLevel = null);
                      _triggerLoad();
                    },
                    icon: const Icon(Icons.clear_all_rounded,
                        size: 18),
                    label: const Text('Clear Filters'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryBlue,
                      side: BorderSide(
                          color: AppColors.primaryBlue),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                        BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ElevatedButton.icon(
                  onPressed: _triggerLoad,
                  icon: const Icon(Icons.refresh_rounded,
                      size: 18),
                  label: const Text('Refresh'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInitialState(
      ColorScheme colorScheme, bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _iconCircle(
              Icons.school_rounded, isDark, colorScheme),
          const SizedBox(height: 24),
          Text(
            'Loading students...',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 160,
            child: LinearProgressIndicator(
              borderRadius: BorderRadius.circular(10),
              color: AppColors.primaryBlue,
              backgroundColor:
              AppColors.primaryBlue.withOpacity(0.15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(
      String message, ColorScheme colorScheme, bool isDark) {
    final isOffline = !_isOnline ||
        message.toLowerCase().contains('network') ||
        message.toLowerCase().contains('internet') ||
        message.toLowerCase().contains('connection') ||
        message.toLowerCase().contains('socket') ||
        message.toLowerCase().contains('timeout');

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(28),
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
                size: 52,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              isOffline
                  ? 'You\'re offline'
                  : 'Something went wrong',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
                fontSize: 19,
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                isOffline
                    ? 'Check your internet connection and try again'
                    : message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color:
                  colorScheme.onSurface.withOpacity(0.65),
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              onPressed: _triggerLoad,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try Again'),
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

  Widget _buildBlocErrorState(ColorScheme colorScheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.restart_alt_rounded,
                  size: 56, color: Colors.red.shade400),
            ),
            const SizedBox(height: 20),
            Text(
              'Please Restart the App',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Press "R" (capital R) in your terminal\nfor Hot Restart',
              style: TextStyle(
                fontSize: 14,
                color:
                colorScheme.onSurface.withOpacity(0.7),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              onPressed: () => Navigator.of(context)
                  .popUntil((route) => route.isFirst),
              icon: const Icon(Icons.dashboard_rounded),
              label: const Text('Go to Dashboard'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 24, vertical: 14),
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

  // ─── Shared Icon Circle ───────────────────────────────────────────

  Widget _iconCircle(
      IconData icon, bool isDark, ColorScheme colorScheme) {
    return Container(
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
      child:
      Icon(icon, size: 56, color: AppColors.primaryBlue),
    );
  }

  double _cardAspectRatio(double width, int columns) {
    if (columns == 3) return 1.6;
    if (columns == 2) return 2.0;
    return 3.5;
  }
}