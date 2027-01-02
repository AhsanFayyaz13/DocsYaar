package com.docsyaar.docs_yaar;

import java.io.*;
import java.util.*;
import java.util.zip.*;

/** Give the editor only the verified members, without extracting to the filesystem. */
public final class OfficeImport {
    private static final int MIB = 1024 * 1024;
    public static final int MAX_BYTES = 24 * MIB;
    private static final int MAX_PART = 12 * MIB;
    private static final int MAX_TOTAL = 32 * MIB;

    private static void check(boolean ok, String reason) throws IOException {
        if (!ok) throw new IOException(reason);
    }

    public static final class Document {
        public final String type;
        public final byte[] bytes;
        public final List<Integer> headings, rowNumbers;
        Document(String type, byte[] bytes) { this(type, bytes, Collections.emptyList(), Collections.emptyList()); }
        Document(String type, byte[] bytes, List<Integer> headings, List<Integer> rowNumbers) {
            this.type = type;
            this.bytes = bytes;
            this.headings = headings;
            this.rowNumbers = rowNumbers;
        }
    }

    // Only the current working copy is eligible. Bound decompression even for
    // drafts saved by the editor, which do not go through the picker again.
    public static byte[] readingPart(byte[] input) throws IOException {
        int total = 0, entries = 0;
        byte[] buffer = new byte[16384];
        try (ZipInputStream zip = new ZipInputStream(new ByteArrayInputStream(input))) {
            for (ZipEntry e; (e = zip.getNextEntry()) != null;) {
                check(++entries <= 2048, "Too many archive entries.");
                boolean body = "word/document.xml".equals(e.getName());
                ByteArrayOutputStream data = body ? new ByteArrayOutputStream() : null;
                for (int n; (n = zip.read(buffer)) != -1;) {
                    total += n;
                    check(total <= MAX_TOTAL, "Preview too large.");
                    if (body) {
                        check(data.size() + n <= 4 * MIB, "Text preview too large.");
                        data.write(buffer, 0, n);
                    }
                }
                if (body && data.size() > 0) return data.toByteArray();
            }
        }
        throw new IOException("Missing document body.");
    }

    // Called only for the viewer's validated DOCX bytes. Editing, recovery and
    // export always use the unmodified package. Carlito includes all four faces.
    static byte[] wordPreview(byte[] input) {
        final String theme = "word/theme/theme1.xml";
        if (input.length > 8 * MIB) return input;
        try (ZipInputStream zip = new ZipInputStream(new ByteArrayInputStream(input))) {
            byte[] buffer = new byte[16384];
            int total = 0;
            byte[] replacement = null;
            for (ZipEntry e; (e = zip.getNextEntry()) != null;) {
                if (e.getName().startsWith("word/fonts/")) return input;
                ByteArrayOutputStream part = theme.equals(e.getName()) ? new ByteArrayOutputStream() : null;
                for (int n; (n = zip.read(buffer)) != -1;) {
                    if ((total += n) > MAX_TOTAL) return input;
                    if (part != null) {
                        if (part.size() + n > 512 * 1024) return input;
                        part.write(buffer, 0, n);
                    }
                }
                if (part == null) continue;
                String xml = part.toString("UTF-8");
                if (xml.indexOf('\ufffd') >= 0) return input;
                String adjusted = xml.replace("<a:latin typeface=\"Aptos\"", "<a:latin typeface=\"Carlito\"");
                if (adjusted.equals(xml)) return input;
                replacement = adjusted.getBytes("UTF-8");
            }
            if (replacement == null) return input;
            ByteArrayOutputStream bytes = new ByteArrayOutputStream(input.length);
            try (ZipInputStream source = new ZipInputStream(new ByteArrayInputStream(input));
                 ZipOutputStream out = new ZipOutputStream(bytes)) {
                for (ZipEntry e; (e = source.getNextEntry()) != null;) {
                    out.putNextEntry(new ZipEntry(e.getName()));
                    if (theme.equals(e.getName())) out.write(replacement);
                    else for (int n; (n = source.read(buffer)) != -1;) out.write(buffer, 0, n);
                    out.closeEntry();
                    if (bytes.size() > 8 * MIB) return input;
                }
            }
            return bytes.toByteArray();
        } catch (IOException | IllegalArgumentException ignored) {
            return input;
        }
    }

