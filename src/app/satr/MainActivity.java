package app.satr;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

/** Shows whether Satr is on, how to turn it on, and a box to try it in. */
public final class MainActivity extends Activity {
    private LinearLayout page;
    private TextView status, stats;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        int pad = (int) (20 * getResources().getDisplayMetrics().density);
        page.setPadding(pad, pad, pad, pad);
        status = add(new TextView(this), 24);
        add(new TextView(this), 16).setText(R.string.about);
        button(R.string.settings, new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS));
        button(R.string.info, new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", getPackageName(), null)));
        add(new TextView(this), 16).setText(R.string.steps);
        add(new EditText(this), 20).setHint(R.string.hint);
        stats = add(new TextView(this), 13);
        ScrollView scroll = new ScrollView(this);
        scroll.setFitsSystemWindows(true);
        scroll.addView(page);
        setContentView(scroll);
    }

    @Override protected void onResume() {
        super.onResume();
        status.setText(SatrService.on ? R.string.on : R.string.off);
        StringBuilder rows = new StringBuilder(SatrService.stats.isEmpty() ? "" : getString(R.string.stats));
        SatrService.stats.forEach((app, s) -> rows.append("\n").append(getString(R.string.row, app, s[0], s[1], s[2])));
        stats.setText(rows);
    }

    private void button(int label, Intent target) {
        Button b = add(new Button(this), 16);
        b.setText(label);
        b.setOnClickListener(v -> startActivity(target));
    }

    private <T extends TextView> T add(T view, int size) {
        view.setTextSize(size);
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
        p.topMargin = page.getPaddingTop() / 2;
        page.addView(view, p);
        return view;
    }
}
