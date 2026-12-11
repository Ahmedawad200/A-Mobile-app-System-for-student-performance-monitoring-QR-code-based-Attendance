import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../prediction/prediction.dart';
import '../../prediction/prediction_settings_repository.dart';
import '../../shared/utils/app_colors.dart';
import '../views/widgets/custom_app_bar.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Custom SnackBar helper
// ─────────────────────────────────────────────────────────────────────────────

/// Shows a styled SnackBar.
///
/// Always clears any existing SnackBar before showing a new one so that
/// parent and child widgets sharing the same [ScaffoldMessenger] never
/// race or stack on top of each other.
///
/// Duration defaults:
///   - Error   → 4 s  (needs more reading time)
///   - Success → 2 s
///   - Info    → 3 s  (neutral, slightly more than success)
void _showAppSnackBar(
    BuildContext context,
    String message, {
      bool isError = false,
      bool isSuccess = false,
      Duration? duration, // null → auto-pick based on type
    }) {
  // Runtime guard — fires in both debug AND release builds.
  if (isError && isSuccess) {
    throw ArgumentError(
      '_showAppSnackBar: isError and isSuccess cannot both be true.',
    );
  }

  final Color bgColor = isError
      ? AppColors.danger
      : isSuccess
      ? AppColors.success
      : AppColors.primaryBlue;

  final IconData iconData = isError
      ? Icons.error_outline_rounded
      : isSuccess
      ? Icons.check_circle_outline_rounded
      : Icons.info_outline_rounded;

  // FIX #3 — auto-pick a sensible duration per message type so info
  // messages are not cut off at the same 2 s as success messages.
  final Duration effectiveDuration = duration ??
      (isError
          ? const Duration(seconds: 4)
          : isSuccess
          ? const Duration(seconds: 2)
          : const Duration(seconds: 3)); // info/warning

  // FIX #1 — always clear before showing so parent + child widgets that
  // share the same ScaffoldMessenger never stack or race.
  ScaffoldMessenger.of(context).clearSnackBars();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Icon(iconData, color: Colors.white, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: Colors.white,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
      backgroundColor: bgColor,
      behavior: SnackBarBehavior.floating,
      shape:
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      margin: const EdgeInsets.all(16),
      duration: effectiveDuration,
      elevation: 4,
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PredictionSettingsScreen
// ─────────────────────────────────────────────────────────────────────────────

class PredictionSettingsScreen extends StatefulWidget {
  final String facultyId;
  final String role;

  const PredictionSettingsScreen({
    super.key,
    required this.facultyId,
    required this.role,
  });

  @override
  State<PredictionSettingsScreen> createState() =>
      _PredictionSettingsScreenState();
}

class _PredictionSettingsScreenState extends State<PredictionSettingsScreen>
    with SingleTickerProviderStateMixin {
  final _settingsRepo = PredictionSettingsRepository();
  final ScrollController _scrollController = ScrollController();

  bool _loading = true;
  PredictionModeConfig? _configWithLab;
  PredictionModeConfig? _configNoLab;

  late AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    if (kDebugMode) {
      debugPrint('\n━━━ [PredictionSettingsScreen] initState ━━━');
      debugPrint('   facultyId : "${widget.facultyId}"');
      debugPrint('   role      : "${widget.role}"');
    }
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _load({bool isRefresh = false}) async {
    if (kDebugMode) {
      debugPrint(
          '\n── [PredictionSettingsScreen._load] isRefresh=$isRefresh, facultyId="${widget.facultyId}"');
    }
    if (!isRefresh) setState(() => _loading = true);

    try {
      final withLabFuture =
          _settingsRepo.getWeightsWithLab(widget.facultyId);
      final noLabFuture =
          _settingsRepo.getWeightsNoLab(widget.facultyId);
      final results = await Future.wait<PredictionModeConfig>(
        [withLabFuture, noLabFuture],
      ).timeout(const Duration(seconds: 15));
      final withLab = results[0];
      final noLab = results[1];

      if (kDebugMode) {
        debugPrint(
            '✅ [PredictionSettingsScreen._load] withLab config : $withLab');
        debugPrint(
            '✅ [PredictionSettingsScreen._load] noLab config   : $noLab');
      }

      if (!mounted) return;
      setState(() {
        _configWithLab = withLab;
        _configNoLab = noLab;
        _loading = false;
      });
      if (isRefresh && mounted) {
        _showSnackBar('Settings refreshed.', isSuccess: true);
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint(
            '❌ [PredictionSettingsScreen._load] Exception: $e\n$st');
      }
      if (!mounted) return;
      setState(() {
        // Keep screen usable even when remote fetch times out/fails.
        _configWithLab ??= defaultWeightsWithLab;
        _configNoLab ??= defaultWeightsNoLab;
        _loading = false;
      });
      if (isRefresh && mounted) {
        _showSnackBar('Could not refresh. Try again.', isError: true);
      }
    }
  }

  /// Convenience wrapper — keeps call-sites short and enforces the
  /// duration auto-pick logic centralised inside [_showAppSnackBar].
  void _showSnackBar(
      String message, {
        bool isSuccess = false,
        bool isError = false,
      }) {
    _showAppSnackBar(
      context,
      message,
      isError: isError,
      isSuccess: isSuccess,
      // FIX #3 — no longer hard-codes duration here; let _showAppSnackBar
      // pick the right duration for each message type automatically.
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final isFaculty = widget.role == 'faculty';
    if (!isFaculty) {
      if (kDebugMode) {
        debugPrint(
            '⚠️  [PredictionSettingsScreen] role="${widget.role}" is not "faculty" — access restricted UI shown.');
      }
      return Scaffold(
        backgroundColor: colorScheme.surface,
        appBar: const CustomAppBar(
          title: 'Prediction weights',
          showBackButton: true,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: colorScheme.onSurface.withOpacity(0.06),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 56,
                    color: colorScheme.onSurface.withOpacity(0.5),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Access restricted',
                  style: GoogleFonts.inter(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Only faculty (doctors) can change prediction weights.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    height: 1.5,
                    color: colorScheme.onSurface.withOpacity(0.65),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: const CustomAppBar(
        title: 'Prediction weights',
        showBackButton: true,
      ),
      body: _loading
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 48,
              height: 48,
              child: CircularProgressIndicator(
                color: AppColors.primaryBlue,
                strokeWidth: 3,
                strokeCap: StrokeCap.round,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Loading settings...',
              style: GoogleFonts.inter(
                fontSize: 15,
                color: isDark
                    ? colorScheme.onSurface.withOpacity(0.7)
                    : AppColors.tertiaryGray,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Fetching your prediction weights',
              style: GoogleFonts.inter(
                fontSize: 13,
                color: colorScheme.onSurface.withOpacity(0.5),
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      )
          : RefreshIndicator(
        color: AppColors.primaryBlue,
        backgroundColor:
        colorScheme.surfaceContainerHighest.withOpacity(0.95),
        onRefresh: () => _load(isRefresh: true),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bottomPadding =
                MediaQuery.of(context).padding.bottom;
            final topPadding = MediaQuery.of(context).padding.top;
            return SingleChildScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics()),
              padding: EdgeInsets.fromLTRB(20,
                  16 + topPadding * 0.5, 20, 24 + bottomPadding + 32),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    minHeight:
                    constraints.maxHeight - 24 - bottomPadding),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KeyedSubtree(
                      key: const ValueKey('prediction_intro'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue
                              .withOpacity(isDark ? 0.12 : 0.06),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppColors.primaryBlue
                                .withOpacity(0.15),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded,
                                size: 16,
                                color: AppColors.primaryBlue
                                    .withOpacity(0.9)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Set the weight of each component (0–100%). '
                                    'The total must equal 100%. One template for '
                                    'theory-only courses, one for courses with lab.',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: isDark
                                      ? colorScheme.onSurface
                                      .withOpacity(0.85)
                                      : AppColors.tertiaryGray,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    KeyedSubtree(
                      key: const ValueKey('prediction_card_no_lab'),
                      child: _buildTemplateCard(
                        context,
                        colorScheme,
                        isDark,
                        title: 'No lab',
                        subtitle: 'Theory-only courses.',
                        icon: Icons.menu_book_rounded,
                        hasLab: false,
                        initialConfig:
                        _configNoLab ?? defaultWeightsNoLab,
                        onSave: (config) async {
                          if (kDebugMode) {
                            debugPrint(
                                '\n📝 [PredictionSettingsScreen] Saving NO-LAB weights for facultyId="${widget.facultyId}"');
                            debugPrint('   config: $config');
                          }
                          await _settingsRepo.saveWeightsNoLab(
                              widget.facultyId, config);
                          if (!mounted) return;
                          setState(() => _configNoLab = config);
                          _showSnackBar('Saved.', isSuccess: true);
                        },
                        // FIX #2 — success snackbar is now shown only
                        // AFTER the backend save succeeds, not before.
                        onReset: () async {
                          if (kDebugMode) {
                            debugPrint(
                                '\n🔄 [PredictionSettingsScreen] Resetting NO-LAB weights to default for facultyId="${widget.facultyId}"');
                          }
                          if (!mounted) return;
                          setState(
                                  () => _configNoLab = defaultWeightsNoLab);
                          try {
                            await _settingsRepo.saveWeightsNoLab(
                                widget.facultyId, defaultWeightsNoLab);
                            if (kDebugMode) {
                              debugPrint(
                                  '✅ [PredictionSettingsScreen] Reset NO-LAB saved to backend.');
                            }
                            // Only show green after confirmed save.
                            if (mounted) {
                              _showSnackBar('Reset to default.',
                                  isSuccess: true);
                            }
                          } catch (e) {
                            if (kDebugMode) {
                              debugPrint(
                                  '❌ [PredictionSettingsScreen] Failed to save reset (no-lab): $e');
                            }
                            if (mounted) {
                              _showSnackBar('Could not save reset.',
                                  isError: true);
                            }
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    KeyedSubtree(
                      key:
                      const ValueKey('prediction_card_with_lab'),
                      child: _buildTemplateCard(
                        context,
                        colorScheme,
                        isDark,
                        title: 'With lab',
                        subtitle: 'Courses that include lab.',
                        icon: Icons.science_rounded,
                        hasLab: true,
                        initialConfig:
                        _configWithLab ?? defaultWeightsWithLab,
                        onSave: (config) async {
                          if (kDebugMode) {
                            debugPrint(
                                '\n📝 [PredictionSettingsScreen] Saving WITH-LAB weights for facultyId="${widget.facultyId}"');
                            debugPrint('   config: $config');
                          }
                          await _settingsRepo.saveWeightsWithLab(
                              widget.facultyId, config);
                          if (!mounted) return;
                          setState(() => _configWithLab = config);
                          _showSnackBar('Saved.', isSuccess: true);
                        },
                        // FIX #2 — same fix applied to the with-lab
                        // reset: success only shown after save confirms.
                        onReset: () async {
                          if (kDebugMode) {
                            debugPrint(
                                '\n🔄 [PredictionSettingsScreen] Resetting WITH-LAB weights to default for facultyId="${widget.facultyId}"');
                          }
                          if (!mounted) return;
                          setState(() =>
                          _configWithLab = defaultWeightsWithLab);
                          try {
                            await _settingsRepo.saveWeightsWithLab(
                                widget.facultyId,
                                defaultWeightsWithLab);
                            if (kDebugMode) {
                              debugPrint(
                                  '✅ [PredictionSettingsScreen] Reset WITH-LAB saved to backend.');
                            }
                            // Only show green after confirmed save.
                            if (mounted) {
                              _showSnackBar('Reset to default.',
                                  isSuccess: true);
                            }
                          } catch (e) {
                            if (kDebugMode) {
                              debugPrint(
                                  '❌ [PredictionSettingsScreen] Failed to save reset (with-lab): $e');
                            }
                            if (mounted) {
                              _showSnackBar('Could not save reset.',
                                  isError: true);
                            }
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTemplateCard(
      BuildContext context,
      ColorScheme colorScheme,
      bool isDark, {
        required String title,
        required String subtitle,
        required IconData icon,
        required bool hasLab,
        required PredictionModeConfig initialConfig,
        required void Function(PredictionModeConfig config) onSave,
        required VoidCallback onReset,
      }) {
    final accent =
    hasLab ? AppColors.accentGreen : AppColors.primaryBlue;
    return Container(
      key: ValueKey(hasLab ? 'template_with_lab' : 'template_no_lab'),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHigh
            : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? accent.withOpacity(0.28)
              : accent.withOpacity(0.18),
          width: 1.2,
        ),
        boxShadow: isDark
            ? [
          BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 16,
              offset: const Offset(0, 4)),
          BoxShadow(
              color: accent.withOpacity(0.08),
              blurRadius: 16,
              offset: const Offset(0, 4)),
        ]
            : [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 24,
              offset: const Offset(0, 8)),
          BoxShadow(
              color: accent.withOpacity(0.05),
              blurRadius: 14,
              offset: const Offset(0, 2)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              decoration: BoxDecoration(
                  color: accent.withOpacity(isDark ? 0.08 : 0.04)),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: accent
                          .withOpacity(isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: accent.withOpacity(0.3), width: 1),
                      boxShadow: [
                        BoxShadow(
                            color: accent.withOpacity(0.15),
                            blurRadius: 8,
                            offset: const Offset(0, 2))
                      ],
                    ),
                    child: Icon(icon, color: accent, size: 24),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title,
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.w700,
                                fontSize: 17,
                                letterSpacing: -0.3,
                                color: colorScheme.onSurface)),
                        const SizedBox(height: 3),
                        Text(subtitle,
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                height: 1.35,
                                color: colorScheme.onSurface
                                    .withOpacity(0.65),
                                letterSpacing: 0.05)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(
                height: 1,
                thickness: 1,
                color: isDark
                    ? Colors.white.withOpacity(0.06)
                    : Colors.black.withOpacity(0.06)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: _CourseWeightsForm(
                key: ObjectKey(hasLab),
                initialConfig: initialConfig,
                standardConfig:
                hasLab ? defaultWeightsWithLab : defaultWeightsNoLab,
                hasLab: hasLab,
                isDark: isDark,
                onSave: onSave,
                onReset: onReset,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CourseWeightsForm
// ─────────────────────────────────────────────────────────────────────────────

/// Form for the doctor to enter prediction weights per course type.
///
/// For WITH-LAB courses:
///   - "Section attendance + Practical" → [practicalWeight]; [sectionAttendanceWeight]=0.
/// For NO-LAB courses:
///   - "Section attendance" → [sectionAttendanceWeight]; [practicalWeight]=0.
class _CourseWeightsForm extends StatefulWidget {
  final PredictionModeConfig initialConfig;
  final PredictionModeConfig standardConfig;
  final bool hasLab;
  final bool isDark;
  final void Function(PredictionModeConfig config) onSave;
  final VoidCallback onReset;

  const _CourseWeightsForm({
    super.key,
    required this.initialConfig,
    required this.standardConfig,
    required this.hasLab,
    required this.isDark,
    required this.onSave,
    required this.onReset,
  });

  @override
  State<_CourseWeightsForm> createState() => _CourseWeightsFormState();
}

class _CourseWeightsFormState extends State<_CourseWeightsForm> {
  late TextEditingController _att;
  late TextEditingController _section;
  late TextEditingController _practicalOrSectionPractical;
  late TextEditingController _asg;
  late TextEditingController _qz;
  late TextEditingController _mid;

  static final _numericFormatter = <TextInputFormatter>[
    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
  ];

  @override
  void initState() {
    super.initState();
    if (kDebugMode) {
      debugPrint(
          '── [_CourseWeightsForm] initState hasLab=${widget.hasLab}, initialConfig=${widget.initialConfig}');
    }
    _att = TextEditingController(
        text: _format(widget.initialConfig.attendanceWeight));
    _section = TextEditingController(
        text: _format(widget.initialConfig.sectionAttendanceWeight));
    _practicalOrSectionPractical = TextEditingController(
        text: _format(widget.initialConfig.practicalWeight));
    _asg = TextEditingController(
        text: _format(widget.initialConfig.assignmentsWeight));
    _qz = TextEditingController(
        text: _format(widget.initialConfig.quizzesWeight));
    _mid = TextEditingController(
        text: _format(widget.initialConfig.midtermWeight));
  }

  void _applyConfig(PredictionModeConfig c) {
    _att.text = _format(c.attendanceWeight);
    _section.text = _format(c.sectionAttendanceWeight);
    _practicalOrSectionPractical.text = _format(c.practicalWeight);
    _asg.text = _format(c.assignmentsWeight);
    _qz.text = _format(c.quizzesWeight);
    _mid.text = _format(c.midtermWeight);
    if (kDebugMode) {
      debugPrint(
          '── [_CourseWeightsForm._applyConfig] Applied config: $c');
    }
  }

  bool _configEquals(PredictionModeConfig a, PredictionModeConfig b) =>
      a.attendanceWeight == b.attendanceWeight &&
          a.sectionAttendanceWeight == b.sectionAttendanceWeight &&
          a.assignmentsWeight == b.assignmentsWeight &&
          a.quizzesWeight == b.quizzesWeight &&
          a.practicalWeight == b.practicalWeight &&
          a.midtermWeight == b.midtermWeight;

  @override
  void didUpdateWidget(covariant _CourseWeightsForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_configEquals(oldWidget.initialConfig, widget.initialConfig)) {
      if (kDebugMode) {
        debugPrint(
            '── [_CourseWeightsForm.didUpdateWidget] Config changed — updating controllers.');
        debugPrint('   old: ${oldWidget.initialConfig}');
        debugPrint('   new: ${widget.initialConfig}');
      }
      _applyConfig(widget.initialConfig);
    }
  }

  String _format(double v) =>
      v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);

  Future<void> _resetToStandard() async {
    if (kDebugMode) {
      debugPrint(
          '🔄 [_CourseWeightsForm._resetToStandard] hasLab=${widget.hasLab}');
      debugPrint(
          '   Resetting to standardConfig: ${widget.standardConfig}');
    }
    setState(() => _applyConfig(widget.standardConfig));
    widget.onReset();
  }

  @override
  void dispose() {
    _att.dispose();
    _section.dispose();
    _practicalOrSectionPractical.dispose();
    _asg.dispose();
    _qz.dispose();
    _mid.dispose();
    super.dispose();
  }

  double _parse(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.')) ?? -1;

  double get _total {
    final att = _parse(_att);
    final asg = _parse(_asg);
    final qz = _parse(_qz);
    final mid = _parse(_mid);
    if (widget.hasLab) {
      return att +
          _parse(_practicalOrSectionPractical) +
          asg +
          qz +
          mid;
    } else {
      return att + _parse(_section) + asg + qz + mid;
    }
  }

  String? _fieldError(double value, String label) {
    if (value < 0) return 'Enter a number between 0 and 100';
    if (value > 100) return 'Value must be between 0 and 100%';
    return null;
  }

  void _save() {
    final attVal = _parse(_att);
    final asgVal = _parse(_asg);
    final qzVal = _parse(_qz);
    final midVal = _parse(_mid);

    final double sectionVal;
    final double practicalVal;

    if (widget.hasLab) {
      practicalVal = _parse(_practicalOrSectionPractical);
      sectionVal = 0.0;
    } else {
      sectionVal = _parse(_section);
      practicalVal = 0.0;
    }

    final sum =
        attVal + sectionVal + practicalVal + asgVal + qzVal + midVal;

    if (kDebugMode) {
      debugPrint(
          '\n── [_CourseWeightsForm._save] hasLab=${widget.hasLab} ──');
      debugPrint('   attendance              : $attVal');
      debugPrint(
          '   sectionAttendance       : $sectionVal  (hasLab=${widget.hasLab} → ${widget.hasLab ? "forced 0" : "from field"})');
      debugPrint(
          '   practical               : $practicalVal  (hasLab=${widget.hasLab} → ${widget.hasLab ? "from field" : "forced 0"})');
      debugPrint('   assignments             : $asgVal');
      debugPrint('   quizzes                 : $qzVal');
      debugPrint('   midterm                 : $midVal');
      debugPrint(
          '   sum                     : $sum  (valid range: 99.5–100.5)');
    }

    // Per-field validation.
    final attErr =
    _fieldError(attVal, 'Lecture attendance');
    final sectionErr = widget.hasLab
        ? null
        : _fieldError(sectionVal, 'Section attendance');
    final pracErr = widget.hasLab
        ? _fieldError(
        practicalVal, 'Section attendance + Practical')
        : null;
    final asgErr = _fieldError(asgVal, 'Assignments');
    final qzErr = _fieldError(qzVal, 'Quizzes');
    final midErr = _fieldError(midVal, 'Midterm');

    final hasFieldErrors = attErr != null ||
        sectionErr != null ||
        pracErr != null ||
        asgErr != null ||
        qzErr != null ||
        midErr != null;

    if (hasFieldErrors) {
      final which = <String>[];
      if (attErr != null) which.add('Lecture attendance');
      if (sectionErr != null) which.add('Section attendance');
      if (pracErr != null) {
        which.add('Section attendance + Practical');
      }
      if (asgErr != null) which.add('Assignments');
      if (qzErr != null) which.add('Quizzes');
      if (midErr != null) which.add('Midterm');
      if (kDebugMode) {
        debugPrint(
            '❌ [_CourseWeightsForm._save] Field validation FAILED: ${which.join(", ")}');
        debugPrint(
            '   att=$attVal, section=$sectionVal, prac=$practicalVal, asg=$asgVal, qz=$qzVal, mid=$midVal');
      }
      _showErrorSnackBar(
          'Invalid weights: ${which.join(", ")}. Each value must be between 0 and 100.');
      return;
    }

    if (sum < 99.5 || sum > 100.5) {
      if (sum < 99.5) {
        final diff = (100 - sum).toStringAsFixed(1);
        if (kDebugMode) {
          debugPrint(
              '❌ [_CourseWeightsForm._save] Sum=$sum < 100. Need to add $diff% more.');
        }
        _showErrorSnackBar(
            'Weights must total 100%. Add $diff% more to reach 100%.');
      } else {
        final diff = (sum - 100).toStringAsFixed(1);
        if (kDebugMode) {
          debugPrint(
              '❌ [_CourseWeightsForm._save] Sum=$sum > 100. Need to remove $diff%.');
        }
        _showErrorSnackBar(
            'Weights must total 100%. Remove $diff% to reach 100%.');
      }
      return;
    }

    final config = PredictionModeConfig(
      mode: PredictionMode.mode3Custom,
      attendanceWeight: attVal,
      sectionAttendanceWeight: sectionVal,
      assignmentsWeight: asgVal,
      quizzesWeight: qzVal,
      practicalWeight: practicalVal,
      midtermWeight: midVal,
      finalMax: widget.initialConfig.finalMax,
    );

    if (kDebugMode) {
      debugPrint(
          '✅ [_CourseWeightsForm._save] Validation passed. Calling onSave with: $config');
    }

    widget.onSave(config);
  }

  // FIX #1 — _showErrorSnackBar now delegates entirely to _showAppSnackBar
  // which calls clearSnackBars() internally, so parent + child always
  // replace each other rather than stacking. No duplicate clearSnackBars
  // calls needed here.
  void _showErrorSnackBar(String message) {
    if (kDebugMode) {
      debugPrint(
          '🔴 [_CourseWeightsForm] Error snackbar: "$message"');
    }
    _showAppSnackBar(context, message, isError: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final total = _total;
    final isValid = total >= 99.5 && total <= 100.5;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.percent_rounded,
                size: 18,
                color: AppColors.primaryBlue.withOpacity(0.8)),
            const SizedBox(width: 8),
            Text('Weights',
                style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    color: widget.isDark
                        ? colorScheme.onSurface
                        : AppColors.tertiaryBlack)),
          ],
        ),
        const SizedBox(height: 4),
        Text('Each value 0–100. Total must equal 100%.',
            style: GoogleFonts.inter(
                fontSize: 12,
                color: colorScheme.onSurface.withOpacity(0.55),
                fontWeight: FontWeight.w400)),
        const SizedBox(height: 14),

        // Lecture attendance (always shown).
        KeyedSubtree(
          key: ValueKey(
              '${widget.hasLab ? "wl" : "nl"}_lecture_att'),
          child: _weightRow(context,
              fieldKey:
              '${widget.hasLab ? "wl" : "nl"}_Lecture attendance',
              icon: Icons.event_available_rounded,
              label: 'Lecture attendance',
              controller: _att,
              errorText:
              _fieldError(_parse(_att), 'Lecture attendance'),
              inputFormatters: _numericFormatter),
        ),

        // Section attendance — no-lab only.
        if (!widget.hasLab) ...[
          const SizedBox(height: 10),
          KeyedSubtree(
            key: const ValueKey('nl_section_att'),
            child: _weightRow(context,
                fieldKey: 'nl_Section attendance',
                icon: Icons.groups_rounded,
                label: 'Section attendance',
                controller: _section,
                errorText: _fieldError(
                    _parse(_section), 'Section attendance'),
                inputFormatters: _numericFormatter),
          ),
        ],

        // Section + Practical combined — with-lab only.
        if (widget.hasLab) ...[
          const SizedBox(height: 6),
          KeyedSubtree(
            key: const ValueKey('wl_section_practical'),
            child: _weightRow(context,
                fieldKey: 'wl_Section attendance + Practical',
                icon: Icons.groups_rounded,
                label: 'Section attendance + Practical',
                controller: _practicalOrSectionPractical,
                errorText: _fieldError(
                    _parse(_practicalOrSectionPractical),
                    'Section attendance + Practical'),
                inputFormatters: _numericFormatter),
          ),
        ],

        const SizedBox(height: 10),
        KeyedSubtree(
          key: ValueKey(
              '${widget.hasLab ? "wl" : "nl"}_Assignments'),
          child: _weightRow(context,
              fieldKey:
              '${widget.hasLab ? "wl" : "nl"}_Assignments',
              icon: Icons.assignment_rounded,
              label: 'Assignments',
              controller: _asg,
              errorText:
              _fieldError(_parse(_asg), 'Assignments'),
              inputFormatters: _numericFormatter),
        ),
        const SizedBox(height: 6),
        KeyedSubtree(
          key:
          ValueKey('${widget.hasLab ? "wl" : "nl"}_Quizzes'),
          child: _weightRow(context,
              fieldKey:
              '${widget.hasLab ? "wl" : "nl"}_Quizzes',
              icon: Icons.quiz_rounded,
              label: 'Quizzes',
              controller: _qz,
              errorText: _fieldError(_parse(_qz), 'Quizzes'),
              inputFormatters: _numericFormatter),
        ),
        const SizedBox(height: 6),
        KeyedSubtree(
          key:
          ValueKey('${widget.hasLab ? "wl" : "nl"}_Midterm'),
          child: _weightRow(context,
              fieldKey:
              '${widget.hasLab ? "wl" : "nl"}_Midterm exam',
              icon: Icons.assignment_turned_in_rounded,
              label: 'Midterm exam',
              controller: _mid,
              errorText: _fieldError(_parse(_mid), 'Midterm'),
              inputFormatters: _numericFormatter),
        ),
        const SizedBox(height: 14),

        // Running total indicator.
        KeyedSubtree(
          key: ValueKey(
              '${widget.hasLab ? "wl" : "nl"}_total_bar'),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(
                horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: isValid
                  ? AppColors.success
                  .withOpacity(widget.isDark ? 0.2 : 0.14)
                  : (total > 100.5
                  ? AppColors.danger.withOpacity(
                  widget.isDark ? 0.2 : 0.12)
                  : (total >= 0 && total < 99.5
                  ? AppColors.warning.withOpacity(
                  widget.isDark ? 0.18 : 0.12)
                  : (total < 0
                  ? AppColors.danger.withOpacity(
                  widget.isDark ? 0.18 : 0.1)
                  : colorScheme
                  .surfaceContainerHighest))),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isValid
                    ? AppColors.success.withOpacity(0.65)
                    : (total > 100.5
                    ? AppColors.danger.withOpacity(0.6)
                    : (total >= 0 && total < 99.5
                    ? AppColors.warning
                    .withOpacity(0.6)
                    : (total < 0
                    ? AppColors.danger
                    .withOpacity(0.55)
                    : Colors.transparent))),
                width: 1.5,
              ),
              boxShadow: isValid
                  ? [
                BoxShadow(
                    color:
                    AppColors.success.withOpacity(0.15),
                    blurRadius: 8,
                    offset: const Offset(0, 2))
              ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment:
                  MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total',
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: widget.isDark
                                ? colorScheme.onSurface
                                : AppColors.tertiaryBlack)),
                    Row(
                      children: [
                        if (isValid)
                          Icon(Icons.check_circle_rounded,
                              size: 20,
                              color: AppColors.success),
                        if (!isValid &&
                            total >= 0 &&
                            total < 99.5)
                          Icon(Icons.warning_amber_rounded,
                              size: 20,
                              color: AppColors.warning),
                        if (!isValid && total > 100.5 ||
                            (!isValid && total < 0))
                          Icon(Icons.error_outline_rounded,
                              size: 20,
                              color: AppColors.danger),
                        const SizedBox(width: 8),
                        Text(
                          '${total.toStringAsFixed(1)}%',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: isValid
                                  ? AppColors.success
                                  : (total > 100.5
                                  ? AppColors.danger
                                  : (total >= 0 &&
                                  total < 99.5
                                  ? AppColors.warning
                                  : (total < 0
                                  ? AppColors.danger
                                  : colorScheme
                                  .onSurface)))),
                        ),
                      ],
                    ),
                  ],
                ),
                if (isValid) ...[
                  const SizedBox(height: 6),
                  Text(
                      'Weights total 100%. Ready to save.',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          color:
                          AppColors.success.withOpacity(0.95),
                          fontWeight: FontWeight.w600)),
                ],
                if (!isValid &&
                    total >= 0 &&
                    total < 99.5) ...[
                  const SizedBox(height: 6),
                  Text(
                      'Weights must total 100%. Add ${(100 - total).toStringAsFixed(1)}% more.',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          color: AppColors.warning,
                          fontWeight: FontWeight.w500)),
                ],
                if (!isValid && total > 100.5) ...[
                  const SizedBox(height: 6),
                  Text(
                      'Weights must total 100%. Remove ${(total - 100).toStringAsFixed(1)}%.',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          color: AppColors.danger,
                          fontWeight: FontWeight.w500)),
                ],
                if (!isValid && total < 0) ...[
                  const SizedBox(height: 6),
                  Text(
                      'Enter numbers between 0 and 100 for each weight.',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          color: AppColors.danger,
                          fontWeight: FontWeight.w500)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Action buttons.
        KeyedSubtree(
          key: ValueKey(
              '${widget.hasLab ? "wl" : "nl"}_buttons'),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _resetToStandard,
                  icon: Icon(Icons.restore_rounded,
                      size: 20,
                      color: AppColors.primaryBlue),
                  label: Text('Reset',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 14)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryBlue,
                    side: const BorderSide(
                        color: AppColors.primaryBlue, width: 1.5),
                    padding:
                    const EdgeInsets.symmetric(vertical: 14),
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check_rounded,
                      size: 20, color: Colors.white),
                  label: Text('Save',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: Colors.white)),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    padding:
                    const EdgeInsets.symmetric(vertical: 14),
                    minimumSize: const Size(0, 48),
                    elevation: 1,
                    shadowColor: AppColors.primaryBlue
                        .withOpacity(0.35),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _weightRow(
      BuildContext context, {
        required String fieldKey,
        required IconData icon,
        required String label,
        required TextEditingController controller,
        String? errorText,
        List<TextInputFormatter>? inputFormatters,
      }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasError = errorText != null && errorText.isNotEmpty;
    final accentColor =
    hasError ? AppColors.danger : AppColors.primaryBlue;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: hasError
                  ? AppColors.danger.withOpacity(0.14)
                  : AppColors.primaryBlue
                  .withOpacity(isDark ? 0.18 : 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: hasError
                    ? AppColors.danger.withOpacity(0.5)
                    : accentColor
                    .withOpacity(isDark ? 0.35 : 0.25),
                width: 1,
              ),
            ),
            child: Icon(icon,
                size: 20,
                color: hasError
                    ? AppColors.danger
                    : AppColors.primaryBlue),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: theme.colorScheme.onSurface)),
              if (hasError) ...[
                const SizedBox(height: 4),
                Text(errorText,
                    style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppColors.danger,
                        fontWeight: FontWeight.w500),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ],
            ],
          ),
        ),
        Container(
          width: 80,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            boxShadow: isDark
                ? [
              BoxShadow(
                  color: Colors.black.withOpacity(0.25),
                  blurRadius: 8,
                  offset: const Offset(0, 2))
            ]
                : [
              BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 6,
                  offset: const Offset(0, 2))
            ],
          ),
          child: TextField(
            key: ValueKey('tf_$fieldKey'),
            controller: controller,
            onChanged: (_) => setState(() {}),
            inputFormatters: inputFormatters,
            keyboardType: const TextInputType.numberWithOptions(
                decimal: true),
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: hasError
                    ? AppColors.danger
                    : (isDark
                    ? theme.colorScheme.onSurface
                    : AppColors.tertiaryBlack)),
            decoration: InputDecoration(
              suffixText: '%',
              suffixStyle: GoogleFonts.inter(
                  color: hasError
                      ? AppColors.danger
                      : theme.colorScheme.onSurface
                      .withOpacity(isDark ? 0.7 : 0.6),
                  fontSize: 13,
                  fontWeight: FontWeight.w600),
              errorText: null,
              filled: true,
              fillColor: hasError
                  ? AppColors.danger
                  .withOpacity(isDark ? 0.14 : 0.08)
                  : (isDark
                  ? theme.colorScheme.surfaceContainerHigh
                  : const Color(0xFFF3F4F6)),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                    color: hasError
                        ? AppColors.danger.withOpacity(0.6)
                        : (isDark
                        ? theme.colorScheme.outline
                        .withOpacity(0.25)
                        : const Color(0xFFE5E7EB)),
                    width: 1.2),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                    color: hasError
                        ? AppColors.danger
                        : AppColors.primaryBlue,
                    width: 2),
              ),
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 14),
              isDense: false,
            ),
          ),
        ),
      ],
    );
  }
}