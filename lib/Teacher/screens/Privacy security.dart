import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:bcrypt/bcrypt.dart';
import '../../services/secure_storage_service.dart';
import '../../services/storage_keys.dart';
import '../../shared/security/security_checklist.dart';
import '../../../shared/utils/app_colors.dart';

// ─── Offline Cache Service ────────────────────────────────────────────────────

class _OfflineAccountService {
  static const _dbName = 'account_offline.db';
  static const _table  = 'cached_account';
  static Database? _db;

  static Future<Database> get _database async {
    final dbKey =
        await SecureStorageService.getOrCreateDbKey(StorageKeys.dbKeyGeneralLocal);
    _db ??= await openDatabase(
      '${await getDatabasesPath()}/$_dbName',
      password: dbKey,
      version: 1,
      onCreate: (db, _) => db.execute('''
        CREATE TABLE $_table (
          user_id   TEXT PRIMARY KEY,
          data      TEXT NOT NULL,
          cached_at TEXT NOT NULL
        )
      '''),
    );
    return _db!;
  }

  static Future<void> save(String userId, Map<String, dynamic> data) async {
    try {
      final db = await _database;
      await db.insert(
        _table,
        {
          'user_id':   userId,
          'data':      jsonEncode(data),
          'cached_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      debugPrint('⚠️ Failed to cache account info: $e');
    }
  }

  static Future<Map<String, dynamic>?> get(String userId) async {
    try {
      final db   = await _database;
      final rows = await db.query(_table,
          where: 'user_id = ?', whereArgs: [userId], limit: 1);
      if (rows.isEmpty) return null;
      return jsonDecode(rows.first['data'] as String) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('⚠️ Error reading cached account: $e');
      return null;
    }
  }

  static Future<String?> cachedAt(String userId) async {
    try {
      final db   = await _database;
      final rows = await db.query(_table,
          columns: ['cached_at'],
          where: 'user_id = ?',
          whereArgs: [userId],
          limit: 1);
      return rows.isEmpty ? null : rows.first['cached_at'] as String?;
    } catch (_) {
      return null;
    }
  }
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class PrivacySecurityScreen extends StatefulWidget {
  final String userId;
  final String userType;

  const PrivacySecurityScreen({
    super.key,
    required this.userId,
    required this.userType,
  });

  @override
  State<PrivacySecurityScreen> createState() => _PrivacySecurityScreenState();
}

class _PrivacySecurityScreenState extends State<PrivacySecurityScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double>   _fadeAnimation;

  bool    _isLoading            = true;
  String? _error;

  // ── offline state ─────────────────────────────────────────────────────────
  bool    _isOnline             = true;
  bool    _isFromCache          = false;
  bool    _connectivityResolved = false;
  String? _cachedAtLabel;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  // ── account data ──────────────────────────────────────────────────────────
  String _fullName  = '';
  String _email     = '';
  String _role      = '';
  String _depCode   = '';
  String _createdAt = '';

  // ─────────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _controller    = AnimationController(
        duration: const Duration(milliseconds: 400), vsync: this);
    _fadeAnimation = CurvedAnimation(
        parent: _controller, curve: Curves.easeOut);
    _initConnectivityThenLoad();
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    _controller.dispose();
    super.dispose();
  }

  // ── connectivity ──────────────────────────────────────────────────────────

  Future<void> _initConnectivityThenLoad() async {
    // Resolve connectivity BEFORE first load to avoid race condition
    final results = await Connectivity().checkConnectivity();
    _applyConnectivity(results, silent: true);

    _connectivitySub =
        Connectivity().onConnectivityChanged.listen(_applyConnectivity);

    if (mounted) {
      setState(() => _connectivityResolved = true);
      _loadAccountInfo();
    }
  }

