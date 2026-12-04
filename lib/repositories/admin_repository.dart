import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/admin_models.dart';
import '../models/category_model.dart';
import '../models/story_model.dart';
import '../core/cache/cover_cache.dart';
import '../core/cache/story_offline_cache.dart';
import '../core/services/storage_cleanup.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository();
});

/// Runs the retention purge RPC. Injectable so purge behaviour (single-flight,
/// cooldown, failure classification) can be verified without a Supabase client.
typedef PurgeRpcRunner = Future<dynamic> Function();

/// Stable categories for a failed retention purge attempt.
enum PurgeFailureKind {
  permissionDenied,
  rpcUnavailable,
  network,
  database,
  unknown,
}

/// Repository handling all Curator / Admin CMS data operations.
/// Ref: docs/technical/DATABASE_AND_API.md
class AdminRepository {
  /// Minimum gap between purge attempts, counted from the start of an attempt
  /// and applied to successes and failures alike.
  static const Duration purgeCooldown = Duration(minutes: 10);

  /// Hard cap for the purge RPC so CMS loading never waits on it indefinitely.
  static const Duration purgeTimeout = Duration(seconds: 5);

  final SupabaseClient? _customClient;

  /// Test seam: overrides the RPC call. Production uses the Supabase client.
  final PurgeRpcRunner? purgeRpc;

  /// Test seam: overrides `DateTime.now()` for cooldown arithmetic.
  final DateTime Function() _clock;

  Future<int>? _purgeInFlight;
  DateTime? _lastPurgeAttempt;

  AdminRepository({
    SupabaseClient? supabase,
    this.purgeRpc,
    DateTime Function()? clock,
  }) : _customClient = supabase,
       _clock = clock ?? DateTime.now;

