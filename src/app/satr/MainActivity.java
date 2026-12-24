package app.satr;

import android.Manifest;
import android.app.Activity;
import android.app.NotificationManager;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.graphics.Canvas;
import android.graphics.Insets;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.LayerDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Process;
import android.os.SystemClock;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.Switch;
import android.widget.TextView;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;
import java.text.NumberFormat;
import java.time.LocalDate;
import java.util.List;

/** All screens of the app. Each is one layout; show() swaps them. */
public final class MainActivity extends Activity {
    /** True while the user's own words are on screen: covering them there would make the list useless. */
    static volatile boolean ownWords;

    private Store store;
    private int page;
    private float dp;
    private final OnBackInvokedCallback back = this::back;
    private boolean backTaken;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        store = new Store(this);
        dp = getResources().getDisplayMetrics().density;
        getWindow().getDecorView().getWindowInsetsController().setSystemBarsAppearance(0, WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS);  // the curtain is dark
        Watch.schedule(this);
    }

    @Override protected void onResume() {
        super.onResume();
        if (page == R.layout.setup) show(page);  // the steps may have changed outside the app
        // A page behind the lock must not stay open for whoever opens the app next. Help and about may.
        else if (page == 0 || page == R.layout.home || page != R.layout.text && !store.open()) start();
        ownWords = page == R.layout.words;
    }

    @Override protected void onPause() { super.onPause(); ownWords = false; }

    /** The screen to open with: the first question, the setup, or home. */
    private void start() { show(store.mode() == Store.NEW ? R.layout.welcome : store.ready() ? R.layout.home : R.layout.setup); }

    private void back() {
        if (page == R.layout.pin || page == R.layout.wait) show(R.layout.welcome); else start();
    }

    private void show(int layout) {
        page = layout;
        ownWords = layout == R.layout.words;
        View root = getLayoutInflater().inflate(layout, null);
        setContentView(root);
        findViewById(android.R.id.content).setForeground(null);
        takeBack(layout != R.layout.home && !(layout == R.layout.setup && !store.ready()) && !(layout == R.layout.welcome && store.mode() == Store.NEW));
        curtain(root, Cloth.Shape.VALANCE, 0);
        View arrow = findViewById(R.id.back);
        if (arrow != null) arrow.setOnClickListener(v -> back());
        if (layout == R.layout.welcome) welcome(root);
        else if (layout == R.layout.pin) pin(null);
        else if (layout == R.layout.wait) waiting();
        else if (layout == R.layout.setup) setup(root);
        else if (layout == R.layout.home) home(root);
        else if (layout == R.layout.words) words();
    }

    /** Should "back" go to the page before, or leave the app? */
    private void takeBack(boolean take) {
        if (take == backTaken) return;
        if (take) getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, back);
        else getOnBackInvokedDispatcher().unregisterOnBackInvokedCallback(back);
        backTaken = take;
    }

    /** Hangs the cloth at the top, long enough to reach behind the status bar. */
    private void curtain(View root, Cloth.Shape shape, float calm) {
        View cloth = findViewById(R.id.cloth);
        cloth.setBackground(new Cloth(shape, calm, dp));
        int height = cloth.getLayoutParams().height, top = cloth.getPaddingTop();
        root.setOnApplyWindowInsetsListener((v, in) -> {
            Insets bars = in.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
            ViewGroup.MarginLayoutParams m = (ViewGroup.MarginLayoutParams) v.getLayoutParams();
            m.setMargins(bars.left, 0, bars.right, bars.bottom);  // not padding: the page must get smaller, so that it scrolls to the field being typed in
            v.setLayoutParams(m);
            // The cloth scrolls away with the page, but the white signs of the status bar still need something dark behind them.
            LayerDrawable strip = new LayerDrawable(new Drawable[] {new ColorDrawable(Cloth.BLUE)});
            strip.setLayerHeight(0, bars.top);
            strip.setLayerGravity(0, Gravity.TOP);
            View window = findViewById(android.R.id.content);
            v.setOnScrollChangeListener((s, x, y, oldX, oldY) -> window.setForeground(y > cloth.getHeight() - bars.top - Math.round(12 * dp) ? strip : null));
            cloth.setPadding(cloth.getPaddingLeft(), top + bars.top, cloth.getPaddingRight(), cloth.getPaddingBottom());
            if (height > 0) {
                ViewGroup.LayoutParams p = cloth.getLayoutParams();
                p.height = height + bars.top;
                cloth.setLayoutParams(p);
            }
            return WindowInsets.CONSUMED;
        });
        root.requestApplyInsets();
    }

    /** Runs the action now, or after the PIN or the wait if the phone is protected. */
    private void guard(Runnable action) {
        if (store.open()) { action.run(); return; }
        FrameLayout window = findViewById(android.R.id.content);
        View behind = window.getChildAt(0);
        behind.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
        Gate[] gate = new Gate[1];
        gate[0] = new Gate(this, () -> {
            window.removeView(gate[0]);
            behind.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
            takeBack(false);
            action.run();
        }, this::start);
        window.addView(gate[0]);
        takeBack(true);
    }

    private void welcome(View root) {
        curtain(root, Cloth.Shape.SWAG, 0);
        int thread = getColor(R.color.thread);
        this.<ImageView>findViewById(R.id.mark).setImageDrawable(Cloth.embroider(Cloth.MARK, 4.1f, 0, dp));
        Drawable small = Cloth.embroider(Cloth.diamond(3, 0), 3, thread, dp);
        LayerDrawable two = new LayerDrawable(new Drawable[] {Cloth.embroider(Cloth.diamond(6, 9), 3, thread, dp), Cloth.embroider(Cloth.diamond(3, 0), 3, thread, dp)});
        two.setLayerGravity(1, Gravity.CENTER);
        this.<ImageView>findViewById(R.id.child_icon).setImageDrawable(two);
        this.<ImageView>findViewById(R.id.self_icon).setImageDrawable(small);
        findViewById(R.id.child).setOnClickListener(v -> show(R.layout.pin));
        findViewById(R.id.self).setOnClickListener(v -> show(R.layout.wait));
    }

    /** Asks for a new PIN twice. first is the PIN typed the first time, or null. */
    private void pin(String first) {
        Pad pad = findViewById(R.id.pad);
        View next = findViewById(R.id.next);
        this.<TextView>findViewById(R.id.title).setText(first == null ? R.string.pin_title : R.string.pin_again);
        this.<TextView>findViewById(R.id.text).setText(R.string.pin_text);
        pad.changed = () -> { next.setEnabled(pad.digits().length() >= 4); next.setAlpha(next.isEnabled() ? 1 : .45f); };
        pad.clear();
        next.setOnClickListener(v -> {
            String typed = pad.digits();
            if (first == null) pin(typed);
            else if (first.equals(typed)) { store.child(typed); chosen(); }
            else { pin(null); this.<TextView>findViewById(R.id.text).setText(R.string.pin_differs); }
        });
    }

    private void waiting() {
        LinearLayout list = findViewById(R.id.list);
        for (int minutes : new int[] {0, 10, 60, 24 * 60}) {
            TextView choice = (TextView) getLayoutInflater().inflate(R.layout.choice, list, false);
            choice.setText(Gate.wait(this, minutes));
            choice.setOnClickListener(v -> { store.self(minutes); chosen(); });
            list.addView(choice);
        }
    }

    private void chosen() {
        store.open(10);  // time to finish the setup without meeting the lock
        start();
    }

    private void setup(View root) {
        boolean on = running();
        recheck(root, on);
        LinearLayout list = findViewById(R.id.list);
        boolean xiaomi = "Xiaomi".equalsIgnoreCase(android.os.Build.MANUFACTURER);
        boolean notify = getSystemService(NotificationManager.class).areNotificationsEnabled();
        int open = 0;
        View now = null;
        Object[][] steps = {
            {on, R.string.step_service, Setup.enabled(this) ? R.string.stuck_text : R.string.step_service_text, R.string.step_service_button, (Runnable) () -> Setup.openService(this)},
            {notify, R.string.step_notify, R.string.step_notify_text, R.string.step_notify_button, (Runnable) () -> requestPermissions(new String[] {Manifest.permission.POST_NOTIFICATIONS}, 1)},
            {!xiaomi || store.battery(), R.string.step_xiaomi, R.string.step_xiaomi_text, R.string.step_xiaomi_button, (Runnable) () -> { store.battery(true); Setup.openAppInfo(this); }},
        };
        for (Object[] s : steps) {
            if (s[1].equals(R.string.step_xiaomi) && !xiaomi) continue;
            View step = getLayoutInflater().inflate(R.layout.step, list, false);
            boolean done = (boolean) s[0], first = !done && now == null;
            if (!done) open++;
            if (first) now = step;
            step.<TextView>findViewById(R.id.title).setText((int) s[1]);
            TextView text = step.findViewById(R.id.text), button = step.findViewById(R.id.button), link = step.findViewById(R.id.link);
            text.setText((int) s[2]);
            text.setVisibility(done ? View.GONE : View.VISIBLE);
            step.findViewById(R.id.done).setVisibility(done ? View.VISIBLE : View.GONE);
            for (TextView b : new TextView[] {button, link}) {
                b.setText((int) s[3]);
                b.setOnClickListener(v -> ((Runnable) s[4]).run());
            }
            button.setVisibility(first ? View.VISIBLE : View.GONE);
            link.setVisibility(!done && !first ? View.VISIBLE : View.GONE);
            if (first && s[1].equals(R.string.step_service)) {
                View help = step.findViewById(R.id.help);
                help.setVisibility(View.VISIBLE);
                help.setOnClickListener(v -> Setup.openAppInfo(this));
            }
            list.addView(step);
        }
        this.<TextView>findViewById(R.id.title).setText(open == 0 ? getString(R.string.setup_done) : getResources().getQuantityString(R.plurals.setup_left, open, open));
        this.<TextView>findViewById(R.id.text).setText(open == 0 ? R.string.setup_done_text : R.string.setup_text);
        TextView finish = findViewById(R.id.finish);
        finish.setText(open == 0 ? R.string.start : R.string.later);
        finish.setOnClickListener(v -> { store.ready(true); show(R.layout.home); });
        Cloth.Ribbon ribbon = new Cloth.Ribbon(dp, getColor(R.color.line));
        View band = findViewById(R.id.ribbon), here = now;
        band.setBackground(ribbon);
        band.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> {
            ribbon.woven = here == null ? b - t : list.getTop() + here.getTop() + 48 * dp;
            ribbon.invalidateSelf();
        });
    }

    private void home(View root) {
        boolean on = running();
        recheck(root, on);
        this.<TextView>findViewById(R.id.off_text).setText(Setup.enabled(this) ? R.string.stuck_text : R.string.off_text);
        curtain(root, on ? Cloth.Shape.CURTAIN : Cloth.Shape.ROLLED, .45f);
        findViewById(R.id.on).setVisibility(on ? View.VISIBLE : View.GONE);
        findViewById(R.id.off).setVisibility(on ? View.GONE : View.VISIBLE);
        findViewById(R.id.try_box).setVisibility(on ? View.VISIBLE : View.GONE);
        this.<TextView>findViewById(R.id.count).setText(number(store.coveredToday()));
        this.<TextView>findViewById(R.id.count_text).setText(getResources().getQuantityText(R.plurals.covered, store.coveredToday()));
        findViewById(R.id.turn_on).setOnClickListener(v -> show(R.layout.setup));

        String[] verses = getResources().getStringArray(R.array.verses);
        int today = (int) (LocalDate.now().toEpochDay() % verses.length);
        this.<TextView>findViewById(R.id.verse).setText(verses[today]);
        this.<TextView>findViewById(R.id.source).setText(getResources().getStringArray(R.array.sources)[today]);

        int words = store.words().size();
        this.<TextView>findViewById(R.id.words_count).setText(words == 0 ? "" : number(words));
        findViewById(R.id.words).setOnClickListener(v -> guard(() -> show(R.layout.words)));
        Switch strict = findViewById(R.id.strict);
        strict.setChecked(store.strict());
        strict.setOnCheckedChangeListener((v, want) -> {  // not a click listener: sliding the switch is not a click
            if (want == store.strict()) return;
            if (want) strict(true);
            else { strict.setChecked(true); guard(() -> { strict(false); strict.setChecked(false); }); }
        });
        this.<TextView>findViewById(R.id.lock_kind).setText(store.mode() == Store.CHILD ? getText(R.string.lock_pin) : Gate.wait(this, store.waitMinutes()));
        findViewById(R.id.lock).setOnClickListener(v -> guard(() -> show(R.layout.welcome)));
        findViewById(R.id.help).setOnClickListener(v -> text(R.string.help, getText(R.string.help_text)));
        findViewById(R.id.about).setOnClickListener(v -> text(R.string.about, about()));
    }

    private boolean running() {
        return SatrService.on || Setup.enabled(this) && SystemClock.uptimeMillis() - Process.getStartUptimeMillis() < 4000;  // Android starts the service a moment after the app
    }

    /** Keeps what the page says about the service true while it is open. */
    private void recheck(View root, boolean shown) {
        root.postDelayed(() -> {
            if (!root.isAttachedToWindow() || !isResumed()) return;
            if (running() != shown) show(page); else recheck(root, shown);
        }, 1000);
    }

    private void strict(boolean on) { store.strict(on); SatrService.reload(); }

    private void words() {
        LinearLayout list = findViewById(R.id.list);
        EditText field = findViewById(R.id.field);
        List<String> words = store.words();
        for (String word : words) {
            View row = getLayoutInflater().inflate(R.layout.word, list, false);
            TextView text = row.findViewById(R.id.word);
            text.setText(word);
            text.setForeground(new Strip());
            text.setContentDescription(getString(R.string.covered_word));
            text.setOnClickListener(v -> {
                boolean covered = text.getForeground() != null;
                text.setForeground(covered ? null : new Strip());
                text.setContentDescription(covered ? word : getString(R.string.covered_word));
            });
            row.findViewById(R.id.delete).setOnClickListener(v -> { words.remove(word); save(words); });
            list.addView(row);
        }
        findViewById(R.id.add).setOnClickListener(v -> {
            String word = field.getText().toString().trim().replaceAll("\\s+", " ");
            if (Rules.usable(word)) { words.remove(word); words.add(0, word); save(words); }
            else field.setError(getString(R.string.word_too_short));
        });
    }

    private void save(List<String> words) {
        store.words(words);
        SatrService.reload();
        getSystemService(InputMethodManager.class).hideSoftInputFromWindow(getWindow().getDecorView().getWindowToken(), 0);
        show(R.layout.words);
    }

    private void text(int title, CharSequence body) {
        show(R.layout.text);
        this.<TextView>findViewById(R.id.title).setText(title);
        this.<TextView>findViewById(R.id.text).setText(body);
        View code = findViewById(R.id.code);
        code.setVisibility(title == R.string.about ? View.VISIBLE : View.GONE);
        code.setOnClickListener(v -> open(new Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/mustafahasan06/satr"))));
    }

    private CharSequence about() {
        android.text.SpannableStringBuilder all = new android.text.SpannableStringBuilder(getText(R.string.about_text));
        SatrService.stats.forEach((app, s) -> all.append("\n\n").append(getString(R.string.row, app, s[0], s[1], s[2])));
        return all;
    }

    private void open(Intent intent) {
        try { startActivity(intent); } catch (ActivityNotFoundException e) { /* no browser on this phone */ }
    }

    @Override public void onRequestPermissionsResult(int request, String[] names, int[] granted) {
        if (granted.length > 0 && granted[0] != 0) Setup.openNotifications(this);  // refused before: Android does not ask again
    }

    private String number(int n) { return NumberFormat.getIntegerInstance(getResources().getConfiguration().getLocales().get(0)).format(n); }

    /** The strip of cloth as it looks over other apps. */
    private final class Strip extends Drawable {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        @Override public void draw(Canvas c) {
            Rect r = new Rect(getBounds());
            r.inset(Math.round(4 * dp), Math.round(7 * dp));
            Cloth.strip(c, r, dp, paint);
        }
        @Override public void setAlpha(int alpha) {}
        @Override public void setColorFilter(android.graphics.ColorFilter filter) {}
        @Override public int getOpacity() { return android.graphics.PixelFormat.TRANSLUCENT; }
    }
}