  void _applyConnectivity(List<ConnectivityResult> results,
      {bool silent = false}) {
    final nowOnline = results.any((r) => r != ConnectivityResult.none);
    if (!mounted) return;
    final wasOffline = !_isOnline;
    setState(() => _isOnline = nowOnline);
    // Came back online → silently refresh
    if (!silent && wasOffline && nowOnline && _connectivityResolved) {
      _loadAccountInfo();
    }
  }

  // ── data loading ──────────────────────────────────────────────────────────

  Future<void> _loadAccountInfo() async {
    if (!mounted) return;
    setState(() { _isLoading = true; _error = null; });

    // ── OFFLINE PATH ─────────────────────────────────────────────────────
    if (!_isOnline) {
      final cached  = await _OfflineAccountService.get(widget.userId);
      final rawDate = await _OfflineAccountService.cachedAt(widget.userId);
      if (!mounted) return;

      if (cached != null) {
        _applyData(cached, fromCache: true, cachedAtRaw: rawDate);
      } else {
        setState(() {
          _isLoading   = false;
          _isFromCache = false;
          _error = 'No cached data.\nOpen this page online first.';
        });
      }
      _controller.forward(from: 0);
      return;
    }

    // ── ONLINE PATH ──────────────────────────────────────────────────────
    try {
      final table = widget.userType == 'faculty' ? 'faculty' : 'ta';
      final idCol = widget.userType == 'faculty' ? 'facultysnn' : 'tasnn';

      final data = await Supabase.instance.client
          .from(table)
          .select('fullname, email, depcode')
          .eq(idCol, widget.userId)
          .maybeSingle();

      final creds = await Supabase.instance.client
          .from('user_credentials')
          .select('created_at')
          .eq('user_id', widget.userId)
          .eq('user_type', widget.userType)
          .maybeSingle();

      if (!mounted) return;

      final payload = <String, dynamic>{
        'fullname':   data?['fullname'],
        'email':      data?['email'],
        'depcode':    data?['depcode'],
        'created_at': creds?['created_at'],
      };

      // Cache for offline use
      await _OfflineAccountService.save(widget.userId, payload);

      _applyData(payload, fromCache: false);
      _controller.forward(from: 0);
    } catch (e) {
      if (!mounted) return;

      // Network failed — fall back to cache
      final cached  = await _OfflineAccountService.get(widget.userId);
      final rawDate = await _OfflineAccountService.cachedAt(widget.userId);
      if (!mounted) return;

      if (cached != null) {
        _applyData(cached, fromCache: true, cachedAtRaw: rawDate);
        _controller.forward(from: 0);
      } else {
        setState(() { _isLoading = false; _error = e.toString(); });
      }
    }
  }

  void _applyData(Map<String, dynamic> data,
      {required bool fromCache, String? cachedAtRaw}) {
    if (!mounted) return;
    final parsedDate = cachedAtRaw != null
        ? DateTime.tryParse(cachedAtRaw)
        : null;
    setState(() {
      _fullName      = data['fullname']   as String? ?? '—';
      _email         = data['email']      as String? ?? '—';
      _depCode       = data['depcode']    as String? ?? '—';
      _role          = widget.userType == 'faculty'
          ? 'Faculty'
          : 'Teaching Assistant';
      _createdAt     = _formatDate(
          DateTime.tryParse(data['created_at'] as String? ?? '') ??
              DateTime.now());
      _isLoading     = false;
      _isFromCache   = fromCache;
      _cachedAtLabel = parsedDate != null ? _formatDate(parsedDate) : null;
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark      = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
      isDark ? colorScheme.surface : const Color(0xFFF5F7FA),
      appBar: _buildAppBar(colorScheme),
      body: Column(
        children: [
          _buildConnectivityBanner(colorScheme),
          Expanded(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: _isLoading
                  ? Center(child: CircularProgressIndicator(
                  color: AppColors.primaryBlue))
                  : _error != null
                  ? _buildError(colorScheme, isDark)
                  : _buildContent(colorScheme, isDark),
            ),
          ),
        ],
      ),
    );
  }

