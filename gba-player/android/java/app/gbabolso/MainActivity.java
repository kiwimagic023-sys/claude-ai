package app.gbabolso;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.util.Base64;
import android.view.View;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Toast;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.OutputStream;

/** WebView em tela cheia que serve o jogo a partir dos assets do APK (funciona sem internet). */
public class MainActivity extends Activity {
    private static final String HOST = "appassets.local";
    private static final int PICK = 1, EXPORT = 2;

    private WebView web;
    private ValueCallback<Uri[]> chooser;
    private byte[] pendingExport;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        web = new WebView(this);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(false);
        s.setTextZoom(100);
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        web.setHapticFeedbackEnabled(false);
        web.setWebViewClient(new Assets());
        web.setWebChromeClient(new Chrome());
        web.addJavascriptInterface(new Bridge(), "Android");
        setContentView(web);
        web.loadUrl("https://" + HOST + "/index.html");
    }

    private class Assets extends WebViewClient {
        @Override
        public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
            Uri uri = request.getUrl();
            if (!HOST.equals(uri.getHost())) return null;
            String path = uri.getPath().substring(1);
            String type = path.endsWith(".html") ? "text/html"
                    : path.endsWith(".js") ? "text/javascript"
                    : path.endsWith(".css") ? "text/css"
                    : path.endsWith(".png") ? "image/png"
                    : "application/octet-stream";
            try {
                return new WebResourceResponse(type, "utf-8", getAssets().open(path));
            } catch (IOException e) {
                return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found",
                        null, new ByteArrayInputStream(new byte[0]));
            }
        }

        // API 24 (o android.jar usado é o 23, por isso sem @Override)
        public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
            return !HOST.equals(request.getUrl().getHost());
        }
    }

    private class Chrome extends WebChromeClient {
        @Override
        public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> callback, FileChooserParams params) {
            if (chooser != null) chooser.onReceiveValue(null);
            chooser = callback;
            Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
            try {
                startActivityForResult(intent, PICK);
            } catch (ActivityNotFoundException e) {
                chooser = null;
                return false;
            }
            return true;
        }
    }

    private class Bridge {
        @JavascriptInterface
        public void exportFile(final String name, String base64) {
            pendingExport = Base64.decode(base64, Base64.DEFAULT);
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    Intent intent = new Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("application/octet-stream")
                            .putExtra(Intent.EXTRA_TITLE, name);
                    try {
                        startActivityForResult(intent, EXPORT);
                    } catch (ActivityNotFoundException e) {
                        toast("Nenhum app de arquivos disponível");
                    }
                }
            });
        }
    }

    @Override
    protected void onActivityResult(int request, int result, Intent data) {
        Uri uri = result == RESULT_OK && data != null ? data.getData() : null;
        if (request == PICK && chooser != null) {
            chooser.onReceiveValue(uri == null ? null : new Uri[] { uri });
            chooser = null;
        } else if (request == EXPORT && uri != null && pendingExport != null) {
            try (OutputStream out = getContentResolver().openOutputStream(uri)) {
                out.write(pendingExport);
                toast("Save exportado");
            } catch (IOException e) {
                toast("Falha ao exportar o save");
            }
            pendingExport = null;
        }
    }

    private void toast(String text) {
        Toast.makeText(this, text, Toast.LENGTH_SHORT).show();
    }

    private void js(String code) {
        web.evaluateJavascript(code, null);
    }

    @Override
    public void onBackPressed() {
        js("window.appBack && appBack()");
    }

    @Override
    protected void onPause() {
        js("window.appPause && appPause()");
        web.onPause();
        super.onPause();
    }

    @Override
    protected void onResume() {
        super.onResume();
        web.onResume();
        js("window.appResume && appResume()");
    }

    @Override
    public void onWindowFocusChanged(boolean focus) {
        super.onWindowFocusChanged(focus);
        if (focus) {
            getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                    | View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                    | View.SYSTEM_UI_FLAG_LAYOUT_STABLE | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
        }
    }
}
