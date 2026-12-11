import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/teacher_style_snackbar.dart';

const String _kAppVersion = '1.0.0';
const String _kBuildNumber = '100';
const String _kSupportEmail = 'hosamdyabb@gmail.com';
const String _kAppName = 'ClassTrack';
const String _kAppTagline = 'Smart Education Solutions';


class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen>
    with SingleTickerProviderStateMixin {

  late AnimationController _controller;
  late Animation<double>   _fadeAnimation;

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery    = '';
  int?   _expandedIndex;


  final List<_FaqItem> _faqs = const [
    _FaqItem(
      q: 'How do I start a live attendance session?',
      a: 'From the Dashboard, tap on any of your scheduled courses. A dialog will appear where you can set the QR code validity duration. Tap "Generate QR" to start the session and display the QR code for students to scan.',
      icon: Icons.qr_code_2_rounded,
      color: AppColors.primaryBlue,
      category: 'Attendance',
    ),
    _FaqItem(
      q: 'Can I take attendance offline?',
      a: 'Yes. When you have no internet connection, the app shows "Offline". You can start and run sessions and generate QR codes. Your data is saved on this device and syncs automatically when you\'re back online.',
      icon: Icons.cloud_off_rounded,
      color: AppColors.secondaryOrange,
      category: 'Attendance',
    ),
    _FaqItem(
      q: 'How do I manually mark attendance?',
      a: 'Navigate to the "Attendance" tab. Select the course and session, then toggle each student\'s attendance status manually. Changes are saved directly to the system.',
      icon: Icons.how_to_reg_rounded,
      color: AppColors.accentGreen,
      category: 'Attendance',
    ),
    _FaqItem(
      q: 'How do I enter grades for students?',
      a: 'Go to the "Grades" tab. Select the course offering, then enter individual grade components — midterm, yearwork, lab score, and final exam — per student. The total grade and letter grade are computed automatically.',
      icon: Icons.grade_rounded,
      color: AppColors.accentPurple,
      category: 'Grades',
    ),
    _FaqItem(
      q: 'What does the Teacher Assistant role see?',
      a: 'TAs see only sections assigned to them. The dashboard shows "Today\'s Sections" instead of lectures, and they have access to attendance and grades for their assigned sections only.',
      icon: Icons.supervisor_account_rounded,
      color: AppColors.accentCyan,
      category: 'Roles',
    ),
    _FaqItem(
      q: 'How are lecture groups and sections linked?',
      a: 'Lecture groups are linked to section groups. Students enrolled in a lecture group are automatically associated with the corresponding section groups.',
      icon: Icons.account_tree_rounded,
      color: AppColors.secondaryBlue,
      category: 'Structure',
    ),
    _FaqItem(
      q: 'Why do I see "--" in the statistics cards?',
      a: 'The "--" placeholder appears while statistics are loading or if there\'s a connectivity issue. Pull down to refresh the dashboard to reload your data.',
      icon: Icons.bar_chart_rounded,
      color: AppColors.accentGreen,
      category: 'General',
    ),
    _FaqItem(
      q: 'How is the attendance score in the evaluation sheet calculated?',
      a: 'The attendance score is calculated based on the ratio of present sessions to total sessions for the student in that course offering.',
      icon: Icons.calculate_rounded,
      color: AppColors.secondaryOrange,
      category: 'Grades',
    ),
  ];

  List<_FaqItem> get _filtered {
    if (_searchQuery.isEmpty) return _faqs;
    final q = _searchQuery.toLowerCase();
    return _faqs
        .where((f) =>
            f.q.toLowerCase().contains(q) ||
            f.a.toLowerCase().contains(q) ||
            f.category.toLowerCase().contains(q))
        .toList();
  }

  Map<String, List<_FaqItem>> get _groupedByCategory {
    final map = <String, List<_FaqItem>>{};
    for (final f in _filtered) {
      map.putIfAbsent(f.category, () => []).add(f);
    }
    return map;
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        duration: const Duration(milliseconds: 500), vsync: this);
    _fadeAnimation =
        CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark      = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
      isDark ? colorScheme.surface : const Color(0xFFF5F7FA),
      appBar: _buildAppBar(colorScheme),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeroBanner(isDark),
              const SizedBox(height: 16),


              _buildQuickActions(colorScheme, isDark),
              const SizedBox(height: 24),


              _buildSearchBar(colorScheme, isDark),
              const SizedBox(height: 20),


              _buildSectionLabel('Frequently Asked Questions', colorScheme),
              const SizedBox(height: 12),
              ..._buildGroupedFaqs(colorScheme, isDark),
              if (_filtered.isEmpty) _buildNoResults(colorScheme),
              const SizedBox(height: 24),
              if (_filtered.isNotEmpty) _buildContactCard(colorScheme, isDark),
              const SizedBox(height: 20),
              _buildVersionInfo(colorScheme),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }


  PreferredSizeWidget _buildAppBar(ColorScheme cs) => AppBar(
        title: Row(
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
            Text(
              'Help & Support',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
                letterSpacing: -0.3,
                fontSize: 18,
              ),
            ),
          ],
        ),
    elevation: 0,
    backgroundColor: Colors.transparent,
    leading: IconButton(
      icon: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.primaryBlue.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.arrow_back_ios_rounded,
            color: AppColors.primaryBlue, size: 16),
      ),
      onPressed: () => Navigator.pop(context),
    ),
  );


  Widget _buildHeroBanner(bool isDark) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.accentGreen.withOpacity(isDark ? 0.18 : 0.08),
              AppColors.primaryBlue.withOpacity(isDark ? 0.12 : 0.05),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppColors.accentGreen.withOpacity(0.15),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.accentGreen,
                    AppColors.accentCyan,
                  ],
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.accentGreen.withOpacity(0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.support_agent_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "We're Here to Help",
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accentGreen,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Browse FAQs below or contact support for assistance.',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppColors.accentGreen.withOpacity(0.7),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

   Widget _buildQuickActions(ColorScheme cs, bool isDark) {
    final actions = [
      _QuickAction(
        icon: Icons.info_outline_rounded,
        label: 'About',
        subtitle: 'App info',
        color: AppColors.primaryBlue,
        onTap: () => _showAboutDialog(cs),
      ),
      _QuickAction(
        icon: Icons.email_outlined,
        label: 'Contact',
        subtitle: 'Support',
        color: AppColors.accentGreen,
        onTap: () => _launchEmail(cs, subject: 'ClassTrack Support Request'),
      ),
      _QuickAction(
        icon: Icons.feedback_outlined,
        label: 'Feedback',
        subtitle: 'Suggestions',
        color: AppColors.accentPurple,
        onTap: () => _launchEmail(cs, subject: 'ClassTrack Feedback'),
      ),
      _QuickAction(
        icon: Icons.description_outlined,
        label: 'Licenses',
        subtitle: 'Open source',
        color: AppColors.secondaryBlue,
        onTap: () => _openLicenses(),
      ),
    ];

    return Row(
      children: actions
          .map((a) => Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: a.onTap,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: a.color.withOpacity(isDark ? 0.12 : 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: a.color.withOpacity(0.2),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(a.icon, color: a.color, size: 20),
                            const SizedBox(height: 4),
                            Text(
                              a.label,
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: a.color,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            if (a.subtitle != null) ...[
                              const SizedBox(height: 1),
                              Text(
                                a.subtitle!,
                                style: GoogleFonts.inter(
                                  fontSize: 8,
                                  color: a.color.withOpacity(0.7),
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ))
          .toList(),
    );
  }

  void _openLicenses() {
    showLicensePage(
      context: context,
      applicationName: _kAppName,
      applicationVersion: '$_kAppVersion (Build $_kBuildNumber)',
      applicationIcon: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 24),
      ),
    );
  }

  Future<void> _launchEmail(ColorScheme cs, {required String subject}) async {
    final uri = Uri(
      scheme: 'mailto',
      path: _kSupportEmail,
      queryParameters: {'subject': subject},
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (e) {
      if (mounted) {
        showTeacherStyleSnackBar(context, ErrorMessages.toUserMessage(e.toString()), isError: true);
      }
    }
  }

  Future<void> _copyEmail() async {
    await Clipboard.setData(ClipboardData(text: _kSupportEmail));
    if (mounted) {
      showTeacherStyleSnackBar(context, 'Email copied: $_kSupportEmail');
    }
  }

  void _showContactOptions(ColorScheme cs) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.onSurface.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Contact Support',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _kSupportEmail,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: cs.onSurface.withOpacity(0.6),
                ),
              ),
              const SizedBox(height: 20),
              _ContactOptionTile(
                icon: Icons.mail_outline_rounded,
                title: 'Send Email',
                subtitle: 'Open your email app',
                color: AppColors.primaryBlue,
                onTap: () {
                  Navigator.pop(ctx);
                  _launchEmail(cs, subject: 'ClassTrack Support Request');
                },
              ),
              const SizedBox(height: 10),
              _ContactOptionTile(
                icon: Icons.copy_rounded,
                title: 'Copy Email',
                subtitle: 'Copy to clipboard',
                color: AppColors.accentGreen,
                onTap: () {
                  Navigator.pop(ctx);
                  _copyEmail();
                },
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Center(
                  child: Text(
                    'Cancel',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      color: cs.onSurface.withOpacity(0.5),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

   Widget _buildSearchBar(ColorScheme cs, bool isDark) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.06),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() {
            _searchQuery = v.trim();
            _expandedIndex = null;
          }),
          style: GoogleFonts.inter(fontSize: 14),
          decoration: InputDecoration(
            prefixIcon: Icon(
              Icons.search_rounded,
              color: AppColors.primaryBlue,
              size: 22,
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.clear_rounded,
                      color: cs.onSurface.withOpacity(0.4),
                      size: 18,
                    ),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() {
                        _searchQuery = '';
                        _expandedIndex = null;
                      });
                    },
                  )
                : null,
            hintText: 'Search help articles…',
            hintStyle: GoogleFonts.inter(
              color: cs.onSurface.withOpacity(0.4),
              fontSize: 14,
            ),
            filled: true,
            fillColor: isDark ? cs.surface : Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: AppColors.primaryBlue,
                width: 2,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 14,
            ),
          ),
        ),
      );

  List<Widget> _buildGroupedFaqs(ColorScheme cs, bool isDark) {
    final grouped = _groupedByCategory;
    if (grouped.isEmpty) return [];
    final widgets = <Widget>[];
    int globalIndex = 0;
    for (final entry in grouped.entries) {
      widgets.add(_buildCategoryHeader(entry.key, cs));
      widgets.add(const SizedBox(height: 8));
      for (final faq in entry.value) {
        widgets.add(_buildFaqTile(faq, globalIndex, cs, isDark));
        widgets.add(const SizedBox(height: 10));
        globalIndex++;
      }
      widgets.add(const SizedBox(height: 4));
    }
    return widgets;
  }

  Widget _buildCategoryHeader(String category, ColorScheme cs) => Padding(
    padding: const EdgeInsets.only(left: 2, top: 4, bottom: 4),
    child: Row(
      children: [
        Container(
          width: 3,
          height: 12,
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withOpacity(0.6),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          category,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: cs.onSurface.withOpacity(0.5),
            letterSpacing: 0.5,
          ),
        ),
      ],
    ),
  );

   Widget _buildSectionLabel(String label, ColorScheme cs) => Padding(
        padding: const EdgeInsets.only(left: 2),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: cs.onSurface.withOpacity(0.5),
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      );

   Widget _buildFaqTile(
      _FaqItem faq, int index, ColorScheme cs, bool isDark) {
    final expanded = _expandedIndex == index;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: isDark ? cs.surface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: expanded
              ? faq.color.withOpacity(0.35)
              : AppColors.primaryBlue.withOpacity(0.06),
          width: expanded ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: (expanded ? faq.color : Colors.black)
                .withOpacity(isDark ? 0.06 : 0.04),
            blurRadius: expanded ? 16 : 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () =>
              setState(() => _expandedIndex = expanded ? null : index),
          borderRadius: BorderRadius.circular(16),
          splashColor: faq.color.withOpacity(0.1),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: faq.color.withOpacity(isDark ? 0.15 : 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(faq.icon, color: faq.color, size: 18),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        faq.q,
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: cs.onSurface,
                          height: 1.35,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 250),
                      child: Icon(
                        Icons.expand_more_rounded,
                        color: expanded
                            ? faq.color
                            : cs.onSurface.withOpacity(0.3),
                        size: 24,
                      ),
                    ),
                  ],
                ),
                AnimatedCrossFade(
                  firstChild: const SizedBox.shrink(),
                  secondChild: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: faq.color.withOpacity(isDark ? 0.08 : 0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        faq.a,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: cs.onSurface.withOpacity(0.8),
                          height: 1.6,
                        ),
                      ),
                    ),
                  ),
                  crossFadeState:
                      expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                  duration: const Duration(milliseconds: 250),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContactCard(ColorScheme cs, bool isDark) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showContactOptions(cs),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(isDark ? 0.12 : 0.06),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.primaryBlue.withOpacity(0.15),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.mail_outline_rounded,
                    color: AppColors.primaryBlue,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Still need help?',
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Contact us at $_kSupportEmail',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: cs.onSurface.withOpacity(0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: AppColors.primaryBlue.withOpacity(0.7),
                ),
              ],
            ),
          ),
        ),
      );

   Widget _buildNoResults(ColorScheme cs) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            children: [
              Icon(
                Icons.search_off_rounded,
                size: 48,
                color: AppColors.primaryBlue.withOpacity(0.25),
              ),
              const SizedBox(height: 16),
              Text(
                'No results found',
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface.withOpacity(0.5),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Try different keywords or browse by category',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: cs.onSurface.withOpacity(0.35),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );

   Widget _buildVersionInfo(ColorScheme cs) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.qr_code_scanner_rounded,
                      color: Colors.white,
                      size: 14,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _kAppName,
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryBlue,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Version $_kAppVersion · Build $_kBuildNumber',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: cs.onSurface.withOpacity(0.35),
                ),
              ),
            ],
          ),
        ),
      );

   void _showAboutDialog(ColorScheme cs) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        contentPadding: EdgeInsets.zero,
        content: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryBlue.withOpacity(0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.qr_code_scanner_rounded,
                  color: Colors.white,
                  size: 44,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                _kAppName,
                style: GoogleFonts.inter(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _kAppTagline,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: cs.onSurface.withOpacity(0.6),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Version $_kAppVersion · Build $_kBuildNumber',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '© 2025 ClassTrack. All rights reserved.',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: cs.onSurface.withOpacity(0.45),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    'Close',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  showLicensePage(
                    context: context,
                    applicationName: _kAppName,
                    applicationVersion: '$_kAppVersion (Build $_kBuildNumber)',
                    applicationIcon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 24),
                    ),
                  );
                },
                child: Text(
                  'View licenses',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


class _FaqItem {
  final String q, a;
  final IconData icon;
  final Color color;
  final String category;

  const _FaqItem({
    required this.q,
    required this.a,
    required this.icon,
    required this.color,
    required this.category,
  });
}

class _QuickAction {
  final IconData icon;
  final String label;
  final String? subtitle;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    this.subtitle,
    required this.color,
    required this.onTap,
  });
}

class _ContactOptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ContactOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: color.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, size: 14, color: color.withOpacity(0.6)),
            ],
          ),
        ),
      ),
    );
  }
}