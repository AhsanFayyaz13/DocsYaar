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
    public static void main(String[] args) throws IOException {
        Files.createDirectories(work);
        verifySave();
        for (String kind : List.of("csv","tsv","txt")) {
            byte[] input = "نام,Name\r\nنور,Noor".getBytes(java.nio.charset.StandardCharsets.UTF_8);
            if (!Arrays.equals(input,accept(input,kind))) throw new AssertionError(kind);
            reject(new byte[0],kind);
        }
        reject(sample("word/vbaProject.bin",10),"");
        reject(sample("xl/workbook.xml",10),"");
        reject(sample("word/header.xml",10),"csv");
        byte[] pdf = "%PDF-1.7\n%%EOF".getBytes(java.nio.charset.StandardCharsets.US_ASCII);
        if (!Arrays.equals(pdf, accept(pdf, "pdf"))) throw new AssertionError("PDF changed");
        if (!OfficeImport.open(new ByteArrayInputStream(pdf),"",work.toFile()).type.equals("pdf"))
            throw new AssertionError("PDF detection");
        if (accept(Arrays.copyOf(pdf, 9*1024*1024), "pdf").length != 9*1024*1024)
            throw new AssertionError("File above previous limit rejected");
        reject("not a PDF".getBytes(), "pdf");
        reject(Arrays.copyOf(pdf, OfficeImport.MAX_BYTES + 1), "pdf");
        for (String type : List.of("docx","xlsx","pptx")) {
            Path file = Path.of("docs_yaar/assets/sample." + type);
            byte[] input = Files.readAllBytes(file);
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
