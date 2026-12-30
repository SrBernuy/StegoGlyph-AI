// Optional visual regression export. Supply SG_PHOTO, SG_LIBRARY and SG_SHOTS.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stegoglyph/main.dart';
import 'package:stegoglyph/native.dart';

class _Local extends PhotoFiles {
  _Local(this.source);
  Photo source;
  @override
  Future<Photo> pick(BuildContext context, bool decode) async => source;
}

void main() {
  const output = String.fromEnvironment('SG_SHOTS');
  const input = String.fromEnvironment('SG_PHOTO');
  testWidgets('Real Flutter frame sequence with and without a password', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(402, 874);
    addTearDown(t.view.reset);
    final scene = GlobalKey();
    final photos = await t.runAsync(() async {
      for (final entry in {
        'DM Sans': 'assets/fonts/DMSans.ttf',
        'Sora': 'assets/fonts/Sora.ttf',
        'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      }.entries) {
        await (FontLoader(
          entry.key,
        )..addFont(rootBundle.load(entry.value))).load();
      }
      final f = File(input);
      final original = await Engine.prepare(
        f.openRead(),
        await f.length(),
        decode: false,
      );
      final list = [original];
      for (final pw in ['', 'demo']) {
        final out = await Engine.run(
          1,
          original.png,
          text: 'Meet me by the lake at sunset.',
          password: pw,
        );
        list.add(
          await Engine.prepare(Stream.value(out), out.length, decode: true),
        );
      }
      return list;
    });
    expect(photos, isNotNull);
    final files = _Local(photos!.first);
    await t.pumpWidget(
      RepaintBoundary(
        key: scene,
        child: StegoApp(files: files),
      ),
    );
    Future<void> frame(String name) async {
      await t.pump(const Duration(milliseconds: 500));
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await t.pump(const Duration(milliseconds: 40));
      await t.runAsync(() async {
        final boundary =
            scene.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await boundary.toImage(pixelRatio: 2);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        await File('$output/$name.png')
            .writeAsBytes(data!.buffer.asUint8List());
        img.dispose();
      });
      expect(t.takeException(), isNull);
    }

    Future<void> tap(String label) async {
      await t.tap(find.text(label));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    }

    await frame('01-encode');
    await tap('Choose image');
    await t.enterText(
      find.byKey(const Key('message')),
      'Meet me by the lake at sunset.',
    );
    await t.enterText(find.byKey(const Key('password')), 'demo');
    FocusManager.instance.primaryFocus?.unfocus();
    await frame('02-image');
    await tap('Decode');
    await frame('03-decode');
    files.source = photos[1];
    await tap('Choose image');
    expect(find.byType(TextField), findsNothing);
    await frame('04-clear');
    files.source = photos[2];
    await tap('Change');
    expect(find.byType(TextField), findsOneWidget);
    await frame('05-password');
    t.view.physicalSize = const Size(1100, 756);
    await tap('Encode');
    await frame('06-windows');
    await tap('Choose image');
    await frame('07-windows-image');
    await t.pumpWidget(const SizedBox());
  }, skip: output.isEmpty || input.isEmpty);
}
