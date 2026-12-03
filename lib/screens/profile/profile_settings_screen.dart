import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/writtle_edit_ethos_sheet.dart';
import '../../../models/user_profile_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/feed_provider.dart';
import '../admin/admin_cms_screen.dart';
import '../admin/comment_moderation_screen.dart';
import '../auth/login_screen.dart';
import '../legal/privacy_policy_screen.dart';
import '../legal/terms_of_service_screen.dart';
import 'about_writelle_screen.dart';

/// Full-page Settings destination opened from the Profile app bar.
///
/// Keeps the existing account categories (identity, curation, legal, session)
/// while replacing the previous modal sheet with a scrollable page.
class ProfileSettingsScreen extends ConsumerWidget {
  const ProfileSettingsScreen({super.key, required this.profile});

  final UserProfileModel? profile;

  static Future<void> open(
    BuildContext context, {
    required UserProfileModel? profile,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfileSettingsScreen(profile: profile),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = profile?.isAdmin == true;
    final isSuperAdmin = profile?.isSuperAdmin == true;
    final authRepo = ref.watch(authRepositoryProvider);
    final userEmail = authRepo.currentUser?.email;

    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        backgroundColor: AppColors.background(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: AppColors.textPrimaryColor(context),
          ),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Settings',
          style: AppTypography.pageHeader.copyWith(
            fontSize: 24,
            color: AppColors.textPrimaryColor(context),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionLabel('Sign-in & Security'),
              _SettingsGroup(
                children: [
                  _SettingsRow(
                    icon: Icons.mail_outline_rounded,
                    label: 'Change Email',
                    subtitle: userEmail,
                    onTap: () =>
                        _showChangeEmailDialog(context, ref, userEmail ?? ''),
                  ),
                  if (authRepo.canChangePassword)
                    _SettingsRow(
                      icon: Icons.lock_outline_rounded,
                      label: 'Change Password',
                      subtitle: 'Update account password securely',
                      onTap: () => _showChangePasswordSheet(context, ref),
                    ),
                ],
              ),

              if (isAdmin) ...[
                const _SectionLabel('Curation & Platform'),
                _SettingsGroup(
                  children: [
                    _SettingsRow(
                      icon: Icons.admin_panel_settings_outlined,
                      label: 'Curator Chamber',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AdminCmsScreen(),
                        ),
                      ),
                    ),
                    _SettingsRow(
                      icon: Icons.forum_outlined,
                      label: 'Comment Moderation',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CommentModerationScreen(),
                        ),
                      ),
                    ),
                    if (isSuperAdmin)
                      _SettingsRow(
                        icon: Icons.edit_note_rounded,
                        label: 'Edit The Writelle Ethos',
                        onTap: () => WrittleEditEthosSheet.show(context),
                      ),
                  ],
                ),
              ],

              const _SectionLabel('Information & Guidelines'),
              _SettingsGroup(
                children: [
                  _SettingsRow(
                    icon: Icons.info_outline_rounded,
                    label: 'About Writelle',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AboutWritelleScreen(),
                      ),
                    ),
                  ),
                  _SettingsRow(
                    icon: Icons.privacy_tip_outlined,
                    label: 'Privacy Policy',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PrivacyPolicyScreen(),
                      ),
                    ),
                  ),
                  _SettingsRow(
                    icon: Icons.description_outlined,
                    label: 'Terms of Service',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const TermsOfServiceScreen(),
                      ),
                    ),
                  ),
                ],
              ),

              const _SectionLabel('Session & Account'),
              _SettingsGroup(
                children: [
                  _SettingsRow(
                    icon: Icons.person_remove_outlined,
                    label: 'Account Closure & Deletion',
                    destructive: true,
                    onTap: () => _showAccountDeletionSheet(context, ref),
                  ),
                ],
              ),

              const SizedBox(height: 28),
              _SignOutButton(onTap: () => _confirmSignOut(context, ref)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
    if (confirmed != true) return;
    if (!context.mounted) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (_) {
      // The repository clears the cached session before revoking it remotely.
      // Continue to the login screen even if the remote call fails offline.
    }
    ref.invalidate(currentUserProfileProvider);
    ref.invalidate(myPublishedStoriesProvider);
    ref.invalidate(myDraftStoriesProvider);
    ref.invalidate(bookmarkedStoriesProvider);
    ref.invalidate(feedStoriesProvider);
    ref.invalidate(exploreStoriesProvider);

    if (!navigator.mounted) return;
    // Clear the whole stack so the signed-out session cannot return to
    // Settings or any authenticated screen with the back button.
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> _showChangeEmailDialog(
    BuildContext context,
    WidgetRef ref,
    String currentEmail,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final emailCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isSubmitting = false;
    String? inlineError;

    final updatedEmail = await showDialog<String>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surface(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Text(
                'Change Email',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Enter your new email address. A verification link will be sent to confirm the change.',
                        style: AppTypography.uiBody.copyWith(
                          fontSize: 13,
                          color: AppColors.textSecondaryColor(context),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        enabled: !isSubmitting,
                        decoration: const InputDecoration(
                          labelText: 'New Email',
                          hintText: 'name@example.com',
                          prefixIcon: Icon(Icons.mail_outline, size: 20),
                        ),
                        validator: (val) {
                          final trimmed = (val ?? '').trim();
                          if (trimmed.isEmpty) {
                            return 'Please enter a new email address.';
                          }
                          final emailRegex = RegExp(
                            r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                          );
                          if (!emailRegex.hasMatch(trimmed)) {
                            return 'Please enter a valid email address.';
                          }
                          if (trimmed.toLowerCase() ==
                              currentEmail.trim().toLowerCase()) {
                            return 'New email must be different from current email.';
                          }
                          return null;
                        },
                      ),
                      if (inlineError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          inlineError!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.burntSienna,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (!(formKey.currentState?.validate() ?? false)) {
                            return;
                          }
                          setDialogState(() {
                            isSubmitting = true;
                            inlineError = null;
                          });
                          final nextEmail = emailCtrl.text.trim();
                          try {
                            await ref
                                .read(authRepositoryProvider)
                                .updateEmail(newEmail: nextEmail);
                            if (dialogCtx.mounted) {
                              Navigator.of(dialogCtx).pop(nextEmail);
                            }
                          } catch (e) {
                            final msg = e
                                .toString()
                                .replaceFirst('Exception: ', '')
                                .trim();
                            setDialogState(() {
                              isSubmitting = false;
                              inlineError = msg.isEmpty
                                  ? 'Could not update email.'
                                  : msg;
                            });
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Update Email'),
                ),
              ],
            );
          },
        );
      },
    );

    emailCtrl.dispose();

    if (updatedEmail != null) {
      ref.invalidate(authStateProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Verification email sent to $updatedEmail. Please check your inbox to confirm.',
          ),
        ),
      );
    }
  }

  Future<void> _showChangePasswordSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final newPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool isUpdating = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) {
        return SafeArea(
          top: false,
          child: StatefulBuilder(
            builder: (ctx, setModalState) {
              final mediaQuery = MediaQuery.of(bottomCtx);
              final viewInsetsBottom = mediaQuery.viewInsets.bottom;
              final viewPaddingBottom = mediaQuery.viewPadding.bottom;
              final bottomPadding = viewInsetsBottom > 0
                  ? viewInsetsBottom + 16
                  : viewPaddingBottom + 28;

              return Padding(
                padding: EdgeInsets.fromLTRB(24, 16, 24, bottomPadding),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          height: 4,
                          width: 36,
                          decoration: BoxDecoration(
                            color: AppColors.borderLight,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Change Password',
                        style: AppTypography.storyHeading.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Set a new, secure password for entering your account.',
                        style: AppTypography.uiBody.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: newPassCtrl,
                        obscureText: obscureNew,
                        decoration: InputDecoration(
                          labelText: 'New Password',
                          hintText: 'At least 8 characters',
                          prefixIcon: const Icon(Icons.lock_outline, size: 20),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureNew
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setModalState(() => obscureNew = !obscureNew),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: confirmPassCtrl,
                        obscureText: obscureConfirm,
                        decoration: InputDecoration(
                          labelText: 'Confirm New Password',
                          hintText: 'Repeat new password',
                          prefixIcon: const Icon(Icons.lock_reset, size: 20),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureConfirm
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setModalState(
                              () => obscureConfirm = !obscureConfirm,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accentPrimary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: isUpdating
                            ? null
                            : () async {
                                final newPass = newPassCtrl.text.trim();
                                final confirmPass = confirmPassCtrl.text.trim();

                                if (newPass.length < 8) {
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Password must be at least 8 characters long.',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                if (newPass != confirmPass) {
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text('Passwords do not match.'),
                                    ),
                                  );
                                  return;
                                }

                                setModalState(() => isUpdating = true);
                                try {
                                  await ref
                                      .read(authRepositoryProvider)
                                      .updatePassword(newPassword: newPass);
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Password updated successfully!',
                                      ),
                                    ),
                                  );
                                } catch (e) {
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Could not update password: $e',
                                      ),
                                    ),
                                  );
                                } finally {
                                  setModalState(() => isUpdating = false);
                                }
                              },
                        child: isUpdating
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'Update Password',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );

    newPassCtrl.dispose();
    confirmPassCtrl.dispose();
  }

  void _showAccountDeletionSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (delCtx) {
        return SafeArea(
          child: SingleChildScrollView(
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
                  'This action permanently closes your sanctuary account and '
                  'deletes all your authored stories, drafts, bookmarks, likes, '
                  'followers, and profile identity.',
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
                    borderRadius: BorderRadius.circular(8),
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
                          'In compliance with Google Play User Data policies, '
                          'this action is permanent and cannot be undone. Data '
                          'is erased immediately from production.',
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
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          side: const BorderSide(color: AppColors.hairline),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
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
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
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

  Future<void> _executeDeleteAccount(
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
          'Are you absolutely certain you wish to erase your account '
          'permanently? This step cannot be recalled.',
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

    if (confirmed != true) return;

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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
      child: Text(
        label.toUpperCase(),
        style: AppTypography.kicker.copyWith(
          fontSize: 12,
          letterSpacing: 1.4,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondaryColor(context),
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          const Divider(
            height: 1,
            thickness: 1,
            indent: 80,
            endIndent: 16,
            color: AppColors.hairline,
          ),
        );
      }
      rows.add(children[i]);
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(children: rows),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final accent = destructive ? AppColors.error : AppColors.burntSienna;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: destructive ? 0.10 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 22, color: accent),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: AppTypography.uiBody.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimaryColor(context),
                      ),
                    ),
                    if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.captionMeta.copyWith(
                          fontSize: 12.5,
                          color: AppColors.textSecondaryColor(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: AppColors.textTertiaryColor(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignOutButton extends StatelessWidget {
  const _SignOutButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Material(
      color: AppColors.error.withValues(alpha: 0.08),
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: SizedBox(
          height: 56,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.logout_rounded,
                size: 20,
                color: AppColors.error,
              ),
              const SizedBox(width: 10),
              Text(
                'Sign Out',
                style: AppTypography.buttonText.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.error,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
