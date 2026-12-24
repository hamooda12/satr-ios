package app.satr;

import static org.junit.Assert.*;
import static org.robolectric.Shadows.shadowOf;

import android.app.Activity;
import android.content.Context;
import android.graphics.*;
import android.graphics.fonts.Font;
import android.os.Bundle;
import android.os.Parcel;
import android.view.*;
import android.view.accessibility.*;
import android.widget.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.*;
import org.robolectric.android.controller.ServiceController;
import org.robolectric.annotation.*;
import org.robolectric.shadow.api.Shadow;
import org.robolectric.shadows.*;

/** Runs the app on Android 16's own text and view code. Only the link between apps is simulated. */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 36, qualifiers = "w411dp-h891dp-xxhdpi", shadows = {SatrTest.Node.class, SatrTest.Window.class})
@GraphicsMode(GraphicsMode.Mode.NATIVE)
public class SatrTest {
    static final Map<AccessibilityNodeInfo, View> VIEWS = Collections.synchronizedMap(new IdentityHashMap<>());

    static AccessibilityNodeInfo node(View v) {
        AccessibilityNodeInfo n = v.createAccessibilityNodeInfo();
        VIEWS.put(n, v);
        return n;
    }

    /** Answers like another app would: from its real views. */
    @Implements(AccessibilityNodeInfo.class)
    public static class Node extends ShadowAccessibilityNodeInfo {
        @RealObject AccessibilityNodeInfo real;
        @Implementation protected int getChildCount() { return VIEWS.get(real) instanceof ViewGroup g ? g.getChildCount() : 0; }
        @Implementation protected AccessibilityNodeInfo getChild(int i) { return node(((ViewGroup) VIEWS.get(real)).getChildAt(i)); }
        @Implementation protected boolean refresh() { VIEWS.get(real).onInitializeAccessibilityNodeInfo(real); return true; }
        @Implementation protected boolean refreshWithExtraData(String key, Bundle args) {
            refresh();
            VIEWS.get(real).addExtraDataToAccessibilityNodeInfo(real, key, args);
            Parcel p = Parcel.obtain();  // between real apps the answer travels as bytes, which changes its Java type
            p.writeBundle(real.getExtras());
            p.setDataPosition(0);
            Bundle copy = p.readBundle(getClass().getClassLoader());
            real.getExtras().clear();
            real.getExtras().putAll(copy);
            return true;
        }
    }

    @Implements(AccessibilityWindowInfo.class)
    public static class Window extends ShadowAccessibilityWindowInfo {
        View root; Region region = new Region();
        @Implementation protected AccessibilityNodeInfo getRoot(int flags) { return node(root); }
        @Implementation protected void getRegionInScreen(Region out) { out.set(region); }
    }

    static AccessibilityWindowInfo window(View root, Rect region) {
        AccessibilityWindowInfo w = new AccessibilityWindowInfo();
        Window s = Shadow.extract(w);
        s.setType(AccessibilityWindowInfo.TYPE_APPLICATION);
        s.setActive(true);
        s.root = root;
        s.region = new Region(region);
        return w;
    }

