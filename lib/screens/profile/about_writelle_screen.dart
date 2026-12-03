import 'package:flutter/material.dart';

import '../../../core/constants/app_info.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/writelle_logo.dart';

/// Full-page version of the old "About Writelle" dialog.
class AboutWritelleScreen extends StatelessWidget {
  const AboutWritelleScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
          'About Writelle',
          style: AppTypography.pageHeader.copyWith(
            fontSize: 24,
            color: AppColors.textPrimaryColor(context),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.softParchment,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.hairline),
                  ),
                  child: const WritelleLogo(height: 64, width: 64),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                AppInfo.name,
                textAlign: TextAlign.center,
                style: AppTypography.displayTitle.copyWith(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimaryColor(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                AppInfo.tagline.toUpperCase(),
                textAlign: TextAlign.center,
                style: AppTypography.kicker.copyWith(
                  fontSize: 11,
                  letterSpacing: 1.6,
                  color: AppColors.burntSienna,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Version ${AppInfo.version} (${AppInfo.buildNumber})',
                textAlign: TextAlign.center,
                style: AppTypography.captionMeta.copyWith(
                  fontSize: 12,
                  color: AppColors.textSecondaryColor(context),
                ),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.softParchment.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.hairline),
                ),
                child: Text(
                  'A tranquil sanctuary for stories, personal reflections, and '
                  'honest literature. Designed for reading with stillness and '
                  'crafting words without noise.',
                  textAlign: TextAlign.center,
                  style: AppTypography.uiBody.copyWith(
                    fontSize: 13,
                    height: 1.55,
                    color: AppColors.textSecondaryColor(context),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: () {
                  showLicensePage(
                    context: context,
                    applicationName: AppInfo.name,
                    applicationVersion:
                        '${AppInfo.version} (${AppInfo.buildNumber})',
                    applicationIcon: const WritelleLogo(height: 40, width: 40),
                    applicationLegalese:
                        'A tranquil sanctuary for stories, expressions, and '
                        'honest thoughts.',
                  );
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  side: const BorderSide(color: AppColors.hairline),
                  foregroundColor: AppColors.textPrimaryColor(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Third-Party Open Source Licenses'),
              ),
              const SizedBox(height: 24),
              Text(
                'Crafted with quiet devotion, 2026',
                textAlign: TextAlign.center,
                style: AppTypography.captionMeta.copyWith(
                  fontSize: 11,
                  color: AppColors.textTertiaryColor(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
