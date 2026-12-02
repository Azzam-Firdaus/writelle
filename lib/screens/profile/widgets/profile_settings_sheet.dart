import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/writelle_logo.dart';
import '../../../core/widgets/writtle_edit_ethos_sheet.dart';
import '../../../models/user_profile_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/feed_provider.dart';
import '../../admin/admin_cms_screen.dart';
import '../../admin/comment_moderation_screen.dart';
import '../../legal/privacy_policy_screen.dart';
import '../../legal/terms_of_service_screen.dart';

/// Clean, dedicated Settings & Account Management Bottom Sheet for ProfileScreen.
class ProfileSettingsSheet {
  static void show(
    BuildContext context,
    WidgetRef ref, {
    required UserProfileModel? profile,
    required Future<void> Function(UserProfileModel?) onOpenEditProfile,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    height: 4,
                    width: 36,
                    decoration: BoxDecoration(
                      color: AppColors.hairline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // SECTION 1: ACCOUNT & IDENTITY
                _buildSectionHeader(context, 'ACCOUNT & IDENTITY'),
                ListTile(
                  leading: const Icon(
                    Icons.edit_outlined,
                    color: AppColors.burntSienna,
                  ),
                  title: const Text('Edit Identity & Portrait'),
                  subtitle: const Text(
                    'Customize avatar, pen name, and bio',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: AppColors.mutedCocoa,
                  ),
                  onTap: () {
                    Navigator.of(bottomCtx).pop();
                    onOpenEditProfile(profile);
                  },
                ),

                // SECTION 2: CURATION & PLATFORM (Curators/Admins Only)
                if (profile?.isAdmin == true ||
                    profile?.isSuperAdmin == true) ...[
                  const Divider(),
                  _buildSectionHeader(context, 'CURATION & PLATFORM'),
                  if (profile?.isAdmin == true)
                    ListTile(
                      leading: const Icon(
                        Icons.admin_panel_settings,
                        color: AppColors.burntSienna,
                      ),
                      title: Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'Curator Chamber',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.burntSienna.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'ADMIN CMS',
                              style: TextStyle(
                                color: AppColors.burntSienna,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: const Text(
                        'Platform moderation & management',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: AppColors.mutedCocoa,
                      ),
                      onTap: () {
                        Navigator.of(bottomCtx).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AdminCmsScreen(),
                          ),
                        );
                      },
                    ),
                  if (profile?.isAdmin == true)
                    ListTile(
                      leading: const Icon(
                        Icons.forum_outlined,
                        color: AppColors.burntSienna,
                      ),
                      title: const Text('Comment Moderation'),
                      subtitle: const Text(
                        'Review reported community comments',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: AppColors.mutedCocoa,
                      ),
                      onTap: () {
                        Navigator.of(bottomCtx).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const CommentModerationScreen(),
                          ),
                        );
                      },
                    ),
                  if (profile?.isSuperAdmin == true)
                    ListTile(
                      leading: const Icon(
                        Icons.edit_note,
                        color: AppColors.burntSienna,
                      ),
                      title: const Text('Edit The Writelle Ethos'),
                      subtitle: const Text(
                        'Customize homepage quotes & philosophical subtext',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: AppColors.mutedCocoa,
                      ),
                      onTap: () {
                        Navigator.of(bottomCtx).pop();
                        WrittleEditEthosSheet.show(context);
                      },
                    ),
                ],

                // SECTION 3: INFORMATION & LEGAL
                const Divider(),
                _buildSectionHeader(context, 'INFORMATION & GUIDELINES'),
                ListTile(
                  leading: const Icon(
                    Icons.auto_stories_outlined,
                    color: AppColors.mutedCocoa,
                  ),
                  title: const Text('About & Legal Guidelines'),
                  subtitle: const Text(
                    'About Writelle, Privacy Policy & Terms of Service',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: AppColors.mutedCocoa,
                  ),
                  onTap: () {
                    Navigator.of(bottomCtx).pop();
                    _showAboutAndLegalSheet(context);
                  },
                ),

