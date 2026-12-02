# 游戏麦克风指向性测试：全向 / 心形 / 超心，各测正面和背面。双击同一文件夹里的“开始测试.cmd”运行。
# 做法：音箱放周期扫频，独占采集麦克风的 USB 输出，反卷积得到冲激响应，只取直达声（约 3 ms）比较正面和背面的大小。
# 只读不写：不往麦克风里写任何东西，录到的声音只在内存里，算完就丢。WASAPI 部分和“校准向导.ps1”是同一份代码。
param([switch]$Sim, [string]$TestOut = '')
$ErrorActionPreference = 'Stop'
trap { Add-Type -AssemblyName System.Windows.Forms; [void][System.Windows.Forms.MessageBox]::Show("$_", '指向性测试出错'); break }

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

namespace MicDir {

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

// ---------------------------------------------------------------- 测试信号：周期对数扫频（65536 点，约 1.37 s）
public static class Sweep {
    public const int P = 65536; public const double FS = 48000;
    public static float[] Ref = Make();
    static float[] Make() {
        const int L = 60000; double f1 = 80, f2 = 16000, K = Math.Log(f2 / f1), s = 0;
        double[] x = new double[P];
        for (int n = 0; n < L; n++) {
            double v = Math.Sin(2 * Math.PI * f1 * L / FS / K * (Math.Exp(n * K / L) - 1));
            if (n < 2400) v *= 0.5 - 0.5 * Math.Cos(Math.PI * n / 2400);
            if (n >= L - 480) v *= 0.5 + 0.5 * Math.Cos(Math.PI * (n - (L - 480)) / 480);
            x[n] = v; s += v * v;
        }
        double g = 1 / Math.Sqrt(s / P); float[] r = new float[P];
        for (int n = 0; n < P; n++) r[n] = (float)(x[n] * g);
        return r;
    }
}

// 一次测量：哪个模式、正面还是背面、从采集的第几个样本开始、录到的样本（只在内存里，用完就丢）
public class Take {
    public int Mode; public bool Back; public long Start; public float[] X; public int GlitchAt;
    public float[][] Ir, Dt;                                  // 每个周期一个冲激响应；Dt 是 500 Hz–8 kHz 的包络，只用来找直达声
    public double[] Gated, GNoise, Room, RNoise; public bool NoiseLtd; public double Spread, Arr; public bool Done;
}

public class Result {
    public double[,] G = new double[3, 2], R = new double[3, 2];       // [模式, 正/反]：相对全向正面的电平 dB（去反射 / 房间里）
    public double[] FB = new double[3], FBR = new double[3];           // 正面比背面高多少 dB
    public double[][] Curve = new double[3][];                         // 每个 1/3 倍频程：背面比正面低多少（dB，负数）
    public bool[] Lim = new bool[3]; public int[] Grade = new int[3];  // Grade：2 有效 1 偏弱 0 没效果 −1 不正常
    public string Note = ""; public double Ppm; public bool Ok;
}

// ---------------------------------------------------------------- 分析：反卷积 → 冲激响应 → 只取直达声那几毫秒
public static class Ana {
    public const int NB = 4;                                                                   // 每次测 4 个周期
    public static readonly double[] BANDS = { 250, 315, 400, 500, 630, 800, 1000, 1250, 1600, 2000, 2500, 3150, 4000, 5000, 6300, 8000 };
    public const int B0 = 3, B1 = 12;                                                          // 总评用 500 Hz–4 kHz
    const int P = Sweep.P;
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
                wn[i] = Edge(f, 90, 140, 12000, 15000) / (xr[i] * xr[i] + xi[i] * xi[i] + 1e-6 * mx);
                m[i] = Edge(f, 350, 600, 6500, 9000);
            }
            md = m;
        }
    }
    // 把录到的 4 个周期各反卷积一次
    public static void Prepare(Take t) {
        Init();
        t.Ir = new float[NB][]; t.Dt = new float[NB][];
        for (int b = 0; b < NB; b++) {
            double[] r = new double[P], q = new double[P], r2 = new double[P], q2 = new double[P];
            for (int i = 0; i < P; i++) r[i] = t.X[b * P + i];
            Fft(r, q, false);
            for (int i = 0; i < P; i++) {
                double a = (r[i] * xr[i] + q[i] * xi[i]) * wn[i], c = (q[i] * xr[i] - r[i] * xi[i]) * wn[i];
                r[i] = a; q[i] = c; r2[i] = a * md[i]; q2[i] = c * md[i];
            }
            Fft(r, q, true); Fft(r2, q2, true);
            t.Ir[b] = new float[P]; t.Dt[b] = new float[P];
            double s = 0;
            for (int i = 0; i < P; i++) { t.Ir[b][i] = (float)r[i]; s = 0; for (int k = -6; k < 6; k++) { double v = r2[(i + k + P) & (P - 1)]; s += v * v; } t.Dt[b][i] = (float)Math.Sqrt(s / 12); }
        }
        t.X = null;
    }
    static double Wrap(double d) { d %= P; if (d >= P / 2) d -= P; if (d < -P / 2) d += P; return d; }
    // 第 b 个周期里直达声的位置，换算成“采集样本号 mod P”。center < 0：找全局最强；否则只在 center ± win 里找
    static double Phase(Take t, int b, double center, int win) {
        float[] e = t.Dt[b]; int best = 0; double mx = -1;
        if (center < 0) { for (int i = 0; i < P; i++) if (e[i] > mx) { mx = e[i]; best = i; } }
        else { int c = (int)Math.Round(center - (t.Start + (long)b * P) % P); for (int k = -win; k <= win; k++) { int i = ((c + k) % P + P) % P; if (e[i] > mx) { mx = e[i]; best = i; } } }
        int first = best; for (int k = 96; k > 0; k--) { int i = ((best - k) % P + P) % P; if (e[i] >= 0.5 * mx) { first = best - k; break; } }
        return ((t.Start + (long)b * P + first) % P + P) % P;
    }
    static double[] Spec(float[] h, int at, int pre, int flat, int fade, int n) {
        double[] r = new double[n], q = new double[n]; int up = pre / 2, len = pre + flat + fade;
        for (int i = 0; i < len; i++) {
            double w = i < up ? 0.5 - 0.5 * Math.Cos(Math.PI * i / up) : i >= pre + flat ? 0.5 + 0.5 * Math.Cos(Math.PI * (i - pre - flat) / fade) : 1;
            r[i] = h[((at - pre + i) % P + P) % P] * w;
        }
        Fft(r, q, false);
        double[] o = new double[BANDS.Length];
        for (int k = 0; k < BANDS.Length; k++) {
            int lo = (int)Math.Ceiling(BANDS[k] / Math.Pow(2, 1 / 6.0) * n / Sweep.FS), hi = (int)Math.Floor(BANDS[k] * Math.Pow(2, 1 / 6.0) * n / Sweep.FS);
            for (int i = lo; i <= hi; i++) o[k] += (r[i] * r[i] + q[i] * q[i]) / Math.Max(1, hi - lo + 1);
        }
        return o;
    }
    static void Add(ref double[] a, double[] b) { if (a == null) a = new double[b.Length]; for (int i = 0; i < b.Length; i++) a[i] += b[i] / NB; }
    static double Mid(double[] e) { double s = 0; for (int k = B0; k <= B1; k++) s += e[k]; return s; }
    // 在给定的直达声位置（phase = p0 + slope·样本号）取窗
    static void Window(Take t, double p0, double slope) {
        t.Gated = t.GNoise = t.Room = t.RNoise = null; double mn = 1e300, mx = 0;
        for (int b = 0; b < NB; b++) {
            long s0 = t.Start + (long)b * P;
            int at = (int)Math.Round(((p0 + slope * s0 - s0 % P) % P + P) % P);
            double[] g = Spec(t.Ir[b], at, 48, 144, 48, 4096);
            Add(ref t.Gated, g); Add(ref t.GNoise, Spec(t.Ir[b], at + 28800, 48, 144, 48, 4096));
            Add(ref t.Room, Spec(t.Ir[b], at, 48, 12000, 2400, 16384)); Add(ref t.RNoise, Spec(t.Ir[b], at + 28800, 48, 12000, 2400, 16384));
            double m = Mid(g); mn = Math.Min(mn, m); mx = Math.Max(mx, m);
        }
        t.Spread = 10 * Math.Log10(mx / Math.Max(mn, 1e-30));
        t.NoiseLtd = Mid(t.Gated) < 2 * Mid(t.GNoise);
        for (int k = 0; k < BANDS.Length; k++) { t.Gated[k] = Math.Max(t.Gated[k] - t.GNoise[k], 0.2 * t.Gated[k]); t.Room[k] = Math.Max(t.Room[k] - t.RNoise[k], 0.2 * t.Room[k]); }
        t.Done = true;
    }
    static double Med(List<double> l) { l.Sort(); return l.Count == 0 ? 0 : 0.5 * (l[(l.Count - 1) / 2] + l[l.Count / 2]); }
    // 两个设备的时钟差：用正面三次的直达声位置拟合一条直线。返回拟合残差（样本）
    static double Fit(List<Take> fr, out double p0, out double slope) {
        double r0 = Phase(fr[0], 0, -1, 0), st = 0, sd = 0, n = 0, t0 = fr[0].Start; List<double> T = new List<double>(), D = new List<double>();
        foreach (Take t in fr) for (int b = 0; b < NB; b++) { double x = t.Start + (double)b * P, d = Wrap(Phase(t, b, -1, 0) - r0); T.Add(x - t0); D.Add(d); st += x - t0; sd += d; n++; }
        double xx = 0, xy = 0; for (int i = 0; i < T.Count; i++) { xx += (T[i] - st / n) * (T[i] - st / n); xy += (T[i] - st / n) * (D[i] - sd / n); }
        slope = fr.Count > 1 ? xy / xx : 0; double c = sd / n - slope * st / n, e = 0;
        for (int i = 0; i < T.Count; i++) e = Math.Max(e, Math.Abs(D[i] - c - slope * T[i]));
        p0 = r0 + c - slope * t0; return e;
    }
    // 刚测完一项的快速检查：声音够不够大、有没有干扰。返回 "" 表示可以
    public static string Quick(Take t, List<Take> all) {
        Prepare(t);
        List<Take> fr = all.FindAll(delegate(Take x) { return !x.Back && x.Ir != null; });
        double p0, slope;
        bool strong = !t.Back || t.Mode == 0;
        if (strong || fr.Count < 2) { p0 = Phase(t, 0, -1, 0) ; slope = 0; List<double> d = new List<double>(); for (int b = 0; b < NB; b++) d.Add(Wrap(Phase(t, b, -1, 0) - p0)); double m = Med(d); p0 += m; }
        else Fit(fr, out p0, out slope);
        Window(t, p0, slope);
        double snr = 10 * Math.Log10(Mid(t.Gated) / Math.Max(Mid(t.GNoise), 1e-30));
        if (strong && snr < 15) return "没听到测试声，或者声音太小。检查音箱和音量。";
        if (strong && t.Spread > 1.0) return "测量中有干扰（说话、碰到东西、别的声音）。";
        return "";
    }
    public static Result Solve(Take[] k) {                     // k[模式 + 3·背面]
        Result r = new Result(); double p0, slope; List<string> notes = new List<string>();
        List<Take> fr = new List<Take>(); for (int m = 0; m < 3; m++) fr.Add(k[m]);
        double e = Fit(fr, out p0, out slope);
        if (Math.Abs(slope) > 400e-6 || e > 60) {              // 正面三次对不上（例如前后反了，心形的直达声被压掉）：改用两次全向定位
            double q0, q1; List<Take> om = new List<Take>(); om.Add(k[0]); om.Add(k[3]);
            double e2 = Fit(om, out q0, out q1);
            if (Math.Abs(q1) <= 400e-6 && e2 <= 60) { p0 = q0; slope = q1; }
            else { notes.Add("几次测量的声音位置对不上（放音或采集断过，或者麦克风被挪动了），建议重测一遍。"); p0 = Phase(k[0], 0, -1, 0); slope = 0; }
        }
        r.Ppm = slope * 1e6;
        double[] of = new double[6];
        for (int i = 0; i < 6; i++) { List<double> d = new List<double>(); for (int b = 0; b < NB; b++) d.Add(Wrap(Phase(k[i], b, -1, 0) - (p0 + slope * (k[i].Start + (double)b * P)))); of[i] = Med(d); }
        for (int i = 0; i < 3; i++) Window(k[i], p0 + (Math.Abs(of[i]) <= 60 ? of[i] : 0), slope);
        // 背面：全向那次直达声清楚，用它定位（它不对就用超心那次）；心形的直达声被压掉了，靠时钟推算位置
        double off = 0;
        if (Math.Abs(of[3]) <= 60 || Math.Abs(of[3] - of[5]) < 30) off = of[3];
        else if (Math.Abs(of[5]) <= 60) off = of[5];
        else notes.Add("转身前后声音到麦头的时间变了很多，看看麦头是不是回到了原位。");
        for (int m = 0; m < 3; m++) Window(k[3 + m], p0 + off, slope);
        if (k[3].GlitchAt != k[5].GlitchAt) notes.Add("背面测量期间放音或采集断过，建议重测背面。");
        double[] rg = k[0].Gated, rr = k[0].Room; int n = BANDS.Length;
        for (int m = 0; m < 3; m++) {
            for (int s = 0; s < 2; s++) {
                double a = 0, c = 0; for (int b = B0; b <= B1; b++) { a += k[m + 3 * s].Gated[b] / rg[b]; c += k[m + 3 * s].Room[b] / rr[b]; }
                r.G[m, s] = 10 * Math.Log10(a / (B1 - B0 + 1)); r.R[m, s] = 10 * Math.Log10(c / (B1 - B0 + 1));
            }
            r.FB[m] = r.G[m, 0] - r.G[m, 1]; r.FBR[m] = r.R[m, 0] - r.R[m, 1]; r.Lim[m] = k[m + 3].NoiseLtd;
            r.Curve[m] = new double[n]; for (int b = 0; b < n; b++) r.Curve[m][b] = 10 * Math.Log10(k[m + 3].Gated[b] / k[m].Gated[b]);
        }
        Judge(r, notes); r.Note = string.Join("\n", notes.ToArray()); r.Ok = r.Grade[0] == 2 && r.Grade[1] == 2 && r.Grade[2] == 2;
        return r;
    }
    public const double CARD_OK = 14, CARD_LOW = 9, SUPER_OK = 8, SUPER_LOW = 5, OMNI_OK = 3.5;
    static void Judge(Result r, List<string> notes) {
        double o = r.FB[0], c = r.FB[1], s = r.FB[2];
        r.Grade[0] = Math.Abs(o) <= OMNI_OK ? 2 : Math.Abs(o) <= 5 ? 1 : -1;
        r.Grade[1] = c >= CARD_OK ? 2 : c >= CARD_LOW ? 1 : c > -3 ? 0 : -1;
        r.Grade[2] = s >= SUPER_OK ? 2 : s >= SUPER_LOW ? 1 : s > -3 ? 0 : -1;
        if (Math.Abs(o) < 3 && Math.Abs(c) < 3 && Math.Abs(s) < 3) notes.Insert(0, "三个模式正反面都差不多：多半是没有转身，或者 MODE 没有真的拨动。");
        else if (c < -6 && s < -4) notes.Insert(0, "心形、超心的背面反而更响：第一遍麦头是背对音箱的，或者前后两颗麦接反了。确认第一遍海绵尖端正对音箱再测一次。");
        else if (o >= 6 && Math.Abs(s) < 4 && c >= CARD_LOW) notes.Insert(0, "全向和超心的位置好像是反的：MODE 靠前那档测出来像超心，靠后那档像全向。");
        else if (Math.Abs(c - s) < 1.5 && c < CARD_OK && c > 3) notes.Insert(0, "心形和超心几乎一样：可能有一次 MODE 没拨到位。");
        else if (r.Grade[0] == 2 && c >= CARD_LOW && c < CARD_OK) notes.Add("心形有效果但偏弱：背面离墙、显示器、人太近会这样，也可能要重新校准。");
        else if (r.Grade[0] == 2 && c > 3 && c < CARD_LOW) notes.Add("指向性很弱：多半要重新校准，再检查麦头两颗麦的声孔有没有被挡住。");
        double d1 = r.G[1, 0], d2 = r.G[2, 0];
        if (Math.Abs(d1) > 3 || Math.Abs(d2) > 3) notes.Add(string.Format("正面三个模式的响度差得多（心形 {0:+0.0;−0.0}、超心 {1:+0.0;−0.0} dB）：GAIN 动过，或者 MODE 没拨到位。", d1, d2));
        if (r.Lim[1] || r.Lim[2]) notes.Add("背面已经低到房间噪声里，真实的差值只会更大。");
    }
}

