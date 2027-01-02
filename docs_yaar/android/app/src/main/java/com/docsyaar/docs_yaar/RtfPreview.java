package com.docsyaar.docs_yaar;

import java.io.IOException;
import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.util.ArrayDeque;
import java.util.Arrays;
import java.util.HashSet;
import java.util.HashMap;
import java.util.Set;

/** Bounded text preview only. No object extraction, field evaluation or external links. */
final class RtfPreview {
    private static final Set<String> OMIT = new HashSet<>(Arrays.asList(
            "fonttbl","colortbl","stylesheet","info","pict","object","objdata","filetbl",
            "fldinst","datastore","xmlnstbl","listtable","listoverridetable","generator",
            "shp","nonshppict","annotation","themedata","colorschememapping"));

    private static final class Group {
        boolean skip, hidden;
        boolean fontTable;
        int font = -1;
        int fallback = 1;
        Charset encoding;
        Group(Group parent) {
            if (parent == null) {
                encoding = Charset.forName("windows-1252");
            } else {
                skip = parent.skip;
                hidden = parent.hidden;
                fontTable = parent.fontTable;
                font = parent.font;
                fallback = parent.fallback;
                encoding = parent.encoding;
            }
        }
    }

    private static void require(boolean ok) throws IOException {
        if (!ok) throw new IOException("Invalid or unsupported RTF preview.");
    }

    static byte[] read(byte[] bytes) throws IOException {
        if (bytes.length > 4 * 1024 * 1024) throw new IOException("RTF preview exceeds 4 MiB.");
        String src = new String(bytes, StandardCharsets.ISO_8859_1);
        StringBuilder out = new StringBuilder();
        ArrayDeque<Group> stack = new ArrayDeque<>();
        HashMap<Integer, Charset> fonts = new HashMap<>();
        Charset defaultEncoding = Charset.forName("windows-1252");
        int fallback = 0;
        for (int i = 0; i < src.length();) {
            char ch = src.charAt(i++);
            if (ch == '\r' || ch == '\n') continue;
            if (ch == '{') {
                require(stack.size() < 128);
                stack.push(new Group(stack.peek()));
                fallback = 0;
                continue;
            }
            require(!stack.isEmpty());
            if (ch == '}') {
                stack.pop();
                if (stack.isEmpty()) {
                    require(src.substring(i).trim().isEmpty());
                    break;
                }
                fallback = 0;
                continue;
            }
            Group g = stack.peek();
            if (ch == '\\') {
                require(i < src.length());
                ch = src.charAt(i++);
                if (ch == '*') { g.skip = true; continue; }
                if (ch == '\'') {
                    require(i + 2 <= src.length());
                    int a = Character.digit(src.charAt(i++), 16);
                    int b = Character.digit(src.charAt(i++), 16);
                    require(a >= 0 && b >= 0);
                    ch = (char)(16 * a + b);
                } else if (Character.isLetter(ch)) {
                    int start = i - 1;
                    while (i < src.length() && Character.isLetter(src.charAt(i))) i++;
                    require(i - start <= 32);
                    String word = src.substring(start, i);
                    boolean negative = i < src.length() && src.charAt(i) == '-';
                    if (negative) i++;
                    int digits = i, value = 0;
                    while (i < src.length() && src.charAt(i) >= '0' && src.charAt(i) <= '9') {
                        require(i - digits < 9);
                        value = value * 10 + src.charAt(i++) - '0';
                    }
                    boolean hasValue = i > digits;
                    if (negative) value = -value;
                    if (i < src.length() && src.charAt(i) == ' ') i++;
                    if (word.equals("bin")) {
                        require(hasValue && value >= 0 && value <= src.length() - i);
                        i += value;
                        continue;
                    }
                    if (word.equals("fonttbl") && !g.skip) g.fontTable = true;
                    if (g.fontTable && hasValue) {
                        if (word.equals("f")) g.font = value;
                        if (word.equals("fcharset") && g.font >= 0) {
                            int codePage = 0;
                            switch (value) {
                                case 178: codePage = 1256; break;
                                case 177: codePage = 1255; break;
                                case 204: codePage = 1251; break;
                                case 161: codePage = 1253; break;
                                case 162: codePage = 1254; break;
                                case 238: codePage = 1250; break;
                            }
                            if (codePage != 0) {
                                require(fonts.size() < 4096 && Charset.isSupported("windows-" + codePage));
                                fonts.put(g.font, Charset.forName("windows-" + codePage));
                            }
                        }
                    }
                    if (OMIT.contains(word)) g.skip = true;
                    if (g.skip) continue;
                    switch (word) {
                        case "f": g.encoding = fonts.getOrDefault(value, defaultEncoding); continue;
                        case "v": g.hidden = !hasValue || value != 0; continue;
                        case "ansicpg":
                            require(value >= 1250 && value <= 1258 && Charset.isSupported("windows-" + value));
                            g.encoding = Charset.forName("windows-" + value);
                            defaultEncoding = g.encoding;
                            continue;
                        case "uc": require(hasValue && value >= 0 && value <= 32); g.fallback = value; continue;
                        case "u":
                            require(hasValue && value >= -32768 && value <= 65535);
                            if (!g.hidden) out.append((char)value);
                            fallback = g.fallback;
                            continue;
                        case "par": case "line": case "row": case "page": ch = '\n'; break;
                        case "tab": case "cell": ch = '\t'; break;
                        case "emdash": ch = '—'; break;
                        case "endash": ch = '–'; break;
                        case "bullet": ch = '•'; break;
                        case "lquote": ch = '‘'; break;
                        case "rquote": ch = '’'; break;
                        case "ldblquote": ch = '“'; break;
                        case "rdblquote": ch = '”'; break;
                        default: continue;
                    }
                } else if (ch == '~') ch = ' ';
                else if (ch == '_') ch = '-';
                else if (ch != '\\' && ch != '{' && ch != '}') continue;
            }
            if (g.skip || g.hidden) continue;
            if (fallback > 0) { fallback--; continue; }
            if (ch >= 128 && ch <= 255) ch = new String(new byte[]{(byte)ch}, g.encoding).charAt(0);
            out.append(ch);
        }
        require(stack.isEmpty() && out.length() > 0);
        return out.toString().getBytes(StandardCharsets.UTF_8);
    }
}
