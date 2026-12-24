package app.satr;

import android.graphics.*;
import android.graphics.drawable.Drawable;
import java.util.Arrays;

/**
 * The cloth Satr is made of: the curtain at the top of each screen, its embroidered hem, and the strip that
 * covers a word. "Satr" means a curtain. All of it is drawn here in dp, without any pictures.
 */
final class Cloth extends Drawable {
    enum Shape { CURTAIN, VALANCE, SWAG, ROLLED }

    static final int BLUE = 0xFF26365E, COTTON = 0xFFEFEAE0, RED = 0xFFE4707A, GOLD = 0xFFE8B45C;
    private static final int LIGHT = 0xFF3C5089, DARK = 0xFF17223F, FRINGE = 0xFF3A4C80, DEEP = 0xFF0C1226;
    private static final int STOPS = 60;
    private static final float CELL = 2.3f;  // one cross stitch
    /** Tatreez diamonds between two rows of Bedouin sadu points. w = white, m = red, s = gold thread. */
    private static final String[] DIAMONDS = {
        "wwwwwwwwwwww", "............",
        "wwww.m.wwwww", "www.m.m.wwww", "ww.m...m.www", "w.m..s..m.ww", ".m..sws..m.w", "m..swmws..m.",
        ".m..sws..m.w", "w.m..s..m.ww", "ww.m...m.www", "www.m.m.wwww", "wwww.m.wwwww",
        "............", "wwwwwwwwwwww"};
    private static final String[] POINTS = {"wwwwwwww", "........", "...m....", "..mmm...", ".mmmmm..", "........", "wwwwwwww"};
    /** The word ستر in square kufic, on the same grid as the embroidery. */
    static final String[] MARK = mark();

    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Shape shape;
    private final float dp, calm;
    private final Path body = new Path(), fringe = new Path();
    private final Stitches stitches = new Stitches();
    private Shader folds, quiet, dim;

    /** calm: how far down, from 0 to 1, the folds stay faint so that text on them is easy to read. */
    Cloth(Shape shape, float calm, float dp) {
        this.shape = shape;
        this.calm = calm;
        this.dp = dp;
    }

    @Override protected void onBoundsChange(Rect b) {
        float w = b.width() / dp, h = b.height() / dp;
        body.reset(); fringe.reset(); stitches.clear();
        folds = quiet = dim = null;
        if (w <= 0 || h <= 0) return;
        float[][] hem;
        if (shape == Shape.ROLLED) {
            float top = h - 86;
            folds = new LinearGradient(0, top, 0, top + 50, new int[] {0xFF1B284A, LIGHT, BLUE, 0xFF131C35}, new float[] {0, .35f, .6f, 1}, Shader.TileMode.CLAMP);
            stitches.band(new float[][] {{0, top + 50}, {w, top + 50}}, POINTS, CELL, 14);
            return;
        }
        if (shape == Shape.SWAG) {  // tied up at the top left corner, so the folds spread from there
            hem = new float[91][];
            for (int i = 0; i <= 90; i++) {
                float t = i / 90f, u = 1 - t, a = u * u * u, m = 3 * u * u * t, n = 3 * u * t * t, z = t * t * t;
                hem[i] = new float[] {(-6 * a + 70 * m + 230 * n + 417 * z) * w / 411, h - 330 + 128 * a + 262 * m + 312 * n + 316 * z};
            }
        } else {
            boolean small = shape == Shape.VALANCE;
            float wave = small ? 3 : 6, y = h - wave - 9;
            hem = new float[(int) (w / 4) + 2][];
            for (int i = 0; i < hem.length; i++) hem[i] = new float[] {i * 4, y + wave * (float) Math.sin(phase(i * 4 / w) + .5)};
        }
        body.moveTo(0, 0); body.lineTo(w, 0);
        for (int i = hem.length - 1; i >= 0; i--) body.lineTo(hem[i][0], hem[i][1]);
        body.close();
        for (int i = 1; i < hem.length; i++) {
            float dx = hem[i][0] - hem[i - 1][0], dy = hem[i][1] - hem[i - 1][1], l = (float) Math.hypot(dx, dy);
            for (float t : new float[] {.25f, .75f}) {
                fringe.moveTo(hem[i - 1][0] + dx * t, hem[i - 1][1] + dy * t);
                fringe.rLineTo(-dy / l * 7, dx / l * 7);
            }
        }
        stitches.band(hem, shape == Shape.VALANCE ? POINTS : DIAMONDS, shape == Shape.VALANCE ? 2.1f : CELL, shape == Shape.VALANCE ? 6 : 9);

        int[] fold = new int[STOPS + 1], shadow = new int[STOPS + 1];
        float[] at = new float[STOPS + 1];
        for (int i = 0; i <= STOPS; i++) {
            float t = at[i] = i / (float) STOPS;
            double light = shape == Shape.SWAG ? light(2 * Math.PI * (6.5 * t * t + .4)) : light(phase(t));
            fold[i] = shade(shape == Shape.SWAG ? light * (.35 + .65 * t) : light);
            shadow[i] = DEEP & 0xFFFFFF | (int) (Math.max(0, -light) * .42 * 255) << 24;
        }
        if (shape == Shape.SWAG) {
            folds = sweep(fold, at, h);
            dim = sweep(shadow, at, h);
        } else {
            folds = new LinearGradient(0, 0, w, 0, fold, at, Shader.TileMode.CLAMP);
            dim = new LinearGradient(0, 0, w, 0, shadow, at, Shader.TileMode.CLAMP);
            if (calm > 0) quiet = new LinearGradient(0, 0, 0, h, new int[] {BLUE, BLUE, BLUE & 0xFFFFFF}, new float[] {0, calm, .92f}, Shader.TileMode.CLAMP);
        }
    }

