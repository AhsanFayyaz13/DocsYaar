import 'package:docs_yaar/sample_preservation.dart';
import 'package:docs_yaar/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final type in app.fixtures.keys) {
    test('Load, save and reopen $type in memory', () async {
      final controller = await app.openSample(type);
      addTearDown(controller.dispose);
      final bytes = await saveSample(controller);
      expect(bytes.take(2), [80, 75]);
      final copy = await app.openSample(type, bytes);
      addTearDown(copy.dispose);
      expect(copy.runtimeType, controller.runtimeType);
    });
  }
}
