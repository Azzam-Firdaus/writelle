import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Tactile, bouncy Like button pill with micro-animations and optimistic state.
class WrittleLikePill extends StatefulWidget {
  final bool isLiked;
  final int likesCount;
  final VoidCallback? onTap;
  final bool Function()? onBeforeTap;
  final bool isCompact;

  const WrittleLikePill({
    super.key,
    required this.isLiked,
    required this.likesCount,
    this.onTap,
    this.onBeforeTap,
    this.isCompact = false,
  });

  @override
  State<WrittleLikePill> createState() => _WrittleLikePillState();
}

class _WrittleLikePillState extends State<WrittleLikePill>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _rotationAnimation;
  late bool _liked;
  late int _count;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _liked = widget.isLiked;
    _count = widget.likesCount;

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );

    // Subtle, delightful spring scale that stays within layout boundaries
    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.90), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.90, end: 1.14), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.14, end: 1.0), weight: 30),
    ]).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutBack,
    ));

    _rotationAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -0.10), weight: 30),
      TweenSequenceItem(tween: Tween(begin: -0.10, end: 0.10), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 0.10, end: 0.0), weight: 30),
    ]).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    ));
    _animController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant WrittleLikePill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isProcessing &&
        (oldWidget.isLiked != widget.isLiked || oldWidget.likesCount != widget.likesCount)) {
      _liked = widget.isLiked;
      _count = widget.likesCount;
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (widget.onTap == null || _isProcessing) return;
    if (widget.onBeforeTap != null && !widget.onBeforeTap!()) {
      widget.onTap!();
      return;
    }
    HapticFeedback.lightImpact();

    setState(() {
      _liked = !_liked;
      _count += _liked ? 1 : -1;
      if (_count < 0) _count = 0;
      _isProcessing = true;
    });

    _animController.forward(from: 0.0);
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    const activeColor = AppColors.burntSienna;
    final inactiveColor = AppColors.textSecondaryColor(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColor = _liked
        ? (isDark
            ? activeColor.withValues(alpha: 0.20)
            : const Color(0xFFFBF1EC))
        : (isDark
            ? AppColors.softParchment.withValues(alpha: 0.08)
            : AppColors.softParchment.withValues(alpha: 0.65));

    final borderColor = _liked
        ? activeColor.withValues(alpha: 0.40)
        : AppColors.hairline;

    return ScaleTransition(
      scale: _scaleAnimation,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap != null ? _handleTap : null,
          borderRadius: BorderRadius.circular(6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: EdgeInsets.symmetric(
              horizontal: widget.isCompact ? 8 : 12,
              vertical: widget.isCompact ? 4 : 6,
            ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: borderColor, width: 0.9),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RotationTransition(
                  turns: _rotationAnimation,
                  child: Icon(
                    _liked ? Icons.favorite : Icons.favorite_border,
                    size: widget.isCompact ? 14 : 16,
                    color: _liked ? activeColor : inactiveColor,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '$_count',
                  style: AppTypography.captionMeta.copyWith(
                    fontSize: widget.isCompact ? 11.5 : 12.5,
                    fontWeight: _liked ? FontWeight.bold : FontWeight.w500,
                    color: _liked ? activeColor : AppColors.textPrimaryColor(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tactile, elastic ribbon Bookmark pill with spring animation and optimistic state.
class WrittleBookmarkPill extends StatefulWidget {
  final bool isBookmarked;
  final VoidCallback? onTap;
  final bool Function()? onBeforeTap;
  final bool isCompact;
  final String? label;

  const WrittleBookmarkPill({
    super.key,
    required this.isBookmarked,
    this.onTap,
    this.onBeforeTap,
    this.isCompact = false,
    this.label,
  });

  @override
  State<WrittleBookmarkPill> createState() => _WrittleBookmarkPillState();
}

class _WrittleBookmarkPillState extends State<WrittleBookmarkPill>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;
  late bool _bookmarked;

  @override
  void initState() {
    super.initState();
    _bookmarked = widget.isBookmarked;

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.72), weight: 25),
      TweenSequenceItem(tween: Tween(begin: 0.72, end: 1.38), weight: 45),
      TweenSequenceItem(tween: Tween(begin: 1.38, end: 1.0), weight: 30),
    ]).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeInOutBack,
    ));
  }

  @override
  void didUpdateWidget(covariant WrittleBookmarkPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isBookmarked != widget.isBookmarked) {
      _bookmarked = widget.isBookmarked;
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (widget.onTap == null) return;
    if (widget.onBeforeTap != null && !widget.onBeforeTap!()) {
      widget.onTap!();
      return;
    }
    HapticFeedback.mediumImpact();

    setState(() {
      _bookmarked = !_bookmarked;
    });

    _animController.forward(from: 0.0);
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    const activeColor = AppColors.burntSienna;
    final inactiveColor = AppColors.textSecondaryColor(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColor = _bookmarked
        ? (isDark
            ? AppColors.canaryAccent.withValues(alpha: 0.22)
            : AppColors.canaryYellow.withValues(alpha: 0.55))
        : (isDark
            ? AppColors.softParchment.withValues(alpha: 0.08)
            : AppColors.softParchment.withValues(alpha: 0.65));

    final borderColor = _bookmarked
        ? (isDark ? AppColors.canaryAccent.withValues(alpha: 0.50) : AppColors.canaryAccent.withValues(alpha: 0.70))
        : AppColors.hairline;

    return ScaleTransition(
      scale: _scaleAnimation,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap != null ? _handleTap : null,
          borderRadius: BorderRadius.circular(6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: EdgeInsets.symmetric(
              horizontal: widget.label != null ? 12 : (widget.isCompact ? 9 : 12),
              vertical: widget.isCompact ? 4 : 6,
            ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: borderColor, width: 0.9),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _bookmarked ? Icons.bookmark : Icons.bookmark_border,
                  size: widget.isCompact ? 14 : 16,
                  color: _bookmarked ? activeColor : inactiveColor,
                ),
                if (widget.label != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    widget.label!,
                    style: AppTypography.captionMeta.copyWith(
                      fontSize: widget.isCompact ? 11.5 : 12.5,
                      fontWeight: _bookmarked ? FontWeight.bold : FontWeight.w600,
                      color: _bookmarked ? activeColor : AppColors.textPrimaryColor(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
