import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:quds_office_editor/quds_office_editor.dart';
import 'text_import.dart';

const _maxBytes=24*1024*1024;

// Preserve leading zeros, decimal separators and literal formula-like text.
Future<Uint8List> workbookCopy(TextTable table)=>Isolate.run((){
  final book=SmlWorkbook();
  final sheet=book.sheets.first;
  for(final (r,row) in table.rows.indexed){
    for(final (c,value) in row.indexed){
      if(value.length>32767||value.contains('\u000c'))throw const FormatException('Invalid spreadsheet cell');
      sheet.cell(SmlCellRef(c,r))..type=SmlCellType.string..value=value;
    }
  }
  final bytes=SheetSerializer().writeBytes(book,recalculate:false);
  if(bytes.length>_maxBytes)throw const FormatException('File too large');
  return bytes;
});

Future<Uint8List> csvCopy(SmlWorksheet sheet) {
  final cells=<int,Map<int,Object>>{};
  for(final cell in sheet.allCells){
    final value=cell.value;
    if(value==null){
      if(cell.formula?.isNotEmpty==true)throw const FormatException('Missing formula result');
      continue;
    }
    (cells[cell.ref.row]??={})[cell.ref.col]=value;
  }
  return _encodeCsv(cells);
}

Future<Uint8List> _encodeCsv(Map<int,Map<int,Object>> cells)=>Isolate.run((){
  var width=1,height=1;
  for(final row in cells.entries){
    if(row.key>=height)height=row.key+1;
    for(final col in row.value.keys){
      if(col>=width)width=col+1;
    }
  }
  if(height>100000||width>256||width*height>250000)throw const FormatException('Preview limit');
  final output=BytesBuilder(copy:false)..add([0xef,0xbb,0xbf]);
  final unsafe=RegExp(r'^\s*[=+@\-＝＋＠－]|^[\t\r\n]');
  for(int r=0;r<height;r++){
    final fields=<String>[];
    for(int col=0;col<width;col++){
      final value=cells[r]?[col];
      var text=value?.toString()??'';
      if(value is num && text.endsWith('.0'))text=text.substring(0,text.length-2);
      if (value is String && unsafe.hasMatch(text)) text = "'$text";
      fields.add('"${text.replaceAll('"', '""')}"');
    }
    output.add(utf8.encode('${fields.join(',')}\r\n'));
    if(output.length>_maxBytes)throw const FormatException('File too large');
  }
  return output.takeBytes();
});
