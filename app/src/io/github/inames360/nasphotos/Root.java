package io.github.inames360.nasphotos;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.TimeUnit;

/** Runs one command as root. Never call it on the main thread. */
final class Root {
    static final String MODULE = "/data/adb/modules/nasphotos";

    static final class Result {
        final int code;
        final String text;
        Result(int code, String text) { this.code = code; this.text = text; }
    }

    /** code -1: root is missing or refused, -2: took too long. input goes to the command's standard input, never into its arguments. */
    static Result run(String command, String input, int seconds) {
        Process p;
        try {
            p = new ProcessBuilder("su", "-c", command).redirectErrorStream(true).start();
        } catch (Exception e) {
            return new Result(-1, "");
        }
        final InputStream in = p.getInputStream();
        final ByteArrayOutputStream out = new ByteArrayOutputStream();
        Thread reader = new Thread(() -> {
            byte[] b = new byte[8192];
            try {
                for (int n; (n = in.read(b)) > 0; ) synchronized (out) { out.write(b, 0, n); }
            } catch (Exception ignored) { }
        });
        reader.start();
        try {
            try (OutputStream o = p.getOutputStream()) {
                if (input != null) o.write(input.getBytes(StandardCharsets.UTF_8));
            } catch (Exception ignored) { }     // the command ended without reading everything
            boolean done = p.waitFor(seconds, TimeUnit.SECONDS);
            if (!done) p.destroyForcibly();
            reader.join(2000);
            String text;
            synchronized (out) { text = new String(out.toByteArray(), StandardCharsets.UTF_8).trim(); }
            return new Result(done ? p.exitValue() : -2, text);
        } catch (InterruptedException e) {
            p.destroyForcibly();
            return new Result(-2, "");
        }
    }

    /** One call of the module's own command line. */
    static Result module(String arguments, int seconds) {
        return run("sh " + MODULE + "/nasphotos " + arguments, null, seconds);
    }

    private Root() { }
}