    /** The colours spread over 110 degrees around the knot. */
    private static Shader sweep(int[] colours, float[] at, float h) {
        int n = colours.length;
        int[] c = Arrays.copyOf(colours, n + 2);
        float[] p = new float[n + 2];
        for (int i = 0; i < n; i++) p[i] = at[i] * 110 / 360;
        c[n] = colours[n - 1]; p[n] = .6f;
        c[n + 1] = colours[0]; p[n + 1] = .6f;
        SweepGradient s = new SweepGradient(-14, h - 246, c, p);
        Matrix turn = new Matrix();
        turn.setRotate(-30, -14, h - 246);
        s.setLocalMatrix(turn);
        return s;
    }

    private static double phase(double t) { return 2 * Math.PI * (4.3 * t + .22 * Math.sin(6.9 * t + .6)) + .9; }

    private static double light(double p) { return (Math.sin(p) + .35 * Math.sin(2 * p + .8)) / 1.25; }

    private static int shade(double light) {
        int to = light > 0 ? LIGHT : DARK, out = 0xFF;
        double t = light > 0 ? light * .85 : -light * .8;
        for (int s = 16; s >= 0; s -= 8) out = out << 8 | (int) Math.round((BLUE >> s & 255) * (1 - t) + (to >> s & 255) * t);
        return out;
    }

    @Override public void draw(Canvas c) {
        int save = c.save();
        c.translate(getBounds().left, getBounds().top);
        c.scale(dp, dp);
        float w = getBounds().width() / dp, h = getBounds().height() / dp;
        if (shape == Shape.ROLLED) {
            float top = h - 86;
            c.drawRect(0, 0, w, top + 2, fill(BLUE));
            c.drawRect(0, top, w, top + 50, fill(folds));
            stitches.draw(c, paint, CELL);
            for (float x : new float[] {w * .19f, w * .78f}) {
                c.drawLine(x, top - 2, x, top + 50, stroke(COTTON, 2.4f));
                c.drawLine(x + 5, top - 2, x + 5, top + 50, paint);
                Path thread = new Path();
                thread.moveTo(x + 2, top + 48); thread.rCubicTo(-5, 12, -8, 20, -6, 34);
                thread.moveTo(x + 3, top + 48); thread.rCubicTo(6, 10, 7, 16, 5, 27);
                c.drawPath(thread, stroke(RED, 2));
            }
        } else if (folds != null) {
            c.drawPath(fringe, stroke(FRINGE, 1.1f));
            c.drawPath(body, fill(folds));
            if (quiet != null) c.drawPath(body, fill(quiet));
            int clip = c.save();
            c.clipPath(body);
            stitches.draw(c, paint, shape == Shape.VALANCE ? 2.1f : CELL);
            c.restoreToCount(clip);
            c.drawPath(body, fill(dim));
        }
        c.restoreToCount(save);
    }

    private Paint fill(Shader s) { paint.setStyle(Paint.Style.FILL); paint.setColor(0xFF000000); paint.setShader(s); return paint; }

    private Paint fill(int colour) { fill(null); paint.setColor(colour); return paint; }

