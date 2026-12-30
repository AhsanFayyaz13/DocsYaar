import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';

/// A bundled sample or a specific revision of a picked document.
class DraftStore {
  DraftStore(Directory root, String type, {String? identity}) {
    if (!const {'docx', 'xlsx', 'pptx'}.contains(type)) {
      throw ArgumentError.value(type);
    }
    if (identity != null && !RegExp(r'^[a-f0-9]{64}$').hasMatch(identity)) {
      throw ArgumentError('Invalid document key');
    }
    final key = identity ?? 'sample';
    _file = File('${root.path}/$key-$type.v1.draft');
  }

  late final File _file;
  static const _limit = 24 * 1024 * 1024;

  static Future<DraftStore> forDocument(String type, String? identity) async {
    const channel = MethodChannel('docsyaar/storage');
    final path = await channel.invokeMethod<String>('draftDirectory');
    if (path == null || path.isEmpty) {
      throw StateError('Private storage unavailable');
    }
    return DraftStore(Directory(path), type, identity: identity);
  }

  Future<bool> exists() => _file.exists();

  Future<Uint8List> read() async {
    final size = await _file.length();
    if (size <= 32 || size > _limit + 32) {
      throw const FormatException('Invalid draft size');
    }
    final raw = await _file.readAsBytes();
    final data = Uint8List.sublistView(raw, 32);
    if (!listEquals(sha256.convert(data).bytes, raw.sublist(0, 32))) {
      throw const FormatException('Damaged draft');
    }
    return data;
  }

  Future<void> write(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > _limit) {
      throw const FormatException('Draft outside the 24 MiB limit');
    }
    final tmp = File('${_file.path}.tmp');
    final payload = BytesBuilder(copy: false)
      ..add(sha256.convert(bytes).bytes)
      ..add(bytes);
    // A kill before rename leaves the last completed snapshot in place.
    await tmp.writeAsBytes(payload.takeBytes(), flush: true);
    await tmp.rename(_file.path);
  }

  Future<void> discard() async {
    final tmp = File('${_file.path}.tmp');
    if (await tmp.exists()) await tmp.delete();
    if (await exists()) await _file.delete();
  }
}

/// Serialize snapshots and include edits made while an earlier write was pending.
class DraftWriter {
  DraftWriter(this.store, this.snapshot);
  final DraftStore store;
  final Future<Uint8List> Function() snapshot;
  int _revision = 0;
  int _written = 0;
  Future<void>? _pending;

  bool get dirty => _revision != _written;
  void changed() => _revision++;

  Future<void> flush() =>
      _pending ??= _write().whenComplete(() => _pending = null);

  Future<void> _write() async {
    while (dirty) {
      final version = _revision;
      await store.write(await snapshot());
      _written = version;
    }
  }
}
