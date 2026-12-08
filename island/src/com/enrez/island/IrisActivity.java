package com.enrez.island;

import android.app.Activity;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.InputType;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.inputmethod.EditorInfo;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.ScrollView;
import android.widget.TextView;

import java.io.BufferedReader;
import java.io.File;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Small on-demand Iris surface opened from the island or the app. It runs the
 * module CLI as root only for the duration of one question.
 */
public class IrisActivity extends Activity {
    private static final int BG = 0xFF0A0A0C;
    private static final int CARD = 0xFF17171C;
    private static final int WHITE = 0xFFFFFFFF;
    private static final int DIM = 0xFF9AA0A6;
    private static final int ACCENT = 0xFFB388FF;

    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private EditText input;
    private TextView answer;
    private Button ask;
    private ProgressBar spinner;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().setStatusBarColor(BG);
        getWindow().setNavigationBarColor(BG);

        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(BG);
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(22), dp(26), dp(22), dp(32));
        scroll.addView(root);

        root.addView(text("Iris", 30, WHITE, true));
        root.addView(text("DeepSeek local by default · on-demand · no background service",
                12, ACCENT, false), marginTop(6));
        root.addView(text("Ask a question. Iris searches the web only when the answer needs it.",
                13, DIM, false), marginTop(14));

        input = new EditText(this);
        input.setHint("Ask Iris something…");
        input.setHintTextColor(DIM);
        input.setTextColor(WHITE);
        input.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
        input.setGravity(Gravity.TOP | Gravity.START);
        input.setMinLines(2);
        input.setMaxLines(4);
        input.setInputType(InputType.TYPE_CLASS_TEXT
                | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
                | InputType.TYPE_TEXT_FLAG_MULTI_LINE);
        input.setImeOptions(EditorInfo.IME_ACTION_SEND);
        GradientDrawable inputBg = new GradientDrawable();
        inputBg.setColor(CARD);
        inputBg.setCornerRadius(dp(18));
        inputBg.setStroke(dp(1), 0x33FFFFFF);
        input.setBackground(inputBg);
        input.setPadding(dp(16), dp(14), dp(16), dp(14));
        root.addView(input, marginTop(18));

        ask = new Button(this);
        ask.setText("Ask Iris");
        ask.setAllCaps(false);
        ask.setTextColor(0xFF14001F);
        ask.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
        ask.setTypeface(Typeface.create("sans-serif", Typeface.BOLD));
        GradientDrawable askBg = new GradientDrawable();
        askBg.setColor(ACCENT);
        askBg.setCornerRadius(dp(20));
        ask.setBackground(askBg);
        ask.setOnClickListener(v -> ask());
        root.addView(ask, marginTop(12));

        spinner = new ProgressBar(this);
        spinner.setIndeterminate(true);
        spinner.setVisibility(ProgressBar.GONE);
        spinner.getIndeterminateDrawable().setTint(ACCENT);
        root.addView(spinner, marginTop(10));

        answer = text("", 14, 0xFFE8E8EC, false);
        answer.setTextIsSelectable(true);
        answer.setBackgroundColor(CARD);
        answer.setPadding(dp(16), dp(16), dp(16), dp(16));
        root.addView(answer, marginTop(16));

        root.addView(text("Configure: Magisk Action → Iris AI → Setup. "
                        + "Local DeepSeek needs Ollama on this phone or LAN. "
                        + "The island button runs one question and exits.",
                12, DIM, false), marginTop(20));

        input.setOnEditorActionListener((v, actionId, event) -> {
            if (actionId == EditorInfo.IME_ACTION_SEND) {
                ask();
                return true;
            }
            return false;
        });

        setContentView(scroll);
        input.requestFocus();
    }

    @Override
    protected void onDestroy() {
        worker.shutdownNow();
        super.onDestroy();
    }

    private void ask() {
        String question = input.getText().toString().trim();
        if (question.isEmpty()) {
            answer.setText("Type a question first.");
            return;
        }
        question = question.replace('\n', ' ').replace('\r', ' ');
        final String q = question;
        ask.setEnabled(false);
        spinner.setVisibility(ProgressBar.VISIBLE);
        answer.setText("Iris is thinking…");
        worker.execute(() -> {
            String result = runIris(q);
            runOnUiThread(() -> {
                answer.setText(result);
                spinner.setVisibility(ProgressBar.GONE);
                ask.setEnabled(true);
            });
        });
    }

    private String runIris(String question) {
        String script = findScript();
        if (script == null) {
            return "Iris script was not found. Flash EnreZ Tweaks first.";
        }
        String command = script + " ask " + shellQuote(question);
        try {
            ProcessBuilder builder = new ProcessBuilder("su", "-c", command);
            builder.redirectErrorStream(true);
            Process process = builder.start();
            StringBuilder output = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(
                    new InputStreamReader(process.getInputStream(), StandardCharsets.UTF_8))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    output.append(line).append('\n');
                }
            }
            int code = process.waitFor();
            String text = output.toString().trim();
            if (!text.isEmpty()) {
                return text;
            }
            return code == 0
                    ? "Iris returned no answer."
                    : "Iris failed (exit " + code + "). Open Magisk Action → Iris AI → Setup.";
        } catch (Exception e) {
            return "Could not start a root shell. Open Magisk Action → Iris AI → Setup.";
        }
    }

    private String findScript() {
        String[] paths = {
                "/data/adb/modules/enreztweak/bin/iris",
                "/data/adb/modules_update/enreztweak/bin/iris",
                "/data/adb/enreztweak/iris"
        };
        for (String path : paths) {
            if (new File(path).canRead()) {
                return path;
            }
        }
        return null;
    }

    private static String shellQuote(String value) {
        return "'" + value.replace("'", "'\\''") + "'";
    }

    private TextView text(String value, int size, int color, boolean bold) {
        TextView view = new TextView(this);
        view.setText(value);
        view.setTextSize(TypedValue.COMPLEX_UNIT_SP, size);
        view.setTextColor(color);
        view.setTypeface(Typeface.create("sans-serif", bold ? Typeface.BOLD : Typeface.NORMAL));
        return view;
    }

    private LinearLayout.LayoutParams marginTop(int value) {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        params.topMargin = dp(value);
        return params;
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }
}
