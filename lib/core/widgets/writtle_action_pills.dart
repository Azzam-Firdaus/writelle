import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Tactile, bouncy Like button pill with micro-animations and optimistic state.
class WrittleLikePill extends StatefulWidget {
  final bool isLiked;
  final int likesCount;
  final VoidCallback? onTap;
  final bool Function()? onBeforeTap;
  final bool isCompact;
  final bool isLarge;
  final bool showCount;
  final double? iconSize;
  final double? countFontSize;
  final double? compactWidth;
  final double compactHeight;

  const WrittleLikePill({
    super.key,
    required this.isLiked,
    required this.likesCount,
    this.onTap,
    this.onBeforeTap,
    this.isCompact = false,
    this.isLarge = false,
    this.showCount = true,
    this.iconSize,
    this.countFontSize,
    this.compactWidth,
    this.compactHeight = 44,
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
    ]).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));

    _rotationAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -0.10), weight: 30),
      TweenSequenceItem(tween: Tween(begin: -0.10, end: 0.10), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 0.10, end: 0.0), weight: 30),
    ]).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));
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
        (oldWidget.isLiked != widget.isLiked ||
            oldWidget.likesCount != widget.likesCount)) {
      _liked = widget.isLiked;
      _count = widget.likesCount;
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  bool _canInteract() {
    if (widget.onBeforeTap != null) {
      return widget.onBeforeTap!();
    }
    try {
      return Supabase.instance.client.auth.currentUser != null;
    } catch (_) {
      return true;
    }
  }

  void _handleTap() {
    if (widget.onTap == null || _isProcessing) return;
    if (!_canInteract()) {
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
          borderRadius: BorderRadius.circular(widget.isLarge ? 8 : 6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: widget.isCompact
                ? BoxConstraints(
                    minWidth: widget.compactWidth ?? 48,
                    minHeight: widget.compactHeight,
                    maxHeight: widget.compactHeight,
                  )
                : const BoxConstraints(minWidth: 44, minHeight: 44),
            padding: widget.isCompact
                ? (widget.showCount && _count > 0
                      ? const EdgeInsets.symmetric(horizontal: 8)
                      : EdgeInsets.zero)
                : EdgeInsets.symmetric(
                    horizontal: widget.isLarge ? 14 : 12,
                    vertical: widget.isLarge ? 8 : 6,
                  ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(widget.isLarge ? 8 : 6),
              border: Border.all(color: borderColor, width: 0.9),
            ),
            child: Row(
              mainAxisSize: widget.isCompact
                  ? MainAxisSize.min
                  : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                RotationTransition(
                  turns: _rotationAnimation,
                  child: Tooltip(
                    message: _liked ? 'Unlike story' : 'Like story',
                    child: Icon(
                      _liked ? Icons.favorite : Icons.favorite_border,
                      size:
                          widget.iconSize ??
                          (widget.isLarge ? 18 : (widget.isCompact ? 14 : 16)),
                      color: _liked ? activeColor : inactiveColor,
                    ),
                  ),
                ),
                if (widget.showCount && _count > 0) ...[
                  const SizedBox(width: 5),
                  Text(
                    '$_count',
                    style: AppTypography.captionMeta.copyWith(
                      fontSize:
                          widget.countFontSize ??
                          (widget.isLarge
                              ? 13.5
                              : (widget.isCompact ? 11.5 : 12.5)),
                      fontWeight: _liked ? FontWeight.bold : FontWeight.w500,
                      color: _liked
                          ? activeColor
                          : AppColors.textPrimaryColor(context),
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

/// Tactile, elastic ribbon Bookmark pill with spring animation and optimistic state.
class WrittleBookmarkPill extends StatefulWidget {
  final bool isBookmarked;
  final VoidCallback? onTap;
  final bool Function()? onBeforeTap;
  final bool isCompact;
  final bool isLarge;
  final String? label;
  final double? iconSize;
  final double? compactWidth;
  final double compactHeight;

  const WrittleBookmarkPill({
    super.key,
    required this.isBookmarked,
    this.onTap,
    this.onBeforeTap,
    this.isCompact = false,
    this.isLarge = false,
    this.label,
    this.iconSize,
    this.compactWidth,
    this.compactHeight = 44,
  });

  @override
  State<WrittleBookmarkPill> createState() => _WrittleBookmarkPillState();
}

class _WrittleBookmarkPillState extends State<WrittleBookmarkPill>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;
  late bool _bookmarked;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _bookmarked = widget.isBookmarked;

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );

    _scaleAnimation =
        TweenSequence<double>([
          TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.72), weight: 25),
          TweenSequenceItem(tween: Tween(begin: 0.72, end: 1.38), weight: 45),
          TweenSequenceItem(tween: Tween(begin: 1.38, end: 1.0), weight: 30),
        ]).animate(
          CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
        );

    _animController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    });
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

  bool _canInteract() {
    if (widget.onBeforeTap != null) {
      return widget.onBeforeTap!();
    }
    try {
      return Supabase.instance.client.auth.currentUser != null;
    } catch (_) {
      return true;
    }
  }

  void _handleTap() {
    if (widget.onTap == null || _isProcessing) return;
    if (!_canInteract()) {
      widget.onTap!();
      return;
    }
    HapticFeedback.mediumImpact();

    setState(() {
      _bookmarked = !_bookmarked;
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

    final bgColor = _bookmarked
        ? (isDark
              ? AppColors.canaryAccent.withValues(alpha: 0.22)
              : AppColors.canaryYellow.withValues(alpha: 0.55))
        : (isDark
              ? AppColors.softParchment.withValues(alpha: 0.08)
              : AppColors.softParchment.withValues(alpha: 0.65));

    final borderColor = _bookmarked
        ? (isDark
              ? AppColors.canaryAccent.withValues(alpha: 0.50)
              : AppColors.canaryAccent.withValues(alpha: 0.70))
        : AppColors.hairline;

    return ScaleTransition(
      scale: _scaleAnimation,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap != null ? _handleTap : null,
          borderRadius: BorderRadius.circular(widget.isLarge ? 8 : 6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: widget.isCompact
                ? BoxConstraints.tightFor(
                    width: widget.compactWidth ?? 48,
                    height: widget.compactHeight,
                  )
                : const BoxConstraints(minWidth: 44, minHeight: 44),
            padding: widget.isCompact
                ? EdgeInsets.zero
                : EdgeInsets.symmetric(
                    horizontal: widget.isLarge
                        ? (widget.label != null ? 14 : 12)
                        : (widget.label != null ? 12 : 12),
                    vertical: widget.isLarge ? 8 : 6,
                  ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(widget.isLarge ? 8 : 6),
              border: Border.all(color: borderColor, width: 0.9),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Tooltip(
                  message: _bookmarked ? 'Remove bookmark' : 'Save story',
                  child: Icon(
                    _bookmarked ? Icons.bookmark : Icons.bookmark_border,
                    size:
                        widget.iconSize ??
                        (widget.isLarge ? 18 : (widget.isCompact ? 14 : 16)),
                    color: _bookmarked ? activeColor : inactiveColor,
                  ),
                ),
                if (widget.label != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    widget.label!,
                    style: AppTypography.captionMeta.copyWith(
                      fontSize: widget.isLarge
                          ? 13.5
                          : (widget.isCompact ? 11.5 : 12.5),
                      fontWeight: _bookmarked
                          ? FontWeight.bold
                          : FontWeight.w600,
                      color: _bookmarked
                          ? activeColor
                          : AppColors.textPrimaryColor(context),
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

/// Comment action in the same editorial vocabulary as Like, Save, and Share.
class WrittleCommentPill extends StatelessWidget {
  final VoidCallback? onTap;
  final double iconSize;
  final double width;
  final double height;

  const WrittleCommentPill({
    super.key,
    this.onTap,
    this.iconSize = 20,
    this.width = 48,
    this.height = 44,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark
        ? AppColors.softParchment.withValues(alpha: 0.08)
        : AppColors.softParchment.withValues(alpha: 0.65);

    return Tooltip(
      message: 'Comments',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.hairline, width: 0.9),
            ),
            child: Icon(
              Icons.mode_comment_outlined,
              size: iconSize,
              color: AppColors.burntSienna,
            ),
          ),
        ),
      ),
    );
  }
}
