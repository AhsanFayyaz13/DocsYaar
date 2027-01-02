import 'dart:convert';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import 'text_import.dart';

const legacyFormats = {'doc', 'xls', 'ppt'};
const imageFormats = {'jpg', 'png', 'webp'};
const _channel = MethodChannel('docsyaar/storage');

class PickedDocument {
  const PickedDocument._(
    this.type,
    this.name,
    this.source,
    this.bytes,
    this.identity,
    this.revision,
    this.headings,
    this.rowNumbers,
  );
  final String type;
  final String name;
  final String source;
  final Uint8List bytes;
  final String identity;
  final Uint8List? revision;
  final Set<int> headings;
  final List<int> rowNumbers;

  static Future<PickedDocument?> pick([String? sourceUri]) async {
    final data = await _channel.invokeMapMethod<String, dynamic>(
      sourceUri == null ? 'pick' : 'reopen',
      sourceUri,
    );
    return fromData(data);
  }

  static Future<PickedDocument?> fromData(Map<String, dynamic>? data) async {
    if (data == null) return null;
    final source = data['source'] as String;
    final bytes = data['bytes'] as Uint8List;
    final type = data['type'] as String;
    if (!const {
          'docx',
          'xlsx',
          'pptx',
          'pdf',
          ...legacyFormats,
          ...imageFormats,
          ...textFormats,
        }.contains(type) ||
        bytes.isEmpty ||
        bytes.length > 24 * 1024 * 1024) {
      throw const FormatException(
        'Unsupported file or file larger than 24 MiB.',
      );
    }
    final identity = await Isolate.run(() => documentKey(source, bytes));
    return PickedDocument._(
      type,
      data['name'] as String,
      source,
      bytes,
      identity,
      data['revision'] as Uint8List?,
      (data['headings'] as List?)?.whereType<int>().toSet() ?? const <int>{},
      (data['rowNumbers'] as List?)?.cast<int>() ?? const <int>[],
    );
  }
}

String documentKey(String source, Uint8List bytes) =>
    sha256.convert(utf8.encode('$source\n${sha256.convert(bytes)}')).toString();

Future<bool> saveCopy(String type, String? source, Uint8List bytes) async =>
    await _channel.invokeMethod<bool>('saveCopy', {
      'type': type,
      'source': source,
      'bytes': bytes,
    }) ??
    false;
