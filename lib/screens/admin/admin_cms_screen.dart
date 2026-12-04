import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../models/admin_models.dart';
import '../../models/category_model.dart';
import '../../models/story_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/feed_provider.dart';
import '../../repositories/admin_repository.dart';
import '../reader/story_reader_screen.dart';
import 'comment_moderation_screen.dart';
import 'tabs/admin_audit_logs_tab.dart';
import 'tabs/admin_moderation_tab.dart';
import 'tabs/admin_pulse_tab.dart';
import 'tabs/admin_realms_tab.dart';
import 'tabs/admin_scribes_tab.dart';
import 'tabs/admin_scrolls_tab.dart';
import 'tabs/admin_trash_tab.dart';

/// Editorial Admin CMS Screen for platform moderation, curator delegation, and audit logging.
class AdminCmsScreen extends ConsumerStatefulWidget {
  const AdminCmsScreen({super.key});

  @override
  ConsumerState<AdminCmsScreen> createState() => _AdminCmsScreenState();
}

class _AdminCmsScreenState extends ConsumerState<AdminCmsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Realtime Subscriptions & Heartbeat
  RealtimeChannel? _realtimeChannel;
  Timer? _heartbeatTimer;

  // Overview stats
  AdminStatsModel? _stats;
  bool _isLoadingStats = true;

  // Moderation state
  List<AdminReportModel> _reports = [];
  bool _isLoadingReports = true;
  String _reportStatusFilter = 'pending';

  // Stories CMS state (strictly public & moderated, no drafts, no trash)
  List<StoryModel> _stories = [];
  bool _isLoadingStories = true;
  String _storyStatusFilter = 'all';
  final TextEditingController _storySearchController = TextEditingController();

  // Trash Chamber state (strictly curator-quarantined moderation scrolls)
  List<StoryModel> _trashStories = [];
  bool _isLoadingTrash = true;

  // Categories state
  List<CategoryModel> _categories = [];
  bool _isLoadingCategories = true;

  // Authors state
  List<AdminAuthorModel> _authors = [];
  bool _isLoadingAuthors = true;
  final TextEditingController _authorSearchController = TextEditingController();

  // Audit Logs state
  List<CuratorAuditLogModel> _auditLogs = [];
  bool _isLoadingAuditLogs = true;
  String _auditTypeFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 8, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        setState(() {});
      } else {
        if (_tabController.index == 0) {
          _loadStats(silent: true);
        } else if (_tabController.index == 1) {
          _loadReports(silent: true);
        } else if (_tabController.index == 2) {
          _loadStories(silent: true);
        } else if (_tabController.index == 3) {
          _loadTrashStories(silent: true);
        } else if (_tabController.index == 4) {
          _loadCategories(silent: true);
        } else if (_tabController.index == 5) {
          _loadAuthors(silent: true);
        } else if (_tabController.index == 6) {
          _loadAuditLogs(silent: true);
        }
      }
    });
    _loadAllData();
    _setupRealtimeSubscriptions();
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    if (_realtimeChannel != null) {
      try {
        Supabase.instance.client.removeChannel(_realtimeChannel!);
      } catch (_) {}
    }
    _tabController.dispose();
    _storySearchController.dispose();
    _authorSearchController.dispose();
    super.dispose();
  }

  void _setupRealtimeSubscriptions() {
    if (_realtimeChannel != null) {
      try {
        Supabase.instance.client.removeChannel(_realtimeChannel!);
      } catch (_) {}
    }

    try {
      final client = Supabase.instance.client;
      final channelName =
          'admin_cms_realtime_${DateTime.now().millisecondsSinceEpoch}';

      _realtimeChannel = client
          .channel(channelName)
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'reports',
            callback: (payload) {
              debugPrint(
                '[AdminCMS] Real-time report change: ${payload.eventType}',
              );
              _loadReports(silent: true);
              _loadStats(silent: true);
              _loadAuditLogs(silent: true);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'stories',
            callback: (payload) {
              debugPrint(
                '[AdminCMS] Real-time story change: ${payload.eventType}',
              );
              _loadStories(silent: true);
              _loadReports(silent: true);
              _loadStats(silent: true);
              _loadAuditLogs(silent: true);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'categories',
            callback: (payload) {
              debugPrint(
                '[AdminCMS] Real-time category change: ${payload.eventType}',
              );
              _loadCategories(silent: true);
              _loadStats(silent: true);
              _loadAuditLogs(silent: true);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'profiles',
            callback: (payload) {
              debugPrint(
                '[AdminCMS] Real-time profile change: ${payload.eventType}',
              );
              _loadAuthors(silent: true);
              _loadStats(silent: true);
              _loadAuditLogs(silent: true);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'curator_audit_logs',
            callback: (payload) {
              debugPrint(
                '[AdminCMS] Real-time audit log change: ${payload.eventType}',
              );
              _loadAuditLogs(silent: true);
            },
          )
          .subscribe((status, [error]) {
            debugPrint(
              '[AdminCMS] Channel subscription status: $status, error: $error',
            );
          });

      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 12), (_) {
        if (mounted) {
          _refreshActiveTabSilently();
        }
      });
    } catch (e) {
      debugPrint('[AdminCMS] Real-time subscription error: $e');
    }
  }

  void _refreshActiveTabSilently() {
    switch (_tabController.index) {
      case 0:
        _loadStats(silent: true);
      case 1:
        _loadReports(silent: true);
      case 2:
        _loadStories(silent: true);
      case 3:
        _loadTrashStories(silent: true);
      case 4:
        _loadCategories(silent: true);
      case 5:
        _loadAuthors(silent: true);
      case 6:
        _loadAuditLogs(silent: true);
    }
  }

  Future<void> _loadAllData() async {
    await Future.wait([
      _loadStats(),
      _loadReports(),
      _loadStories(),
      _loadTrashStories(),
      _loadCategories(),
      _loadAuthors(),
      _loadAuditLogs(),
    ]);
  }

  Future<void> _loadStats({bool silent = false}) async {
    if (!silent) setState(() => _isLoadingStats = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      // The global retention purge is admin-only; curators keep full CMS access
      // but never trigger it. A missing/unreadable profile falls back to `false`.
      String? actorRole;
      try {
        actorRole = (await ref.read(currentUserProfileProvider.future))?.role;
      } catch (_) {
        actorRole = null;
      }
      final stats = await repo.getStats(
        triggerPurge: AdminRepository.canTriggerPurge(actorRole),
      );
      if (mounted) {
        setState(() {
          _stats = stats;
          _isLoadingStats = false;
        });
      }
    } catch (e) {
      debugPrint('[AdminCMS] Error loading stats: $e');
      if (mounted && !silent) {
        setState(() => _isLoadingStats = false);
      }
    }
  }

  Future<void> _loadReports({bool silent = false}) async {
    if (!silent) setState(() => _isLoadingReports = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      final filter = _reportStatusFilter == 'all' ? null : _reportStatusFilter;
      final reports = await repo.getReports(statusFilter: filter);
      if (mounted) {
        setState(() {
          _reports = reports;
          _isLoadingReports = false;
        });
      }
    } catch (e) {
      debugPrint('[AdminCMS] Error loading reports: $e');
      if (mounted && !silent) {
        setState(() => _isLoadingReports = false);
      }
    }
  }

  Future<void> _loadStories({bool silent = false}) async {
    if (!silent) setState(() => _isLoadingStories = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      final filter = _storyStatusFilter == 'all' ? null : _storyStatusFilter;
      final query = _storySearchController.text.trim().isEmpty
          ? null
          : _storySearchController.text.trim();
      final stories = await repo.getAllStoriesAdmin(
        statusFilter: filter,
        searchQuery: query,
      );
      if (mounted) {
        setState(() {
          _stories = stories;
          _isLoadingStories = false;
        });
      }
    } catch (e) {
      debugPrint('[AdminCMS] Error loading stories: $e');
      if (mounted && !silent) {
        setState(() => _isLoadingStories = false);
      }
    }
  }

  Future<void> _loadTrashStories({bool silent = false}) async {
    if (!silent) setState(() => _isLoadingTrash = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      final trash = await repo.getAllStoriesAdmin(statusFilter: 'deleted');
      if (mounted) {
        setState(() {
          _trashStories = trash;
          _isLoadingTrash = false;
        });
      }
    } catch (e) {
      debugPrint('[AdminCMS] Error loading trash scrolls: $e');
      if (mounted && !silent) {
        setState(() => _isLoadingTrash = false);
      }
    }
  }

  Future<void> _loadCategories({bool silent = false}) async {
    if (!silent) setState(() => _isLoadingCategories = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      final categories = await repo.getCategories();
      if (mounted) {
        setState(() {
          _categories = categories;
          _isLoadingCategories = false;
        });
      }
    } catch (e) {
      debugPrint('[AdminCMS] Error loading categories: $e');
      if (mounted && !silent) {
        setState(() => _isLoadingCategories = false);
      }
    }
  }

  Future<void> _loadAuthors({bool silent = false}) async {
    if (!silent) setState(() => _isLoadingAuthors = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      final query = _authorSearchController.text.trim().isEmpty
          ? null
          : _authorSearchController.text.trim();
      final authors = await repo.getAllAuthorsAdmin(searchQuery: query);
      if (mounted) {
        setState(() {
          _authors = authors;
          _isLoadingAuthors = false;
        });
      }
    } catch (e) {
      debugPrint('[AdminCMS] Error loading authors: $e');
      if (mounted && !silent) {
        setState(() => _isLoadingAuthors = false);
      }
    }
  }

  Future<void> _loadAuditLogs({bool silent = false}) async {
    if (!silent) setState(() => _isLoadingAuditLogs = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      final filter = _auditTypeFilter == 'all' ? null : _auditTypeFilter;
      final logs = await repo.getAuditLogs(targetTypeFilter: filter);
      if (mounted) {
        setState(() {
          _auditLogs = logs;
          _isLoadingAuditLogs = false;
        });
      }
    } catch (e) {
      debugPrint('[AdminCMS] Error loading audit logs: $e');
      if (mounted && !silent) {
        setState(() => _isLoadingAuditLogs = false);
      }
    }
  }

  Future<void> _handleUpdateReportStatus(
    AdminReportModel report,
    String newStatus,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      final idx = _reports.indexWhere((r) => r.id == report.id);
      if (idx != -1) {
        _reports[idx] = _reports[idx].copyWith(status: newStatus);
      }
    });

    try {
      final repo = ref.read(adminRepositoryProvider);
      await repo.updateReportStatus(
        report.id,
        newStatus,
        storyTitle: report.storyTitle,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text('Report marked as $newStatus.'),
          backgroundColor: newStatus == 'reviewed'
              ? AppColors.accentPrimary
              : AppColors.mutedCocoa,
        ),
      );
      _loadReports(silent: true);
      _loadStats(silent: true);
      _loadAuditLogs(silent: true);
    } catch (e) {
      _loadReports();
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to update report: $e')),
      );
    }
  }

  Future<void> _handleModerateStory(
    String storyId, {
    required bool unmoderate,
    required String storyTitle,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      final sIdx = _stories.indexWhere((s) => s.id == storyId);
      if (sIdx != -1) {
        _stories[sIdx] = _stories[sIdx].copyWith(
          status: unmoderate ? 'published' : 'moderated',
        );
      }
      final rIdx = _reports.indexWhere((r) => r.storyId == storyId);
      if (rIdx != -1) {
        _reports[rIdx] = _reports[rIdx].copyWith(
          storyStatus: unmoderate ? 'published' : 'moderated',
        );
      }
    });

    try {
      final repo = ref.read(adminRepositoryProvider);
      await repo.moderateStory(
        storyId,
        unmoderate: unmoderate,
        storyTitle: storyTitle,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            unmoderate
                ? 'Tale unveiled and returned to sanctuary.'
                : 'Tale has been veiled under moderation shelter.',
          ),
        ),
      );
      _loadStories();
      _loadReports();
      _loadStats();
      _loadAuditLogs();
    } catch (e) {
      _loadStories();
      _loadReports();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Action failed: ${e.toString().replaceAll('Exception: ', '')}',
          ),
        ),
      );
    }
  }

  Future<void> _handleSoftDeleteStory(String storyId, String title) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(ctx),
        title: Text(
          'Move Scroll to Trash?',
          style: AppTypography.storyHeading.copyWith(
            fontSize: 18,
            color: AppColors.error,
          ),
        ),
        content: Text(
          'Move "$title" to trash? It will be safely retained for 14 days and can be restored anytime before it is permanently purged.',
          style: AppTypography.uiBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Move to Trash (14d)'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final repo = ref.read(adminRepositoryProvider);
      await repo.softDeleteStory(storyId, storyTitle: title);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Scroll moved to trash (safely retained for 14 days).'),
        ),
      );
      _loadStories(silent: true);
      _loadTrashStories(silent: true);
      _loadReports(silent: true);
      _loadStats(silent: true);
      _loadAuditLogs(silent: true);
      ref.invalidate(feedStoriesProvider);
      ref.invalidate(exploreStoriesProvider);
      ref.invalidate(myPublishedStoriesProvider);
      ref.invalidate(myDraftStoriesProvider);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to delete scroll: $e')),
      );
    }
  }

  Future<void> _handleRestoreStory(String storyId, String title) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(ctx),
        title: Text(
          'Restore Scroll to Sanctuary?',
          style: AppTypography.storyHeading.copyWith(
            fontSize: 18,
            color: AppColors.accentPrimary,
          ),
        ),
        content: Text(
          'Restore "$title" back into the reading sanctuary? It will become visible again to readers.',
          style: AppTypography.uiBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentPrimary,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restore Scroll'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final repo = ref.read(adminRepositoryProvider);
      await repo.restoreStory(storyId, storyTitle: title);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Scroll "$title" restored to sanctuary successfully.'),
        ),
      );
      _loadStories(silent: true);
      _loadTrashStories(silent: true);
      _loadReports(silent: true);
      _loadStats(silent: true);
      _loadAuditLogs(silent: true);
      ref.invalidate(feedStoriesProvider);
      ref.invalidate(exploreStoriesProvider);
      ref.invalidate(myPublishedStoriesProvider);
      ref.invalidate(myDraftStoriesProvider);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to restore scroll: $e')),
      );
    }
  }

  Future<void> _handlePermanentDeleteStory(String storyId, String title) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(ctx),
        title: Text(
          'Permanently Purge Scroll?',
          style: AppTypography.storyHeading.copyWith(
            fontSize: 18,
            color: AppColors.error,
          ),
        ),
        content: Text(
          'Permanently erase "$title" immediately? This bypasses the 14-day retention and cannot be undone.',
          style: AppTypography.uiBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Purge Permanently'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final repo = ref.read(adminRepositoryProvider);
      await repo.permanentlyDeleteStory(storyId, storyTitle: title);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Scroll "$title" permanently purged from database.'),
        ),
      );
      _loadStories(silent: true);
      _loadTrashStories(silent: true);
      _loadReports(silent: true);
      _loadStats(silent: true);
      _loadAuditLogs(silent: true);
      ref.invalidate(feedStoriesProvider);
      ref.invalidate(exploreStoriesProvider);
      ref.invalidate(myPublishedStoriesProvider);
      ref.invalidate(myDraftStoriesProvider);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to purge scroll: $e')),
      );
    }
  }

  Future<void> _handleAdminDeleteReportedStory(AdminReportModel report) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(ctx),
        title: Text(
          'Move Reported Tale to Trash?',
          style: AppTypography.storyHeading.copyWith(
            fontSize: 18,
            color: AppColors.error,
          ),
        ),
        content: Text(
          'Move "${report.storyTitle}" by ${report.storyAuthor ?? "author"} to trash? It will be removed from the sanctuary, safely kept for 14 days (restorable), and this report will be marked as reviewed.',
          style: AppTypography.uiBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Move to Trash (14d)'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final repo = ref.read(adminRepositoryProvider);
      await repo.softDeleteStory(report.storyId, storyTitle: report.storyTitle);

      if (report.status == 'pending') {
        await repo.updateReportStatus(
          report.id,
          'reviewed',
          storyTitle: report.storyTitle,
        );
      }

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Story "${report.storyTitle}" moved to 14-day retention trash.',
          ),
          action: SnackBarAction(
            label: 'View in Trash',
            textColor: Colors.amber,
            onPressed: () {
              _loadTrashStories();
              _tabController.animateTo(3);
            },
          ),
        ),
      );

      _loadStories(silent: true);
      _loadTrashStories(silent: true);
      _loadReports(silent: true);
      _loadStats(silent: true);
      _loadAuditLogs(silent: true);
      ref.invalidate(feedStoriesProvider);
      ref.invalidate(exploreStoriesProvider);
      ref.invalidate(myPublishedStoriesProvider);
      ref.invalidate(myDraftStoriesProvider);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to delete story: $e')),
      );
    }
  }

  Future<void> _handleUpdateUserRole(
    AdminAuthorModel author,
    String newRole,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final currentProfile = ref.read(currentUserProfileProvider).value;
    if (currentProfile?.role != 'admin') {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Authority denied: Only administrators can modify scribe roles or ban authors.',
          ),
        ),
      );
      return;
    }

    final isPromotion = newRole == 'curator';
    final actionLabel = isPromotion ? 'Appoint as Curator' : 'Demote to Writer';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(ctx),
        title: Text(
          actionLabel,
          style: AppTypography.storyHeading.copyWith(fontSize: 18),
        ),
        content: Text(
          isPromotion
              ? 'Grant Curator privileges to "${author.penName}"? They will gain authority to review reports, shelter stories, and manage realms.'
              : 'Revoke Curator privileges from "${author.penName}"? They will return to standard reader/writer status.',
          style: AppTypography.uiBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isPromotion
                  ? AppColors.accentPrimary
                  : AppColors.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isPromotion ? 'Confirm Appointment' : 'Revoke Role'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      final idx = _authors.indexWhere((a) => a.id == author.id);
      if (idx != -1) {
        _authors[idx] = _authors[idx].copyWith(role: newRole);
      }
    });

    try {
      final repo = ref.read(adminRepositoryProvider);
      await repo.updateAuthorRole(
        authorId: author.id,
        newRole: newRole,
        authorPenName: author.penName,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text('Role for "${author.penName}" updated to $newRole.'),
        ),
      );
      _loadAuthors();
      _loadStats();
      _loadAuditLogs();
      ref.invalidate(currentUserProfileProvider);
    } catch (e) {
      _loadAuthors();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Failed to update role: ${e.toString().replaceAll('Exception: ', '')}',
          ),
        ),
      );
    }
  }

  void _showForgeOrEditCategoryDialog({CategoryModel? existingCategory}) {
    final nameCtrl = TextEditingController(text: existingCategory?.name ?? '');
    final descCtrl = TextEditingController(
      text: existingCategory?.description ?? '',
    );
    final isEditing = existingCategory != null;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(ctx),
        title: Text(
          isEditing ? 'Refine Realm' : 'Forge New Realm',
          style: AppTypography.storyHeading.copyWith(fontSize: 18),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Realm / Category Name',
                style: AppTypography.uiHeadline.copyWith(fontSize: 13),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'e.g. Philosophy, Nostalgia, Whispers',
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Description (Optional)',
                style: AppTypography.uiHeadline.copyWith(fontSize: 13),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'A brief poetic essence of this realm...',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentPrimary,
            ),
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              Navigator.of(ctx).pop();
              final messenger = ScaffoldMessenger.of(context);
              final repo = ref.read(adminRepositoryProvider);
              try {
                if (isEditing) {
                  await repo.updateCategory(
                    id: existingCategory.id,
                    name: name,
                    description: descCtrl.text.trim(),
                  );
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Realm "$name" updated successfully.'),
                    ),
                  );
                } else {
                  await repo.createCategory(
                    name: name,
                    description: descCtrl.text.trim(),
                  );
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Realm "$name" forged into existence.'),
                      backgroundColor: AppColors.burntSienna,
                    ),
                  );
                }
                await _loadCategories();
                _loadStats(silent: true);
                _loadAuditLogs(silent: true);
                ref.invalidate(categoriesProvider);
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(e.toString().replaceAll('Exception: ', '')),
                    backgroundColor: AppColors.error,
                  ),
                );
              }
            },
            child: Text(isEditing ? 'Save Changes' : 'Forge Realm'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDeleteCategory(CategoryModel category) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(ctx),
        title: Text(
          'Dissolve Realm',
          style: AppTypography.storyHeading.copyWith(
            fontSize: 18,
            color: AppColors.error,
          ),
        ),
        content: Text(
          'Only an empty realm can be dissolved. Move the stories in '
          '"${category.name}" to another realm first.',
          style: AppTypography.uiBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Dissolve'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final repo = ref.read(adminRepositoryProvider);
      await repo.deleteCategory(category.id, categoryName: category.name);
      messenger.showSnackBar(
        SnackBar(content: Text('Realm "${category.name}" dissolved.')),
      );
      _loadCategories();
      _loadStats();
      _loadAuditLogs();
      ref.invalidate(categoriesProvider);
    } catch (e) {
      final message = e.toString().replaceFirst('Exception: ', '').trim();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            message.isEmpty ? 'Could not dissolve this realm.' : message,
          ),
        ),
      );
    }
  }

  Future<void> _openStoryReader({
    required String storyId,
    required String fallbackTitle,
    String? fallbackContent,
    String? fallbackAuthor,
    String? fallbackStatus,
    bool isAnonymous = false,
  }) async {
    StoryModel? targetStory;

    try {
      targetStory = _stories.firstWhere((s) => s.id == storyId);
    } catch (_) {}

    if (targetStory == null || targetStory.content.isEmpty) {
      try {
        final client = Supabase.instance.client;
        final res = await client
            .from('stories')
            .select('*, categories:category_id(name, slug)')
            .eq('id', storyId)
            .maybeSingle();

        if (res != null) {
          final isAnon = res['is_anonymous'] as bool? ?? isAnonymous;
          String author = fallbackAuthor ?? 'Anonymous Scribe';
          String? moderationAuthorName;

          if (res['user_id'] != null) {
            try {
              final pRes = await client
                  .from('profiles')
                  .select('pen_name')
                  .eq('id', res['user_id'])
                  .maybeSingle();
              final accountName = pRes?['pen_name'] as String?;
              if (isAnon) {
                moderationAuthorName = accountName ?? res['user_id'] as String;
              } else if (accountName != null) {
                author = accountName;
              }
            } catch (_) {
              if (isAnon) moderationAuthorName = res['user_id'] as String;
            }
          }

          String catName = 'General';
          String catSlug = 'general';
          if (res['categories'] != null && res['categories'] is Map) {
            catName = res['categories']['name'] as String? ?? 'General';
            catSlug = res['categories']['slug'] as String? ?? 'general';
          }

          targetStory = StoryModel(
            id: res['id'] as String,
            userId: res['user_id'] as String?,
            categoryId: res['category_id'] as String? ?? '',
            categoryName: catName,
            categorySlug: catSlug,
            title: res['title'] as String? ?? fallbackTitle,
            content: res['content'] as String? ?? fallbackContent ?? '',
            isAnonymous: isAnon,
            authorName: isAnon ? 'Anonymous Scribe' : author,
            moderationAuthorName: moderationAuthorName,
            coverUrl: res['cover_url'] as String?,
            createdAt: res['created_at'] != null
                ? DateTime.tryParse(res['created_at'] as String) ??
                      DateTime.now()
                : DateTime.now(),
            deletedAt: res['deleted_at'] != null
                ? DateTime.tryParse(res['deleted_at'] as String)
                : null,
            deletedByCurator: res['deleted_by_curator'] as bool? ?? false,
            status: res['status'] as String? ?? fallbackStatus ?? 'published',
            viewsCount: (res['views_count'] as num?)?.toInt() ?? 0,
            likesCount: (res['likes_count'] as num?)?.toInt() ?? 0,
          );
        }
      } catch (e) {
        debugPrint('[AdminCMS] Story fetch for reader notice: $e');
      }
    }

    targetStory ??= StoryModel(
      id: storyId,
      categoryId: '',
      categoryName: 'General',
      categorySlug: 'general',
      title: fallbackTitle,
      content: (fallbackContent != null && fallbackContent.trim().isNotEmpty)
          ? fallbackContent
          : 'This scroll is held in sanctuary. The author has not yet appended additional prose.',
      isAnonymous: isAnonymous,
      authorName: fallbackAuthor ?? 'Anonymous Scribe',
      createdAt: DateTime.now(),
      status: fallbackStatus ?? 'published',
    );

    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => StoryReaderScreen(story: targetStory!),
        ),
      );
    }
  }

  Future<void> _showWarningDialog({
    required String targetUserId,
    required String targetType,
    required String targetName,
    String? storyId,
    String? targetTitle,
  }) async {
    final controller = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(ctx),
        title: Text(
          'Send warning',
          style: AppTypography.storyHeading.copyWith(fontSize: 18),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('To: $targetName', style: AppTypography.uiBodyMedium),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Warning reason',
                hintText: 'Explain which rule was violated and what action is needed.',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.pop(ctx, controller.text.trim());
              }
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (message == null || !mounted) return;
    try {
      await ref
          .read(adminRepositoryProvider)
          .sendUserWarning(
            targetUserId: targetUserId,
            targetType: targetType,
            storyId: storyId,
            targetTitle: targetTitle ?? targetName,
            message: message,
          );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Warning sent.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send warning: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentProfile = ref.watch(currentUserProfileProvider).value;
    final isSuperAdmin = currentProfile?.role == 'admin';
    final canModerate = currentProfile?.isAdmin == true;

    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundLight,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text("Curator's Chamber", style: AppTypography.pageHeader),
        actions: [
          IconButton(
            icon: Badge.count(
              count: _stats?.deletedStories ?? 0,
              isLabelVisible: (_stats?.deletedStories ?? 0) > 0,
              backgroundColor: AppColors.error,
              textColor: Colors.white,
              child: const Icon(Icons.delete_outline, color: AppColors.error),
            ),
            tooltip: 'Trash Chamber (14d)',
            onPressed: () {
              _tabController.animateTo(3);
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: AppColors.textPrimary),
            tooltip: 'Refresh All Chambers',
            onPressed: _loadAllData,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.surfaceWarm,
              border: Border(
                top: BorderSide(color: AppColors.hairline, width: 0.8),
                bottom: BorderSide(color: AppColors.hairline, width: 0.8),
              ),
            ),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppColors.burntSienna,
              unselectedLabelColor: AppColors.mutedCocoa,
              indicatorColor: AppColors.burntSienna,
              indicatorWeight: 2.5,
              indicatorSize: TabBarIndicatorSize.label,
              labelPadding: const EdgeInsets.symmetric(horizontal: 14),
              labelStyle: AppTypography.uiBodyMedium.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
              unselectedLabelStyle: AppTypography.uiBody.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              tabs: const [
                Tab(
                  height: 42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.dashboard_outlined, size: 15),
                      SizedBox(width: 6),
                      Text('Pulse'),
                    ],
                  ),
                ),
                Tab(
                  height: 42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.shield_outlined, size: 15),
                      SizedBox(width: 6),
                      Text('Moderation'),
                    ],
                  ),
                ),
                Tab(
                  height: 42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.menu_book_outlined, size: 15),
                      SizedBox(width: 6),
                      Text('Scrolls'),
                    ],
                  ),
                ),
                Tab(
                  height: 42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.delete_outline,
                        size: 15,
                        color: AppColors.error,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Trash (14d)',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ],
                  ),
                ),
                Tab(
                  height: 42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.category_outlined, size: 15),
                      SizedBox(width: 6),
                      Text('Realms'),
                    ],
                  ),
                ),
                Tab(
                  height: 42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.people_outline, size: 15),
                      SizedBox(width: 6),
                      Text('Scribes'),
                    ],
                  ),
                ),
                Tab(
                  height: 42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.history_edu_outlined, size: 15),
                      SizedBox(width: 6),
                      Text('Audit Logs'),
                    ],
                  ),
                ),
                Tab(
                  height: 42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.mode_comment_outlined, size: 15),
                      SizedBox(width: 6),
                      Text('Comment Reports'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          AdminPulseTab(
            stats: _stats,
            isLoading: _isLoadingStats,
            onRefresh: _loadStats,
            onNavigateToTab: (index, {filter}) {
              if (filter != null) {
                setState(() => _storyStatusFilter = filter);
                _loadStories();
              }
              _tabController.animateTo(index);
            },
            onForgeRealm: () => _showForgeOrEditCategoryDialog(),
          ),
          AdminModerationTab(
            reports: _reports,
            isLoading: _isLoadingReports,
            statusFilter: _reportStatusFilter,
            onStatusFilterChanged: (filter) {
              setState(() => _reportStatusFilter = filter);
              _loadReports();
            },
            onRefresh: _loadReports,
            onReadTale: (report) {
              _openStoryReader(
                storyId: report.storyId,
                fallbackTitle: report.storyTitle,
                fallbackContent: report.storyContent,
                fallbackAuthor: report.storyAuthor,
                fallbackStatus: report.storyStatus,
                isAnonymous: report.isStoryAnonymous,
              );
            },
            onUpdateStatus: _handleUpdateReportStatus,
            onModerateStory: (storyId, title, unmoderate) {
              _handleModerateStory(
                storyId,
                unmoderate: unmoderate,
                storyTitle: title,
              );
            },
            onDeleteStory: _handleAdminDeleteReportedStory,
            onRestoreStory: _handleRestoreStory,
            onPermanentDeleteStory: _handlePermanentDeleteStory,
          ),
          AdminScrollsTab(
            stories: _stories,
            isLoading: _isLoadingStories,
            statusFilter: _storyStatusFilter,
            searchController: _storySearchController,
            onSearchSubmitted: (_) => _loadStories(),
            onClearSearch: () {
              _storySearchController.clear();
              _loadStories();
            },
            onStatusFilterChanged: (filter) {
              setState(() => _storyStatusFilter = filter);
              _loadStories();
            },
            onRefresh: _loadStories,
            onReadStory: (story) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => StoryReaderScreen(story: story),
                ),
              );
            },
            onRestoreStory: _handleRestoreStory,
            onPermanentDeleteStory: _handlePermanentDeleteStory,
            onModerateStory: (storyId, title, unmoderate) {
              _handleModerateStory(
                storyId,
                unmoderate: unmoderate,
                storyTitle: title,
              );
            },
            onSoftDeleteStory: _handleSoftDeleteStory,
            onSendWarning: (story) async {
              final userId = story.userId;
              if (userId == null) return;
              await _showWarningDialog(
                targetUserId: userId,
                targetType: 'story',
                targetName: story.isAnonymous
                    ? 'Anonymous author · ${story.moderationAuthorName ?? "Unknown account"}'
                    : story.authorName,
                storyId: story.id,
                targetTitle: story.title,
              );
            },
          ),
          AdminTrashTab(
            stories: _trashStories,
            isLoading: _isLoadingTrash,
            onRefresh: _loadTrashStories,
            onReadStory: (story) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => StoryReaderScreen(story: story),
                ),
              );
            },
            onRestoreStory: _handleRestoreStory,
            onPermanentDeleteStory: _handlePermanentDeleteStory,
          ),
          AdminRealmsTab(
            categories: _categories,
            isLoading: _isLoadingCategories,
            onRefresh: _loadCategories,
            onForgeRealm: () => _showForgeOrEditCategoryDialog(),
            onEditRealm: (cat) =>
                _showForgeOrEditCategoryDialog(existingCategory: cat),
            onDeleteRealm: _handleDeleteCategory,
          ),
          AdminScribesTab(
            authors: _authors,
            isLoading: _isLoadingAuthors,
            searchController: _authorSearchController,
            isSuperAdmin: isSuperAdmin,
            canModerate: canModerate,
            currentUserId: currentProfile?.id,
            onSendWarning: (author) => _showWarningDialog(
              targetUserId: author.id,
              targetType: 'profile',
              targetName: author.penName,
            ),
            onSearchSubmitted: (_) => _loadAuthors(),
            onClearSearch: () {
              _authorSearchController.clear();
              _loadAuthors();
            },
            onRefresh: _loadAuthors,
            onUpdateUserRole: _handleUpdateUserRole,
          ),
          AdminAuditLogsTab(
            auditLogs: _auditLogs,
            isLoading: _isLoadingAuditLogs,
            typeFilter: _auditTypeFilter,
            onTypeFilterChanged: (filter) {
              setState(() => _auditTypeFilter = filter);
              _loadAuditLogs();
            },
            onRefresh: _loadAuditLogs,
          ),
          const CommentModerationScreen(embedded: true),
        ],
      ),
    );
  }
}
