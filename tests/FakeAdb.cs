// 測試用：以資料夾模擬車機，讓 Windows 安裝流程可在沒有車輛的環境完整執行。
using System; using System.IO; using System.Linq; using System.Security.Cryptography; using System.Text; using System.Collections.Generic;
static class FakeAdb {
    static string R = Environment.GetEnvironmentVariable("FAKE_CAR");
    static string P(string p) { return Path.Combine(R, p.TrimStart('/').Replace('/', '\\')); }
    static string Sha(string f) { using (var h = SHA256.Create()) using (var s = File.OpenRead(f)) return BitConverter.ToString(h.ComputeHash(s)).Replace("-", "").ToLower(); }
    static int Main(string[] a) {
        Console.OutputEncoding = new UTF8Encoding(false);
        var l = a.ToList(); string ser = Environment.GetEnvironmentVariable("ANDROID_SERIAL");
        if (l.Count > 1 && l[0] == "-s") { ser = l[1]; l.RemoveRange(0, 2); }
        string S = "/data/local/tmp/n7stage", c = l.Count > 1 ? string.Join(" ", l.Skip(1)) : "", started = P("started");
        if (l[0] == "get-state") { Console.WriteLine("device"); return 0; }
        if (l[0] == "devices") { Console.Write("List of devices attached\nPHONE1\tdevice\nCAR1\tdevice\n\n"); return 0; }
        if (l[0] == "push") { Directory.CreateDirectory(Path.GetDirectoryName(P(l[2]))); File.Copy(l[1], P(l[2]), true); File.AppendAllText(P("pushed"), l[2] + "\n"); Console.Error.WriteLine("1 file pushed"); return 0; }
        if (l[0] != "shell") return 0;
        if (c.Contains("ro.product.model")) Console.WriteLine(ser == "CAR1" ? "HA200" : "Pixel");
        else if (c == "su 0 id") Console.WriteLine("uid=0(root)");
        else if (c.Contains("ro.adb.secure")) Console.WriteLine("0");
        else if (c.Contains("pm list users")) Console.WriteLine("  UserInfo{10:Driver:13} running");
        else if (c.Contains("0x11400400")) Console.WriteLine("int32Values: [" + (Environment.GetEnvironmentVariable("FAKE_GEAR") ?? "4") + "]");
        else if (c.Contains("n7mod/version")) Console.WriteLine(Environment.GetEnvironmentVariable("FAKE_VER") ?? "");
        else if (c.StartsWith("df -k")) Console.WriteLine("/dev/x 90000000 100 80000000 1% /data");
        else if (c.StartsWith("sh " + S + "/.mk.sh")) { foreach (var x in File.ReadAllLines(P(S + "/.mk.sh"))) if (x.StartsWith("mkdir -p ")) Directory.CreateDirectory(P(x.Substring(9))); File.Delete(P(S + "/.mk.sh")); }
        else if (c.Contains("sha256sum")) { var d = P(S); if (Directory.Exists(d)) foreach (var f in Directory.GetFiles(d, "*", SearchOption.AllDirectories)) Console.WriteLine(Sha(f) + "  ./" + f.Substring(d.Length + 1).Replace('\\', '/')); }
        else if (c.Contains("--check-stage")) { int bad = File.ReadAllLines(P(S + "/payload.sha256")).Count(x => { var p = x.Split(new[] { ' ' }, 2); return !File.Exists(P(S + "/" + p[1])) || Sha(P(S + "/" + p[1])) != p[0]; }); Console.WriteLine("N7STAGE " + (bad == 0 ? "ok 0" : "bad " + bad)); }
        else if (c.Contains("--status")) { if (!File.Exists(started)) Console.WriteLine("N7STATUS none"); else { int n = int.Parse(File.ReadAllText(started)); File.WriteAllText(started, (n + 1).ToString()); Console.WriteLine(n < 2 ? "N7STATUS run 3/9 安裝檔案" : "N7STATUS ok 1.0.3"); } }
        else if (c.Contains("setsid")) File.WriteAllText(started, "0");
        return 0;
    }
}
