using System;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Windows.Forms;

internal sealed class AuthorizationForm : Form
{
    private readonly TextBox state = new TextBox(), cert = new TextBox(), key = new TextBox();
    private readonly ComboBox bind = new ComboBox { Width = 165 };
    private readonly NumericUpDown basePort = new NumericUpDown { Minimum = 1, Maximum = 65503, Value = 47989, Width = 80 };
    private readonly ListView devices = new ListView { View = View.Details, FullRowSelect = true, MultiSelect = false, HideSelection = false, Dock = DockStyle.Fill };
    private readonly Button start = new Button { AutoSize = true, Text = "开启查询" };
    private readonly Button grant = new Button { AutoSize = true, Text = "授权所选设备" };
    private readonly Button revoke = new Button { AutoSize = true, Text = "撤销授权" };
    private readonly Label status = new Label { Text = "查询已关闭。选择本机 Sunshine 配对文件以查看设备。", AutoSize = true };
    private readonly TableLayoutPanel fields = new TableLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, ColumnCount = 3, RowCount = 4 };
    private readonly string baseGrants = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "LinkDesk", "Authorization", "grants");
    private CapabilityServer server;

    internal AuthorizationForm()
    {
        Text = "轻连 · 配对设备授权";
        Font = new Font("Microsoft YaHei UI", 10);
        ClientSize = new Size(840, 490);
        MinimumSize = new Size(650, 450);
        StartPosition = FormStartPosition.CenterParent;
        var box = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(12), RowCount = 5, ColumnCount = 1 };
        box.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        box.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        box.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        box.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        box.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        box.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        Controls.Add(box);
        fields.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        fields.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        fields.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        FileField(0, "Sunshine 配对文件", state, "Sunshine 配置 (*.json)|*.json|全部文件 (*.*)|*.*");
        FileField(1, "主机证书", cert, "证书 (*.pem;*.crt)|*.pem;*.crt|全部文件 (*.*)|*.*");
        FileField(2, "主机密钥", key, "密钥 (*.pem;*.key)|*.pem;*.key|全部文件 (*.*)|*.*");
        var endpoint = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill };
        var portLabel = new Label { AutoSize = true, Margin = new Padding(6) };
        bind.Items.Add(IPAddress.Loopback.ToString());
        try {
            foreach (var nic in NetworkInterface.GetAllNetworkInterfaces().Where(n => n.OperationalStatus == OperationalStatus.Up))
                foreach (var ip in nic.GetIPProperties().UnicastAddresses.Select(a => a.Address))
                    if (ip.AddressFamily == AddressFamily.InterNetwork && !bind.Items.Contains(ip.ToString()))
                        bind.Items.Add(ip.ToString());
        } catch (NetworkInformationException) { }
        bind.SelectedIndex = 0;
        endpoint.Controls.Add(bind);
        endpoint.Controls.Add(new Label { AutoSize = true, Margin = new Padding(6), Text = "Sunshine 基准端口" });
        endpoint.Controls.Add(basePort);
        endpoint.Controls.Add(portLabel);
        portLabel.Text = "查询端口 " + (basePort.Value + 32);
        basePort.ValueChanged += (s, e) => portLabel.Text = "查询端口 " + (basePort.Value + 32);
        fields.Controls.Add(new Label { AutoSize = true, Margin = new Padding(4, 8, 4, 4), Text = "绑定地址" }, 0, 3);
        fields.Controls.Add(endpoint, 1, 3);
        fields.SetColumnSpan(endpoint, 2);
        box.Controls.Add(fields, 0, 0);
        box.Controls.Add(new Label { Text = "已启用的 Sunshine 配对设备", AutoSize = true, Margin = new Padding(3, 10, 3, 4) }, 0, 1);
        devices.Columns.Add("设备名称", 150);
        devices.Columns.Add("授权", 75);
        devices.Columns.Add("客户端证书 SHA256", 550);
        box.Controls.Add(devices, 0, 2);
        var buttons = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true };
        var refresh = new Button { Text = "刷新设备", AutoSize = true };
        buttons.Controls.AddRange(new Control[] { refresh, grant, revoke, start });
        box.Controls.Add(buttons, 0, 3);
        box.Controls.Add(status, 0, 4);
        refresh.Click += (s, e) => Run(RefreshDevices);
        grant.Click += (s, e) => Run(() => Change(true));
        revoke.Click += (s, e) => Run(() => Change(false));
        start.Click += (s, e) => Run(Toggle);
        state.TextChanged += (s, e) => { devices.Items.Clear(); UpdateActions(); };
        devices.SelectedIndexChanged += (s, e) => UpdateActions();
        FormClosed += (s, e) => StopServer();
        UpdateActions();
    }

    private void FileField(int row, string label, TextBox value, string filter)
    {
        fields.Controls.Add(new Label { Text = label, AutoSize = true, Margin = new Padding(4, 7, 4, 4) }, 0, row);
        value.Dock = DockStyle.Fill;
        fields.Controls.Add(value, 1, row);
        var pick = new Button { Text = "选择…", AutoSize = true };
        fields.Controls.Add(pick, 2, row);
        pick.Click += (s, e) => {
            using (var dialog = new OpenFileDialog { Title = label, Filter = filter, CheckFileExists = true, RestoreDirectory = true }) {
                if (dialog.ShowDialog(this) != DialogResult.OK) return;
                value.Text = dialog.FileName;
                if (value == state) {
                    string folder = Path.GetDirectoryName(value.Text);
                    cert.Text = Nearby(folder, "credentials/cacert.pem", "cert.pem");
                    key.Text = Nearby(folder, "credentials/cakey.pem", "key.pem");
                    Run(RefreshDevices);
                }
            }
        };
    }

    private static string Nearby(string folder, params string[] candidates)
    {
        return candidates.Select(p => Path.Combine(folder, p)).FirstOrDefault(File.Exists) ?? "";
    }

    private void Run(Action action)
    {
        try { action(); }
        catch (Exception ex) {
            status.Text = "操作失败（" + ex.GetType().Name + "）。请核对本机文件、设备指纹与绑定地址。";
        }
    }

    private void RefreshDevices()
    {
        devices.Items.Clear();
        UpdateActions();
        string grantedPath = HostAuthorization.ScopedGrantsPath(state.Text, baseGrants);
        foreach (var device in HostAuthorization.Devices(state.Text)) {
            bool granted = HostAuthorization.IsGranted(grantedPath, device.Thumbprint);
            devices.Items.Add(new ListViewItem(new[] { device.Name, granted ? "已授权" : "未授权", device.Thumbprint }) { Tag = granted });
        }
        status.Text = ServerStatus() + "  已启用配对设备：" + devices.Items.Count;
    }

    private string ServerStatus()
    {
        return server == null ? "查询已关闭。" : "正在监听 " + bind.Text + "，端口 " + (basePort.Value + 32) + "。关闭本窗口时停止查询。";
    }

    private void UpdateActions()
    {
        var selected = devices.SelectedItems.Count > 0 ? devices.SelectedItems[0] : null;
        grant.Enabled = selected != null && !(bool)selected.Tag;
        revoke.Enabled = selected != null && (bool)selected.Tag;
    }

    private void Change(bool allow)
    {
        if (devices.SelectedItems.Count != 1) return;
        string thumbprint = devices.SelectedItems[0].SubItems[2].Text;
        HostAuthorization.Change(state.Text, baseGrants, thumbprint, allow);
        RefreshDevices();
        status.Text = ServerStatus() + (allow ? "  已授权 " : "  已撤销 ") + thumbprint;
    }

    private void StopServer()
    {
        if (server == null) return;
        server.Dispose();
        server = null;
    }

    private void Toggle()
    {
        if (server == null) {
            IPAddress address;
            if (!IPAddress.TryParse(bind.Text, out address)) throw new ArgumentException();
            string statePath = HostAuthorization.LocalPath(state.Text);
            string grants = HostAuthorization.ScopedGrantsPath(statePath, baseGrants);
            var candidate = new CapabilityServer(statePath, HostAuthorization.LocalPath(cert.Text), HostAuthorization.LocalPath(key.Text),
                                                 grants, address, (int)basePort.Value + 32);
            try { candidate.Start(); } catch { candidate.Dispose(); throw; }
            server = candidate;
        } else StopServer();
        fields.Enabled = server == null;
        start.Text = server == null ? "开启查询" : "关闭查询";
        status.Text = ServerStatus();
    }
}