    /** Text drawn by hand, as Instagram and others do: Android knows the text but not where its letters are. */
    static class Painted extends View {
        final String text;
        Painted(Context c, String text) { super(c); this.text = text; }
        @Override public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo i) { super.onInitializeAccessibilityNodeInfo(i); i.setText(text); }
        @Override protected void onDraw(Canvas c) { Paint p = new Paint(); p.setTextSize(48); c.drawText(text, 0, 60, p); }
    }

    static String section(String source, String name) {
        int at = source.indexOf(name + " = \"\"\"") + name.length() + 6;
        return source.substring(at, source.indexOf("\"\"\"", at));
    }

    @Test public void words() throws Exception {
        Matcher m = new Matcher(new Font.Builder(RuntimeEnvironment.getApplication().getAssets(), "Satr.ttf").build());
        String cases = Files.readString(Paths.get("tools/test.py"));  // the same lists the font is tested with
        List<String> wrong = new ArrayList<>();
        String[] hide = section(cases, "HIDE").trim().split("\\s+"), show = section(cases, "SHOW").trim().split("\\s+");
        assertTrue(hide.length > 80 && show.length > 120);
        for (String w : hide) if (!Arrays.equals(m.find(w), new int[] {0, w.length()})) wrong.add(w);
        for (String w : show) if (m.find(w).length > 0) wrong.add(w);
        for (String w : new String[] {"f u c k", "S H I T", "ك س م ك", "ا ح ا", "ش ر م و ط", "\u200eكس\u200f", "ك\u200bس", "fu\u200dck"})
            if (!Arrays.equals(m.find(w), new int[] {0, w.length()})) wrong.add(w);
        for (String w : new String[] {"", " ", "a b c", "أ ب ت", "😀", "😀 👍🏽 ❤️", "1 2 3 4", "ص ب ا ح", "I a m", "\u200e"}) if (m.find(w).length > 0) wrong.add(w);
        assertArrayEquals(new int[] {4, 11, 12, 14}, m.find("you f u c k كس hello"));
        assertEquals(List.of(), wrong);
    }

    @Test public void bars() throws Exception {
        Activity a = Robolectric.buildActivity(Activity.class).setup().visible().get();
        LinearLayout list = new LinearLayout(a);
        list.setOrientation(LinearLayout.VERTICAL);
        ScrollView scroll = new ScrollView(a);
        scroll.addView(list);
        String[] texts = {"Hello, what the fuck is this shit?", "مرحبا يا شرموطة كيف حالك اليوم", "السلام عليكم، صباح الخير", "f u c k you",
            "تعليق طويل على أكثر من سطر واحد حتى نرى أين تقع الكلمة ثم يا كس امك وبعدها كلام عادي 5ara w a7a ya zalameh",
            "كســـمك و طِيزك 😀 والشرموطة", "Scunthorpe class كسرى خرائط"};
        for (String t : texts) { TextView v = new TextView(a); v.setText(t); v.setTextSize(20); v.setPadding(30, 24, 30, 24); list.addView(v); }
        Painted painted = new Painted(a, "painted shit"), clean = new Painted(a, "painted hello");
        list.addView(painted, 700, 90); list.addView(clean, 700, 90);
        ImageView avatar = new ImageView(a), video = new ImageView(a);
        avatar.setContentDescription("شرموطة"); video.setContentDescription("video: shit happens");
        list.addView(avatar, 200, 120);
        EditText password = new EditText(a); password.setInputType(0x81); password.setText("fuck"); list.addView(password);
        list.addView(video, 1080, 1500);
        list.addView(new View(a), 10, 3000);
        a.setContentView(scroll);
        shadowOf(android.os.Looper.getMainLooper()).idle();

        ServiceController<SatrService> c = Robolectric.buildService(SatrService.class).create();
        SatrService s = c.get();
        View root = a.getWindow().getDecorView();
        Rect screen = new Rect(0, 0, root.getWidth(), root.getHeight());
        shadowOf(s).setWindows(List.of(window(root, screen)));
        s.onServiceConnected();
        settle(s);
        shot(root, s, "bars.png");
        List<Rect> before = s.bars.rects;
        // fuck, shit, شرموطة, "f u c k", then كس 5ara a7a, then three words, the painted box and the avatar
        assertEquals(before.toString(), 1 + 1 + 1 + 1 + 3 + 3 + 1 + 1, before.size());
        assertTrue("painted text is covered whole", before.contains(onScreen(painted)));
        assertTrue(before.contains(onScreen(avatar)));
        for (Rect r : before) assertTrue(r + " is not a word", r.height() <= 120 && r.width() <= 700 && r.width() > 20);
        // Each bar of real text must sit exactly on its word.
        TextView first = (TextView) list.getChildAt(0);
        int x = onScreen(first).left + first.getTotalPaddingLeft(), at = texts[0].indexOf("fuck");
        assertEquals(x + first.getLayout().getPrimaryHorizontal(at), before.get(0).left, 2);
        assertEquals(x + first.getLayout().getPrimaryHorizontal(at + 4), before.get(0).right, 2);

        // Scrolling: bars follow without a new scan.
        scroll.scrollTo(0, 150);
        s.onAccessibilityEvent(new AccessibilityEvent(AccessibilityEvent.TYPE_VIEW_SCROLLED));
        settle(s);
        Rect moved = new Rect(before.get(3)); moved.offset(0, -150);
        assertTrue(moved + " in " + s.bars.rects, s.bars.rects.contains(moved));

        // The text of a row changes to something clean: its bars go away.
        scroll.scrollTo(0, 0);
        first.setText("all clean now");
        s.onAccessibilityEvent(new AccessibilityEvent(AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED));
        settle(s);
        assertEquals(before.size() - 2, s.bars.rects.size());

        // A window in front, such as the notification shade, hides the bars behind it.
        View shade = new View(a);
        shadowOf(s).setWindows(List.of(window(shade, screen), window(root, screen)));
        s.onAccessibilityEvent(new AccessibilityEvent(AccessibilityEvent.TYPE_WINDOWS_CHANGED));
        settle(s);
        assertEquals(List.of(), s.bars.rects);
        assertFalse(SatrService.stats.isEmpty());
        c.destroy();
        assertFalse(SatrService.on);
    }

    @Test public void screenEnglish() throws Exception { page("app-en.png"); }

    @Test @Config(qualifiers = "+ar-ldrtl") public void screenArabic() throws Exception { page("app-ar.png"); }

    static void page(String name) throws Exception {
        SatrService.stats.put("com.example", new int[] {4, 1, 38});
        MainActivity a = Robolectric.buildActivity(MainActivity.class).setup().visible().get();
        shadowOf(android.os.Looper.getMainLooper()).idle();
        shot(a.getWindow().getDecorView(), null, name);
        SatrService.stats.clear();
    }

    static void settle(SatrService s) {
        shadowOf(s.thread.getLooper()).idleFor(java.time.Duration.ofMillis(600));
        shadowOf(android.os.Looper.getMainLooper()).idle();
    }

    static Rect onScreen(View v) {
        int[] at = new int[2];
        v.getLocationOnScreen(at);
        return new Rect(at[0], at[1], at[0] + v.getWidth(), at[1] + v.getHeight());
    }

    static void shot(View root, SatrService s, String name) throws Exception {
        Bitmap b = Bitmap.createBitmap(root.getWidth(), root.getHeight(), Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(b);
        c.drawColor(Color.WHITE);
        root.draw(c);
        if (s != null) s.bars.draw(c);
        try (OutputStream o = new FileOutputStream("build/" + name)) { b.compress(Bitmap.CompressFormat.PNG, 100, o); }
    }
}