    public static byte[] read(InputStream input, String type, File cache) throws IOException {
        return open(input, type, cache).bytes;
    }

    public static boolean legacy(String type) {
        return "doc".equals(type) || "xls".equals(type) || "ppt".equals(type);
    }

    // Follow only the bounded compound-file directory. Never extract embedded
    // objects or execute scripts. The offline viewer handles page conversion.
    private static String legacyType(byte[] bytes) throws IOException {
        String bad = "Unsupported or damaged legacy Office document.";
        check(bytes.length >= 1024, bad);
        java.nio.ByteBuffer b = java.nio.ByteBuffer.wrap(bytes).order(java.nio.ByteOrder.LITTLE_ENDIAN);
        check(b.getLong(0) == 0xe11ab1a1e011cfd0L && b.getShort(28) == -2, bad);
        int shift = b.getShort(30);
        check(shift == 9 || shift == 12, bad);
        int size = 1 << shift;
        int sectors = bytes.length / size - 1;
        check(sectors > 0 && bytes.length % size == 0, bad);
        int count = b.getInt(44);
        check(count > 0 && count <= sectors && count <= 512, bad);
        int[] fat = new int[count];
        int next = b.getInt(68), offset = 76, available = 109;
        for (int i = 0; i < count; i++) {
            if (available == 0) {
                check(next >= 0 && next < sectors, bad);
                offset = (next + 1) * size;
                next = b.getInt(offset + size - 4);
                available = size / 4 - 1;
            }
            int id = b.getInt(offset);
            check(id >= 0 && id < sectors, bad);
            fat[i] = (id + 1) * size;
            offset += 4;
            available--;
        }
        Set<Integer> visited = new HashSet<>();
        int dir = b.getInt(48);
        String kind = null;
        while (dir != -2) {
            check(dir >= 0 && dir < sectors && dir / (size / 4) < count &&
                visited.add(dir) && visited.size() * (size / 128) <= 4096, bad);
            for (int pos = (dir + 1) * size; pos < (dir + 2) * size; pos += 128) {
                int type = b.get(pos + 66);
                if (type == 0) continue;
                int len = b.getShort(pos + 64);
                check(len >= 2 && len <= 64 && len % 2 == 0 && b.getShort(pos + len - 2) == 0, bad);
                String name = new String(bytes, pos, len - 2, java.nio.charset.StandardCharsets.UTF_16LE)
                    .toLowerCase(Locale.ROOT);
                check(!name.contains("vba") && !name.equals("macros") && !name.contains("encrypted")
                    && !name.equals("encryptioninfo"), "Macro-enabled or protected documents are unsupported.");
                if (type != 2) continue;
                String found;
                switch (name) {
                    case "worddocument": found = "doc"; break;
                    case "workbook": case "book": found = "xls"; break;
                    case "powerpoint document": found = "ppt"; break;
                    default: continue;
                }
                check(kind == null && b.getLong(pos + 120) > 0 && b.getLong(pos + 120) <= bytes.length, bad);
                kind = found;
            }
            dir = b.getInt(fat[dir / (size / 4)] + (dir % (size / 4)) * 4);
        }
        check(kind != null, bad);
        return kind;
    }

    // Keep unknown-length streams bounded without doubling a growing backing array.
    private static byte[] readRaw(InputStream input) throws IOException {
        final int blockSize = 64 * 1024;
        List<byte[]> blocks = new ArrayList<>();
        int size = 0;
        while (size < MAX_BYTES) {
            byte[] block = new byte[blockSize];
            int used = 0;
            while (used < block.length) {
                int n = input.read(block, used, block.length - used);
                if (n == -1) break;
                used += n;
            }
            if (used > 0) blocks.add(block);
            size += used;
            if (used < blockSize) break;
        }
        check(size < MAX_BYTES || input.read() == -1, "File exceeds 24 MiB.");
        check(size > 0, "Empty file.");
        if (size == blockSize) return blocks.get(0);
        byte[] raw = new byte[size];
        int offset = 0;
        for (byte[] block : blocks) {
            int count = Math.min(blockSize, size - offset);
            System.arraycopy(block, 0, raw, offset, count);
            offset += count;
        }
        return raw;
    }

