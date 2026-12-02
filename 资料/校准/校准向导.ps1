# 游戏麦克风校准向导（设计参考 §24 的两次法）。双击同一文件夹里的“开始校准.cmd”运行。
# 它只做这几件事：放粉红噪声、看麦克风电平、提示每一步、倒计时、最后（可选）用 CubeProgrammer 只读校准值。
# 校准本身由麦克风固件完成，这个脚本不往麦克风里写任何东西，也不保存录音。
param([switch]$Sim, [string]$TestOut = '')
$ErrorActionPreference = 'Stop'
trap { Add-Type -AssemblyName System.Windows.Forms; [void][System.Windows.Forms.MessageBox]::Show("$_", '校准向导出错'); break }

$code = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace MicCal {

// ---------------------------------------------------------------- Windows 音频接口（WASAPI）
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] public class MMDeviceEnumeratorCom { }

[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IMMDeviceEnumerator {
    [PreserveSig] int EnumAudioEndpoints(int flow, int mask, out IMMDeviceCollection col);
    [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IMMDevice dev);
    [PreserveSig] int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IMMDevice dev);
}
[ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IMMDeviceCollection {
    [PreserveSig] int GetCount(out uint n);
    [PreserveSig] int Item(uint i, out IMMDevice dev);
}
[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IMMDevice {
    [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
    [PreserveSig] int OpenPropertyStore(int access, out IPropertyStore ps);
    [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
}
[StructLayout(LayoutKind.Sequential)] public struct PKey { public Guid fmt; public int pid; }
[ComImport, Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IPropertyStore {
    [PreserveSig] int GetCount(out uint n);
    [PreserveSig] int GetAt(uint i, out PKey k);
    [PreserveSig] int GetValue(ref PKey k, IntPtr pv);
}
[ComImport, Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IAudioClient {
    [PreserveSig] int Initialize(int share, uint flags, long bufDur, long period, IntPtr fmt, IntPtr session);
    [PreserveSig] int GetBufferSize(out uint frames);
    [PreserveSig] int GetStreamLatency(out long lat);
    [PreserveSig] int GetCurrentPadding(out uint pad);
    [PreserveSig] int IsFormatSupported(int share, IntPtr fmt, out IntPtr closest);
    [PreserveSig] int GetMixFormat(out IntPtr fmt);
    [PreserveSig] int GetDevicePeriod(out long def, out long min);
    [PreserveSig] int Start();
    [PreserveSig] int Stop();
    [PreserveSig] int Reset();
    [PreserveSig] int SetEventHandle(IntPtr h);
    [PreserveSig] int GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o);
}
[ComImport, Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IAudioCaptureClient {
    [PreserveSig] int GetBuffer(out IntPtr data, out uint frames, out uint flags, out ulong devPos, out ulong qpc);
    [PreserveSig] int ReleaseBuffer(uint frames);
    [PreserveSig] int GetNextPacketSize(out uint frames);
}
[ComImport, Guid("F294ACFC-3146-4483-A7BF-ADDCA7C260E2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IAudioRenderClient {
    [PreserveSig] int GetBuffer(uint frames, out IntPtr data);
    [PreserveSig] int ReleaseBuffer(uint frames, uint flags);
}
[ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IAudioEndpointVolume {
    [PreserveSig] int A(); [PreserveSig] int B(); [PreserveSig] int C(); [PreserveSig] int D(); [PreserveSig] int E();
    [PreserveSig] int GetMasterVolumeLevel(out float db);
}

public class Dev {
    public string Id, Name, Path, Serial;
    public override string ToString() { return Name; }
}

public static class Audio {
    public static Guid IID_Client = new Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2");
    public static Guid IID_Capture = new Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317");
    public static Guid IID_Render = new Guid("F294ACFC-3146-4483-A7BF-ADDCA7C260E2");
    public static Guid IID_Vol = new Guid("5CDF2C82-841E-4546-9722-0CF74078229A");

    static string Prop(IMMDevice d, string fmt, int pid) {
        IPropertyStore ps;
        if (d.OpenPropertyStore(0, out ps) < 0) return "";
        PKey k; k.fmt = new Guid(fmt); k.pid = pid;
        IntPtr pv = Marshal.AllocHGlobal(32);
        for (int i = 0; i < 32; i++) Marshal.WriteByte(pv, i, 0);
        string s = "";
        if (ps.GetValue(ref k, pv) >= 0 && Marshal.ReadInt16(pv) == 31) s = Marshal.PtrToStringUni(Marshal.ReadIntPtr(pv, 8));
        Marshal.FreeHGlobal(pv);
        return s;
    }
    public static List<Dev> List(int flow) {
        List<Dev> r = new List<Dev>();
        IMMDeviceEnumerator en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
        IMMDeviceCollection c;
        if (en.EnumAudioEndpoints(flow, 1, out c) < 0) return r;
        uint n; c.GetCount(out n);
        for (uint i = 0; i < n; i++) {
            IMMDevice d;
            if (c.Item(i, out d) < 0) continue;
            Dev x = new Dev();
            d.GetId(out x.Id);
            x.Name = Prop(d, "a45c254e-df1c-4efd-8020-67d146a850e0", 14);
            x.Path = Prop(d, "b3f8fa53-0004-438e-9003-51a46e139bfc", 2);
            x.Serial = "";
            if (x.Path != null && x.Path.ToUpper().Contains("VID_CAFE&PID_4D31")) x.Serial = SerialOf(x.Path);
            r.Add(x);
        }
        return r;
    }
    public static string DefaultId(int flow) {
        IMMDeviceEnumerator en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
        IMMDevice d; string id = "";
        if (en.GetDefaultAudioEndpoint(flow, 0, out d) >= 0) d.GetId(out id);
        return id;
    }
    // 音频接口的实例名以 USB 设备的 ParentIdPrefix 开头，USB 设备的实例名就是芯片唯一 ID
    static string SerialOf(string path) {
        try {
            string inst = path.Substring(path.LastIndexOf('\\') + 1).ToUpper();
            using (RegistryKey k = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Enum\USB\VID_CAFE&PID_4D31")) {
                if (k == null) return "";
                foreach (string s in k.GetSubKeyNames())
                    using (RegistryKey q = k.OpenSubKey(s)) {
                        string p = q.GetValue("ParentIdPrefix") as string;
                        if (p != null && inst.StartsWith(p.ToUpper())) return s.ToUpper();
                    }
            }
        } catch { }
        return "";
    }
    public static float VolumeDb(string id) {
        try {
            IMMDeviceEnumerator en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
            IMMDevice d; object o; float v = 0;
            if (en.GetDevice(id, out d) < 0 || d.Activate(ref IID_Vol, 23, IntPtr.Zero, out o) < 0) return 0;
            ((IAudioEndpointVolume)o).GetMasterVolumeLevel(out v);
            return v;
        } catch { return 0; }
    }
    public static IntPtr Format(int rate, int ch, int bits, int valid, uint mask, bool flt) {
        byte[] b = new byte[40];
        BitConverter.GetBytes((ushort)0xFFFE).CopyTo(b, 0);
        BitConverter.GetBytes((ushort)ch).CopyTo(b, 2);
        BitConverter.GetBytes((uint)rate).CopyTo(b, 4);
        BitConverter.GetBytes((uint)(rate * ch * bits / 8)).CopyTo(b, 8);
        BitConverter.GetBytes((ushort)(ch * bits / 8)).CopyTo(b, 12);
        BitConverter.GetBytes((ushort)bits).CopyTo(b, 14);
        BitConverter.GetBytes((ushort)22).CopyTo(b, 16);
        BitConverter.GetBytes((ushort)valid).CopyTo(b, 18);
        BitConverter.GetBytes(mask).CopyTo(b, 20);
        new Guid(flt ? "00000003-0000-0010-8000-00aa00389b71" : "00000001-0000-0010-8000-00aa00389b71").ToByteArray().CopyTo(b, 24);
        IntPtr p = Marshal.AllocHGlobal(40);
        Marshal.Copy(b, 0, p, 40);
        return p;
    }
}

public class Biquad {                                         // 二阶巴特沃斯
    double b0, b1, b2, a1, a2, z1, z2;
    public Biquad(double f, double fs, bool high) {
        double w = 2 * Math.PI * f / fs, c = Math.Cos(w), al = Math.Sin(w) / Math.Sqrt(2), a0 = 1 + al;
        b0 = (high ? (1 + c) / 2 : (1 - c) / 2) / a0; b1 = (high ? -(1 + c) : (1 - c)) / a0; b2 = b0;
        a1 = -2 * c / a0; a2 = (1 - al) / a0;
    }
    public double Run(double x) { double y = b0 * x + z1; z1 = b1 * x - a1 * y + z2; z2 = b2 * x - a2 * y; return y; }
}

// ---------------------------------------------------------------- 麦克风：独占模式采集（绕过 Windows 的降噪），只算电平，不存声音
public class Mic {
    protected object lk = new object();
    List<double> band = new List<double>(), full = new List<double>();   // 每 10 ms 一块的均方值，最多留 30 s
    Biquad hp = new Biquad(300, 48000, true), lp = new Biquad(4000, 48000, false);
    double sb, sf; int cnt;
    long zeroRun, liveRun;
    double lastArrival = -1, maxGap;
    static Stopwatch sw = Stopwatch.StartNew();
    Thread th; volatile bool stop;
    public volatile string Error = "";
    public volatile bool Ok;
    public static double Now { get { return sw.Elapsed.TotalSeconds; } }

    protected void Feed(int[] x, int n) {
        lock (lk) {
            double t = Now;
            if (lastArrival >= 0 && t - lastArrival > maxGap) maxGap = t - lastArrival;
            lastArrival = t;
            for (int i = 0; i < n; i++) {
                if (x[i] == 0) { zeroRun++; if (zeroRun > 480) liveRun = 0; } else { zeroRun = 0; liveRun++; }
                double v = x[i] / 2147483648.0, y = lp.Run(hp.Run(v));
                sb += y * y; sf += v * v;
                if (++cnt == 480) {
                    band.Add(sb / 480); full.Add(sf / 480); sb = sf = 0; cnt = 0;
                    if (band.Count > 3000) { band.RemoveAt(0); full.RemoveAt(0); }
                }
            }
        }
    }
    public double ZeroSec { get { lock (lk) return zeroRun / 48000.0; } }       // 连续全 0 了多久
    public double LiveSec { get { lock (lk) return liveRun / 48000.0; } }       // 连续有声音多久
    public double MaxGap { get { lock (lk) return Math.Max(maxGap, lastArrival >= 0 ? Now - lastArrival : 0); } }
    public void ClearGap() { lock (lk) maxGap = 0; }
    public double Db(double sec, bool b) {                                      // 最近 sec 秒的平均电平 dBFS
        lock (lk) {
            List<double> l = b ? band : full;
            int n = Math.Min(l.Count, (int)(sec * 100)), m = 0; double s = 0;
            for (int i = l.Count - n; i < l.Count; i++) if (full[i] > 0) { s += l[i]; m++; }
            return m == 0 ? -150 : 10 * Math.Log10(s / m + 1e-15);
        }
    }
    public virtual void Start(string id) {
        Stop(); stop = false; Ok = false; Error = "";
        th = new Thread(delegate() { Run(id); }); th.IsBackground = true; th.Priority = ThreadPriority.Highest; th.Start();
    }
    public virtual void Stop() { stop = true; if (th != null) { th.Join(3000); th = null; } Ok = false; }

    void Run(string id) {
        IAudioClient ac = null;
        try {
            IMMDeviceEnumerator en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
            IMMDevice dev; object o;
            if (en.GetDevice(id, out dev) < 0) throw new Exception("找不到麦克风");
            Chk(dev.Activate(ref Audio.IID_Client, 23, IntPtr.Zero, out o), "打开麦克风");
            ac = (IAudioClient)o;
            IntPtr fmt = IntPtr.Zero, cl;
            foreach (uint m in new uint[] { 4, 0, 1 }) {
                IntPtr f = Audio.Format(48000, 1, 32, 24, m, false);
                if (ac.IsFormatSupported(1, f, out cl) == 0) { fmt = f; break; }
            }
            if (fmt == IntPtr.Zero) throw new Exception("这个设备不支持 48 kHz / 24 位独占录音，选错设备了？");
            long per, min; ac.GetDevicePeriod(out per, out min);
            int hr = ac.Initialize(1, 0x40000, per, per, fmt, IntPtr.Zero);
            if ((uint)hr == 0x88890019) {
                uint fr; ac.GetBufferSize(out fr);
                per = (long)(1e7 * fr / 48000 + 0.5);
                Chk(dev.Activate(ref Audio.IID_Client, 23, IntPtr.Zero, out o), "打开麦克风");
                ac = (IAudioClient)o;
                hr = ac.Initialize(1, 0x40000, per, per, fmt, IntPtr.Zero);
            }
            Chk(hr, "打开麦克风");
            AutoResetEvent ev = new AutoResetEvent(false);
            Chk(ac.SetEventHandle(ev.SafeWaitHandle.DangerousGetHandle()), "SetEventHandle");
            Chk(ac.GetService(ref Audio.IID_Capture, out o), "GetService");
            IAudioCaptureClient cap = (IAudioCaptureClient)o;
            uint bf; ac.GetBufferSize(out bf);
            int[] tmp = new int[bf * 2];
            Chk(ac.Start(), "开始采集");
            Ok = true;
            double quiet = Now;
            while (!stop) {
                bool got = ev.WaitOne(200);
                while (!stop) {
                    uint n; int h = cap.GetNextPacketSize(out n);
                    if (h < 0) throw new Exception("麦克风断开了");
                    if (n == 0) break;
                    IntPtr data; uint frames, flags; ulong dp, qpc;
                    h = cap.GetBuffer(out data, out frames, out flags, out dp, out qpc);
                    if (h < 0) throw new Exception("麦克风断开了");
                    if (tmp.Length < frames) tmp = new int[frames];
                    if ((flags & 2) != 0) Array.Clear(tmp, 0, (int)frames); else Marshal.Copy(data, tmp, 0, (int)frames);
                    cap.ReleaseBuffer(frames);
                    Feed(tmp, (int)frames);
                    quiet = Now;
                }
                if (!got && Now - quiet > 5) throw new Exception("麦克风 5 秒没有数据");
            }
        } catch (Exception e) { Error = e.Message; }
        finally { Ok = false; try { if (ac != null) { ac.Stop(); Marshal.ReleaseComObject(ac); } } catch { } }
    }
    static void Chk(int hr, string what) {
        if (hr >= 0) return;
        if ((uint)hr == 0x8889000A) throw new Exception("别的程序正在用这个麦克风（Discord、浏览器、录音机等），先关掉它");
        if ((uint)hr == 0x8889000E) throw new Exception("Windows 不允许独占这个麦克风：声音设置 → 设备属性 → 高级，勾上“允许应用程序独占控制该设备”");
        throw new Exception(string.Format("{0}失败（0x{1:X8}）", what, hr));
    }
}

// ---------------------------------------------------------------- 音箱：放粉红噪声（150 Hz–12 kHz，两个声道一样）
public class Speaker {
    Thread th; volatile bool stop;
    public volatile bool On; public volatile string Error = ""; public volatile float LevelDb = -60;
    public volatile bool Ok;
    public virtual void Start(string id) {
        Stop(); stop = false; Error = ""; Ok = false;
        th = new Thread(delegate() { Run(id); }); th.IsBackground = true; th.Priority = ThreadPriority.AboveNormal; th.Start();
    }
    public virtual void Stop() { stop = true; if (th != null) { th.Join(3000); th = null; } Ok = false; }
    void Run(string id) {
        IAudioClient ac = null;
        try {
            IMMDeviceEnumerator en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
            IMMDevice dev; object o;
            if (en.GetDevice(id, out dev) < 0 || dev.Activate(ref Audio.IID_Client, 23, IntPtr.Zero, out o) < 0) throw new Exception("打不开这个播放设备");
            ac = (IAudioClient)o;
            IntPtr fmt = Audio.Format(48000, 2, 32, 32, 3, true);
            int hr = ac.Initialize(0, 0x88000000, 2000000, 0, fmt, IntPtr.Zero);
            if (hr < 0) throw new Exception(string.Format("播放设备打开失败（0x{0:X8}），别的程序可能独占了它", hr));
            if (ac.GetService(ref Audio.IID_Render, out o) < 0) throw new Exception("播放设备打开失败");
            IAudioRenderClient rc = (IAudioRenderClient)o;
            uint bf; ac.GetBufferSize(out bf);
            Random rnd = new Random(1);
            Biquad h1 = new Biquad(150, 48000, true), l1 = new Biquad(12000, 48000, false);
            double p0 = 0, p1 = 0, p2 = 0, p3 = 0, p4 = 0, p5 = 0, p6 = 0, g = 0;
            float[] buf = new float[bf * 2];
            bool started = false;
            while (!stop || g > 1e-5) {
                uint pad; if (ac.GetCurrentPadding(out pad) < 0) throw new Exception("播放设备断开了");
                uint n = bf - pad;
                if (n >= 480) {
                    for (int i = 0; i < n; i++) {
                        double u1 = 1 - rnd.NextDouble(), u2 = rnd.NextDouble();
                        double w = Math.Sqrt(-2 * Math.Log(u1)) * Math.Cos(2 * Math.PI * u2);          // 高斯白噪声 → 粉红（Kellet）
                        p0 = 0.99886 * p0 + w * 0.0555179; p1 = 0.99332 * p1 + w * 0.0750759; p2 = 0.96900 * p2 + w * 0.1538520;
                        p3 = 0.86650 * p3 + w * 0.3104856; p4 = 0.55000 * p4 + w * 0.5329522; p5 = -0.7616 * p5 - w * 0.0168980;
                        double x = p0 + p1 + p2 + p3 + p4 + p5 + p6 + w * 0.5362; p6 = w * 0.115926;
                        x = l1.Run(h1.Run(x)) * NORM;                                                  // 归一化到 0 dBFS RMS
                        double tgt = (On && !stop) ? Math.Pow(10, LevelDb / 20) : 0;
                        g += (tgt - g) * 0.0005;                                                       // 约 40 ms 平滑
                        x *= g; if (x > 0.98) x = 0.98; if (x < -0.98) x = -0.98;
                        buf[2 * i] = buf[2 * i + 1] = (float)x;
                    }
                    IntPtr data;
                    if (rc.GetBuffer(n, out data) < 0) throw new Exception("播放设备断开了");
                    Marshal.Copy(buf, 0, data, (int)n * 2);
                    rc.ReleaseBuffer(n, 0);
                }
                if (!started) { ac.Start(); started = true; Ok = true; }
                Thread.Sleep(10);
            }
            Thread.Sleep(250);
        } catch (Exception e) { Error = e.Message; }
        finally { Ok = false; try { if (ac != null) { ac.Stop(); Marshal.ReleaseComObject(ac); } } catch { } }
    }
    public const double NORM = 0.481;
}

// ---------------------------------------------------------------- 模拟（只用来测试向导本身）
public class SimMic : Mic {
    Thread t2; volatile bool st2; public Speaker Spk; Random r = new Random(3);
    double tCal = -1, tTurn = -1, tEnd = -1; public int FailAt; public bool Muted;
    public override void Start(string id) { st2 = false; Ok = true; t2 = new Thread(Loop); t2.IsBackground = true; t2.Start(); }
    public override void Stop() { st2 = true; if (t2 != null) { t2.Join(500); t2 = null; } Ok = false; }
    public void LongPress() { tCal = Now; tTurn = -1; tEnd = FailAt == 1 ? Now + 13.35 : -1; }
    public void ShortPress() { tTurn = Now; tEnd = Now + 10 + 1.5 + 1.8; }
    void Loop() {
        double next = Now;
        while (!st2) {
            next += 0.01;
            bool cal = tCal >= 0 && (tEnd < 0 || Now < tEnd);
            if (!cal) tCal = -1;
            double a = Math.Pow(10, -75 / 20.0) + (Spk.On ? Math.Pow(10, (Spk.LevelDb - 10) / 20) : 0);
            int[] x = new int[480];
            for (int i = 0; i < 480; i++) x[i] = (cal || Muted) ? 0 : ((int)((r.NextDouble() - 0.5) * 3.4 * a * 2147483648.0)) | 256;
            Feed(x, 480);
            double w = next - Now; if (w > 0) Thread.Sleep((int)(w * 1000) + 1);
        }
    }
}
public class SimSpeaker : Speaker {
    public override void Start(string id) { Ok = true; }
    public override void Stop() { Ok = false; }
}

public class BufPanel : Panel { public BufPanel() { DoubleBuffered = true; ResizeRedraw = true; } }

// ---------------------------------------------------------------- 向导窗口
public class Wizard : Form {
    static readonly string[] STEPS = { "校准的是什么", "准备和摆放", "调音量", "第一次：正对音箱", "第二次：背对音箱", "看结果", "读回核对（可跳过）" };
    static readonly string[] ERR = { "",
        "声音太小。回到“调音量”，把噪声调大。",
        "两颗麦差得太多（超过 3 dB 或 15 µs）。先重做一次，注意第二次一定要转身；还是 2，就要检查麦头板（焊接、声孔有没有堵）。",
        "10 秒里前后两半不一致。测量中有人动了、说话了，或者麦克风、音箱晃了。重做，手按完键以后停在原地别动。",
        "干扰或反射太强。离墙和显示器远一点，关掉别的声源，再做一次。",
        "两次对不上。多半是第二次没转身，或者麦头没有对着音箱。",
        "测量时是闭麦状态。按一下 MUTE 开麦（白灯亮），再做一次。",
        "转身超过了 60 秒。再做一次，转好马上短按 DENOISE。",
        "写 Flash 失败。再做一次；还是 8 就不要再试了，把结果告诉 Claude。" };
    const double MEAS_END = 10.4;          // 按下后 0.3 s 开始，测 10.0 s
    static readonly Color ACC = Color.FromArgb(0, 121, 140), INK = Color.FromArgb(34, 40, 49), DIM = Color.FromArgb(120, 128, 138),
                          GOOD = Color.FromArgb(34, 139, 84), BAD = Color.FromArgb(196, 60, 50), WARN = Color.FromArgb(200, 130, 0);
    public Mic mic; public Speaker spk; bool sim; string dir;
    float k; int step; Label title, body, big, status; BufPanel side, pic, meter; Button back, next, extra1, extra2;
    ComboBox cbMic, cbSpk; Label lbMic, lbSpk; TrackBar vol; Label volLb; FlowLayoutPanel codes; System.Windows.Forms.Timer timer;
    double tStep, tFloor = -1, floorDb = -150, t0 = -1, tPress = -1, tRetry; bool armed, gotFloor, restart; double tCut; float micVol;
    string phase = "", note = "", cli = ""; volatile string dfuText = ""; volatile bool dfuBusy, dfuDone; volatile bool dfuOk; Thread dfuTh;
    StringBuilder log = new StringBuilder(); string serial = ""; double lvFront, snr;

    int S(double v) { return (int)Math.Round(v * k); }
    Font F(double pt, bool bold) { return new Font("Microsoft YaHei UI", (float)pt, bold ? FontStyle.Bold : FontStyle.Regular); }

    public Wizard(bool simulate, string folder) {
        sim = simulate; dir = folder;
        spk = sim ? (Speaker)new SimSpeaker() : new Speaker();
        mic = sim ? (Mic)new SimMic() : new Mic();
        if (sim) ((SimMic)mic).Spk = spk;
        using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) k = g.DpiX / 96f;
        Text = "游戏麦克风校准向导"; BackColor = Color.White; ForeColor = INK; Font = F(10.5, false);
        ClientSize = new Size(S(1020), S(700)); FormBorderStyle = FormBorderStyle.FixedSingle; MaximizeBox = false; StartPosition = FormStartPosition.CenterScreen;
        KeyPreview = true;
        side = new BufPanel(); side.SetBounds(0, 0, S(220), S(700)); side.BackColor = Color.FromArgb(244, 246, 248); side.Paint += PaintSide; Controls.Add(side);
        title = L(250, 22, 740, 44, 20, true);
        body = L(250, 72, 740, 250, 12.5, false);
        big = L(250, 500, 740, 66, 22, true); big.TextAlign = ContentAlignment.MiddleLeft;
        pic = new BufPanel(); pic.SetBounds(S(250), S(325), S(740), S(165)); pic.Paint += PaintPic; Controls.Add(pic);
        meter = new BufPanel(); meter.SetBounds(S(250), S(566), S(740), S(58)); meter.Paint += PaintMeter; Controls.Add(meter);
        lbMic = L(250, 330, 110, 30, 11, false); lbMic.Text = "麦克风："; lbSpk = L(250, 372, 110, 30, 11, false); lbSpk.Text = "音箱接在：";
        cbMic = new ComboBox(); cbMic.DropDownStyle = ComboBoxStyle.DropDownList; cbMic.SetBounds(S(360), S(327), S(630), S(30)); Controls.Add(cbMic);
        cbSpk = new ComboBox(); cbSpk.DropDownStyle = ComboBoxStyle.DropDownList; cbSpk.SetBounds(S(360), S(369), S(630), S(30)); Controls.Add(cbSpk);
        cbMic.SelectedIndexChanged += delegate { OpenMic(); }; cbSpk.SelectedIndexChanged += delegate { OpenSpk(); };
        vol = new TrackBar(); vol.Minimum = -70; vol.Maximum = -15; vol.Value = -60; vol.TickFrequency = 5; vol.SetBounds(S(400), S(420), S(590), S(45));
        vol.ValueChanged += delegate { spk.LevelDb = vol.Value; }; Controls.Add(vol);
        volLb = L(250, 424, 150, 30, 11, false);
        codes = new FlowLayoutPanel(); codes.SetBounds(S(250), S(240), S(740), S(60)); Controls.Add(codes);
        for (int i = 1; i <= 8; i++) { int c = i; Button b = B("" + i, 0, 0, 62, 44); codes.Controls.Add(b); b.Click += delegate { Result(c); }; }
        status = L(250, 625, 740, 24, 9.5, false); status.ForeColor = DIM;
        back = B("上一步", 250, 650, 110, 40); next = B("下一步", 880, 650, 110, 40);
        extra1 = B("", 560, 650, 310, 40); extra2 = B("", 400, 650, 150, 40);
        next.BackColor = ACC; next.ForeColor = Color.White;
        back.Click += delegate { Go(step - 1); }; next.Click += delegate { Next(); };
        extra1.Click += delegate { Extra1(); }; extra2.Click += delegate { Extra2(); };
        timer = new System.Windows.Forms.Timer(); timer.Interval = 50; timer.Tick += delegate { try { Tick(); } catch (Exception e) { status.Text = e.Message; } };
        cli = FindCli();
        Log("校准记录 " + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + (sim ? "（模拟）" : ""));
        Load += delegate { FillDevices(); Go(0); timer.Start(); };
        FormClosing += delegate { timer.Stop(); spk.On = false; spk.Stop(); mic.Stop(); };
        KeyDown += delegate(object s, KeyEventArgs e) { if (e.KeyCode == Keys.Space && step == 4) { Extra1(); e.Handled = e.SuppressKeyPress = true; } };
    }
    Label L(double x, double y, double w, double h, double pt, bool b) {
        Label l = new Label(); l.SetBounds(S(x), S(y), S(w), S(h)); l.Font = F(pt, b); l.UseMnemonic = false; Controls.Add(l); return l;
    }
    Button B(string t, double x, double y, double w, double h) {
        Button b = new Button(); b.Text = t; b.SetBounds(S(x), S(y), S(w), S(h)); b.FlatStyle = FlatStyle.Flat; b.FlatAppearance.BorderColor = Color.FromArgb(190, 198, 206);
        b.Font = F(11, false); b.UseMnemonic = false; b.TabStop = false; Controls.Add(b); return b;
    }
    void Log(string s) { log.AppendLine(s); }
    void FillDevices() {
        if (sim) { Dev a = new Dev(); a.Name = "模拟麦克风"; a.Serial = "SIM"; a.Id = ""; cbMic.Items.Add(a); Dev b = new Dev(); b.Name = "模拟音箱"; cbSpk.Items.Add(b); cbMic.SelectedIndex = 0; cbSpk.SelectedIndex = 0; return; }
        foreach (Dev d in Audio.List(1)) if (d.Serial != "" || d.Name.Contains("Gaming Mic")) cbMic.Items.Add(d);
        string def = Audio.DefaultId(0);
        foreach (Dev d in Audio.List(0)) { cbSpk.Items.Add(d); if (d.Id == def) cbSpk.SelectedIndex = cbSpk.Items.Count - 1; }
        if (cbMic.Items.Count > 0) cbMic.SelectedIndex = 0;
    }
    void OpenMic() { Dev d = cbMic.SelectedItem as Dev; if (d == null) return; serial = d.Serial; mic.Start(d.Id); tRetry = Mic.Now; micVol = sim ? 0 : Audio.VolumeDb(d.Id); }
    void OpenSpk() { Dev d = cbSpk.SelectedItem as Dev; if (d == null) return; spk.On = false; spk.Start(d.Id); }
    double Spl(double db) { return db + 3 + 120 - micVol; }          // IM73D122：120 dB SPL = 满幅正弦；GAIN 拧到底 = 0 dB

    public int Step { get { return step; } }
    public string Phase { get { return phase; } }
    public string BigText { get { return big.Text; } }
    public bool NextEnabled { get { return next.Enabled && next.Visible; } }

    public void Go(int s) {
        if (s < 0 || s >= STEPS.Length) return;
        step = s; tStep = Mic.Now; phase = ""; note = ""; tPress = -1;
        big.Text = ""; big.ForeColor = INK;
        back.Visible = s > 0; next.Visible = true; next.Text = "下一步"; next.Enabled = true;
        extra1.Visible = extra2.Visible = false; codes.Visible = vol.Visible = volLb.Visible = cbMic.Visible = cbSpk.Visible = lbMic.Visible = lbSpk.Visible = false;
        meter.Visible = s >= 1 && s <= 4; pic.Visible = s == 3 || s == 4 || s == 1;
        pic.SetBounds(S(250), s == 1 ? S(412) : S(325), S(740), S(165)); if (s == 1) big.Text = "";
        title.Text = (s + 1) + ". " + STEPS[s];
        body.Height = S(250); pic.Top = s == 1 ? S(408) : S(325);
        if (s != 2 && s != 3 && s != 4) spk.On = false;
        switch (s) {
        case 0:
            body.Height = S(540);
            body.Text = "麦头里有两颗硅麦，前后隔 10 mm。心形和超心形模式靠“前麦 − 后麦（延时后）”抵消后面来的声音。" +
                "要抵消干净，两颗麦必须几乎一模一样，可是出厂的硅麦有误差：\n\n" +
                "  ① 灵敏度差：每颗 ±1 dB，同样的声音，一颗读数大一点。\n" +
                "  ② 时间差：内部延时和装配造成，大约 ±几微秒（声音走 1 mm 约 3 微秒）。\n\n" +
                "校准就是量出这两个数，存进麦克风的 Flash。以后每次开机，固件先把后麦的大小和时间修正好，再做相减。\n\n" +
                "为什么要测两次：声音先到前麦、后到后麦，这个先后本身就是时间差；房间反射也会掺进来。正对测一次，" +
                "转 180° 再测一次，这些影响正好一正一反，取平均就抵消了，剩下的才是两颗麦自己的差别。\n\n" +
                "不校准会怎样：全指向模式基本没影响；心形、超心形压不住背后的声音，400 Hz–2 kHz 的音色也会偏。\n\n" +
                "它不校准：音量、频响（音色）、底噪，也和 GAIN、MODE 的位置无关。每支麦克风做一次就够，换麦头板才要重做。";
            break;
        case 1:
            body.Height = S(250);
            body.Text = "• 海绵套好。只响一只音箱。关掉风扇、空调。关掉 Discord 等正在用麦克风的程序。\n" +
                "• 按 MUTE 开麦（白灯亮、红灯灭），降噪灯灭。\n" +
                "• MODE 拨到全指向（拨动时电平表亮 3 段），GAIN 逆时针拧到底。\n" +
                "• 麦头离音箱 30–50 cm，放水平，海绵尖端正对音箱，高度对着高低音单元之间。\n" +
                "• 先试一次：整个底座转 180°，麦头背对音箱，而且回到原来的位置（差 3 cm 以内）。\n   只转底座，不要拧麦头，也不要重新弯鹅颈。USB 线留够长度，然后转回正对。";
            lbMic.Visible = cbMic.Visible = lbSpk.Visible = cbSpk.Visible = true;
            next.Enabled = false;
            break;
        case 2:
            body.Text = "先安静 3 秒，量一下房间噪声。\n然后向导开始放粉红噪声，从很小的声音开始。\n\n" +
                "把下面的滑块慢慢往右拉，让电平条进到绿色区（72–84 dB），声音大约和凑近说话一样响。\n" +
                "电平不动的话，检查音箱和 Windows 的音量、“音箱接在”选得对不对。";
            vol.Visible = volLb.Visible = true; vol.Value = -60; spk.LevelDb = -60; spk.On = false; tFloor = Mic.Now; gotFloor = false; next.Enabled = false;
            break;
        case 3:
            body.Text = "现在麦头正对音箱，噪声一直放着，音量不要再动。\n\n" +
                "1. 按住 DENOISE 键不放，约 5 秒后下面会显示“测量中”。\n" +
                "2. 轻轻松开，手和身体停在原地别动、别说话，等 10 秒。\n\n" +
                "向导会自己发现校准开始了，不用点鼠标。电平表朝着音箱，看不到也没关系。\n" +
                "如果只是降噪灯变了，说明按短了：再短按一下还原，重新按住。";
            spk.On = true; t0 = -1; armed = false; restart = false; next.Visible = false; mic.ClearGap();
            break;
        case 4:
            body.Text = "第一次测完了，电平表现在整条闪烁：\n\n" +
                "1. 把整个底座转 180°，让麦头背对音箱，麦头回到原来的位置。\n" +
                "2. 短按 DENOISE 键，手停在原地别动，等 10 秒。同时按一下空格键（或点下面的按钮），向导开始倒数。\n" +
                "3. 盯着电平表，记住最后是哪种灯，只亮 2–3 秒。";
            next.Visible = false; back.Visible = false; extra1.Visible = true; extra1.Text = "我已短按 DENOISE（空格）"; extra2.Visible = true; extra2.Text = "从头再来";
            break;
        case 5:
            body.Height = S(300);
            body.Text = "电平表最后是哪一种？\n\n• 绿色 1–6 段闪了 3 下：成功，点下面的按钮。\n• 最右边红灯常亮、左边几段在闪：报错，左边闪了几段就点几：";
            back.Visible = false; next.Visible = false; extra1.Visible = true; extra1.Text = "绿色 1–6 段闪了 3 下（成功）"; extra2.Visible = true; extra2.Text = "没看清";
            codes.Visible = true;
            break;
        case 6:
            body.Height = S(420);
            dfuDone = false; dfuOk = false; dfuText = "";
            body.Text = "把存进 Flash 的数值读出来核对（只读，不写）：\n\n" +
                "1. 关掉 POWER。\n2. 用细针按住后面小针孔里的 BOOT，同时打开 POWER，再松开。\n3. 向导会自己找到它并读出来。\n\n不想读就点“跳过”。";
            back.Visible = false; next.Text = "跳过"; phase = "dfu"; mic.Stop(); tRetry = 0;
            break;
        }
        side.Invalidate(); pic.Invalidate(); meter.Invalidate(); ActiveControl = null;
    }
    void Next() {
        if (step == 6) { Save(); Close(); return; }
        if (step == 5 && phase == "err1") { Go(2); return; }
        if (step == 2) { lvFront = Spl(mic.Db(2, false)); snr = mic.Db(2, true) - floorDb; Log(string.Format("音箱 {0}，播放电平 {1} dBFS，麦头处约 {2:F0} dB SPL，信噪比 {3:F0} dB（300 Hz–4 kHz）", cbSpk.Text, vol.Value, lvFront, snr)); }
        Go(step + 1);
    }
    public void Extra1() {
        if (step == 4 && tPress < 0 && t0 >= 0) { tPress = Mic.Now; extra1.Enabled = false; }
        else if (step == 5) Result(0);
    }
    public void Extra2() {
        extra1.Enabled = true;
        if (step == 4) { Go(3); restart = true; }
        else if (step == 5) { if (phase == "err") Go(3); else { Log("结果：没看清"); Save(); Go(6); } }
    }
    public void Result(int c) {
        if (c == 0) { Log("结果：绿灯闪 3 下（成功）"); Save(); Go(6); return; }
        Log("结果：错误 " + c + "，" + ERR[c]);
        phase = "err"; body.Text = "错误 " + c + "：" + ERR[c] + "\n\n麦克风里原来的值没有变。\n\n重做之前，先把麦克风转回来，正对音箱。"; body.ForeColor = INK;
        codes.Visible = false; extra1.Visible = false; extra2.Visible = true; extra2.Text = "重做";
        next.Visible = false; back.Visible = false;
        if (c == 1) { next.Visible = true; next.Text = "回去调音量"; phase = "err1"; }
        Save();
    }
    void Save() {
        try {
            string d = Path.Combine(dir, "记录"); Directory.CreateDirectory(d);
            string tail = serial.Length >= 8 ? serial.Substring(0, 8) : "unknown";
            File.WriteAllText(Path.Combine(d, stamp + "_" + tail + ".txt"), log.ToString() + "芯片 ID " + serial + "\r\n", new UTF8Encoding(true));
        } catch { }
    }
    string stamp = DateTime.Now.ToString("yyyyMMdd_HHmmss");

    void Tick() {
        double now = Mic.Now, zero = mic.ZeroSec;
        string st = "";
        if (step != 6 && step != 0) {
            if (cbMic.Items.Count == 0) { st = "没找到麦克风：插好 USB、打开 POWER。"; if (now - tRetry > 2) { tRetry = now; FillDevicesMic(); } }
            else if (!mic.Ok) { st = mic.Error != "" ? "麦克风：" + mic.Error : "正在打开麦克风……"; if (mic.Error != "" && now - tRetry > 2 && step != 4 && !(step == 3 && t0 >= 0)) { RefreshMic(); } }
            else st = "麦克风正常（独占采集，不保存声音）" + (micVol < -0.4 ? string.Format("；Windows 录音音量 {0:F1} dB，已折算", micVol) : "") + (serial != "" ? "；芯片 ID " + serial : "");
            if (spk.Error != "") st += "   音箱：" + spk.Error;
        }
        status.Text = st;
        switch (step) {
        case 1:
            if (!mic.Ok) { big.Text = ""; next.Enabled = false; }
            next.Enabled = mic.Ok && zero < 0.3 && cbSpk.SelectedItem != null;
            status.ForeColor = mic.Ok && zero < 0.3 ? DIM : BAD;
            if (mic.Ok && zero >= 0.3) status.Text = "现在是闭麦（红灯）：按一下 MUTE 开麦。";
            break;
        case 2:
            double band = mic.Db(0.5, true), spl = Spl(mic.Db(0.5, false));
            if (zero > 0.3) { big.ForeColor = BAD; big.Text = "闭麦了，按一下 MUTE"; next.Enabled = false; tFloor = now; break; }
            if (!gotFloor) {
                big.ForeColor = DIM; big.Text = string.Format("量房间噪声，请安静…… {0:F0}", Math.Max(0, 3 - (now - tFloor)));
                vol.Enabled = false; next.Enabled = false;
                if (now - tFloor >= 3) { floorDb = mic.Db(2.0, true); gotFloor = true; vol.Enabled = true; spk.On = true; Log(string.Format("房间噪声 {0:F0} dB SPL（300 Hz–4 kHz，按 GAIN 最小折算）", Spl(floorDb))); }
                break;
            }
            if (spl > 92 && now - tCut > 1.5) { tCut = now; vol.Value = Math.Max(vol.Minimum, vol.Value - 10); big.ForeColor = BAD; big.Text = "太响了，已自动降 10 dB"; }
            double s2 = band - floorDb;
            volLb.Text = "噪声 " + vol.Value + " dBFS";
            bool ok = spl >= 72 && spl <= 84 && s2 >= 20;
            next.Enabled = spl >= 68 && spl <= 88 && s2 >= 20;
            if (ok) { big.ForeColor = GOOD; big.Text = string.Format("约 {0:F0} dB，正好。点“下一步”", spl); }
            else if (spl <= 92) { big.ForeColor = WARN; big.Text = string.Format(spl > 84 ? "约 {0:F0} dB，有点响，调小" : s2 < 20 && spl >= 72 ? "约 {0:F0} dB，但房间太吵，只高出 {1:F0} dB" : "约 {0:F0} dB，还小，往右拉", spl, s2); }
            break;
        case 3:
            if (t0 < 0) {
                if (!armed) { if (mic.LiveSec > 0.5) { armed = true; restart = false; } }
                bool muted = !armed && zero > 1;
                big.ForeColor = muted ? BAD : ACC; big.Text = restart ? "关 POWER 再开，按 MUTE，转回正对" : muted ? "闭麦了，按一下 MUTE" : armed ? "等你按住 DENOISE 5 秒……" : "……";
                if (armed && zero > 0.25) { t0 = now - zero; phase = "m1"; mic.ClearGap(); }
            } else {
                double t = now - t0;
                big.ForeColor = ACC; big.Text = string.Format("测量中，别动…… 还有 {0:F0} 秒", Math.Ceiling(Math.Max(0, MEAS_END - t)));
                back.Visible = false;
                if (zero < 0.05 && mic.LiveSec > 0.1) { t0 = -1; armed = false; back.Visible = true; note = ""; status.ForeColor = BAD; body.Text = "校准中断了（可能碰到了 MUTE）。等声音恢复，再按住 DENOISE 5 秒。"; Log("第一次测量中断"); }
                else if (t >= MEAS_END) { double keep = t0; Go(4); t0 = keep; extra1.Enabled = true; }
            }
            break;
        case 4:
            double tt = now - t0;
            if (zero < 0.05 && mic.LiveSec > 0.1) {
                Log(string.Format("从进入校准到声音恢复 {0:F1} s，数据最长停顿 {1:F2} s", tt, mic.MaxGap));
                string n2 = tt < 20 ? "声音提前恢复了，第一次测量多半就报错了。" : "";
                spk.On = false; note = n2; string keepNote = n2; Go(5); if (keepNote != "") body.Text = keepNote + "\n\n" + body.Text; extra1.Enabled = true; break;
            }
            if (tPress < 0) {
                double left = 70.3 - tt;
                big.ForeColor = left < 15 ? BAD : ACC;
                big.Text = left > 0 ? string.Format("转 180°，然后短按 DENOISE（还有 {0:F0} 秒）", left) : "等声音恢复……";
            } else {
                double left = 10.0 - (now - tPress);
                big.ForeColor = ACC; big.Text = left > 0 ? string.Format("测量中，别动…… 还有 {0:F0} 秒", Math.Ceiling(left)) : "看电平表是什么灯……";
            }
            break;
        case 6: TickDfu(now); break;
        }
        meter.Invalidate();
    }
    void FillDevicesMic() { foreach (Dev d in Audio.List(1)) if (d.Serial != "" || d.Name.Contains("Gaming Mic")) cbMic.Items.Add(d); if (cbMic.Items.Count > 0) cbMic.SelectedIndex = 0; }
    void RefreshMic() {
        tRetry = Mic.Now; string id = cbMic.SelectedItem != null ? ((Dev)cbMic.SelectedItem).Id : "";
        bool still = false; foreach (Dev d in Audio.List(1)) if (d.Id == id) still = true;
        if (still) OpenMic(); else { cbMic.Items.Clear(); mic.Stop(); }
    }

    // ---- 读回：只调用 STM32_Programmer_CLI 的 -l 和 -r8（只读）
    static string FindCli() {
        string p = @"C:\Program Files\STMicroelectronics\STM32Cube\STM32CubeProgrammer\bin\STM32_Programmer_CLI.exe";
        return File.Exists(p) ? p : "";
    }
    string RunCli(string args) {
        ProcessStartInfo si = new ProcessStartInfo(cli, args); si.UseShellExecute = false; si.CreateNoWindow = true; si.RedirectStandardOutput = true;
        using (Process p = Process.Start(si)) { string o = p.StandardOutput.ReadToEnd(); p.WaitForExit(20000); return o; }
    }
    public static byte[] ParseDump(string o, uint addr, int n) {
        byte[] r = new byte[n]; int got = 0;
        foreach (Match m in Regex.Matches(o, @"0x([0-9A-Fa-f]{8}) : ((?:[0-9A-Fa-f]{2}\s*)+)")) {
            uint a = uint.Parse(m.Groups[1].Value, NumberStyles.HexNumber);
            foreach (string h in m.Groups[2].Value.Split(new char[] { ' ', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries)) {
                if (a >= addr && a < addr + n) { r[a - addr] = byte.Parse(h, NumberStyles.HexNumber); got++; }
                a++;
            }
        }
        return got == n ? r : null;
    }
    static uint Crc(byte[] b, int n) {
        uint c = 0xFFFFFFFF;
        for (int i = 0; i < n; i++) { c ^= b[i]; for (int j = 0; j < 8; j++) c = (c >> 1) ^ ((c & 1) != 0 ? 0xEDB88320u : 0u); }
        return ~c;
    }
    public static string Judge(byte[] a, byte[] b, out bool ok) {
        byte[] best = null; uint seq = 0; ok = false; string which = "";
        for (int i = 0; i < 2; i++) {
            byte[] r = i == 0 ? a : b;
            if (r == null || BitConverter.ToUInt32(r, 0) != 0x314C4143 || Crc(r, 28) != BitConverter.ToUInt32(r, 28)) continue;
            uint s = BitConverter.ToUInt32(r, 4);
            if (best == null || s > seq) { best = r; seq = s; which = i == 0 ? "A" : "B"; }
        }
        if (best == null) return "Flash 里没有有效的校准值，说明校准没有成功。";
        float g = BitConverter.ToSingle(best, 8), dt = BitConverter.ToSingle(best, 12), m = BitConverter.ToSingle(best, 16);
        ok = Math.Abs(g) <= 3 && Math.Abs(dt) <= 15 && m >= 0.08 && m <= 1.1;
        string c = !ok ? "数值超出范围，重做一次。" :
            Math.Abs(g) > 2.2 || Math.Abs(dt) > 12 ? "在允许范围内，但偏大，建议再做一次看是不是一样。" :
            m < 0.25 ? "有效，但直达声比例低（反射多或没对准），建议离音箱近一点再做一次。" : "数值合理，校准有效。";
        return string.Format("存在 {0} 区，第 {1} 次写入，校验正确。\n\n灵敏度差：后麦比前麦 {2}{3:F2} dB\n时间差：后麦比前麦 {4} {5:F2} µs\n直达声比例 m：{6:F2}（0.08–1.1 为有效，越大越好）\n\n{7}",
            which, seq, g >= 0 ? "高 " : "低 ", Math.Abs(g), dt >= 0 ? "晚" : "早", Math.Abs(dt), m, c);
    }
    void TickDfu(double now) {
        if (dfuDone) { body.Text = dfuText + "\n\n最后：关掉 POWER 再打开（不要按 BOOT），就可以正常用了。"; big.ForeColor = dfuOk ? GOOD : BAD; big.Text = dfuOk ? "校准完成" : "要处理一下"; next.Text = "完成"; return; }
        if (cli == "") { big.ForeColor = WARN; big.Text = "没装 STM32CubeProgrammer，只能跳过"; return; }
        big.ForeColor = ACC; big.Text = sim ? "模拟：不读" : "等麦克风进入 BOOT 模式……";
        if (sim || dfuBusy || now - tRetry < 2) return;
        tRetry = now; dfuBusy = true;
        dfuTh = new Thread(delegate() {
            try {
                if (RunCli("-l usb").Contains("Device Index")) {
                    byte[] a = ParseDump(RunCli("-c port=USB1 -r8 0x081C0000 32"), 0x081C0000, 32);
                    byte[] b = ParseDump(RunCli("-c port=USB1 -r8 0x081E0000 32"), 0x081E0000, 32);
                    byte[] u = ParseDump(RunCli("-c port=USB1 -r8 0x1FF1E800 12"), 0x1FF1E800, 12);
                    if (a == null || b == null) dfuText = "读取失败，拔插一下再试。";
                    else {
                        bool ok; string t = Judge(a, b, out ok);
                        if (u != null) {
                            string id = BitConverter.ToUInt32(u, 0).ToString("X8") + BitConverter.ToUInt32(u, 4).ToString("X8") + BitConverter.ToUInt32(u, 8).ToString("X8");
                            if (serial != "" && serial != id) { t = "注意：读到的不是刚才校准的那支麦克风（芯片 ID 不同）。\n\n" + t; ok = false; }
                            if (serial == "") serial = id;
                        }
                        dfuText = t; dfuOk = ok; Log("读回：" + t.Replace("\n\n", "\n").Replace("\n", "；")); dfuDone = true; Save();
                    }
                }
            } catch (Exception e) { dfuText = e.Message; }
            dfuBusy = false;
        });
        dfuTh.IsBackground = true; dfuTh.Start();
    }

    // ---- 画图
    void PaintSide(object s, PaintEventArgs e) {
        Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
        using (Font f1 = F(13, true), f = F(10.5, false), fb = F(10.5, true)) {
            g.DrawString("麦克风校准", f1, new SolidBrush(ACC), S(20), S(26));
            for (int i = 0; i < STEPS.Length; i++) {
                int y = S(86 + i * 50); bool cur = i == step;
                Rectangle c = new Rectangle(S(20), y, S(26), S(26));
                using (SolidBrush b = new SolidBrush(cur ? ACC : i < step ? GOOD : Color.FromArgb(214, 220, 226))) g.FillEllipse(b, c);
                StringFormat sf = new StringFormat(); sf.Alignment = sf.LineAlignment = StringAlignment.Center;
                g.DrawString(i < step ? "✓" : "" + (i + 1), fb, i <= step ? Brushes.White : Brushes.DimGray, c, sf);
                g.DrawString(STEPS[i], cur ? fb : f, new SolidBrush(cur ? INK : DIM), S(54), y + S(3));
            }
        }
    }
    void PaintPic(object s, PaintEventArgs e) {                     // 俯视图
        Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
        g.FillRectangle(new SolidBrush(Color.FromArgb(250, 251, 252)), 0, 0, pic.Width, pic.Height);
        g.DrawRectangle(new Pen(Color.FromArgb(224, 228, 232)), 0, 0, pic.Width - 1, pic.Height - 1);
        int cy = S(88); bool backw = step == 4; int hx = S(400);
        using (Font f = F(9.5, false)) {
            g.FillRectangle(new SolidBrush(Color.FromArgb(60, 66, 74)), S(50), cy - S(40), S(58), S(80)); g.FillRectangle(new SolidBrush(Color.FromArgb(96, 104, 114)), S(104), cy - S(28), S(8), S(56));
            g.DrawString("音箱", f, new SolidBrush(INK), S(62), cy + S(44));
            using (Pen p = new Pen(Color.FromArgb(150, 190, 198), S(2))) for (int i = 0; i < 4; i++) g.DrawArc(p, S(100 + i * 26) - S(40), cy - S(40), S(80), S(80), -32, 64);
            using (Pen p = new Pen(DIM, 1)) { p.DashStyle = DashStyle.Dash; g.DrawLine(p, hx, S(12), hx, pic.Height - S(12)); }
            g.DrawString("麦头位置不变", f, new SolidBrush(DIM), hx + S(6), S(8));
            int d = backw ? -1 : 1;                                  // +1：麦头朝左（音箱），底座在右；−1：反过来
            using (Pen p = new Pen(Color.FromArgb(90, 98, 108), S(7))) { p.StartCap = p.EndCap = LineCap.Round; g.DrawLine(p, hx + d * S(26), cy, hx + d * S(120), cy); }
            Rectangle bs = new Rectangle(hx + d * S(150) - S(44), cy - S(34), S(88), S(68));
            g.FillRectangle(Brushes.White, bs); g.DrawRectangle(new Pen(Color.FromArgb(90, 98, 108), S(2)), bs);
            StringFormat sf = new StringFormat(); sf.Alignment = sf.LineAlignment = StringAlignment.Center;
            g.DrawString("底座", f, new SolidBrush(INK), bs, sf);
            g.FillRectangle(new SolidBrush(Color.FromArgb(70, 76, 84)), hx - S(26), cy - S(9), S(52), S(18));
            g.FillEllipse(new SolidBrush(Color.FromArgb(28, 30, 34)), hx - d * S(24) - S(22), cy - S(17), S(44), S(34));
            using (Pen p = new Pen(ACC, S(3))) { p.CustomEndCap = new AdjustableArrowCap(4, 5); g.DrawLine(p, hx - d * S(52), cy, hx - d * S(104), cy); }
            using (Pen p = new Pen(DIM, 1)) { p.StartCap = p.EndCap = LineCap.ArrowAnchor; int yy = pic.Height - S(16); g.DrawLine(p, S(112), yy, hx - S(2), yy); }
            g.DrawString("30–50 cm", f, new SolidBrush(INK), S(225), pic.Height - S(36));
            g.DrawString(backw ? "第二次：麦头背对音箱（整个底座转了 180°）" : "第一次：海绵尖端正对音箱", f, new SolidBrush(ACC), S(12), S(8));
        }
    }
    void PaintMeter(object s, PaintEventArgs e) {
        Graphics g = e.Graphics; int w = meter.Width, h = S(22);
        Func<double, int> X = delegate(double v) { return (int)((Math.Max(30, Math.Min(100, v)) - 30) / 70 * (w - 1)); };
        g.FillRectangle(new SolidBrush(Color.FromArgb(236, 239, 242)), 0, 0, w, h);
        g.FillRectangle(new SolidBrush(Color.FromArgb(206, 232, 216)), X(72), 0, X(84) - X(72), h);
        double cal = (step == 3 && t0 >= 0) ? Mic.Now - t0 : (step == 4 && tPress >= 0) ? Mic.Now - tPress : -1;
        using (Font f = F(8.5, false)) {
            if (step >= 3) {
                g.FillRectangle(new SolidBrush(Color.FromArgb(236, 239, 242)), 0, 0, w, h);
                if (cal >= 0) g.FillRectangle(new SolidBrush(ACC), 0, 0, (int)(w * Math.Min(1, cal / 10.4)), h);
                g.DrawString(cal >= 0 ? "测量进度（10 秒）" : "", f, new SolidBrush(DIM), 0, h + S(2)); return;
            }
            double v = mic.Ok && mic.ZeroSec < 0.3 ? Spl(mic.Db(0.3, false)) : 0;
            g.FillRectangle(new SolidBrush(v > 84 ? BAD : v >= 72 ? GOOD : Color.FromArgb(120, 170, 180)), 0, S(4), X(v), h - S(8));
            for (int d = 30; d <= 100; d += 10) g.DrawString(d + (d == 100 ? "" : ""), f, new SolidBrush(DIM), Math.Min(X(d), w - S(24)), h + S(2));
            g.DrawString("麦头处声压级 dB（估计值）", f, new SolidBrush(DIM), w - S(170), h + S(18));
        }
    }
    public void Shot(string file) { using (Bitmap b = new Bitmap(Width, Height)) { DrawToBitmap(b, new Rectangle(0, 0, Width, Height)); b.Save(file); } }
}

public static class App {
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    public static void Run(bool sim, string dir) {
        SetProcessDPIAware(); Application.EnableVisualStyles();
        Application.Run(new Wizard(sim, dir));
    }
}
}
'@
Add-Type -TypeDefinition $code -ReferencedAssemblies System.Windows.Forms, System.Drawing
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
if ($TestOut -eq '') { [MicCal.App]::Run([bool]$Sim, $dir) }
