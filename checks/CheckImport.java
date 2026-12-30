import com.docsyaar.docs_yaar.OfficeImport;
import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.zip.*;

public class CheckImport {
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
        byte[] pdf = "%PDF-1.7\n%%EOF".getBytes(java.nio.charset.StandardCharsets.US_ASCII);
        if (!Arrays.equals(pdf, accept(pdf, "pdf"))) throw new AssertionError("PDF changed");
        reject("not a PDF".getBytes(), "pdf");
        reject(Arrays.copyOf(pdf, 8388609), "pdf");
        for (String type : List.of("docx","xlsx","pptx")) {
            Path file = Path.of("docs_yaar/assets/sample." + type);
            byte[] input = Files.readAllBytes(file);
            byte[] result = accept(input, type);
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
        reject(new byte[8388609],"pptx");
        reject(sample("word/vbaProject.bin",10),"docx");
        reject(sample("../bad.xml",10),"docx");
        reject(sample("word/large.xml",12*1024*1024+1),"docx");
        try (var files = Files.list(work)) {
            if (files.anyMatch(p -> p.toString().endsWith(".zip"))) throw new AssertionError("Temp file remained");
        }
    }
}