    public static Document open(InputStream source, String type, File cache) throws IOException {
        return open(source, type, cache, false);
    }

    // Provider metadata is advisory. Keep draft and export validation strict.
    public static Document openAttachment(InputStream source, String hint, File cache) throws IOException {
        return open(source, hint, cache, true);
    }

    private static Document open(InputStream source, String type, File cache, boolean attachment) throws IOException {
        BufferedInputStream input = new BufferedInputStream(source);
        input.mark(12);
        if (attachment) {
            byte[] prefix = new byte[12];
            int n = 0;
            while (n < prefix.length) {
                int next = input.read();
                if (next < 0) break;
                prefix[n++] = (byte) next;
            }
            input.reset();
            String header = new String(prefix, java.nio.charset.StandardCharsets.ISO_8859_1);
            if (header.startsWith("{\\rtf1")) {
                return new Document("rtf", RtfPreview.read(readRaw(input)));
            }
            String image = header.startsWith("\u00ff\u00d8\u00ff") ? "jpg"
                    : header.startsWith("\u0089PNG\r\n\032\n") ? "png"
                    : header.startsWith("RIFF") && header.endsWith("WEBP") ? "webp" : null;
            if (image != null) return new Document(image, readRaw(input));
        }
        boolean pdfHeader = input.read() == '%' && input.read() == 'P' && input.read() == 'D'
                && input.read() == 'F' && input.read() == '-';
        input.reset();
        boolean zipHeader = input.read() == 'P' && input.read() == 'K'
                && input.read() == 3 && input.read() == 4;
        input.reset();
        boolean compound = input.read() == 0xd0 && input.read() == 0xcf;
        input.reset();
        if (attachment && (zipHeader || pdfHeader || compound)) type = "";
        if (type.isEmpty() && pdfHeader) type = "pdf";
        if (attachment && type.isEmpty() && !zipHeader && !compound) {
            int a = input.read(), b = input.read(), c = input.read(), d = input.read();
            input.reset();
            if ((a == 0xef && b == 0xbb && c == 0xbf)
                    || (a == 0xff && b == 0xfe) || (a == 0xfe && b == 0xff)
                    || (a == 0 && b == 0 && c == 0xfe && d == 0xff)) type = "txt";
            if (type.isEmpty()) {
                // Unknown suffix, e.g. a log or source file. Never execute markup.
                byte[] raw = readRaw(input);
                Reader reader = new InputStreamReader(new ByteArrayInputStream(raw),
                        java.nio.charset.StandardCharsets.UTF_8.newDecoder());
                char[] chars = new char[4096];
                for (int n; (n = reader.read(chars)) != -1;) {
                    for (int i = 0; i < n; i++) {
                        char ch = chars[i];
                        check(!Character.isISOControl(ch) || "\t\r\n\f".indexOf(ch) >= 0,
                                "Unsupported binary file.");
                    }
                }
                return new Document("txt", raw);
            }
        }
        if (legacy(type) || compound || "pdf".equals(type) || Arrays.asList("csv","tsv","txt").contains(type)) {
            check(!zipHeader && pdfHeader == type.equals("pdf"), "File contents do not match the document type.");
            byte[] raw = readRaw(input);
            check(!pdfHeader || raw.length >= 8, "Invalid PDF header.");
            if (compound || legacy(type)) {
                String detected = legacyType(raw);
                check(type.isEmpty() || type.equals(detected), "Legacy file type mismatch.");
                return new Document(detected, raw);
            }
            return new Document(type, raw);
        }
        String main;
        switch (type) {
            case "docx": main = "word/document.xml"; break;
            case "xlsx": main = "xl/workbook.xml"; break;
            case "pptx": main = "ppt/presentation.xml"; break;
            case "odt": case "ods": case "odp": main = "content.xml"; break;
            case "":
                check(zipHeader, "Choose an Office, OpenDocument, PDF or text file.");
                main = null;
                break;
            default: throw new IOException("Unsupported file type.");
        }
        File temp = File.createTempFile("office-", ".zip", cache);
        byte[] buffer = new byte[16384];
        try {
            try (OutputStream out = new FileOutputStream(temp)) {
                int count = 0;
                for (int n; (n = input.read(buffer)) != -1;) {
                    count += n;
                    check(count <= MAX_BYTES, "File exceeds the 24 MiB test limit.");
                    out.write(buffer, 0, n);
                }
            }
            ByteArrayOutputStream data = new ByteArrayOutputStream();
            try (ZipFile zip = new ZipFile(temp);
                 ZipOutputStream out = new ZipOutputStream(data)) {
                check(zip.size() <= 2048, "Too many archive entries.");
                if (zip.getEntry("mimetype") != null && zip.getEntry("content.xml") != null) {
                    check(zip.getEntry("[Content_Types].xml") == null, "Ambiguous document.");
                    return OpenDocumentPreview.read(zip, type);
                }
                check(!"content.xml".equals(main), "Invalid OpenDocument package.");
                if (main == null) {
                    String[] parts = {"word/document.xml", "xl/workbook.xml", "ppt/presentation.xml"};
                    String[] formats = {"docx", "xlsx", "pptx"};
                    for (int i = 0; i < parts.length; i++) {
                        if (zip.getEntry(parts[i]) != null) {
                            check(main == null, "Ambiguous Office file.");
                            main = parts[i];
                            type = formats[i];
                        }
                    }
                    check(main != null, "Not a supported Office file.");
                }
                check(zip.getEntry(main) != null && zip.getEntry("[Content_Types].xml") != null
                    && zip.getEntry("_rels/.rels") != null, "File contents do not match the document type.");
                Set<String> names = new HashSet<>();
                Enumeration<? extends ZipEntry> entries = zip.entries();
                int total = 0;
                while (entries.hasMoreElements()) {
                    ZipEntry entry = entries.nextElement();
                    String name = entry.getName();
                    String key = name.toLowerCase(Locale.ROOT);
                    check(name.length() <= 512 && !name.startsWith("/") && !name.contains("\\")
                        && !name.contains(":") && !Arrays.asList(name.split("/")).contains("..")
                        && names.add(key), "Invalid or duplicate archive path.");
                    check(!key.contains("vbaproject") && !key.contains("/activex/")
                        && !key.contains("/macrosheets/") && !key.startsWith("_xmlsignatures/"),
                        "Active or signed files are not supported.");
                    if (entry.isDirectory()) continue;
                    check(entry.getSize() >= 0 && entry.getSize() <= MAX_PART
                        && entry.getSize() + total <= MAX_TOTAL, "Expanded document exceeds test limits.");
                    ZipEntry copy = new ZipEntry(name);
                    copy.setTime(946684800000L);
                    out.putNextEntry(copy);
                    int part = 0;
                    CRC32 crc = new CRC32();
                    try (InputStream stream = zip.getInputStream(entry)) {
                        for (int n; (n = stream.read(buffer)) != -1;) {
                            part += n;
                            total += n;
                            check(part <= MAX_PART && total <= MAX_TOTAL, "Expanded document exceeds test limits.");
                            crc.update(buffer, 0, n);
                            out.write(buffer, 0, n);
                        }
                    }
                    check(part == entry.getSize() && crc.getValue() == entry.getCrc(), "Damaged file.");
                    out.closeEntry();
                    check(data.size() <= MAX_BYTES, "Working copy exceeds the 24 MiB test limit.");
                }
            }
            check(data.size() <= MAX_BYTES, "Working copy exceeds the 24 MiB test limit.");
            byte[] raw = data.toByteArray();
            if (compound || legacy(type)) {
                String detected = legacyType(raw);
                check(type.isEmpty() || type.equals(detected), "Legacy file type mismatch.");
                return new Document(detected, raw);
            }
            return new Document(type, raw);
        } finally {
            if (!temp.delete()) temp.deleteOnExit();
        }
    }
}
