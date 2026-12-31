package com.docsyaar.docs_yaar;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.zip.*;
import javax.xml.parsers.*;
import org.xml.sax.*;
import org.xml.sax.helpers.DefaultHandler;

/** Read only content.xml. No embedded objects, styles, links or formulas are evaluated. */
final class OpenDocumentPreview extends DefaultHandler {
    private static final String NS = "urn:oasis:names:tc:opendocument:xmlns:";
    private static final String OFFICE = NS + "office:1.0", TEXT = NS + "text:1.0";
    private static final String TABLE = NS + "table:1.0", DRAW = NS + "drawing:1.0";
    private static final int LIMIT = 4 * 1024 * 1024;
    private final String kind;
    private final boolean sheet;
    private final StringBuilder output = new StringBuilder(), cell = new StringBuilder();
    private int depth, body, content, paragraph, row, column, skip, pages;
    private int rowCopies, copies, blanks, fields, rows;
    private String fallback;
    private final List<Integer> headings = new ArrayList<>();
    private final List<Integer> rowNumbers = new ArrayList<>();
    private int lineIndex, sheetRow;
    private final List<String> values = new ArrayList<>();

    private OpenDocumentPreview(String kind) {
        this.kind = kind;
        sheet = kind.equals("spreadsheet");
    }

    private static byte[] part(ZipFile zip, String name, int max) throws IOException {
        ZipEntry entry = zip.getEntry(name);
        if (entry == null || entry.getSize() <= 0 || entry.getSize() > max)
            throw new IOException("Missing or oversized OpenDocument part.");
        byte[] bytes = new byte[(int) entry.getSize()];
        try (DataInputStream in = new DataInputStream(zip.getInputStream(entry))) {
            in.readFully(bytes);
            CRC32 crc = new CRC32();
            crc.update(bytes);
            if (in.read() != -1 || crc.getValue() != entry.getCrc())
                throw new IOException("Damaged OpenDocument.");
        }
        return bytes;
    }

    static OfficeImport.Document read(ZipFile zip, String hint) throws IOException {
        Set<String> names = new HashSet<>();
        Enumeration<? extends ZipEntry> entries = zip.entries();
        while (entries.hasMoreElements()) {
            String name = entries.nextElement().getName().toLowerCase(Locale.ROOT);
            if (!names.add(name) || name.startsWith("scripts/") || name.startsWith("basic/"))
                throw new IOException("Duplicate entries or scripts in OpenDocument.");
        }
        String mime = new String(part(zip, "mimetype", 128), StandardCharsets.US_ASCII);
        String kind, type;
        switch (mime) {
            case "application/vnd.oasis.opendocument.text": kind = "text"; type = "odt"; break;
            case "application/vnd.oasis.opendocument.spreadsheet": kind = "spreadsheet"; type = "ods"; break;
            case "application/vnd.oasis.opendocument.presentation": kind = "presentation"; type = "odp"; break;
            default: throw new IOException("Unsupported OpenDocument type.");
        }
        if (!hint.isEmpty() && !hint.equals(type)) throw new IOException("Document type mismatch.");
        String xml = new String(part(zip, "content.xml", LIMIT), StandardCharsets.UTF_8);
        if (xml.contains("<!DOCTYPE") || xml.contains("<!ENTITY") || xml.indexOf(0) >= 0)
            throw new IOException("Unsupported OpenDocument XML.");
        OpenDocumentPreview handler = new OpenDocumentPreview(kind);
        try {
            SAXParserFactory factory = SAXParserFactory.newInstance();
            factory.setNamespaceAware(true);
            factory.newSAXParser().parse(new InputSource(new StringReader(xml)), handler);
        } catch (SAXException | ParserConfigurationException error) {
            throw new IOException("Invalid, encrypted or oversized OpenDocument preview.", error);
        }
        if (handler.output.length() == 0) throw new IOException("No readable OpenDocument text.");
        return new OfficeImport.Document(type, handler.output.toString().getBytes(StandardCharsets.UTF_8), handler.headings, handler.rowNumbers);
    }

    private static int repeat(String raw) throws SAXException {
        if (raw == null) return 1;
        try {
            int n = Integer.parseInt(raw);
            if (n > 0 && n <= 1048576) return n;
        } catch (NumberFormatException ignored) { }
        throw new SAXException("Invalid repetition");
    }

    private void append(String text) throws SAXException {
        StringBuilder dest = sheet ? cell : output;
        if (dest.length() + text.length() > (sheet ? 65536 : LIMIT)) throw new SAXException("Text limit");
        if (!sheet) {
            for (int i = 0; i < text.length(); i++)
                if (text.charAt(i) == '\n' && ++lineIndex > 100000) throw new SAXException("Line limit");
        }
        dest.append(text);
    }

