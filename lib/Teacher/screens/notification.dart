import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/secure_storage_service.dart';
import '../../services/storage_keys.dart';
import '../../../shared/utils/app_colors.dart';
import '../../../shared/widgets/animated_gradient_background.dart';

// ─── Responsive helpers ───────────────────────────────────────────────────────

class _NR {
  static const double mobile = 600;
  static const double desktop = 1200;

  static bool isTablet(BuildContext ctx) {
    final w = MediaQuery.of(ctx).size.width;
    return w >= mobile && w < desktop;
  }

  static bool isDesktop(BuildContext ctx) =>
      MediaQuery.of(ctx).size.width >= desktop;

  static double titleSize(BuildContext ctx) {
    if (isDesktop(ctx)) return 17;
    if (isTablet(ctx)) return 16;
    return 15;
  }
}

// ─── Models ───────────────────────────────────────────────────────────────────

class _NotifItem {
  final String? logId;
  final String eventType;
  final String action;
  final String severity;
  final String? description;
  final String? entityType;
  final DateTime logTime;
  final Map<String, dynamic>? details;

  const _NotifItem({
    this.logId,
    required this.eventType,
    required this.action,
    required this.severity,
    this.description,
    this.entityType,
    required this.logTime,
    this.details,
  });

  String get _groupKey => '$eventType|$action|${description ?? ''}';

