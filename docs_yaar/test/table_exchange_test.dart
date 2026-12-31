import 'dart:convert';
import 'dart:io';
import 'package:docs_yaar/table_exchange.dart';
import 'package:docs_yaar/text_import.dart';
import 'package:docs_yaar/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 test('Excel copy preserves Urdu, IDs and formula-like input as text',()async{
   final table=parseText(utf8.encode('نام,ID,Note\nنور,001,"=SUM(2,3)"'),'csv');
   final bytes=await workbookCopy(table);
   final c=await openSample('xlsx',bytes) as SheetEditorController;
   addTearDown(c.dispose);
   expect(c.sheet.cellA1('A2').value,'نور');
   expect(c.sheet.cellA1('B2').value,'001');
   expect(c.sheet.cellA1('C2').value,'=SUM(2,3)');
   expect(c.sheet.cellA1('C2').formula,isNull);
 });
 test('CSV quotes, keeps numbers, escapes formula-like text, and includes cached totals',()async{
  final s=SmlWorkbook().sheets.first;
  s.cellA1('A1').value='نور "X",\ntext';
  s.cellA1('B1').value=-5;
  s.cellA1('C1').value=' =2+3';
  s.cellA1('B2')..formula='B1+2'..value=-3;
  final rows=parseText(await csvCopy(s),'csv').rows;
  expect(rows.first,['نور "X",\ntext','-5',"' =2+3"]);
  expect(rows.last,['','-3','']);
  s.cellA1('XFD100').value='overflow';
  await expectLater(csvCopy(s),throwsFormatException);
 });
 testWidgets('Sheet editor menu exports active sheet as CSV in View mode', (
   tester,
 ) async {
   final root = Directory.systemTemp.createTempSync('csv-ui-');
   addTearDown(() => root.deleteSync(recursive: true));
   const channel = MethodChannel('docsyaar/storage');
   final messenger =
       TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
   Map<Object?, Object?>? exported;
   messenger.setMockMethodCallHandler(channel, (call) async {
     if (call.method == 'draftDirectory') return root.path;
     if (call.method == 'saveCopy') {
       exported = call.arguments as Map<Object?, Object?>?;
       return true;
     }
     return null;
   });
   addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
   tester.view.devicePixelRatio = 1;
   tester.view.physicalSize = const Size(390, 800);
   addTearDown(tester.view.resetDevicePixelRatio);
   addTearDown(tester.view.resetPhysicalSize);
   await tester.pumpWidget(
     const MaterialApp(home: SampleEditor('xlsx')),
   );
   for (var i = 0; i < 80 && find.text('Edit').evaluate().isEmpty; i++) {
     await tester.pump(const Duration(milliseconds: 60));
     await tester.runAsync(
       () => Future<void>.delayed(const Duration(milliseconds: 50)),
     );
   }
   await tester.pumpAndSettle();
   await tester.tap(find.byTooltip('File actions'));
   await tester.pumpAndSettle();
   await tester.tap(find.text('Export active sheet as CSV'));
   await tester.pumpAndSettle();
   await tester.tap(find.text('Export CSV'));
   for (var i = 0; i < 40 && exported == null; i++) {
     await tester.pump(const Duration(milliseconds: 100));
     await tester.runAsync(
       () => Future<void>.delayed(const Duration(milliseconds: 25)),
     );
   }
   await tester.pumpAndSettle();
   expect(exported?['type'], 'csv');
   final bytes = exported?['bytes'] as Uint8List?;
   expect(bytes, isNotNull);
   final rows = parseText(bytes!, 'csv').rows;
   expect(rows.isNotEmpty, isTrue);
   expect(find.text('Copy saved. Original unchanged.'), findsOneWidget);
   await tester.pumpWidget(const SizedBox());
 });
}
