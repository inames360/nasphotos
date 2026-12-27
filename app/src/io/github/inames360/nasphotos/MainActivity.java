package io.github.inames360.nasphotos;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.res.ColorStateList;
import android.content.res.Configuration;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.InputType;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.PopupMenu;
import android.widget.ProgressBar;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;

import java.net.Inet4Address;
import java.net.InetAddress;
import java.text.NumberFormat;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.RejectedExecutionException;

public class MainActivity extends Activity {
    private static final int REFRESH_MS = 8000;

    private final Handler main = new Handler(Looper.getMainLooper());
    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private final Runnable tick = this::refresh;
    private boolean visible, reading, dark;
    private int changes;                 // changes sent but not yet confirmed: older answers must not overwrite them
    private State state;

    private LinearLayout page, status, controls, accounts;
    private TextView statusTitle, statusText, limitText, lowLabel, highLabel, autoText, last, lastTitle;
    private Button byGb, byFiles, upload, pause;
    private SeekBar low, high;
    private Switch auto;
    private String mode = "gb";
    private boolean filling;             // the screen is being filled by code, not by a finger

    private int cBack, cCard, cText, cSoft, cAccent, cAccentBg, cGood, cGoodBg, cWarn, cWarnBg, cBad, cBadBg;

    @Override protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        dark = (getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
        cBack = dark ? 0xFF121212 : 0xFFF4F5F7; cCard = dark ? 0xFF1F1F1F : 0xFFFFFFFF;
        cText = dark ? 0xFFEDEDED : 0xFF1B1B1B; cSoft = dark ? 0xFFB0B0B0 : 0xFF5C5F66;
        cAccent = dark ? 0xFF8AB8FF : 0xFF1558C0; cAccentBg = dark ? 0xFF1B3355 : 0xFFE3EDFD;
        cGood = dark ? 0xFF8FDC9B : 0xFF1B6B2C; cGoodBg = dark ? 0xFF1B3A22 : 0xFFE2F5E5;
        cWarn = dark ? 0xFFFFD27A : 0xFF7A4B00; cWarnBg = dark ? 0xFF43330F : 0xFFFFF1D3;
        cBad = dark ? 0xFFFFB0A8 : 0xFF9C1C12; cBadBg = dark ? 0xFF4A1F1B : 0xFFFDE6E3;
        getWindow().setStatusBarColor(cBack); getWindow().setNavigationBarColor(cBack);
        if (!dark) getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        build();
    }

    @Override protected void onStart() { super.onStart(); visible = true; refresh(); }
    @Override protected void onStop() { super.onStop(); visible = false; main.removeCallbacks(tick); }
    @Override protected void onDestroy() { super.onDestroy(); background(Root::close); worker.shutdown(); }

    // ---- reading and changing the state ----

    private void background(Runnable r) {
        try { worker.execute(r); } catch (RejectedExecutionException ignored) { }
    }

    private void refresh() {
        main.removeCallbacks(tick);
        if (!visible || reading) return;
        reading = true;
        final int before = changes;
        background(() -> {
            State s = State.read();
            main.post(() -> {
                reading = false;
                if (isDestroyed()) return;
                if (before == changes) show(s);
                // without root every look would ask again: wait for a tap or for the app to be opened again
                if (visible && s.kind != State.Kind.NO_ROOT) main.postDelayed(tick, before == changes ? REFRESH_MS : 200);
            });
        });
    }

    /** Sends one change to the module and then reads the state again. */
    private void change(String arguments, boolean tellResult) {
        changes++;
        background(() -> {
            Root.Result r = Root.module(arguments, 30);
            main.post(() -> {
                if (isDestroyed()) return;
                if (r.code != 0) toast(r.text.isEmpty() ? getString(R.string.failed) : Words.local(r.text));
                else if (tellResult) toast(getString(R.string.saved));
                changes++;
                refresh();
            });
        });
    }

    // ---- the page ----

