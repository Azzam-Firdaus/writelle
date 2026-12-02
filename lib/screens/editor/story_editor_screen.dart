import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/cache/cover_cache.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/editorial_text_controller.dart';
import '../../core/widgets/anonymity_toggle.dart';
import '../../core/widgets/story_cover_image.dart';
import '../../core/widgets/writtle_ambient_background.dart';
import '../../core/widgets/writtle_image_cropper.dart';
import '../../core/utils/writtle_image_picker.dart';
import '../../models/category_model.dart';
import '../../models/story_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/feed_provider.dart';
import '../../repositories/story_repository.dart';

class StoryEditorScreen extends ConsumerStatefulWidget {
  final StoryModel? initialStory;

  const StoryEditorScreen({super.key, this.initialStory});

  @override
  ConsumerState<StoryEditorScreen> createState() => _StoryEditorScreenState();
}

class _StoryEditorScreenState extends ConsumerState<StoryEditorScreen> {
  final _titleController = TextEditingController();
  final _subtitleController = TextEditingController();
  final _contentController = WrittleEditorialTextController();
  final _contentUndoController = UndoHistoryController();

  final _titleFocusNode = FocusNode();
  final _subtitleFocusNode = FocusNode();
  final _contentFocusNode = FocusNode();

  String? _selectedCategoryId;
  String? _coverUrl;
  String? _localCoverPath;
  String? _originalCoverPath;
  bool _isUploadingCover = false;
  bool _showRealName = true;
  bool _isSavingDraft = false;
  bool _isPublishing = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialStory != null) {
      final s = widget.initialStory!;
      _titleController.text = s.title;

      // Extract subtitle if explicitly formatted as heading (## )
      final lines = s.content.split('\n');
      String extractedSub = '';
      final List<String> bodyLines = [];
      bool foundSub = false;

      for (int i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (!foundSub && (line.startsWith('## ') || line.startsWith('### '))) {
          extractedSub = line.replaceFirst(RegExp(r'^#+\s*'), '').trim();
          foundSub = true;
        } else {
          bodyLines.add(lines[i]);
        }
      }

      _subtitleController.text = extractedSub;
      _contentController.text = bodyLines.join('\n').trim();

      _selectedCategoryId = s.categoryId;
      _coverUrl = s.coverUrl ?? CoverCache.get(s.id);
      _localCoverPath = (_coverUrl != null && !_coverUrl!.startsWith('http'))
          ? _coverUrl
          : null;
      _originalCoverPath = _localCoverPath;
      _showRealName = !s.isAnonymous;
    }
  }

  @override
  void dispose() {
    _titleFocusNode.dispose();
    _subtitleFocusNode.dispose();
    _contentFocusNode.dispose();
    _titleController.dispose();
    _subtitleController.dispose();
    _contentController.dispose();
    _contentUndoController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadCoverFromGallery() async {
    try {
      final pickedFile = await WrittleImagePicker.pickImage(
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 90,
      );

      if (pickedFile == null) return;

      final originalPath = pickedFile.path;

      // Immediately open the 16:9 cropper like standard publishing apps
      File? croppedFile;
      if (!kIsWeb && mounted) {
        croppedFile = await WrittleImageCropper.crop(
          context,
          imageFile: File(originalPath),
        );
        // If user cancelled cropping dialog, cancel setting cover
        if (croppedFile == null) return;
      }

      final fileToUse = croppedFile ?? File(originalPath);

      if (!mounted) return;
      setState(() {
        _originalCoverPath = originalPath;
        _localCoverPath = fileToUse.path;
        _coverUrl = fileToUse.path;
        _isUploadingCover = true;
      });

      // Background upload cropped cover to Supabase Storage
      final repo = ref.read(storyRepositoryProvider);
      final uploadedUrl = await repo.uploadCoverImage(XFile(fileToUse.path));

      if (mounted) {
        setState(() {
          _coverUrl = uploadedUrl;
          _isUploadingCover = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cover image applied successfully!'),
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingCover = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.error,
            content: Text('Cover upload notice: $e'),
          ),
        );
      }
    }
  }

  Future<void> _handleCropCover() async {
    String? sourcePath = _originalCoverPath ?? _localCoverPath;
    if (sourcePath == null && _coverUrl != null && !kIsWeb) {
      if (_coverUrl!.startsWith('http://') ||
          _coverUrl!.startsWith('https://')) {
        try {
          final client = HttpClient();
          final request = await client.getUrl(Uri.parse(_coverUrl!));
          final response = await request.close();
          final bytes = await consolidateHttpClientResponseBytes(response);
          final tempFile = File(
            '${Directory.systemTemp.path}/writtle_cover_src_${DateTime.now().millisecondsSinceEpoch}.jpg',
          );
          await tempFile.writeAsBytes(bytes);
          sourcePath = tempFile.path;
          _originalCoverPath = sourcePath;
        } catch (_) {}
      } else {
        sourcePath = _coverUrl;
      }
    }

    if (sourcePath == null || kIsWeb) return;
    if (!mounted) return;

    final cropped = await WrittleImageCropper.crop(
      context,
      imageFile: File(sourcePath),
    );

    if (cropped != null && mounted) {
      setState(() {
        _localCoverPath = cropped.path;
        _coverUrl = cropped.path;
        _isUploadingCover = true;
      });
      try {
        final repo = ref.read(storyRepositoryProvider);
        final uploadedUrl = await repo.uploadCoverImage(XFile(cropped.path));
        if (mounted) {
          setState(() {
            _coverUrl = uploadedUrl;
            _isUploadingCover = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Cover cropped to 16:9 successfully!'),
            ),
          );
        }
      } catch (e) {
        if (mounted) setState(() => _isUploadingCover = false);
      }
    }
  }

  void _showCoverActionsModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (bottomCtx) {
        final hasSource =
            (_originalCoverPath != null ||
                _localCoverPath != null ||
                _coverUrl != null) &&
            !kIsWeb;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                height: 4,
                width: 36,
                decoration: BoxDecoration(
                  color: AppColors.borderColor(context),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              if (hasSource)
                ListTile(
                  leading: const Icon(Icons.crop, color: AppColors.burntSienna),
                  title: const Text('Re-crop / Adjust Framing (16:9)'),
                  subtitle: const Text(
                    'Pan & zoom framing to standard 16:9 ratio',
                  ),
                  onTap: () {
                    Navigator.of(bottomCtx).pop();
                    _handleCropCover();
                  },
                ),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.burntSienna,
                ),
                title: const Text('Choose Another Photo'),
                subtitle: const Text('Select a new image from gallery'),
                onTap: () {
                  Navigator.of(bottomCtx).pop();
                  _pickAndUploadCoverFromGallery();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline,
                  color: AppColors.error,
                ),
                title: const Text(
                  'Remove Cover Image',
                  style: TextStyle(color: AppColors.error),
                ),
                onTap: () {
                  Navigator.of(bottomCtx).pop();
                  setState(() {
                    _coverUrl = null;
                    _localCoverPath = null;
                    _originalCoverPath = null;
                  });
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  void _showInsertLinkDialog() {
    final urlController = TextEditingController(text: 'https://');
    final labelController = TextEditingController();

    final sel = _contentController.selection;
    if (!sel.isCollapsed &&
        sel.isValid &&
        sel.start >= 0 &&
        sel.end <= _contentController.text.length) {
      labelController.text = _contentController.text.substring(
        sel.start,
        sel.end,
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Insert Link',
          style: AppTypography.storyHeading.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: labelController,
              decoration: const InputDecoration(
                labelText: 'Link Text',
                hintText: 'Title or display label',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(
                labelText: 'Link URL',
                hintText: 'https://example.com',
              ),
              keyboardType: TextInputType.url,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.burntSienna,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final url = urlController.text.trim();
              final label = labelController.text.trim().isEmpty
                  ? url
                  : labelController.text.trim();
              if (url.isNotEmpty && url != 'https://') {
                final linkMarkdown = '[$label]($url)';
                if (!sel.isCollapsed && sel.isValid) {
                  _contentController.text = _contentController.text
                      .replaceRange(sel.start, sel.end, linkMarkdown);
                } else {
                  final pos = sel.baseOffset >= 0
                      ? sel.baseOffset
                      : _contentController.text.length;
                  _contentController.text = _contentController.text
                      .replaceRange(pos, pos, linkMarkdown);
                }
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Insert'),
          ),
        ],
      ),
    );
  }

  void _handleExitMode() {
    final hasContent =
        _titleController.text.trim().isNotEmpty ||
        _contentController.text.trim().isNotEmpty ||
        _subtitleController.text.trim().isNotEmpty;

    if (hasContent) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Exit Story Mode?',
            style: AppTypography.storyHeading.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            'Would you like to save your draft before departing?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pop();
              },
              child: const Text(
                'Discard',
                style: TextStyle(color: AppColors.error),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.burntSienna,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                _handleSave(isDraft: true);
              },
              child: const Text('Save Draft'),
            ),
          ],
        ),
      );
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleSave({required bool isDraft}) async {
    final title = _titleController.text.trim();
    final subtitle = _subtitleController.text.trim();
    final body = _contentController.text.trim();

    // Gabungkan subjudul jika ada menggunakan heading markdown standar
    final content = subtitle.isNotEmpty ? '## $subtitle\n\n$body' : body;

    if (!isDraft) {
      final hasCover =
          (_coverUrl != null && _coverUrl!.trim().isNotEmpty) ||
          (_localCoverPath != null && _localCoverPath!.trim().isNotEmpty);

      final missingFields = <String>[
        if (!hasCover) 'Cover image',
        if (title.isEmpty) 'Title',
        if (subtitle.isEmpty) 'Subtitle',
        if (body.isEmpty) 'Story text',
      ];

      if (missingFields.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Cannot publish yet. Please complete: ${missingFields.join(', ')}.',
            ),
          ),
        );
        return;
      }

      if (title.length < 3) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            content: Text('Story title requires at least 3 characters.'),
          ),
        );
        return;
      }
      if (body.length < 20) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            content: Text('Story content requires at least 20 characters.'),
          ),
        );
        return;
      }
      final availableCategories =
          ref.read(categoriesProvider).value ??
          StoryRepository.defaultCategories;
      if (_selectedCategoryId == null ||
          !availableCategories.any((c) => c.id == _selectedCategoryId)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            content: Text('Please select a category for your tale.'),
          ),
        );
        return;
      }
    }

    setState(() {
      if (isDraft) {
        _isSavingDraft = true;
      } else {
        _isPublishing = true;
      }
    });

    try {
      final repo = ref.read(storyRepositoryProvider);
      final categories =
          ref.read(categoriesProvider).value ??
          StoryRepository.defaultCategories;
      final effectiveCatId =
          (_selectedCategoryId != null &&
              categories.any((c) => c.id == _selectedCategoryId))
          ? _selectedCategoryId!
          : (categories.isNotEmpty
                ? categories.first.id
                : StoryRepository.defaultCategories.first.id);
      final isAnonymous = !_showRealName;
      final effectiveCover = (_coverUrl != null && _coverUrl!.isNotEmpty)
          ? _coverUrl
          : (_localCoverPath != null && _localCoverPath!.isNotEmpty
                ? _localCoverPath
                : null);

      if (widget.initialStory != null) {
        await repo.updateStory(
          storyId: widget.initialStory!.id,
          categoryId: effectiveCatId,
          title: title.isEmpty ? 'Untitled Story' : title,
          content: content,
          isAnonymous: isAnonymous,
          isDraft: isDraft,
          coverUrl: effectiveCover,
        );

        if (effectiveCover != null && effectiveCover.isNotEmpty) {
          CoverCache.set(widget.initialStory!.id, effectiveCover);
        }

        final updatedStory = widget.initialStory!.copyWith(
          title: title.isEmpty ? 'Untitled Story' : title,
          content: content,
          categoryId: effectiveCatId,
          isAnonymous: isAnonymous,
          coverUrl: effectiveCover,
        );

        ref.invalidate(feedStoriesProvider);
        ref.invalidate(exploreStoriesProvider);
        ref.invalidate(myPublishedStoriesProvider);
        ref.invalidate(myDraftStoriesProvider);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isDraft
                    ? 'Draft saved peacefully.'
                    : 'Tale updated successfully!',
              ),
            ),
          );
          Navigator.of(context).pop(updatedStory);
        }
        return;
      } else {
        final createdStory = await repo.createStory(
          categoryId: effectiveCatId,
          title: title.isEmpty ? 'Untitled Story' : title,
          content: content,
          isAnonymous: isAnonymous,
          isDraft: isDraft,
          coverUrl: effectiveCover,
        );

        if (effectiveCover != null && effectiveCover.isNotEmpty) {
          CoverCache.set(createdStory.id, effectiveCover);
        }
      }

      ref.invalidate(feedStoriesProvider);
      ref.invalidate(exploreStoriesProvider);
      ref.invalidate(myPublishedStoriesProvider);
      ref.invalidate(myDraftStoriesProvider);

      if (mounted) {
        setState(() {
          _isSavingDraft = false;
          _isPublishing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isDraft
                  ? 'Draft saved peacefully.'
                  : 'Your tale has been shared with the sanctuary!',
            ),
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSavingDraft = false;
          _isPublishing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
        );
      }
    }
  }

  Widget _buildCategorySelector(List<CategoryModel> categories) {
    if (categories.isEmpty) return const SizedBox.shrink();

    CategoryModel? selectedCat;
    for (final category in categories) {
      if (category.id == _selectedCategoryId) {
        selectedCat = category;
        break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.auto_stories_outlined,
              size: 16,
              color: AppColors.burntSienna,
            ),
            const SizedBox(width: 6),
            Text(
              'Tale Category',
              style: AppTypography.uiBodyMedium.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: AppColors.textPrimaryColor(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.surfaceWarmColor(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.borderColor(context)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              dropdownColor: AppColors.surface(context),
              value: _selectedCategoryId,
              hint: Text(
                'Select a category',
                style: AppTypography.uiBodyMedium.copyWith(
                  color: AppColors.textSecondaryColor(context),
                ),
              ),
              icon: const Icon(
                Icons.arrow_drop_down,
                color: AppColors.burntSienna,
              ),
              items: categories.map((cat) {
                return DropdownMenuItem<String>(
                  value: cat.id,
                  child: Text(
                    cat.name,
                    style: AppTypography.uiBodyMedium.copyWith(
                      color: AppColors.textPrimaryColor(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  HapticFeedback.lightImpact();
                  setState(() => _selectedCategoryId = val);
                }
              },
            ),
          ),
        ),
        if (selectedCat?.description?.isNotEmpty == true) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0),
            child: Text(
              selectedCat!.description!,
              style: AppTypography.captionMeta.copyWith(
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
                color: AppColors.textSecondaryColor(context),
              ),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final userProfileAsync = ref.watch(currentUserProfileProvider);
    final penName = userProfileAsync.value?.penName ?? 'Author';
    final categories =
        (categoriesAsync.value != null && categoriesAsync.value!.isNotEmpty)
        ? categoriesAsync.value!
        : StoryRepository.defaultCategories;

    if (_selectedCategoryId != null &&
        !categories.any((c) => c.id == _selectedCategoryId)) {
      _selectedCategoryId = null;
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleExitMode();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: AppColors.background(context),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: Icon(Icons.close, color: AppColors.textPrimaryColor(context)),
            onPressed: _handleExitMode,
          ),
          title: Text(
            'Inscribe',
            style: AppTypography.storyHeading.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimaryColor(context),
            ),
          ),
          actions: [
            // Draft Button
            TextButton(
              onPressed: _isSavingDraft || _isPublishing
                  ? null
                  : () => _handleSave(isDraft: true),
              child: _isSavingDraft
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.burntSienna,
                      ),
                    )
                  : Text(
                      'Draft',
                      style: AppTypography.uiBodyMedium.copyWith(
                        color: AppColors.textSecondaryColor(context),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
            ),
            const SizedBox(width: 4),
            // Publish Button
            Padding(
              padding: const EdgeInsets.only(right: 12.0),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.burntSienna,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _isSavingDraft || _isPublishing
                    ? null
                    : () => _handleSave(isDraft: false),
                child: _isPublishing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Publish',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ],
        ),
        body: WrittleAmbientBackground(
          variant: AmbientVariant.editor,
          child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22.0,
                    vertical: 12.0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Cover Photo Section (Rasio 16:9 dengan fitur Cropping)
                      _buildCoverSection(),
                      const SizedBox(height: 12),

                      // 2. Anonymity Toggle Banner (Statis sesuai tampilan sebelumnya)
                      AnonymityToggle(
                        isAnonymous: !_showRealName,
                        penName: penName,
                        onChanged: (val) {
                          setState(() => _showRealName = !val);
                        },
                      ),
                      const SizedBox(height: 12),

                      // 3. Category Picker (Pilihan Kategori Tulisan Real-time & Offline-safe)
                      _buildCategorySelector(categories),
                      const SizedBox(height: 16),

                      // Subtle hairline divider separating metadata configuration from the parchment canvas
                      Divider(
                        height: 1,
                        thickness: 0.8,
                        color: AppColors.borderColor(context)
                            .withValues(alpha: 0.45),
                      ),
                      const SizedBox(height: 18),

                      // 4. Judul (Title TextField - Seamless Parchment Editorial Typography)
                      TextField(
                        controller: _titleController,
                        focusNode: _titleFocusNode,
                        cursorColor: AppColors.burntSienna,
                        cursorWidth: 2.0,
                        cursorRadius: const Radius.circular(2),
                        style: AppTypography.storyHeading.copyWith(
                          fontSize: 27,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimaryColor(context),
                          height: 1.25,
                          letterSpacing: -0.3,
                        ),
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.sentences,
                        maxLines: null,
                        decoration: InputDecoration(
                          hintText: 'Title',
                          filled: false,
                          fillColor: Colors.transparent,
                          hintStyle: AppTypography.storyHeading.copyWith(
                            fontSize: 27,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textTertiaryColor(context)
                                .withValues(alpha: 0.45),
                            height: 1.25,
                            letterSpacing: -0.3,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // 5. Tambahkan subjudul... (Subtitle TextField - Soft Literary Lead-in)
                      TextField(
                        controller: _subtitleController,
                        focusNode: _subtitleFocusNode,
                        cursorColor: AppColors.burntSienna,
                        cursorWidth: 1.8,
                        style: AppTypography.uiBody.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w500,
                          fontStyle: FontStyle.italic,
                          color: AppColors.textSecondaryColor(context),
                          height: 1.45,
                        ),
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.sentences,
                        maxLines: null,
                        decoration: InputDecoration(
                          hintText: 'Add a subtitle or epigraph...',
                          filled: false,
                          fillColor: Colors.transparent,
                          hintStyle: AppTypography.uiBody.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w500,
                            fontStyle: FontStyle.italic,
                            color: AppColors.textTertiaryColor(context)
                                .withValues(alpha: 0.5),
                            height: 1.45,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 6. Mulai menulis artikel... (Content Body TextField - Luxurious Book Parchment Feel)
                      TextField(
                        controller: _contentController,
                        focusNode: _contentFocusNode,
                        undoController: _contentUndoController,
                        cursorColor: AppColors.burntSienna,
                        cursorWidth: 2.0,
                        cursorRadius: const Radius.circular(2),
                        style: AppTypography.storyBody.copyWith(
                          fontSize: 17.5,
                          height: 1.85,
                          color: AppColors.textPrimaryColor(context),
                        ),
                        textInputAction: TextInputAction.newline,
                        keyboardType: TextInputType.multiline,
                        textCapitalization: TextCapitalization.sentences,
                        maxLines: null,
                        minLines: 14,
                        decoration: InputDecoration(
                          hintText: 'Begin penning your tale...',
                          filled: false,
                          fillColor: Colors.transparent,
                          hintStyle: AppTypography.storyBody.copyWith(
                            fontSize: 17.5,
                            height: 1.85,
                            color: AppColors.textTertiaryColor(context)
                                .withValues(alpha: 0.45),
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const SizedBox(height: 100),
                    ],
                  ),
                ),
        ),
        bottomNavigationBar: _buildBottomAccessoryBar(),
      ),
    );
  }

  // Cover image section matching the user's specification
  Widget _buildCoverSection() {
    if ((_localCoverPath != null && _localCoverPath!.isNotEmpty) ||
        (_coverUrl != null && _coverUrl!.isNotEmpty)) {
      final coverWidget = _localCoverPath != null && !kIsWeb
          ? Image.file(
              File(_localCoverPath!),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  StoryCoverImage(coverUrl: _coverUrl, fit: BoxFit.cover),
            )
          : StoryCoverImage(
              coverUrl: _coverUrl ?? _localCoverPath,
              fit: BoxFit.cover,
            );

      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(aspectRatio: 16 / 9, child: coverWidget),
          ),
          // Top-left status badge: 16:9 COVER
          Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.68),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.white24, width: 0.8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.crop_16_9, size: 11, color: Colors.white),
                  SizedBox(width: 4),
                  Text(
                    '16:9 COVER',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_isUploadingCover)
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Uploading cover...',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            bottom: 8,
            right: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Crop / Re-frame Cover Button
                if (!kIsWeb) ...[
                  InkWell(
                    onTap: _handleCropCover,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.68),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Colors.white24, width: 0.8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.crop, size: 13, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            'Crop (16:9)',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                // Menu actions: Options
                InkWell(
                  onTap: _showCoverActionsModal,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.68),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.white24, width: 0.8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.more_horiz, size: 14, color: Colors.white),
                        SizedBox(width: 4),
                        Text(
                          'Options',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      return InkWell(
        onTap: _pickAndUploadCoverFromGallery,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.surfaceWarmColor(context).withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.borderColor(context)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.add_photo_alternate_outlined,
                size: 20,
                color: AppColors.burntSienna,
              ),
              const SizedBox(width: 8),
              Text(
                'Add 16:9 Cover Image (Required)',
                style: AppTypography.uiBodyMedium.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimaryColor(context),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  // Bottom Toolbar matching the user's screenshot
  Widget _buildBottomAccessoryBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Floating Pill Button: "↩ Keluar dari mode artikel"
        Padding(
          padding: const EdgeInsets.only(bottom: 10.0),
          child: InkWell(
            onTap: _handleExitMode,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.softParchment.withValues(alpha: 0.12)
                    : AppColors.softParchment,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.borderColor(context)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.undo,
                    size: 16,
                    color: AppColors.textPrimaryColor(context),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Exit story mode',
                    style: AppTypography.uiBodyMedium.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryColor(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Bottom Accessory Bar
        Container(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            MediaQuery.of(context).viewInsets.bottom > 0
                ? 8
                : 8 +
                      (MediaQuery.of(context).viewPadding.bottom > 0
                          ? MediaQuery.of(context).viewPadding.bottom
                          : 8),
          ),
          decoration: BoxDecoration(
            color: AppColors.surface(context),
            border: Border(
              top: BorderSide(color: AppColors.borderColor(context), width: 1),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Link Icon
              IconButton(
                icon: Icon(
                  Icons.link,
                  color: AppColors.textPrimaryColor(context),
                  size: 24,
                ),
                tooltip: 'Insert Link',
                onPressed: _showInsertLinkDialog,
              ),

              // Quote Icon
              IconButton(
                icon: Icon(
                  Icons.format_quote_rounded,
                  color: AppColors.textPrimaryColor(context),
                  size: 24,
                ),
                tooltip: 'Quote Block',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _contentController.toggleQuote();
                },
              ),

              // Undo Icon
              IconButton(
                icon: Icon(
                  Icons.undo,
                  color: AppColors.textPrimaryColor(context),
                  size: 22,
                ),
                tooltip: 'Undo',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _contentUndoController.undo();
                },
              ),

              // Highlight text
              IconButton(
                icon: const Icon(
                  Icons.border_color,
                  color: AppColors.burntSienna,
                  size: 22,
                ),
                tooltip: 'Highlight text',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _contentController.toggleStabilo();
                },
              ),

              // Bold text
              IconButton(
                icon: Icon(
                  Icons.format_bold,
                  color: AppColors.textPrimaryColor(context),
                  size: 24,
                ),
                tooltip: 'Bold text',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _contentController.toggleBold();
                },
              ),

              // Italic text
              IconButton(
                icon: Icon(
                  Icons.format_italic,
                  color: AppColors.textPrimaryColor(context),
                  size: 24,
                ),
                tooltip: 'Italic text',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _contentController.toggleItalic();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
