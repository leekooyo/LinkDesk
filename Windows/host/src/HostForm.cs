using System;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;

internal sealed class HostForm : Form
{
    private readonly TextBox peer = new TextBox { Width = 230 };
    private readonly Button refresh = new Button { Text = "刷新", AutoSize = true };
    private readonly Label services = new Label { AutoSize = true, MaximumSize = new Size(780, 0) };
    private readonly ListView monitors = new ListView { Dock = DockStyle.Fill, View = View.Details, FullRowSelect = true };

    public HostForm()
    {
        Text = "轻连 · Windows 被控端";
        Font = new Font("Microsoft YaHei UI", 10);
        ClientSize = new Size(760, 380);
        MinimumSize = new Size(620, 330);
        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(16), ColumnCount = 1, RowCount = 4 };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        for (int i = 0; i < 3; i++) layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        var controls = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true };
        controls.Controls.Add(new Label { Text = "Tailscale 对端（可留空）", AutoSize = true, Margin = new Padding(0, 6, 3, 0) });
        controls.Controls.Add(peer);
        controls.Controls.Add(refresh);
        var authorization = new Button { Text = "配对设备授权…", AutoSize = true };
        authorization.Click += (s, e) => { using (var manager = new AuthorizationForm()) manager.ShowDialog(this); };
        controls.Controls.Add(authorization);
        layout.Controls.Add(controls, 0, 0);
        layout.Controls.Add(services, 0, 1);
        layout.Controls.Add(new Label { Text = "活动显示器", Margin = new Padding(0, 14, 0, 4), AutoSize = true }, 0, 2);
        monitors.Columns.Add("显示源", 130);
        monitors.Columns.Add("型号", 180);
        monitors.Columns.Add("主屏", 65);
        monitors.Columns.Add("桌面分辨率", 135);
        monitors.Columns.Add("刷新率", 110);
        layout.Controls.Add(monitors, 0, 3);
        Controls.Add(layout);
        AcceptButton = refresh;
        Shown += async (s, e) => await RefreshData();
        refresh.Click += async (s, e) => await RefreshData();
    }

    private static string DescribePath(dynamic path)
    {
        if (path.state == "available") {
            switch ((string)path.kind) {
                case "direct": return "直连";
                case "derp": return "DERP 中继";
                case "peer-relay": return "对端中继";
            }
        }
        switch ((string)path.reason) {
            case "peer_not_requested": return "未指定对端";
            case "peer_offline": return "对端离线";
            case "no_active_path": return "当前无活动路径";
            case "ambiguous_peer": return "匹配多个对端";
            case "peer_not_found": return "未找到对端";
            default: return "不可用（" + path.reason + "）";
        }
    }

    private async Task RefreshData()
    {
        refresh.Enabled = false;
        services.Text = "正在读取本机状态…";
        string selector = peer.Text.Trim();
        try {
            dynamic snap = await Task.Run(() => Program.Snapshot(selector.Length == 0 ? null : selector));
            if (IsDisposed) return;
            dynamic tail = snap.tailscale.status;
            string backend = tail.state == "available" ? tail.backend : "不可用（" + tail.reason + "）";
            services.Text = "Sunshine   服务 " + snap.sunshine.service + "   进程 " + snap.sunshine.process
                + "\r\nTailscale   服务 " + snap.tailscale.service + "   后端 " + backend
                + "\r\n对端路径   " + DescribePath(tail.path);
            monitors.Items.Clear();
            if (snap.displays.state == "unavailable")
                services.Text += "\r\n显示器查询不可用（Win32 " + snap.displays.win32Error + "）";
            foreach (dynamic m in snap.displays.items) {
                monitors.Items.Add(new ListViewItem(new string[] {
                    m.source ?? "未知", m.model ?? "未知", m.primary == null ? "未知" : (m.primary ? "是" : "否"),
                    m.width == null ? "未知" : m.width + " × " + m.height,
                    m.refreshHz == null ? "未知" : m.refreshHz + " Hz"
                }));
            }
        } finally {
            if (!IsDisposed) refresh.Enabled = true;
        }
    }
}
