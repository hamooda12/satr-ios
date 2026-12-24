package app.satr;

import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.fonts.Font;
import android.graphics.fonts.FontFamily;
import android.graphics.text.PositionedGlyphs;
import android.graphics.text.TextRunShaper;
import android.util.LruCache;
import java.util.regex.Pattern;
import java.util.stream.IntStream;

/**
 * Finds swear words by shaping text with Satr.ttf and looking for its bar glyphs, so the font and
 * the app share one set of rules: words.txt, words-ar.txt and build.py.
 */
final class Matcher {
    /** Three or more single characters with spaces between them ("f u c k"), or one plain word. */
    private static final Pattern WORDS = Pattern.compile(
            "(?<![^\\s\u00a0])[^\\s\u00a0](?:[ \u00a0][^\\s\u00a0]){2,}(?![^\\s\u00a0])|[^\\s\u00a0]+");
    private static final Pattern INVISIBLE = Pattern.compile("[\\p{Cf}\\s\u00a0]+");
    private static final int BARS = 6;  // cs.start, cs.mid, cs.end, ar.start, ar.mid, ar.end

    private final Paint paint = new Paint();
    private final LruCache<String, Boolean> known = new LruCache<>(8000);
    private final Font satr;
    private final int firstBar;

    Matcher(Font font) {
        satr = font;
        paint.setTypeface(new Typeface.CustomFallbackBuilder(new FontFamily.Builder(font).build()).build());
        PositionedGlyphs probe = shape("fuck", false);
        firstBar = probe.getGlyphId(0);  // build.py adds the six bar glyphs in a row, cs.start first
        if (probe.getGlyphId(3) != firstBar + 2 || hidden("hello")) throw new IllegalStateException("not the Satr font");
    }

    /** Start and end of every word to cover, one after the other. */
    int[] find(CharSequence text) {
        IntStream.Builder found = IntStream.builder();
        for (java.util.regex.Matcher m = WORDS.matcher(text); m.find(); ) {
            String word = INVISIBLE.matcher(m.group()).replaceAll("");
            Boolean bad = known.get(word);
            if (bad == null) known.put(word, bad = hidden(word));
            if (bad) found.add(m.start()).add(m.end());
        }
        return found.build().toArray();
    }

    private boolean hidden(String word) {
        boolean ltr = false, rtl = false;
        for (int i = 0; i < word.length(); i++) {
            byte d = Character.getDirectionality(word.charAt(i));
            ltr |= d == Character.DIRECTIONALITY_LEFT_TO_RIGHT;
            rtl |= d == Character.DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC;
        }
        return ltr && hasBar(shape(word, false)) || rtl && hasBar(shape(word, true));
    }

    private PositionedGlyphs shape(String word, boolean rtl) {
        return TextRunShaper.shapeTextRun(word, 0, word.length(), 0, word.length(), 0, 0, rtl, paint);
    }

    private boolean hasBar(PositionedGlyphs glyphs) {
        for (int i = 0; i < glyphs.glyphCount(); i++) {
            int bar = glyphs.getGlyphId(i) - firstBar;
            if (bar >= 0 && bar < BARS && glyphs.getFont(i).equals(satr)) return true;  // emoji use another font
        }
        return false;
    }
}
