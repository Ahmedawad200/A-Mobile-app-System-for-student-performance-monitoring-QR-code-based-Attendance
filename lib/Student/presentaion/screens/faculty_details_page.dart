import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/entities/CourseSearchgEntity.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/widgets/animated_gradient_background.dart';

class FacultyDetailsPage extends StatelessWidget {
  final FacultyEntitySearch faculty;

  const FacultyDetailsPage({super.key, required this.faculty});

  static const String _bucketName = 'app-media';
  static const String _profileImagesFolder = 'profile-images';
  static final Map<String, Future<String?>> _imageFutures = {};

  Future<String?> _getFacultyProfileImageUrl(String facultyId) {
    return _imageFutures.putIfAbsent(facultyId, () async {
      try {
        final supabase = Supabase.instance.client;
        const exts = ['jpg', 'jpeg', 'png', 'webp'];
        for (final ext in exts) {
          final path = '$_profileImagesFolder/$facultyId.$ext';
          try {
            return await supabase.storage.from(_bucketName).createSignedUrl(path, 3600);
          } catch (_) {
            // Try next extension.
          }
        }
        return null;
      } catch (e) {
        if (kDebugMode) debugPrint('Faculty profile image load failed: $e');
        return null;
      }
    });
  }

  // ─── Initials Helper ──────────────────────────────────────────────

