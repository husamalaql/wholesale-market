package com.wholesale.market;

import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.NetworkInterface;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Collections;
import java.util.Iterator;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

@CapacitorPlugin(name = "LanBridge")
public class LanBridgePlugin extends Plugin {
    private static final int MAX_BODY = 8 * 1024 * 1024;
    private final ExecutorService workers = Executors.newFixedThreadPool(8);
    private final Map<String, CompletableFuture<JSObject>> pending = new ConcurrentHashMap<>();
    private volatile ServerSocket server;
    private volatile boolean running = false;

    @PluginMethod
    public void startServer(PluginCall call) {
        try {
            if (server == null || server.isClosed()) {
                int port = call.getInt("port", 38765);
                ServerSocket socket = new ServerSocket(port, 32, InetAddress.getByName("0.0.0.0"));
                socket.setReuseAddress(true);
                server = socket;
                running = true;
                Thread acceptor = new Thread(() -> acceptLoop(socket), "wholesale-lan-accept");
                acceptor.setDaemon(true);
                acceptor.start();
            }
            JSObject result = new JSObject();
            result.put("port", server.getLocalPort());
            result.put("addresses", getLocalAddresses());
            call.resolve(result);
        } catch (Exception error) {
            call.reject("تعذر تشغيل خادم الشبكة المحلية: " + error.getMessage(), null, error);
        }
    }

    @PluginMethod
    public void stopServer(PluginCall call) {
        running = false;
        try { if (server != null) server.close(); } catch (Exception ignored) {}
        for (CompletableFuture<JSObject> future : pending.values()) future.complete(new JSObject());
        pending.clear();
        server = null;
        call.resolve();
    }

    @PluginMethod
    public void respond(PluginCall call) {
        String requestId = call.getString("requestId", "");
        CompletableFuture<JSObject> future = pending.remove(requestId);
        if (future == null) {
            call.reject("انتهت مهلة طلب الجهاز.");
            return;
        }
        JSObject response = new JSObject();
        response.put("status", call.getInt("status", 200));
        response.put("body", call.getString("body", "{}"));
        future.complete(response);
        call.resolve();
    }

    @PluginMethod
    public void request(PluginCall call) {
        workers.execute(() -> {
            HttpURLConnection connection = null;
            try {
                URL url = new URL(call.getString("url"));
                connection = (HttpURLConnection) url.openConnection();
                connection.setRequestMethod(call.getString("method", "POST"));
                connection.setConnectTimeout(10000);
                connection.setReadTimeout(20000);
                connection.setUseCaches(false);
                JSObject headers = call.getObject("headers");
                if (headers != null) {
                    Iterator<String> keys = headers.keys();
                    while (keys.hasNext()) {
                        String key = keys.next();
                        connection.setRequestProperty(key, headers.getString(key));
                    }
                }
                String body = call.getString("body", "");
                if (!body.isEmpty()) {
                    connection.setDoOutput(true);
                    byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
                    connection.setRequestProperty("Content-Type", "application/json; charset=utf-8");
                    connection.setFixedLengthStreamingMode(bytes.length);
                    try (OutputStream output = connection.getOutputStream()) { output.write(bytes); }
                }
                int status = connection.getResponseCode();
                InputStream input = status >= 400 ? connection.getErrorStream() : connection.getInputStream();
                String responseBody = input == null ? "" : readText(input, MAX_BODY);
                JSObject result = new JSObject();
                result.put("status", status);
                result.put("body", responseBody);
                call.resolve(result);
            } catch (Exception error) {
                call.reject("تعذر الاتصال بالجهاز على الشبكة المحلية: " + error.getMessage(), null, error);
            } finally {
                if (connection != null) connection.disconnect();
            }
        });
    }

    private void acceptLoop(ServerSocket socket) {
        while (running && !socket.isClosed()) {
            try {
                Socket client = socket.accept();
                client.setSoTimeout(20000);
                workers.execute(() -> handleClient(client));
            } catch (Exception error) {
                if (running) android.util.Log.w("LanBridge", "LAN accept failed", error);
            }
        }
    }

