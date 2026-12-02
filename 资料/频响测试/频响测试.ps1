# 游戏麦克风频响测试：全向 / 心形 / 超心，正前方。双击同一文件夹里的“开始测试.cmd”运行。
# 做法：音箱放周期扫频，独占采集麦克风的 USB 输出，反卷积得到冲激响应，只取第一个反射之前的直达声算频响，和设计曲线对照。
# 只读不写：不往麦克风里写任何东西，录到的声音只在内存里，算完就丢。WASAPI 部分和“校准向导.ps1”是同一份代码。
param([switch]$Sim, [string]$TestOut = '')
$ErrorActionPreference = 'Stop'
trap { Add-Type -AssemblyName System.Windows.Forms; [void][System.Windows.Forms.MessageBox]::Show("$_", '频响测试出错'); break }

$code = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace MicFr {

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
    long zeroRun, liveRun, total, recStart; float[] rec; int recN;
    public volatile int ModeEvents, Disc;       // 拨动 MODE 的次数（固件换模式时正好送出约 5 ms 的全 0）、采集断开的次数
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
                if (x[i] == 0) { zeroRun++; if (zeroRun > 480) liveRun = 0; } else { if (zeroRun >= 120 && zeroRun <= 1440) ModeEvents++; zeroRun = 0; liveRun++; }
                double v = x[i] / 2147483648.0, y = lp.Run(hp.Run(v));
                if (rec != null && recN < rec.Length) rec[recN++] = (float)v;
                total++; sb += y * y; sf += v * v;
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
    public void StartRec(int n) { lock (lk) { rec = new float[n]; recN = 0; recStart = total; } }
    public void CancelRec() { lock (lk) { rec = null; recN = 0; } }
    public bool RecDone { get { lock (lk) return rec != null && recN == rec.Length; } }
    public float[] TakeRec(out long start) { lock (lk) { float[] x = rec; start = recStart; rec = null; recN = 0; return x; } }
    public double Db(double sec, bool b) {                                      // 最近 sec 秒的平均电平 dBFS
        lock (lk) {
            List<double> l = b ? band : full;
            int n = Math.Min(l.Count, (int)(sec * 100)), m = 0; double s = 0;
            for (int i = l.Count - n; i < l.Count; i++) if (full[i] > 0) { s += l[i]; m++; }
            return m == 0 ? -150 : 10 * Math.Log10(s / m + 1e-15);
        }
    }
    public virtual void Start(string id) {
        Stop(); stop = false; Ok = false; Error = ""; Disc++;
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
            double quiet = Now, born = Now;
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
                    if ((flags & 1) != 0 && Now - born > 0.5) Disc++;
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

// ---------------------------------------------------------------- 音箱：Kind 0 放粉红噪声（调音量用），1 放周期扫频（测量用）；两个声道一样
public class Speaker {
    Thread th; volatile bool stop;
    public volatile int Kind, Under; long pos;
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
                if (started && pad == 0) Under++;
                uint n = bf - pad;
                if (n >= 480) {
                    for (int i = 0; i < n; i++) {
                        double u1 = 1 - rnd.NextDouble(), u2 = rnd.NextDouble();
                        double w = Math.Sqrt(-2 * Math.Log(u1)) * Math.Cos(2 * Math.PI * u2);          // 高斯白噪声 → 粉红（Kellet）
                        p0 = 0.99886 * p0 + w * 0.0555179; p1 = 0.99332 * p1 + w * 0.0750759; p2 = 0.96900 * p2 + w * 0.1538520;
                        p3 = 0.86650 * p3 + w * 0.3104856; p4 = 0.55000 * p4 + w * 0.5329522; p5 = -0.7616 * p5 - w * 0.0168980;
                        double x = p0 + p1 + p2 + p3 + p4 + p5 + p6 + w * 0.5362; p6 = w * 0.115926;
                        x = l1.Run(h1.Run(x)) * NORM;                                                  // 归一化到 0 dBFS RMS
                        double sw2 = Sweep.Ref[(int)(pos++ & (Sweep.P - 1))]; if (Kind == 1) x = sw2;      // 扫频的位置一直往前走，不管出不出声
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

// ---------------------------------------------------------------- 测试信号：周期对数扫频（65536 点，约 1.37 s，50 Hz–20 kHz）
public static class Sweep {
    public const int P = 65536; public const double FS = 48000;
    public static float[] Ref = Make();
    static float[] Make() {
        const int L = 62000; double f1 = 50, f2 = 20000, K = Math.Log(f2 / f1), s = 0;
        double[] x = new double[P];
        for (int n = 0; n < L; n++) {
            double v = Math.Sin(2 * Math.PI * f1 * L / FS / K * (Math.Exp(n * K / L) - 1));
            if (n < 2400) v *= 0.5 - 0.5 * Math.Cos(Math.PI * n / 2400);
            if (n >= L - 240) v *= 0.5 + 0.5 * Math.Cos(Math.PI * (n - (L - 240)) / 240);
            x[n] = v; s += v * v;
        }
        double g = 1 / Math.Sqrt(s / P); float[] r = new float[P];
        for (int n = 0; n < P; n++) r[n] = (float)(x[n] * g);
        return r;
    }
}

// 一次测量：哪个模式、从采集的第几个样本开始、录到的样本（只在内存里，算完就丢）
public class Take {
    public int Mode; public long Start; public float[] X; public int GlitchAt, N, Gate;
    public float[][] Ir; public double[] At;                   // 每个周期一个冲激响应；At 是直达声的位置
    public double Snr, Spread, Span;
    public double[] Etc;                                       // 直达声前 1 ms 到后 8 ms 的能量曲线（dB，直达声 = 0）
    public double Refl, ReflDb;                                // 第一个明显的反射：晚多少 ms、比直达声低多少 dB（没有就是 99）
}

public class Result {
    public double Gate, FMin, Refl, ReflDb, Snr;               // 时间窗 ms、能用的最低频率、第一个反射
    public double[][] C = new double[3][], R = new double[3][];  // 1/12 倍频程曲线：C 绝对（低于 FMin 是 NaN），R 相对全向（心形、超心）
    public int[] Grade = new int[3]; public double[] Dev = new double[3], DevF = new double[3], DevR = new double[3], Flat = new double[3]; public string Note = ""; public bool Ok;
}

// ---------------------------------------------------------------- 分析：反卷积 → 冲激响应 → 只取第一个反射之前那一段
public static class Ana {
    public const int NB = 4, NF = 92, W = 16384;
    const int P = Sweep.P;
    public static readonly double[] F = MakeF();
    static double[] MakeF() { double[] f = new double[NF]; for (int i = 0; i < NF; i++) f[i] = 100 * Math.Pow(2, i / 12.0); return f; }
    // 设计曲线：麦头座有限元 + 固件处理链（含 96 kHz 采集的高频下垂、80 Hz 高通），声源 0.4 m，硅麦本身当成平直。顺序：全向、心形、超心
    public static readonly double[][] D = {
        new double[] { -1.69, -1.43, -1.20, -1.01, -0.86, -0.73, -0.63, -0.54, -0.47, -0.42, -0.38, -0.34, -0.31, -0.29, -0.27, -0.26, -0.24, -0.24, -0.23, -0.22, -0.22, -0.21, -0.21, -0.20, -0.20, -0.20, -0.19, -0.19, -0.19, -0.19, -0.18, -0.18, -0.17, -0.16, -0.16, -0.15, -0.14, -0.13, -0.11, -0.09, -0.07, -0.05, -0.02, 0.01, 0.05, 0.10, 0.15, 0.21, 0.27, 0.33, 0.40, 0.47, 0.53, 0.59, 0.64, 0.68, 0.70, 0.71, 0.69, 0.64, 0.55, 0.43, 0.31, 0.20, 0.08, -0.07, -0.27, -0.52, -0.88, -1.50, -2.53, -3.90, -5.69, -7.95, -9.25, -8.77, -7.29, -5.14, -3.25, -1.59, -0.72, -0.47, -1.05, -1.93, -3.43, -5.73, -9.62, -14.71, -15.80, -13.73, -12.43, -11.05 },
        new double[] { -1.67, -1.40, -1.17, -0.98, -0.82, -0.68, -0.57, -0.48, -0.41, -0.34, -0.29, -0.25, -0.21, -0.17, -0.15, -0.12, -0.10, -0.09, -0.08, -0.07, -0.07, -0.07, -0.07, -0.07, -0.08, -0.08, -0.09, -0.10, -0.10, -0.11, -0.12, -0.12, -0.13, -0.13, -0.14, -0.14, -0.14, -0.14, -0.14, -0.14, -0.14, -0.13, -0.13, -0.12, -0.11, -0.10, -0.08, -0.07, -0.05, -0.03, -0.00, 0.02, 0.05, 0.08, 0.12, 0.16, 0.20, 0.24, 0.27, 0.31, 0.33, 0.36, 0.39, 0.43, 0.45, 0.47, 0.50, 0.53, 0.56, 0.54, 0.49, 0.44, 0.31, 0.07, -0.16, -0.48, -0.93, -1.34, -1.82, -2.10, -2.27, -2.21, -2.31, -2.46, -2.98, -4.03, -5.84, -8.71, -13.57, -23.37, -22.33, -16.86 },
        new double[] { -1.66, -1.39, -1.16, -0.96, -0.80, -0.66, -0.55, -0.46, -0.38, -0.31, -0.25, -0.20, -0.15, -0.11, -0.08, -0.05, -0.02, -0.00, 0.01, 0.02, 0.03, 0.03, 0.02, 0.02, 0.01, -0.00, -0.02, -0.03, -0.04, -0.05, -0.06, -0.07, -0.08, -0.09, -0.10, -0.10, -0.11, -0.11, -0.11, -0.11, -0.11, -0.11, -0.11, -0.11, -0.10, -0.09, -0.09, -0.07, -0.06, -0.05, -0.03, -0.01, 0.02, 0.05, 0.09, 0.14, 0.20, 0.26, 0.33, 0.39, 0.47, 0.54, 0.62, 0.69, 0.74, 0.79, 0.85, 0.93, 1.01, 1.09, 1.18, 1.28, 1.29, 1.19, 1.02, 0.69, 0.20, -0.40, -1.33, -2.50, -3.93, -4.56, -3.97, -2.68, -1.37, -0.31, 0.18, -0.21, -1.70, -4.26, -8.72, -14.55 }
    };
    public static void Fft(double[] re, double[] im, bool inv) {
        int n = re.Length;
        for (int i = 1, j = 0; i < n; i++) {
            int bit = n >> 1;
            for (; (j & bit) != 0; bit >>= 1) j ^= bit;
            j ^= bit;
            if (i < j) { double t = re[i]; re[i] = re[j]; re[j] = t; t = im[i]; im[i] = im[j]; im[j] = t; }
        }
        double[] cs = new double[n / 2], sn = new double[n / 2];
        for (int i = 0; i < n / 2; i++) { double a = (inv ? 2 : -2) * Math.PI * i / n; cs[i] = Math.Cos(a); sn[i] = Math.Sin(a); }
        for (int len = 2; len <= n; len <<= 1) {
            int h = len >> 1, st = n / len;
            for (int i = 0; i < n; i += len)
                for (int k = 0; k < h; k++) {
                    double c = cs[k * st], s = sn[k * st], ur = re[i + k], ui = im[i + k];
                    double vr = re[i + k + h] * c - im[i + k + h] * s, vi = re[i + k + h] * s + im[i + k + h] * c;
                    re[i + k] = ur + vr; im[i + k] = ui + vi; re[i + k + h] = ur - vr; im[i + k + h] = ui - vi;
                }
        }
        if (inv) for (int i = 0; i < n; i++) { re[i] /= n; im[i] /= n; }
    }
    static double[] xr, xi, wn, md; static object lk = new object();
    static double Edge(double f, double lo0, double lo1, double hi0, double hi1) {
        double a = f <= lo0 ? 0 : f >= lo1 ? 1 : 0.5 - 0.5 * Math.Cos(Math.PI * (f - lo0) / (lo1 - lo0));
        double b = f <= hi0 ? 1 : f >= hi1 ? 0 : 0.5 + 0.5 * Math.Cos(Math.PI * (f - hi0) / (hi1 - hi0));
        return a * b;
    }
    static void Init() {
        lock (lk) {
            if (md != null) return;
            xr = new double[P]; xi = new double[P]; wn = new double[P];
            for (int i = 0; i < P; i++) xr[i] = Sweep.Ref[i];
            Fft(xr, xi, false);
            double mx = 0; for (int i = 0; i < P; i++) mx = Math.Max(mx, xr[i] * xr[i] + xi[i] * xi[i]);
            double[] m = new double[P];
            for (int i = 0; i < P; i++) {
                double f = (i <= P / 2 ? i : P - i) * Sweep.FS / P;
                wn[i] = Edge(f, 45, 75, 19300, 20500) / (xr[i] * xr[i] + xi[i] * xi[i] + 1e-8 * mx);
                m[i] = Edge(f, 900, 1800, 9000, 13000);
            }
            md = m;
        }
    }
    static double Sq(double v) { return v * v; }
    static double Wrap(double d) { d %= P; if (d >= P / 2) d -= P; if (d < -P / 2) d += P; return d; }
    // 把录到的每个周期各反卷积一次，找直达声、信噪比和第一个反射
    public static void Prepare(Take t) {
        Init(); t.N = t.X.Length / P; int n0 = t.N;
        t.Ir = new float[n0][]; t.At = new double[n0]; t.Etc = new double[432];
        double mn = 1e300, mxS = 0, sig = 0, noi = 0;
        for (int b = 0; b < n0; b++) {
            double[] r = new double[P], q = new double[P], r2 = new double[P], q2 = new double[P], e = new double[P];
            for (int i = 0; i < P; i++) r[i] = t.X[b * P + i];
            Fft(r, q, false);
            for (int i = 0; i < P; i++) {
                double a = (r[i] * xr[i] + q[i] * xi[i]) * wn[i], c = (q[i] * xr[i] - r[i] * xi[i]) * wn[i];
                r[i] = a; q[i] = c; r2[i] = a * md[i]; q2[i] = c * md[i];
            }
            Fft(r, q, true); Fft(r2, q2, true);
            t.Ir[b] = new float[P];
            for (int i = 0; i < P; i++) { double s = 0; t.Ir[b][i] = (float)r[i]; for (int k = -2; k <= 2; k++) s += Sq(r2[(i + k + P) & (P - 1)]); e[i] = Math.Sqrt(s / 5); }
            int best = 0; double mx = -1; for (int i = 0; i < P; i++) if (e[i] > mx) { mx = e[i]; best = i; }
            int first = best; for (int k = 120; k > 0; k--) { int i = ((best - k) % P + P) % P; if (e[i] >= 0.5 * mx) { first = i; break; } }
            t.At[b] = first;
            double en = 0, nn = 0; for (int i = -24; i < 72; i++) en += Sq(e[(first + i + P) % P]); for (int i = 0; i < 9600; i++) nn += Sq(e[(first + 40000 + i) % P]);
            sig += en / 96; noi += nn / 9600; mn = Math.Min(mn, en); mxS = Math.Max(mxS, en);
            for (int i = 0; i < 432; i++) t.Etc[i] += Sq(e[(first - 48 + i + P) % P]);
        }
        t.X = null; t.Snr = 10 * Math.Log10(sig / Math.Max(noi, 1e-30)); t.Spread = 10 * Math.Log10(mxS / Math.Max(mn, 1e-30));
        double top = 0; for (int i = 40; i < 72; i++) top = Math.Max(top, t.Etc[i]);
        for (int i = 0; i < 432; i++) t.Etc[i] = 10 * Math.Log10(Math.Max(t.Etc[i] / top, 1e-9));
        t.Span = 0; for (int b = 1; b < n0; b++) t.Span = Math.Max(t.Span, Math.Abs(Wrap(t.At[b] - t.At[0])));
        FindRefl(t);
    }
    // 0.35 ms 以后第一个比前面的谷高 3 dB、又高于 −20 dB 的峰；窗要停在它开始上升的地方
    static void FindRefl(Take t) {
        t.Refl = 99; t.ReflDb = -99; double lo = 1e9; int at = 0;
        for (int i = 58; i < 431; i++) {
            if (t.Etc[i] < lo) { lo = t.Etc[i]; at = i; }
            if (i >= 64 && t.Etc[i] > -20 && t.Etc[i] >= lo + 3 && t.Etc[i] >= t.Etc[i - 1] && t.Etc[i] > t.Etc[i + 1]) {
                int on = i; while (on > at && on > 60 && t.Etc[on] > t.Etc[i] - 10) on--;
                t.Refl = (on - 48) / 48.0; t.ReflDb = t.Etc[i]; return;
            }
        }
    }
    // 直达声前 pre 个样本开始的一段，长 len（从直达声算起），尾部 30 % 渐隐，加到 1/12 倍频程的能量上
    static void AddSpec(double[] o, float[] h, int at, int len) {
        const int pre = 20; int fade = Math.Max(6, (int)(0.3 * len)); double[] r = new double[W], q = new double[W];
        for (int i = 0; i < pre + len; i++) {
            double w = i < 10 ? 0.5 - 0.5 * Math.Cos(Math.PI * i / 10) : i >= pre + len - fade ? 0.5 + 0.5 * Math.Cos(Math.PI * (i - (pre + len - fade)) / fade) : 1;
            r[i] = h[((at - pre + i) % P + P) % P] * w;
        }
        Fft(r, q, false);
        for (int k = 0; k < NF; k++) {
            double lo = F[k] * Math.Pow(2, -1 / 24.0) * W / Sweep.FS, hi = F[k] * Math.Pow(2, 1 / 24.0) * W / Sweep.FS, s = 0; int n = 0;
            for (int i = (int)Math.Ceiling(lo); i <= (int)Math.Floor(hi); i++) { s += r[i] * r[i] + q[i] * q[i]; n++; }
            if (n == 0) { int i = (int)Math.Round(F[k] * W / Sweep.FS); s = r[i] * r[i] + q[i] * q[i]; n = 1; }
            o[k] += s / n;
        }
    }
    static double[] Spec(Take t, int len) { double[] o = new double[NF]; for (int b = 0; b < t.N; b++) AddSpec(o, t.Ir[b], (int)t.At[b], len); return o; }
    // 时间窗：先停在第一个看得见的反射之前；再从短到长试，窗一加长曲线就变，说明混进了低频的反射（例如铺了毛巾的桌面，高频被吸掉、低频还在），退回上一档
    public static int GateLen(Take t) {
        if (t.Gate > 0) return t.Gate;
        int max = (int)Math.Round(48 * Math.Max(0.4, Math.Min(4.0, t.Refl))), g = Math.Min(max, 24); double[] a = Spec(t, g);
        while (g < max) {
            int n = Math.Min(max, (int)Math.Round(g * 1.3)); double[] b = Spec(t, n); double d = 0;
            for (int i = 2; i < NF - 2; i++) if (F[i] >= 1.5 * 48000.0 / g && F[i] <= 12000) { double x = 0, y = 0; for (int j = -2; j <= 2; j++) { x += a[i + j]; y += b[i + j]; } d = Math.Max(d, Math.Abs(10 * Math.Log10(y / x))); }
            if (d > TOL) break;
            g = n; a = b;
        }
        t.Gate = g; return g;
    }
    const double TOL = 0.8;
    public static double FMinOf(Take t) { return 1.5 * 48000.0 / GateLen(t); }
    // 刚测完一项的快速检查。返回 "" 表示可以
    public static string Quick(Take t) {
        Prepare(t);
        if (t.Snr < 25) return "没听到测试声，或者声音太小、房间太吵。";
        if (t.Spread > 1.0 || t.Span > 12) return "测量中有干扰（说话、碰到东西、别的声音）。";
        return "";
    }
    static readonly int[] LEN = { 1152, 576, 288, 144, 72 };     // 24、12、6、3、1.5 ms：算“相对全向”用的窗，频率越低窗越长
    static double Pick(double[][] s, double f, int k, int gate, double[] g) {
        double want = 48000.0 * 4 / f; if (want <= gate || want <= LEN[4]) return g[k];
        if (want >= LEN[0]) return s[0][k];
        for (int i = 0; i < 4; i++) if (want <= LEN[i] && want >= LEN[i + 1]) { double u = Math.Log(want / LEN[i + 1]) / Math.Log(2); return Math.Exp(u * Math.Log(s[i][k]) + (1 - u) * Math.Log(s[i + 1][k])); }
        return g[k];
    }
    static double Third(double[] c, int k) { double s = 0; int n = 0; for (int i = Math.Max(0, k - 2); i <= Math.Min(NF - 1, k + 2); i++) if (!double.IsNaN(c[i])) { s += c[i]; n++; } return s / n; }
    public static Result Solve(Take[] k) {                      // k[模式]
        Result r = new Result(); Take o = k[0]; int gate = GateLen(o);
        r.Gate = gate / 48.0; r.FMin = FMinOf(o); r.Refl = o.Refl; r.ReflDb = o.ReflDb; r.Snr = o.Snr;
        double[][] g = new double[3][]; double[][][] s = new double[3][][];
        for (int m = 0; m < 3; m++) { g[m] = Spec(k[m], gate); s[m] = new double[5][]; for (int i = 0; i < 5; i++) s[m][i] = Spec(k[m], LEN[i]); }
        double a0 = Math.Max(500, r.FMin), a1 = Math.Max(2000, 2.5 * r.FMin), z = 0; int n = 0;
        for (int i = 0; i < NF; i++) if (F[i] >= a0 && F[i] <= a1) { z += 10 * Math.Log10(g[0][i]) - D[0][i]; n++; }
        z /= n;
        for (int m = 0; m < 3; m++) {
            r.C[m] = new double[NF]; r.R[m] = new double[NF];
            for (int i = 0; i < NF; i++) {
                r.C[m][i] = F[i] < r.FMin * 0.999 ? double.NaN : 10 * Math.Log10(g[m][i]) - z;
                if (F[i] >= r.FMin) { r.R[m][i] = 10 * Math.Log10(g[m][i] / g[0][i]); continue; }
                double x = 0, y = 0; const int h = 3;                                  // 低于 FMin：1/2 倍频程能量平均，桌面反射造成的窄谷就不影响了
                for (int j = Math.Max(0, i - h); j <= Math.Min(NF - 1, i + h); j++) { x += Pick(s[m], F[j], j, gate, g[m]) * Math.Pow(10, -(D[m][j] - D[0][j]) / 10); y += Pick(s[0], F[j], j, gate, g[0]); }
                r.R[m][i] = 10 * Math.Log10(x / y) + D[m][i] - D[0][i];
            }
        }
        Judge(r); return r;
    }
    // 和设计曲线比：绝对曲线比 FMin–12 kHz，相对全向比 200 Hz–4 kHz，都按 1/3 倍频程平滑以后看最大差
    static void Judge(Result r) {
        for (int m = 0; m < 3; m++) {
            double dv = 0, df = 0, dr = 0, hi = -99, lo = 99;
            for (int i = 0; i < NF; i++) {
                if (F[i] >= r.FMin && F[i] <= 12100 && D[m][i] > -5) { double d = Third(r.C[m], i) - Third(D[m], i); if (Math.Abs(d) > Math.Abs(dv)) { dv = d; df = F[i]; } }
                if (F[i] >= r.FMin && F[i] <= 10100) { hi = Math.Max(hi, r.C[m][i]); lo = Math.Min(lo, r.C[m][i]); }
                if (m > 0 && F[i] >= 200 && F[i] <= 4100) { double d = Third(r.R[m], i) - Third(D[m], i) + Third(D[0], i); if (Math.Abs(d) > Math.Abs(dr)) dr = d; }
            }
            r.Dev[m] = dv; r.DevF[m] = df; r.DevR[m] = dr; r.Flat[m] = (hi - lo) / 2;
            r.Grade[m] = Math.Abs(dv) <= 4 && Math.Abs(dr) <= 3 ? 2 : Math.Abs(dv) <= 8 && Math.Abs(dr) <= 5 ? 1 : 0;
        }
        // 全向在 6.3–8 kHz 有一个约 9 dB 的坑，心形、超心没有：用它核对 MODE 是不是真的在该在的位置
        double[] q = new double[3]; int nq = 0;
        for (int i = 0; i < NF; i++) if (F[i] >= 6300 && F[i] <= 8000) { nq++; for (int m = 1; m < 3; m++) q[m] += r.C[m][i] - r.C[0][i]; }
        q[1] /= nq; q[2] /= nq;
        if (q[1] < -3 || q[2] < -3) { r.Note = "心形或超心在 7 kHz 有全向才有的坑，全向反而没有：MODE 的顺序拨反了，或者第一项不在全向。"; r.Grade[0] = 0; r.Grade[q[1] < -3 ? 1 : 2] = 0; }
        else if (q[1] < 3 && q[2] < 3) { r.Note = "三种模式在 7 kHz 几乎一样：MODE 多半没有真的拨动（应该是全向有一个约 9 dB 的坑，另外两种没有）。"; r.Grade[1] = r.Grade[2] = 0; }
        else if (q[1] < 3) { r.Note = "心形和全向在 7 kHz 几乎一样：MODE 多半没拨到心形。"; r.Grade[1] = 0; }
        else if (q[2] < 3) { r.Note = "超心和全向在 7 kHz 几乎一样：MODE 多半没拨到超心。"; r.Grade[2] = 0; }
        r.Ok = r.Grade[0] == 2 && r.Grade[1] == 2 && r.Grade[2] == 2;
    }
}

// ---------------------------------------------------------------- 模拟（只用来测试向导本身）
public class SimMic : Mic {
    Thread t2; volatile bool st2; public Speaker Spk; public volatile int Mode; public volatile int ReflAt = 62; public volatile bool Muted; volatile int hold; Random r = new Random(3); long n0;
    static float[][] sig = new float[3][];
    // 按设计曲线做一个最小相位的滤波器，和扫频做循环卷积，得到每种模式的周期信号
    static float[] Make(int m) {
        const int P = Sweep.P; double[] a = new double[P], b = new double[P];
        for (int i = 0; i < P; i++) { double f = Math.Max(1, (i <= P / 2 ? i : P - i)) * 48000.0 / P, u = Math.Max(0, Math.Min(Ana.NF - 1.001, 12 * Math.Log(f / 100) / Math.Log(2))); int k = (int)u; a[i] = (Ana.D[m][k] * (k + 1 - u) + Ana.D[m][k + 1] * (u - k)) * Math.Log(10) / 20; }
        Ana.Fft(a, b, true); for (int i = 1; i < P / 2; i++) { a[i] *= 2; b[i] = 0; } for (int i = P / 2 + 1; i < P; i++) { a[i] = 0; b[i] = 0; } b[0] = b[P / 2] = 0;
        Ana.Fft(a, b, false); double[] x = new double[P], y = new double[P]; for (int i = 0; i < P; i++) x[i] = Sweep.Ref[i];
        Ana.Fft(x, y, false); for (int i = 0; i < P; i++) { double g = Math.Exp(a[i]), c = g * Math.Cos(b[i]), s = g * Math.Sin(b[i]), p = x[i] * c - y[i] * s; y[i] = x[i] * s + y[i] * c; x[i] = p; }
        Ana.Fft(x, y, true); float[] o = new float[P]; for (int i = 0; i < P; i++) o[i] = (float)x[i]; return o;
    }
    public override void Start(string id) { st2 = false; for (int m = 0; m < 3; m++) if (sig[m] == null) sig[m] = Make(m); Ok = true; t2 = new Thread(Loop); t2.IsBackground = true; t2.Start(); }
    public override void Stop() { st2 = true; if (t2 != null) { t2.Join(500); t2 = null; } Ok = false; }
    public void SetMode(int m) { Mode = m; hold = 240; }
    void Loop() {
        double next = Now; const int P = Sweep.P;
        while (!st2) {
            next += 0.01;
            double lv = Spk.On ? Math.Pow(10, (Spk.LevelDb - 10) / 20) : 0, amb = Math.Pow(10, -86 / 20.0); float[] w = sig[Mode];
            int[] x = new int[480];
            for (int i = 0; i < 480; i++, n0++) {
                double v = amb * (r.NextDouble() - 0.5) * 3.4;
                if (Spk.Kind == 1) v += lv * (w[(n0 + 7 * P - 5000) % P] + 0.3 * w[(n0 + 7 * P - 5000 - ReflAt) % P] + 0.12 * w[(n0 + 7 * P - 5700) % P]);
                else v += lv * (r.NextDouble() - 0.5) * 3.4;
                x[i] = ((int)(v * 2147483648.0)) | 256;
                if (Muted || hold > 0) { x[i] = 0; if (hold > 0) hold--; }
            }
            Feed(x, 480);
            double q = next - Now; if (q > 0) Thread.Sleep((int)(q * 1000) + 1);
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
    static readonly string[] STEPS = { "测的是什么", "准备和摆放", "调音量", "看反射，调摆法", "测三种模式", "看结果" };
    public static readonly string[] MODES = { "全向", "心形", "超心" };
    static readonly string[] POS = { "靠前那档，圆形图标", "中间那档，心形图标", "靠后那档，带小尾巴的图标" };
    static readonly Color ACC = Color.FromArgb(0, 121, 140), INK = Color.FromArgb(34, 40, 49), DIM = Color.FromArgb(98, 106, 116), GRID = Color.FromArgb(228, 231, 235),
                          GOOD = Color.FromArgb(34, 139, 84), BAD = Color.FromArgb(196, 60, 50), WARN = Color.FromArgb(176, 112, 0);
    static readonly Color[] SER = { Color.FromArgb(42, 120, 214), Color.FromArgb(235, 104, 52), Color.FromArgb(27, 175, 122) };
    const double COUNT = 5, PRE = 1.9;                        // 倒数 5 s；放音 1.9 s（一个多周期）以后再开始录
    public Mic mic; public Speaker spk; bool sim; string dir;
    float k; int step; Label title, body, big, status; BufPanel side, pic, meter, list, res, etc; Button back, next, extra1, extra2;
    ComboBox cbMic, cbSpk; Label lbMic, lbSpk; TrackBar vol; Label volLb; System.Windows.Forms.Timer timer;
    double tFloor = -1, floorDb = -150, tRetry, tCut; bool gotFloor; float micVol; string serial = "";
    int sub; string phase = "wait", why = ""; double tPh; int evMark;
    Take[] takes = new Take[3]; Take cur, live; bool recLive; double tLive; public Result Res; int hover = -1; double spl0 = -1, saveAt = -1;
    StringBuilder log = new StringBuilder(); string stamp = DateTime.Now.ToString("yyyyMMdd_HHmmss");

    int S(double v) { return (int)Math.Round(v * k); }
    Font F(double pt, bool bold) { return new Font("Microsoft YaHei UI", (float)pt, bold ? FontStyle.Bold : FontStyle.Regular); }

    public Wizard(bool simulate, string folder) {
        sim = simulate; dir = folder;
        spk = sim ? (Speaker)new SimSpeaker() : new Speaker();
        mic = sim ? (Mic)new SimMic() : new Mic();
        if (sim) ((SimMic)mic).Spk = spk;
        using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) k = g.DpiX / 96f;
        Text = "游戏麦克风频响测试"; BackColor = Color.White; ForeColor = INK; Font = F(10.5, false);
        ClientSize = new Size(S(1080), S(780)); FormBorderStyle = FormBorderStyle.FixedSingle; MaximizeBox = false; StartPosition = FormStartPosition.CenterScreen;
        KeyPreview = true;
        side = P(0, 0, 220, 780); side.BackColor = Color.FromArgb(244, 246, 248); side.Paint += PaintSide;
        title = L(250, 22, 800, 44, 20, true);
        body = L(250, 72, 800, 250, 12.5, false);
        big = L(250, 570, 800, 66, 22, true); big.TextAlign = ContentAlignment.MiddleLeft;
        pic = P(250, 440, 800, 190); pic.Paint += PaintPic;
        list = P(250, 230, 800, 108); list.Paint += PaintList;
        etc = P(250, 260, 800, 300); etc.Paint += PaintEtc;
        res = P(250, 106, 800, 530); res.Paint += PaintRes; res.MouseMove += delegate(object s, MouseEventArgs e) { Hover(e.X, e.Y); }; res.MouseLeave += delegate { Hover(-1, -1); };
        meter = P(250, 646, 800, 58); meter.Paint += PaintMeter;
        lbMic = L(250, 642, 110, 30, 11, false); lbMic.Text = "麦克风："; lbSpk = L(250, 676, 110, 30, 11, false); lbSpk.Text = "音箱接在：";
        cbMic = new ComboBox(); cbMic.DropDownStyle = ComboBoxStyle.DropDownList; cbMic.SetBounds(S(360), S(640), S(690), S(30)); Controls.Add(cbMic);
        cbSpk = new ComboBox(); cbSpk.DropDownStyle = ComboBoxStyle.DropDownList; cbSpk.SetBounds(S(360), S(674), S(690), S(30)); Controls.Add(cbSpk);
        cbMic.SelectedIndexChanged += delegate { OpenMic(); }; cbSpk.SelectedIndexChanged += delegate { OpenSpk(); };
        vol = new TrackBar(); vol.Minimum = -70; vol.Maximum = -15; vol.Value = -60; vol.TickFrequency = 5; vol.SetBounds(S(400), S(420), S(650), S(45));
        vol.ValueChanged += delegate { spk.LevelDb = vol.Value; }; Controls.Add(vol);
        volLb = L(250, 424, 150, 30, 11, false);
        status = L(250, 706, 800, 22, 9.5, false); status.ForeColor = DIM;
        back = B("上一步", 250, 730, 110, 40); next = B("下一步", 940, 730, 110, 40);
        extra1 = B("", 620, 730, 310, 40); extra2 = B("", 440, 730, 170, 40);
        next.BackColor = ACC; next.ForeColor = Color.White;
        back.Click += delegate { Go(step - 1); }; next.Click += delegate { Next(); };
        extra1.Click += delegate { Extra1(); }; extra2.Click += delegate { Extra2(); };
        timer = new System.Windows.Forms.Timer(); timer.Interval = 50; timer.Tick += delegate { try { Tick(); } catch (Exception e) { status.Text = e.Message; } };
        Log("频响测试记录 " + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + (sim ? "（模拟）" : ""));
        Load += delegate { FillDevices(); Go(0); timer.Start(); };
        FormClosing += delegate { timer.Stop(); spk.On = false; spk.Stop(); mic.Stop(); };
        KeyDown += delegate(object s, KeyEventArgs e) { if (e.KeyCode == Keys.Space && step == 4) { Extra1(); e.Handled = e.SuppressKeyPress = true; } };
    }
    BufPanel P(double x, double y, double w, double h) { BufPanel p = new BufPanel(); p.SetBounds(S(x), S(y), S(w), S(h)); Controls.Add(p); return p; }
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
        FillMic();
        string def = Audio.DefaultId(0);
        foreach (Dev d in Audio.List(0)) { cbSpk.Items.Add(d); if (d.Id == def) cbSpk.SelectedIndex = cbSpk.Items.Count - 1; }
    }
    void FillMic() { foreach (Dev d in Audio.List(1)) if (d.Serial != "" || d.Name.Contains("Gaming Mic")) cbMic.Items.Add(d); if (cbMic.Items.Count > 0) cbMic.SelectedIndex = 0; }
    void OpenMic() { Dev d = cbMic.SelectedItem as Dev; if (d == null) return; serial = d.Serial; mic.Start(d.Id); tRetry = Mic.Now; micVol = sim ? 0 : Audio.VolumeDb(d.Id); }
    void OpenSpk() { Dev d = cbSpk.SelectedItem as Dev; if (d == null) return; spk.On = false; spk.Start(d.Id); }
    double Spl(double db) { return db + 3 + 120 - micVol; }          // IM73D122：120 dB SPL = 满幅正弦；GAIN 拧到底 = 0 dB

    public int Step { get { return step; } }
    public string Phase { get { return phase; } }
    public int Sub { get { return sub; } }
    public string BigText { get { return big.Text; } }
    public bool NextEnabled { get { return next.Enabled && next.Visible; } }

    public void Go(int s) {
        if (s < 0 || s >= STEPS.Length) return;
        step = s; spk.On = false; mic.CancelRec(); recLive = false;
        big.Text = ""; big.ForeColor = INK; body.ForeColor = INK; body.Font = F(12.5, false);
        back.Visible = s > 0; next.Visible = true; next.Text = "下一步"; next.Enabled = true;
        extra1.Visible = extra2.Visible = vol.Visible = volLb.Visible = cbMic.Visible = cbSpk.Visible = lbMic.Visible = lbSpk.Visible = false;
        meter.Visible = s == 2 || s == 4; pic.Visible = s == 1; list.Visible = s == 4; res.Visible = s == 5; etc.Visible = s == 3;
        title.Text = (s + 1) + ". " + STEPS[s];
        body.SetBounds(S(250), S(72), S(800), S(s == 0 ? 630 : s == 1 ? 366 : s == 3 ? 186 : s == 4 ? 150 : 300)); big.SetBounds(S(250), S(s == 5 ? 62 : s == 4 ? 380 : 570), S(800), S(s == 5 ? 42 : 66));
        switch (s) {
        case 0:
            body.Text = "测麦克风正前方的频响曲线：同样响的声音，各个频率录下来差多少 dB。全向、心形、超心各测一遍。\n\n" +
                "怎么测：音箱放扫频声（50 Hz–20 kHz），麦克风录下来，只取直达声，把桌面、墙的反射切掉。" +
                "反射来得越早，能测的最低频率就越高，所以摆法很关键，第 4 步会实时告诉你这个摆法能测到多低。\n\n" +
                "结果有两张图：\n" +
                "  • 频响：三条实测曲线，虚线是设计值（外壳声学仿真 + 固件的滤波）。误差约 ±2 dB，主要来自音箱自己（真力 8330A 标称 ±1.5 dB）和没切干净的反射。\n" +
                "  • 心形、超心比全向多多少：音箱和房间的影响基本抵消，200 Hz 以上都能看，误差约 ±2 dB。\n\n" +
                "先知道几件事：\n" +
                "  • 全向在 7 kHz 附近有一个 9 dB 的坑，是麦头座前端面的反射，设计值里就有。\n" +
                "  • 100 Hz 以下固件有 80 Hz 高通；500 Hz 以下房间影响太大，家里测不准绝对值。\n\n" +
                "全程大约 5 分钟。不往麦克风里写任何东西，也不保存录音。";
            break;
        case 1:
            body.Font = F(11.5, false);
            body.Text = "• 海绵套好，只响一只音箱，关掉风扇、空调和正在用麦克风的程序。\n" +
                "• 用 GLM 做过房间校准的话，先在 GLM 里暂时关掉校准，不然校准的曲线也会测进去。测完再打开。\n" +
                "• 按 MUTE 开麦（白灯亮、红灯灭），降噪灯灭，GAIN 逆时针拧到底，MODE 拨到全向。测的过程中 GAIN 不要动。\n" +
                "• 麦头离音箱 40–50 cm，放水平，海绵尖端正对音箱，高度对着高低音单元之间。\n" +
                "• 摆法任选一种，越往后能测得越低：\n" +
                "    ① 就放在桌上：约 3 kHz 以上\n" +
                "    ② 音箱和麦克风都垫高 20 cm 左右（纸箱、两摞书），中间桌面空着：约 1 kHz 以上\n" +
                "    ③ 音箱放到桌边朝外，麦克风放到桌子外面（椅子上垫高到同一高度），两者之间没有桌面：约 400 Hz 以上\n" +
                "• 麦头周围 50 cm 以内不要有显示器、墙、人。";
            lbMic.Visible = cbMic.Visible = lbSpk.Visible = cbSpk.Visible = true; next.Enabled = false;
            break;
        case 2:
            body.Text = "先安静 3 秒，量一下房间噪声。\n然后向导放粉红噪声，从很小的声音开始。\n\n" +
                "把下面的滑块慢慢往右拉，让电平条进到绿色区（72–84 dB），声音大约和凑近说话一样响。\n" +
                "电平不动的话，检查音箱和 Windows 的音量、“音箱接在”选得对不对。";
            vol.Visible = volLb.Visible = true; spk.Kind = 0; vol.Value = -60; spk.LevelDb = -60; tFloor = Mic.Now; gotFloor = false; next.Enabled = false;
            break;
        case 3:
            body.Text = "音箱一直在放扫频声，每 1.4 秒更新一次。横轴是直达声以后的时间，鼓起来的包就是反射。绿色是能用的时间窗，越长越好。\n\n" +
                "可以边挪边看：垫高、把麦头往上抬、桌面铺厚毛巾、旁边的东西拿开。\n满意了手拿开，等数字稳定，点“下一步”。不用追求完美，3 kHz 以上也能看出高频对不对。";
            spk.Kind = 1; spk.LevelDb = vol.Value; spk.On = true; tLive = Mic.Now; live = null; next.Enabled = false; evMark = mic.ModeEvents;
            break;
        case 4:
            body.Text = "麦头别动。拨 MODE 时扶住底座，拨好以后手拿开，人离麦头 1 米左右，别出声。\n" +
                "第一次不用拨，确认在全向就按空格。拿不准的话，拨开再拨回来，电平表亮 1 段就是全向。\n" +
                "后面两次拨到位以后，向导自己发现，5 秒以后自动开始测。";
            spk.Kind = 1; spk.LevelDb = vol.Value; sub = 0; next.Visible = false; extra1.Visible = extra2.Visible = true;
            for (int i = 0; i < 3; i++) takes[i] = null;
            Wait("");
            break;
        case 5:
            Finish();
            break;
        }
        side.Invalidate(); pic.Invalidate(); meter.Invalidate(); list.Invalidate(); res.Invalidate(); etc.Invalidate(); ActiveControl = null;
    }
    void Wait(string reason) { phase = reason == "" ? "wait" : "bad"; why = reason; spk.On = false; evMark = mic.ModeEvents; mic.CancelRec(); cur = null; list.Invalidate(); }
    void Next() {
        if (step == 5) { Close(); return; }
        if (step == 2) {
            spl0 = Spl(mic.Db(1, false));
            Log(string.Format("音箱 {0}，播放电平 {1} dBFS，麦头处约 {2:F0} dB SPL，信噪比 {3:F0} dB（300 Hz–4 kHz）", cbSpk.Text, vol.Value, spl0, mic.Db(1, true) - floorDb));
        }
        Go(step + 1);
    }
    public void Extra1() {
        if (step == 4) { if (phase == "wait" || phase == "bad") Count(); }
        else if (step == 5) Go(4);
    }
    public void Extra2() {
        if (step == 5) { Go(3); return; }
        if (step == 4 && (phase == "wait" || phase == "bad") && sub > 0) {       // 重测上一项
            sub--; takes[sub] = null; Wait("");
            why = "把 MODE 拨回" + MODES[sub] + "再测一次";
        }
    }
    void Count() { phase = "count"; tPh = Mic.Now; evMark = mic.ModeEvents; why = ""; list.Invalidate(); }

    void Save() {
        try {
            string d = Path.Combine(dir, "记录"); Directory.CreateDirectory(d);
            string f = Path.Combine(d, stamp + "_" + (serial.Length >= 8 ? serial.Substring(0, 8) : "unknown"));
            File.WriteAllText(f + ".txt", log.ToString() + "芯片 ID " + serial + "\r\n", new UTF8Encoding(true));
            if (Res != null) Shot(f + ".png");
        } catch { }
    }
    static string Db(double v) { return double.IsNaN(v) ? "—" : Math.Abs(v) < 0.05 ? "0.0" : v.ToString("+0.0;−0.0"); }
    static string Hz(double f) { return f >= 1000 ? (f / 1000).ToString(f >= 9950 ? "0" : "0.0") + " kHz" : f.ToString("0") + " Hz"; }
    static string GradeText(int g) { return g == 2 ? "✓ 正常" : g == 1 ? "△ 有点偏" : "✗ 差得多"; }
    string Where(Take t) { return t.Refl < 90 && t.Gate >= (int)(48 * t.Refl) - 1 ? string.Format("第一个反射晚 {0:0.0} ms（多走 {1:F0} cm），比直达声低 {2:F0} dB", t.Refl, t.Refl * 34.3, -t.ReflDb) : string.Format("{0:0.0} ms 以后混进了低频的反射", t.Gate / 48.0); }
    void Finish() {
        body.SetBounds(S(250), S(638), S(800), S(88)); body.Font = F(10, false);
        back.Visible = false; next.Text = "完成"; extra1.Visible = extra2.Visible = true; extra1.Text = "不动摆法，重测"; extra2.Text = "换个摆法重测";
        Res = Ana.Solve(takes);
        int worst = 2; for (int m = 0; m < 3; m++) worst = Math.Min(worst, Res.Grade[m]);
        big.ForeColor = worst == 2 ? GOOD : worst == 1 ? WARN : BAD;
        big.Text = worst == 2 ? "✓ 频响和设计一致" : worst == 1 ? "△ 大体对，有几处和设计差得多一点" : "✗ 和设计差得多，看下面的说明";
        StringBuilder n = new StringBuilder();
        if (Res.Note != "") n.Append(Res.Note + "重测一遍。\n");
        else if (worst < 2) {
            for (int m = 0; m < 3; m++) if (Res.Grade[m] < 2) n.Append(string.Format("{0}在 {1} 比设计{2} {3:0.0} dB；", MODES[m], Hz(Res.DevF[m]), Res.Dev[m] > 0 ? "高" : "低", Math.Abs(Res.Dev[m])));
            n.Append("先看海绵、声孔有没有挡住，麦头有没有正对音箱，GLM 校准关了没有，再重测一遍。\n");
        }
        if (Res.FMin > 1500) n.Append(string.Format("这个摆法只能看 {0} 以上的绝对值，想看更低的，点“换个摆法重测”，垫高或者移到桌边。\n", Hz(Res.FMin)));
        n.Append("实线是实测，虚线是设计值（把硅麦本身当成平直）。绝对曲线误差约 ±2 dB，音箱自己的起伏也算在里面；“比全向多多少”的误差约 ±2 dB。灰色区是这个摆法测不到的。");
        body.Text = n.ToString(); Log("说明：" + (Res.Note == "" ? "无" : Res.Note));
        Log(string.Format("时间窗 {0:0.00} ms，绝对曲线从 {1:F0} Hz 起有效；{2}；信噪比 {3:F0} dB", Res.Gate, Res.FMin, Where(takes[0]), Res.Snr));
        Log("模式\t到 10 kHz 的起伏 ±dB\t和设计最大差 dB（1/3 倍频程，到 12 kHz）\t在哪\t比全向多多少，和设计最大差 dB（200 Hz–4 kHz）\t结论");
        for (int m = 0; m < 3; m++) Log(string.Format("{0}\t{1:0.0}\t{2}\t{3}\t{4}\t{5}", MODES[m], Res.Flat[m], Db(Res.Dev[m]), Hz(Res.DevF[m]), m == 0 ? "—" : Db(Res.DevR[m]), GradeText(Res.Grade[m])));
        Log(string.Format("放音 / 采集中断次数 {0} / {1}；自动发现拨动 MODE {2} 次", spk.Under, Math.Max(0, mic.Disc - 1), mic.ModeEvents));
        Log("频率 Hz\t全向\t心形\t超心\t设计全向\t设计心形\t设计超心\t心形−全向\t超心−全向（dB，1/12 倍频程；全向 " + Hz(Math.Max(500, Res.FMin)) + " 附近对齐设计；— 表示这个摆法测不到）");
        for (int i = 0; i < Ana.NF; i++) Log(string.Format("{0:F0}\t{1}\t{2}\t{3}\t{4}\t{5}\t{6}\t{7}\t{8}", Ana.F[i], Db(Res.C[0][i]), Db(Res.C[1][i]), Db(Res.C[2][i]), Db(Ana.D[0][i]), Db(Ana.D[1][i]), Db(Ana.D[2][i]), Db(Res.R[1][i]), Db(Res.R[2][i])));
        res.Invalidate(); status.Text = ""; saveAt = Mic.Now + 0.3;
    }

    void Tick() {
        double now = Mic.Now, zero = mic.ZeroSec; string st = "";
        if (step != 0 && step != 5) {
            if (cbMic.Items.Count == 0) { st = "没找到麦克风：插好 USB、打开 POWER。"; if (now - tRetry > 2) { tRetry = now; FillMic(); } }
            else if (!mic.Ok) { st = mic.Error != "" ? "麦克风：" + mic.Error : "正在打开麦克风……"; if (mic.Error != "" && now - tRetry > 2) RefreshMic(); }
            else st = "麦克风正常（独占采集，不保存声音）" + (micVol < -0.4 ? string.Format("；Windows 录音音量 {0:F1} dB，已折算", micVol) : "") + (serial != "" ? "；芯片 ID " + serial : "");
            if (spk.Error != "") st += "   音箱：" + spk.Error;
        }
        status.ForeColor = DIM; status.Text = st;
        switch (step) {
        case 1:
            next.Enabled = mic.Ok && zero < 0.3 && cbSpk.SelectedItem != null;
            if (!mic.Ok) status.ForeColor = BAD;
            else if (zero >= 0.3) { status.ForeColor = BAD; status.Text = "现在是闭麦（红灯）：按一下 MUTE 开麦。"; }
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
        case 3: TickLive(now, zero); break;
        case 4: TickMeas(now, zero); break;
        case 5: if (saveAt > 0 && now > saveAt) { saveAt = -1; Save(); } break;
        }
        meter.Invalidate();
    }
    // 第 4 步：一个周期一个周期地测，显示反射
    void TickLive(double now, double zero) {
        if (!mic.Ok) { big.ForeColor = BAD; big.Text = "麦克风断开了"; next.Enabled = false; recLive = false; return; }
        if (zero > 0.3) { big.ForeColor = BAD; big.Text = "闭麦了，按一下 MUTE"; next.Enabled = false; recLive = false; mic.CancelRec(); tLive = now; return; }
        if (now - tLive < PRE) { if (live == null) { big.ForeColor = DIM; big.Text = "正在测……"; } return; }
        if (!recLive) { mic.StartRec(Sweep.P); recLive = true; return; }
        if (!mic.RecDone) return;
        Take t = new Take(); t.X = mic.TakeRec(out t.Start); recLive = false; Ana.Prepare(t);
        if (t.Snr < 25) { big.ForeColor = BAD; big.Text = "没听清测试声，检查音箱和音量"; live = null; next.Enabled = false; etc.Invalidate(); return; }
        Ana.GateLen(t); live = t; double f = Ana.FMinOf(t); next.Enabled = true; etc.Invalidate();
        big.ForeColor = f <= 600 ? GOOD : f <= 1500 ? ACC : WARN;
        big.Text = "能测 " + Hz(f) + " 以上" + (f <= 600 ? "，很好" : f <= 1500 ? "，可以" : "，反射来得太早，垫高会好很多");
    }
    void TickMeas(double now, double zero) {
        int m = sub; string want = "MODE 拨到" + MODES[m] + "（" + POS[m] + "）";
        extra1.Visible = phase == "wait" || phase == "bad"; extra2.Visible = extra1.Visible && sub > 0; extra2.Text = "重测上一项";
        extra1.Text = sub == 0 ? "开始测" + MODES[m] + "（空格）" : "已经拨好，开始（空格）"; back.Visible = extra1.Visible;
        if (!mic.Ok) { if (phase != "wait") Wait("麦克风断开了"); big.ForeColor = BAD; big.Text = "麦克风断开了，重新连好再测"; return; }
        if (zero > 0.3) { if (phase == "count" || phase == "meas") Wait("闭麦了"); big.ForeColor = BAD; big.Text = "闭麦了，按一下 MUTE"; return; }
        switch (phase) {
        case "wait": case "bad":
            if (phase == "bad") { big.ForeColor = BAD; big.Text = why; }
            else if (why != "") { big.ForeColor = WARN; big.Text = why; }
            else if (sub > 0) { big.ForeColor = ACC; big.Text = want; }
            else { big.ForeColor = ACC; big.Text = "确认 MODE 在全向，按空格"; }
            if (mic.ModeEvents != evMark) { evMark = mic.ModeEvents; if (sub > 0 || why != "") Count(); }
            break;
        case "count":
            if (mic.ModeEvents != evMark) { evMark = mic.ModeEvents; tPh = now; }
            double left = COUNT - (now - tPh);
            big.ForeColor = ACC; big.Text = string.Format("手拿开，别出声…… {0:F0}", Math.Ceiling(Math.Max(left, 0)));
            if (left <= 0) { phase = "meas"; tPh = now; spk.Kind = 1; spk.On = true; cur = null; list.Invalidate(); }
            break;
        case "meas":
            double t = now - tPh;
            big.ForeColor = ACC; big.Text = string.Format("正在测{0}，别动…… {1:F0}", MODES[m], Math.Ceiling(Math.Max(0, PRE + Ana.NB * Sweep.P / 48000.0 - t)));
            if (mic.ModeEvents != evMark || zero > 0.02) { Wait("碰到了 MODE 或 MUTE，重测这一项"); break; }
            if (t > 15) { Wait("麦克风没有数据，重测这一项"); break; }
            if (cur == null && t >= PRE) { cur = new Take(); cur.Mode = m; mic.StartRec(Ana.NB * Sweep.P); cur.GlitchAt = mic.Disc + spk.Under; }
            if (cur != null && mic.RecDone) {
                spk.On = false; cur.X = mic.TakeRec(out cur.Start);
                int gl = mic.Disc + spk.Under; bool broke = gl != cur.GlitchAt; cur.GlitchAt = gl;
                big.Text = "算一下……"; big.Refresh();
                string q = broke ? "放音或采集断了一下。" : Ana.Quick(cur);
                Log(string.Format("{0}：{1}（四个周期相差 {2:F1} dB，信噪比 {3:F0} dB）", MODES[m], q == "" ? "完成" : q, cur.Spread, cur.Snr));
                if (q != "") { Wait(q + "重测这一项"); break; }
                takes[m] = cur; cur = null;
                if (sub < 2) { sub++; Wait(""); } else Go(5);
            }
            break;
        }
    }
    void RefreshMic() {
        tRetry = Mic.Now; string id = cbMic.SelectedItem != null ? ((Dev)cbMic.SelectedItem).Id : "";
        bool still = false; foreach (Dev d in Audio.List(1)) if (d.Id == id) still = true;
        if (still) OpenMic(); else { cbMic.Items.Clear(); mic.Stop(); }
    }

    // ---- 画图
    static StringFormat Fmt(StringAlignment a) { StringFormat f = new StringFormat(); f.Alignment = a; f.LineAlignment = StringAlignment.Center; f.FormatFlags = StringFormatFlags.NoWrap; return f; }
    static void Smooth(Graphics g) { g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit; }
    void PaintSide(object s, PaintEventArgs e) {
        Graphics g = e.Graphics; Smooth(g);
        using (Font f1 = F(13, true), f = F(10.5, false), fb = F(10.5, true)) {
            g.DrawString("频响测试", f1, new SolidBrush(ACC), S(20), S(26));
            for (int i = 0; i < STEPS.Length; i++) {
                int y = S(86 + i * 50); bool on = i == step;
                Rectangle c = new Rectangle(S(20), y, S(26), S(26));
                using (SolidBrush b = new SolidBrush(on ? ACC : i < step ? GOOD : Color.FromArgb(214, 220, 226))) g.FillEllipse(b, c);
                g.DrawString(i < step ? "✓" : "" + (i + 1), fb, i <= step ? Brushes.White : Brushes.DimGray, c, Fmt(StringAlignment.Center));
                g.DrawString(STEPS[i], on ? fb : f, new SolidBrush(on ? INK : DIM), S(54), y + S(3));
            }
        }
    }
    void PaintList(object s, PaintEventArgs e) {
        Graphics g = e.Graphics; Smooth(g); int w = (list.Width - S(24)) / 3, h = list.Height - 1;
        using (Font fb = F(12, true), f = F(10, false))
            for (int m = 0; m < 3; m++) {
                int x = m * (w + S(12)); bool on = m == sub, done = takes[m] != null;
                Rectangle r = new Rectangle(x + 1, 1, w - 3, h - 3);
                using (SolidBrush b = new SolidBrush(on ? Color.FromArgb(232, 244, 246) : Color.FromArgb(250, 251, 252))) g.FillRectangle(b, r);
                using (Pen p = new Pen(on ? ACC : GRID, on ? S(2) : 1)) g.DrawRectangle(p, r);
                using (SolidBrush b = new SolidBrush(SER[m])) g.FillEllipse(b, x + S(20), S(22), S(14), S(14));
                g.DrawString((m + 1) + ". " + MODES[m], fb, new SolidBrush(INK), x + S(44), S(16));
                g.DrawString(POS[m], f, new SolidBrush(DIM), x + S(20), S(44));
                string t = done ? "✓ 完成" : !on ? "等待" : phase == "meas" ? "正在测……" : phase == "count" ? "准备……" : phase == "bad" ? "! 重测" : "轮到它了";
                g.DrawString(t, f, new SolidBrush(done ? GOOD : on ? (phase == "bad" ? BAD : ACC) : DIM), x + S(20), S(70));
            }
    }
    void Speaker2(Graphics g, int x, int y) {                       // 侧视的音箱：左下角 (x, y)
        using (SolidBrush b = new SolidBrush(Color.FromArgb(60, 66, 74))) g.FillRectangle(b, x, y - S(56), S(36), S(56));
        using (SolidBrush b = new SolidBrush(Color.FromArgb(120, 128, 138))) { g.FillRectangle(b, x + S(34), y - S(50), S(4), S(12)); g.FillRectangle(b, x + S(34), y - S(32), S(4), S(24)); }
    }
    void Mic2(Graphics g, int x, int y, int hy) {                   // 侧视的麦克风：底座中心 x、底 y，麦头高度 hy，朝左
        using (Pen p = new Pen(Color.FromArgb(90, 98, 108), S(4))) { p.StartCap = p.EndCap = LineCap.Round; g.DrawBezier(p, x, y - S(12), x, hy + S(4), x - S(2), hy, x - S(26), hy); }
        using (SolidBrush b = new SolidBrush(Color.FromArgb(90, 98, 108))) g.FillRectangle(b, x - S(22), y - S(12), S(44), S(12));
        using (SolidBrush b = new SolidBrush(Color.FromArgb(28, 30, 34))) g.FillEllipse(b, x - S(52), hy - S(8), S(28), S(16));
    }
    void PaintPic(object s, PaintEventArgs e) {                     // 三种摆法的侧视图
        Graphics g = e.Graphics; Smooth(g); int w = pic.Width / 3; string[] cap = { "① 放在桌上：约 3 kHz 以上", "② 都垫高 20 cm：约 1 kHz 以上", "③ 桌边朝外：约 400 Hz 以上" };
        using (Font f = F(9.5, true), fs = F(8.5, false)) using (SolidBrush wood = new SolidBrush(Color.FromArgb(196, 176, 150)), box = new SolidBrush(Color.FromArgb(222, 214, 200)), ink = new SolidBrush(INK), dim = new SolidBrush(DIM)) using (Pen dir2 = new Pen(GOOD, S(2)), rf = new Pen(WARN, S(1.5))) {
            rf.DashStyle = DashStyle.Dash; dir2.CustomEndCap = new AdjustableArrowCap(4, 4);
            for (int i = 0; i < 3; i++) {
                int x0 = i * w; g.FillRectangle(new SolidBrush(Color.FromArgb(250, 251, 252)), x0 + 1, 0, w - S(8), pic.Height - 1); g.DrawRectangle(new Pen(GRID), x0 + 1, 0, w - S(8), pic.Height - 1);
                g.DrawString(cap[i], f, ink, x0 + S(10), S(8));
                int desk = S(150), by = i == 1 ? desk - S(34) : i == 2 ? S(110) : desk, hy = by - S(30), sx = x0 + S(24), mx = x0 + S(212), hx = mx - S(52);
                if (i == 2) { g.FillRectangle(wood, x0 + S(10), by, S(62), S(8)); g.FillRectangle(wood, x0 + S(18), by + S(8), S(6), S(66)); g.FillRectangle(box, mx - S(30), by, S(60), S(44)); g.FillRectangle(wood, mx - S(34), by + S(44), S(68), S(6)); g.DrawString("椅子 + 纸箱", fs, dim, mx - S(34), by + S(52)); }
                else g.FillRectangle(wood, x0 + S(10), desk, w - S(28), S(8));
                if (i == 1) { g.FillRectangle(box, sx - S(6), by, S(48), S(34)); g.FillRectangle(box, mx - S(30), by, S(60), S(34)); }
                Speaker2(g, sx, by); Mic2(g, mx, by, hy);
                g.DrawLine(dir2, sx + S(42), hy, hx - S(4), hy);
                if (i < 2) { int mid = (sx + S(40) + hx) / 2; g.DrawLine(rf, sx + S(40), hy, mid, desk); g.DrawLine(rf, mid, desk, hx, hy); g.DrawString("反射", fs, new SolidBrush(WARN), mid - S(12), desk + S(12)); }
                g.DrawString("40–50 cm", fs, dim, x0 + S(92), hy - S(20));
            }
        }
    }
    void PaintMeter(object s, PaintEventArgs e) {
        Graphics g = e.Graphics; int w = meter.Width, h = S(22);
        Func<double, int> X = delegate(double v) { return (int)((Math.Max(30, Math.Min(100, v)) - 30) / 70 * (w - 1)); };
        g.FillRectangle(new SolidBrush(Color.FromArgb(236, 239, 242)), 0, 0, w, h);
        using (Font f = F(8.5, false)) {
            if (step >= 3) {
                double tot = PRE + Ana.NB * Sweep.P / 48000.0, q = phase == "meas" ? (Mic.Now - tPh) / tot : 0;
                int n = 0; foreach (Take t in takes) if (t != null) n++;
                g.FillRectangle(new SolidBrush(ACC), 0, 0, (int)(w * Math.Min(1, q)), h);
                g.DrawString(string.Format("已完成 {0} / 3", n), f, new SolidBrush(DIM), 0, h + S(2)); return;
            }
            g.FillRectangle(new SolidBrush(Color.FromArgb(206, 232, 216)), X(72), 0, X(84) - X(72), h);
            double v2 = mic.Ok && mic.ZeroSec < 0.3 ? Spl(mic.Db(0.3, false)) : 0;
            g.FillRectangle(new SolidBrush(v2 > 84 ? BAD : v2 >= 72 ? GOOD : Color.FromArgb(120, 170, 180)), 0, S(4), X(v2), h - S(8));
            for (int d = 30; d <= 100; d += 10) g.DrawString("" + d, f, new SolidBrush(DIM), Math.Min(X(d), w - S(24)), h + S(2));
            g.DrawString("麦头处声压级 dB（估计值）", f, new SolidBrush(DIM), w - S(170), h + S(18));
        }
    }
    // 第 4 步：能量随时间的曲线
    void PaintEtc(object s, PaintEventArgs e) {
        Graphics g = e.Graphics; Smooth(g); RectangleF p = new RectangleF(S(44), S(26), etc.Width - S(60), etc.Height - S(80));
        Func<double, float> X = delegate(double ms) { return (float)(p.Left + (ms + 0.5) / 7.5 * p.Width); };
        Func<double, float> Y = delegate(double d) { return (float)(p.Top + (2 - Math.Max(-42, Math.Min(2, d))) / 44 * p.Height); };
        using (Font f = F(9, false), fs = F(8.5, false)) using (SolidBrush dim = new SolidBrush(DIM), ink = new SolidBrush(INK)) using (Pen grid = new Pen(GRID)) {
            if (live != null) { g.FillRectangle(new SolidBrush(Color.FromArgb(226, 243, 232)), X(0), p.Top, X(live.Gate / 48.0) - X(0), p.Height); }
            for (int v = 0; v >= -40; v -= 10) { g.DrawLine(grid, p.Left, Y(v), p.Right, Y(v)); g.DrawString(v == 0 ? "0 dB" : "−" + (-v), fs, dim, new RectangleF(0, Y(v) - S(10), S(40), S(20)), Fmt(StringAlignment.Far)); }
            for (int t = 0; t <= 7; t++) g.DrawString(t + " ms", fs, dim, new RectangleF(X(t) - S(30), p.Bottom + S(4), S(60), S(18)), Fmt(StringAlignment.Center));
            g.DrawString("能量（相对直达声）", f, ink, 0, 0);
            if (live == null) return;
            PointF[] pt = new PointF[360]; for (int i = 0; i < 360; i++) pt[i] = new PointF(X((i + 24 - 48) / 48.0), Y(live.Etc[i + 24]));
            using (Pen q = new Pen(ACC, S(2))) { q.LineJoin = LineJoin.Round; g.SetClip(new RectangleF(p.Left, p.Top - S(2), p.Width, p.Height + S(4))); g.DrawLines(q, pt); g.ResetClip(); }
            g.DrawString("直达声", f, ink, X(0) + S(12), p.Top - S(2));
            if (live.Refl < 6.9) { using (Pen q = new Pen(WARN, S(2))) { q.DashStyle = DashStyle.Dash; g.DrawLine(q, X(live.Refl), p.Top, X(live.Refl), p.Bottom); } g.DrawString("第一个反射", f, new SolidBrush(WARN), X(live.Refl) + S(6), p.Top + S(16)); }
            g.DrawString(string.Format("时间窗 {0:0.00} ms。{1}", live.Gate / 48.0, Where(live)), f, ink, 0, p.Bottom + S(28));
        }
    }
    // ---- 结果：上面表格，中间频响，下面“比全向多多少”
    RectangleF P1 { get { return new RectangleF(S(44), S(172), res.Width - S(44) - S(56), S(188)); } }
    RectangleF P2 { get { return new RectangleF(S(44), S(414), res.Width - S(44) - S(56), S(92)); } }
    float Xf(double f) { return (float)(P1.Left + Math.Log(f / 100) / Math.Log(200) * P1.Width); }
    static float Yv(RectangleF p, double v, double top, double bot) { return (float)(p.Top + (top - Math.Max(bot, Math.Min(top, v))) / (top - bot) * p.Height); }
    void Hover(int x, int y) {
        int h = -1; RectangleF p = P1;
        if (Res != null && x >= p.Left - S(6) && x <= p.Right + S(6) && y >= p.Top && y <= P2.Bottom) h = Math.Max(0, Math.Min(Ana.NF - 1, (int)Math.Round(12 * Math.Log(100 * Math.Pow(200, (x - p.Left) / p.Width) / 100) / Math.Log(2))));
        if (h != hover) { hover = h; res.Invalidate(); }
    }
    void Curve(Graphics g, RectangleF p, double[] v, double top, double bot, Color c, bool dash) {
        List<PointF> pt = new List<PointF>(); for (int i = 0; i < Ana.NF; i++) if (!double.IsNaN(v[i])) pt.Add(new PointF(Xf(Ana.F[i]), Yv(p, v[i], top, bot)));
        if (pt.Count < 2) return;
        using (Pen q = new Pen(dash ? Color.FromArgb(150, c) : c, dash ? S(1.3) : S(2))) { q.LineJoin = LineJoin.Round; if (dash) q.DashPattern = new float[] { 4, 3 }; g.DrawLines(q, pt.ToArray()); }
    }
    static double[] Minus(double[] a, double[] b) { double[] o = new double[a.Length]; for (int i = 0; i < o.Length; i++) o[i] = a[i] - b[i]; return o; }
    void Labels(Graphics g, Font f, Brush ink, RectangleF p, int[] ms, float[] y0) {       // 右端直接标名字，挤在一起就错开
        float[] ks = (float[])y0.Clone(); int[] o = (int[])ms.Clone(); Array.Sort(ks, o); float total = S(16) * (o.Length - 1), prev = -1000;
        for (int i = 0; i < o.Length; i++) { float y = Math.Min(Math.Max(ks[i], prev + S(16)), p.Bottom - total + i * S(16)); y = Math.Max(y, prev + S(16)); prev = y; g.DrawString(MODES[o[i]], f, ink, p.Right + S(8), y - S(9)); }
    }
    void Axes(Graphics g, RectangleF p, Font fs, Brush dim, Pen grid, int[] ticks, double top, double bot, bool names) {
        foreach (int v in ticks) { float y = Yv(p, v, top, bot); g.DrawLine(grid, p.Left, y, p.Right, y); g.DrawString(v == 0 ? "0" : v > 0 ? "+" + v : "−" + (-v), fs, dim, new RectangleF(0, y - S(10), S(38), S(20)), Fmt(StringAlignment.Far)); }
        foreach (double fr in new double[] { 100, 200, 500, 1000, 2000, 5000, 10000, 20000 }) { g.DrawLine(grid, Xf(fr), p.Top, Xf(fr), p.Bottom); if (names) g.DrawString(fr >= 1000 ? (fr / 1000) + "k" : "" + fr, fs, dim, new RectangleF(Xf(fr) - S(30), p.Bottom + S(2), S(60), S(18)), Fmt(StringAlignment.Center)); }
    }
    void PaintRes(object s, PaintEventArgs e) {
        if (Res == null) return;
        Graphics g = e.Graphics; Smooth(g); RectangleF p = P1, p2 = P2; const double T1 = 9, B1 = -21, T2 = 12, B2 = -9;
        int[] cx = { 0, 110, 270, 480, 680 }, cw = { 110, 160, 210, 200, 120 };
        string[] hd = { "模式", "到 10 kHz 的起伏", "和设计最大差（到 12 kHz）", "比全向多多少，和设计差", "结论" };
        using (Font f = F(9.5, false), fb = F(11, true), fs = F(8.5, false)) using (SolidBrush ink = new SolidBrush(INK), dim = new SolidBrush(DIM)) using (Pen grid = new Pen(GRID)) {
            for (int c = 0; c < 5; c++) g.DrawString(hd[c], f, dim, new RectangleF(S(cx[c]), 0, S(cw[c]), S(24)), Fmt(c == 0 ? StringAlignment.Near : StringAlignment.Center));
            for (int m = 0; m < 3; m++) {
                float y = S(26 + m * 32); g.DrawLine(grid, 0, y, res.Width, y);
                using (SolidBrush b = new SolidBrush(SER[m])) g.FillEllipse(b, S(4), y + S(10), S(12), S(12));
                string[] v = { MODES[m], "±" + Res.Flat[m].ToString("0.0") + " dB", Db(Res.Dev[m]) + " dB（" + Hz(Res.DevF[m]) + "）", m == 0 ? "—" : Db(Res.DevR[m]) + " dB", GradeText(Res.Grade[m]) };
                for (int c = 0; c < 5; c++) {
                    Color col = c == 4 ? (Res.Grade[m] == 2 ? GOOD : Res.Grade[m] == 1 ? WARN : BAD) : INK;
                    using (SolidBrush b = new SolidBrush(col)) g.DrawString(v[c], c == 0 || c == 4 ? fb : f, b, new RectangleF(S(cx[c] + (c == 0 ? 24 : 0)), y, S(cw[c] - (c == 0 ? 24 : 0)), S(32)), Fmt(c == 0 ? StringAlignment.Near : StringAlignment.Center));
                }
            }
            g.DrawLine(grid, 0, S(122), res.Width, S(122));
            g.DrawString("正前方的频响（dB）", f, ink, 0, S(130));
            float lx = S(150); for (int m = 0; m < 3; m++) { using (Pen q = new Pen(SER[m], S(2))) g.DrawLine(q, lx, S(140), lx + S(20), S(140)); g.DrawString(MODES[m], fs, dim, lx + S(24), S(132)); lx += S(70); }
            using (Pen q = new Pen(DIM, S(1.3))) { q.DashPattern = new float[] { 4, 3 }; g.DrawLine(q, lx, S(140), lx + S(26), S(140)); } g.DrawString("设计值", fs, dim, lx + S(30), S(132));
            if (Res.FMin > 100) { float x1 = Xf(Res.FMin); g.FillRectangle(new SolidBrush(Color.FromArgb(243, 245, 247)), p.Left, p.Top, x1 - p.Left, p.Height); }
            Axes(g, p, fs, dim, grid, new int[] { 6, 0, -6, -12, -18 }, T1, B1, true);
            if (Res.FMin > 250) g.DrawString("低于 " + Hz(Res.FMin) + "，这个摆法测不到", fs, dim, p.Left + S(8), p.Bottom - S(22));
            for (int m = 0; m < 3; m++) Curve(g, p, Ana.D[m], T1, B1, SER[m], true);
            float[] ye = new float[3]; for (int m = 0; m < 3; m++) { Curve(g, p, Res.C[m], T1, B1, SER[m], false); ye[m] = Yv(p, Res.C[m][Ana.NF - 1], T1, B1); }
            Labels(g, f, ink, p, new int[] { 0, 1, 2 }, ye);
            g.DrawString("心形、超心比全向多多少（dB）", f, ink, 0, S(388));
            Axes(g, p2, fs, dim, grid, new int[] { 6, 0, -6 }, T2, B2, true);
            for (int m = 1; m < 3; m++) Curve(g, p2, Minus(Ana.D[m], Ana.D[0]), T2, B2, SER[m], true);
            float[] yr = new float[2]; for (int m = 1; m < 3; m++) { Curve(g, p2, Res.R[m], T2, B2, SER[m], false); yr[m - 1] = Yv(p2, Res.R[m][Ana.NF - 1], T2, B2); }
            Labels(g, f, ink, p2, new int[] { 1, 2 }, yr);
            if (hover >= 0) {
                float hx = Xf(Ana.F[hover]); using (Pen q = new Pen(Color.FromArgb(150, 158, 166))) { g.DrawLine(q, hx, p.Top, hx, p.Bottom); g.DrawLine(q, hx, p2.Top, hx, p2.Bottom); }
                for (int m = 0; m < 3; m++) using (SolidBrush b = new SolidBrush(SER[m])) {
                    if (!double.IsNaN(Res.C[m][hover])) { float y = Yv(p, Res.C[m][hover], T1, B1); g.FillEllipse(Brushes.White, hx - S(6), y - S(6), S(12), S(12)); g.FillEllipse(b, hx - S(4), y - S(4), S(8), S(8)); }
                    if (m > 0) { float y = Yv(p2, Res.R[m][hover], T2, B2); g.FillEllipse(Brushes.White, hx - S(6), y - S(6), S(12), S(12)); g.FillEllipse(b, hx - S(4), y - S(4), S(8), S(8)); }
                }
                string[] t = { Hz(Ana.F[hover]) + "      实测 / 设计", "", "", "", "" }; for (int m = 0; m < 3; m++) t[m + 1] = MODES[m] + "  " + Db(Res.C[m][hover]) + " / " + Db(Ana.D[m][hover]);
                t[4] = "比全向  心形 " + Db(Res.R[1][hover]) + "  超心 " + Db(Res.R[2][hover]);
                float tw = S(220), th = S(108), tx = hx + S(12); if (tx + tw > p.Right) tx = hx - tw - S(12); float ty = p.Bottom - th - S(6);
                g.FillRectangle(Brushes.White, tx, ty, tw, th); g.DrawRectangle(grid, tx, ty, tw, th);
                for (int i = 0; i < 5; i++) { if (i > 0 && i < 4) using (Pen q = new Pen(SER[i - 1], S(2))) g.DrawLine(q, tx + S(8), ty + S(14 + i * 20), tx + S(20), ty + S(14 + i * 20)); g.DrawString(t[i], fs, i == 0 ? dim : ink, tx + S(i == 0 || i == 4 ? 8 : 26), ty + S(5 + i * 20)); }
            }
        }
    }
    public void SetHover(int b) { hover = b; res.Refresh(); }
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
if ($TestOut -eq '') { [MicFr.App]::Run([bool]$Sim, $dir) }