    private void build() {
        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(cBack);
        scroll.setFillViewport(true);
        page = column();
        page.setPadding(dp(16), dp(12), dp(16), dp(24));
        scroll.addView(page);
        setContentView(scroll);

        LinearLayout top = row();
        TextView title = text(getString(R.string.app_name), 22, cText, true);
        top.addView(title, weight());
        Button more = button(getString(R.string.settings), false);
        more.setOnClickListener(this::menu);
        top.addView(more);
        page.addView(top, below(0));

        status = card(cAccentBg);
        statusTitle = text(getString(R.string.loading), 18, cAccent, true);
        statusText = text("", 14, cAccent, false);
        statusText.setVisibility(View.GONE);
        status.addView(statusTitle);
        status.addView(statusText, below(4));
        status.setOnClickListener(v -> statusTapped());
        status.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
        page.addView(status, below(12));

        controls = column();
        controls.setVisibility(View.GONE);
        page.addView(controls, below(0));

        LinearLayout actions = row();
        upload = button(getString(R.string.upload_now), true);
        upload.setOnClickListener(v -> chooseUpload(""));
        pause = button(getString(R.string.pause), false);
        pause.setOnClickListener(v -> pauseTapped());
        actions.addView(upload, weight());
        LinearLayout.LayoutParams p = weight();
        p.leftMargin = dp(10);
        actions.addView(pause, p);
        controls.addView(actions, below(12));

        accounts = card(cCard);
        controls.addView(accounts, below(12));

        LinearLayout limit = card(cCard);
        limit.addView(text(getString(R.string.limit), 16, cText, true));
        LinearLayout modes = row();
        byGb = button(getString(R.string.by_gb), false);
        byFiles = button(getString(R.string.by_files), false);
        byGb.setOnClickListener(v -> setMode("gb"));
        byFiles.setOnClickListener(v -> setMode("files"));
        modes.addView(byGb, weight());
        LinearLayout.LayoutParams q = weight();
        q.leftMargin = dp(10);
        modes.addView(byFiles, q);
        limit.addView(modes, below(10));
        lowLabel = text("", 14, cSoft, false);
        highLabel = text("", 14, cSoft, false);
        low = slider(true);
        high = slider(false);
        limit.addView(lowLabel, below(14));
        limit.addView(low, below(2));
        limit.addView(highLabel, below(8));
        limit.addView(high, below(2));
        limitText = text("", 14, cText, true);
        limit.addView(limitText, below(10));
        controls.addView(limit, below(12));

        LinearLayout daily = card(cCard);
        auto = new Switch(this);
        auto.setText(R.string.auto);
        auto.setTextSize(16);
        auto.setTextColor(cText);
        auto.setTypeface(Typeface.DEFAULT_BOLD);
        auto.setMinHeight(dp(48));
        auto.setOnCheckedChangeListener((b, on) -> { if (!filling) change(on ? "enable" : "disable", true); });
        autoText = text("", 14, cSoft, false);
        daily.addView(auto, new LinearLayout.LayoutParams(-1, -2));
        daily.addView(autoText);
        controls.addView(daily, below(12));

        lastTitle = text(getString(R.string.last), 14, cSoft, true);
        last = text("", 14, cSoft, false);
        controls.addView(lastTitle, below(16));
        controls.addView(last, below(2));
    }

