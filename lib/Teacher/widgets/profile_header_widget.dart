import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../shared/utils/app_colors.dart';

/// Profile Header Widget - Displays user avatar with Supabase upload, name, email, and role.
///
/// Features:
/// - Circular avatar with gradient and shadow (matches Student theme)
/// - Image upload capability to Supabase Storage
/// - Name in large bold text
/// - Email in secondary text
/// - Role chip/badge with icon
/// - Theme-aware styling with AppColors
class ProfileHeaderWidget extends StatefulWidget {
  final String facultyName;
  final String facultyEmail;
  final String role;
  final String? facultyId;

  const ProfileHeaderWidget({
    super.key,
    required this.facultyName,
    required this.facultyEmail,
    required this.role,
    this.facultyId,
  });

  @override
  State<ProfileHeaderWidget> createState() => _ProfileHeaderWidgetState();
}

class _ProfileHeaderWidgetState extends State<ProfileHeaderWidget> {
  String? _profileImageUrl;
  bool _isLoading = false;
  final ImagePicker _picker = ImagePicker();
  final SupabaseStorageService _storageService = SupabaseStorageService();

  @override
  void initState() {
    super.initState();
    _loadProfileImage();
  }

  /// Load profile image from Supabase Storage
  Future<void> _loadProfileImage() async {
    if (widget.facultyId == null) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final imageUrl = await _storageService.getProfileImageUrl(widget.facultyId!);

      if (mounted) {
        setState(() {
          _profileImageUrl = imageUrl;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error loading profile image: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// Pick and upload image to Supabase
  Future<void> _pickImage() async {
    if (widget.facultyId == null) return;

    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );

      if (image == null) return;

      setState(() {
        _isLoading = true;
      });

      // Read image bytes
      final bytes = await image.readAsBytes();

      // Upload to Supabase
      final imageUrl = await _storageService.uploadProfileImage(
        facultyId: widget.facultyId!,
        imageBytes: bytes,
        fileName: image.name,
      );

      if (imageUrl != null) {
        // Delete old images to save storage space
        await _storageService.deleteOldProfileImages(widget.facultyId!);

        if (mounted) {
          setState(() {
            _profileImageUrl = imageUrl;
            _isLoading = false;
          });

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.white),
                  const SizedBox(width: 12),
                  const Text('Profile image updated successfully!'),
                ],
              ),
              backgroundColor: AppColors.accentGreen,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } else {
        throw Exception('Failed to upload image');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error picking/uploading image: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Error uploading image: ${e.toString()}'),
                ),
              ],
            ),
            backgroundColor: AppColors.accentRed,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  /// Returns a user-friendly display name for the role
  String get _roleDisplayName {
    return widget.role == 'faculty' ? 'Faculty' : 'Teacher Assistant';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      children: [
        // Avatar with gradient background and upload capability
        _buildAvatar(isDark),
        const SizedBox(height: 8),
        Text(
          'Tap to change photo',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurface.withOpacity(0.5),
          ),
        ),
        const SizedBox(height: 16),

        // Name
        Text(
          widget.facultyName,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: colorScheme.onSurface,
            letterSpacing: -0.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),

        // Email
        Text(
          widget.facultyEmail,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: colorScheme.onSurface.withOpacity(0.6),
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),

        // Role Chip
        _buildRoleChip(isDark),
      ],
    );
  }

  Widget _buildAvatar(bool isDark) {
    final initial = widget.facultyName.isNotEmpty
        ? widget.facultyName[0].toUpperCase()
        : '?';

    return GestureDetector(
      onTap: _isLoading ? null : _pickImage,
      child: Hero(
        tag: 'profile_avatar',
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.primaryGradient,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryBlue.withOpacity(0.5),
                    blurRadius: 30,
                    offset: const Offset(0, 15),
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withOpacity(0.3),
                    width: 3,
                  ),
                ),
                child: CircleAvatar(
                  radius: 58,
                  backgroundColor: Colors.transparent,
                  backgroundImage: _profileImageUrl != null
                      ? NetworkImage(_profileImageUrl!)
                      : null,
                  child: _isLoading
                      ? const CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 3,
                  )
                      : _profileImageUrl == null
                      ? Text(
                    initial,
                    style: const TextStyle(
                      fontSize: 52,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  )
                      : null,
                ),
              ),
            ),
            if (!_isLoading)
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: AppColors.secondaryGradient,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.secondaryBlue.withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.camera_alt_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoleChip(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(0.4),
            blurRadius: 15,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              widget.role == 'faculty'
                  ? Icons.school_rounded
                  : Icons.supervisor_account_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            _roleDisplayName,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 15,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}