  String _getInitials(String fullName) {
    final parts = fullName.trim().split(' ');
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  // ─── Copy to Clipboard ───────────────────────────────────────────

  void _copyToClipboard(BuildContext context, String text, String label) {
    Clipboard.setData(ClipboardData(text: text)).then((_) {
      if (!context.mounted) return;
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
    });
  }

  // ─── Launch Email ─────────────────────────────────────────────────

  Future<void> _launchEmail(BuildContext context) async {
    final String name = faculty.fullName;
    final String email = faculty.email;

    final String subject =
    Uri.encodeComponent('Inquiry - $name (Faculty Member)');
    final String body = Uri.encodeComponent(
      'Dear Prof. $name,\n\n'
          'I hope this message finds you well.\n\n'
          '\nBest regards,\n[Your Name]',
    );

    final Uri emailUri =
    Uri.parse('mailto:$email?subject=$subject&body=$body');

    try {
      final bool launched = await launchUrl(
        emailUri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched) {
        final bool fallbackLaunched = await launchUrl(emailUri);
        if (!fallbackLaunched) {
          if (!context.mounted) return;
          _showEmailFallbackDialog(context);
        }
      }
    } catch (e) {
      if (!context.mounted) return;
      _showEmailFallbackDialog(context);
    }
  }

  // ─── Email Fallback Dialog ────────────────────────────────────────

  void _showEmailFallbackDialog(BuildContext context) {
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
                faculty.email,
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
              _copyToClipboard(context, faculty.email, 'Email');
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

  // ═══════════════════════════════════════════════════════════════════
  // ── BUILD ─────────────────────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: (isDark ? Colors.white : Colors.black).withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.arrow_back_ios_new_rounded,
                color: colorScheme.onSurface, size: 18),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Faculty Details',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
      ),
      body: isDark
          ? Container(
        decoration:
        const BoxDecoration(gradient: AppColors.darkBgGradient),
        child: _buildBody(context, theme, isDark),
      )
          : AnimatedGradientBackground(
        child: _buildBody(context, theme, isDark),
      ),
    );
  }

  // ─── Body ─────────────────────────────────────────────────────────

  Widget _buildBody(BuildContext context, ThemeData theme, bool isDark) {
    final colorScheme = theme.colorScheme;

    return SafeArea(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        child: Column(
          children: [
            // ── 1. Profile Header Card ──
            _buildAnimatedChild(
              index: 0,
              child: _buildProfileCard(context, theme, isDark),
            ),

            const SizedBox(height: 24),

            // ── 2. Quick Actions ──
            _buildAnimatedChild(
              index: 1,
              child: _buildQuickActionsSection(context, colorScheme, isDark),
            ),

            const SizedBox(height: 24),

            // ── 3. Information Section ──
            _buildAnimatedChild(
              index: 2,
              child: _buildInformationSection(context, theme, isDark),
            ),

            const SizedBox(height: 24),

            // ── 4. About Section ──
            _buildAnimatedChild(
              index: 3,
              child: _buildAboutSection(context, theme, isDark),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Animated Child ───────────────────────────────────────────────

  Widget _buildAnimatedChild({required int index, required Widget child}) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 500 + (index * 150)),
      curve: Curves.easeOutCubic,
      builder: (context, value, c) => Transform.translate(
        offset: Offset(0, 24 * (1 - value)),
        child: Opacity(opacity: value, child: c),
      ),
      child: child,
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  // ── 1. PROFILE CARD ───────────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildProfileCard(
      BuildContext context, ThemeData theme, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(isDark ? 0.4 : 0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // ── Avatar ──
          FutureBuilder<String?>(
            future: _getFacultyProfileImageUrl(faculty.facultySnn),
            builder: (context, snap) {
              final url = snap.data;
              return Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withOpacity(0.3),
                    width: 3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 15,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: CircleAvatar(
                  radius: 52,
                  backgroundColor: Colors.white.withOpacity(0.15),
                  backgroundImage: url != null && url.isNotEmpty
                      ? NetworkImage(url)
                      : null,
                  child: (url == null || url.isEmpty)
                      ? Text(
                    _getInitials(faculty.fullName),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                      : null,
                ),
              );
            },
          ),

          const SizedBox(height: 18),

          // ── Name ──
          Text(
            faculty.fullName,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.3,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),

          const SizedBox(height: 10),

          // ── Email ──
          Container(
            padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.email_rounded,
                    color: Colors.white70, size: 14),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    faculty.email,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ── Badges ──
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _buildProfileBadge(
                icon: Icons.school_rounded,
                label: 'Faculty Member',
              ),
              if (faculty.depCode != null &&
                  faculty.depCode!.isNotEmpty)
                _buildProfileBadge(
                  icon: Icons.business_rounded,
                  label: faculty.depCode!,
                  opacity: 0.12,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProfileBadge({
    required IconData icon,
    required String label,
    double opacity = 0.2,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(opacity),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withOpacity(0.15),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 14),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  // ── 2. QUICK ACTIONS ──────────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildQuickActionsSection(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          icon: Icons.flash_on_rounded,
          title: 'Quick Actions',
          isDark: isDark,
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            // Send Email
            Expanded(
              child: _buildActionButton(
                context: context,
                icon: Icons.email_rounded,
                label: 'Send Email',
                color: AppColors.primaryBlue,
                isDark: isDark,
                onTap: () => _launchEmail(context),
              ),
            ),
            const SizedBox(width: 10),

            // Copy Faculty ID
            Expanded(
              child: _buildActionButton(
                context: context,
                icon: Icons.copy_rounded,
                label: 'Copy ID',
                color: AppColors.accentPurple,
                isDark: isDark,
                onTap: () => _copyToClipboard(
                    context, faculty.facultySnn, 'Faculty ID'),
              ),
            ),
            const SizedBox(width: 10),

            // Copy Email
            Expanded(
              child: _buildActionButton(
                context: context,
                icon: Icons.alternate_email_rounded,
                label: 'Copy Email',
                color: Colors.teal,
                isDark: isDark,
                onTap: () =>
                    _copyToClipboard(context, faculty.email, 'Email'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required BuildContext context,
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
        borderRadius: BorderRadius.circular(18),
        splashColor: color.withOpacity(0.2),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            color: isDark
                ? AppColors.bgSurfaceElevated
                : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withOpacity(0.15)),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(isDark ? 0.08 : 0.06),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: color.withOpacity(isDark ? 0.18 : 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 10),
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
  // ── 3. INFORMATION SECTION ────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildInformationSection(
      BuildContext context, ThemeData theme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          icon: Icons.info_rounded,
          title: 'Information',
          isDark: isDark,
        ),
        const SizedBox(height: 14),

        // Row 1: Faculty ID + Department
        Row(
          children: [
            Expanded(
              child: _buildInfoGridCard(
                context: context,
                icon: Icons.badge_rounded,
                label: 'Faculty ID',
                value: faculty.facultySnn,
                color: AppColors.primaryBlue,
                isDark: isDark,
                onLongPress: () => _copyToClipboard(
                    context, faculty.facultySnn, 'Faculty ID'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildInfoGridCard(
                context: context,
                icon: Icons.business_rounded,
                label: 'Department',
                value: faculty.depCode ?? 'N/A',
                color: AppColors.accentPurple,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Row 2: Full-width Email
        _buildInfoGridCard(
          context: context,
          icon: Icons.email_rounded,
          label: 'Email Address',
          value: faculty.email,
          color: Colors.teal,
          isDark: isDark,
          fullWidth: true,
          onLongPress: () =>
              _copyToClipboard(context, faculty.email, 'Email'),
        ),
      ],
    );
  }

  Widget _buildInfoGridCard({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required bool isDark,
    bool fullWidth = false,
    VoidCallback? onLongPress,
  }) {
    return GestureDetector(
      onLongPress: onLongPress,
      child: Container(
        width: fullWidth ? double.infinity : null,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppColors.bgSurfaceElevated : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark
                ? AppColors.borderDarkBlue
                : color.withOpacity(0.12),
          ),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withOpacity(0.25)
                  : color.withOpacity(0.06),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withOpacity(isDark ? 0.18 : 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                const SizedBox(width: 8),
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
                      color: color.withOpacity(0.35),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? AppColors.textPrimaryDark
                    : AppColors.tertiaryBlack,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  // ── 4. ABOUT SECTION ──────────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildAboutSection(
      BuildContext context, ThemeData theme, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.bgSurfaceElevated : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? AppColors.borderDarkBlue
              : AppColors.primaryBlue.withOpacity(0.1),
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.2)
                : AppColors.primaryBlue.withOpacity(0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue
                      .withOpacity(isDark ? 0.18 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.lightbulb_rounded,
                  color: AppColors.primaryBlue,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Tip',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? AppColors.textPrimaryDark
                      : AppColors.tertiaryBlack,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'You can long-press on any information card to quickly copy its value to clipboard. '
                'Use the quick action buttons above to send an email or copy details.',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: isDark
                  ? AppColors.textMutedDark
                  : AppColors.textSecondary,
            ),
          ),

          const SizedBox(height: 16),

          // Contact CTA button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _launchEmail(context),
              icon: const Icon(Icons.email_outlined, size: 18),
              label: const Text('Contact Faculty Member'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryBlue,
                side: BorderSide(
                  color: AppColors.primaryBlue.withOpacity(0.4),
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  // ── SHARED SECTION HEADER ─────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required bool isDark,
  }) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 22,
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryBlue
                    .withOpacity(isDark ? 0.4 : 0.25),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: isDark
                ? AppColors.textPrimaryDark
                : AppColors.tertiaryBlack,
          ),
        ),
      ],
    );
  }
}