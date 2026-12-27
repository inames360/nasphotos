package io.github.inames360.nasphotos;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** What the module reported, read from "nasphotos app". */
final class State {
    enum Kind { OK, NO_ROOT, NO_MODULE, OLD_MODULE, FAILED }

    static final class Account {
        String name;
        long done, waiting, refused, left = -1, batch, batchDone;
    }

    Kind kind = Kind.FAILED;
    final Map<String, String> values = new HashMap<>();
    final List<Account> accounts = new ArrayList<>();

    static State read() {
        State s = new State();
        Root.Result r = Root.run("[ -f " + Root.MODULE + "/nasphotos ] || { echo missing; exit 0; }; [ -f " + Root.MODULE
                + "/lib/app.sh ] || { echo old; exit 0; }; sh " + Root.MODULE + "/nasphotos app", null, 30);
        if (r.text.equals("missing")) { s.kind = Kind.NO_MODULE; return s; }
        if (r.text.equals("old")) { s.kind = Kind.OLD_MODULE; return s; }
        s.parse(r.text);
        if (s.values.containsKey("end")) s.kind = Kind.OK;
        else if (r.code != -2 && !s.values.containsKey("api")) s.kind = Kind.NO_ROOT;
        return s;
    }

    void parse(String text) {
        for (String line : text.split("\n")) {
            int i = line.indexOf('=');
            if (i <= 0) continue;
            String key = line.substring(0, i), value = line.substring(i + 1).trim();
            if (!key.equals("account")) { values.put(key, value); continue; }
            String[] f = value.split("\\|", -1);
            if (f.length < 7) continue;
            Account a = new Account();
            a.name = f[0]; a.done = num(f[1], 0); a.waiting = num(f[2], 0); a.refused = num(f[3], 0);
            a.left = num(f[4], -1); a.batch = num(f[5], 0); a.batchDone = num(f[6], 0);
            accounts.add(a);
        }
    }

    String get(String key) { String v = values.get(key); return v == null ? "" : v; }
    boolean has(String key) { return !get(key).isEmpty(); }
    boolean on(String key) { return get(key).equals("1"); }

    /** The lower and upper limit for "gb" or "files". */
    int[] limit(String mode) {
        String[] p = get(mode).split(" ");
        boolean gb = mode.equals("gb");
        int lo = gb ? 6 : 500, hi = gb ? 12 : 1000;
        if (p.length == 2) { lo = (int) num(p[0], lo); hi = (int) num(p[1], hi); }
        return new int[] { lo, hi };
    }

    static long num(String s, long other) {
        try { return Long.parseLong(s.trim()); } catch (NumberFormatException e) { return other; }
    }
}
