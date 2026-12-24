package app.satr;

import android.accessibilityservice.AccessibilityService;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Region;
import android.graphics.fonts.Font;
import android.os.Bundle;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.Parcelable;
import android.os.SystemClock;
import android.text.TextUtils;
import android.view.View;
import android.view.WindowManager;
import android.view.WindowManager.LayoutParams;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityWindowInfo;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/** Reads the text on screen and draws a bar over every word the matcher finds. */
public final class SatrService extends AccessibilityService {
    static volatile boolean on;
    /** App package: most bars at once, how many of those cover a whole text box, slowest scan in ms. Never any text. */
    static final Map<String, int[]> stats = new ConcurrentHashMap<>();

    private static final String WHERE = AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_KEY;
    private static final int FOLLOW_MS = 400;  // Android reports scrolling only every 100 ms, so keep moving bars in between
    private static final int FRAME_MS = 16;

    /** A piece of text with a swear word, and the part of the screen hidden behind windows in front of it. */
    private record Hit(AccessibilityNodeInfo node, Region behind) {}

    private final List<Hit> hits = new ArrayList<>();  // worker thread only
    private final Runnable scan = this::scan, follow = this::follow;
    HandlerThread thread;
    private Handler worker;
    private Matcher matcher;
    Bars bars;
    private volatile long movingUntil, nextScan;

