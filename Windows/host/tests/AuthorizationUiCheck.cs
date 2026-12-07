using System;
using System.Drawing;
using System.Linq;
using System.IO;
using System.Collections.Generic;
using System.Reflection;
using System.Net;
using System.Net.Sockets;
using System.Windows.Forms;

class AuthorizationUiCheck
{
    static IEnumerable<Control> Children(Control parent)
    {
        foreach (Control c in parent.Controls) { yield return c; foreach(var child in Children(c)) yield return child; }
    }
    static T Field<T>(Form f, string name)
    {
        return (T)typeof(AuthorizationForm).GetField(name, BindingFlags.NonPublic | BindingFlags.Instance).GetValue(f);
    }
    static void Check(bool condition, string message) { if (!condition) throw new Exception(message); }
    [STAThread]
    public static int Main(string[] args)
    {
        Application.EnableVisualStyles();
        using (var main = new HostForm()) {
            Check(Children(main).OfType<Button>().Any(b => b.Text.Contains("配对设备授权")), "main entrance");
        }
        bool passed = false;
        using (var f = new AuthorizationForm()) {
            f.ShowInTaskbar = false;
            f.StartPosition = FormStartPosition.Manual;
            f.Location = new Point(-30000, -30000);
            typeof(AuthorizationForm).GetField("baseGrants", BindingFlags.NonPublic | BindingFlags.Instance).SetValue(f, args[1]);
            f.Shown += (s,e) => {
                try {
                    Field<TextBox>(f,"state").Text = args[0];
                    var list = Field<ListView>(f,"devices");
                    var refresh = Children(f).OfType<Button>().Single(b=>b.Text=="刷新设备");
                    refresh.PerformClick();
                    Check(list.Items.Count==2, "list");
                    list.Items[0].Selected = true;
                    Application.DoEvents();
                    Check(Field<Button>(f,"grant").Enabled, "selected grant");
                    Field<Button>(f,"grant").PerformClick();
                    Check(list.Items[0].SubItems[1].Text=="已授权", "grant");
                    list.Items[0].Selected = true;
                    Application.DoEvents();
                    Field<Button>(f,"revoke").PerformClick();
                    Check(list.Items[0].SubItems[1].Text=="未授权", "revoke");
                    var start = Field<Button>(f,"start");
                    Check(start.Text=="开启查询", "default off");
                    var temp = new TcpListener(IPAddress.Loopback,0);
                    temp.Start();
                    int port = ((IPEndPoint)temp.LocalEndpoint).Port;
                    temp.Stop();
                    Field<TextBox>(f,"cert").Text = args[2];
                    Field<TextBox>(f,"key").Text = args[3];
                    Field<NumericUpDown>(f,"basePort").Value = port - 32;
                    start.PerformClick();
                    Check(start.Text=="关闭查询", "start "+Field<Label>(f,"status").Text);
                    using (var client = new TcpClient()) client.Connect(IPAddress.Loopback,port);
                    start.PerformClick();
                    Check(start.Text=="开启查询", "stop");
                    passed = true;
                }
                catch(Exception ex) { Console.Error.WriteLine(ex.Message); }
                finally { f.Close(); }
            };
            Application.Run(f);
        }
        if (passed) Console.WriteLine("PASS real WinForms entrance, list, grant, revoke and loopback listener start/stop");
        return passed ? 0 : 1;
    }
}