/// Service for handling Supabase Storage operations
/// Uploads and retrieves profile images from 'app-media' bucket
class SupabaseStorageService {
  final SupabaseClient _supabase = Supabase.instance.client;
  static const String bucketName = 'app-media';
  static const String profileImagesFolder = 'profile-images';

  /// Upload profile image to Supabase Storage
  ///
  /// [facultyId] - Unique identifier for the faculty member
  /// [imageBytes] - Image data as bytes
  /// [fileName] - Optional custom file name
  ///
  /// Returns a signed URL of the uploaded image
  Future<String?> uploadProfileImage({
    required String facultyId,
    required Uint8List imageBytes,
    String? fileName,
  }) async {
    try {
      final extension = fileName?.split('.').last ?? 'jpg';
      final filePath = '$profileImagesFolder/$facultyId.$extension';

      if (kDebugMode) debugPrint('📤 Uploading image to Supabase: $filePath');

      // Upload to Supabase Storage
      await _supabase.storage.from(bucketName).uploadBinary(
        filePath,
        imageBytes,
        fileOptions: FileOptions(
          contentType: _getContentType(extension),
          upsert: true,
        ),
      );

      final signedUrl =
          await _supabase.storage.from(bucketName).createSignedUrl(filePath, 3600);

      if (kDebugMode) debugPrint('✅ Image uploaded successfully');
      return signedUrl;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error uploading image to Supabase: $e');
      return null;
    }
  }

  /// Upload profile image from file path (for mobile/desktop)
  Future<String?> uploadProfileImageFromPath({
    required String facultyId,
    required String filePath,
  }) async {
    try {
      final file = File(filePath);
      final bytes = await file.readAsBytes();
      final fileName = filePath.split('/').last;

      return await uploadProfileImage(
        facultyId: facultyId,
        imageBytes: bytes,
        fileName: fileName,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error uploading image from path: $e');
      return null;
    }
  }

  /// Get the current profile image URL for a faculty member
  ///
  /// Returns null if no image exists
  Future<String?> getProfileImageUrl(String facultyId) async {
    try {
      const exts = ['jpg', 'jpeg', 'png', 'webp'];
      for (final ext in exts) {
        final path = '$profileImagesFolder/$facultyId.$ext';
        try {
          final signed =
              await _supabase.storage.from(bucketName).createSignedUrl(path, 3600);
          return signed;
        } catch (_) {
          // Try next extension.
        }
      }
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error getting profile image URL: $e');
      return null;
    }
  }

  /// Delete old profile images for a faculty member
  /// Keeps only the most recent image
  Future<void> deleteOldProfileImages(String facultyId) async {
    // No-op: we now use deterministic single-file path per faculty.
  }

  /// Delete all profile images for a faculty member
  Future<void> deleteAllProfileImages(String facultyId) async {
    try {
      const exts = ['jpg', 'jpeg', 'png', 'webp'];
      final filePaths = exts.map((ext) => '$profileImagesFolder/$facultyId.$ext').toList();
      await _supabase.storage.from(bucketName).remove(filePaths);
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error deleting profile images: $e');
    }
  }

  /// Get content type based on file extension
  String _getContentType(String extension) {
    switch (extension.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }

  /// Check if storage bucket exists and is accessible
  Future<bool> checkBucketAccess() async {
    try {
      await _supabase.storage.from(bucketName).list(path: profileImagesFolder);
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Bucket access check failed: $e');
      return false;
    }
  }
}