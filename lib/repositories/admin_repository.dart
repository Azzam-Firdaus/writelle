import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/admin_models.dart';
import '../models/category_model.dart';
import '../models/story_model.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository();
});

/// Repository handling all Curator / Admin CMS data operations.
/// Ref: docs/DATABASE_AND_API.md
class AdminRepository {
  final SupabaseClient? _customClient;

  AdminRepository({SupabaseClient? supabase}) : _customClient = supabase;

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
  Future<AdminStatsModel> getStats() async {
    final client = _supabase;
    if (client == null) {
      _ensureMockDataSeeded();
      final totalStories = _localStories.where((s) => s.deletedAt == null).length;
      final publishedStories = _localStories.where((s) => s.deletedAt == null && s.status == 'published').length;
      final moderatedStories = _localStories.where((s) => s.deletedAt == null && s.status == 'moderated').length;
      final draftStories = _localStories.where((s) => s.deletedAt == null && s.status == 'draft').length;
      final deletedStories = _localStories.where((s) => s.deletedAt != null).length;
      final pendingReports = _localReports.where((r) => r.status == 'pending').length;
      final totalReports = _localReports.length;
      final totalAuthors = _localAuthors.length;
      final totalCurators = _localAuthors.where((a) => a.role == 'curator' || a.role == 'admin').length;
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

    // Trigger auto-purge of any expired 14-day deleted stories in the background
    unawaited(purgeExpiredDeletedStories());

    // Execute all 5 metrics queries in parallel to minimize network latency
    final results = await Future.wait([
      client.from('stories').select('id, status').isFilter('deleted_at', null).then((v) => v as List).catchError((e) {
        debugPrint('AdminRepository.getStats stories query fallback: $e');
        return <dynamic>[];
      }),
      client.from('stories').select('id').not('deleted_at', 'is', null).then((v) => v as List).catchError((e) {
        debugPrint('AdminRepository.getStats deleted stories query fallback: $e');
        return <dynamic>[];
      }),
      client.from('reports').select('id, status').then((v) => v as List).catchError((e) {
        debugPrint('AdminRepository.getStats reports query fallback: $e');
        return <dynamic>[];
      }),
      client.from('profiles').select('id, role').then((v) => v as List).catchError((e) {
        debugPrint('AdminRepository.getStats profiles query fallback: $e');
        return <dynamic>[];
      }),
      client.from('categories').select('id').then((v) => v as List).catchError((e) {
        debugPrint('AdminRepository.getStats categories query fallback: $e');
        return <dynamic>[];
      }),
    ]);

    // 1. Stories breakdown
    final storiesRes = results[0];
    totalStories = storiesRes.length;
    for (final item in storiesRes) {
      final s = item['status'] as String? ?? 'published';
      if (s == 'published') publishedStories++;
      if (s == 'moderated') moderatedStories++;
      if (s == 'draft') draftStories++;
    }

    // 2. Deleted stories in 14-day retention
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
      // 1. Try dedicated RPC first (bypasses RLS issues safely)
      try {
        await client.rpc('record_audit_log_admin', params: {
          'p_action': action,
          'p_target_type': targetType,
          'p_target_id': targetId,
          'p_target_title': targetTitle,
          'p_details': details,
        });
        debugPrint('AdminRepository.recordAuditLog RPC succeeded');
        return;
      } catch (rpcErr) {
        debugPrint('record_audit_log_admin RPC failed/absent ($rpcErr), falling back to direct insert');
      }

      // 2. Direct table insert fallback
      await client.from('curator_audit_logs').insert({
        'curator_id': currentUser.id,
        'curator_name': curatorName,
        'action': action,
        'target_type': targetType,
        'target_id': targetId,
        'target_title': targetTitle,
        'details': details,
      });
      debugPrint('AdminRepository.recordAuditLog direct insert succeeded');
    } catch (e) {
      debugPrint('AdminRepository.recordAuditLog fallback to local: $e');
    }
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
      var filterBuilder = client
          .from('curator_audit_logs')
          .select('*');

      if (actionFilter != null && actionFilter != 'all') {
        filterBuilder = filterBuilder.eq('action', actionFilter);
      }
      if (targetTypeFilter != null && targetTypeFilter != 'all') {
        filterBuilder = filterBuilder.eq('target_type', targetTypeFilter);
      }

      final response = await filterBuilder.order('created_at', ascending: false).limit(100);
      final logs = (response as List)
          .map((item) => CuratorAuditLogModel.fromMap(item as Map<String, dynamic>))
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
        return _filterAuditLogs(_localAuditLogs, actionFilter, targetTypeFilter);
      }