  SupabaseClient? get _supabase {
    if (_customClient != null) return _customClient;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  // Local fallback storage for interactive testing or RLS fallback
  final List<AdminReportModel> _localReports = [];
  final List<CategoryModel> _localCategories = [];
  final List<CuratorAuditLogModel> _localAuditLogs = [];
  final List<AdminAuthorModel> _localAuthors = [];
  final List<StoryModel> _localStories = [];

  void _ensureMockDataSeeded() {
    if (_localReports.isEmpty) _seedMockReports();
    if (_localCategories.isEmpty) _seedMockCategories();
    if (_localAuditLogs.isEmpty) _seedMockAuditLogs();
    if (_localAuthors.isEmpty) _seedMockAuthors();
    if (_localStories.isEmpty) _seedMockStories();
  }

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  bool _isValidUuid(String str) {
    return _uuidRegex.hasMatch(str.trim());
  }

  /// Fetches comprehensive platform metrics concurrently
  Future<AdminStatsModel> getStats({bool triggerPurge = false}) async {
    final client = _supabase;
    if (client == null) {
      _ensureMockDataSeeded();
      final totalStories = _localStories
          .where((s) => s.deletedAt == null && s.status != 'draft')
          .length;
      final publishedStories = _localStories
          .where((s) => s.deletedAt == null && s.status == 'published')
          .length;
      final moderatedStories = _localStories
          .where((s) => s.deletedAt == null && s.status == 'moderated')
          .length;
      const draftStories =
          0; // Admin and curators must never know author private drafts
      final deletedStories = _localStories
          .where((s) => s.deletedAt != null && s.deletedByCurator)
          .length;
      final pendingReports = _localReports
          .where((r) => r.status == 'pending')
          .length;
      final totalReports = _localReports.length;
      final totalAuthors = _localAuthors.length;
      final totalCurators = _localAuthors
          .where((a) => a.role == 'curator' || a.role == 'admin')
          .length;
      final totalCategories = _localCategories.length;

      return AdminStatsModel(
        totalStories: totalStories,
        publishedStories: publishedStories,
        moderatedStories: moderatedStories,
        draftStories: draftStories,
        deletedStories: deletedStories,
        pendingReports: pendingReports,
        totalReports: totalReports,
        totalAuthors: totalAuthors,
        totalCurators: totalCurators,
        totalCategories: totalCategories,
      );
    }

    int totalStories = 0;
    int publishedStories = 0;
    int moderatedStories = 0;
    int draftStories = 0;
    int deletedStories = 0;
    int pendingReports = 0;
    int totalReports = 0;
    int totalAuthors = 0;
    int totalCurators = 0;
    int totalCategories = 0;

    // Retention purge is admin-only and requested explicitly by the caller.
    // It is single-flight, cooldown limited, self-timed and never throws, so
    // awaiting it cannot block or fail the metrics queries below.
    if (triggerPurge) {
      await purgeExpiredDeletedStories();
    }

    // Execute all 5 metrics queries in parallel to minimize network latency
    final results = await Future.wait([
      client
          .from('stories')
          .select('id, status')
          .isFilter('deleted_at', null)
          .neq('status', 'draft')
          .then((v) => v as List)
          .catchError((e) {
            debugPrint('AdminRepository.getStats stories query fallback: $e');
            return <dynamic>[];
          }),
      client
          .from('stories')
          .select('id')
          .not('deleted_at', 'is', null)
          .eq('deleted_by_curator', true)
          .then((v) => v as List)
          .catchError((e) {
            debugPrint(
              'AdminRepository.getStats deleted stories query fallback: $e',
            );
            return <dynamic>[];
          }),
      client
          .from('reports')
          .select('id, status')
          .then((v) => v as List)
          .catchError((e) {
            debugPrint('AdminRepository.getStats reports query fallback: $e');
            return <dynamic>[];
          }),
      client
          .from('profiles')
          .select('id, role')
          .then((v) => v as List)
          .catchError((e) {
            debugPrint('AdminRepository.getStats profiles query fallback: $e');
            return <dynamic>[];
          }),
      client.from('categories').select('id').then((v) => v as List).catchError((
        e,
      ) {
        debugPrint('AdminRepository.getStats categories query fallback: $e');
        return <dynamic>[];
      }),
    ]);

    // 1. Stories breakdown (strictly public and moderated; drafts never exposed)
    final storiesRes = results[0];
    totalStories = storiesRes.length;
    for (final item in storiesRes) {
      final s = item['status'] as String? ?? 'published';
      if (s == 'published') publishedStories++;
      if (s == 'moderated') moderatedStories++;
    }
    draftStories = 0;

    // 2. Deleted stories in 14-day retention (strictly curator-quarantined moderation scrolls)
    deletedStories = results[1].length;

    // 3. Reports breakdown
    final reportsRes = results[2];
    totalReports = reportsRes.length;
    for (final item in reportsRes) {
      final s = item['status'] as String? ?? 'pending';
      if (s == 'pending') pendingReports++;
    }

    // 4. Authors & Curators breakdown
    final authorsRes = results[3];
    totalAuthors = authorsRes.length;
    for (final item in authorsRes) {
      final r = item['role'] as String? ?? 'user';
      if (r == 'curator' || r == 'admin') {
        totalCurators++;
      }
    }

    // 5. Categories count
    totalCategories = results[4].length;

    return AdminStatsModel(
      totalStories: totalStories,
      publishedStories: publishedStories,
      moderatedStories: moderatedStories,
      draftStories: draftStories,
      deletedStories: deletedStories,
      pendingReports: pendingReports,
      totalReports: totalReports,
      totalAuthors: totalAuthors,
      totalCurators: totalCurators,
      totalCategories: totalCategories,
    );
  }

  /// Records an audit log for an action performed by a curator or administrator
  Future<void> recordAuditLog({
    required String action,
    required String targetType,
    String? targetId,
    String? targetTitle,
    String? details,
  }) async {
    final client = _supabase;
    final currentUser = client?.auth.currentUser;
    String curatorName = 'Curator';

    if (client != null && currentUser != null) {
      try {
        final profileRes = await client
            .from('profiles')
            .select('pen_name')
            .eq('id', currentUser.id)
            .maybeSingle();
        if (profileRes != null && profileRes['pen_name'] != null) {
          curatorName = profileRes['pen_name'] as String;
        }
      } catch (_) {}
    }

    final newLog = CuratorAuditLogModel(
      id: 'log-${DateTime.now().millisecondsSinceEpoch}',
      curatorId: currentUser?.id ?? 'system',
      curatorName: curatorName,
      action: action,
      targetType: targetType,
      targetId: targetId,
      targetTitle: targetTitle,
      details: details,
      createdAt: DateTime.now(),
    );

    // Keep in local cache
    _localAuditLogs.removeWhere((l) => l.id == newLog.id);
    _localAuditLogs.insert(0, newLog);

    if (client == null || currentUser == null) return;

    try {
      // Actor identity is derived by the database RPC from auth.uid(). Never
      // fall back to a client insert that can forge curator_id/curator_name.
      await client.rpc(
        'record_audit_log_admin',
        params: {
          'p_action': action,
          'p_target_type': targetType,
          'p_target_id': targetId,
          'p_target_title': targetTitle,
          'p_details': details,
        },
      );
      debugPrint('AdminRepository.recordAuditLog RPC succeeded');
    } catch (e) {
      debugPrint('AdminRepository.recordAuditLog fallback to local: $e');
    }
  }

  /// Sends a moderation warning through the role-guarded database RPC.
  Future<void> sendUserWarning({
    required String targetUserId,
    required String targetType,
    required String message,
    String? storyId,
    String? targetTitle,
  }) async {
    final client = _supabase;
    if (client == null) throw StateError('Supabase is unavailable');
    await client.rpc(
      'send_user_warning',
      params: {
        'p_target_user_id': targetUserId,
        'p_target_type': targetType,
        'p_story_id': storyId,
        'p_message': message,
      },
    );
    await recordAuditLog(
      action: 'warn_user',
      targetType: targetType,
      targetId: storyId ?? targetUserId,
      targetTitle: targetTitle,
      details: message,
    );
  }

  /// Fetches audit logs for supervisory tracking
  Future<List<CuratorAuditLogModel>> getAuditLogs({
    String? actionFilter,
    String? targetTypeFilter,
  }) async {
    final client = _supabase;
    if (client == null) {
      if (_localAuditLogs.isEmpty) _seedMockAuditLogs();
      return _filterAuditLogs(_localAuditLogs, actionFilter, targetTypeFilter);
    }

    try {
      // Direct select * prevents PostgREST relationship schema cache failures
      var filterBuilder = client.from('curator_audit_logs').select('*');

      if (actionFilter != null && actionFilter != 'all') {
        filterBuilder = filterBuilder.eq('action', actionFilter);
      }
      if (targetTypeFilter != null && targetTypeFilter != 'all') {
        filterBuilder = filterBuilder.eq('target_type', targetTypeFilter);
      }

      final response = await filterBuilder
          .order('created_at', ascending: false)
          .limit(100);
      final logs = (response as List)
          .map(
            (item) =>
                CuratorAuditLogModel.fromMap(item as Map<String, dynamic>),
          )
          .toList();

      if (logs.isNotEmpty) {
        for (final l in logs) {
          if (!_localAuditLogs.any((x) => x.id == l.id)) {
            _localAuditLogs.add(l);
          }
        }
        return logs;
      }

      if (_localAuditLogs.isNotEmpty) {
        return _filterAuditLogs(
          _localAuditLogs,
          actionFilter,
          targetTypeFilter,
        );
      }

      return logs;
    } catch (e) {
      debugPrint('AdminRepository.getAuditLogs error: $e');
      if (_localAuditLogs.isNotEmpty) {
        return _filterAuditLogs(
          _localAuditLogs,
          actionFilter,
          targetTypeFilter,
        );
      }
      return [];
    }
  }

  List<CuratorAuditLogModel> _filterAuditLogs(
    List<CuratorAuditLogModel> list,
    String? actionFilter,
    String? targetTypeFilter,
  ) {
    return list.where((log) {
      if (actionFilter != null &&
          actionFilter != 'all' &&
          log.action != actionFilter) {
        return false;
      }
      if (targetTypeFilter != null &&
          targetTypeFilter != 'all' &&
          log.targetType != targetTypeFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  /// Updates an author's role (e.g. appoint as 'curator' or demote to 'user')
  Future<void> updateAuthorRole({
    required String authorId,
    required String newRole,
    required String authorPenName,
  }) async {
    // 1. Update in local cache if present
    for (int i = 0; i < _localAuthors.length; i++) {
      if (_localAuthors[i].id == authorId) {
        _localAuthors[i] = _localAuthors[i].copyWith(role: newRole);
      }
    }

    final client = _supabase;
    if (client != null && _isValidUuid(authorId)) {
      try {
        // Role changes must pass through the database function's admin check.
        await client.rpc(
          'set_user_role',
          params: {'target_user_id': authorId, 'target_role': newRole},
        );
      } catch (e) {
        debugPrint('AdminRepository.updateAuthorRole error: $e');
        rethrow;
      }
    }

    String actionLabel = 'assign_curator';
    if (newRole == 'user') actionLabel = 'demote_curator';
    if (newRole == 'admin') actionLabel = 'assign_admin';

    await recordAuditLog(
      action: actionLabel,
      targetType: 'user',
      targetId: authorId,
      targetTitle: authorPenName,
      details: 'Role updated to $newRole',
    );
  }

  /// Fetches moderation reports with joined story data
  Future<List<AdminReportModel>> getReports({String? statusFilter}) async {
    final client = _supabase;
    if (client == null) {
      if (_localReports.isEmpty) {
        _seedMockReports();
      }
      return _localReports
          .where(
            (r) =>
                statusFilter == null ||
                statusFilter == 'all' ||
                r.status == statusFilter,
          )
          .toList();
    }

    try {
      List<dynamic> responseList = [];
      try {
        var filterBuilder = client
            .from('reports')
            .select(
              '*, stories:story_id(id, title, content, status, is_anonymous, user_id, deleted_at, deleted_by_curator)',
            );

        if (statusFilter != null && statusFilter != 'all') {
          filterBuilder = filterBuilder.eq('status', statusFilter);
        }

        final response = await filterBuilder.order(
          'created_at',
          ascending: false,
        );
        responseList = response as List;
      } catch (storiesJoinErr) {
        debugPrint(
          '[AdminRepository.getReports] Stories join notice: $storiesJoinErr, fallback to direct select',
        );
        var fallbackBuilder = client.from('reports').select('*');

        if (statusFilter != null && statusFilter != 'all') {
          fallbackBuilder = fallbackBuilder.eq('status', statusFilter);
        }

        final response = await fallbackBuilder.order(
          'created_at',
          ascending: false,
        );
        responseList = response as List;
      }

      // Resolve account pen names for moderation, including anonymous stories.
      final storyOwnerIds = <String>{};
      for (final item in responseList) {
        final m = item as Map<String, dynamic>;
        if (m['stories'] != null && m['stories'] is Map) {
          final s = m['stories'] as Map<String, dynamic>;
          if (s['user_id'] != null) {
            storyOwnerIds.add(s['user_id'] as String);
          }
        }
      }

      final penNames = <String, String>{};
      if (storyOwnerIds.isNotEmpty) {
        try {
          final profilesRes = await client
              .from('profiles')
              .select('id, pen_name')
              .inFilter('id', storyOwnerIds.toList());
          for (final p in profilesRes as List) {
            final m = p as Map<String, dynamic>;
            final id = m['id'] as String?;
            if (id != null && m['pen_name'] != null) {
              penNames[id] = m['pen_name'] as String;
            }
          }
        } catch (_) {}
      }

      final reports = <AdminReportModel>[];
      for (final item in responseList) {
        final map = item as Map<String, dynamic>;
        final report = AdminReportModel.fromMap(map);
        // Keep the public author label anonymous while exposing the account name
        // only through this admin-only report model and CMS surface.
        if (map['stories'] is Map) {
          final s = map['stories'] as Map<String, dynamic>;
          final uid = s['user_id'] as String?;
          if (uid != null) {
            final name = penNames[uid] ?? uid;
            if (report.isStoryAnonymous) {
              reports.add(report.copyWith(moderationAuthorName: name));
              continue;
            }
            if (penNames.containsKey(uid)) {
              reports.add(report.copyWith(storyAuthor: name));
              continue;
            }
          }
        }
        reports.add(report);
      }

      return reports;
    } catch (e) {
      debugPrint('AdminRepository.getReports error: $e');
      return [];
    }
  }

  /// Updates report status ('reviewed' | 'dismissed' | 'pending')
  Future<void> updateReportStatus(
    String reportId,
    String newStatus, {
    String? storyTitle,
  }) async {
    // Update local cache
    final idx = _localReports.indexWhere((r) => r.id == reportId);
    if (idx != -1) {
      _localReports[idx] = _localReports[idx].copyWith(status: newStatus);
    }

    final client = _supabase;
    if (client != null && _isValidUuid(reportId)) {
      try {
        await client.rpc(
          'update_report_status_admin',
          params: {'target_report_id': reportId, 'new_status': newStatus},
        );
      } catch (e) {
        debugPrint('AdminRepository.updateReportStatus error: $e');
        rethrow;
      }
    }

    await recordAuditLog(
      action: newStatus == 'reviewed' ? 'review_report' : 'dismiss_report',
      targetType: 'report',
      targetId: reportId,
      targetTitle: storyTitle,
      details: 'Report status marked as $newStatus',
    );
  }

  /// Sets story status to 'moderated' (hidden from public feed) or restores it to 'published'
  Future<void> moderateStory(
    String storyId, {
    bool unmoderate = false,
    String? storyTitle,
  }) async {
    final newStatus = unmoderate ? 'published' : 'moderated';

    // Update in local reports cache
    for (int i = 0; i < _localReports.length; i++) {
      if (_localReports[i].storyId == storyId) {
        _localReports[i] = _localReports[i].copyWith(storyStatus: newStatus);
      }
    }

    // Update in local stories cache
    for (int i = 0; i < _localStories.length; i++) {
      if (_localStories[i].id == storyId) {
        _localStories[i] = _localStories[i].copyWith(status: newStatus);
      }
    }

    final client = _supabase;
    if (client != null && _isValidUuid(storyId)) {
      try {
        await client.rpc(
          'moderate_story_admin',
          params: {'target_story_id': storyId, 'new_status': newStatus},
        );
        debugPrint('AdminRepository.moderateStory RPC succeeded');
      } catch (e) {
        debugPrint('AdminRepository.moderateStory error: $e');
        rethrow;
      }
    }

    await recordAuditLog(
      action: unmoderate ? 'restore_story' : 'moderate_story',
      targetType: 'story',
      targetId: storyId,
      targetTitle: storyTitle,
      details: unmoderate
          ? 'Scroll restored to public sanctuary'
          : 'Scroll veiled under moderation shelter',
    );
  }

  /// Soft deletes a story into 14-day retention trash (by curator/admin)
  Future<void> softDeleteStory(String storyId, {String? storyTitle}) async {
    // Update local stories cache
    for (int i = 0; i < _localStories.length; i++) {
      if (_localStories[i].id == storyId) {
        _localStories[i] = _localStories[i].copyWith(
          deletedAt: DateTime.now(),
          deletedByCurator: true,
        );
      }
    }

    // Update local reports cache
    for (int i = 0; i < _localReports.length; i++) {
      if (_localReports[i].storyId == storyId) {
        _localReports[i] = _localReports[i].copyWith(
          storyDeletedAt: DateTime.now(),
          storyDeletedByCurator: true,
        );
      }
    }

    final client = _supabase;
    if (client != null) {
      try {
        await client.rpc(
          'soft_delete_story_admin',
          params: {'target_story_id': storyId},
        );
        debugPrint('AdminRepository.softDeleteStory RPC succeeded');
      } catch (e) {
        debugPrint('AdminRepository.softDeleteStory error: $e');
        rethrow;
      }
    }

    await recordAuditLog(
      action: 'delete_story',
      targetType: 'story',
      targetId: storyId,
      targetTitle: storyTitle,
      details: 'Scroll moved to 14-day retention trash by curator/admin',
    );
  }

  /// Restores a soft-deleted story from 14-day trash back to public sanctuary
  Future<void> restoreStory(String storyId, {String? storyTitle}) async {
    // Update local stories cache
    for (int i = 0; i < _localStories.length; i++) {
      if (_localStories[i].id == storyId) {
        _localStories[i] = _localStories[i].copyWith(
          clearDeletedAt: true,
          deletedByCurator: false,
        );
      }
    }

    // Update local reports cache
    for (int i = 0; i < _localReports.length; i++) {
      if (_localReports[i].storyId == storyId) {
        _localReports[i] = _localReports[i].copyWith(
          clearStoryDeletedAt: true,
          storyDeletedByCurator: false,
        );
      }
    }

    final client = _supabase;
    if (client != null) {
      try {
        await client.rpc(
          'restore_story_admin',
          params: {'target_story_id': storyId},
        );
        debugPrint('AdminRepository.restoreStory RPC succeeded');
      } catch (e) {
        debugPrint('AdminRepository.restoreStory error: $e');
        rethrow;
      }
    }

    await recordAuditLog(
      action: 'restore_story',
      targetType: 'story',
      targetId: storyId,
      targetTitle: storyTitle,
      details: 'Scroll restored to sanctuary from 14-day retention',
    );
  }

  /// Permanently deletes a story from the sanctuary database (admin/curator override)
  Future<void> permanentlyDeleteStory(
    String storyId, {
    String? storyTitle,
  }) async {
    // Evict from caches immediately
    StoryOfflineCache.removeStory(storyId);
    CoverCache.remove(storyId);

    // Update local stories cache
    _localStories.removeWhere((s) => s.id == storyId);

    final client = _supabase;
    if (client != null) {
      try {
        await client.rpc(
          'hard_delete_story_admin',
          params: {'target_story_id': storyId},
        );
        debugPrint('AdminRepository.permanentlyDeleteStory RPC succeeded');
      } catch (e) {
        debugPrint('AdminRepository.permanentlyDeleteStory error: $e');
        rethrow;
      }
    }

    await recordAuditLog(
      action: 'permanent_delete_story',
      targetType: 'story',
      targetId: storyId,
      targetTitle: storyTitle,
      details: 'Scroll permanently purged from sanctuary database',
    );
  }

  /// Automatically purges stories whose 14-day retention grace period has elapsed.
  ///
  /// Platform-wide and irreversible, so only callers that verified an `admin`
  /// role (see [canTriggerPurge]) may invoke it; the SQL gate in
  /// `supabase/harden_purge_rpc_admin_only.sql` enforces the same rule server
  /// side. Attempts are single-flight and rate limited by [purgeCooldown], and
  /// every failure is logged then swallowed so CMS loading is never affected.
  /// There is deliberately no direct-DELETE fallback: client DELETEs are bound
  /// by the `stories` RLS policy (`auth.uid() = user_id`), use the device clock,
  /// and would hide a missing or misconfigured RPC.
  Future<int> purgeExpiredDeletedStories() {
    final runner = purgeRpc ?? _defaultPurgeRpc();
    if (runner == null) return Future<int>.value(0);

    // Single-flight first: heartbeat, realtime and refresh share one RPC.
    final inFlight = _purgeInFlight;
    if (inFlight != null) return inFlight;

    final now = _clock();
    if (isPurgeCoolingDown(lastAttempt: _lastPurgeAttempt, now: now)) {
      return Future<int>.value(0);
    }

    // Record the attempt before awaiting so failures are also rate limited.
    _lastPurgeAttempt = now;

    late final Future<int> attempt;
    attempt = _executePurge(runner).whenComplete(() {
      if (identical(_purgeInFlight, attempt)) _purgeInFlight = null;
    });
    _purgeInFlight = attempt;
    return attempt;
  }

  PurgeRpcRunner? _defaultPurgeRpc() {
    final client = _supabase;
    if (client == null) return null;
    return () async => await client.rpc('cleanup_expired_deleted_stories');
  }

  Future<int> _executePurge(PurgeRpcRunner runner) async {
    try {
      final res = await runner().timeout(purgeTimeout);
      final purged = res is Map ? res['purged_count'] : null;
      if (purged is num) {
        final count = purged.toInt();
        // The SQL purge cannot touch the storage bucket, so it hands back the
        // cover URLs it removed. Delete those objects here while the admin is
        // online; a failure is logged and never blocks the purge itself.
        final coverUrls = res is Map ? res['cover_urls'] : null;
        if (coverUrls is List && coverUrls.isNotEmpty) {
          await WrittleStorageCleanup.removeAll(
            _supabase,
            coverUrls.whereType<String>(),
          );
        }
        // Also sweep files that were orphaned before storage cleanup existed.
        // This is best-effort and never affects the purge result.
        await _cleanupOrphanedStoryStorage();
        if (count > 0) {
          debugPrint(
            '[AdminRepository] Purged $count stories past the 14-day retention window.',
          );
        }
        return count;
      }
      debugPrint(
        '[AdminRepository] Purge RPC returned an unexpected payload; no rows purged.',
      );
      return 0;
    } catch (e) {
      final kind = classifyPurgeFailure(e);
      debugPrint(
        '[AdminRepository] Purge skipped (${kind.name}): ${_purgeFailureHint(kind)}',
      );
      return 0;
    }
  }

  /// Removes story_covers objects that no story cover or profile avatar points
  /// at. The server audit is admin-gated; failures stay in the log because a
  /// storage sweep must never break the retention purge or CMS loading.
  Future<void> _cleanupOrphanedStoryStorage() async {
    final client = _supabase;
    if (client == null) return;
    try {
      final response = await client
          .rpc('list_orphaned_story_storage')
          .timeout(purgeTimeout);
      final paths = response is List
          ? response.whereType<String>()
          : const <String>[];
      if (paths.isNotEmpty) {
        await WrittleStorageCleanup.removePaths(client, paths);
        debugPrint(
          '[AdminRepository] Removed ${paths.length} orphaned storage files.',
        );
      }
    } catch (e) {
      debugPrint('[AdminRepository] Orphan storage sweep skipped: $e');
    }
  }

  static String _purgeFailureHint(PurgeFailureKind kind) {
    switch (kind) {
      case PurgeFailureKind.permissionDenied:
        return 'caller is not a platform administrator';
      case PurgeFailureKind.rpcUnavailable:
        return 'purge RPC missing, apply supabase/harden_purge_rpc_admin_only.sql';
      case PurgeFailureKind.network:
        return 'transient network failure, retry after cooldown';
      case PurgeFailureKind.database:
        return 'database rejected the purge';
      case PurgeFailureKind.unknown:
        return 'unexpected failure';
    }
  }

  /// The global retention purge is reserved for platform administrators.
  /// Curators keep their per-item moderation powers but never trigger this.
  static bool canTriggerPurge(String? role) => role == 'admin';

  /// True while the previous attempt is still inside [purgeCooldown].
  ///
  /// A clock that moved backwards never locks the purge out permanently.
  @visibleForTesting
  static bool isPurgeCoolingDown({
    required DateTime? lastAttempt,
    required DateTime now,
    Duration window = purgeCooldown,
  }) {
    if (lastAttempt == null) return false;
    final elapsed = now.difference(lastAttempt);
    if (elapsed.isNegative) return false;
    return elapsed < window;
  }

  /// Maps purge failures onto stable categories for logging and quiet handling.
  @visibleForTesting
  static PurgeFailureKind classifyPurgeFailure(Object error) {
    if (error is PostgrestException) {
      if (error.code == '42501') return PurgeFailureKind.permissionDenied;
      if (error.code == 'PGRST202' ||
          error.message.contains('Could not find the function')) {
        return PurgeFailureKind.rpcUnavailable;
      }
      return PurgeFailureKind.database;
    }
    if (error is TimeoutException) return PurgeFailureKind.network;
    final message = error.toString();
    if (message.contains('SocketException') ||
        message.contains('ClientException') ||
        message.contains('Failed host lookup') ||
        message.contains('Connection closed')) {
      return PurgeFailureKind.network;
    }
    return PurgeFailureKind.unknown;
  }

  /// Fetches all stories for Admin CMS catalogue with filtering and search
  Future<List<StoryModel>> getAllStoriesAdmin({
    String? statusFilter,
    String? searchQuery,
  }) async {
    final client = _supabase;
    if (client == null) {
      _ensureMockDataSeeded();
      var list = List<StoryModel>.from(_localStories);
      if (statusFilter == 'deleted') {
        // Only stories quarantined by curators through report moderation
        list = list
            .where((s) => s.deletedAt != null && s.deletedByCurator)
            .toList();
      } else {
        // Author private drafts and deleted stories are strictly excluded from admin scrolls
        list = list
            .where((s) => s.deletedAt == null && s.status != 'draft')
            .toList();
        if (statusFilter != null && statusFilter != 'all') {
          list = list.where((s) => s.status == statusFilter).toList();
        }
      }
      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        final query = searchQuery.trim().toLowerCase();
        list = list
            .where((s) => s.title.toLowerCase().contains(query))
            .toList();
      }
      return list;
    }

    try {
      List<dynamic> responseList = [];
      try {
        var filterBuilder = client
            .from('stories')
            .select('*, categories:category_id(name, slug)');

        if (statusFilter == 'deleted') {
          // Strictly only stories soft-deleted by curators/admin through report moderation
          filterBuilder = filterBuilder
              .not('deleted_at', 'is', null)
              .eq('deleted_by_curator', true);
        } else {
          // Strictly exclude user drafts and deleted stories from admin view
          filterBuilder = filterBuilder
              .isFilter('deleted_at', null)
              .neq('status', 'draft');

          if (statusFilter != null && statusFilter != 'all') {
            filterBuilder = filterBuilder.eq('status', statusFilter);
          }
        }

        if (searchQuery != null && searchQuery.trim().isNotEmpty) {
          filterBuilder = filterBuilder.ilike(
            'title',
            '%${searchQuery.trim()}%',
          );
        }

        final res = statusFilter == 'deleted'
            ? await filterBuilder.order('deleted_at', ascending: false)
            : await filterBuilder.order('created_at', ascending: false);
        responseList = res as List;
      } catch (catJoinErr) {
        debugPrint(
          '[AdminRepository.getAllStoriesAdmin] Category join notice: $catJoinErr, falling back to direct select',
        );
        var fallbackBuilder = client.from('stories').select('*');

        if (statusFilter == 'deleted') {
          fallbackBuilder = fallbackBuilder
              .not('deleted_at', 'is', null)
              .eq('deleted_by_curator', true);
        } else {
          fallbackBuilder = fallbackBuilder
              .isFilter('deleted_at', null)
              .neq('status', 'draft');

          if (statusFilter != null && statusFilter != 'all') {
            fallbackBuilder = fallbackBuilder.eq('status', statusFilter);
          }
        }

        if (searchQuery != null && searchQuery.trim().isNotEmpty) {
          fallbackBuilder = fallbackBuilder.ilike(
            'title',
            '%${searchQuery.trim()}%',
          );
        }

        final res = statusFilter == 'deleted'
            ? await fallbackBuilder.order('deleted_at', ascending: false)
            : await fallbackBuilder.order('created_at', ascending: false);
        responseList = res as List;
      }

      // 1. Resolve account profiles for moderation, including anonymous stories.
      final storyOwnerIds = responseList
          .map((item) => item['user_id'] as String?)
          .where((uid) => uid != null && uid.isNotEmpty)
          .cast<String>()
          .toSet()
          .toList();

      final penNames = <String, String>{};
      final avatars = <String, String>{};

      if (storyOwnerIds.isNotEmpty) {
        try {
          final profilesRes = await client
              .from('profiles')
              .select('id, pen_name, avatar_url')
              .inFilter('id', storyOwnerIds);
          for (final p in profilesRes as List) {
            final m = p as Map<String, dynamic>;
            final id = m['id'] as String?;
            if (id != null) {
              if (m['pen_name'] != null) penNames[id] = m['pen_name'] as String;
              if (m['avatar_url'] != null) {
                avatars[id] = m['avatar_url'] as String;
              }
            }
          }
        } catch (profileErr) {
          debugPrint(
            '[AdminRepository.getAllStoriesAdmin] Profile lookup notice: $profileErr',
          );
        }
      }

      // 2. Resolve category names from categories cache
      final categories = await getCategories();
      final catMap = {for (final c in categories) c.id: c};

      final stories = <StoryModel>[];

      for (final item in responseList) {
        final map = item as Map<String, dynamic>;
        final isAnon = map['is_anonymous'] as bool? ?? true;
        final authorId = map['user_id'] as String?;

        String authorName = 'Anonymous Scribe';
        String? authorAvatar;
        if (!isAnon && authorId != null) {
          authorName = penNames[authorId] ?? 'Veiled Author';
          authorAvatar = avatars[authorId];
        }

        String catName = 'General';
        String catSlug = 'general';
        if (map['categories'] != null && map['categories'] is Map) {
          catName = map['categories']['name'] as String? ?? 'General';
          catSlug = map['categories']['slug'] as String? ?? 'general';
        } else if (map['category_id'] != null) {
          final matched = catMap[map['category_id'] as String];
          if (matched != null) {
            catName = matched.name;
            catSlug = matched.slug;
          }
        }

        stories.add(
          StoryModel(
            id: map['id'] as String,
            userId: authorId,
            categoryId: map['category_id'] as String? ?? '',
            categoryName: catName,
            categorySlug: catSlug,
            title: map['title'] as String? ?? 'Untitled Scroll',
            content: map['content'] as String? ?? '',
            isAnonymous: isAnon,
            authorName: authorName,
            moderationAuthorName: isAnon && authorId != null
                ? (penNames[authorId] ?? authorId)
                : null,
            authorAvatarUrl: authorAvatar,
            coverUrl: map['cover_url'] as String?,
            publishedAt: map['published_at'] != null
                ? DateTime.tryParse(map['published_at'] as String)
                : null,
            createdAt: map['created_at'] != null
                ? DateTime.tryParse(map['created_at'] as String) ??
                      DateTime.now()
                : DateTime.now(),
            deletedAt: map['deleted_at'] != null
                ? DateTime.tryParse(map['deleted_at'] as String)
                : null,
            deletedByCurator: map['deleted_by_curator'] as bool? ?? false,
            status: map['status'] as String? ?? 'published',
            viewsCount: (map['views_count'] as num?)?.toInt() ?? 0,
            likesCount: (map['likes_count'] as num?)?.toInt() ?? 0,
          ),
        );
      }

      return stories;
    } catch (e) {
      debugPrint('AdminRepository.getAllStoriesAdmin error: $e');
      return [];
    }
  }

  /// Fetches all categories
  Future<List<CategoryModel>> getCategories() async {
    final client = _supabase;
    if (client == null) {
      if (_localCategories.isEmpty) _seedMockCategories();
      return _localCategories;
    }

    try {
      final response = await client
          .from('categories')
          .select()
          .order('name', ascending: true);

      final list = (response as List)
          .map((item) => CategoryModel.fromMap(item as Map<String, dynamic>))
          .toList();

      if (list.isNotEmpty) {
        _localCategories.clear();
        _localCategories.addAll(list);
      }
      return list;
    } catch (e) {
      debugPrint('AdminRepository.getCategories error: $e');
      return _localCategories;
    }
  }

  /// Creates a new category
  Future<CategoryModel> createCategory({
    required String name,
    String? description,
  }) async {
    final client = _supabase;
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) throw Exception('Realm name cannot be empty.');

    final slug = trimmedName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');

    final newCat = CategoryModel(
      id: 'cat-${DateTime.now().millisecondsSinceEpoch}',
      name: trimmedName,
      slug: slug.isEmpty
          ? 'realm-${DateTime.now().millisecondsSinceEpoch}'
          : slug,
      description: description?.trim(),
    );

    if (client == null) {
      _localCategories.add(newCat);
      await recordAuditLog(
        action: 'create_category',
        targetType: 'category',
        targetId: newCat.id,
        targetTitle: newCat.name,
        details: 'Forged realm #${newCat.slug}',
      );
      return newCat;
    }

    try {
      final insertData = {
        'name': trimmedName,
        'slug': slug.isEmpty
            ? 'realm-${DateTime.now().millisecondsSinceEpoch}'
            : slug,
        'description': description?.trim(),
      };
      final res = await client
          .from('categories')
          .insert(insertData)
          .select()
          .single();
      final cat = CategoryModel.fromMap(res);
      _localCategories.add(cat);
      await recordAuditLog(
        action: 'create_category',
        targetType: 'category',
        targetId: cat.id,
        targetTitle: cat.name,
        details: 'Forged realm #${cat.slug}',
      );
      return cat;
    } catch (e) {
      debugPrint('AdminRepository.createCategory error: $e');
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('42501') ||
          errStr.contains('row-level security') ||
          errStr.contains('violates row-level security')) {
        throw Exception(
          'Supabase RLS permission denied (42501). Run fix_categories_permissions.sql in Supabase SQL Editor.',
        );
      } else if (errStr.contains('duplicate key') ||
          errStr.contains('23505') ||
          errStr.contains('unique constraint')) {
        throw Exception(
          'A realm with the name or slug "$trimmedName" already exists.',
        );
      }
      rethrow;
    }
  }

  /// Updates an existing category
  Future<void> updateCategory({
    required String id,
    required String name,
    String? description,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) throw Exception('Realm name cannot be empty.');

    // Update in local cache
    final client = _supabase;

    if (client != null) {
      try {
        await client
            .from('categories')
            .update({'name': trimmedName, 'description': description?.trim()})
            .eq('id', id);
      } catch (e) {
        debugPrint('AdminRepository.updateCategory error: $e');
        final errStr = e.toString().toLowerCase();
        if (errStr.contains('42501') || errStr.contains('row-level security')) {
          throw Exception(
            'Supabase RLS permission denied (42501). Run fix_categories_permissions.sql script.',
          );
        }
        if (errStr.contains('duplicate key') ||
            errStr.contains('23505') ||
            errStr.contains('unique constraint')) {
          throw Exception(
            'A realm with the name "$trimmedName" already exists.',
          );
        }
        throw Exception('Could not update this realm. Please try again.');
      }
    }

    // Only mirror the change locally once the database accepted it.
    final idx = _localCategories.indexWhere((c) => c.id == id);
    if (idx != -1) {
      _localCategories[idx] = CategoryModel(
        id: id,
        name: trimmedName,
        slug: _localCategories[idx].slug,
        description: description?.trim(),
      );
    }

    await recordAuditLog(
      action: 'update_category',
      targetType: 'category',
      targetId: id,
      targetTitle: trimmedName,
      details: 'Updated realm details',
    );
  }

  /// Deletes a category.
  ///
  /// Stories reference their realm with a NOT NULL foreign key, so a realm that
  /// still holds stories cannot be dissolved. Checking first turns the raw
  /// Postgres foreign-key violation into a message the curator can act on.
  Future<void> deleteCategory(String id, {String? categoryName}) async {
    final client = _supabase;
    if (client != null) {
      try {
        final stories = await client
            .from('stories')
            .select('id')
            .eq('category_id', id)
            .limit(1)
            .timeout(const Duration(seconds: 8));
        if ((stories as List).isNotEmpty) {
          throw Exception(
            'This realm still holds stories. Move them to another realm before '
            'dissolving it.',
          );
        }

        await client.from('categories').delete().eq('id', id);
      } on PostgrestException catch (e) {
        debugPrint('AdminRepository.deleteCategory error: $e');
        if (e.code == '23503') {
          throw Exception(
            'This realm still holds stories. Move them to another realm before '
            'dissolving it.',
          );
        }
        throw Exception('Could not dissolve this realm. Please try again.');
      } catch (e) {
        debugPrint('AdminRepository.deleteCategory error: $e');
        rethrow;
      }
    }

    // Only forget the realm once the database accepted the delete. Removing it
    // optimistically left the CMS showing a realm that still existed remotely.
    _localCategories.removeWhere((c) => c.id == id);

    await recordAuditLog(
      action: 'delete_category',
      targetType: 'category',
      targetId: id,
      targetTitle: categoryName,
      details: 'Dissolved realm from sanctuary',
    );
  }

  /// Fetches registered authors directory
  Future<List<AdminAuthorModel>> getAllAuthorsAdmin({
    String? searchQuery,
  }) async {
    final client = _supabase;
    if (client == null) {
      if (_localAuthors.isEmpty) {
        _seedMockAuthors();
      }
      return _localAuthors.where((a) {
        if (searchQuery == null || searchQuery.trim().isEmpty) return true;
        return a.penName.toLowerCase().contains(
          searchQuery.trim().toLowerCase(),
        );
      }).toList();
    }

    try {
      var filterBuilder = client
          .from('profiles')
          .select('id, pen_name, bio, avatar_url, role, created_at');

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        filterBuilder = filterBuilder.ilike(
          'pen_name',
          '%${searchQuery.trim()}%',
        );
      }

      final response = await filterBuilder.order(
        'created_at',
        ascending: false,
      );
      final rows = response as List;
      final authorIds = <String>[
        for (final item in rows) (item as Map)['id'] as String,
      ];

      // One batch query for every author: draft and moderated stories count,
      // only soft-deleted rows are excluded.
      final storyCounts = await AdminRepository.loadStoriesCounts(
        authorIds: authorIds,
        fetchStories: (batchIds) async {
          final countRes = await client
              .from('stories')
              .select('user_id')
              .inFilter('user_id', batchIds)
              .isFilter('deleted_at', null);
          return countRes as List;
        },
      );

      final authors = AdminRepository.buildAuthorModels(rows, storyCounts);

      // Sync local cache
      _localAuthors.clear();
      _localAuthors.addAll(authors);

      return authors;
    } catch (e) {
      debugPrint('AdminRepository.getAllAuthorsAdmin error: $e');
      return [];
    }
  }

  /// Groups story rows from the batch count query into per-author counts.
  ///
  /// Each returned row is counted exactly once and attributed only through its
  /// `user_id`; rows without an author id are ignored instead of creating a
  /// phantom entry.
  @visibleForTesting
  static Map<String, int> countStoriesByAuthor(List<dynamic> storyRows) {
    final counts = <String, int>{};
    for (final story in storyRows) {
      final authorId = (story as Map)['user_id']?.toString();
      if (authorId != null && authorId.isNotEmpty) {
        counts[authorId] = (counts[authorId] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// Loads per-author story counts with a single batch query.
  ///
  /// Skips the query entirely for an empty [authorIds] list, and degrades to
  /// zero counts when the query fails (the previous per-author fallback).
  @visibleForTesting
  static Future<Map<String, int>> loadStoriesCounts({
    required List<String> authorIds,
    required Future<List<dynamic>> Function(List<String> authorIds)?
    fetchStories,
  }) async {
    if (fetchStories == null || authorIds.isEmpty) return <String, int>{};
    try {
      return countStoriesByAuthor(await fetchStories(authorIds));
    } catch (e) {
      debugPrint('AdminRepository.getAllAuthorsAdmin story count notice: $e');
      return <String, int>{};
    }
  }

  /// Maps profile rows to author models in the same order, defaulting any
  /// author without stories to a count of 0.
  @visibleForTesting
  static List<AdminAuthorModel> buildAuthorModels(
    List<dynamic> profileRows,
    Map<String, int> storyCounts,
  ) {
    final authors = <AdminAuthorModel>[];
    for (final item in profileRows) {
      final row = item as Map<String, dynamic>;
      authors.add(
        AdminAuthorModel.fromMap(
          row,
          storiesCount: storyCounts[row['id']] ?? 0,
        ),
      );
    }
    return authors;
  }

  void _seedMockAuthors() {
    _localAuthors.addAll([
      AdminAuthorModel(
        id: 'mock-author-1',
        penName: 'BundaRahma',
        role: 'user',
        bio: 'Reflections of maternal warmth and quiet wisdom.',
        createdAt: DateTime.now().subtract(const Duration(days: 10)),
        storiesCount: 3,
      ),
      AdminAuthorModel(
        id: 'mock-author-2',
        penName: 'SanctuaryKeeper',
        role: 'curator',
        bio: 'Guardian of the quiet word and poetic sanctuary.',
        createdAt: DateTime.now().subtract(const Duration(days: 30)),
        storiesCount: 8,
      ),
    ]);
  }

  void _seedMockReports() {
    _localReports.addAll([
      AdminReportModel(
        id: 'rep-001',
        storyId: 'story-mock-1',
        storyTitle: 'Whispers Beneath the Autumn Boughs',
        reason: 'spam',
        details: 'Repetitive advertising links inserted in paragraph 3.',
        status: 'pending',
        createdAt: DateTime.now().subtract(const Duration(hours: 3)),
        storyStatus: 'published',
        storyAuthor: 'AutumnPoet',
        isStoryAnonymous: false,
      ),
      AdminReportModel(
        id: 'rep-002',
        storyId: 'story-mock-2',
        storyTitle: 'Echoes of Midnight Solitude',
        reason: 'harassment',
        details: 'Contains targeted aggressive rhetoric toward another user.',
        status: 'pending',
        createdAt: DateTime.now().subtract(const Duration(hours: 14)),
        storyStatus: 'published',
        storyAuthor: 'Anonymous Scribe',
        isStoryAnonymous: true,
      ),
    ]);
  }

  void _seedMockAuditLogs() {
    _localAuditLogs.addAll([
      CuratorAuditLogModel(
        id: 'log-01',
        curatorId: 'admin-01',
        curatorName: 'AzzamTes',
        action: 'assign_curator',
        targetType: 'user',
        targetId: 'user-02',
        targetTitle: 'SanctuaryKeeper',
        details: 'Role updated to curator',
        createdAt: DateTime.now().subtract(const Duration(minutes: 25)),
      ),
      CuratorAuditLogModel(
        id: 'log-02',
        curatorId: 'curator-02',
        curatorName: 'SanctuaryKeeper',
        action: 'moderate_story',
        targetType: 'story',
        targetId: 'story-99',
        targetTitle: 'Violent Outbursts in the Grove',
        details: 'Scroll veiled under moderation shelter',
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      CuratorAuditLogModel(
        id: 'log-03',
        curatorId: 'curator-02',
        curatorName: 'SanctuaryKeeper',
        action: 'review_report',
        targetType: 'report',
        targetId: 'rep-001',
        targetTitle: 'Whispers Beneath the Autumn Boughs',
        details: 'Report status marked as reviewed',
        createdAt: DateTime.now().subtract(const Duration(hours: 4)),
      ),
    ]);
  }

  void _seedMockCategories() {
    _localCategories.addAll([
      const CategoryModel(
        id: 'cat-1',
        name: 'Reflections',
        slug: 'reflections',
        description: 'Introspective essays on memory and quiet thought',
      ),
      const CategoryModel(
        id: 'cat-2',
        name: 'Philosophy',
        slug: 'philosophy',
        description:
            'Explorations into meaning, ethics, and existential wonder',
      ),
      const CategoryModel(
        id: 'cat-3',
        name: 'Solitude',
        slug: 'solitude',
        description: 'Meditations penned in stillness and solitude',
      ),
      const CategoryModel(
        id: 'cat-4',
        name: 'Nostalgia',
        slug: 'nostalgia',
        description: 'Reminiscences of faded summers and vintage days',
      ),
      const CategoryModel(
        id: 'cat-5',
        name: 'Whispers',
        slug: 'whispers',
        description: 'Delicate fragments of poetry and midnight observations',
      ),
      const CategoryModel(
        id: 'cat-6',
        name: 'Chronicles',
        slug: 'chronicles',
        description: 'Extended serialized memoirs and historical reflections',
      ),
    ]);
  }

  void _seedMockStories() {
    _localStories.addAll([
      StoryModel(
        id: 'story-mock-1',
        title: 'Whispers Beneath the Autumn Boughs',
        content: 'The leaves fell like embers across the stone path...\n\n> In stillness we find the answers we never sought.\n\nA quiet journey through the forest.',
        categoryId: 'cat-5',
        categoryName: 'Whispers',
        categorySlug: 'whispers',
        isAnonymous: false,
        authorName: 'AutumnPoet',
        createdAt: DateTime.now().subtract(const Duration(days: 2)),
        status: 'published',
        viewsCount: 142,
        likesCount: 18,
      ),
      StoryModel(
        id: 'story-mock-2',
        title: 'Echoes of Midnight Solitude',
        content: 'When the city sleeps, the soul awakens to its own rhythm...\n\nWalking empty streets at 3 AM.',
        categoryId: 'cat-3',
        categoryName: 'Solitude',
        categorySlug: 'solitude',
        isAnonymous: true,
        authorName: 'Anonymous Scribe',
        createdAt: DateTime.now().subtract(const Duration(days: 4)),
        status: 'published',
        viewsCount: 88,
        likesCount: 12,
      ),
      StoryModel(
        id: 'story-99',
        title: 'Violent Outbursts in the Grove',
        content: 'Content flagged and held for moderation inspection.',
        categoryId: 'cat-1',
        categoryName: 'Reflections',
        categorySlug: 'reflections',
        isAnonymous: true,
        authorName: 'Anonymous Scribe',
        createdAt: DateTime.now().subtract(const Duration(days: 6)),
        status: 'moderated',
        viewsCount: 15,
        likesCount: 1,
      ),
      StoryModel(
        id: 'story-draft-1',
        title: 'Unfinished Parchment of Dawn',
        content: 'Draft musings waiting for editorial polish.',
        categoryId: 'cat-2',
        categoryName: 'Philosophy',
        categorySlug: 'philosophy',
        isAnonymous: false,
        authorName: 'SanctuaryKeeper',
        createdAt: DateTime.now().subtract(const Duration(days: 1)),
        status: 'draft',
        viewsCount: 0,
        likesCount: 0,
      ),
      StoryModel(
        id: 'story-trash-1',
        title: 'Discarded Fragment of Twilight',
        content: 'Story moved to trash retention.',
        categoryId: 'cat-4',
        categoryName: 'Nostalgia',
        categorySlug: 'nostalgia',
        isAnonymous: true,
        authorName: 'Anonymous Scribe',
        createdAt: DateTime.now().subtract(const Duration(days: 7)),
        deletedAt: DateTime.now().subtract(const Duration(days: 2)),
        deletedByCurator: true,
        status: 'published',
        viewsCount: 10,
        likesCount: 0,
      ),
    ]);
  }
}