                // SECTION 4: SESSION & ACCOUNT DANGER ZONE
                const Divider(),
                _buildSectionHeader(context, 'SESSION & ACCOUNT'),
                ListTile(
                  leading: const Icon(
                    Icons.logout,
                    color: AppColors.mutedCocoa,
                  ),
                  title: const Text('Depart from Sanctuary (Sign Out)'),
                  onTap: () async {
                    Navigator.of(bottomCtx).pop();
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        backgroundColor: AppColors.surface(context),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        title: const Text('Sign Out'),
                        content: const Text(
                          'Are you sure you wish to depart from your Writelle sanctuary?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(c).pop(false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.burntSienna,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => Navigator.of(c).pop(true),
                            child: const Text('Depart'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      await ref.read(authRepositoryProvider).signOut();
                      ref.invalidate(currentUserProfileProvider);
                      ref.invalidate(myPublishedStoriesProvider);
                      ref.invalidate(myDraftStoriesProvider);
                      ref.invalidate(bookmarkedStoriesProvider);
                      ref.invalidate(feedStoriesProvider);
                      ref.invalidate(exploreStoriesProvider);
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.shield_outlined,
                    color: AppColors.error,
                  ),
                  title: const Text(
                    'Account Closure & Deletion',
                    style: TextStyle(
                      color: AppColors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'Permanently delete account and all authored tales',
                    style: TextStyle(fontSize: 12, color: AppColors.error),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: AppColors.error,
                  ),
                  onTap: () {
                    Navigator.of(bottomCtx).pop();
                    _showAccountDeletionSheet(context, ref);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
      child: Text(
        title,
        style: AppTypography.kicker.copyWith(
          fontSize: 10,
          letterSpacing: 1.2,
          color: AppColors.mutedCocoa,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  static void _showAboutAndLegalSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (legalCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    height: 4,
                    width: 36,
                    decoration: BoxDecoration(
                      color: AppColors.hairline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  child: Text(
                    'About & Legal Guidelines',
                    style: AppTypography.storyHeading.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimaryColor(context),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  child: Text(
                    'Writelle v1.0.0 • Sanctuary of Words',
                    style: AppTypography.captionMeta.copyWith(
                      color: AppColors.textSecondaryColor(context),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Divider(),
                ListTile(
                  leading: const Icon(
                    Icons.info_outline,
                    color: AppColors.burntSienna,
                  ),
                  title: const Text('About Writelle'),
                  subtitle: const Text(
                    'Platform ethos, version, and copyright',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: AppColors.mutedCocoa,
                  ),
                  onTap: () {
                    Navigator.of(legalCtx).pop();
                    _showCustomAboutDialog(context);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.privacy_tip_outlined,
                    color: AppColors.burntSienna,
                  ),
                  title: const Text('Privacy Policy'),
                  subtitle: const Text(
                    'Review data handling, retention & user rights',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: AppColors.mutedCocoa,
                  ),
                  onTap: () {
                    Navigator.of(legalCtx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PrivacyPolicyScreen(),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.description_outlined,
                    color: AppColors.burntSienna,
                  ),
                  title: const Text('Terms of Service'),
                  subtitle: const Text(
                    'Community guidelines & zero-tolerance EULA',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: AppColors.mutedCocoa,
                  ),
                  onTap: () {
                    Navigator.of(legalCtx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const TermsOfServiceScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static void _showCustomAboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.hairline),
        ),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.softParchment,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.hairline),
              ),
              child: const WritelleLogo(height: 48, width: 48),
            ),
            const SizedBox(height: 14),
            Text(
              'Writelle',
              style: AppTypography.displayTitle.copyWith(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimaryColor(context),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'SANCTUARY OF WORDS • v1.0.0',
              style: AppTypography.kicker.copyWith(
                fontSize: 10,
                letterSpacing: 1.2,
                color: AppColors.burntSienna,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.softParchment.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.hairline),
              ),
              child: Text(
                'A tranquil sanctuary for stories, personal reflections, and honest literature. Designed for reading with stillness and crafting words without noise.',
                textAlign: TextAlign.center,
                style: AppTypography.uiBody.copyWith(
                  fontSize: 12.5,
                  height: 1.5,
                  color: AppColors.textSecondaryColor(context),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Crafted with quiet devotion • 2026',
              style: AppTypography.captionMeta.copyWith(
                fontSize: 11,
                color: AppColors.mutedCocoa,
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () {
                showLicensePage(
                  context: context,
                  applicationName: 'Writelle',
                  applicationVersion: '1.0.0',
                  applicationIcon: const WritelleLogo(height: 40, width: 40),
                  applicationLegalese: 'A tranquil sanctuary for stories, expressions, and honest thoughts.',
                );
              },
              child: Text(
                'Third-Party Open Source Licenses',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondaryColor(context)
                      .withValues(alpha: 0.8),
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
        actions: [
          Center(
            child: TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.burntSienna,
                textStyle: const TextStyle(fontWeight: FontWeight.bold),
              ),
              child: const Text('Close'),
            ),
          ),
        ],
      ),
    );
  }

  static void _showAccountDeletionSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (delCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    height: 4,
                    width: 36,
                    decoration: BoxDecoration(
                      color: AppColors.hairline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.delete_forever_outlined,
                        color: AppColors.error,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Account Deletion & Closure',
                        style: AppTypography.storyHeading.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'This action permanently closes your sanctuary account and deletes all your authored stories, drafts, bookmarks, likes, followers, and profile identity.',
                  style: AppTypography.uiBody.copyWith(
                    fontSize: 13,
                    height: 1.45,
                    color: AppColors.textSecondaryColor(context),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'In compliance with Google Play User Data policies, this action is permanent and cannot be undone. Data is erased immediately from production.',
                          style: AppTypography.captionMeta.copyWith(
                            fontSize: 11.5,
                            color: AppColors.error,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(delCtx).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: const BorderSide(color: AppColors.hairline),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: const Text('Cancel & Keep'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.error,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        onPressed: () {
                          Navigator.of(delCtx).pop();
                          _executeDeleteAccount(context, ref);
                        },
                        child: const Text('Delete Account'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Future<void> _executeDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 24),
            SizedBox(width: 8),
            Expanded(child: Text('Final Confirmation')),
          ],
        ),
        content: const Text(
          'Are you absolutely certain you wish to erase your account permanently? This step cannot be recalled.',
          style: TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Yes, Erase Permanently'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(authRepositoryProvider).deleteAccount();
        ref.invalidate(currentUserProfileProvider);
        ref.invalidate(myPublishedStoriesProvider);
        ref.invalidate(myDraftStoriesProvider);
        ref.invalidate(bookmarkedStoriesProvider);
        ref.invalidate(feedStoriesProvider);
        ref.invalidate(exploreStoriesProvider);

        messenger.showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.burntSienna,
            content: Text(
              'Your Writelle account and data have been permanently erased.',
            ),
          ),
        );
      } catch (err) {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: AppColors.error,
            content: Text('Failed to complete account deletion: $err'),
          ),
        );
      }
    }
  }
}