    private void show(State s) {
        state = s;
        boolean ok = s.kind == State.Kind.OK;
        controls.setVisibility(ok ? View.VISIBLE : View.GONE);
        if (!ok) {
            switch (s.kind) {
                case NO_ROOT: banner(R.string.no_root, getString(R.string.no_root_sub), cBad, cBadBg); break;
                case NO_MODULE: banner(R.string.no_module, getString(R.string.no_module_sub), cWarn, cWarnBg); break;
                case OLD_MODULE: banner(R.string.old_module, getString(R.string.old_module_sub), cWarn, cWarnBg); break;
                default: banner(R.string.failed, "", cBad, cBadBg);
            }
            return;
        }
        String window = s.get("window").replace("-", "–"), paused = s.get("paused");
        if (!s.on("daemon")) banner(R.string.no_daemon, getString(R.string.no_daemon_sub), cBad, cBadBg);
        else if (paused.contains("charged")) banner(R.string.charged, getString(R.string.charged_sub), cBad, cBadBg);
        else if (!s.has("nas")) banner(R.string.need_nas, getString(R.string.need_nas_sub), cWarn, cWarnBg);
        else if (s.has("nas_error") && !s.on("running")) banner(R.string.nas_bad, getString(R.string.nas_bad_sub, s.get("nas_error")), cBad, cBadBg);
        else if (s.on("running")) banner(R.string.running, step(s.get("stage")), cAccent, cAccentBg);
        else if (s.has("paused")) banner(R.string.paused, getString(R.string.paused_sub, ""), cWarn, cWarnBg);
        else if (s.has("problem")) banner(R.string.problem, Words.local(s.get("problem")), cWarn, cWarnBg);
        else if (s.has("pending")) banner(R.string.pending, getString(R.string.pending_sub, State.num(s.get("idle"), 5)), cAccent, cAccentBg);
        else if (!s.on("enabled")) banner(R.string.off, getString(R.string.off_sub), cAccent, cAccentBg);
        else banner(R.string.good, s.get("today").equals("done") ? getString(R.string.done_today)
                : s.has("today") ? getString(R.string.next_today, s.get("today")) : getString(R.string.next_window, window), cGood, cGoodBg);

        pause.setText(s.has("paused") ? R.string.resume : R.string.pause);
        accounts.removeAllViews();
        accounts.addView(text(getString(R.string.accounts), 16, cText, true));
        for (State.Account a : s.accounts) accounts.addView(accountRow(a, s.on("running")), below(6));

        filling = true;
        auto.setChecked(s.on("enabled"));
        filling = false;
        autoText.setText(getString(R.string.auto_sub, window));
        if (!low.isPressed() && !high.isPressed()) { mode = s.get("limit_mode").equals("files") ? "files" : "gb"; showLimit(); }
        boolean result = s.has("last");
        lastTitle.setVisibility(result ? View.VISIBLE : View.GONE);
        last.setVisibility(result ? View.VISIBLE : View.GONE);
        last.setText(Words.local(s.get("last")));
    }

    private void banner(int title, String sub, int color, int back) {
        status.setBackground(shape(back));
        // set only what changed, so that a screen reader does not repeat it every few seconds
        if (!getString(title).contentEquals(statusTitle.getText())) statusTitle.setText(title);
        if (!sub.contentEquals(statusText.getText())) statusText.setText(sub);
        statusText.setVisibility(sub.isEmpty() ? View.GONE : View.VISIBLE);
        statusTitle.setTextColor(color);
        statusText.setTextColor(color);
    }

    private String step(String stage) {
        String[] f = (stage + "|||").split("\\|", -1);
        String who = f[0].isEmpty() ? "" : f[0] + " · ";
        switch (f[1]) {
            case "idle": return who + getString(R.string.st_idle);
            case "check": return who + getString(R.string.st_check);
            case "list": return who + getString(R.string.st_list);
            case "copy": return who + getString(R.string.st_copy, count(State.num(f[2], 0)), count(State.num(f[3], 0)));
            case "upload": return who + getString(R.string.st_upload);
            case "retry": return who + getString(R.string.st_retry);
            default: return "";
        }
    }

