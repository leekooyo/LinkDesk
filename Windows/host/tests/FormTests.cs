using System;
using System.Drawing;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;

internal static class FormTests
{
    [STAThread]
    public static int Main()
    {
        Application.EnableVisualStyles();
        using (var form = new HostForm()) {
            form.StartPosition = FormStartPosition.Manual;
            form.Location = new Point(-30000, -30000);
            form.ShowInTaskbar = false;
            bool passed = false;
            form.Shown += async (s, e) => {
                var layout = (TableLayoutPanel)form.Controls[0];
                var services = layout.Controls.OfType<Label>().First(l => l.Text.Contains("状态") || l.Text.Contains("Sunshine"));
                var list = layout.Controls.OfType<ListView>().Single();
                var until = DateTime.UtcNow.AddSeconds(15);
                while (!services.Text.Contains("Sunshine") && DateTime.UtcNow < until) await Task.Delay(100);
                passed = services.Text.Contains("Tailscale") && list.Items.Count > 0;
                form.Close();
            };
            Application.Run(form);
            Console.WriteLine(passed ? "PASS host form loaded services and active display" : "FAIL host form data");
            return passed ? 0 : 1;
        }
    }
}
