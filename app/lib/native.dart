import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

typedef _Run = Pointer<Uint8> Function(
  Uint32,
  Pointer<Uint8>,
  UintPtr,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<UintPtr>,
);
typedef _Call = Pointer<Uint8> Function(
  int,
  Pointer<Uint8>,
  int,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<UintPtr>,
);
typedef _Free = Void Function(Pointer<Uint8>, UintPtr);

class Photo {
  const Photo(this.png, this.protected);
  final Uint8List png;
  final bool protected;
}

// This is an admission estimate, not a reservation. The decoder also checks
// dimensions, channel depth and its scratch space before allocating the raster.
class ImportBudget {
  static const mib = 1024 * 1024;
  static const ceiling = 128 * mib;
  static const _channel = MethodChannel('dev.srbernuy.stegoglyph/memory');

  static int limit(int budget) => math.min(ceiling, budget ~/ 5);
  static int fromAvailable(int? bytes) =>
      bytes == null ? 320 * mib : (bytes * 3 ~/ 5).clamp(0, 1536 * mib).toInt();

  static Future<int> available() async {
    int? free;
    try {
      if (Platform.isIOS) {
        final lib = DynamicLibrary.process();
        if (lib.providesSymbol('os_proc_available_memory')) {
          free = lib.lookupFunction<UintPtr Function(), int Function()>(
            'os_proc_available_memory',
          )();
        }
      } else if (Platform.isAndroid) {
        free = await _channel.invokeMethod<int>('available');
      } else if (Platform.isWindows) {
        // MEMORYSTATUSEX is two DWORDs followed by seven ULONGLONGs.
        final data = calloc<Uint64>(8);
        try {
          data.cast<Uint32>().value = 64;
          final status = DynamicLibrary.open('kernel32.dll')
              .lookupFunction<
                Int32 Function(Pointer<Uint64>),
                int Function(Pointer<Uint64>)
              >('GlobalMemoryStatusEx');
          if (status(data) != 0) free = math.min(data[2], data[4]);
        } finally {
          calloc.free(data);
        }
      }
    } on PlatformException {
      free = null;
    } on MissingPluginException {
      free = null;
    } on ArgumentError {
      free = null;
    }
    return fromAvailable(free);
  }
}

class Engine {
  static const int maxFile = ImportBudget.ceiling;
  static const memoryMessage =
      'Not enough memory for this photo. Close other apps or choose a smaller one.';

  // Copy picker chunks once, directly into native memory. Dart never keeps a
  // second full-resolution copy or sends the file through the isolate port.
  static Future<Photo> prepare(
    Stream<List<int>> chunks,
    int size, {
    required bool decode,
    int? memoryBudget,
  }) async {
    final budget = memoryBudget ?? await ImportBudget.available();
    if (size <= 0) throw const FormatException('Could not read this image.');
    if (size > maxFile) {
      throw const FormatException('Choose a file up to 128 MiB.');
    }
    if (size > ImportBudget.limit(budget) || budget < 96 * ImportBudget.mib) {
      throw const FormatException(memoryMessage);
    }
    final src = malloc<Uint8>(size);
    try {
      final buffer = src.asTypedList(size);
      var offset = 0;
      await for (final chunk in chunks) {
        if (chunk.length > size - offset) {
          throw const FormatException(
            'Image changed during import. Select it again.',
          );
        }
        buffer.setRange(offset, offset + chunk.length, chunk);
        offset += chunk.length;
      }
      if (offset != size) {
        throw const FormatException('Image is incomplete. Select it again.');
      }
      final result = await _prepareInWorker(src.address, size, budget, decode);
      if (result.length < 10 || result[0] > 1) {
        throw const FormatException('Could not prepare this image.');
      }
      return Photo(Uint8List.sublistView(result, 1), result[0] == 1);
    } finally {
      malloc.free(src);
    }
  }

  static Future<Uint8List> _prepareInWorker(
    int address,
    int length,
    int budget,
    bool decode,
  ) => Isolate.run(
    () => _call(
      decode ? 5 : 4,
      Pointer<Uint8>.fromAddress(address),
      length,
      budget.toString(),
      '',
    ),
  );

  static Future<Uint8List> run(
    int op,
    Uint8List data, {
    String text = '',
    String password = '',
  }) async {
    if (data.length > maxFile || data.isEmpty) {
      throw const FormatException('Choose a valid photo up to 128 MiB.');
    }
    if (text.contains('\u0000') || password.contains('\u0000')) {
      throw const FormatException('Unsupported control character.');
    }
    final bytes = TransferableTypedData.fromList([data]);
    return Isolate.run(() {
      final image = bytes.materialize().asUint8List();
      final src = malloc<Uint8>(image.length);
      try {
        src.asTypedList(image.length).setAll(0, image);
        return _call(op, src, image.length, text, password);
      } finally {
        malloc.free(src);
      }
    });
  }

  static Uint8List _call(
    int op,
    Pointer<Uint8> src,
    int size,
    String message,
    String password,
  ) {
    const override = String.fromEnvironment('SG_LIBRARY');
    final lib = override.isNotEmpty
        ? DynamicLibrary.open(override)
        : Platform.isIOS
        ? DynamicLibrary.process()
        : DynamicLibrary.open(
            Platform.isWindows ? 'stegoglyph.dll' : 'libstegoglyph.so',
          );
    final run = lib.lookupFunction<_Run, _Call>('sg_process');
    final release = lib
        .lookupFunction<_Free, void Function(Pointer<Uint8>, int)>(
          'sg_release',
        );
    final len = calloc<UintPtr>();
    final text = message.toNativeUtf8();
    final pw = password.toNativeUtf8();
    Pointer<Uint8> result = nullptr;
    try {
      result = run(op, src, size, text, pw, len);
      if (result == nullptr || len.value < 1) {
        throw const FormatException('The local engine could not finish.');
      }
      final buf = result.asTypedList(len.value);
      if (buf[0] != 0) {
        throw FormatException(utf8.decode(Uint8List.sublistView(buf, 1)));
      }
      return Uint8List.fromList(Uint8List.sublistView(buf, 1));
    } finally {
      if (result != nullptr) release(result, len.value);
      for (final p in [text, pw]) {
        final n = p.length;
        p.cast<Uint8>().asTypedList(n).fillRange(0, n, 0);
        malloc.free(p);
      }
      calloc.free(len);
    }
  }
}
