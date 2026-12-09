import 'package:arclauncher/widgets/tv_keyboard_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TvKeyboardDialog', () {
    String? result;
    var closed = false;

    Future<void> openDialog(WidgetTester tester) async {
      result = null;
      closed = false;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showTvKeyboardDialog(
                  context,
                  title: 'City',
                  confirmLabel: 'Search city',
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('tapping keys types text and the confirm key returns it', (tester) async {
      await openDialog(tester);

      for (final key in ['B', 'A', 'R', 'I']) {
        await tester.tap(find.text(key));
        await tester.pump();
      }
      expect(find.text('bari'), findsOneWidget);

      await tester.tap(find.text('Search city'));
      await tester.pumpAndSettle();

      expect(result, 'bari');
    });

    testWidgets('the remote can move between keys and press them', (tester) async {
      await openDialog(tester);

      // The first letter (Q) has focus from the start: OK types it.
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(find.text('q'), findsOneWidget);

      // Right moves to W, down moves to S.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(find.text('qw'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(find.text('qws'), findsOneWidget);
    });

    testWidgets('backspace and clear edit the text', (tester) async {
      await openDialog(tester);

      for (final key in ['A', 'B', 'C']) {
        await tester.tap(find.text(key));
      }
      await tester.pump();
      expect(find.text('abc'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.backspace_outlined));
      await tester.pump();
      expect(find.text('ab'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.clear_all));
      await tester.pump();
      expect(find.text('ab'), findsNothing);
    });

    testWidgets('confirming with no text keeps the dialog open', (tester) async {
      await openDialog(tester);

      await tester.tap(find.text('Search city'));
      await tester.pumpAndSettle();

      expect(closed, isFalse);
      expect(find.text('City'), findsOneWidget);
    });

    testWidgets('dismissing the dialog returns null', (tester) async {
      await openDialog(tester);

      // Outside the dialog: same result as pressing BACK on the remote.
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(result, isNull);
    });
  });
}
