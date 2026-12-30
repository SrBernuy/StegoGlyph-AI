import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'identity.dart';
import 'native.dart';
import 'pulso_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final font in ['Sora', 'DMSans']) {
      final text = await rootBundle.loadString('assets/fonts/$font-OFL.txt');
      yield LicenseEntryWithLineBreaks([font], text);
    }
  });
  runApp(const StegoApp());
}

class StegoApp extends StatelessWidget {
  const StegoApp({
    super.key,
    this.files = const PhotoFiles(),
    this.motion = true,
  });
  final PhotoFiles files;
  final bool motion;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'StegoGlyph',
    theme: ThemeData(
      brightness: Brightness.dark,
      fontFamily: 'DM Sans',
      scaffoldBackgroundColor: ink,
      colorScheme: ColorScheme.fromSeed(
        seedColor: violet,
        brightness: Brightness.dark,
        primary: violet,
        surface: panel,
        onPrimary: ink,
        onSurface: light,
        error: alert,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: violet,
        selectionColor: violet.withValues(alpha: .28),
        selectionHandleColor: violet,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: false,
        contentPadding: EdgeInsets.symmetric(vertical: 13),
        hintStyle: TextStyle(
          color: dim,
          fontSize: 17,
          fontWeight: FontWeight.w400,
        ),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: violet, width: 2),
        ),
        border: UnderlineInputBorder(borderSide: BorderSide(color: line)),
      ),
    ),
    home: Home(files: files, motion: motion),
  );
}

class PhotoFiles {
  const PhotoFiles();
  Future<bool?> _source(BuildContext context) => showModalBottomSheet<bool>(
    context: context,
    backgroundColor: panel,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('Choose image', style: headline(20)),
              trailing: IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
            for (final library in [true, false])
              ListTile(
                leading: Icon(
                  library ? Icons.photo_library_outlined : Icons.folder_open,
                  color: violet,
                ),
                title: Text(library ? 'Photo library' : 'Files'),
                trailing: const Icon(Icons.chevron_right, color: dim),
                onTap: () => Navigator.pop(ctx, library),
              ),
          ],
        ),
      ),
    ),
  );
  Future<Photo?> pick(BuildContext context, bool decode) async {
    final library = Platform.isIOS ? await _source(context) : false;
    if (library == null || !context.mounted) return null;
    final file = await FilePicker.pickFile(
      dialogTitle: 'Choose an image',
      type: library ? FileType.image : FileType.custom,
      allowedExtensions: library
          ? null
          : const ['jpg', 'jpeg', 'png', 'heic', 'heif'],
      darwinOptions: const DarwinOptions(
        assetRepresentationMode: DarwinAssetRepresentationMode.current,
      ),
    );
    if (file == null) return null;
    try {
      return await Engine.prepare(
        file.readAsByteStream(),
        await file.length() ?? 0,
        decode: decode,
      );
    } finally {
      if (Platform.isIOS || Platform.isAndroid) {
        try {
          await FilePicker.clearTemporaryFiles();
        } on PlatformException {
          /* best effort */
        }
      }
    }
  }

  Future<bool> save(Uint8List png) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final where = await FilePicker.saveFile(
      dialogTitle: 'Save verified PNG',
      fileName: 'StegoGlyph-$stamp.png',
      mimeType: 'image/png',
      bytes: png,
      windowsOptions: const WindowsOptions(saveExtensions: ['png']),
    );
    return where != null;
  }

  Future<Uint8List> process({
    required bool encode,
    required Photo image,
    required String text,
    required String password,
  }) => Engine.run(encode ? 1 : 2, image.png, text: text, password: password);
}

enum _Stage { idle, picking, processing, saving }

class Home extends StatefulWidget {
  const Home({super.key, required this.files, required this.motion});
  final PhotoFiles files;
  final bool motion;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final message = TextEditingController(), secret = TextEditingController();
  final beat = ValueNotifier(0);
  final scroll = ScrollController();
  bool encoding = true, reveal = false, saved = false, encrypted = false;
  _Stage stage = _Stage.idle;
  Photo? photo;
  Uint8List? output;
  Map<String, dynamic>? result;
  String? error;
  bool get busy => stage != _Stage.idle;
  bool get ready => output != null || result != null;
  bool get working => stage == _Stage.processing;
  bool get ask => !encoding && photo?.protected == true;
  int get count => utf8
      .encode(message.text.toLowerCase().replaceAll(RegExp(r'\s+'), ''))
      .length;