// ---------------------------------------------------------------- 模拟（只用来测试向导本身）
public class SimMic : Mic {
    Thread t2; volatile bool st2; public Speaker Spk; public volatile int Mode; public volatile bool Back; public volatile bool Muted; volatile int hold; Random r = new Random(3); long n0;
    public override void Start(string id) { st2 = false; Ok = true; t2 = new Thread(Loop); t2.IsBackground = true; t2.Start(); }
    public override void Stop() { st2 = true; if (t2 != null) { t2.Join(500); t2 = null; } Ok = false; }
    public void SetMode(int m) { Mode = m; hold = 240; }
    static double G(int m, double deg) { double a = m == 0 ? 1 : m == 1 ? 0.5 : 0.366; return a + (1 - a) * Math.Cos(deg * Math.PI / 180); }
    void Loop() {
        double next = Now; const int P = Sweep.P;
        while (!st2) {
            next += 0.01;
            double lv = Spk.On ? Math.Pow(10, (Spk.LevelDb - 10) / 20) : 0, amb = Math.Pow(10, -82 / 20.0);
            double g1 = G(Mode, Back ? 172 : 8), g2 = 0.5 * G(Mode, Back ? 138 : 42), g3 = 0.25 * G(Mode, Back ? 30 : 150);
            int[] x = new int[480];
            for (int i = 0; i < 480; i++, n0++) {
                double v = amb * (r.NextDouble() - 0.5) * 3.4;
                if (Spk.Kind == 1) v += lv * (g1 * Sweep.Ref[(n0 + 7 * P - 5000) % P] + g2 * Sweep.Ref[(n0 + 7 * P - 5024) % P] + g3 * Sweep.Ref[(n0 + 7 * P - 5700) % P]);
                else v += lv * (r.NextDouble() - 0.5) * 3.4;
                x[i] = ((int)(v * 2147483648.0)) | 256;
                if (Muted || hold > 0) { x[i] = 0; if (hold > 0) hold--; }
            }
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
    static readonly string[] STEPS = { "测的是什么", "准备和摆放", "调音量", "正面：三个模式", "背面：三个模式", "看结果" };
    public static readonly string[] MODES = { "全向", "心形", "超心" };
    static readonly string[] POS = { "靠前那档，圆形图标", "中间那档，心形图标", "靠后那档，带小尾巴的图标" };
    static readonly string[] EXPECT = { "约 0 dB", "19–25 dB", "10–13 dB" };
    static readonly int[][] ORDER = { new int[] { 0, 1, 2 }, new int[] { 2, 1, 0 } };
    static readonly Color ACC = Color.FromArgb(0, 121, 140), INK = Color.FromArgb(34, 40, 49), DIM = Color.FromArgb(98, 106, 116), GRID = Color.FromArgb(228, 231, 235),
                          GOOD = Color.FromArgb(34, 139, 84), BAD = Color.FromArgb(196, 60, 50), WARN = Color.FromArgb(176, 112, 0);
    static readonly Color[] SER = { Color.FromArgb(42, 120, 214), Color.FromArgb(235, 104, 52), Color.FromArgb(27, 175, 122) };
    const double COUNT = 5, PRE = 1.9;                        // 倒数 5 s；放音 1.9 s（一个多周期）以后再开始录
    public Mic mic; public Speaker spk; bool sim; string dir;
    float k; int step; Label title, body, big, status; BufPanel side, pic, meter, list, res; Button back, next, extra1, extra2;
    ComboBox cbMic, cbSpk; Label lbMic, lbSpk; TrackBar vol; Label volLb; System.Windows.Forms.Timer timer;
    double tFloor = -1, floorDb = -150, tRetry, tCut; bool gotFloor; float micVol; string serial = "";
    int sub; string phase = "wait", why = ""; double tPh; int evMark; bool moved;
    Take[] takes = new Take[6]; Take cur; public Result Res; int hover = -1; double spl0 = -1, saveAt = -1;
    StringBuilder log = new StringBuilder(); string stamp = DateTime.Now.ToString("yyyyMMdd_HHmmss");

    int S(double v) { return (int)Math.Round(v * k); }
    Font F(double pt, bool bold) { return new Font("Microsoft YaHei UI", (float)pt, bold ? FontStyle.Bold : FontStyle.Regular); }

    public Wizard(bool simulate, string folder) {
        sim = simulate; dir = folder;
        spk = sim ? (Speaker)new SimSpeaker() : new Speaker();
        mic = sim ? (Mic)new SimMic() : new Mic();
        if (sim) ((SimMic)mic).Spk = spk;
        using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) k = g.DpiX / 96f;
        Text = "游戏麦克风指向性测试"; BackColor = Color.White; ForeColor = INK; Font = F(10.5, false);
        ClientSize = new Size(S(1020), S(700)); FormBorderStyle = FormBorderStyle.FixedSingle; MaximizeBox = false; StartPosition = FormStartPosition.CenterScreen;
        KeyPreview = true;
        side = P(0, 0, 220, 700); side.BackColor = Color.FromArgb(244, 246, 248); side.Paint += PaintSide;
        title = L(250, 22, 740, 44, 20, true);
        body = L(250, 72, 740, 250, 12.5, false);
        big = L(250, 500, 740, 66, 22, true); big.TextAlign = ContentAlignment.MiddleLeft;
        pic = P(250, 325, 740, 165); pic.Paint += PaintPic;
        list = P(250, 210, 740, 108); list.Paint += PaintList;
        res = P(250, 112, 740, 440); res.Paint += PaintRes; res.MouseMove += delegate(object s, MouseEventArgs e) { Hover(e.X, e.Y); }; res.MouseLeave += delegate { Hover(-1, -1); };
        meter = P(250, 566, 740, 58); meter.Paint += PaintMeter;
        lbMic = L(250, 330, 110, 30, 11, false); lbMic.Text = "麦克风："; lbSpk = L(250, 372, 110, 30, 11, false); lbSpk.Text = "音箱接在：";
        cbMic = new ComboBox(); cbMic.DropDownStyle = ComboBoxStyle.DropDownList; cbMic.SetBounds(S(360), S(327), S(630), S(30)); Controls.Add(cbMic);
        cbSpk = new ComboBox(); cbSpk.DropDownStyle = ComboBoxStyle.DropDownList; cbSpk.SetBounds(S(360), S(369), S(630), S(30)); Controls.Add(cbSpk);
        cbMic.SelectedIndexChanged += delegate { OpenMic(); }; cbSpk.SelectedIndexChanged += delegate { OpenSpk(); };
        vol = new TrackBar(); vol.Minimum = -70; vol.Maximum = -15; vol.Value = -60; vol.TickFrequency = 5; vol.SetBounds(S(400), S(420), S(590), S(45));
        vol.ValueChanged += delegate { spk.LevelDb = vol.Value; }; Controls.Add(vol);
        volLb = L(250, 424, 150, 30, 11, false);
        status = L(250, 625, 740, 24, 9.5, false); status.ForeColor = DIM;
        back = B("上一步", 250, 650, 110, 40); next = B("下一步", 880, 650, 110, 40);
        extra1 = B("", 560, 650, 310, 40); extra2 = B("", 380, 650, 170, 40);
        next.BackColor = ACC; next.ForeColor = Color.White;
        back.Click += delegate { Go(step - 1); }; next.Click += delegate { Next(); };
        extra1.Click += delegate { Extra1(); }; extra2.Click += delegate { Extra2(); };
        timer = new System.Windows.Forms.Timer(); timer.Interval = 50; timer.Tick += delegate { try { Tick(); } catch (Exception e) { status.Text = e.Message; } };
        Log("指向性测试记录 " + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + (sim ? "（模拟）" : ""));
        Load += delegate { FillDevices(); Go(0); timer.Start(); };
        FormClosing += delegate { timer.Stop(); spk.On = false; spk.Stop(); mic.Stop(); };
        KeyDown += delegate(object s, KeyEventArgs e) { if (e.KeyCode == Keys.Space && (step == 3 || step == 4)) { Extra1(); e.Handled = e.SuppressKeyPress = true; } };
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
    int CurMode { get { return ORDER[step == 4 ? 1 : 0][sub]; } }

    public void Go(int s) {
        if (s < 0 || s >= STEPS.Length) return;
        step = s; spk.On = false;
        big.Text = ""; big.ForeColor = INK; body.ForeColor = INK; body.Font = F(12.5, false);
        back.Visible = s > 0; next.Visible = true; next.Text = "下一步"; next.Enabled = true;
        extra1.Visible = extra2.Visible = vol.Visible = volLb.Visible = cbMic.Visible = cbSpk.Visible = lbMic.Visible = lbSpk.Visible = false;
        meter.Visible = s >= 1 && s <= 4; pic.Visible = s == 1 || s == 3 || s == 4; list.Visible = s == 3 || s == 4; res.Visible = s == 5;
        title.Text = (s + 1) + ". " + STEPS[s];
        body.SetBounds(S(250), S(72), S(740), S(s == 0 ? 560 : s >= 3 ? 134 : 250)); pic.Top = S(s == 1 ? 408 : 325); big.SetBounds(S(250), S(s == 5 ? 64 : 500), S(740), S(s == 5 ? 44 : 66));
        switch (s) {
        case 0:
            body.Text = "看看三种指向模式是不是真的有区别。一共测 6 次：全向、心形、超心，各测正面和背面。\n\n" +
                "  • 全向：前后一样响，正反面应该几乎没有差别（0 dB 左右）。\n" +
                "  • 心形：正后方的声音压得最低，正面应该比背面响 19–25 dB。\n" +
                "  • 超心：正后方只压 10–13 dB，这是正常的。它压得最狠的是侧后方（约 125°），不是正后方。\n\n" +
                "怎么测：音箱放一段扫频声，麦克风录下来，算出直达声的大小。墙、人、显示器反射回来的声音晚到几毫秒，会被切掉，" +
                "所以结果是麦克风本身的指向性。结果页还会给出“房间里”的差值，那个把反射也算进去了，会小很多，也是正常的。\n\n" +
                "顺序：先正对音箱测全向 → 心形 → 超心，再转 180° 测超心 → 心形 → 全向。这样 MODE 每次只拨一格，只转一次身。" +
                "拨 MODE 的时候向导会自己发现，5 秒以后自动开始测，不用点鼠标。\n\n" +
                "全程大约 3 分钟。不往麦克风里写任何东西，也不保存录音。";
            break;
        case 1:
            body.Text = "• 海绵套好。只响一只音箱。关掉风扇、空调。关掉 Discord 等正在用麦克风的程序。\n" +
                "• 按 MUTE 开麦（白灯亮、红灯灭），降噪灯灭，GAIN 逆时针拧到底，测的过程中不要再动。\n" +
                "• MODE 拨到全向（" + POS[0] + "，拨动时电平表亮 1 段）。\n" +
                "• 麦头离音箱 30–50 cm，放水平，海绵尖端正对音箱，高度对着高低音单元之间。\n" +
                "• 麦头周围 50 cm 以内尽量别放东西（显示器、墙、人）。\n" +
                "• 先试一次：整个底座转 180°，麦头回到原来的位置（差 3 cm 以内），再转回来。";
            lbMic.Visible = cbMic.Visible = lbSpk.Visible = cbSpk.Visible = true; next.Enabled = false;
            break;
        case 2:
            body.Text = "先安静 3 秒，量一下房间噪声。\n然后向导放粉红噪声，从很小的声音开始。\n\n" +
                "把下面的滑块慢慢往右拉，让电平条进到绿色区（72–84 dB），声音大约和凑近说话一样响。\n" +
                "电平不动的话，检查音箱和 Windows 的音量、“音箱接在”选得对不对。";
            vol.Visible = volLb.Visible = true; spk.Kind = 0; vol.Value = -60; spk.LevelDb = -60; tFloor = Mic.Now; gotFloor = false; next.Enabled = false;
            break;
        case 3:
        case 4:
            body.Text = s == 3 ? "麦头正对音箱。拨 MODE 时扶住底座，别让麦头挪动。拨好以后手拿开，人离麦头 1 米左右，别出声。\n" +
                "第一次不用拨，确认在全向就按空格。拿不准的话，拨开再拨回来，电平表亮 1 段就是全向。" :
                "MODE 先别动，还在超心。把整个底座转 180°，麦头背对音箱、回到原来的位置。\n人坐到音箱旁边或后面，离麦头 1 米左右，别待在麦头前面，然后按空格。\n" +
                "后面两次往回拨：超心 → 心形 → 全向。";
            spk.Kind = 1; spk.LevelDb = vol.Value; sub = 0; next.Visible = false; extra1.Visible = extra2.Visible = true;
            for (int i = 0; i < 3; i++) takes[i + (s == 4 ? 3 : 0)] = null;
            Wait("");
            break;
        case 5:
            Finish();
            break;
        }
        side.Invalidate(); pic.Invalidate(); meter.Invalidate(); list.Invalidate(); res.Invalidate(); ActiveControl = null;
    }
    void Wait(string reason) { phase = reason == "" ? "wait" : "bad"; why = reason; spk.On = false; evMark = mic.ModeEvents; moved = false; mic.CancelRec(); cur = null; list.Invalidate(); }
    void Next() {
        if (step == 5) { Close(); return; }
        if (step == 2) {
            spl0 = Spl(mic.Db(1, false));
            Log(string.Format("音箱 {0}，播放电平 {1} dBFS，麦头处约 {2:F0} dB SPL，信噪比 {3:F0} dB（300 Hz–4 kHz）", cbSpk.Text, vol.Value, spl0, mic.Db(1, true) - floorDb));
        }
        Go(step + 1);
    }
    public void Extra1() {
        if (step == 3 || step == 4) { if (phase == "wait" || phase == "bad") Count(); }
        else if (step == 5) Go(4);
    }
    public void Extra2() {
        if (step == 5) { Go(3); return; }
        if ((step == 3 || step == 4) && (phase == "wait" || phase == "bad") && sub > 0) {       // 重测上一项
            sub--; takes[CurMode + (step == 4 ? 3 : 0)] = null; Wait("");
            why = "把 MODE 拨回" + MODES[CurMode] + "再测一次";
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
    static string Db(double v) { return Math.Abs(v) < 0.05 ? "0.0" : v.ToString("+0.0;−0.0"); }
    static string GradeText(int g) { return g == 2 ? "✓ 正常" : g == 1 ? "△ 偏弱" : g == 0 ? "✗ 没效果" : "! 不正常"; }
    void Finish() {
        body.SetBounds(S(250), S(552), S(740), S(92)); body.Font = F(10.5, false);
        back.Visible = false; next.Text = "完成"; extra1.Visible = extra2.Visible = true; extra1.Text = "重测背面"; extra2.Text = "重测正面";
        Res = Ana.Solve(takes);
        if (Res.Note != "" && !Res.Ok && mic.ModeEvents == 0) Res.Note += "\n整个过程中没有发现 MODE 被拨动：检查拨杆，拨动时电平表应该亮 1 / 2 / 3 段。";
        bool bad = Res.Grade[0] < 0 || Res.Grade[1] <= 0 || Res.Grade[2] <= 0;
        big.ForeColor = Res.Ok ? GOOD : bad ? BAD : WARN;
        big.Text = Res.Ok ? "✓ 指向性正常，三种模式都有效" : bad ? "✗ 有模式不对，看下面的说明" : "△ 有效果，但偏弱";
        body.Text = Res.Note != "" ? Res.Note : "“正反差”是麦克风本身的指向性（500 Hz–4 kHz，切掉反射），“预期”是仿真值。“房间里”把墙和桌子的反射也算进去了，心形和超心都会小很多，因为反射声会从正面绕回来。";
        Log("");
        Log("模式\t正面 dB\t背面 dB\t正反差 dB\t房间里正反差 dB\t结论（电平以全向正面为 0；500 Hz–4 kHz）");
        for (int m = 0; m < 3; m++) Log(string.Format("{0}\t{1}\t{2}\t{3}\t{4}\t{5}", MODES[m], Db(Res.G[m, 0]), Db(Res.G[m, 1]), Db(Res.FB[m]), Db(Res.FBR[m]), GradeText(Res.Grade[m])));
        Log("说明：" + (Res.Note == "" ? "无" : Res.Note.Replace("\n", "；")));
        Log(string.Format("两个设备的时钟差 {0:F0} ppm；放音 / 采集中断次数 {1} / {2}；自动发现拨动 MODE {3} 次", Res.Ppm, spk.Under, Math.Max(0, mic.Disc - 1), mic.ModeEvents));
        Log("各频段背面比正面低多少（dB）：频率\t全向\t心形\t超心");
        for (int b = Ana.B0; b < Ana.BANDS.Length; b++) Log(string.Format("{0} Hz\t{1}\t{2}\t{3}", Ana.BANDS[b], Db(Res.Curve[0][b]), Db(Res.Curve[1][b]), Db(Res.Curve[2][b])));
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
        case 3: case 4: TickMeas(now, zero); break;
        case 5: if (saveAt > 0 && now > saveAt) { saveAt = -1; Save(); } break;
        }
        meter.Invalidate();
    }
    void TickMeas(double now, double zero) {
        int m = CurMode; string want = "MODE 拨到" + MODES[m] + "（" + POS[m] + "）";
        extra1.Visible = phase == "wait" || phase == "bad"; extra2.Visible = extra1.Visible && sub > 0; extra2.Text = "重测上一项";
        extra1.Text = sub == 0 ? "开始测" + MODES[m] + "（空格）" : "已经拨好，开始（空格）"; back.Visible = extra1.Visible && step == 3;
        if (!mic.Ok) { if (phase != "wait") Wait("麦克风断开了"); big.ForeColor = BAD; big.Text = "麦克风断开了，重新连好再测"; return; }
        if (zero > 0.3) { if (phase == "count" || phase == "meas") Wait("闭麦了"); big.ForeColor = BAD; big.Text = "闭麦了，按一下 MUTE"; return; }
        switch (phase) {
        case "wait": case "bad":
            if (phase == "bad") { big.ForeColor = BAD; big.Text = why; }
            else if (why != "") { big.ForeColor = WARN; big.Text = why; }
            else if (sub > 0) { big.ForeColor = ACC; big.Text = want; }
            else if (step == 3) { big.ForeColor = ACC; big.Text = "确认 MODE 在全向，按空格"; }
            else { big.ForeColor = moved ? WARN : ACC; big.Text = moved ? "MODE 被拨动了，拨回超心，再按空格" : "转 180°，坐好，按空格"; }
            if (mic.ModeEvents != evMark) {
                evMark = mic.ModeEvents;
                if (sub > 0 || why != "") Count(); else moved = true;
            }
            break;
        case "count":
            if (mic.ModeEvents != evMark) { if (sub == 0 && step == 4) { Wait(""); moved = true; break; } evMark = mic.ModeEvents; tPh = now; }
            double left = COUNT - (now - tPh);
            big.ForeColor = ACC; big.Text = string.Format("手拿开，别出声…… {0:F0}", Math.Ceiling(Math.Max(left, 0)));
            if (left <= 0) { phase = "meas"; tPh = now; spk.Kind = 1; spk.On = true; cur = null; list.Invalidate(); }
            break;
        case "meas":
            double t = now - tPh;
            big.ForeColor = ACC; big.Text = string.Format("正在测{0}{1}，别动…… {2:F0}", MODES[m], step == 3 ? "正面" : "背面", Math.Ceiling(Math.Max(0, PRE + Ana.NB * Sweep.P / 48000.0 - t)));
            if (mic.ModeEvents != evMark || zero > 0.02) { Wait("碰到了 MODE 或 MUTE，重测这一项"); break; }
            if (t > 15) { Wait("麦克风没有数据，重测这一项"); break; }
            if (cur == null && t >= PRE) { cur = new Take(); cur.Mode = m; cur.Back = step == 4; mic.StartRec(Ana.NB * Sweep.P + 64); cur.GlitchAt = mic.Disc + spk.Under; }
            if (cur != null && mic.RecDone) {
                spk.On = false; cur.X = mic.TakeRec(out cur.Start);
                int gl = mic.Disc + spk.Under; bool broke = gl != cur.GlitchAt; cur.GlitchAt = gl;
                big.Text = "算一下……"; big.Refresh();
                List<Take> all = new List<Take>(); foreach (Take x in takes) if (x != null) all.Add(x); all.Add(cur);
                string q = broke ? "放音或采集断了一下。" : Ana.Quick(cur, all);
                Log(string.Format("{0}{1}：{2}（四个周期相差 {3:F1} dB）", MODES[m], step == 3 ? "正面" : "背面", q == "" ? "完成" : q, cur.Spread));
                if (q != "") { Wait(q + "重测这一项"); break; }
                takes[m + (step == 4 ? 3 : 0)] = cur; cur = null;
                if (sub < 2) { sub++; Wait(""); }
                else if (step == 4 || takes[3] != null && takes[4] != null && takes[5] != null) Go(5);
                else Go(4);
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
            g.DrawString("指向性测试", f1, new SolidBrush(ACC), S(20), S(26));
            for (int i = 0; i < STEPS.Length; i++) {
                int y = S(86 + i * 50); bool cur2 = i == step;
                Rectangle c = new Rectangle(S(20), y, S(26), S(26));
                using (SolidBrush b = new SolidBrush(cur2 ? ACC : i < step ? GOOD : Color.FromArgb(214, 220, 226))) g.FillEllipse(b, c);
                g.DrawString(i < step ? "✓" : "" + (i + 1), fb, i <= step ? Brushes.White : Brushes.DimGray, c, Fmt(StringAlignment.Center));
                g.DrawString(STEPS[i], cur2 ? fb : f, new SolidBrush(cur2 ? INK : DIM), S(54), y + S(3));
            }
        }
    }
    void Polar(Graphics g, int m, float cx, float cy, float r, Color c) {                 // 小指向图，正面画时朝左，背面画时朝右
        PointF[] p = new PointF[72]; double a = m == 0 ? 1 : m == 1 ? 0.5 : 0.366, sh = m == 0 ? 0 : m == 1 ? 0.5 : 0.4; int dir2 = step == 4 ? -1 : 1; if (m > 0) r *= 1.5f;
        for (int i = 0; i < 72; i++) { double t = i * Math.PI / 36, v = Math.Abs(a + (1 - a) * Math.Cos(t)); p[i] = new PointF((float)(cx + dir2 * (r * sh - r * v * Math.Cos(t))), (float)(cy - r * v * Math.Sin(t))); }
        using (SolidBrush b = new SolidBrush(c)) g.FillPolygon(b, p, FillMode.Winding);
    }
    void PaintList(object s, PaintEventArgs e) {
        Graphics g = e.Graphics; Smooth(g); int w = (list.Width - S(24)) / 3, h = list.Height - 1;
        using (Font fb = F(12, true), f = F(10, false))
            for (int i = 0; i < 3; i++) {
                int m = ORDER[step == 4 ? 1 : 0][i], x = i * (w + S(12)); bool on = i == sub, done = takes[m + (step == 4 ? 3 : 0)] != null;
                Rectangle r = new Rectangle(x + 1, 1, w - 3, h - 3);
                using (SolidBrush b = new SolidBrush(on ? Color.FromArgb(232, 244, 246) : Color.FromArgb(250, 251, 252))) g.FillRectangle(b, r);
                using (Pen p = new Pen(on ? ACC : GRID, on ? S(2) : 1)) g.DrawRectangle(p, r);
                Polar(g, m, x + S(42), h / 2f, S(20), done ? GOOD : on ? ACC : Color.FromArgb(176, 184, 192));
                g.DrawString((i + 1) + ". " + MODES[m] + (step == 3 ? "正面" : "背面"), fb, new SolidBrush(INK), x + S(82), S(16));
                g.DrawString(POS[m].Substring(0, 4), f, new SolidBrush(DIM), x + S(84), S(44));
                string t = done ? "✓ 完成" : !on ? "等待" : phase == "meas" ? "正在测……" : phase == "count" ? "准备……" : phase == "bad" ? "! 重测" : "轮到它了";
                g.DrawString(t, f, new SolidBrush(done ? GOOD : on ? (phase == "bad" ? BAD : ACC) : DIM), x + S(84), S(68));
            }
    }
    void PaintPic(object s, PaintEventArgs e) {                     // 俯视图
        Graphics g = e.Graphics; Smooth(g);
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
            g.DrawString("底座", f, new SolidBrush(INK), bs, Fmt(StringAlignment.Center));
            g.FillRectangle(new SolidBrush(Color.FromArgb(70, 76, 84)), hx - S(26), cy - S(9), S(52), S(18));
            g.FillEllipse(new SolidBrush(Color.FromArgb(28, 30, 34)), hx - d * S(24) - S(22), cy - S(17), S(44), S(34));
            using (Pen p = new Pen(ACC, S(3))) { p.CustomEndCap = new AdjustableArrowCap(4, 5); g.DrawLine(p, hx - d * S(52), cy, hx - d * S(104), cy); }
            using (Pen p = new Pen(DIM, 1)) { p.StartCap = p.EndCap = LineCap.ArrowAnchor; int yy = pic.Height - S(16); g.DrawLine(p, S(112), yy, hx - S(2), yy); }
            g.DrawString("30–50 cm", f, new SolidBrush(INK), S(225), pic.Height - S(36));
            g.DrawString(backw ? "背面：麦头背对音箱（整个底座转了 180°）" : "正面：海绵尖端正对音箱", f, new SolidBrush(ACC), S(12), S(8));
            if (backw) g.DrawString("这边别站人", f, new SolidBrush(WARN), S(600), cy - S(10));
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
                g.DrawString(string.Format("已完成 {0} / 6", n), f, new SolidBrush(DIM), 0, h + S(2)); return;
            }
            g.FillRectangle(new SolidBrush(Color.FromArgb(206, 232, 216)), X(72), 0, X(84) - X(72), h);
            double v2 = mic.Ok && mic.ZeroSec < 0.3 ? Spl(mic.Db(0.3, false)) : 0;
            g.FillRectangle(new SolidBrush(v2 > 84 ? BAD : v2 >= 72 ? GOOD : Color.FromArgb(120, 170, 180)), 0, S(4), X(v2), h - S(8));
            for (int d = 30; d <= 100; d += 10) g.DrawString("" + d, f, new SolidBrush(DIM), Math.Min(X(d), w - S(24)), h + S(2));
            g.DrawString("麦头处声压级 dB（估计值）", f, new SolidBrush(DIM), w - S(170), h + S(18));
        }
    }
    // ---- 结果：上面表格，下面曲线
    const double YTOP = 6, YBOT = -36;
    RectangleF Plot { get { return new RectangleF(S(44), S(204), res.Width - S(44) - S(70), res.Height - S(204) - S(30)); } }
    float Xf(double f) { RectangleF p = Plot; return (float)(p.Left + (Math.Log(f / 500) / Math.Log(16)) * p.Width); }
    float Yf(double v) { RectangleF p = Plot; return (float)(p.Top + (YTOP - Math.Max(YBOT, Math.Min(YTOP, v))) / (YTOP - YBOT) * p.Height); }
    void Hover(int x, int y) {
        int h = -1; RectangleF p = Plot;
        if (Res != null && x >= p.Left - S(8) && x <= p.Right + S(8) && y >= p.Top && y <= p.Bottom) { double best = 1e9; for (int b = Ana.B0; b < Ana.BANDS.Length; b++) { double d = Math.Abs(Xf(Ana.BANDS[b]) - x); if (d < best) { best = d; h = b; } } }
        if (h != hover) { hover = h; res.Invalidate(); }
    }
    static string Hz(double f) { return f >= 1000 ? (f / 1000).ToString("0.##") + " kHz" : f + " Hz"; }
    void PaintRes(object s, PaintEventArgs e) {
        if (Res == null) return;
        Graphics g = e.Graphics; Smooth(g); RectangleF p = Plot;
        int[] cx = { 0, 110, 190, 270, 400, 510, 620 }; int[] cw = { 110, 80, 80, 130, 110, 110, 120 };
        string[] hd = { "模式", "正面 dB", "背面 dB", "正反差", "预期", "房间里", "结论" };
        using (Font f = F(10, false), fb = F(11.5, true), fs = F(8.5, false)) using (SolidBrush ink = new SolidBrush(INK), dim = new SolidBrush(DIM)) using (Pen grid = new Pen(GRID)) {
            for (int c = 0; c < 7; c++) g.DrawString(hd[c], f, dim, new RectangleF(S(cx[c]), S(2), S(cw[c]), S(24)), Fmt(c == 0 ? StringAlignment.Near : StringAlignment.Center));
            for (int m = 0; m < 3; m++) {
                float y = S(28 + m * 36); g.DrawLine(grid, 0, y, res.Width, y);
                using (SolidBrush b = new SolidBrush(SER[m])) g.FillEllipse(b, S(4), y + S(12), S(12), S(12));
                string[] v = { MODES[m], Db(Res.G[m, 0]), Db(Res.G[m, 1]), (Res.Lim[m] ? "> " : "") + Res.FB[m].ToString("0.0;−0.0") + " dB", EXPECT[m], Res.FBR[m].ToString("0.0;−0.0") + " dB", GradeText(Res.Grade[m]) };
                for (int c = 0; c < 7; c++) {
                    Color col = c == 6 ? (Res.Grade[m] == 2 ? GOOD : Res.Grade[m] == 1 ? WARN : BAD) : c == 4 || c == 5 ? DIM : INK;
                    using (SolidBrush b = new SolidBrush(col)) g.DrawString(v[c], c == 0 || c == 3 || c == 6 ? fb : f, b, new RectangleF(S(cx[c] + (c == 0 ? 24 : 0)), y, S(cw[c] - (c == 0 ? 24 : 0)), S(36)), Fmt(c == 0 ? StringAlignment.Near : StringAlignment.Center));
                }
            }
            g.DrawLine(grid, 0, S(136), res.Width, S(136));
            g.DrawString("各频率上，背面比正面低多少（dB，越往下压得越狠）", f, ink, 0, S(146));
            float lx = 0; for (int m = 0; m < 3; m++) { using (Pen q = new Pen(SER[m], S(2))) g.DrawLine(q, lx + S(2), S(184), lx + S(22), S(184)); g.DrawString(MODES[m], fs, dim, lx + S(26), S(176)); lx += S(72); }
            for (int v = 0; v >= -36; v -= 12) { g.DrawLine(grid, p.Left, Yf(v), p.Right, Yf(v)); g.DrawString(v == 0 ? "0" : "−" + (-v), fs, dim, new RectangleF(0, Yf(v) - S(10), S(38), S(20)), Fmt(StringAlignment.Far)); }
            foreach (double fr in new double[] { 500, 1000, 2000, 4000, 8000 }) g.DrawString(fr >= 1000 ? (fr / 1000) + " kHz" : "500 Hz", fs, dim, new RectangleF(Xf(fr) - S(30), p.Bottom + S(6), S(60), S(20)), Fmt(StringAlignment.Center));
            if (hover >= 0) using (Pen q = new Pen(Color.FromArgb(150, 158, 166))) g.DrawLine(q, Xf(Ana.BANDS[hover]), p.Top, Xf(Ana.BANDS[hover]), p.Bottom);
            float[] ly = new float[3]; int nb = Ana.BANDS.Length;
            for (int m = 0; m < 3; m++) {
                PointF[] pts = new PointF[nb - Ana.B0]; for (int b = Ana.B0; b < nb; b++) pts[b - Ana.B0] = new PointF(Xf(Ana.BANDS[b]), Yf(Res.Curve[m][b]));
                using (Pen q = new Pen(SER[m], S(2))) { q.LineJoin = LineJoin.Round; g.DrawLines(q, pts); }
                if (hover >= 0) { PointF c = pts[hover - Ana.B0]; g.FillEllipse(Brushes.White, c.X - S(6), c.Y - S(6), S(12), S(12)); using (SolidBrush b = new SolidBrush(SER[m])) g.FillEllipse(b, c.X - S(4), c.Y - S(4), S(8), S(8)); }
                ly[m] = pts[pts.Length - 1].Y;
            }
            int[] o = { 0, 1, 2 }; float[] ks = (float[])ly.Clone(); Array.Sort(ks, o);                       // 右端直接标名字，挤在一起就错开
            float prev = -1000; for (int i = 0; i < 3; i++) { float y = Math.Max(ly[o[i]], prev + S(17)); prev = y; g.DrawString(MODES[o[i]], f, ink, p.Right + S(8), y - S(9)); }
            if (hover >= 0) {
                string[] t = { Hz(Ana.BANDS[hover]), "", "", "" }; for (int m = 0; m < 3; m++) t[m + 1] = MODES[m] + "  " + Db(Res.Curve[m][hover]) + " dB";
                float tw = S(128), th = S(88), tx = Xf(Ana.BANDS[hover]) + S(12); if (tx + tw > p.Right) tx -= tw + S(24); float ty = p.Bottom - th - S(6);
                g.FillRectangle(Brushes.White, tx, ty, tw, th); g.DrawRectangle(grid, tx, ty, tw, th);
                for (int i = 0; i < 4; i++) { if (i > 0) using (Pen q = new Pen(SER[i - 1], S(2))) g.DrawLine(q, tx + S(8), ty + S(14 + i * 20), tx + S(20), ty + S(14 + i * 20)); g.DrawString(t[i], fs, i == 0 ? dim : ink, tx + S(i == 0 ? 8 : 26), ty + S(5 + i * 20)); }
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
if ($TestOut -eq '') { [MicDir.App]::Run([bool]$Sim, $dir) }
