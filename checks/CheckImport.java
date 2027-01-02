import com.docsyaar.docs_yaar.OfficeImport;
import com.docsyaar.docs_yaar.SafeSave;
import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.zip.*;

public class CheckImport {
    static void verifySave() throws IOException {
        class Document implements SafeSave.Target {
            byte[] data = {1,2,3};
            boolean fail;
            public InputStream read() { return new ByteArrayInputStream(data); }
            public OutputStream replace() {
                return new ByteArrayOutputStream() {
                    public void close() throws IOException {
                        data = toByteArray();
                        if (fail) {
                            fail = false;
                            data = new byte[]{0};
                            throw new IOException("Interrupted");
                        }
                    }
                };
            }
        }
        Document doc = new Document();
        Path backup = Files.createTempDirectory(work, "test-save").resolve("original");
        byte[] original = doc.data;
        byte[] updated = {4,5};
        SafeSave.save(doc, backup.toFile(), SafeSave.digest().digest(original), updated);
        if (!Arrays.equals(doc.data, updated)) throw new AssertionError("Save failed");
        try {
            SafeSave.save(doc, backup.toFile(), SafeSave.digest().digest(original), original);
            throw new AssertionError("Stale save");
        } catch (IOException expected) {
            if (!expected.getMessage().contains("changed")) throw expected;
        }
        doc.fail = true;
        try {
            SafeSave.save(doc, backup.toFile(), SafeSave.digest().digest(updated), new byte[]{6});
            throw new AssertionError("Missing failure");
        } catch (IOException expected) {
            if (!expected.getMessage().contains("restored")) throw expected;
        }
        if (!Arrays.equals(doc.data, updated) || !Arrays.equals(Files.readAllBytes(backup),original))
            throw new AssertionError("Backup or rollback damaged");
        byte[] second = {7,8,9};
        SafeSave.save(doc, backup.toFile(), SafeSave.digest().digest(updated), second);
        if (!Arrays.equals(doc.data, second) || !Arrays.equals(Files.readAllBytes(backup),original))
            throw new AssertionError("Repeated save lost first backup");
        Files.delete(backup);
        Files.delete(backup.getParent());
        System.out.println("Verified repeated saves, first backup, stale revision refusal and rollback");
    }

    static final Path work = Path.of("docs_yaar/build/import-check");
    static byte[] accept(byte[] bytes, String type) throws IOException {
        return OfficeImport.read(new ByteArrayInputStream(bytes), type, work.toFile());
    }
    static void reject(byte[] data, String type) throws IOException {
        try { accept(data, type); }
        catch (IOException expected) { System.out.println("Rejected: " + expected.getMessage()); return; }
        throw new AssertionError("Expected rejection");
    }
    static byte[] sample(String extra, int size) throws IOException {
        ByteArrayOutputStream raw = new ByteArrayOutputStream();
        try (ZipOutputStream zip = new ZipOutputStream(raw)) {
            for (String key : List.of("word/document.xml", "[Content_Types].xml", "_rels/.rels", extra)) {
                zip.putNextEntry(new ZipEntry(key));
                if (key.equals(extra)) zip.write(new byte[size]);
                zip.closeEntry();
            }
        }
        return raw.toByteArray();
    }
    static byte[] odf(String kind, String body) throws IOException {
        String ns = "urn:oasis:names:tc:opendocument:xmlns:";
        String xml = "<office:document-content";
        for (String prefix : List.of("office","table","draw","text"))
            xml += " xmlns:" + prefix + "=\"" + ns + (prefix.equals("draw") ? "drawing" : prefix) + ":1.0\"";
        xml += "><office:body><office:" + kind + ">" + body + "</office:" + kind
            + "></office:body></office:document-content>";
        ByteArrayOutputStream raw = new ByteArrayOutputStream();
        try (ZipOutputStream zip = new ZipOutputStream(raw)) {
            zip.putNextEntry(new ZipEntry("mimetype"));
            zip.write(("application/vnd.oasis.opendocument." + kind).getBytes(java.nio.charset.StandardCharsets.UTF_8));
            zip.closeEntry();
            zip.putNextEntry(new ZipEntry("content.xml"));
            zip.write(xml.getBytes(java.nio.charset.StandardCharsets.UTF_8));
            zip.closeEntry();
        }
        return raw.toByteArray();
    }

