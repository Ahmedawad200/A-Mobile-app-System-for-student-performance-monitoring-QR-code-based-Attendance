import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../blocs/SearchCuit.dart';
import 'faculty_details_page.dart';
import '../../domain/entities/CourseSearchgEntity.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/utils/page_transitions.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/widgets/hover_scale_widget.dart';
import '../../../shared/widgets/loading_animation.dart';

class FacultySearchPage extends StatefulWidget {
  const FacultySearchPage({super.key});

  @override
  State<FacultySearchPage> createState() => _FacultySearchPageState();
}

class _FacultySearchPageState extends State<FacultySearchPage> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  final SupabaseClient _supabase = Supabase.instance.client;
  static const String _bucketName = 'app-media';
  static const String _profileImagesFolder = 'profile-images';

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onSearchChanged);
    context.read<StudentSearchCubit>().loadAllFaculty();
  }

  void _onSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      final query = _controller.text.trim();
      context.read<StudentSearchCubit>().filterFaculty(query);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<String?> _getFacultyProfileImageUrl(String facultyId) async {
    try {
      const exts = ['jpg', 'jpeg', 'png', 'webp'];
      for (final ext in exts) {
        final path = '$_profileImagesFolder/$facultyId.$ext';
        try {
          return await _supabase.storage.from(_bucketName).createSignedUrl(path, 3600);
        } catch (_) {
          // Try next extension.
        }
      }
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('Faculty profile images load failed: $e');
      return null;
    }
  }

  Widget _buildFacultyAvatar(FacultyEntitySearch faculty, bool isDark) {
    return FutureBuilder<String?>(
      future: _getFacultyProfileImageUrl(faculty.facultySnn),
      builder: (context, snapshot) {
        final url = snapshot.data;
        return Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryBlue.withOpacity(isDark ? 0.25 : 0.18),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                color: isDark ? AppColors.bgSurface : Colors.white,
                child: Center(
                  child: url != null && url.isNotEmpty
                      ? CircleAvatar(
                          radius: 24,
                          backgroundColor: Colors.transparent,
                          backgroundImage: NetworkImage(url),
                        )
                      : Text(
                          faculty.fullName.isNotEmpty
                              ? faculty.fullName[0].toUpperCase()
                              : "?",
                          style: TextStyle(
                            color: AppColors.primaryBlue,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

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
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: colorScheme.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.person_search_rounded,
                  color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Text(
              "My Faculty",
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      body: isDark
          ? Container(
              decoration: const BoxDecoration(
                gradient: AppColors.darkBgGradient,
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      // Search Field
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, child) {
                          return Transform.scale(
                            scale: 0.8 + (0.2 * value),
                            child: Opacity(
                              opacity: value,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppColors.bgSurfaceElevated,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: AppColors.borderDarkBlue,
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.35),
                                      blurRadius: 14,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: TextField(
                                  controller: _controller,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    color: AppColors.textPrimaryDark,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: "Search faculty by name or email...",
                                    hintStyle:
                                        theme.textTheme.bodyMedium?.copyWith(
                                      color: AppColors.textMutedDark,
                                    ),
                                    prefixIcon: Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        gradient: AppColors.primaryGradient,
                                        borderRadius: const BorderRadius.only(
                                          topLeft: Radius.circular(20),
                                          bottomLeft: Radius.circular(20),
                                        ),
                                      ),
                                      child: const Icon(Icons.search_rounded,
                                          color: Colors.white, size: 22),
                                    ),
                                    suffixIcon: _controller.text.isNotEmpty
                                        ? IconButton(
                                            icon: Icon(Icons.clear,
                                                color:
                                                    AppColors.textMutedDark),
                                            onPressed: () {
                                              _controller.clear();
                                              context
                                                  .read<StudentSearchCubit>()
                                                  .filterFaculty('');
                                            },
                                          )
                                        : null,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(20),
                                      borderSide: BorderSide.none,
                                    ),
                                    filled: true,
                                    fillColor: AppColors.bgSurfaceElevated,
                                    contentPadding:
                                        const EdgeInsets.symmetric(
                                            horizontal: 24, vertical: 18),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 24),

                      Expanded(
                        child: BlocBuilder<StudentSearchCubit,
                            StudentSearchState>(
                          builder: (context, state) {
                            if (state.isLoadingFaculty &&
                                state.faculty.isEmpty) {
                              return const Center(
                                child: LoadingAnimation(
                                    color: AppColors.primaryBlue, size: 60),
                              );
                            }

                            if (state.faculty.isEmpty) {
                              return Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.person_off_rounded,
                                        size: 72,
                                        color: AppColors.textMutedDark
                                            .withOpacity(0.8)),
                                    const SizedBox(height: 20),
                                    Text(
                                      _controller.text.isEmpty
                                          ? "No faculty members found"
                                          : "No match for \"${_controller.text}\"",
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                        color: AppColors.textMutedDark,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              );
                            }

                            return ListView.builder(
                              itemCount: state.faculty.length,
                              itemBuilder: (context, index) {
                                final faculty = state.faculty[index];
                                return TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0.0, end: 1.0),
                                  duration: Duration(
                                      milliseconds: 350 + (index * 70)),
                                  builder: (context, value, child) {
                                    return Transform.translate(
                                      offset: Offset(0, 24 * (1 - value)),
                                      child: Opacity(
                                        opacity: value,
                                        child: HoverScaleWidget(
                                          onTap: () {
                                            Navigator.push(
                                              context,
                                              AdvancedSlidePageRoute(
                                                page: FacultyDetailsPage(
                                                    faculty: faculty),
                                                direction: SlideDirection.right,
                                              ),
                                            );
                                          },
                                          child: Container(
                                            margin: const EdgeInsets.only(
                                                bottom: 14),
                                            padding: const EdgeInsets.all(18),
                                            decoration: BoxDecoration(
                                              color:
                                                  AppColors.bgSurfaceElevated,
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                              border: Border.all(
                                                color:
                                                    AppColors.borderDarkBlue,
                                                width: 1,
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withOpacity(0.35),
                                                  blurRadius: 14,
                                                  offset: const Offset(0, 4),
                                                ),
                                              ],
                                            ),
                                            child: Row(
                                              children: [
                                                _buildFacultyAvatar(
                                                    faculty, true),
                                                const SizedBox(width: 14),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        faculty.fullName,
                                                        style: theme.textTheme
                                                            .titleMedium
                                                            ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: AppColors
                                                              .textPrimaryDark,
                                                        ),
                                                      ),
                                                      const SizedBox(
                                                          height: 4),
                                                      Text(
                                                        faculty.email,
                                                        style: theme.textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                          color: AppColors
                                                              .textMutedDark,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                        ),
                                                      ),
                                                      if (faculty.depCode !=
                                                          null) ...[
                                                        const SizedBox(
                                                            height: 8),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 10,
                                                            vertical: 4,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: AppColors
                                                                .primaryBlue
                                                                .withOpacity(
                                                                    0.16),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        10),
                                                            border: Border.all(
                                                              color: AppColors
                                                                  .borderDarkBlue,
                                                              width: 1,
                                                            ),
                                                          ),
                                                          child: Text(
                                                            faculty.depCode!,
                                                            style: TextStyle(
                                                              fontSize: 11,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color: AppColors
                                                                  .textCodeDark,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                ),
                                                Container(
                                                  width: 34,
                                                  height: 34,
                                                  decoration: BoxDecoration(
                                                    color: AppColors.primaryBlue
                                                        .withOpacity(0.14),
                                                    shape: BoxShape.circle,
                                                    border: Border.all(
                                                      color: AppColors
                                                          .borderDarkBlue,
                                                      width: 1,
                                                    ),
                                                  ),
                                                  child: Icon(
                                                    Icons
                                                        .chevron_right_rounded,
                                                    size: 20,
                                                    color: AppColors.textCodeDark,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : AnimatedGradientBackground(
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      // Search Field
                      TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) {
                    return Transform.scale(
                      scale: 0.8 + (0.2 * value),
                      child: Opacity(
                        opacity: value,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.primaryBlue.withOpacity(0.12),
                              width: 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primaryBlue.withOpacity(0.06),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: TextField(
                            controller: _controller,
                            style: theme.textTheme.bodyLarge,
                            decoration: InputDecoration(
                              hintText: "Search faculty by name or email...",
                              hintStyle: theme.textTheme.bodyMedium?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                              prefixIcon: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  gradient: AppColors.primaryGradient,
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(20),
                                    bottomLeft: Radius.circular(20),
                                  ),
                                ),
                                child: const Icon(Icons.search_rounded,
                                    color: Colors.white, size: 22),
                              ),
                              suffixIcon: _controller.text.isNotEmpty
                                  ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _controller.clear();
                                  context
                                      .read<StudentSearchCubit>()
                                      .filterFaculty('');
                                },
                              )
                                  : null,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                                borderSide: BorderSide.none,
                              ),
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 18),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 24),

                Expanded(
                  child: BlocBuilder<StudentSearchCubit, StudentSearchState>(
                    builder: (context, state) {
                      if (state.isLoadingFaculty && state.faculty.isEmpty) {
                        return const Center(
                          child: LoadingAnimation(
                              color: AppColors.primaryBlue, size: 60),
                        );
                      }

                      if (state.faculty.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.person_off_rounded,
                                  size: 72,
                                  color:
                                      colorScheme.onSurface.withOpacity(0.3)),
                              const SizedBox(height: 20),
                              Text(
                                _controller.text.isEmpty
                                    ? "No faculty members found"
                                    : "No match for \"${_controller.text}\"",
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color:
                                      colorScheme.onSurface.withOpacity(0.6),
                                  fontWeight: FontWeight.w600,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        );
                      }

                      return ListView.builder(
                        itemCount: state.faculty.length,
                        itemBuilder: (context, index) {
                          final faculty = state.faculty[index];
                          return TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration:
                                Duration(milliseconds: 350 + (index * 70)),
                            builder: (context, value, child) {
                              return Transform.translate(
                                offset: Offset(0, 24 * (1 - value)),
                                child: Opacity(
                                  opacity: value,
                                  child: HoverScaleWidget(
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        AdvancedSlidePageRoute(
                                          page: FacultyDetailsPage(
                                              faculty: faculty),
                                          direction: SlideDirection.right,
                                        ),
                                      );
                                    },
                                    child: Container(
                                      margin:
                                          const EdgeInsets.only(bottom: 14),
                                      padding: const EdgeInsets.all(18),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius:
                                            BorderRadius.circular(18),
                                        border: Border.all(
                                          color: AppColors.primaryBlue
                                              .withOpacity(0.15),
                                          width: 1,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppColors.primaryBlue
                                                .withOpacity(0.06),
                                            blurRadius: 14,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        children: [
                                          _buildFacultyAvatar(faculty, false),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  faculty.fullName,
                                                  style: theme
                                                      .textTheme.titleMedium
                                                      ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.w700,
                                                    color: AppColors
                                                        .tertiaryBlack,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  faculty.email,
                                                  style: theme
                                                      .textTheme.bodySmall
                                                      ?.copyWith(
                                                    color: AppColors
                                                        .textSecondary,
                                                    fontWeight:
                                                        FontWeight.w500,
                                                  ),
                                                ),
                                                if (faculty.depCode != null) ...[
                                                  const SizedBox(height: 8),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 10,
                                                      vertical: 4,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: AppColors
                                                          .primaryBlue
                                                          .withOpacity(0.1),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                      border: Border.all(
                                                        color: AppColors
                                                            .primaryBlue
                                                            .withOpacity(0.18),
                                                        width: 1,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      faculty.depCode!,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: AppColors
                                                            .primaryBlueDark,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              color: AppColors.primaryBlue
                                                  .withOpacity(0.12),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: AppColors.primaryBlue
                                                    .withOpacity(0.18),
                                                width: 1,
                                              ),
                                            ),
                                            child: Icon(
                                              Icons.chevron_right_rounded,
                                              size: 20,
                                              color: AppColors.primaryBlueDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}