    @Override public void startElement(String uri, String name, String q, Attributes a) throws SAXException {
        if (++depth > 128) throw new SAXException("Depth limit");
        if (skip != 0) return;
        if (OFFICE.equals(uri)) {
            if (depth == 2 && name.equals("body")) body = depth;
            if (body != 0 && depth == body + 1 && name.equals(kind)) content = depth;
            if (name.equals("annotation")) skip = depth;
        }
        if (content == 0) return;
        if (TEXT.equals(uri) && name.equals("tracked-changes")) { skip = depth; return; }
        if (sheet && TABLE.equals(uri)) {
            if (name.equals("table")) {
                if (row != 0) { skip = depth; return; }
                String title = a.getValue(TABLE, "name");
                values.add("[" + (title == null ? ++pages : title) + "]");
                sheetRow = 0;
                rowNumbers.add(0);
                headings.add(rows);
                emitRow(1);
            } else if (name.equals("table-row")) {
                if (row != 0) throw new SAXException("Nested row");
                row = depth;
                rowCopies = repeat(a.getValue(TABLE, "number-rows-repeated"));
                blanks = 0;
            } else if (row != 0 && (name.equals("table-cell") || name.equals("covered-table-cell"))) {
                if (column != 0) throw new SAXException("Nested cell");
                column = depth;
                copies = repeat(a.getValue(TABLE, "number-columns-repeated"));
                cell.setLength(0);
                fallback = null;
                for (String key : new String[]{"string-value","value","date-value","time-value","boolean-value"}) {
                    fallback = a.getValue(OFFICE, key);
                    if (fallback != null) break;
                }
            }
        }
        if (kind.equals("presentation") && DRAW.equals(uri) && name.equals("page")) {
            headings.add(lineIndex);
            append("[" + (++pages) + "]\n");
        }
        if (TEXT.equals(uri) && (!sheet || column != 0)) {
            if (name.equals("p") || name.equals("h")) {
                if (sheet && cell.length() != 0) append("\n");
                if (!sheet && name.equals("h")) headings.add(lineIndex);
                paragraph = depth;
            } else if (paragraph != 0) {
                if (name.equals("tab")) append("\t");
                if (name.equals("line-break")) append("\n");
                if (name.equals("s")) {
                    int count = repeat(a.getValue(TEXT, "c"));
                    if (count > 65536) throw new SAXException("Space limit");
                    char[] spaces = new char[count];
                    Arrays.fill(spaces, ' ');
                    append(new String(spaces));
                }
            }
        }
    }

    @Override public void characters(char[] data, int start, int length) throws SAXException {
        if (skip == 0 && paragraph != 0) append(new String(data, start, length));
    }

    @Override public void endElement(String uri, String name, String q) throws SAXException {
        if (skip == depth) skip = 0;
        if (depth == paragraph) {
            paragraph = 0;
            if (!sheet) append("\n");
        }
        if (depth == column) {
            column = 0;
            String value = cell.length() == 0 && fallback != null ? fallback : cell.toString();
            if (value.isEmpty()) blanks = Math.min(257, blanks + copies);
            else {
                if (values.size() + blanks + copies > 256 || value.length() > 65536)
                    throw new SAXException("Column limit");
                values.addAll(Collections.nCopies(blanks, ""));
                blanks = 0;
                values.addAll(Collections.nCopies(copies, value));
            }
        }
        if (depth == row) {
            if (sheetRow + rowCopies > 1048576) throw new SAXException("Sheet row limit");
            if (!values.isEmpty()) {
                emitRow(rowCopies);
                for (int i = 1; i <= rowCopies; i++) rowNumbers.add(sheetRow + i);
            }
            sheetRow += rowCopies;
            row = 0;
        }
        if (depth == content) content = 0;
        if (depth == body) body = 0;
        depth--;
    }

    private void emitRow(int count) throws SAXException {
        rows += count;
        fields += count * values.size();
        if (rows > 100000 || fields > 250000) throw new SAXException("Table limit");
        StringBuilder line = new StringBuilder();
        for (String value : values) {
            if (line.length() != 0) line.append('\t');
            line.append('"').append(value.replace("\"", "\"\"")).append('"');
            if (line.length() > LIMIT) throw new SAXException("Row limit");
        }
        line.append('\n');
        if (output.length() + (long) line.length() * count > LIMIT) throw new SAXException("Output limit");
        for (int i = 0; i < count; i++) output.append(line);
        values.clear();
    }
}