      return logs;
    } catch (e) {
      debugPrint('AdminRepository.getAuditLogs error: $e');
      if (_localAuditLogs.isNotEmpty) {
        return _filterAuditLogs(_localAuditLogs, actionFilter, targetTypeFilter);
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
      if (actionFilter != null && actionFilter != 'all' && log.action != actionFilter) {
        return false;
      }
      if (targetTypeFilter != null && targetTypeFilter != 'all' && log.targetType != targetTypeFilter) {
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
        // Try calling the dedicated RPC function first (bypasses RLS issues safely)
        try {
          await client.rpc('set_user_role', params: {
            'target_user_id': authorId,
            'target_role': newRole,
          });
          debugPrint('AdminRepository.updateAuthorRole RPC set_user_role succeeded');
        } catch (rpcErr) {
          debugPrint('set_user_role RPC failed ($rpcErr), attempting direct update');
          final res = await client
              .from('profiles')
              .update({'role': newRole, 'updated_at': DateTime.now().toIso8601String()})
              .eq('id', authorId)
              .select();

          if ((res as List).isEmpty) {
            throw Exception(
              'Profile update was rejected by database permissions (0 rows affected). '
              'Please ensure the Supabase Admin RLS migration or set_user_role RPC has been executed.',
            );
          }
        }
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
          .where((r) => statusFilter == null || statusFilter == 'all' || r.status == statusFilter)
          .toList();
    }

    try {
      List<dynamic> responseList = [];
      try {
        var filterBuilder = client
            .from('reports')
            .select('*, stories:story_id(id, title, content, status, is_anonymous, user_id, deleted_at, deleted_by_curator)');

        if (statusFilter != null && statusFilter != 'all') {
          filterBuilder = filterBuilder.eq('status', statusFilter);
        }

        final response = await filterBuilder.order('created_at', ascending: false);
        responseList = response as List;
      } catch (storiesJoinErr) {
        debugPrint('[AdminRepository.getReports] Stories join notice: $storiesJoinErr, fallback to direct select');
        var fallbackBuilder = client
            .from('reports')
            .select('*');

        if (statusFilter != null && statusFilter != 'all') {
          fallbackBuilder = fallbackBuilder.eq('status', statusFilter);
        }

        final response = await fallbackBuilder.order('created_at', ascending: false);
        responseList = response as List;
      }

      // Resolve author pen names from profiles for non-anonymous reported stories
      final nonAnonUserIds = <String>{};
      for (final item in responseList) {
        final m = item as Map<String, dynamic>;
        if (m['stories'] != null && m['stories'] is Map) {
          final s = m['stories'] as Map<String, dynamic>;
          if ((s['is_anonymous'] as bool? ?? true) == false && s['user_id'] != null) {
            nonAnonUserIds.add(s['user_id'] as String);
          }
        }
      }

      final penNames = <String, String>{};
      if (nonAnonUserIds.isNotEmpty) {
        try {
          final profilesRes = await client
              .from('profiles')
              .select('id, pen_name')
              .inFilter('id', nonAnonUserIds.toList());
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
        // Inject pen_name if resolved
        if (!report.isStoryAnonymous && map['stories'] != null && map['stories'] is Map) {
          final s = map['stories'] as Map<String, dynamic>;
          final uid = s['user_id'] as String?;
          if (uid != null && penNames.containsKey(uid)) {
            reports.add(report.copyWith(storyAuthor: penNames[uid]));
            continue;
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
  Future<void> updateReportStatus(String reportId, String newStatus, {String? storyTitle}) async {
    // Update local cache
    final idx = _localReports.indexWhere((r) => r.id == reportId);
    if (idx != -1) {
      _localReports[idx] = _localReports[idx].copyWith(status: newStatus);
    }

    final client = _supabase;
    if (client != null && _isValidUuid(reportId)) {
      try {
        try {
          await client.rpc('update_report_status_admin', params: {
            'target_report_id': reportId,
            'new_status': newStatus,
          });
        } catch (_) {
          await client
              .from('reports')
              .update({'status': newStatus})
              .eq('id', reportId);
        }
      } catch (e) {
        debugPrint('AdminRepository.updateReportStatus error: $e');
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
        try {
          await client.rpc('moderate_story_admin', params: {
            'target_story_id': storyId,
            'new_status': newStatus,
          });
          debugPrint('AdminRepository.moderateStory RPC succeeded');
        } catch (rpcErr) {
          debugPrint('moderate_story_admin RPC failed ($rpcErr), attempting direct table update');
          final res = await client
              .from('stories')
              .update({'status': newStatus, 'updated_at': DateTime.now().toIso8601String()})
              .eq('id', storyId)
              .select();

          if ((res as List).isEmpty) {
            throw Exception(
              'Story moderation update was rejected by database permissions (0 rows affected). '
              'Please ensure Admin RLS policies or moderate_story_admin RPC has been executed.',
            );
          }
        }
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
      details: unmoderate ? 'Scroll restored to public sanctuary' : 'Scroll veiled under moderation shelter',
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
        // 1. Try dedicated RPC if available
        try {
          await client.rpc('soft_delete_story_admin', params: {
            'target_story_id': storyId,
          });
          debugPrint('AdminRepository.softDeleteStory RPC succeeded');
        } catch (_) {
          // 2. Direct table update fallback
          try {
            await client
                .from('stories')
                .update({
                  'deleted_at': DateTime.now().toIso8601String(),
                  'deleted_by_curator': true,
                  'updated_at': DateTime.now().toIso8601String(),
                })
                .eq('id', storyId);
          } catch (_) {
            await client
                .from('stories')
                .update({
                  'deleted_at': DateTime.now().toIso8601String(),
                  'updated_at': DateTime.now().toIso8601String(),
                })
                .eq('id', storyId);
          }
        }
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
        try {
          await client.rpc('restore_story_admin', params: {
            'target_story_id': storyId,
          });
          debugPrint('AdminRepository.restoreStory RPC succeeded');
        } catch (_) {
          try {
            await client
                .from('stories')
                .update({
                  'deleted_at': null,
                  'deleted_by_curator': false,
                  'updated_at': DateTime.now().toIso8601String(),
                })
                .eq('id', storyId);
          } catch (_) {
            await client
                .from('stories')
                .update({
                  'deleted_at': null,
                  'updated_at': DateTime.now().toIso8601String(),
                })
                .eq('id', storyId);
          }
        }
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
  Future<void> permanentlyDeleteStory(String storyId, {String? storyTitle}) async {
    // Update local stories cache
    _localStories.removeWhere((s) => s.id == storyId);

    final client = _supabase;
    if (client != null) {
      try {
        try {
          await client.rpc('hard_delete_story_admin', params: {
            'target_story_id': storyId,
          });
          debugPrint('AdminRepository.permanentlyDeleteStory RPC succeeded');
        } catch (_) {
          await client.from('stories').delete().eq('id', storyId);
        }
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

  /// Automatically purges stories whose 14-day retention grace period has elapsed
  Future<int> purgeExpiredDeletedStories() async {
    final client = _supabase;
    if (client == null) return 0;

    try {
      // 1. Try dedicated RPC cleanup
      try {
        final res = await client.rpc('cleanup_expired_deleted_stories');
        if (res is Map && res['purged_count'] != null) {
          final count = (res['purged_count'] as num).toInt();
          if (count > 0) {
            debugPrint('[AdminRepository] Cleaned up $count stories expired past 14 days.');
          }
          return count;
        }
      } catch (_) {}

      // 2. Direct table cleanup fallback
      final cutoff = DateTime.now().subtract(const Duration(days: 14)).toIso8601String();
      final res = await client
          .from('stories')
          .delete()
          .not('deleted_at', 'is', null)
          .lt('deleted_at', cutoff)
          .select('id');
      final count = (res as List).length;
      if (count > 0) {
        debugPrint('[AdminRepository] Direct purge removed $count stories expired past 14 days.');
      }
      return count;
    } catch (e) {
      debugPrint('[AdminRepository] purgeExpiredDeletedStories error: $e');
      return 0;
    }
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
        list = list.where((s) => s.deletedAt != null).toList();
      } else {
        list = list.where((s) => s.deletedAt == null).toList();
        if (statusFilter != null && statusFilter != 'all') {
          list = list.where((s) => s.status == statusFilter).toList();
        }
      }
      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        final query = searchQuery.trim().toLowerCase();
        list = list.where((s) => s.title.toLowerCase().contains(query)).toList();
      }
      return list;
    }

    // Trigger auto-purge of any expired 14-day deleted stories in the background
    unawaited(purgeExpiredDeletedStories());

    try {
      List<dynamic> responseList = [];
      try {
        var filterBuilder = client
            .from('stories')
            .select('*, categories:category_id(name, slug)');

        if (statusFilter == 'deleted') {
          filterBuilder = filterBuilder.not('deleted_at', 'is', null);
        } else {
          filterBuilder = filterBuilder.isFilter('deleted_at', null);

          if (statusFilter != null && statusFilter != 'all') {
            filterBuilder = filterBuilder.eq('status', statusFilter);
          }
        }

        if (searchQuery != null && searchQuery.trim().isNotEmpty) {
          filterBuilder = filterBuilder.ilike('title', '%${searchQuery.trim()}%');
        }

        final res = statusFilter == 'deleted'
            ? await filterBuilder.order('deleted_at', ascending: false)
            : await filterBuilder.order('created_at', ascending: false);
        responseList = res as List;
      } catch (catJoinErr) {
        debugPrint('[AdminRepository.getAllStoriesAdmin] Category join notice: $catJoinErr, falling back to direct select');
        var fallbackBuilder = client
            .from('stories')
            .select('*');

        if (statusFilter == 'deleted') {
          fallbackBuilder = fallbackBuilder.not('deleted_at', 'is', null);
        } else {
          fallbackBuilder = fallbackBuilder.isFilter('deleted_at', null);

          if (statusFilter != null && statusFilter != 'all') {
            fallbackBuilder = fallbackBuilder.eq('status', statusFilter);
          }
        }

        if (searchQuery != null && searchQuery.trim().isNotEmpty) {
          fallbackBuilder = fallbackBuilder.ilike('title', '%${searchQuery.trim()}%');
        }

        final res = statusFilter == 'deleted'
            ? await fallbackBuilder.order('deleted_at', ascending: false)
            : await fallbackBuilder.order('created_at', ascending: false);
        responseList = res as List;
      }

      // 1. Resolve author profiles for non-anonymous stories
      final nonAnonUserIds = responseList
          .where((item) => (item['is_anonymous'] as bool? ?? true) == false)
          .map((item) => item['user_id'] as String?)
          .where((uid) => uid != null && uid.isNotEmpty)
          .cast<String>()
          .toSet()
          .toList();

      final penNames = <String, String>{};
      final avatars = <String, String>{};

      if (nonAnonUserIds.isNotEmpty) {
        try {
          final profilesRes = await client
              .from('profiles')
              .select('id, pen_name, avatar_url')
              .inFilter('id', nonAnonUserIds);
          for (final p in profilesRes as List) {
            final m = p as Map<String, dynamic>;
            final id = m['id'] as String?;
            if (id != null) {
              if (m['pen_name'] != null) penNames[id] = m['pen_name'] as String;
              if (m['avatar_url'] != null) avatars[id] = m['avatar_url'] as String;
            }
          }
        } catch (profileErr) {
          debugPrint('[AdminRepository.getAllStoriesAdmin] Profile lookup notice: $profileErr');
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
            authorAvatarUrl: authorAvatar,
            coverUrl: map['cover_url'] as String?,
            publishedAt: map['published_at'] != null ? DateTime.tryParse(map['published_at'] as String) : null,
            createdAt: map['created_at'] != null ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now() : DateTime.now(),
            deletedAt: map['deleted_at'] != null ? DateTime.tryParse(map['deleted_at'] as String) : null,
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
      slug: slug.isEmpty ? 'realm-${DateTime.now().millisecondsSinceEpoch}' : slug,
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
        'slug': slug.isEmpty ? 'realm-${DateTime.now().millisecondsSinceEpoch}' : slug,
        'description': description?.trim(),
      };
      final res = await client.from('categories').insert(insertData).select().single();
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
      debugPrint('AdminRepository.createCategory error (adding to local fallback): $e');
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
    final idx = _localCategories.indexWhere((c) => c.id == id);
    if (idx != -1) {
      _localCategories[idx] = CategoryModel(
        id: id,
        name: trimmedName,
        slug: _localCategories[idx].slug,
        description: description?.trim(),
      );
    }

    final client = _supabase;
    if (client != null) {
      try {
        await client.from('categories').update({
          'name': trimmedName,
          'description': description?.trim(),
        }).eq('id', id);
      } catch (e) {
        debugPrint('AdminRepository.updateCategory error: $e');
      }
    }

    await recordAuditLog(
      action: 'update_category',
      targetType: 'category',
      targetId: id,
      targetTitle: trimmedName,
      details: 'Updated realm details',
    );
  }

  /// Deletes a category
  Future<void> deleteCategory(String id, {String? categoryName}) async {
    _localCategories.removeWhere((c) => c.id == id);

    final client = _supabase;
    if (client != null) {
      try {
        await client.from('categories').delete().eq('id', id);
      } catch (e) {
        debugPrint('AdminRepository.deleteCategory error: $e');
        rethrow;
      }
    }

    await recordAuditLog(
      action: 'delete_category',
      targetType: 'category',
      targetId: id,
      targetTitle: categoryName,
      details: 'Dissolved realm from sanctuary',
    );
  }

  /// Fetches registered authors directory
  Future<List<AdminAuthorModel>> getAllAuthorsAdmin({String? searchQuery}) async {
    final client = _supabase;
    if (client == null) {
      if (_localAuthors.isEmpty) {
        _seedMockAuthors();
      }
      return _localAuthors.where((a) {
        if (searchQuery == null || searchQuery.trim().isEmpty) return true;
        return a.penName.toLowerCase().contains(searchQuery.trim().toLowerCase());
      }).toList();
    }

    try {
      var filterBuilder = client
          .from('profiles')
          .select('id, pen_name, bio, avatar_url, role, created_at');

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        filterBuilder = filterBuilder.ilike('pen_name', '%${searchQuery.trim()}%');
      }

      final response = await filterBuilder.order('created_at', ascending: false);
      final authors = <AdminAuthorModel>[];

      for (final item in response as List) {
        final authorId = item['id'] as String;
        int count = 0;
        try {
          final countRes = await client
              .from('stories')
              .select('id')
              .eq('user_id', authorId)
              .isFilter('deleted_at', null);
          count = countRes.length;
        } catch (_) {}

        authors.add(AdminAuthorModel.fromMap(item as Map<String, dynamic>, storiesCount: count));
      }

      // Sync local cache
      _localAuthors.clear();
      _localAuthors.addAll(authors);

      return authors;
    } catch (e) {
      debugPrint('AdminRepository.getAllAuthorsAdmin error: $e');
      return [];
    }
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
      const CategoryModel(id: 'cat-1', name: 'Reflections', slug: 'reflections', description: 'Introspective essays on memory and quiet thought'),
      const CategoryModel(id: 'cat-2', name: 'Philosophy', slug: 'philosophy', description: 'Explorations into meaning, ethics, and existential wonder'),
      const CategoryModel(id: 'cat-3', name: 'Solitude', slug: 'solitude', description: 'Meditations penned in stillness and solitude'),
      const CategoryModel(id: 'cat-4', name: 'Nostalgia', slug: 'nostalgia', description: 'Reminiscences of faded summers and vintage days'),
      const CategoryModel(id: 'cat-5', name: 'Whispers', slug: 'whispers', description: 'Delicate fragments of poetry and midnight observations'),
      const CategoryModel(id: 'cat-6', name: 'Chronicles', slug: 'chronicles', description: 'Extended serialized memoirs and historical reflections'),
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