  @override
  void dispose() {
    beat.dispose();
    message.dispose();
    secret.dispose();
    scroll.dispose();
    super.dispose();
  }

  void forgetImage(Uint8List? data) {
    if (data != null) MemoryImage(data).evict();
  }

  void clear({bool keepMessage = false}) {
    if (!keepMessage) message.clear();
    secret.clear();
    reveal = false;
    forgetImage(photo?.png);
    forgetImage(output);
    photo = null;
    result = null;
    output = null;
    error = null;
    saved = false;
    encrypted = false;
  }

  void top() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void reset([bool? mode]) {
    if (busy || mode == encoding) return;
    FocusScope.of(context).unfocus();
    setState(() {
      encoding = mode ?? encoding;
      clear();
    });
    beat.value++;
    top();
  }

  Future<void> guard(_Stage next, Future<void> Function() task) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      stage = next;
      error = null;
      reveal = false;
    });
    beat.value++;
    try {
      await task();
    } catch (e) {
      if (mounted) {
        setState(() {
          if (next == _Stage.picking) clear(keepMessage: encoding && !ready);
          secret.clear();
          error = e is FormatException
              ? e.message
              : next == _Stage.saving
              ? 'Could not save this image. Try another location.'
              : next == _Stage.picking
              ? 'Could not open this photo. Try a different file.'
              : 'Could not complete the operation. Please try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => stage = _Stage.idle);
        beat.value++;
        if (next == _Stage.processing || error != null) top();
      }
    }
  }

  Future<void> choose() => guard(_Stage.picking, () async {
    final selected = await widget.files.pick(context, !encoding);
    if (!mounted || selected == null) return;
    setState(() {
      if (photo != null || !encoding) clear();
      photo = selected;
    });
  });
  void remove() {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() => clear(keepMessage: encoding && !ready));
    beat.value++;
  }

  Future<void> save() => guard(_Stage.saving, () async {
    final ok = await widget.files.save(output!);
    if (ok && mounted) setState(() => saved = true);
  });
  Future<void> run() => guard(_Stage.processing, () async {
    final password = encoding || ask ? secret.text : '';
    final data = await widget.files.process(
      encode: encoding,
      image: photo!,
      text: encoding ? message.text : '',
      password: password,
    );
    if (!mounted) return;
    final reading = encoding
        ? null
        : jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
    if (reading != null &&
        (reading['protected'] != ask ||
            reading['literal'] is! String ||
            reading['reading'] is! String)) {
      throw const FormatException(
        'Could not verify the message. Try another image.',
      );
    }
    setState(() {
      secret.clear();
      message.clear();
      if (encoding) {
        encrypted = password.isNotEmpty;
        output = data;
        forgetImage(photo?.png);
        photo = null;
      } else {
        result = reading;
      }
    });
  });

  void openPhoto() {
    if (busy) return;
    final png = output ?? photo!.png;
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          backgroundColor: ink,
          body: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                InteractiveViewer(
                  maxScale: 6,
                  child: Image.memory(png, fit: BoxFit.contain),
                ),
                Positioned(
                  left: 12,
                  top: 12,
                  child: Material(
                    color: const Color(0xbb0b0b16),
                    shape: const CircleBorder(),
                    child: BackButton(onPressed: () => Navigator.pop(context)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void edited(String _) {
    if (!mounted) return;
    setState(() => error = null);
    beat.value++;
  }

  Widget source(bool wide, double area, bool short) {
    final png = output ?? photo?.png;
    final loaded = png != null;
    final minimal = !encoding && !loaded;
    final picking = stage == _Stage.picking;
    final motion = widget.motion && !MediaQuery.disableAnimationsOf(context);
    final imageHeight = wide
        ? area
        : short
        ? 163.0
        : result != null
        ? 197.0
        : encoding
        ? 213.0
        : 238.0;
    final waveHeight = loaded
        ? (wide
              ? 75.0
              : short
              ? 51.0
              : 65.0)
        : wide
        ? 262.0
        : short
        ? (minimal ? 206.0 : 136.0)
        : minimal
        ? 292.0
        : 212.0;
    final picture = !loaded
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: EdgeInsets.only(
              top: wide ? 0 : 15,
              left: wide ? 0 : 21,
              right: wide ? 0 : 21,
            ),
            child: FramePhoto(
              png: png,
              height: imageHeight,
              onOpen: busy ? null : openPhoto,
              change: ready || busy ? null : choose,
              remove: ready || busy ? null : remove,
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (motion)
          AnimatedSize(
            duration: const Duration(milliseconds: 360),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: picture,
          )
        else
          picture,
        Pulse(
          reverse: !encoding,
          busy: busy,
          calm: ready,
          beat: beat,
          compact: loaded,
          height: waveHeight,
          motion: widget.motion,
        ),
        if (!loaded)
          Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: light,
                  disabledForegroundColor: dim,
                  side: const BorderSide(color: Color(0xffc7b9ff), width: 1.2),
                  minimumSize: const Size(0, 49),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 12,
                  ),
                  shape: const StadiumBorder(),
                  backgroundColor: const Color(0x501e1b34),
                  textStyle: const TextStyle(
                    fontFamily: 'DM Sans',
                    fontWeight: FontWeight.w500,
                    fontSize: 18,
                  ),
                ),
                onPressed: busy ? null : choose,
                icon: picking
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_rounded, size: 24),
                label: Text(picking ? 'Opening image…' : 'Choose image'),
              ),
            ),
          ),
      ],
    );
  }

  Widget messageField() {
    final n = count;
    final extra = n - 256;
    final unit = extra == 1 ? 'byte' : 'bytes';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Message', style: headline(16, weight: 550))),
            Text(
              '$n / 256 B',
              style: caption.copyWith(
                color: n > 256 ? alert : dim,
                fontSize: 14,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          key: const Key('message'),
          controller: message,
          enabled: !busy,
          maxLines: 4,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(color: light, fontSize: 17, height: 1.48),
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          onTap: () => beat.value++,
          onChanged: edited,
          decoration: InputDecoration(
            hintText: 'Write your message',
            errorText: n > 256 ? 'Remove $extra $unit to continue.' : null,
          ),
        ),
        const SizedBox(height: 23),
      ],
    );
  }

  Widget passwordField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const Key('password'),
        controller: secret,
        enabled: !busy,
        obscureText: !reveal,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        autofillHints: null,
        keyboardType: TextInputType.visiblePassword,
        style: TextStyle(
          color: light,
          fontSize: 17,
          letterSpacing: reveal ? 0 : 1.25,
        ),
        onChanged: (_) => setState(() => error = null),
        onTap: () => beat.value++,
        onSubmitted: (_) {
          if (canRun) run();
        },
        decoration: InputDecoration(
          hintText: encoding ? 'Password (optional)' : 'Password',
          hintStyle: const TextStyle(
            color: light,
            fontSize: 17,
            letterSpacing: 0,
          ),
          suffixIcon: IconButton(
            tooltip: reveal ? 'Hide password' : 'Show password',
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 1),
            onPressed: busy
                ? null
                : () {
                    setState(() => reveal = !reveal);
                    beat.value++;
                  },
            icon: Icon(
              reveal
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 22,
              color: const Color(0xffddd9f7),
            ),
          ),
        ),
      ),
      if (encoding && secret.text.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 10),
          child: Text(
            'Without a password, the message is unencrypted.',
            style: caption,
          ),
        ),
    ],
  );
  bool get canRun =>
      !busy &&
      photo != null &&
      !ready &&
      (encoding
          ? (count > 0 && count <= 256)
          : (!ask || secret.text.isNotEmpty));

  Widget fields(bool wide) {
    final reading = result;
    if (working || output != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (working)
            const SizedBox.square(
              dimension: 40,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: violet),
            )
          else
            Container(
              width: 49,
              height: 49,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0x1cb6a6ff),
                border: Border.all(color: const Color(0x85b8aaff)),
              ),
              child: const Icon(Icons.check_rounded, color: violet, size: 28),
            ),
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Text(
              working
                  ? (encoding ? 'Encoding image…' : 'Reading image…')
                  : saved
                  ? 'Image saved'
                  : 'Image ready',
              style: headline(23),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 10),
          if (!working) StatusLine(encrypted),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 15),
              child: Notice(error!),
            ),
        ],
      );
    }
    if (reading != null) return Reading(reading);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Notice(error!),
          ),
        if (encoding) messageField(),
        if (ask)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Icon(Icons.lock_outline, size: 17, color: violet),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Password protected',
                    style: TextStyle(color: violet, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        if (encoding || ask) passwordField(),
        if (wide && !encoding && !ask && photo != null)
          Text('Ready to decode', style: headline(22)),
      ],
    );
  }

  Widget primary() {
    if (working || stage == _Stage.saving) {
      return Primary(
        working ? 'Working…' : 'Saving…',
        action: null,
        working: true,
      );
    }
    if (output != null) {
      return Primary(
        saved ? 'Save PNG again' : 'Save PNG',
        icon: Icons.file_download_outlined,
        action: busy ? null : save,
      );
    }
    if (result != null) {
      return Primary(
        'Copy message',
        icon: Icons.copy_outlined,
        action: () =>
            copyReading(context, sentence(result!['reading'] as String)),
      );
    }
    return Primary(
      encoding
          ? 'Encode image'
          : error != null && ask
          ? 'Try again'
          : 'Decode image',
      action: canRun ? run : null,
    );
  }

  Widget header() => Row(
    children: [
      const CustomPaint(size: Size(31, 34), painter: Glyph()),
      const SizedBox(width: 10),
      Expanded(child: Text('StegoGlyph', style: headline(20, weight: 700))),
      IconButton(
        onPressed: busy ? null : () => reset(),
        alignment: Alignment.centerRight,
        padding: EdgeInsets.zero,
        tooltip: 'Clear all',
        icon: const Icon(Icons.restart_alt_rounded, size: 26),
      ),
    ],
  );

  Widget layout(BoxConstraints c) {
    final wide = c.maxWidth >= 790;
    final short = c.maxHeight < 700;
    final side = wide ? 40.0 : 0.0;
    final space = wide ? 0.0 : 21.0;
    final content = wide ? 1000.0 : 500.0;
    final inner = math.min(c.maxWidth - side * 2, content);
    final gutter = (c.maxWidth - inner) / 2;
    final tabs = ModeTabs(encoding: encoding, switchTo: busy ? null : reset);
    Widget inset(Widget child) => Padding(
      padding: EdgeInsets.symmetric(horizontal: space),
      child: child,
    );
    final waiting = !encoding && photo == null && error == null;
    final lower = wide && !waiting
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 11,
                child: source(
                  true,
                  (c.maxHeight * .47).clamp(240, 360).toDouble(),
                  short,
                ),
              ),
              const SizedBox(width: 50),
              Expanded(
                flex: 10,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    fields(true),
                    if (encoding ||
                        ask ||
                        ready ||
                        working ||
                        error != null ||
                        photo != null)
                      const SizedBox(height: 40),
                    if (encoding || photo != null) primary(),
                  ],
                ),
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              source(false, 0, short),
              SizedBox(
                height: (photo == null && output == null)
                    ? (short ? 26 : 44)
                    : 10,
              ),
              inset(fields(false)),
            ],
          );
    final vertical = wide
        ? 30.0
        : short
        ? 9.0
        : 15.0;
    final bottom = wide
        ? 38.0
        : short
        ? 20.0
        : 37.0;
    return SingleChildScrollView(
      controller: scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(gutter, vertical, gutter, bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: math.max(0, c.maxHeight - vertical - bottom),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                inset(header()),
                SizedBox(
                  height: wide
                      ? 26
                      : short
                      ? 6
                      : 15,
                ),
                inset(tabs),
                if (!wide) lower,
              ],
            ),
            if (wide) ...[
              const SizedBox(height: 24),
              lower,
              const SizedBox(height: 12),
            ] else if (encoding || photo != null || ready)
              Padding(
                padding: const EdgeInsets.only(top: 27),
                child: inset(primary()),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: paper),
        child: SafeArea(
          child: LayoutBuilder(builder: (context, c) => layout(c)),
        ),
      ),
    ),
  );
}
