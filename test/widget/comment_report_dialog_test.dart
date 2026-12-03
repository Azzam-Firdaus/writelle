import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/screens/reader/widgets/comment_report_dialog.dart';

void main() {
  Future<void> openDialog(
    WidgetTester tester, {
    required Future<void> Function(String reason, String details) onSubmit,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () =>
                    CommentReportDialog.show(context, onSubmit: onSubmit),
                child: const Text('Open report'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open report'));
    await tester.pumpAndSettle();
  }

  testWidgets('a successful report confirms inside the dialog', (tester) async {
    var submitted = false;
    await openDialog(
      tester,
      onSubmit: (reason, details) async {
        submitted = true;
      },
    );

    expect(find.text('Report comment'), findsOneWidget);

    await tester.tap(find.text('Submit report'));
    await tester.pumpAndSettle();

    expect(submitted, isTrue);
    expect(find.text('Report received'), findsOneWidget);
    expect(
      find.text('Thank you. The report has been submitted.'),
      findsOneWidget,
    );
    // The form is replaced, so the dialog did not simply close.
    expect(find.text('Report comment'), findsNothing);
    expect(find.text('Submit report'), findsNothing);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Report received'), findsNothing);
  });

  testWidgets('a failed report keeps the form open with the error', (
    tester,
  ) async {
    await openDialog(
      tester,
      onSubmit: (reason, details) async {
        throw Exception('You have already reported this comment.');
      },
    );

    await tester.tap(find.text('Submit report'));
    await tester.pumpAndSettle();

    expect(
      find.text('You have already reported this comment.'),
      findsOneWidget,
    );
    expect(find.text('Report comment'), findsOneWidget);
    expect(find.text('Submit report'), findsOneWidget);
    expect(find.text('Report received'), findsNothing);
  });
}
