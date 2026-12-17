import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:korun/features/files/data/services/file_system_service.dart';
import 'package:korun/features/files/state/pane_controller.dart';
import 'package:korun/features/preview/ui/preview_panel.dart';
import 'package:path/path.dart' as p;

Future<void> _waitForIo(WidgetTester tester, [Finder? finder]) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (finder == null || finder.evaluate().isNotEmpty) return;
  }
}

void main() {
  late Directory tempDirectory;

  tearDown(() async {
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  Future<PaneController> pumpEditor(
    WidgetTester tester,
    File file,
  ) async {
    await tester.runAsync(() async {
      tempDirectory = file.parent;
    });
    final controller = PaneController(FileSystemService());
    await tester.runAsync(() => controller.cd(tempDirectory.path));
    controller.selectOnly(
      controller.entries.firstWhere((entry) => entry.path == file.path),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PreviewPanel(controller: controller),
        ),
      ),
    );
    await _waitForIo(tester);
    return controller;
  }

  testWidgets('edits hex and ASCII bytes then saves after confirmation',
      (tester) async {
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('korun_hex_ui_'),
    ))!;
    final file = File(p.join(dir.path, 'data.bin'));
    await tester.runAsync(() => file.writeAsBytes([0x41, 0x42, 0x43, 0x44]));

    await pumpEditor(tester, file);

    final fields = find.byType(TextField);
    await _waitForIo(tester, fields);
    expect(fields, findsNWidgets(8));

    // First hex cell -> 0x5a ('Z' in ASCII).
    await tester.enterText(fields.at(0), '5a');
    await tester.pump();
    expect(tester.widget<TextField>(fields.at(4)).controller!.text, 'Z');

    // Second ASCII cell -> 'x' (0x78 in hex).
    await tester.enterText(fields.at(5), 'x');
    await tester.pump();
    expect(tester.widget<TextField>(fields.at(1)).controller!.text, '78');

    await tester.tap(find.widgetWithText(TextButton, 'Save'));
    await tester.pump();
    expect(find.text('Save changes?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await _waitForIo(tester, find.text('Changes saved'));
    expect(find.text('Changes saved'), findsOneWidget);

    final bytes = await tester.runAsync(() => file.readAsBytes());
    expect(bytes, [0x5A, 0x78, 0x43, 0x44]);
  });

  testWidgets('navigates between blocks and keeps edits from both blocks',
      (tester) async {
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('korun_hex_blocks_'),
    ))!;
    final file = File(p.join(dir.path, 'large.bin'));
    await tester.runAsync(
      () => file.writeAsBytes(List<int>.generate(5000, (index) => index & 0xFF)),
    );

    await pumpEditor(tester, file);
    final fields = find.byType(TextField);
    await _waitForIo(tester, fields);
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.enterText(fields.at(0), 'ff');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await _waitForIo(tester, find.text('2 / 2'));
    expect(find.text('2 / 2'), findsOneWidget);

    final secondBlockFields = find.byType(TextField);
    await tester.enterText(secondBlockFields.at(0), 'ee');
    await tester.pump();

    await tester.tap(find.widgetWithText(TextButton, 'Save'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await _waitForIo(tester, find.text('Changes saved'));

    final bytes = await tester.runAsync(() => file.readAsBytes());
    expect(bytes![0], 0xFF);
    expect(bytes[4096], 0xEE);
    expect(bytes.length, 5000);
  });

  testWidgets('shows a clear message and disables Save for read-only files',
      (tester) async {
    if (Platform.isWindows) return;
    final dir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('korun_hex_ro_'),
    );
    final file = File(p.join(dir!.path, 'readonly.bin'));
    await tester.runAsync(() => file.writeAsBytes([1, 2, 3, 4]));
    await tester.runAsync(() => Process.run('chmod', ['444', file.path]));

    await pumpEditor(tester, file);

    await _waitForIo(
      tester,
      find.text('Read-only file: changes are not possible.'),
    );
    expect(find.text('Read-only file: changes are not possible.'), findsOneWidget);
    final saveButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Save'),
    );
    expect(saveButton.onPressed, isNull);
    await tester.runAsync(() => Process.run('chmod', ['644', file.path]));
  });
}