  // ── connectivity banner ───────────────────────────────────────────────────

  Widget _buildConnectivityBanner(ColorScheme cs) {
    if (_isOnline && !_isFromCache) return const SizedBox.shrink();

    final offline = !_isOnline;
    final color   = offline
        ? const Color(0xFFF59E0B)
        : AppColors.primaryBlue;
    final icon    = offline
        ? Icons.wifi_off_rounded
        : Icons.cloud_done_rounded;
    final message = offline
        ? "You're offline — showing cached account info"
        : "Showing cached data${_cachedAtLabel != null ? ' from $_cachedAtLabel' : ''}";

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: double.infinity,
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        Icon(icon, color: Colors.white, size: 16),
        const SizedBox(width: 10),
        Expanded(
          child: Text(message,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600)),
        ),
        if (_isOnline && _isFromCache)
          GestureDetector(
            onTap: _loadAccountInfo,
            child: Container(
              padding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text('Refresh',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold)),
            ),
          ),
      ]),
    );
  }

  // ── app bar ───────────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar(ColorScheme cs) => AppBar(
    title: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 4, height: 22,
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Text('Account',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
              letterSpacing: -0.3,
              fontSize: 18,
            )),
        if (_isFromCache) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  color: const Color(0xFFF59E0B).withOpacity(0.4)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_off_rounded,
                    size: 10, color: Color(0xFFF59E0B)),
                SizedBox(width: 3),
                Text('Cached',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFF59E0B))),
              ],
            ),
          ),
        ],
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
    actions: [
      IconButton(
        icon: Icon(Icons.refresh_rounded,
            color: _isOnline
                ? AppColors.primaryBlue
                : cs.onSurface.withOpacity(0.35),
            size: 22),
        onPressed: _isOnline ? _loadAccountInfo : null,
        tooltip: _isOnline ? 'Refresh' : 'Offline — cannot refresh',
      ),
    ],
  );

  // ── content ───────────────────────────────────────────────────────────────

  Widget _buildContent(ColorScheme cs, bool isDark) => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [cs.surface, cs.surface.withOpacity(0.95)]
            : const [Color(0xFFF5F8FF), Color(0xFFF5F7FA)],
      ),
    ),
    child: SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildProfileBanner(isDark),
          const SizedBox(height: 24),
          _buildSectionLabel('Account Information', cs),
          const SizedBox(height: 12),
          _buildInfoCard(cs, isDark),
          const SizedBox(height: 24),
          _buildSectionLabel('Security', cs),
          const SizedBox(height: 12),
          _buildSecurityCard(cs, isDark),
          const SizedBox(height: 16),
        ],
      ),
    ),
  );

  Widget _buildProfileBanner(bool isDark) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: LinearGradient(colors: [
        AppColors.primaryBlue.withOpacity(isDark ? 0.24 : 0.14),
        AppColors.accentPurple.withOpacity(isDark ? 0.18 : 0.10),
      ]),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
          color: AppColors.primaryBlue.withOpacity(0.20), width: 1.2),
      boxShadow: [
        BoxShadow(
          color: AppColors.primaryBlue
              .withOpacity(isDark ? 0.35 : 0.22),
          blurRadius: 20,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: Row(children: [
      Container(
        width: 64, height: 64,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [
            AppColors.primaryBlue,
            AppColors.accentPurple,
          ]),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryBlue.withOpacity(0.35),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: Text(_initials(_fullName),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              )),
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_fullName,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryBlue,
                  letterSpacing: -0.3,
                )),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_role,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryBlue,
                  )),
            ),
            const SizedBox(height: 4),
            Text(_email,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.primaryBlue.withOpacity(0.6),
                ),
                overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    ]),
  );

  Widget _buildInfoCard(ColorScheme cs, bool isDark) => Container(
    decoration: BoxDecoration(
      color: isDark ? cs.surface : Colors.white,
      borderRadius: BorderRadius.circular(22),
      boxShadow: [
        BoxShadow(
          color: AppColors.primaryBlue
              .withOpacity(isDark ? 0.14 : 0.10),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ],
      border: Border.all(
          color: AppColors.primaryBlue
              .withOpacity(isDark ? 0.16 : 0.10)),
    ),
    child: Column(children: [
      _buildInfoRow(icon: Icons.badge_rounded,
          color: AppColors.primaryBlue,
          label: 'User ID', value: widget.userId,
          cs: cs, isDark: isDark),
      _divider(cs),
      _buildInfoRow(icon: Icons.email_rounded,
          color: AppColors.accentPurple,
          label: 'Email', value: _email,
          cs: cs, isDark: isDark),
      _divider(cs),
      _buildInfoRow(icon: Icons.work_rounded,
          color: AppColors.accentGreen,
          label: 'Role', value: _role,
          cs: cs, isDark: isDark),
      _divider(cs),
      _buildInfoRow(icon: Icons.apartment_rounded,
          color: AppColors.accentCyan,
          label: 'Department', value: _depCode,
          cs: cs, isDark: isDark),
      _divider(cs),
      _buildInfoRow(icon: Icons.calendar_today_rounded,
          color: AppColors.secondaryOrange,
          label: 'Member Since', value: _createdAt,
          cs: cs, isDark: isDark, isLast: true),
    ]),
  );

  Widget _buildInfoRow({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
    required ColorScheme cs,
    required bool isDark,
    bool isLast = false,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: color.withOpacity(isDark ? 0.18 : 0.1),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                      fontSize: 11,
                      color: cs.onSurface.withOpacity(0.45),
                      fontWeight: FontWeight.w500,
                    )),
                const SizedBox(height: 2),
                Text(value,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ]),
      );

  Widget _buildSecurityCard(ColorScheme cs, bool isDark) => Container(
    decoration: BoxDecoration(
      color: isDark ? cs.surface : Colors.white,
      borderRadius: BorderRadius.circular(22),
      boxShadow: [
        BoxShadow(
          color: AppColors.primaryBlue
              .withOpacity(isDark ? 0.14 : 0.10),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ],
      border: Border.all(
          color: AppColors.primaryBlue
              .withOpacity(isDark ? 0.16 : 0.10)),
    ),
    child: Column(
      children: [
        ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.secondaryOrange.withOpacity(isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.lock_reset_rounded,
                color: AppColors.secondaryOrange, size: 20),
          ),
          title: Text('Change Password',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: cs.onSurface,
              )),
          subtitle: Text(
            _isOnline ? 'Update your account password' : 'Available online only',
            style: TextStyle(
              fontSize: 12,
              color: _isOnline
                  ? cs.onSurface.withOpacity(0.48)
                  : const Color(0xFFF59E0B).withOpacity(0.85),
              fontWeight: _isOnline ? FontWeight.normal : FontWeight.w500,
            ),
          ),
          trailing: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _isOnline
                  ? cs.onSurface.withOpacity(0.05)
                  : const Color(0xFFF59E0B).withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              _isOnline ? Icons.chevron_right_rounded : Icons.wifi_off_rounded,
              color: _isOnline
                  ? cs.onSurface.withOpacity(0.4)
                  : const Color(0xFFF59E0B),
              size: 20,
            ),
          ),
          onTap: _isOnline
              ? () => _showChangePasswordDialog(cs, isDark)
              : () => _showSnackbar(
                    "You're offline — connect to change your password",
                    success: false,
                    isWarning: true,
                  ),
        ),
        Divider(height: 1, color: cs.outline.withOpacity(0.08), indent: 58),
        ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.verified_user_rounded,
                color: AppColors.primaryBlue, size: 20),
          ),
          title: Text(
            'Run Security Checklist',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: cs.onSurface,
            ),
          ),
          subtitle: Text(
            'Pinning, encryption, tamper, and session checks',
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurface.withOpacity(0.48),
            ),
          ),
          trailing: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: cs.onSurface.withOpacity(0.05),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.chevron_right_rounded,
                color: cs.onSurface.withOpacity(0.4), size: 20),
          ),
          onTap: _showSecurityChecklistDialog,
        ),
      ],
    ),
  );

  void _showSecurityChecklistDialog() {
    showDialog(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Security Checklist'),
          content: SizedBox(
            width: 420,
            child: FutureBuilder<List<SecurityChecklistItem>>(
              future: SecurityChecklist.run(),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final items = snapshot.data ?? const <SecurityChecklistItem>[];
                if (items.isEmpty) {
                  return const Text('No checklist data available.');
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: items.map((item) {
                    final color = item.ok ? AppColors.accentGreen : AppColors.accentRed;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: color.withOpacity(0.30)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            item.ok ? Icons.check_circle_rounded : Icons.error_rounded,
                            color: color,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.status,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurface.withOpacity(0.75),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildError(ColorScheme cs, bool isDark) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _isOnline
                ? Icons.cloud_off_rounded
                : Icons.wifi_off_rounded,
            size: 48,
            color: _isOnline
                ? AppColors.accentRed.withOpacity(0.5)
                : const Color(0xFFF59E0B).withOpacity(0.6),
          ),
          const SizedBox(height: 16),
          Text(
            _isOnline
                ? 'Could not load account info'
                : 'No cached data available',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: cs.onSurface.withOpacity(0.5),
            ),
            textAlign: TextAlign.center,
          ),
          if (!_isOnline) ...[
            const SizedBox(height: 8),
            Text(
              'Open this page while online first\nto cache your account info.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13,
                  color: cs.onSurface.withOpacity(0.4)),
            ),
          ],
          const SizedBox(height: 20),
          if (_isOnline)
            ElevatedButton.icon(
              onPressed: _loadAccountInfo,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Try Again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
        ],
      ),
    ),
  );

  Widget _buildSectionLabel(String label, ColorScheme cs) => Padding(
    padding: const EdgeInsets.only(left: 2),
    child: Row(children: [
      Container(
        width: 3, height: 14,
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 8),
      Text(label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: cs.onSurface.withOpacity(0.45),
            letterSpacing: 0.8,
          )),
    ]),
  );

  Widget _divider(ColorScheme cs) =>
      Divider(height: 1, color: cs.outline.withOpacity(0.08), indent: 58);

  // ── change password ───────────────────────────────────────────────────────

  void _showChangePasswordDialog(ColorScheme cs, bool isDark) {
    final currentCtrl = TextEditingController();
    final newCtrl     = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool ob1 = true, ob2 = true, ob3 = true;
    bool changing = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22)),
          backgroundColor: cs.surface,
          title: Row(children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(Icons.lock_reset_rounded,
                  color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Text('Change Password',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: cs.onSurface,
                  fontSize: 17,
                )),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            _pwField(currentCtrl, 'Current Password', ob1,
                    () => setS(() => ob1 = !ob1), cs, isDark),
            const SizedBox(height: 12),
            _pwField(newCtrl, 'New Password', ob2,
                    () => setS(() => ob2 = !ob2), cs, isDark),
            const SizedBox(height: 12),
            _pwField(confirmCtrl, 'Confirm New Password', ob3,
                    () => setS(() => ob3 = !ob3), cs, isDark),
            const SizedBox(height: 8),
            Text('Minimum 8 characters',
                style: TextStyle(
                    fontSize: 11,
                    color: cs.onSurface.withOpacity(0.4))),
          ]),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          actions: [
            TextButton(
              onPressed: changing ? null : () => Navigator.pop(ctx),
              child: Text('Cancel',
                  style: TextStyle(
                      color: cs.onSurface.withOpacity(0.5))),
            ),
            ElevatedButton(
              onPressed: changing
                  ? null
                  : () async {
                setS(() => changing = true);
                await _changePassword(
                  currentPassword: currentCtrl.text.trim(),
                  newPassword:     newCtrl.text.trim(),
                  confirmPassword: confirmCtrl.text.trim(),
                );
                if (mounted) setS(() => changing = false);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11)),
                elevation: 0,
              ),
              child: changing
                  ? const SizedBox(
                  width: 16, height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
                  : const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    if (currentPassword.isEmpty ||
        newPassword.isEmpty ||
        confirmPassword.isEmpty) {
      _showSnackbar('Please fill in all fields', success: false);
      return;
    }
    if (newPassword != confirmPassword) {
      _showSnackbar('New passwords do not match', success: false);
      return;
    }
    if (newPassword.length < 8) {
      _showSnackbar('Password must be at least 8 characters',
          success: false);
      return;
    }
    try {
      final creds = await Supabase.instance.client
          .from('user_credentials')
          .select('hashed_password')
          .eq('user_type', widget.userType)
          .eq('user_id', widget.userId)
          .maybeSingle();

      if (!mounted) return;

      if (creds == null) {
        _showSnackbar('Account not found.', success: false);
        return;
      }

      final stored = creds['hashed_password'] as String? ?? '';
      final isBcrypt = stored.startsWith(r'$2a$') ||
          stored.startsWith(r'$2b$') ||
          stored.startsWith(r'$2y$');
      final matches = isBcrypt && BCrypt.checkpw(currentPassword, stored);
      if (!matches) {
        _showSnackbar('Current password is incorrect.', success: false);
        return;
      }

      await Supabase.instance.client
          .from('user_credentials')
          .update({
        'hashed_password': BCrypt.hashpw(newPassword, BCrypt.gensalt(logRounds: 12)),
        'updated_at':      DateTime.now().toIso8601String(),
      })
          .eq('user_type', widget.userType)
          .eq('user_id', widget.userId);

      if (!mounted) return;
      Navigator.of(context).pop();
      _showSnackbar('Password updated successfully!', success: true);
    } catch (e) {
      if (!mounted) return;
      _showSnackbar('Error: ${e.toString()}', success: false);
    }
  }

  // ── helpers ───────────────────────────────────────────────────────────────

  Widget _pwField(
      TextEditingController ctrl,
      String label,
      bool obscure,
      VoidCallback onToggle,
      ColorScheme cs,
      bool isDark,
      ) =>
      TextField(
        controller: ctrl,
        obscureText: obscure,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(fontSize: 13),
          prefixIcon: Icon(Icons.lock_outline_rounded,
              color: AppColors.primaryBlue, size: 20),
          suffixIcon: IconButton(
            icon: Icon(
              obscure
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
              color: cs.onSurface.withOpacity(0.4),
              size: 19,
            ),
            onPressed: onToggle,
          ),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12)),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
            BorderSide(color: AppColors.primaryBlue, width: 2),
          ),
          filled: true,
          fillColor: isDark ? cs.surface : const Color(0xFFF5F7FA),
          contentPadding: const EdgeInsets.symmetric(
              horizontal: 16, vertical: 13),
        ),
      );

  void _showSnackbar(String msg,
      {required bool success, bool isWarning = false}) {
    if (!mounted) return;
    final color = isWarning
        ? const Color(0xFFF59E0B)
        : success
        ? AppColors.accentGreen
        : AppColors.accentRed;
    final icon = isWarning
        ? Icons.wifi_off_rounded
        : success
        ? Icons.check_circle_rounded
        : Icons.error_rounded;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(width: 10),
        Expanded(
            child:
            Text(msg, style: const TextStyle(fontSize: 13))),
      ]),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 3),
    ));
  }

  String _initials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  String _formatDate(DateTime dt) =>
      '${dt.day}/${dt.month}/${dt.year}';
}