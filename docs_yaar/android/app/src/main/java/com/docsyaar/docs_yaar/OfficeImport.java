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
        Document(String type, byte[] bytes) { this.type = type; this.bytes = bytes; }
    }

    public static byte[] read(InputStream input, String type, File cache) throws IOException {
        return open(input, type, cache).bytes;
    }

    public static Document open(InputStream source, String type, File cache) throws IOException {
        BufferedInputStream input = new BufferedInputStream(source);
        input.mark(8);
        boolean pdfHeader = input.read() == '%' && input.read() == 'P' && input.read() == 'D'
                && input.read() == 'F' && input.read() == '-';
        input.reset();
        boolean zipHeader = input.read() == 'P' && input.read() == 'K'
                && input.read() == 3 && input.read() == 4;
        input.reset();
        if (type.isEmpty() && pdfHeader) type = "pdf";
        if ("pdf".equals(type) || Arrays.asList("csv","tsv","txt").contains(type)) {
            check(!zipHeader && pdfHeader == type.equals("pdf"), "File contents do not match the document type.");
            ByteArrayOutputStream data = new ByteArrayOutputStream();
            byte[] chunk = new byte[16384];
            for (int count; (count = input.read(chunk)) != -1;) {
                check(count <= MAX_BYTES - data.size(), "File exceeds 24 MiB.");
                data.write(chunk, 0, count);
            }
            check(data.size() > 0, "Empty file.");
            check(!pdfHeader || data.size() >= 8, "Invalid PDF header.");
            return new Document(type, data.toByteArray());
        }
        String main;
        switch (type) {
            case "docx": main = "word/document.xml"; break;
            case "xlsx": main = "xl/workbook.xml"; break;
            case "pptx": main = "ppt/presentation.xml"; break;
            case "":
                check(zipHeader, "Choose DOCX, XLSX, PPTX, PDF, CSV, TSV or TXT.");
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
            return new Document(type, data.toByteArray());
        } finally {
            if (!temp.delete()) temp.deleteOnExit();
        }
    }
}
