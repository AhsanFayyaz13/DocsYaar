package com.docsyaar.docs_yaar;

import java.io.*;
import java.security.*;
import java.util.Arrays;

/** Preserve the provider's raw bytes, not the normalized Office working copy. */
public final class SafeSave {
    public interface Target {
        InputStream read() throws IOException;
        OutputStream replace() throws IOException;
    }

    public static MessageDigest digest() {
        try { return MessageDigest.getInstance("SHA-256"); }
        catch (NoSuchAlgorithmException e) { throw new AssertionError(e); }
    }

    private static byte[] hash(Target target, File copy) throws IOException {
        MessageDigest digest = digest();
        try (InputStream in = target.read();
             FileOutputStream out = copy == null ? null : new FileOutputStream(copy)) {
            byte[] buf = new byte[32768];
            long total = 0;
            for (int n; (n = in.read(buf)) != -1;) {
                total += n;
                if (total > OfficeImport.MAX_BYTES) throw new IOException("File exceeds 24 MiB.");
                digest.update(buf, 0, n);
                if (out != null) out.write(buf, 0, n);
            }
            if (out != null) out.getFD().sync();
        }
        return digest.digest();
    }

    public static void save(Target target, File backup, byte[] expected, byte[] bytes) throws IOException {
        if (bytes.length == 0 || bytes.length > OfficeImport.MAX_BYTES) throw new IOException("Invalid output size.");
        File previous = File.createTempFile("revision-", ".tmp", backup.getParentFile());
        try {
            if (!Arrays.equals(expected, hash(target, previous)))
                throw new IOException("Original changed. Reopen it or save a copy.");
            if (!backup.exists()) {
                if (!previous.renameTo(backup)) throw new IOException("Could not create backup.");
                previous = backup;
            }
            if (!Arrays.equals(expected, hash(target, null)))
                throw new IOException("Original changed before saving.");
            boolean started = false;
            try {
                try (OutputStream out = target.replace()) {
                    started = true;
                    out.write(bytes);
                }
                if (!Arrays.equals(digest().digest(bytes), hash(target, null)))
                    throw new IOException("Save verification failed.");
            } catch (Exception failure) {
                if (!started) throw new IOException("Write permission unavailable. Save a copy.", failure);
                try {
                    try (InputStream in = new FileInputStream(previous); OutputStream out = target.replace()) {
                        byte[] buf = new byte[32768];
                        for (int n; (n = in.read(buf)) != -1;) out.write(buf, 0, n);
                    }
                    if (!Arrays.equals(expected, hash(target, null))) throw new IOException("Rollback mismatch.");
                } catch (Exception rollback) {
                    File recovery = previous;
                    previous = backup;
                    throw new IOException("Restore failed. Recovery file retained: " + recovery.getName(), rollback);
                }
                throw new IOException("Save failed. Previous file restored.", failure);
            }
        } finally {
            if (!previous.equals(backup)) previous.delete();
        }
    }
}
