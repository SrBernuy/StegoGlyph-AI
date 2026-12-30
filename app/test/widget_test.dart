import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stegoglyph/main.dart';
import 'package:stegoglyph/native.dart';
import 'package:stegoglyph/pulso_widgets.dart';

final pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class Files extends PhotoFiles {
  bool protected = false, invalid = false, cancel = false, saved = false;
  String? submitted;
  @override
  Future<Photo?> pick(BuildContext context, bool decode) async {
    if (invalid) throw const FormatException('No readable V14 message found.');
    if (cancel) return null;
    return Photo(pixel, decode && protected);
  }

  @override
  Future<Uint8List> process({
    required bool encode,
    required Photo image,
    required String text,
    required String password,
  }) async {
    submitted = password;
    if (encode) return pixel;
    if (protected && password != 'demo') {
      throw const FormatException('Could not verify the message.');
    }
    return utf8.encode(
      jsonEncode({
        'reading': 'we came together',
        'literal': 'wecametogether',
        'exact': true,
        'uncertain': false,
        'alternative': '',
        'protected': protected,
      }),
    );
  }

  @override
  Future<bool> save(Uint8List png) async {
    saved = !cancel;
    return saved;
  }
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  const pw = Key('password');
  for (final size in [
    const Size(320, 640),
    const Size(402, 874),
    const Size(1100, 720),
  ]) {
    testWidgets('No password prompt before inspection or for cleartext $size', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final files = Files();
      await t.pumpWidget(StegoApp(files: files, motion: false));
      for (final s in [
        'Analyze',
        'Processed on this device',
        'Use the full-size file you received.',
        'PNG · JPEG · HEIC',
      ]) {
        expect(find.text(s), findsNothing);
      }
      await t.enterText(find.byKey(const Key('message')), 'I love you');
      await t.pump();
      expect(find.text('8 / 256 B'), findsOneWidget);
      await t.enterText(find.byKey(pw), 'Private');
      await tap(t, find.text('Decode'));
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Private'), findsNothing);
      await tap(t, find.text('Choose image'));
      expect(find.byKey(pw), findsNothing);
      await tap(t, find.text('Decode image'));
      expect(files.submitted, '');
      expect(find.text('Unencrypted · Checksum passed'), findsOneWidget);
      await tap(t, find.text('Literal text'));
      expect(find.text('wecametogether'), findsOneWidget);
      await tap(t, find.byTooltip('Clear all'));
      expect(find.byType(TextField), findsNothing);
    });
  }
  testWidgets('Protected import, failed retry, success and replacement', (
    t,
  ) async {
    final files = Files()..protected = true;
    await t.pumpWidget(StegoApp(files: files, motion: false));
    await tap(t, find.text('Decode'));
    await tap(t, find.text('Choose image'));
    expect(find.byKey(pw), findsOneWidget);
    expect(t.widget<Primary>(find.byType(Primary)).action, isNull);
    await t.enterText(find.byKey(pw), 'mistake');
    await t.pump();
    await tap(t, find.text('Decode image'));
    expect(find.text('mistake'), findsNothing);
    expect(find.text('Copy message'), findsNothing);
    expect(find.byKey(pw), findsOneWidget);
    await t.enterText(find.byKey(pw), 'demo');
    await t.pump();
    await tap(t, find.text('Decode image'));
    expect(find.text('Password verified'), findsOneWidget);
    expect(find.byKey(pw), findsNothing);
    await tap(t, find.byTooltip('Clear all'));
    await tap(t, find.text('Choose image'));
    await t.enterText(find.byKey(pw), 'sensitive');
    files.protected = false;
    await tap(t, find.text('Change'));
    expect(find.byKey(pw), findsNothing);
    await tap(t, find.text('Decode image'));
    expect(files.submitted, '');
    await tap(t, find.byTooltip('Clear all'));
    files.invalid = true;
    await tap(t, find.text('Choose image'));
    expect(find.byKey(pw), findsNothing);
    expect(find.textContaining('No readable'), findsOneWidget);
    expect(find.text('Copy message'), findsNothing);
  });
  testWidgets('Optional password, file preview, size and cancelled save', (
    t,
  ) async {
    final files = Files();
    await t.pumpWidget(StegoApp(files: files, motion: false));
    await tap(t, find.text('Choose image'));
    expect(find.byKey(pw), findsOneWidget);
    await t.enterText(find.byKey(const Key('message')), 'x' * 257);
    await t.pump();
    expect(t.widget<Primary>(find.byType(Primary)).action, isNull);
    await t.enterText(find.byKey(const Key('message')), 'x' * 256);
    await t.pump();
    await tap(t, find.text('Encode image'));
    expect(files.submitted, '');
    expect(find.text('Image ready'), findsOneWidget);
    files.cancel = true;
    await tap(t, find.text('Save PNG'));
    expect(find.text('Image saved'), findsNothing);
    files.cancel = false;
    await tap(t, find.text('Save PNG'));
    expect(files.saved, true);
    expect(find.text('Image saved'), findsOneWidget);
  });
  testWidgets('A suggestion cannot replace the literal text', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Reading({
            'literal': 'wecametogether',
            'reading': 'we came together',
            'exact': false,
            'protected': true,
            'alternative': 'we came to get her',
            'uncertain': true,
          }),
        ),
      ),
    );
    expect(find.text('wecametogether'), findsOneWidget);
    expect(find.textContaining('Suggested spacing'), findsOneWidget);
    expect(find.textContaining('We came to get her'), findsOneWidget);
  });
  test('Budget and stream boundaries', () async {
    const mib = ImportBudget.mib;
    expect(
      ImportBudget.limit(ImportBudget.fromAvailable(2 * 1024 * mib)),
      128 * mib,
    );
    expect(
      ImportBudget.limit(ImportBudget.fromAvailable(200 * mib)),
      lessThan(32 * mib),
    );
    expect(ImportBudget.limit(ImportBudget.fromAvailable(null)), 64 * mib);
    for (final n in [0, 1, 3, 129 * mib]) {
      await expectLater(
        Engine.prepare(
          Stream.value(Uint8List(2)),
          n,
          decode: false,
          memoryBudget: 1000 * mib,
        ),
        throwsFormatException,
      );
    }
  });
  const testPhoto = String.fromEnvironment('SG_PHOTO');
  if (testPhoto.isNotEmpty) {
    test(
      'Flutter to Rust, V14 clear and protected photos, invalid inputs',
      () async {
        final f = File(testPhoto);
        final photo = await Engine.prepare(
          f.openRead(),
          await f.length(),
          decode: false,
        );
        expect(photo.png[0], 137);
        expect(photo.protected, false);
        await expectLater(
          Engine.prepare(
            Stream.value(photo.png),
            photo.png.length,
            decode: true,
          ),
          throwsFormatException,
        );
        for (final key in ['', 'QA 19']) {
          final png = await Engine.run(
            1,
            photo.png,
            text: 'We came to get her',
            password: key,
          );
          final rx = await Engine.prepare(
            Stream.value(png),
            png.length,
            decode: true,
          );
          expect(rx.protected, key.isNotEmpty);
          final result = jsonDecode(
            utf8.decode(await Engine.run(2, rx.png, password: key)),
          );
          expect(result['reading'], 'we came to get her');
          expect(result['literal'], 'wecametogether');
          expect(result['protected'], key.isNotEmpty);
          await expectLater(
            Engine.run(2, rx.png, password: 'wrong'),
            throwsFormatException,
          );
        }
      },
    );
  }
}
