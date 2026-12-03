import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Report form shown when a reader flags a comment.
///
/// Submission stays inside the dialog: on success the form is replaced by a
/// confirmation state so the reader gets explicit feedback instead of the
/// dialog vanishing with no acknowledgement.
class CommentReportDialog extends StatefulWidget {
  const CommentReportDialog({super.key, required this.onSubmit});

  /// Persists the report. Throwing keeps the form open and shows the error.
  final Future<void> Function(String reason, String details) onSubmit;

  static Future<void> show(
    BuildContext context, {
    required Future<void> Function(String reason, String details) onSubmit,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => CommentReportDialog(onSubmit: onSubmit),
    );
  }

  @override
  State<CommentReportDialog> createState() => _CommentReportDialogState();
}

class _CommentReportDialogState extends State<CommentReportDialog> {
  static const _reasons = [
    'Spam',
    'Harassment',
    'Inappropriate content',
    'Hate speech',
    'Other',
  ];

  final _detailsController = TextEditingController();
  String _selectedReason = _reasons.first;
  bool _isSubmitting = false;
  bool _isSubmitted = false;
  String? _error;

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_selectedReason, _detailsController.text.trim());
      if (!mounted) return;
      setState(() => _isSubmitted = true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isSubmitted ? 'Report received' : 'Report comment'),
      content: _isSubmitted ? _confirmation(context) : _form(context),
      actions: [
        if (_isSubmitted)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          )
        else ...[
          TextButton(
            onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: _isSubmitting ? null : _submit,
            child: _isSubmitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Submit report'),
          ),
        ],
      ],
    );
  }

  Widget _confirmation(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.check_circle_outline,
          color: AppColors.success,
          size: 42,
        ),
        const SizedBox(height: 14),
        Text(
          'Thank you. The report has been submitted.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 6),
        Text(
          'Our moderation team will review this comment. '
          'Your identity stays private.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textTertiaryColor(context),
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _form(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: AppColors.error)),
            const SizedBox(height: 10),
          ],
          const Text('Why are you reporting this comment?'),
          const SizedBox(height: 8),
          DropdownButton<String>(
            value: _selectedReason,
            isExpanded: true,
            items: [
              for (final reason in _reasons)
                DropdownMenuItem(value: reason, child: Text(reason)),
            ],
            onChanged: _isSubmitting
                ? null
                : (value) {
                    if (value != null) {
                      setState(() => _selectedReason = value);
                    }
                  },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _detailsController,
            enabled: !_isSubmitting,
            maxLines: 2,
            maxLength: 500,
            decoration: const InputDecoration(
              hintText: 'Additional details (optional)...',
              counterText: '',
            ),
          ),
        ],
      ),
    );
  }
}