    @Override protected void onServiceConnected() {
        if (worker != null) return;
        try {
            matcher = new Matcher(new Font.Builder(getAssets(), "Satr.ttf").build());
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
        bars = new Bars(this);
        LayoutParams p = new LayoutParams(LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                LayoutParams.FLAG_NOT_TOUCHABLE | LayoutParams.FLAG_NOT_FOCUSABLE
                        | LayoutParams.FLAG_LAYOUT_IN_SCREEN | LayoutParams.FLAG_LAYOUT_NO_LIMITS, PixelFormat.TRANSLUCENT);
        p.layoutInDisplayCutoutMode = LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
        p.setFitInsetsTypes(0);
        getSystemService(WindowManager.class).addView(bars, p);
        thread = new HandlerThread("satr");
        thread.start();
        worker = new Handler(thread.getLooper());
        stats.clear();
        on = true;
        worker.post(scan);
    }

    @Override public void onAccessibilityEvent(AccessibilityEvent event) {
        if (worker == null) return;
        long now = SystemClock.uptimeMillis();
        if (event.getEventType() == AccessibilityEvent.TYPE_VIEW_SCROLLED) {
            movingUntil = now + FOLLOW_MS;
            if (!worker.hasCallbacks(follow)) worker.post(follow);
        }
        if (!worker.hasCallbacks(scan)) worker.postAtTime(scan, Math.max(now, nextScan));
    }

    @Override public void onInterrupt() {}

    @Override public void onDestroy() {
        on = false;
        if (worker != null) {
            thread.quitSafely();
            getSystemService(WindowManager.class).removeView(bars);
        }
        super.onDestroy();
    }

    private void scan() {
        long start = SystemClock.uptimeMillis();
        hits.clear();
        Region behind = new Region();
        String app = null;
        for (AccessibilityWindowInfo window : getWindows()) {  // front to back
            if (window.getType() == AccessibilityWindowInfo.TYPE_ACCESSIBILITY_OVERLAY) continue;
            AccessibilityNodeInfo root = window.getRoot(AccessibilityNodeInfo.FLAG_PREFETCH_DESCENDANTS_HYBRID);
            if (root != null) {
                if (window.isActive()) app = String.valueOf(root.getPackageName());
                collect(root, new Region(behind));
            }
            Region region = new Region();
            window.getRegionInScreen(region);
            behind.op(region, Region.Op.UNION);
        }
        int[] drawn = draw();
        int took = (int) (SystemClock.uptimeMillis() - start);
        nextScan = start + 2L * took;  // busy apps send events nonstop: rest as long as the scan took
        if (app != null) stats.merge(app, new int[] {drawn[0], drawn[1], took}, (a, b) ->
                new int[] {Math.max(a[0], b[0]), Math.max(a[1], b[1]), Math.max(a[2], b[2])});
    }

    /** While something scrolls, only re-measure the known words. New ones arrive with the next scan. */
    private void follow() {
        if (!hits.isEmpty()) draw();
        if (SystemClock.uptimeMillis() < movingUntil) worker.postDelayed(follow, FRAME_MS);
    }

    private void collect(AccessibilityNodeInfo node, Region behind) {
        if (!node.isVisibleToUser()) return;
        if (matcher.find(text(node)).length > 0) hits.add(new Hit(node, behind));
        for (int i = 0; i < node.getChildCount(); i++) {
            AccessibilityNodeInfo child = node.getChild(i);
            if (child != null) collect(child, behind);
        }
    }

    private int[] draw() {
        List<Rect> all = new ArrayList<>();
        int whole = 0;
        for (Hit hit : hits) {
            List<Rect> found = new ArrayList<>();
            if (cover(hit.node, found)) whole++;
            for (Rect r : found) if (new Region(r).op(hit.behind, Region.Op.DIFFERENCE)) all.add(r);
        }
        getMainExecutor().execute(() -> bars.show(all));
        return new int[] {all.size(), whole};
    }

    /** Adds the bars for one node. Returns true if the app gave no letter positions, so the whole box is covered. */
    private boolean cover(AccessibilityNodeInfo node, List<Rect> out) {
        for (int attempt = 0; attempt < 2; attempt++) {  // lists reuse their rows, so the text may change under us
            CharSequence text = text(node);
            int[] words = matcher.find(text);
            if (words.length == 0) return false;
            int from = words[0], to = words[words.length - 1];
            boolean exact = !TextUtils.isEmpty(node.getText()) && node.getAvailableExtraData().contains(WHERE);
            Bundle args = new Bundle();
            args.putInt(AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_START_INDEX, from);
            args.putInt(AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_LENGTH, to - from);
            if (!(exact ? node.refreshWithExtraData(WHERE, args) : node.refresh()) || !node.isVisibleToUser()) return false;
            if (!TextUtils.equals(text, text(node))) continue;

            Rect box = new Rect();
            node.getBoundsInScreen(box);
            @SuppressWarnings("deprecation")  // the newer, typed method is unreliable on Android 13
            Parcelable[] letters = exact ? node.getExtras().getParcelableArray(WHERE) : null;
            if (letters != null) {
                for (int i = 0; i < words.length; i += 2) addWord(letters, words[i] - from, words[i + 1] - from, box, out);
                return false;
            }
            // A description is often on a picture or video. Do not black out most of the screen for one.
            if (TextUtils.isEmpty(node.getText()) && box.height() > getResources().getDisplayMetrics().heightPixels / 4) return false;
            out.add(box);
            return true;
        }
        return false;
    }

    /** One bar per line the word is on. Letters scrolled out of view have no position. */
    static void addWord(Parcelable[] letters, int from, int to, Rect box, List<Rect> out) {
        RectF line = null;
        for (int i = from; i <= to; i++) {
            RectF r = i < to && i < letters.length ? (RectF) letters[i] : null;
            if (r != null && r.isEmpty()) continue;  // harakat and joiners have no width of their own
            if (line != null && (i == to || r != null && (r.centerY() < line.top || r.centerY() > line.bottom))) {
                Rect bar = new Rect();
                line.roundOut(bar);
                if (bar.intersect(box)) out.add(bar);
                line = null;
            }
            if (r != null) {
                if (line == null) line = new RectF(r); else line.union(r);
            }
        }
    }

    private static CharSequence text(AccessibilityNodeInfo node) {
        CharSequence text = node.isPassword() ? "" : node.getText();
        if (text == null && node.getChildCount() == 0) text = node.getContentDescription();  // some apps draw text as pictures
        return text == null ? "" : text;
    }

    static final class Bars extends View {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final int[] at = new int[2];
        List<Rect> rects = List.of();

        Bars(Context context) {
            super(context);
            setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        }

        void show(List<Rect> next) {
            if (next.equals(rects)) return;
            rects = next;
            invalidate();
        }

        @Override protected void onDraw(Canvas canvas) {
            getLocationOnScreen(at);
            canvas.translate(-at[0], -at[1]);
            for (Rect r : rects) {
                float round = Math.min(r.height() / 5f, 16);
                canvas.drawRoundRect(r.left, r.top, r.right, r.bottom, round, round, paint);
            }
        }
    }
}
