import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/story_model.dart';
import '../services/writtle_share_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'writtle_share_card.dart';

/// Editorial Quote Card Share Modal (Medium-inspired).
/// Presents a warm parchment visual card with quote switcher,
/// user-selected quote customization, direct image sharing (.png),
/// and clean link copying.
class WrittleShareModal extends StatefulWidget {
  final StoryModel story;
  final String? initialQuote;

  const WrittleShareModal({
    super.key,
    required this.story,
    this.initialQuote,
  });

  @override
  State<WrittleShareModal> createState() => _WrittleShareModalState();
}

class _WrittleShareModalState extends State<WrittleShareModal> {
  final GlobalKey _cardKey = GlobalKey();
  late List<String> _quotes;
  late TextEditingController _quoteController;
  int _currentQuoteIndex = 0;
  bool _isRenderingImage = false;
  bool _isEditingQuote = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuote != null && widget.initialQuote!.trim().isNotEmpty) {
      _quotes = [widget.initialQuote!.trim()];
    } else {
      _quotes = WrittleShareService.extractEvocativeQuotes(widget.story.content);
      if (_quotes.isEmpty) {
        final defaultQuote = WrittleShareService.extractEvocativeQuote(widget.story.content);
        _quotes = [defaultQuote.isNotEmpty ? defaultQuote : widget.story.title];
      }
    }
    _quoteController = TextEditingController(text: _quotes.first);
  }

  @override
  void dispose() {
    _quoteController.dispose();
    super.dispose();
  }

  void _nextQuote() {
    if (_quotes.length <= 1) return;
    HapticFeedback.lightImpact();
    setState(() {
      _currentQuoteIndex = (_currentQuoteIndex + 1) % _quotes.length;
      _quoteController.text = _quotes[_currentQuoteIndex];
    });
  }

  void _previousQuote() {
    if (_quotes.length <= 1) return;
    HapticFeedback.lightImpact();
    setState(() {
      _currentQuoteIndex = (_currentQuoteIndex - 1 + _quotes.length) % _quotes.length;
      _quoteController.text = _quotes[_currentQuoteIndex];
    });
  }

  Future<void> _handleShareImage() async {
    if (_isRenderingImage) return;

    // Capture render origin for iPad/tablet share sheet before async gap
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize && box.size.width > 0 && box.size.height > 0
        ? box.localToGlobal(Offset.zero) & box.size
        : null;

    setState(() => _isRenderingImage = true);

    try {
      // 1. Give time for any pending layout settle
      await Future.delayed(const Duration(milliseconds: 30));

      // 2. Capture card RepaintBoundary to image
      final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('Card render boundary not available.');
      }

      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw Exception('Failed to generate PNG image bytes.');
      }

      final pngBytes = byteData.buffer.asUint8List();

      // 3. Save to temp file
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/writelle_quote_${widget.story.id}_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(pngBytes);

      // 4. Form share caption & invoke system share sheet (Title, Author, Link - no quote repetition)
      final caption = WrittleShareService.buildImageShareCaption(
        story: widget.story,
      );

      if (mounted) {
        Navigator.of(context).pop();
      }

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: caption,
          subject: widget.story.title,
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      debugPrint('[WrittleShareModal] Error sharing quote card: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not share quote card: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isRenderingImage = false);
      }
    }
  }

  void _handleCopyLink() {
    HapticFeedback.lightImpact();
    Clipboard.setData(const ClipboardData(text: WrittleShareService.playStoreUrl));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Story link copied to clipboard.'),
        duration: Duration(seconds: 2),
      ),
    );
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentQuote = _quotes[_currentQuoteIndex];

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surfaceWarm,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag Handle
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.hairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),

            // Modal Header
            Row(
              children: [
                Text(
                  'Share Quote Card',
                  style: AppTypography.storyHeading.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.espresso,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(
                    _isEditingQuote ? Icons.check_circle_outline : Icons.edit_outlined,
                    size: 20,
                    color: AppColors.burntSienna,
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    setState(() => _isEditingQuote = !_isEditingQuote);
                  },
                  tooltip: _isEditingQuote ? 'Done Editing' : 'Edit Quote',
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.textSecondary),
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Close',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Optional Inline Quote Editor Field
            if (_isEditingQuote) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFBF8F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.burntSienna.withValues(alpha: 0.35)),
                ),
                child: TextField(
                  controller: _quoteController,
                  maxLines: 3,
                  autofocus: true,
                  style: GoogleFonts.sourceSerif4(
                    fontSize: 14.5,
                    fontStyle: FontStyle.italic,
                    color: AppColors.espresso,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    hintText: 'Type or edit quote from the story...',
                  ),
                  onChanged: (val) {
                    setState(() {
                      _quotes[_currentQuoteIndex] = val;
                    });
                  },
                ),
              ),
            ],

            // Card Preview inside RepaintBoundary
            Center(
              child: RepaintBoundary(
                key: _cardKey,
                child: WrittleShareCard(
                  story: widget.story,
                  quote: currentQuote,
                ),
              ),
            ),

            // Quote Switcher (if multiple quotes exist)
            if (_quotes.length > 1) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded, size: 22),
                    color: AppColors.burntSienna,
                    onPressed: _previousQuote,
                    tooltip: 'Previous quote',
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.burntSienna.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Quote ${_currentQuoteIndex + 1} of ${_quotes.length}',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.burntSienna,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded, size: 22),
                    color: AppColors.burntSienna,
                    onPressed: _nextQuote,
                    tooltip: 'Next quote',
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 16),
            ],

            // Action Buttons
            Row(
              children: [
                // 1. Share Image Button
                Expanded(
                  flex: 3,
                  child: ElevatedButton.icon(
                    onPressed: _isRenderingImage ? null : _handleShareImage,
                    icon: _isRenderingImage
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.share_rounded, size: 17, color: Colors.white),
                    label: Text(
                      _isRenderingImage ? 'Rendering...' : 'Share Image',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.burntSienna,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),

                // 2. Copy Link Button
                Expanded(
                  flex: 2,
                  child: OutlinedButton.icon(
                    onPressed: _handleCopyLink,
                    icon: const Icon(Icons.link_rounded, size: 17, color: AppColors.espresso),
                    label: const Text(
                      'Copy Link',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.espresso,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFD6CEBF), width: 1.1),
                      backgroundColor: const Color(0xFFFBF8F2),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