    static void verifyOpenDocument() throws IOException {
        String text = "<text:p>نور<text:s text:c='2'/><text:span>👩🏽‍💻</text:span><text:tab/>001</text:p>";
        byte[] doc = odf("text",text);
        byte[] slides = odf("presentation","<draw:page>" + text + "</draw:page>");
        String sheet = "<table:table table:name='A'><table:table-row table:number-rows-repeated='2'>"
            + "<table:table-cell/><table:table-cell office:value='12' table:number-columns-repeated='2'/>"
            + "<table:table-cell table:number-columns-repeated='1000'/></table:table-row></table:table>";
        String row = "\"\"\t\"12\"\t\"12\"\n";
        String expected = "نور  👩🏽‍💻\t001\n";
        if (!new String(accept(doc,"odt"),java.nio.charset.StandardCharsets.UTF_8).equals(expected)
            || !new String(accept(slides,""),java.nio.charset.StandardCharsets.UTF_8).equals("[1]\n" + expected)
            || !new String(accept(odf("spreadsheet",sheet),"ods"),java.nio.charset.StandardCharsets.UTF_8)
                .equals("\"[A]\"\n" + row + row)) throw new AssertionError("ODF previews");
        for (byte[] input : List.of(slides, odf("spreadsheet",sheet), odf("text","<text:h>Title</text:h>" + text))) {
            var preview = OfficeImport.open(new ByteArrayInputStream(input), "", work.toFile());
            if (!preview.headings.equals(List.of(0))) throw new AssertionError("Missing heading " + preview.type);
        }
        String spaced = sheet.replace("<table:table-row ", "<table:table-row table:number-rows-repeated='4'/><table:table-row ");
        var numbered = OfficeImport.open(new ByteArrayInputStream(odf("spreadsheet", spaced)), "ods", work.toFile());
        if (!numbered.rowNumbers.equals(List.of(0,5,6))) throw new AssertionError("Blank row offsets");
        reject(doc,"xlsx");
        reject(doc,"ods");
        reject(odf("text","<text:p>broken"),"odt");
        reject(odf("text","<!DOCTYPE x>"),"odt");
        reject(odf("spreadsheet",sheet.replace("repeated='2'", "repeated='1048576'")),"ods");
        System.out.println("OpenDocument checks passed");
    }

    static void attachment(byte[] input, String hint, String expected) throws IOException {
        var digest = SafeSave.digest();
        var stream = new java.security.DigestInputStream(new ByteArrayInputStream(input), digest);
        var doc = OfficeImport.openAttachment(stream, hint, work.toFile());
        if (!expected.equals(doc.type) || !Arrays.equals(digest.digest(), SafeSave.digest().digest(input)))
            throw new AssertionError("Attachment routing or revision: " + hint + " -> " + expected);
    }

