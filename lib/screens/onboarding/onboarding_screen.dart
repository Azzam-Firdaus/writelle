import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../auth/login_screen.dart';
import '../main_shell_screen.dart';
import 'widgets/onboarding_illustrations.dart';

/// Represents the content and visual artwork of an onboarding slide.
class _OnboardingSlide {
  final String kicker;
  final String title;
  final String body;
  final Widget illustration;

  const _OnboardingSlide({
    required this.kicker,
    required this.title,
    required this.body,
    required this.illustration,
  });
}

/// Serene 3-Slide Editorial Onboarding Experience for Writelle.
/// Introduces the quiet literary sanctuary, authentic self-expression,
/// and offline keepsakes curation.
class OnboardingScreen extends StatefulWidget {
  final bool isRevisit;

  const OnboardingScreen({
    super.key,
    this.isRevisit = false,
  });

  static const String prefHasSeenOnboarding = 'writtle_has_seen_onboarding';

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  static const List<_OnboardingSlide> _slides = [
    _OnboardingSlide(
      kicker: 'A QUIET SANCTUARY',
      title: 'Read without noise,\ndwell in words.',
      body:
          'A peaceful sanctuary for long-form essays, quiet reflections, and mindful storytelling—free from algorithms, noisy metrics, and distraction.',
      illustration: SanctuaryBookIllustration(),
    ),
    _OnboardingSlide(
      kicker: 'AUTHENTIC EXPRESSION',
      title: 'Write freely, with a pen name or anonymously.',
      body:
          'Unveil your thoughts with vulnerability. Craft contemplative essays under your chosen scribe persona, or publish anonymously without social pressure.',
      illustration: ScribeQuillIllustration(),
    ),
    _OnboardingSlide(
      kicker: 'CHERISH & CONNECT',
      title: 'Keepsakes offline,\nconnections that resonate.',
      body:
          'Preserve timeless passages into your Keepsakes sanctuary for offline reading anytime. Follow thoughtful scribes and exchange quiet appreciation.',
      illustration: KeepsakeRibbonIllustration(),
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(OnboardingScreen.prefHasSeenOnboarding, true);
    } catch (_) {}

    if (!mounted) return;

    if (widget.isRevisit) {
      Navigator.of(context).pop();
      return;
    }

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, _, _) => const MainShellScreen(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  Future<void> _openLogin() async {
    // Signed-in readers revisiting the guide must never reach a second sign-in.
    if (widget.isRevisit) {
      Navigator.of(context).pop();
      return;
    }

    // Push login screen with back-stack preserved so user can navigate back to onboarding
    final result = await Navigator.of(context).push<bool>(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, _, _) => const LoginScreen(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );

    if (!mounted) return;

    // If user logged in successfully, save onboarding status and enter sanctuary
    if (result == true) {
      await _completeOnboarding();
    }
  }

  void _nextPage() {
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _completeOnboarding();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isLastPage = _currentPage == _slides.length - 1;

    return Scaffold(
      backgroundColor: AppColors.background(context),
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar: Brand Kicker & Skip Button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Subtle literary mark
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: AppColors.burntSienna,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'WRITELLE',
                        style: AppTypography.kicker.copyWith(
                          fontSize: 11,
                          letterSpacing: 2.0,
                          color: AppColors.textPrimaryColor(context),
                        ),
                      ),
                    ],
                  ),

                  // Skip Action (Fades out gracefully on final slide)
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: isLastPage ? 0.0 : 1.0,
                    child: TextButton(
                      onPressed: isLastPage ? null : () => _completeOnboarding(),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.mutedCocoa,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Skip',
                        style: AppTypography.captionMeta.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondaryColor(context),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Main Carousel Pages
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                physics: const BouncingScrollPhysics(),
                onPageChanged: (page) {
                  setState(() => _currentPage = page);
                },
                itemCount: _slides.length,
                itemBuilder: (context, index) {
                  final slide = _slides[index];
                  return Center(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // 1. Artwork Frame
                          slide.illustration,

                          const SizedBox(height: 24),

                          // 2. Kicker Eyebrow Tag
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.burntSienna.withValues(alpha: 0.18)
                                  : AppColors.softParchment,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: AppColors.burntSienna.withValues(alpha: 0.25),
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              slide.kicker,
                              style: AppTypography.kicker.copyWith(
                                fontSize: 10,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          // 3. Serif Editorial Headline
                          Text(
                            slide.title,
                            textAlign: TextAlign.center,
                            style: AppTypography.heroDisplay.copyWith(
                              fontSize: 23,
                              height: 1.25,
                              color: AppColors.textPrimaryColor(context),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // 4. Narrative Body
                          Text(
                            slide.body,
                            textAlign: TextAlign.center,
                            style: AppTypography.uiBody.copyWith(
                              fontSize: 14,
                              height: 1.55,
                              color: AppColors.textSecondaryColor(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // Bottom Navigation Area
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Page Indicators (Worm / Tactile Editorial Dots)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_slides.length, (index) {
                      final isActive = index == _currentPage;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        margin: const EdgeInsets.symmetric(horizontal: 4.0),
                        width: isActive ? 24.0 : 8.0,
                        height: 7.0,
                        decoration: BoxDecoration(
                          color: isActive
                              ? AppColors.burntSienna
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.15)
                                  : AppColors.hairline),
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                      );
                    }),
                  ),

                  const SizedBox(height: 24),

                  // Primary Action Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _nextPage,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.burntSienna,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            isLastPage ? 'Enter Sanctuary' : 'Continue',
                            style: AppTypography.buttonText.copyWith(
                              fontSize: 15,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            isLastPage
                                ? Icons.arrow_forward_rounded
                                : Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Secondary Action Link (Slide 3 only: Sign In Option)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    height: isLastPage && !widget.isRevisit ? 40 : 0,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 250),
                      opacity: isLastPage && !widget.isRevisit ? 1.0 : 0.0,
                      child: TextButton(
                        onPressed: isLastPage && !widget.isRevisit ? _openLogin : null,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.textPrimaryColor(context),
                          padding: const EdgeInsets.symmetric(vertical: 4),
                        ),
                        child: Text.rich(
                          TextSpan(
                            style: AppTypography.uiBody.copyWith(
                              fontSize: 13,
                              color: AppColors.textSecondaryColor(context),
                            ),
                            children: const [
                              TextSpan(text: 'Already have an account? '),
                              TextSpan(
                                text: 'Sign in',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.burntSienna,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
