package com.limelight;

import android.graphics.Color;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;

import com.limelight.nvstream.http.LimelightCryptoProvider;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.IOException;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.security.GeneralSecurityException;
import java.security.cert.CertificateException;

import javax.net.ssl.SSLException;

/** Windows-side observations from the companion service attached to this paired stream host. */
final class LinkDeskHostStatus {
    private final String host;
    private final int port;
    private final byte[] pairedDer;
    private final LimelightCryptoProvider identity;

    LinkDeskHostStatus(String host, int streamPort, byte[] pairedDer, LimelightCryptoProvider identity) {
        this.host = host;
        this.port = streamPort > 0 && streamPort <= 65535 - 32 ? streamPort + 32 : 0;
        this.pairedDer = pairedDer == null ? null : pairedDer.clone();
        this.identity = identity;
    }

    void attach(LinearLayout body) {
        Button query = new Button(body.getContext());
        query.setAllCaps(false);
        query.setText("查询 Windows 主机");
        body.addView(query);
        TextView result = new TextView(body.getContext());
        result.setTextColor(Color.WHITE);
        result.setTextSize(14);
        body.addView(result);
        if (host == null || host.isEmpty() || port == 0 || pairedDer == null || pairedDer.length == 0) {
            query.setEnabled(false);
            result.setText("缺少已配对的主机地址或证书，无法查询。");
            return;
        }
        result.setText("可查询轻连 Windows 端的主屏、服务与 Tailscale 路径。");
        Page page = new Page(query, result);
        query.setOnClickListener(v -> page.start());
        query.addOnAttachStateChangeListener(page);
    }

    private final class Page implements View.OnAttachStateChangeListener {
        final Button button;
        final TextView result;
        final Handler main = new Handler(Looper.getMainLooper());
        Socket pending;
        final Runnable timeout = () -> finish("Windows 主机查询超时。");

        Page(Button button, TextView result) {
            this.button = button;
            this.result = result;
        }

        void start() {
            if (pending != null) return;
            Socket socket = new Socket();
            pending = socket;
            result.setText("正在查询 Windows 主机…");
            button.setEnabled(false);
            main.postDelayed(timeout, 12000);
            new Thread(() -> {
                String message;
                try (Socket tcp = socket) {
                    message = format(LinkDeskHostStatusClient.query(tcp, host, port, pairedDer, identity));
                } catch (SocketTimeoutException e) {
                    message = "Windows 主机查询超时。";
                } catch (SSLException | CertificateException e) {
                    message = "双向证书验证失败，请检查主机证书与客户端配对。";
                } catch (GeneralSecurityException e) {
                    message = "无法使用本次串流的配对身份。";
                } catch (JSONException e) {
                    message = "Windows 主机返回了不支持的状态数据。";
                } catch (IOException e) {
                    message = "未能取得主机状态，请确认轻连 Windows 端已开启状态查询。";
                } catch (RuntimeException e) {
                    message = "此设备暂时无法查询主机状态。";
                }
                final String completed = message;
                main.post(() -> { if (pending == socket) finish(completed); });
            }, "LinkDesk host status").start();
        }

        void finish(String message) {
            main.removeCallbacks(timeout);
            if (pending != null) {
                try { pending.close(); } catch (IOException ignored) {}
                pending = null;
            }
            if (message != null && button.isAttachedToWindow()) {
                button.setEnabled(true);
                result.setText(message);
            }
        }

        public void onViewDetachedFromWindow(View v) { finish(null); }
        public void onViewAttachedToWindow(View v) {}
    }

    static String format(String json) throws JSONException {
        JSONObject response = new JSONObject(json);
        if (response.getInt("version") != 1) throw new JSONException("Unsupported protocol");
        if ("not_authorized".equals(response.optString("error"))) return "此客户端未获 Windows 主机状态查询授权。";
        JSONArray caps = response.getJSONArray("capabilities");
        boolean readStatus = false;
        for (int i = 0; i < caps.length(); i++) if ("readStatus".equals(caps.optString(i))) readStatus = true;
        if (!readStatus) throw new JSONException("Missing readStatus");
        JSONObject snapshot = response.getJSONObject("status");
        if (snapshot.getInt("schemaVersion") != 1) throw new JSONException("Unsupported snapshot");
        JSONObject sunshine = snapshot.getJSONObject("sunshine");
        JSONObject tail = snapshot.getJSONObject("tailscale");
        JSONObject status = tail.getJSONObject("status");
        JSONObject path = status.getJSONObject("path");
        String kind = "available".equals(path.optString("state")) ? path.optString("kind") : "";
        String route;
        switch (kind) {
            case "direct": route = "直连"; break;
            case "derp": route = "DERP 中继"; break;
            case "peer-relay": route = "对等节点中继"; break;
            default: route = "暂无数据（" + describe(field(path, "reason")) + "）";
        }
        return "Windows 主机\n采集时间（UTC）  " + snapshot.getString("observedUtc") +
                "\n主屏  " + primaryDisplay(snapshot.getJSONObject("displays")) +
                "\nSunshine 服务  " + describe(field(sunshine, "service")) +
                " · 进程  " + describe(field(sunshine, "process")) +
                "\nTailscale 服务  " + describe(field(tail, "service")) +
                " · 后端  " + describe(field(status, "backend")) +
                "\nTailscale 路径  " + route;
    }

    private static String primaryDisplay(JSONObject displays) throws JSONException {
        if (!"available".equals(displays.optString("state"))) return "暂无数据";
        JSONArray items = displays.getJSONArray("items");
        for (int i = 0; i < items.length(); i++) {
            JSONObject display = items.getJSONObject(i);
            if (!display.optBoolean("primary")) continue;
            String name = field(display, display.isNull("model") ? "source" : "model");
            if (!display.isNull("width") && !display.isNull("height")) {
                name += " · " + display.getInt("width") + " × " + display.getInt("height");
            }
            if (!display.isNull("refreshHz")) name += " · " + field(display, "refreshHz") + " Hz";
            return name;
        }
        return "主机未识别主屏";
    }

    private static String field(JSONObject value, String name) {
        return value.isNull(name) ? "暂无数据" : value.optString(name);
    }

    private static String describe(String value) {
        switch (value) {
            case "Running": case "running": return "运行中";
            case "Stopped": return "已停止";
            case "Starting": case "StartPending": return "正在启动";
            case "not_installed": return "未安装";
            case "not_observed": return "未观察到";
            case "unavailable": return "暂无数据";
            case "NeedsLogin": return "需要登录";
            case "NeedsMachineAuth": return "需要批准设备";
            case "peer_not_found": return "未找到此对端";
            case "peer_offline": return "对端离线";
            case "backend_not_running": return "后端未运行";
            case "no_active_path": return "当前没有活跃路径";
            case "peer_not_requested": return "未指定对端";
            case "peer_list_unavailable": return "无法读取对端列表";
            case "peer_online_unknown": return "对端在线状态未知";
            case "ambiguous_peer": return "存在多个匹配对端";
            case "path_fields_unavailable": return "路径信息不足";
            case "cli_not_found": return "未找到 Tailscale 命令行工具";
            case "cli_timeout": return "Tailscale 状态查询超时";
            case "cli_failed": case "status_unreadable": return "无法读取 Tailscale 状态";
            default: return value;
        }
    }
}