    private View accountRow(State.Account a, boolean running) {
        LinearLayout box = column();
        box.setPadding(0, dp(10), 0, dp(6));
        box.setMinimumHeight(dp(48));
        LinearLayout line = row();
        line.addView(text(a.name, 16, cText, true), weight());
        boolean nothing = a.done + a.waiting + a.refused == 0;
        String right = a.waiting > 0 ? getString(R.string.acc_waiting, count(a.waiting))
                : a.left > 0 ? getString(R.string.acc_left, count(a.left))
                : a.left == 0 ? getString(R.string.acc_done) : nothing ? getString(R.string.acc_never) : "";
        line.addView(text(right, 14, a.left == 0 && a.waiting == 0 ? cGood : cSoft, false));
        box.addView(line);
        if (a.batch > 0 && (running || a.waiting > 0)) {
            ProgressBar bar = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
            bar.setMax((int) a.batch);
            bar.setProgress((int) a.batchDone);
            bar.setProgressTintList(ColorStateList.valueOf(cAccent));
            box.addView(bar, below(4));
            box.addView(text(count(a.batchDone) + " / " + count(a.batch), 13, cSoft, false));
        }
        if (!nothing) {
            String sum = getString(R.string.acc_total, count(a.done));
            if (a.refused > 0) sum += " · " + getString(R.string.acc_refused, count(a.refused));
            box.addView(text(sum, 13, cSoft, false), below(2));
        }
        box.setBackground(new RippleDrawable(ColorStateList.valueOf(0x22888888), null, shape(0xFFFFFFFF)));
        box.setOnClickListener(v -> chooseUpload(a.name));
        return box;
    }

    // ---- limit ----

    private int unit() { return mode.equals("gb") ? 1 : 100; }
    private int least() { return mode.equals("gb") ? 2 : 200; }
    private String amount(int n) { return getString(mode.equals("gb") ? R.string.n_gb : R.string.n_files, count(n)); }
    private int value(SeekBar b) { return least() + b.getProgress() * unit(); }

    private void setMode(String m) {
        if (state == null || mode.equals(m)) return;
        mode = m;
        state.values.put("limit_mode", m);
        showLimit();
        change("limit " + m, true);
    }

    private void showLimit() {
        int[] v = state.limit(mode);
        filling = true;
        for (SeekBar b : new SeekBar[] { low, high }) {
            b.setMax(18);                                  // 2-20 GB in steps of 1, 200-2000 photos in steps of 100
            b.setProgress(Math.round((v[b == low ? 0 : 1] - least()) / (float) unit()));
        }
        filling = false;
        select(byGb, mode.equals("gb"));
        select(byFiles, mode.equals("files"));
        limitWords();
    }

    private void limitWords() {
        String a = amount(value(low)), b = amount(value(high));
        lowLabel.setText(getString(R.string.least) + "  " + a);
        highLabel.setText(getString(R.string.most) + "  " + b);
        low.setContentDescription(lowLabel.getText());
        high.setContentDescription(highLabel.getText());
        limitText.setText(a.equals(b) ? getString(R.string.fixed, a) : getString(R.string.random, a, b));
    }

    private final Runnable saveLimit = () -> {
        if (state != null) state.values.put(mode, value(low) + " " + value(high));
        change("limit " + mode + " " + value(low) + " " + value(high), true);
    };