    private void handleClient(Socket client) {
        String requestId = null;
        try (Socket socket = client) {
            InputStream input = socket.getInputStream();
            ByteArrayOutputStream headerBytes = new ByteArrayOutputStream();
            int matched = 0;
            while (headerBytes.size() < 16384) {
                int value = input.read();
                if (value < 0) throw new IllegalArgumentException("انتهى اتصال الجهاز قبل اكتمال الطلب.");
                headerBytes.write(value);
                if ((matched == 0 || matched == 2) && value == 13) matched++;
                else if ((matched == 1 || matched == 3) && value == 10) matched++;
                else matched = value == 13 ? 1 : 0;
                if (matched == 4) break;
            }
            if (matched != 4) throw new IllegalArgumentException("ترويسة HTTP غير صالحة.");
            String headerText = new String(headerBytes.toByteArray(), StandardCharsets.US_ASCII);
            String[] lines = headerText.split("\\r\\n");
            String[] first = lines[0].split(" ");
            if (first.length < 2) throw new IllegalArgumentException("طلب HTTP غير صالح.");
            String method = first[0];
            String path = first[1];
            JSObject headers = new JSObject();
            int contentLength = 0;
            for (int i = 1; i < lines.length; i++) {
                int colon = lines[i].indexOf(':');
                if (colon > 0) {
                    String key = lines[i].substring(0, colon).trim().toLowerCase();
                    String value = lines[i].substring(colon + 1).trim();
                    headers.put(key, value);
                    if ("content-length".equals(key)) contentLength = Integer.parseInt(value);
                }
            }
            if (contentLength < 0 || contentLength > MAX_BODY) throw new IllegalArgumentException("حجم الطلب أكبر من الحد المسموح.");
            byte[] bodyBytes = new byte[contentLength];
            int offset = 0;
            while (offset < contentLength) {
                int count = input.read(bodyBytes, offset, contentLength - offset);
                if (count < 0) throw new IllegalArgumentException("جسم الطلب غير مكتمل.");
                offset += count;
            }
            String body = new String(bodyBytes, StandardCharsets.UTF_8);
            requestId = UUID.randomUUID().toString();
            CompletableFuture<JSObject> future = new CompletableFuture<>();
            pending.put(requestId, future);
            JSObject event = new JSObject();
            event.put("id", requestId);
            event.put("method", method);
            event.put("path", path);
            event.put("headers", headers);
            event.put("body", body);
            notifyListeners("httpRequest", event);
            JSObject response = future.get(20, TimeUnit.SECONDS);
            int status = response.optInt("status", 200);
            String responseBody = response.optString("body", "{}");
            byte[] output = responseBody.getBytes(StandardCharsets.UTF_8);
            OutputStream out = socket.getOutputStream();
            String responseHeaders = "HTTP/1.1 " + status + " " + (status == 200 ? "OK" : "Bad Request") + "\r\n"
                + "Content-Type: application/json; charset=utf-8\r\n"
                + "Content-Length: " + output.length + "\r\n"
                + "Connection: close\r\n\r\n";
            out.write(responseHeaders.getBytes(StandardCharsets.US_ASCII));
            out.write(output);
            out.flush();
        } catch (Exception error) {
            android.util.Log.w("LanBridge", "LAN request failed", error);
        } finally {
            if (requestId != null) pending.remove(requestId);
        }
    }

    private JSArray getLocalAddresses() {
        JSArray result = new JSArray();
        try {
            java.util.Enumeration<NetworkInterface> interfaces = NetworkInterface.getNetworkInterfaces();
            for (NetworkInterface network : Collections.list(interfaces)) {
                if (!network.isUp() || network.isLoopback()) continue;
                for (InetAddress address : Collections.list(network.getInetAddresses())) {
                    if (address instanceof Inet4Address && address.isSiteLocalAddress()) result.put(address.getHostAddress());
                }
            }
        } catch (Exception error) {
            android.util.Log.w("LanBridge", "Cannot read local IP addresses", error);
        }
        return result;
    }

    private String readText(InputStream input, int limit) throws Exception {
        try (InputStream stream = input; ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[8192];
            int total = 0;
            int count;
            while ((count = stream.read(buffer)) != -1) {
                total += count;
                if (total > limit) throw new IllegalArgumentException("استجابة الجهاز أكبر من الحد المسموح.");
                output.write(buffer, 0, count);
            }
            return output.toString("UTF-8");
        }
    }

    @Override
    protected void handleOnDestroy() {
        running = false;
        try { if (server != null) server.close(); } catch (Exception ignored) {}
        workers.shutdownNow();
        super.handleOnDestroy();
    }
}