  static String _sanitize(String? s) {
    if (s == null || s.isEmpty) return '';
    final cleaned = s.replaceAll(RegExp(r"Instance of '[^']*'"), '').trim();
    return cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  String get displayDescription => _sanitize(description);

  static Map<String, dynamic>? _safeMap(dynamic v) {
    if (v == null) return null;
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return Map<String, dynamic>.from(v);
    return null;
  }

  factory _NotifItem.fromMap(Map<String, dynamic> m) {
    final id = m['id'];
    return _NotifItem(
      logId: id?.toString(),
      eventType: m['event_type'] as String,
      action: m['action'] as String,
      severity: m['severity'] as String? ?? 'info',
      description: m['description'] as String?,
      entityType: m['entity_type'] as String?,
      logTime: DateTime.parse(m['log_time'] as String),
      details: _safeMap(m['details']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': logId,
    'event_type': eventType,
    'action': action,
    'severity': severity,
    'description': description,
    'entity_type': entityType,
    'log_time': logTime.toIso8601String(),
    'details': details,
  };
}

class _GroupedNotif {
  final _NotifItem first;
  final int count;
  final List<DateTime> times;

  _GroupedNotif(this.first, this.count, [List<DateTime>? times])
      : times = times ?? [first.logTime];

  DateTime get logTime => first.logTime;
}

// ─── Offline cache service ────────────────────────────────────────────────────

class _OfflineNotifService {
  static const _dbName = 'notifications_offline.db';
  static const _dbVersion = 1;
  static const _table = 'cached_notifications';

  static Database? _db;

  static Future<Database> get database async {
    _db ??= await _init();
    return _db!;
  }

  static Future<Database> _init() async {
    final path = '${await getDatabasesPath()}/$_dbName';
    final dbKey =
        await SecureStorageService.getOrCreateDbKey(StorageKeys.dbKeyGeneralLocal);
    return openDatabase(
      path,
      password: dbKey,
      version: _dbVersion,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE $_table (
            id          INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id     TEXT    NOT NULL,
            notif_data  TEXT    NOT NULL,
            cached_at   TEXT    NOT NULL
          )
        ''');
        await db.execute(
            'CREATE INDEX idx_notif_user ON $_table (user_id)');
      },
    );
  }

  static Future<void> cache(
      String userId, List<_NotifItem> items) async {
    try {
      final db = await database;
      final batch = db.batch();
      batch.delete(_table,
          where: 'user_id = ?', whereArgs: [userId]);
      final now = DateTime.now().toIso8601String();
      for (final n in items) {
        batch.insert(_table, {
          'user_id': userId,
          'notif_data': jsonEncode(n.toJson()),
          'cached_at': now,
        });
      }
      await batch.commit(noResult: true);
      debugPrint('📦 Cached ${items.length} notifications for $userId');
    } catch (e) {
      debugPrint('⚠️ Failed to cache notifications: $e');
    }
  }

  static Future<List<_NotifItem>?> get(String userId) async {
    try {
      final db = await database;
      final maps = await db.query(
        _table,
        where: 'user_id = ?',
        whereArgs: [userId],
        orderBy: 'id ASC',
      );
      if (maps.isEmpty) return null;
      return maps
          .map((m) => _NotifItem.fromMap(
          jsonDecode(m['notif_data'] as String)
          as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ Error reading cached notifications: $e');
      return null;
    }
  }
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class NotificationsSettingsScreen extends StatefulWidget {
  final String userId;
  final String userType;

  const NotificationsSettingsScreen({
    super.key,
    required this.userId,
    required this.userType,
  });

  @override
  State<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends State<NotificationsSettingsScreen>
    with SingleTickerProviderStateMixin {
  static const _readIdsKey = 'notif_read_ids';
  static const _maxReadIds = 200;

  late AnimationController _controller;
  late Animation<double> _fadeAnimation;

  bool _isLoading = true;
  String? _error;
  List<_NotifItem> _notifications = [];
  String? _eventTypeFilter;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  Set<String> _readIds = {};

  // ── connectivity ────────────────────────────────────────────────────────────
  bool _isOnline = true;
  bool _connectivityResolved = false;
  bool _isFromCache = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  bool _isLoginNotification(_NotifItem n) {
    final et = n.eventType.toLowerCase();
    final action = n.action.toLowerCase();
    return et.contains('authentication') ||
        et.contains('login') ||
        action.contains('login');
  }

  bool _isRelevantNotification(_NotifItem n) {
    final et = n.eventType.toLowerCase();
    final action = n.action.toLowerCase();
    final entity = (n.entityType ?? '').toLowerCase();
    final desc = (n.description ?? '').toLowerCase();
    return _isLoginNotification(n) ||
        et.contains('attendance') ||
        et.contains('session') ||
        et.contains('grade') ||
        action.contains('attendance') ||
        action.contains('grade') ||
        action.contains('alert') ||
        action.contains('notification') ||
        entity.contains('attendance') ||
        entity.contains('grade') ||
        desc.contains('attendance') ||
        desc.contains('grade') ||
        desc.contains('alert');
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        duration: const Duration(milliseconds: 400), vsync: this);
    _fadeAnimation =
        CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _loadReadIds();
    _searchController.addListener(() => setState(
            () => _searchQuery = _searchController.text.trim().toLowerCase()));
    _initConnectivityThenLoad();
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    _searchController.dispose();
    _controller.dispose();
    super.dispose();
  }

  // ── connectivity ────────────────────────────────────────────────────────────

  Future<void> _initConnectivityThenLoad() async {
    final results = await Connectivity().checkConnectivity();
    _applyConnectivity(results);

    _connectivitySub =
        Connectivity().onConnectivityChanged.listen(_applyConnectivity);

    if (mounted) {
      setState(() => _connectivityResolved = true);
      _loadNotifications();
    }
  }

  void _applyConnectivity(List<ConnectivityResult> results) {
    final nowOnline = results.any((r) => r != ConnectivityResult.none);
    if (!mounted) return;
    final wasOffline = !_isOnline;
    setState(() => _isOnline = nowOnline);
    // Came back online — refresh silently
    if (wasOffline && nowOnline && _connectivityResolved) {
      _loadNotifications();
    }
  }

  // ── read IDs ─────────────────────────────────────────────────────────────────

  Future<void> _loadReadIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_readIdsKey);
      if (list != null && mounted) {
        setState(() => _readIds = list.where((e) => e.isNotEmpty).toSet());
      }
    } catch (_) {}
  }

  void _markAsRead(_NotifItem n) {
    if (n.logId == null || n.logId!.isEmpty) return;
    setState(() => _readIds.add(n.logId!));
    SharedPreferences.getInstance().then((prefs) {
      prefs.setStringList(_readIdsKey, _readIds.toList());
    });
  }

  Future<void> _markAllAsRead() async {
    final ids = _notifications
        .where((n) => n.logId != null && n.logId!.isNotEmpty)
        .map((n) => n.logId!)
        .toSet();
    if (ids.isEmpty) return;
    setState(() {
      _readIds.addAll(ids);
      if (_readIds.length > _maxReadIds) {
        _readIds = _readIds.take(_maxReadIds).toSet();
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_readIdsKey, _readIds.toList());
    } catch (_) {}
  }

  // ── data loading ─────────────────────────────────────────────────────────────

  Future<void> _loadNotifications() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    // ── OFFLINE PATH ──────────────────────────────────────────────────────────
    if (!_isOnline) {
      final cached = await _OfflineNotifService.get(widget.userId);
      if (!mounted) return;
      if (cached != null) {
        final relevant = cached.where(_isRelevantNotification).toList();
        setState(() {
          _notifications = relevant;
          _isLoading = false;
          _isFromCache = true;
        });
        _controller.forward(from: 0);
      } else {
        setState(() {
          _notifications = [];
          _isLoading = false;
          _isFromCache = true;
          _error = null; // empty offline — not an error, just no cache yet
        });
      }
      return;
    }

    // ── ONLINE PATH ───────────────────────────────────────────────────────────
    try {
      final data = await Supabase.instance.client
          .from('system_log')
          .select(
          'id, event_type, action, severity, description, entity_type, log_time, details')
          .eq('actor_id', widget.userId)
          .order('log_time', ascending: false)
          .limit(100) as List<dynamic>;

      if (!mounted) return;

      final items = data
          .map((e) => _NotifItem.fromMap(e as Map<String, dynamic>))
          .where(_isRelevantNotification)
          .toList();

      // Cache for offline use
      await _OfflineNotifService.cache(widget.userId, items);

      setState(() {
        _notifications = items;
        _isLoading = false;
        _isFromCache = false;
      });
      _controller.forward(from: 0);
    } catch (e) {
      if (!mounted) return;

      // Network failed — try cache
      final cached = await _OfflineNotifService.get(widget.userId);
      if (!mounted) return;

      if (cached != null) {
        setState(() {
          _notifications = cached;
          _isLoading = false;
          _isFromCache = true;
          _error = null;
        });
        _controller.forward(from: 0);
      } else {
        setState(() {
          _notifications = [];
          _isLoading = false;
          _isFromCache = false;
          _error = 'Could not load notifications.';
        });
      }
    }
  }

  // ── filtering ─────────────────────────────────────────────────────────────

  static const Map<String, List<String>> _filterKeywords = {
    'authentication': ['login', 'login_failed', 'authentication'],
    'attendance': ['attendance', 'session', 'scan'],
    'grade': ['grade', 'grades', 'evaluation'],
  };

  List<_NotifItem> get _filteredNotifications {
    var list = _notifications;
    if (_eventTypeFilter != null) {
      final keywords =
          _filterKeywords[_eventTypeFilter!] ?? [_eventTypeFilter!];
      list = list.where((n) {
        final et = n.eventType.toLowerCase();
        final action = n.action.toLowerCase();
        return keywords.any((k) => et.contains(k) || action.contains(k));
      }).toList();
    }
    if (_searchQuery.isNotEmpty) {
      list = list.where((n) {
        final desc = _NotifItem._sanitize(n.description).toLowerCase();
        final action = n.action.toLowerCase();
        final event = n.eventType.toLowerCase();
        final entity = (n.entityType ?? '').toLowerCase();
        return desc.contains(_searchQuery) ||
            action.contains(_searchQuery) ||
            event.contains(_searchQuery) ||
            entity.contains(_searchQuery);
      }).toList();
    }
    return list;
  }

  List<_GroupedNotif> _groupSimilar(List<_NotifItem> list) {
    if (list.isEmpty) return [];
    final groups = <_GroupedNotif>[];
    _NotifItem? prev;
    List<DateTime>? currentTimes;

    bool canGroup(_NotifItem a, _NotifItem b) {
      if (a._groupKey != b._groupKey) return false;
      // Only group within same hour window
      final diff = a.logTime.difference(b.logTime).abs();
      if (diff.inHours >= 1) return false;
      // Cap group size at 5
      if (currentTimes != null && currentTimes.length >= 4) return false;
      return true;
    }

    for (final n in list) {
      if (prev != null && canGroup(prev, n)) {
        currentTimes ??= [prev.logTime];
        currentTimes.add(n.logTime);
      } else {
        if (prev != null) {
          groups.add(
              _GroupedNotif(prev, currentTimes?.length ?? 1, currentTimes));
        }
        prev = n;
        currentTimes = null;
      }
    }
    if (prev != null) {
      groups.add(_GroupedNotif(prev, currentTimes?.length ?? 1, currentTimes));
    }
    return groups;
  }

  // ── detail sheet ─────────────────────────────────────────────────────────────

  void _showInfoSheet(_NotifItem n) {
    final dateStr = '${n.logTime.day}/${n.logTime.month}/${n.logTime.year}';
    final timeStr =
        '${n.logTime.hour.toString().padLeft(2, '0')}:${n.logTime.minute.toString().padLeft(2, '0')}';
    // Capture state fields before entering builder
    final isFromCache = _isFromCache;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final w = MediaQuery.of(ctx).size.width;
        // On tablet/desktop, show as a narrower centred sheet
        final isWide = w >= 600;

        return Center(
          child: Container(
            width: isWide ? 540 : double.infinity,
            margin: isWide
                ? const EdgeInsets.symmetric(horizontal: 40, vertical: 40)
                : EdgeInsets.zero,
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.75),
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            decoration: BoxDecoration(
              color: isDark ? cs.surface : Colors.white,
              borderRadius: isWide
                  ? BorderRadius.circular(24)
                  : const BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.15),
                  blurRadius: 20,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: cs.outline.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primaryBlue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.info_outline_rounded,
                          color: AppColors.primaryBlue, size: 24),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text('Event details',
                          style: GoogleFonts.inter(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface)),
                    ),
                    if (isFromCache)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color:
                              const Color(0xFFF59E0B).withOpacity(0.4)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.wifi_off_rounded,
                                size: 12, color: Color(0xFFF59E0B)),
                            const SizedBox(width: 4),
                            Text('Cached',
                                style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFFF59E0B))),
                          ],
                        ),
                      ),
                  ]),
                  const SizedBox(height: 24),
                  _detailRow('Type', n.eventType, cs),
                  _detailRow('Action', n.action, cs),
                  if (n.entityType != null && n.entityType!.isNotEmpty)
                    _detailRow('Entity', n.entityType!, cs),
                  _detailRow('Severity', n.severity.toUpperCase(), cs),
                  _detailRow('Date', dateStr, cs),
                  _detailRow('Time', timeStr, cs),
                  if (n.displayDescription.isNotEmpty)
                    _detailRow('Description', n.displayDescription, cs),
                  if (n.details != null && n.details!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Extra info',
                        style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface)),
                    const SizedBox(height: 8),
                    ...n.details!.entries
                        .where((e) =>
                    e.value != null &&
                        _formatDetailValue(e.value!).isNotEmpty)
                        .map((e) => _detailRow(
                        e.key, _formatDetailValue(e.value!), cs)),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _formatDetailValue(dynamic v) {
    if (v == null) return '';
    if (v is Map || v is List) {
      try {
        return const JsonEncoder.withIndent('  ').convert(v);
      } catch (_) {
        return '';
      }
    }
    final s = v.toString();
    if (s.startsWith('Instance of ')) return '';
    return _NotifItem._sanitize(s);
  }

  Widget _detailRow(String label, String value, ColorScheme cs) =>
      value.isEmpty
          ? const SizedBox.shrink()
          : Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 90,
              child: Text(label,
                  style: GoogleFonts.inter(
                      fontSize: 12,
                      color: cs.onSurface.withOpacity(0.5),
                      fontWeight: FontWeight.w500)),
            ),
            Expanded(
                child: Text(value,
                    style: GoogleFonts.inter(
                        fontSize: 13, color: cs.onSurface))),
          ],
        ),
      );

  // ── build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = _NR.isDesktop(context);

    return Scaffold(
      backgroundColor: isDark ? colorScheme.surface : const Color(0xFFF5F7FA),
      appBar: _buildAppBar(colorScheme, context),
      body: AnimatedGradientBackground(
        child: Column(
          children: [
            _buildConnectivityBanner(isDark),
            Expanded(
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: isDesktop
                    ? _buildDesktopLayout(context, colorScheme, isDark)
                    : _buildMobileLayout(context, colorScheme, isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── connectivity banner ───────────────────────────────────────────────────

  Widget _buildConnectivityBanner(bool isDark) {
    if (_isOnline && !_isFromCache) return const SizedBox.shrink();
    final isOffline = !_isOnline;
    final color =
    isOffline ? const Color(0xFFF59E0B) : AppColors.primaryBlue;
    final icon =
    isOffline ? Icons.wifi_off_rounded : Icons.cloud_done_rounded;
    final message = isOffline
        ? 'You\'re offline — showing cached notifications'
        : 'Showing cached notifications — refresh when online';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: color,
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600),
            ),
          ),
          if (_isOnline && _isFromCache)
            GestureDetector(
              onTap: _loadNotifications,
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
        ],
      ),
    );
  }

  // ── app bar ───────────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar(
      ColorScheme cs, BuildContext context) {
    final unread = _notifications
        .where((n) => n.logId != null && !_readIds.contains(n.logId))
        .length;

    return AppBar(
      title: Row(
          mainAxisSize: MainAxisSize.min,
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
            Flexible(
              child: Text('Notifications',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                    letterSpacing: -0.3,
                    fontSize: _NR.titleSize(context),
                  )),
            ),
            if (_notifications.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: unread > 0 ? AppColors.accentRed : AppColors.primaryBlue,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  unread > 0 ? '$unread new' : '${_filteredNotifications.length}',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ]),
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
        if (_notifications.isNotEmpty &&
            _readIds.length < _notifications.length)
          TextButton(
            onPressed: _markAllAsRead,
            child: Text('Mark read',
                style: TextStyle(
                    color: AppColors.primaryBlue,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ),
        IconButton(
          icon: Icon(Icons.refresh_rounded,
              color: _isOnline
                  ? AppColors.primaryBlue
                  : cs.onSurface.withOpacity(0.35),
              size: 22),
          onPressed: _isOnline ? _loadNotifications : null,
          tooltip: _isOnline ? 'Refresh' : 'Offline — cannot refresh',
        ),
      ],
    );
  }

  // ── layouts ───────────────────────────────────────────────────────────────

  Widget _buildDesktopLayout(BuildContext context, ColorScheme cs, bool isDark) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left panel: filters
        SizedBox(
          width: 260,
          child: Container(
            margin: const EdgeInsets.fromLTRB(24, 16, 0, 24),
            decoration: BoxDecoration(
              color: isDark ? cs.surface : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: AppColors.primaryBlue.withOpacity(0.1)),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryBlue.withOpacity(0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Filters',
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface.withOpacity(0.5),
                        letterSpacing: 0.8)),
                const SizedBox(height: 12),
                _buildVerticalFilters(cs, isDark),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        // Right panel: list
        Expanded(
          child: _buildBody(context, cs, isDark, isDesktop: true),
        ),
      ],
    );
  }

  Widget _buildMobileLayout(BuildContext context, ColorScheme cs, bool isDark) {
    if (_isLoading) {
      return Center(
          child:
          CircularProgressIndicator(color: AppColors.primaryBlue));
    }
    if (_error != null) return _buildError(cs, isDark);
    if (_notifications.isEmpty) {
      return _isOnline ? _buildEmpty(cs) : _buildEmptyOffline(cs, isDark);
    }
    return _buildContent(context, cs, isDark);
  }

  Widget _buildBody(BuildContext context, ColorScheme cs, bool isDark,
      {required bool isDesktop}) {
    if (_isLoading) {
      return Center(
          child:
          CircularProgressIndicator(color: AppColors.primaryBlue));
    }
    if (_error != null) return _buildError(cs, isDark);
    if (_notifications.isEmpty) {
      return _isOnline ? _buildEmpty(cs) : _buildEmptyOffline(cs, isDark);
    }

    final filtered = _filteredNotifications;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(isDesktop ? 0 : 16, 8,
              isDesktop ? 24 : 16, 0),
          child: _buildSearchField(cs, isDark),
        ),
        Expanded(
          child: filtered.isEmpty
              ? _buildEmptyFiltered(cs)
              : _buildList(context, filtered, cs, isDark,
              hPad: isDesktop ? 0 : 16),
        ),
      ],
    );
  }

  Widget _buildContent(BuildContext context, ColorScheme cs, bool isDark) {
    final filtered = _filteredNotifications;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: _buildSearchField(cs, isDark),
        ),
        _buildHorizontalFilters(cs, isDark),
        Expanded(
          child: filtered.isEmpty
              ? _buildEmptyFiltered(cs)
              : _buildList(context, filtered, cs, isDark),
        ),
      ],
    );
  }

  // ── filter widgets ────────────────────────────────────────────────────────

  Widget _buildSearchField(ColorScheme cs, bool isDark) {
    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        hintText: 'Search notifications...',
        hintStyle: GoogleFonts.inter(
            color: cs.onSurface.withOpacity(0.4), fontSize: 14),
        prefixIcon: Icon(Icons.search_rounded,
            color: AppColors.primaryBlue, size: 20),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
          icon: Icon(Icons.clear_rounded,
              size: 18,
              color: cs.onSurface.withOpacity(0.5)),
          onPressed: () => _searchController.clear(),
        )
            : null,
        filled: true,
        fillColor:
        isDark ? cs.surfaceContainerHighest : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      style: GoogleFonts.inter(fontSize: 14),
    );
  }

  Widget _buildHorizontalFilters(ColorScheme cs, bool isDark) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          _buildFilterChip('All', null, cs, isDark),
          const SizedBox(width: 8),
          _buildFilterChip('Login', 'authentication', cs, isDark),
          const SizedBox(width: 8),
          _buildFilterChip('Attendance', 'attendance', cs, isDark),
          const SizedBox(width: 8),
          _buildFilterChip('Grades', 'grade', cs, isDark),
        ],
      ),
    );
  }

  Widget _buildVerticalFilters(ColorScheme cs, bool isDark) {
    final items = <MapEntry<String, String?>>[
      const MapEntry('All', null),
      const MapEntry('Login', 'authentication'),
      const MapEntry('Attendance', 'attendance'),
      const MapEntry('Grades', 'grade'),
    ];
    return Column(
      children: items.map((e) {
        final selected = _eventTypeFilter == e.value;
        return GestureDetector(
          onTap: () => setState(
                  () => _eventTypeFilter = selected ? null : e.value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient:
              selected ? AppColors.primaryGradient : null,
              color: selected
                  ? null
                  : (isDark
                  ? cs.surfaceContainerHighest
                  : const Color(0xFFF0F3FA)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: selected
                      ? Colors.transparent
                      : AppColors.primaryBlue.withOpacity(0.15)),
            ),
            child: Row(children: [
              Icon(
                _filterIcon(e.value),
                size: 16,
                color: selected
                    ? Colors.white
                    : AppColors.primaryBlue,
              ),
              const SizedBox(width: 10),
              Text(e.key,
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? Colors.white
                          : cs.onSurface)),
            ]),
          ),
        );
      }).toList(),
    );
  }

  IconData _filterIcon(String? type) {
    switch (type) {
      case 'authentication':
        return Icons.lock_outline_rounded;
      case 'attendance':
        return Icons.qr_code_2_rounded;
      case 'grade':
        return Icons.grade_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  Widget _buildFilterChip(
      String label, String? value, ColorScheme cs, bool isDark) {
    final selected = _eventTypeFilter == value;
    return FilterChip(
      label: Text(label,
          style: GoogleFonts.inter(
              fontSize: 12, fontWeight: FontWeight.w600)),
      selected: selected,
      onSelected: (_) =>
          setState(() => _eventTypeFilter = selected ? null : value),
      backgroundColor:
      isDark ? cs.surfaceContainerHighest : Colors.white,
      selectedColor: AppColors.primaryBlue.withOpacity(0.2),
      checkmarkColor: AppColors.primaryBlue,
      side: BorderSide(
          color: selected
              ? AppColors.primaryBlue
              : cs.outline.withOpacity(0.3)),
    );
  }

  // ── list ──────────────────────────────────────────────────────────────────

  Widget _buildList(BuildContext context, List<_NotifItem> items, ColorScheme cs, bool isDark,
      {double hPad = 16}) {
    final grouped = _groupSimilar(items);
    final Map<String, List<_GroupedNotif>> byDate = {};
    for (final g in grouped) {
      final key = _dateLabel(g.logTime);
      byDate.putIfAbsent(key, () => []).add(g);
    }

    return RefreshIndicator(
      color: AppColors.primaryBlue,
      onRefresh: _isOnline
          ? _loadNotifications
          : () async {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text(
              'You\'re offline — connect to refresh'),
          backgroundColor:
          const Color(0xFFF59E0B),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.all(16),
        ));
      },
      child: ListView(
        padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 24),
        children: byDate.entries.map((entry) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding:
                const EdgeInsets.only(top: 8, bottom: 10, left: 2),
                child: Row(children: [
                  Container(
                    width: 3,
                    height: 13,
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(entry.key,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface.withOpacity(0.45),
                        letterSpacing: 0.8,
                      )),
                ]),
              ),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? cs.surface : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryBlue
                          .withOpacity(isDark ? 0.08 : 0.05),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  border: Border.all(
                      color: AppColors.primaryBlue
                          .withOpacity(isDark ? 0.12 : 0.07)),
                ),
                child: Column(
                  children: entry.value.asMap().entries.map((e) {
                    final isLast =
                        e.key == entry.value.length - 1;
                    final g = e.value;
                    final key = g.first.logId ??
                        '${g.first.logTime.millisecondsSinceEpoch}_${e.key}';
                    return Column(children: [
                      Dismissible(
                        key: ValueKey(key),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.accentGreen
                                .withOpacity(0.2),
                            borderRadius:
                            BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisAlignment:
                            MainAxisAlignment.end,
                            children: [
                              Icon(Icons.done_all_rounded,
                                  color: AppColors.accentGreen,
                                  size: 20),
                              const SizedBox(width: 8),
                              Text('Mark read',
                                  style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.accentGreen)),
                            ],
                          ),
                        ),
                        onDismissed: (_) => _markAsRead(g.first),
                        child:
                        _buildNotifTile(g, cs, isDark),
                      ),
                      if (!isLast)
                        Divider(
                            height: 1,
                            color: cs.outline.withOpacity(0.08),
                            indent: 62),
                    ]);
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildNotifTile(
      _GroupedNotif g, ColorScheme cs, bool isDark) {
    final n = g.first;
    final isRead =
        n.logId != null && _readIds.contains(n.logId);
    final color = n.severity == 'error'
        ? AppColors.accentRed
        : n.severity == 'warning'
        ? AppColors.secondaryOrange
        : n.eventType.contains('attendance') ||
        n.eventType.contains('session')
        ? AppColors.accentGreen
        : n.eventType.contains('grade')
        ? AppColors.accentPurple
        : n.eventType.contains('enrollment')
        ? AppColors.accentCyan
        : AppColors.primaryBlue;

    final icon = n.severity == 'error'
        ? Icons.error_outline_rounded
        : n.severity == 'warning'
        ? Icons.warning_amber_rounded
        : n.eventType.contains('attendance') ||
        n.eventType.contains('session')
        ? Icons.qr_code_2_rounded
        : n.eventType.contains('grade')
        ? Icons.grade_rounded
        : n.eventType.contains('enrollment')
        ? Icons.group_add_rounded
        : Icons.notifications_rounded;

    String description = n.displayDescription;
    if (g.count > 1) {
      description = description.isEmpty
          ? '${g.count} times'
          : '$description · ${g.count} times';
    }

    return Opacity(
      opacity: isRead ? 0.65 : 1,
      child: InkWell(
        onTap: () {
          _markAsRead(n);
          _showInfoSheet(n);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: 14, vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: color
                      .withOpacity(isDark ? 0.18 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                        mainAxisSize: MainAxisSize.max,
                        children: [
                          Expanded(
                            child: Text(n.action,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: cs.onSurface,
                                  height: 1.3,
                                )),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.12),
                              borderRadius:
                              BorderRadius.circular(6),
                            ),
                            child: Text(
                                n.severity.toUpperCase(),
                                style: GoogleFonts.inter(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: color,
                                  letterSpacing: 0.5,
                                )),
                          ),
                        ]),
                    const SizedBox(height: 3),
                    Text(
                      n.entityType != null
                          ? '${n.eventType} · ${n.entityType}'
                          : n.eventType,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: cs.onSurface.withOpacity(0.5),
                      ),
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color:
                            cs.onSurface.withOpacity(0.6),
                            height: 1.45,
                          )),
                    ],
                    const SizedBox(height: 5),
                    Row(children: [
                      Text(_timeLabel(g.logTime),
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            color:
                            cs.onSurface.withOpacity(0.35),
                          )),
                      if (_isFromCache) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.cloud_off_rounded,
                            size: 10,
                            color: const Color(0xFFF59E0B)
                                .withOpacity(0.7)),
                      ],
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Material(
                color:
                AppColors.primaryBlue.withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  onTap: () => _showInfoSheet(n),
                  borderRadius: BorderRadius.circular(8),
                  splashColor:
                  AppColors.primaryBlue.withOpacity(0.2),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(Icons.visibility_outlined,
                        size: 16,
                        color: AppColors.primaryBlue),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── empty / error states ──────────────────────────────────────────────────

  Widget _buildEmptyFiltered(ColorScheme cs) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.filter_list_off_rounded,
            size: 48,
            color: cs.onSurface.withOpacity(0.3)),
        const SizedBox(height: 16),
        Text('No matching notifications',
            style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: cs.onSurface.withOpacity(0.5))),
        const SizedBox(height: 4),
        Text('Try a different filter or search',
            style: GoogleFonts.inter(
                fontSize: 13,
                color: cs.onSurface.withOpacity(0.4))),
      ],
    ),
  );

  Widget _buildEmpty(ColorScheme cs) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withOpacity(0.08),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.notifications_off_rounded,
              size: 48,
              color: AppColors.primaryBlue.withOpacity(0.4)),
        ),
        const SizedBox(height: 20),
        Text('No notifications yet',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: cs.onSurface.withOpacity(0.4),
            )),
        const SizedBox(height: 6),
        Text('Your activity will appear here',
            style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withOpacity(0.3))),
      ],
    ),
  );

  Widget _buildEmptyOffline(ColorScheme cs, bool isDark) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.wifi_off_rounded,
                size: 48, color: Color(0xFFF59E0B)),
          ),
          const SizedBox(height: 20),
          Text('No cached notifications',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: cs.onSurface.withOpacity(0.5),
              )),
          const SizedBox(height: 8),
          Text(
            'Open this screen while online first\nto cache your notifications.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withOpacity(0.4)),
          ),
        ],
      ),
    ),
  );

  Widget _buildError(ColorScheme cs, bool isDark) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.cloud_off_rounded,
              size: 48,
              color: AppColors.accentRed.withOpacity(0.5)),
          const SizedBox(height: 16),
          Text('Could not load notifications',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: cs.onSurface.withOpacity(0.5),
              )),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _isOnline ? _loadNotifications : null,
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

  // ── date/time labels ──────────────────────────────────────────────────────

  String _dateLabel(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(dt.year, dt.month, dt.day);
    if (d == today) return 'TODAY';
    if (d == today.subtract(const Duration(days: 1))) return 'YESTERDAY';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  String _timeLabel(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}