    private SeekBar slider(boolean lower) {
        SeekBar b = new SeekBar(this);
        b.setMax(18);
        b.setMinimumHeight(dp(44));
        b.setProgressTintList(ColorStateList.valueOf(cAccent));
        b.setThumbTintList(ColorStateList.valueOf(cAccent));
        b.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar s, int n, boolean user) {
                if (filling || !user) return;
                if (lower && high.getProgress() < n) high.setProgress(n);
                if (!lower && low.getProgress() > n) low.setProgress(n);
                limitWords();
                changes++;                                  // an answer that is on its way is out of date now
                main.removeCallbacks(saveLimit);
                main.postDelayed(saveLimit, 700);
            }
            @Override public void onStartTrackingTouch(SeekBar s) { }
            @Override public void onStopTrackingTouch(SeekBar s) { }
        });
        return b;
    }

    // ---- actions ----

    private void statusTapped() {
        if (state != null && state.kind == State.Kind.OK && !state.has("nas")) nasLogin();
        else if (state != null && state.has("nas_error")) report(R.string.doctor, "doctor", 120);
        else refresh();
    }

    private void pauseTapped() {
        if (state == null) return;
        if (!state.has("paused")) { change("pause", false); return; }
        if (!state.get("paused").contains("charged")) { change("resume", false); return; }
        new AlertDialog.Builder(this).setMessage(R.string.resume_q)
                .setPositiveButton(R.string.resume, (d, w) -> change("resume", false))
                .setNegativeButton(R.string.cancel, null).show();
    }

    private void chooseUpload(String who) {
        if (state == null) return;
        if (!state.has("nas")) { nasLogin(); return; }
        boolean gb = mode.equals("gb");
        int[] n = gb ? new int[] { 1, 2, 5, 10 } : new int[] { 100, 300, 500, 1000 };
        String[] names = new String[n.length];
        for (int i = 0; i < n.length; i++) names[i] = amount(n[i]);
        new AlertDialog.Builder(this)
                .setTitle(getString(R.string.upload_for, who.isEmpty() ? getString(R.string.everyone) : who))
                .setItems(names, (d, i) -> {
                    change("run " + n[i] + (gb ? "gb" : "files") + (who.isEmpty() ? "" : " " + who), false);
                    Toast.makeText(this, getString(R.string.pending_sub, State.num(state.get("idle"), 5)), Toast.LENGTH_LONG).show();
                })
                .setNegativeButton(R.string.cancel, null).show();
    }

    private void menu(View at) {
        PopupMenu m = new PopupMenu(this, at);
        m.getMenu().add(0, 1, 0, R.string.nas_login);
        m.getMenu().add(0, 2, 1, R.string.doctor);
        m.getMenu().add(0, 3, 2, R.string.log);
        m.setOnMenuItemClickListener(i -> {
            if (i.getItemId() == 1) nasLogin();
            else if (i.getItemId() == 2) report(R.string.doctor, "doctor", 120);
            else report(R.string.log, "log 200", 30);
            return true;
        });
        m.show();
    }

    private void report(int title, String command, int seconds) {
        AlertDialog wait = waiting();
        background(() -> {
            Root.Result r = Root.module(command, seconds);
            main.post(() -> { if (!isDestroyed()) { wait.dismiss(); message(title, r.text.isEmpty() ? getString(R.string.failed) : Words.local(r.text)); } });
        });
    }

    private AlertDialog waiting() {
        return new AlertDialog.Builder(this).setMessage(R.string.working).setCancelable(false).show();
    }

    private void message(int title, String body) {
        TextView t = text(body, 14, cText, false);
        t.setTextIsSelectable(true);
        t.setPadding(dp(24), dp(12), dp(24), dp(12));
        ScrollView s = new ScrollView(this);
        s.addView(t);
        new AlertDialog.Builder(this).setTitle(title).setView(s)
                .setPositiveButton(R.string.close, null)
                .setNeutralButton(R.string.copy, (d, w) -> getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("log", body)))
                .show();
    }

    private void nasLogin() {
        LinearLayout form = column();
        form.setPadding(dp(24), dp(8), dp(24), 0);
        String[] now = (state == null ? "|" : state.get("nas") + "|").split("\\|", -1);
        EditText host = field(form, R.string.nas_host, now[0], InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_URI);
        EditText user = field(form, R.string.nas_user, now[1], InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        EditText pass = field(form, R.string.nas_pass, "", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        TextView error = text("", 14, cBad, false);
        error.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
        form.addView(error, below(4));
        ScrollView s = new ScrollView(this);
        s.addView(form);
        AlertDialog d = new AlertDialog.Builder(this).setTitle(R.string.nas_login).setView(s)
                .setPositiveButton(R.string.save, null).setNegativeButton(R.string.cancel, null).create();
        d.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);     // no screenshots of the password
        d.show();
        d.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String h = host.getText().toString().trim(), u = user.getText().toString().trim(), p = pass.getText().toString();
            if (h.isEmpty() || u.isEmpty() || p.isEmpty()) { error.setText(R.string.fill_all); return; }
            error.setText("");
            v.setEnabled(false);
            ((Button) v).setText(R.string.working);
            background(() -> {
                String ip = address(h);
                Root.Result r = ip == null ? null : Root.run("sh " + Root.MODULE + "/setlogin.sh", ip + "\n" + u + "\n" + p + "\n", 90);
                main.post(() -> {
                    if (isDestroyed()) return;
                    v.setEnabled(true);
                    ((Button) v).setText(R.string.save);
                    if (r == null) { error.setText(R.string.host_unknown); return; }
                    boolean good = r.code == 0 && r.text.contains("saved") && !r.text.contains("CANNOT");
                    if (!good) { error.setText(r.text.isEmpty() ? getString(R.string.failed) : Words.local(r.text)); return; }
                    d.dismiss();
                    message(R.string.nas_login, Words.local(r.text));
                    changes++;
                    refresh();
                });
            });
        });
    }

    private static String address(String host) {
        try {
            for (InetAddress a : InetAddress.getAllByName(host)) if (a instanceof Inet4Address) return a.getHostAddress();
        } catch (Exception ignored) { }
        return null;
    }

    // ---- small helpers for the page ----

    private EditText field(LinearLayout form, int label, String value, int type) {
        TextView l = text(getString(label), 14, cSoft, false);
        EditText e = new EditText(this);
        e.setId(View.generateViewId());
        l.setLabelFor(e.getId());
        e.setInputType(type);
        e.setSingleLine(true);
        if ((type & InputType.TYPE_TEXT_VARIATION_PASSWORD) != 0) e.setInputType(type);
        e.setText(value);
        e.setMinHeight(dp(48));
        form.addView(l, below(8));
        form.addView(e, new LinearLayout.LayoutParams(-1, -2));
        return e;
    }

    private void toast(String s) { Toast.makeText(this, s, Toast.LENGTH_SHORT).show(); }
    private String count(long n) { return NumberFormat.getIntegerInstance().format(n); }
    private int dp(int n) { return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, n, getResources().getDisplayMetrics())); }

    private LinearLayout column() { LinearLayout l = new LinearLayout(this); l.setOrientation(LinearLayout.VERTICAL); return l; }
    private LinearLayout row() { LinearLayout l = new LinearLayout(this); l.setGravity(Gravity.CENTER_VERTICAL); return l; }
    private LinearLayout.LayoutParams weight() { return new LinearLayout.LayoutParams(0, -2, 1); }
    private LinearLayout.LayoutParams below(int top) { LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2); p.topMargin = dp(top); return p; }

    private LinearLayout card(int color) {
        LinearLayout l = column();
        l.setPadding(dp(16), dp(14), dp(16), dp(14));
        l.setBackground(shape(color));
        return l;
    }

    private GradientDrawable shape(int color) { GradientDrawable g = new GradientDrawable(); g.setColor(color); g.setCornerRadius(dp(14)); return g; }

    private TextView text(String s, int size, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(size);
        t.setTextColor(color);
        if (bold) t.setTypeface(Typeface.DEFAULT_BOLD);
        return t;
    }

    private Button button(String s, boolean strong) {
        Button b = new Button(this);
        b.setText(s);
        b.setAllCaps(false);
        b.setTextSize(15);
        b.setMinHeight(dp(48));
        b.setMinimumHeight(dp(48));
        b.setStateListAnimator(null);
        b.setPadding(dp(16), 0, dp(16), 0);
        paint(b, strong ? cAccent : cCard, strong ? (dark ? 0xFF0B1F3D : 0xFFFFFFFF) : cText);
        return b;
    }

    private void select(Button b, boolean on) {
        b.setSelected(on);
        paint(b, on ? cAccentBg : cBack, on ? cAccent : cSoft);
    }

    private void paint(Button b, int back, int front) {
        b.setBackground(new RippleDrawable(ColorStateList.valueOf(0x33888888), shape(back), null));
        b.setTextColor(front);
    }
}
