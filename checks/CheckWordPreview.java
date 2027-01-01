package com.docsyaar.docs_yaar;

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.zip.*;

public class CheckWordPreview {
    public static void main(String[] args) throws Exception {
        Path root = Path.of("results/step2");
        byte[] input = OfficeImport.read(Files.newInputStream(root.resolve("picture.docx")), "docx", root.toFile());
        byte[] before = input.clone();
        byte[] view = OfficeImport.wordPreview(input);
        if (!Arrays.equals(input, before) || view == input || OfficeImport.wordPreview(view) != view)
            throw new AssertionError("Preview isolation");
        try (ZipInputStream a = new ZipInputStream(new ByteArrayInputStream(input));
             ZipInputStream b = new ZipInputStream(new ByteArrayInputStream(view))) {
            for (ZipEntry e; (e = a.getNextEntry()) != null;) {
                if (!e.getName().equals(b.getNextEntry().getName())) throw new AssertionError("Part order");
                byte[] raw = a.readAllBytes(), displayed = b.readAllBytes();
                if (e.getName().equals("word/theme/theme1.xml")) {
                    if (!new String(displayed, "UTF-8").contains("typeface=\"Carlito\"")) throw new AssertionError("Theme");
                } else if (!Arrays.equals(raw, displayed)) throw new AssertionError("Changed part");
            }
            if (b.getNextEntry() != null) throw new AssertionError("Unexpected part");
        }
        Files.write(root.resolve("picture-preview.docx"), view);
        System.out.println("Word preview isolated. All non-theme parts identical.");
    }
}
