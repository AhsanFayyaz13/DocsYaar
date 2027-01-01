import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:docs_yaar/main.dart' show openReaderPdf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Local single page slip rendering diagnostic', () async {
    final bytes = File('../results/phone-025/slip.pdf').readAsBytesSync();
    final c = await openReaderPdf(bytes);
    addTearDown(c.dispose);
    expect(c.pageCount, 1);
    final list = c.lists.single;
    final counts = <String, int>{};
    for (final op in list.ops) {
      counts.update(op.runtimeType.toString(), (n) => n + 1, ifAbsent: () => 1);
    }
    print(
      'ops: $counts, runs: ${list.runs.length}, text length: ${list.plainText.length}',
    );
    expect(list.ops, isNotEmpty);
  });
}