    private Paint stroke(int colour, float width) { fill(colour).setStyle(Paint.Style.STROKE); paint.setStrokeWidth(width); return paint; }

    @Override public void setAlpha(int alpha) {}

    @Override public void setColorFilter(ColorFilter filter) {}

    @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }

    /** Covers r completely with a strip of cloth. Its fringe sticks out a little on both sides. */
    static void strip(Canvas c, Rect r, float dp, Paint paint) {
        float s = Math.max(.5f, Math.min(1.3f, r.height() / dp / 28)) * dp, f = 3 * s;
        paint.setStrokeCap(Paint.Cap.BUTT);
        int rows = Math.min(400, Math.max(1, (int) ((r.height() - 2 * s) / (2.6f * s)) + 1));
        float[] threads = new float[rows * 8];
        for (int i = 0; i < rows; i++) {
            float y = r.top + 1.5f * s + i * 2.6f * s;
            System.arraycopy(new float[] {r.left - f, y, r.left, y, r.right, y, r.right + f, y}, 0, threads, i * 8, 8);
        }
        paint.setStrokeWidth(1.1f * s);
        paint.setColor(0xFFC4505C);
        c.drawLines(threads, paint);
        paint.setColor(0xFF2C3E6E);
        c.drawRect(r, paint);
        paint.setStrokeWidth(1.2f * s);
        paint.setColor(COTTON);
        if (r.height() > 12 * s) c.drawLines(new float[] {r.left, r.top + 2.4f * s, r.right, r.top + 2.4f * s, r.left, r.bottom - 2.4f * s, r.right, r.bottom - 2.4f * s}, paint);
        paint.setStrokeWidth(2.4f * s);
        paint.setColor(0xFFD9606B);
        if (r.width() > 14 * s) c.drawLines(new float[] {r.left + 2.6f * s, r.top, r.left + 2.6f * s, r.bottom, r.right - 2.6f * s, r.top, r.right - 2.6f * s, r.bottom}, paint);
    }

    /** A picture made of cross stitches. In the rows "." is empty; w, m and s are the thread colours, "a" is the given one. */
    static Drawable embroider(String[] rows, float cell, int colour, float dp) {
        Stitches all = new Stitches();
        for (int y = 0; y < rows.length; y++)
            for (int x = 0; x < rows[y].length(); x++) all.add((x + .5f) * cell, (y + .5f) * cell, 1, 0, cell, rows[y].charAt(x));
        all.colours[3] = colour;
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        return new Drawable() {
            @Override public void draw(Canvas c) {
                int save = c.save();
                c.translate(getBounds().left, getBounds().top);
                c.scale(dp, dp);
                all.draw(c, paint, cell);
                c.restoreToCount(save);
            }
            @Override public int getIntrinsicWidth() { return Math.round(rows[0].length() * cell * dp); }
            @Override public int getIntrinsicHeight() { return Math.round(rows.length * cell * dp); }
            @Override public void setAlpha(int alpha) {}
            @Override public void setColorFilter(ColorFilter filter) {}
            @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
        };
    }

    /** A diamond of 2n+1 stitches. inner: from which distance to the edge it is filled; more than n leaves it empty. */
    static String[] diamond(int n, int inner) {
        String[] rows = new String[2 * n + 1];
        for (int y = -n; y <= n; y++) {
            StringBuilder row = new StringBuilder();
            for (int x = -n; x <= n; x++) {
                int edge = n - Math.abs(x) - Math.abs(y);
                row.append(edge == 0 || edge >= inner ? 'a' : '.');
            }
            rows[y + n] = row.toString();
        }
        return rows;
    }

    /** Woven down to where the setup is, bare threads below. */
    static final class Ribbon extends Drawable {
        private static final int[] COMB = {0, 1, 0, 2, 1, 0, 1, 2, 0, 1, 0, 2, 1, 0, 1};
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Stitches stitches = new Stitches();
        private final float dp;
        private final int warp;
        float woven;  // px

        Ribbon(float dp, int warp) { this.dp = dp; this.warp = warp; }

        @Override public void draw(Canvas c) {
            float cell = getBounds().width() / dp / 17, end = woven / dp, bottom = getBounds().height() / dp;
            stitches.clear();
            for (int i = 0; i * cell < end; i++)
                for (int j = 0; j < DIAMONDS.length; j++)
                    if (i * cell + COMB[j] * cell * 1.6f < end) stitches.add((j + 1.5f) * cell, (i + .5f) * cell, 0, 1, cell, DIAMONDS[j].charAt(i % 12));
            int save = c.save();
            c.translate(getBounds().left, getBounds().top);
            c.scale(dp, dp);
            paint.setStrokeWidth(1);
            paint.setColor(warp);
            for (int j = 0; j < DIAMONDS.length; j++) c.drawLine((j + 1.5f) * cell, Math.max(0, end - 8), (j + 1.5f) * cell, bottom - j % 3 * 2, paint);
            paint.setColor(BLUE);
            c.drawRect(0, 0, 17 * cell, end, paint);
            stitches.draw(c, paint, cell);
            c.restoreToCount(save);
        }

        @Override public void setAlpha(int alpha) {}
        @Override public void setColorFilter(ColorFilter filter) {}
        @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
    }

    private static final class Stitches {
        private static final String THREADS = "wmsa";
        final int[] colours = {COTTON, RED, GOLD, 0};
        private final float[][] lines = new float[4][256];
        private final int[] used = new int[4];

        void clear() { Arrays.fill(used, 0); }

        /** One cross with its centre at x, y, turned so that its row runs along ux, uy. */
        void add(float x, float y, float ux, float uy, float cell, char thread) {
            int k = THREADS.indexOf(thread);
            if (k < 0) return;
            if (used[k] + 8 > lines[k].length) lines[k] = Arrays.copyOf(lines[k], lines[k].length * 2);
            float r = cell * .38f, ax = (ux - uy) * r, ay = (ux + uy) * r;
            float[] cross = {x - ax, y - ay, x + ax, y + ay, x + ay, y - ax, x - ay, y + ax};
            System.arraycopy(cross, 0, lines[k], used[k], 8);
            used[k] += 8;
        }

        /** A band that follows a line, so the hem bends with the cloth. */
        void band(float[][] line, String[] rows, float cell, float inset) {
            float[] length = new float[line.length];
            for (int i = 1; i < line.length; i++) length[i] = length[i - 1] + (float) Math.hypot(line[i][0] - line[i - 1][0], line[i][1] - line[i - 1][1]);
            int n = rows[0].length(), columns = (int) Math.ceil(length[line.length - 1] / cell), shift = Math.floorMod(n - columns, 2 * n) / 2;
            for (int i = 0, k = 1; i < columns; i++) {
                float s = (i + .5f) * cell;
                while (k < line.length - 1 && length[k] < s) k++;
                float[] a = line[k - 1], b = line[k];
                float l = length[k] - length[k - 1], t = (s - length[k - 1]) / l, ux = (b[0] - a[0]) / l, uy = (b[1] - a[1]) / l;
                for (int j = 0; j < rows.length; j++) {
                    float up = inset + (rows.length - j - .5f) * cell;
                    add(a[0] + (b[0] - a[0]) * t + uy * up, a[1] + (b[1] - a[1]) * t - ux * up, ux, uy, cell, rows[j].charAt((i + shift) % n));
                }
            }
        }

        void draw(Canvas c, Paint paint, float cell) {
            paint.setShader(null);
            paint.setStrokeWidth(cell * .36f);
            for (int k = 0; k < 4; k++) {
                paint.setColor(colours[k]);
                c.drawLines(lines[k], 0, used[k], paint);
            }
        }
    }

    private static String[] mark() {
        char[][] g = new char[26][33];
        for (char[] row : g) Arrays.fill(row, '.');
        box(g, 5, 17, 28, 3);  // the strip all letters stand on
        for (int[] tooth : new int[][] {{30, 6}, {25, 8}, {20, 8}, {12, 8}}) {
            box(g, tooth[0], tooth[1] + 2, 3, 18 - tooth[1]);
            box(g, tooth[0] + 1, tooth[1] + 1, 2, 1);
            box(g, tooth[0] + 2, tooth[1], 1, 1);
        }
        box(g, 5, 17, 3, 5); box(g, 4, 21, 3, 2); box(g, 1, 22, 5, 2); box(g, 0, 23, 4, 2);  // ر falls like the end of the strip
        g[17][5] = '.';
        for (int x : new int[] {10, 16})
            for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) if (Math.abs(i) + Math.abs(j) <= 2) g[3 + j][x + i] = 'm';
        String[] rows = new String[24];
        for (int i = 0; i < 24; i++) rows[i] = new String(g[i + 1]);
        return rows;
    }

    private static void box(char[][] g, int x, int y, int w, int h) {
        for (int j = y; j < y + h; j++) Arrays.fill(g[j], x, x + w, 'w');
    }
}