    public static void main(String[] args) throws IOException {
        Files.createDirectories(work);
        verifySave();
        verifyOpenDocument();
        String rtf = "{\\rtf1\\ansi{\\fonttbl secret}{\\*\\meta omit}Hi \\u1606?\\u1608?\\u1585?"
                + "\\par {\\v hidden}{\\pict\\bin3 }{} }{\\field{\\*\\fldinst private}{\\fldrslt Link}} \\'e9}";
        var preview = OfficeImport.openAttachment(new ByteArrayInputStream(rtf.getBytes()), "doc", work.toFile());
        if (!preview.type.equals("rtf") || !new String(preview.bytes, "UTF-8").equals("Hi نور\nLink é"))
            throw new AssertionError("RTF preview");
        String mixed = "{\\rtf1\\ansi\\ansicpg1252{\\fonttbl{\\f0\\fcharset0 A;}{\\f1\\fcharset178 B;}}"
                + "\\f1\\rtlch\\'e4\\'e6\\'d1\\f0\\ltrch\\'e9}";
        var labels = OfficeImport.openAttachment(new ByteArrayInputStream(mixed.getBytes()), "", work.toFile());
        if (!new String(labels.bytes, "UTF-8").equals("نورé")) throw new AssertionError("RTF font encoding");
        for (String bad : List.of("{\\rtf1 unclosed", "{\\rtf1\\bin9999 x}", "{\\rtf1" + "{".repeat(130))) {
            try {
                OfficeImport.openAttachment(new ByteArrayInputStream(bad.getBytes()), "", work.toFile());
                throw new AssertionError("Unsafe RTF");
            } catch (IOException expected) { }
        }
        for (String text : List.of("سلام\nHello", "{\"key\":1}", "<script>ignored()</script>")) {
            attachment(text.getBytes(java.nio.charset.StandardCharsets.UTF_8), "", "txt");
        }
        attachment(new byte[]{-1,-40,-1,-32}, "txt", "jpg");
        attachment(new byte[]{-119,80,78,71,13,10,26,10}, "pdf", "png");
        attachment("RIFF1234WEBP".getBytes(), "", "webp");
        for (byte[] binary : List.of(new byte[]{1,0,3}, new byte[]{-128,65})) {
            try {
                OfficeImport.openAttachment(new ByteArrayInputStream(binary), "", work.toFile());
                throw new AssertionError("Unknown binary treated as text");
            } catch (IOException expected) { }
        }
        attachment(new byte[]{(byte)0xff,(byte)0xfe,65,0}, "", "txt");
        for (String part : List.of("word/vbaProject.bin", "xl/workbook.xml")) {
            try {
                OfficeImport.openAttachment(new ByteArrayInputStream(sample(part,10)), "txt", work.toFile());
                throw new AssertionError("Accepted unsafe or ambiguous attachment");
            } catch (IOException expected) { }
        }
        for (String legacy : List.of("doc", "xls", "ppt")) {
            reject(new byte[1024],legacy);
            Path file = Path.of("results/legacy/probe." + legacy);
            if (!Files.exists(file)) continue;
            byte[] input = Files.readAllBytes(file);
            var detected = OfficeImport.open(new ByteArrayInputStream(input),"",work.toFile());
            attachment(input, "pdf", legacy);
            if (!detected.type.equals(legacy) || !Arrays.equals(input, accept(input,legacy)))
                throw new AssertionError("Legacy detection: " + legacy);
            reject(input,legacy.equals("doc") ? "ppt" : "doc");
            byte[] invalid = input.clone();
            Arrays.fill(invalid,48,52,(byte)0xff);
            reject(invalid,legacy);
            System.out.println("Verified legacy " + legacy);
        }

        Path rich = Path.of("results/rich.docx");
        if (Files.exists(rich)) {
            byte[] xml = OfficeImport.readingPart(accept(Files.readAllBytes(rich), "docx"));
            try (ZipFile zip = new ZipFile(rich.toFile())) {
                if (!Arrays.equals(xml, zip.getInputStream(zip.getEntry("word/document.xml")).readAllBytes()))
                    throw new AssertionError("Word reading copy changed");
            }
            Files.write(work.resolve("rich.xml"), xml);
        }
        for (byte[] bad : List.of(new byte[0], sample("other.xml", 1))) {
            try {
                OfficeImport.readingPart(bad);
                throw new AssertionError("Empty preview accepted");
            } catch (IOException expected) { }
        }

        for (String kind : List.of("csv","tsv","txt")) {
            byte[] input = "نام,Name\r\nنور,Noor".getBytes(java.nio.charset.StandardCharsets.UTF_8);
            if (!Arrays.equals(input,accept(input,kind))) throw new AssertionError(kind);
            reject(new byte[0],kind);
        }
        reject(sample("word/vbaProject.bin",10),"");
        reject(sample("xl/workbook.xml",10),"");
        reject(sample("word/header.xml",10),"csv");
        byte[] pdf = "%PDF-1.7\n%%EOF".getBytes(java.nio.charset.StandardCharsets.US_ASCII);
        attachment(pdf, "docx", "pdf");
        attachment(pdf, "txt", "pdf");
        if (!Arrays.equals(pdf, accept(pdf, "pdf"))) throw new AssertionError("PDF changed");
        if (!OfficeImport.open(new ByteArrayInputStream(pdf),"",work.toFile()).type.equals("pdf"))
            throw new AssertionError("PDF detection");
        if (accept(Arrays.copyOf(pdf, 9*1024*1024), "pdf").length != 9*1024*1024)
            throw new AssertionError("File above previous limit rejected");
        reject("not a PDF".getBytes(), "pdf");
        for (int size : new int[]{65535, 65536, 65537, OfficeImport.MAX_BYTES}) {
            byte[] original = Arrays.copyOf(pdf, size);
            original[size - 1] = 42;
            var shortReads = new ByteArrayInputStream(original) {
                @Override public synchronized int read(byte[] b, int off, int len) {
                    return super.read(b, off, Math.min(len, 997));
                }
            };
            if (!Arrays.equals(original, OfficeImport.read(shortReads, "pdf", work.toFile())))
                throw new AssertionError("Lost bytes on partial reads: " + size);
        }
        System.out.println("Verified partial reads through 24 MiB");
        reject(Arrays.copyOf(pdf, OfficeImport.MAX_BYTES + 1), "pdf");
        for (String type : List.of("docx","xlsx","pptx")) {
            Path file = Path.of("docs_yaar/assets/sample." + type);
            byte[] input = Files.readAllBytes(file);
            attachment(input, "txt", type);
            attachment(input, type.equals("docx") ? "xlsx" : "docx", type);
            byte[] result = accept(input, type);
            var detected = OfficeImport.open(new ByteArrayInputStream(input),"",work.toFile());
            if (!type.equals(detected.type) || !Arrays.equals(result,detected.bytes))
                throw new AssertionError("Detection failed: " + type);
            Files.write(work.resolve("checked." + type), result);
            if (!Arrays.equals(result, accept(input, type))) throw new AssertionError("Unstable copy");
            try (ZipFile source = new ZipFile(file.toFile());
                 ZipInputStream copy = new ZipInputStream(new ByteArrayInputStream(result))) {
                int count = 0;
                for (ZipEntry e; (e = copy.getNextEntry()) != null; count++) {
                    try (InputStream old = source.getInputStream(source.getEntry(e.getName()))) {
                        if (!Arrays.equals(old.readAllBytes(),copy.readAllBytes())) throw new AssertionError(e.getName());
                    }
                }
                if (count != source.size()) throw new AssertionError("Missing entries");
                System.out.println(type + " parts verified: " + count);
            }
        }
        reject(Files.readAllBytes(Path.of("docs_yaar/assets/sample.xlsx")), "docx");
        reject(new byte[30],"xlsx");
        reject(new byte[OfficeImport.MAX_BYTES + 1],"pptx");
        reject(sample("word/vbaProject.bin",10),"docx");
        reject(sample("../bad.xml",10),"docx");
        reject(sample("word/large.xml",12*1024*1024+1),"docx");
        try (var files = Files.list(work)) {
            if (files.anyMatch(p -> p.toString().endsWith(".zip"))) throw new AssertionError("Temp file remained");
        }
    }
}
