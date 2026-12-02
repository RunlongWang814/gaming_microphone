# USB Gaming Mic

**开源的 USB-C 鹅颈麦克风。** 麦头里有两颗数字硅麦，前后相距 10 mm，组成端射阵列。底座上的 MODE 拨杆可以在全指向、心形、超心形三种指向之间切换。插上电脑就能用，不用装驱动。

![固件](https://img.shields.io/badge/%E5%9B%BA%E4%BB%B6-STM32H743-03234B)
![USB](https://img.shields.io/badge/USB-UAC2_48kHz%2F24bit-555)
![KiCad](https://img.shields.io/badge/%E7%94%B5%E8%B7%AF%E6%9D%BF-KiCad_9-314CB0)
![代码许可证](https://img.shields.io/badge/%E4%BB%A3%E7%A0%81-MIT-blue)
![硬件许可证](https://img.shields.io/badge/%E7%A1%AC%E4%BB%B6-CERN--OHL--P--2.0-green)

<p align="center">
  <img src="资料/图片/底座_正面右侧.png" width="45%" alt="底座正面和右侧：电平灯、GAIN 旋钮、DENOISE、MUTE、MODE">
  <img src="资料/图片/底座_背面右侧.png" width="45%" alt="底座背面和右侧：POWER 开关、USB-C 插口">
</p>

> **English summary.** USB Gaming Mic is an open-source USB-C gooseneck microphone. Two PDM MEMS
> microphones (Infineon IM73D122) sit 10 mm apart in an endfire pair. An STM32H743 combines them
> in real time to give omni, cardioid or supercardioid pickup, selected with a three-position switch.
> It enumerates as a driverless USB Audio Class 2 device (48 kHz, 24-bit). The base has a 12-segment
> level meter, a gain knob, a hardware mute that cuts power to the microphones, and a
> noise-reduction button. Everything is in this repository: KiCad boards with JLCPCB production
> files, scripted Fusion enclosures with two-colour print files, MATLAB/Simulink models with the
> generated DSP code, the firmware, and Windows tools for calibration and measurement.
> Documentation is in Chinese. Code is MIT, hardware is CERN-OHL-P-2.0.

## 目录

- [特点](#特点)
- [实测结果](#实测结果)
- [工作原理](#工作原理)
- [硬件](#硬件)
- [外壳](#外壳)
- [怎么用](#怎么用)
- [自己做一支](#自己做一支)
- [仓库结构](#仓库结构)
- [开发工具](#开发工具)
- [项目状态和已知限制](#项目状态和已知限制)
- [许可证](#许可证)
- [致谢](#致谢)

## 特点

- **三种指向，一个拨杆切换**
  - 全指向：几个人围着一起说话时用。
  - 心形：只听前面，正后方压得最多。平时用这个。
  - 超心形：两侧和斜后方也压得多，旁边有人打字、说话时用。
  - 拨完以后，电平灯亮 1 / 2 / 3 颗，告诉你现在是哪一种。
- **免驱 USB 音频**：USB Audio Class 2.0，单声道，48 kHz、24 位，异步传输。电脑的录音音量滑块和静音也能用。
- **硬件闭麦**：MUTE 键接的是一个 D 触发器。闭麦时直接切断麦头的电源和时钟，固件也打不开。红灯亮就是物理上收不到声音。
- **两颗麦出厂校准**：长按 DENOISE 5 秒进入校准。对着音箱测两次，第二次把麦头转 180°。固件算出两颗麦的增益差和时间差，存进 Flash。附带一个 Windows 校准向导，一步一步带你做。
- **电平表**：12 颗灯，6 绿、3 黄、2 橙、1 红。快上慢下，峰值保持 1 秒。另有三颗状态灯：收音（白）、闭麦（红）、降噪（白）。
- **降噪**：按 DENOISE 打开下行扩展器。−50 dBFS 以下按 1:2 压低，最多压 30 dB。不说话时，键盘声和风扇声会小很多。
- **处理链**：用 Simulink 建模，Embedded Coder 生成 C 代码。仿真、测试台和固件用的是同一份算法。
- **外壳**：用 Fusion API 脚本建模，全部参数化。底座是一个两色 3MF，标识直接打成第二色，不用贴纸。
- **测量工具**：频响测试、指向性测试和校准向导，都是双击就能运行的 Windows 程序。用一只普通的监听音箱就能测。

## 实测结果

下面是在一块装好的板子上测的（2026-11-30，普通房间、桌面上，监听音箱离麦头 30–50 cm）。

| 项目 | 结果 | 说明 |
|---|---|---|
| 指向性：正面比背面高多少（500 Hz–4 kHz，时间门控） | 全指向 **1.4 dB** · 心形 **16.5 dB** · 超心形 **10.9 dB** | 超心形的零点在 125°，不在正后方，所以正后方本来就只压约 11 dB。心形在桌面上测，结果受桌面和身体反射限制，仿真同样条件下是 13–18 dB |
| 正前方频响（3.4–12 kHz，桌面摆法能测到的范围） | 三种模式和设计曲线最大差 **2.4 dB** | 设计曲线 = 外壳的声学有限元 + 固件处理链。全指向 8 kHz 附近的凹陷是外壳前端面的反射，和设计一致（设计 7.2 kHz −9 dB，实测 8.1 kHz −11 dB） |
| 心形、超心形相对全指向的频响（200 Hz 以上） | 和设计吻合，误差约 ±2 dB | 这条曲线不受音箱本身频响影响 |
| 两颗麦校准 | 两次校准结果相差 0.13 dB、1.0 µs | 这块板上两颗麦本来就很接近，校准改动很小 |

<p align="center">
  <img src="资料/图片/指向性测试结果.png" width="49%" alt="指向性测试结果">
  <img src="资料/图片/频响测试结果.png" width="49%" alt="频响测试结果">
</p>

仿真数字（两颗麦完全一致、带麦头外壳；详见 [设计参考.md](设计参考.md) §22、§34、§35）：

| 项目 | 全指向 | 心形 | 超心形 |
|---|---|---|---|
| 指向性指数 DI（1 kHz） | 0 dB | 4.8 dB | 5.7 dB |
| 正后方（1–4 kHz） | 0 dB | −36 至 −41 dB | 约 −12 dB |
| 等效自噪声（A 计权） | 18 dB(A) | 约 27 dB(A) | 约 28.5 dB(A) |

硅麦的满量程是 120 dB SPL。嘴离麦 10 cm 说话时约 80 dB SPL，比指向模式的自噪声高 50 dB 以上，听不到嘶嘶声。

## 工作原理

两颗麦一前一后排在麦头的中线上：A 在前，B 在后。从正前方来的声音先到 A，再到 B；从后面来的声音正好相反。把 B 延时 τ 再从 A 里减掉，就能抵消掉某个方向来的声音：

- **心形**：τ = T（声音走过两颗麦间距的时间），正后方抵消。
- **超心形**：τ ≈ 0.577 T，零点落在 125°。
- **全指向**：直接取 (A + B) / 2。

麦头外壳会让声音绕着走，两颗麦的声学有效间距只有 8.7 mm（物理间距是 10 mm），所以 T 按 25.4 µs 算。相减以后低频会变小，要用 EQ 补回来。低频补得越多，自噪声放大得也越多，所以 250 Hz 以下不做差分，直接用全指向。

<p align="center">
  <img src="仿真/图/1_理想指向图.png" width="90%" alt="三种模式的理想指向图">
</p>

信号处理链（`固件/App/Src/dsp_chain.c` 和 Simulink 生成的 `endfire_dsp`）：

```mermaid
flowchart LR
  A["前麦 A<br/>IM73D122"] -->|"PDM 3.072 MHz"| D
  B["后麦 B<br/>IM73D122"] -->|"PDM 3.072 MHz"| D
  D["DFSDM<br/>Sinc4 · 抽取 32<br/>→ 96 kHz"] --> C["校准<br/>B 路增益<br/>+ 分数延时"]
  C --> X["端射处理<br/>250 Hz 分频<br/>低频：(A+B)/2<br/>高频：A − B 延时 τ，再加 EQ<br/>96 → 48 kHz"]
  X --> P["80 Hz 高通<br/>降噪（下行扩展）<br/>GAIN 0 … +20 dB<br/>电脑端音量<br/>限幅 −1 dBFS"]
  P --> U["USB UAC2<br/>48 kHz · 24 位"]
```

- 每 1 ms 处理一块：每路 96 个输入样本，输出 48 个样本。仿真估算只用到 H743 算力的约 1.5 %。
- 开麦、闭麦、切换模式时都会淡入淡出，不会有“砰”的一声。闭麦后再开麦，约 0.1 秒后出声。
- 两颗麦的灵敏度公差是 ±1 dB，不校准的话，超心形基本退化成全指向。所以增益和延时**都要校准**（§22.3）。只在正前方测一次，会被墙面和桌面的反射带偏，所以要测两次：正对音箱一次，转 180° 再一次，两次取平均（§24）。

## 硬件

整机有三块板：麦头板在鹅颈顶端，主板和灯板在底座里。麦头板通过鹅颈里的 5 芯线（JST GH 5P）接到主板。

<p align="center">
  <img src="电路板/导出/主板/主板PCB_3D.png" width="48%" alt="主板 3D 图">
</p>
<p align="center">
  <img src="电路板/导出/灯板/灯板PCB_3D.png" width="48%" alt="灯板 3D 图">
  <img src="电路板/导出/麦头板/麦头板PCB_3D.png" width="48%" alt="麦头板 3D 图">
</p>

| 板 | 尺寸 / 层数 | 主要器件 |
|---|---|---|
| **主板** | 84 × 60 mm，4 层 | STM32H743VIT6（Cortex-M7，跑在 400 MHz）和 24.576 MHz 晶振；USB-C（HRO TYPE-C-31-M-12）和 USBLC6-2SC6 ESD 保护；TLV75733P 给 MCU 供电，LP5907 低噪 LDO 专门给麦供电；74LVC1G17 和 74LVC1G74 组成闭麦锁存，74LVC1G08 做麦的时钟门控；AO3401A 电源开关；RK09K 10 kΩ 增益电位器；C&K OS103011 三档 MODE 拨杆和 OS102011 电源拨杆；PTS645 侧按键（MUTE、DENOISE）；B3U BOOT 键；SWD 和 UART 排针 |
| **灯板** | 56 × 14 mm，2 层，黑色阻焊、沉金 | 12 颗欧司朗 0603 雾面灯做电平表（6 绿、3 黄、2 橙、1 红）；3 颗状态灯（收音白、闭麦红、降噪白）。只在正面贴片，竖插在主板前沿 |
| **麦头板** | 45 × 10 mm，2 层 | 两颗 Infineon IM73D122 PDM 硅麦（SNR 73 dB(A)、IP57），相距 10 mm；74LVC2G34 缓冲两路数据线，驱动鹅颈里的长线 |

- 原理图 PDF 在 `电路板/导出/<板>/`：[主板](电路板/导出/主板/主板原理图.pdf)、[灯板](电路板/导出/灯板/灯板原理图.pdf)、[麦头板](电路板/导出/麦头板/麦头板原理图.pdf)。同一个文件夹里还有 PCB 效果图、走线图和整板 STEP。
- 电源：USB 5 V → 电源开关 → 两路 3.3 V LDO。MCU 一直有电；闭麦只关麦头的 LDO 和时钟。
- USB 差分线按 90 Ω 走，晶振和 USB 都有专门的走线规则（§26、§27）。
- 烧录：按住 BOOT 再打开电源，就进入 ST 自带的 USB DFU 模式，不需要调试器。

## 外壳

| 部件 | 版本 | 文件 |
|---|---|---|
| 底座 | v17（定稿） | [`外壳/底座_v17_导出/`](外壳/底座_v17_导出/)：两色 3MF、带切片设置的上盖 3MF、前脸试片、装配 STEP |
| 麦头 | v5 | [`外壳/麦头_v5_导出/`](外壳/麦头_v5_导出/)：上下两半 STL、打印排版 3MF、装配 STEP |
| 麦头（试装中） | v9 | [`外壳/麦头_v9_导出/`](外壳/麦头_v9_导出/)：配内孔 Ø12 的海绵，只有两条侧筋 |

- **底座**：92.3 × 65.8 × 41.5 mm，分托盘和上盖两件。
  - 托盘地板里放 8 颗 M10 螺母做配重，共约 88 g。
  - 后面两颗 M3×16 螺丝拧进上盖里的热熔铜螺母，前面两颗 M2×8 自攻螺丝。
  - 鹅颈从顶面正中插进来，下面压一颗 M10 螺母。
  - 标识（GAIN、DENOISE、MUTE、MODE、POWER、状态灯图标、电平三角）都是第二色，和外壳打在同一个模型里。用双色打印机直接打，顶面默认不带字。
- **麦头**：上下两半夹住麦头板，海绵套在前面。鹅颈那端是 M8 螺母。固件里的有效间距 8.7 mm 是按 v5 外壳仿真出来的，换外壳形状要重新算（§35）。
- 外壳全部由 [`外壳/脚本/`](外壳/脚本/) 里的 Fusion API 脚本生成，见那里的 README。脚本建完模以后会把上盖沿装配路径扫一遍，检查装得进去，不只是检查合上以后的位置。

## 怎么用

完整的使用说明（带插图，给不懂音频的人看）：[资料/使用说明书/说明书.pdf](资料/使用说明书/说明书.pdf)。

| 操作件 | 位置 | 作用 |
|---|---|---|
| **POWER** 拨杆 | 背面 | ● 开、○ 关 |
| **MUTE** 键 | 右侧 | 闭麦 / 开麦。每次开电源都是闭麦状态，要按一下才开始收音 |
| **DENOISE** 键 | 右侧 | 打开 / 关闭降噪。长按 5 秒进入校准模式 |
| **GAIN** 旋钮 | 右侧 | 0 → +20 dB。正常说话时，让电平灯跳到黄色 |
| **MODE** 拨杆 | 右侧 | 往前：全指向；中间：心形；往后：超心形 |
| BOOT 针孔 | 背面 | 更新固件用 |

| 灯 | 意思 |
|---|---|
| 白色麦克风灯 | 正在收音 |
| 红灯 | 闭麦，麦头已断电 |
| 右边的白灯 | 降噪开着 |
| 电平灯 | 绿：偏小；黄：刚好；橙：偏大；红：削波 |
| 电平灯亮 1 / 2 / 3 颗，0.5 秒 | 刚切换了 MODE |

在 Windows 里它叫“麦克风 (USB Gaming Mic)”，在“设置 → 声音 → 输入”里选它。电脑上的音量保持 100，大小用 GAIN 旋钮调。

## 自己做一支

所有设计决定、计算和改动记录都在 **[设计参考.md](设计参考.md)** 里（§1–§38）。下面只是步骤。

### 1. 电路板下单

三块板的 `production/` 文件夹里是嘉立创（JLCPCB）的下单文件，用 KiCad 的 Fabrication Toolkit 插件导出：

| 板 | 文件夹 | 下单选项 |
|---|---|---|
| 主板 | [`电路板/主板/production/`](电路板/主板/production/) | 4 层，1.6 mm |
| 灯板 | [`电路板/灯板/production/`](电路板/灯板/production/) | 2 层，**黑色阻焊、沉金**，只贴正面 |
| 麦头板 | [`电路板/麦头板/production/`](电路板/麦头板/production/) | 2 层 |

- 每个文件夹里有 Gerber 压缩包、`bom.csv`、`positions.csv`。上传压缩包，选贴片，再上传 BOM 和坐标文件。
- 插件件（电位器、拨杆、侧按键、排针、JST GH 座、灯板插座）自己手焊。
- 麦头板贴片备注写“MEMS 麦克风，免清洗，禁止水洗 / 超声”。

### 2. 采购

[`采购清单BOM.xlsx`](采购清单BOM.xlsx) 有每块板的元件，以及鹅颈、海绵、5 芯屏蔽线、螺丝、螺母等结构件。按表里的假设（每种板打样 5 片、贴片 2 片，加上备件和结构件）约 ¥880，其中元件约 ¥640（2026-10 估价）。STM32H743 是最贵的一颗。

- 鹅颈：30–45 cm，空心，底座那端 M10 外螺纹，麦头那端 M8。螺母要买和鹅颈螺距一样的（M10×1 还是 M10×1.5）。
- 配重：8 颗 M10 螺母，要买 GB/T 6170（对边 16 mm）。DIN 934 的对边是 17 mm，放不进去。

### 3. 打印外壳

- 底座：用 `底座_v17_双色.3mf`，两种颜色已经涂好。或者直接用 `底座_v17_上盖_打印_带设置.3mf`，切片设置是 Bambu Lab X2D 的。
- 建议先打 `底座_v17_前脸试片_打印_带设置.3mf`（约 50 分钟），确认灯窗高度和自己的灯板对得上，再打整个上盖（约 3 小时 40 分钟）。
- 配重螺母槽从托盘里面开口，打完放进 8 颗 M10 螺母，上面贴一层聚酰亚胺（Kapton）胶带绝缘，打印时不用暂停（§32.7）。
- 两色模型在 Bambu Studio 里要关掉“检测薄壁”（Detect thin wall），否则字会出现空洞。

### 4. 编译和烧录固件

需要 STM32CubeIDE 2.1（用它自带的 gcc 14.3、CMake、Ninja）。详见 [固件/README.md](固件/README.md)。

```powershell
# 建一个不含中文的目录联接（路径里有中文时 gcc 会出错）
New-Item -ItemType Junction -Path C:\stm32\gaming_mic_fw -Target '<仓库路径>\固件'
# 编译 Release
powershell -ExecutionPolicy Bypass -File C:\stm32\gaming_mic_fw\tools\build.ps1 Release
```

烧录：按住 BOOT（背面针孔）再打开电源，板子进入 USB DFU 模式：

```powershell
STM32_Programmer_CLI -c port=USB1 -w C:\stm32\gaming_mic_fw\build\Release\gaming_mic_fw.hex -v
```

刚烧完的板子是闭麦状态（锁存上电默认闭麦），录到的全是 0。按一下 MUTE 就好。

### 5. 校准

两颗麦一定要校准，否则心形和超心形的效果会差很多。

1. 双击 [`资料/校准/开始校准.cmd`](资料/校准/)。
2. 跟着向导做：放好麦头和音箱，程序自己播放粉红噪声。测完第一次，把麦头转 180° 再测一次。
3. 结果存在板子的 Flash 里（两个扇区轮流写，带 CRC），断电不丢。

向导用 WASAPI 独占模式录音，绕开 Windows 自带的语音处理。在桌面上、离一只监听音箱 30–50 cm 就能做。

### 6. 测试

| 程序 | 测什么 | 需要 |
|---|---|---|
| [`资料/指向性测试/开始测试.cmd`](资料/指向性测试/) | 三种模式的正面和背面。用扫频加时间门控，去掉房间反射 | 一只音箱，麦头能转 180° |
| [`资料/频响测试/开始测试.cmd`](资料/频响测试/) | 三种模式的正前方频响，和内置的设计曲线对比 | 一只频响平直的监听音箱 |

两个程序都会把结果截图和数据存到各自的 `记录/` 文件夹。频响测试能测到多低，取决于离反射面有多远：放在桌面上约 3 kHz 以上，桌子边上约 400 Hz 以上。

## 仓库结构

| 路径 | 内容 |
|---|---|
| [`设计参考.md`](设计参考.md) | 主文档：按时间记下的每一步设计、计算、仿真结果和改动（§1–§38） |
| [`采购清单BOM.xlsx`](采购清单BOM.xlsx) | 元件和结构件的采购清单、价格估算 |
| `电路板/主板/`、`灯板/`、`麦头板/` | 三块板的 KiCad 工程；`production/` 是下单文件 |
| `电路板/导出/` | 原理图 PDF、PCB 效果图、走线图、整板 STEP |
| `电路板/厂家3D模型/` | USB-C 座、电位器、拨杆的厂家 STEP 模型 |
| `外壳/底座_v17_导出/`、`麦头_v5_导出/`、`麦头_v9_导出/` | 可以直接打印的外壳文件和装配 STEP |
| `外壳/脚本/` | 生成外壳的 Fusion API 脚本和两色 3MF 流程 |
| `仿真/` | MATLAB / Simulink：指向性、校准、分频点、麦头外壳声场、USB 阻抗。`图/` 是结论图，`生成代码/` 是给固件用的 C 代码 |
| `固件/` | STM32 固件（CMake 工程），见 [固件/README.md](固件/README.md) |
| `资料/使用说明书/` | 使用说明书（HTML 和 PDF） |
| `资料/校准/`、`指向性测试/`、`频响测试/` | Windows 端的校准向导和测试程序（PowerShell + C#，双击 `.cmd` 运行） |
| `资料/图片/` | README 用的图片 |

## 开发工具

| 用途 | 工具 |
|---|---|
| 电路板 | KiCad 9.0，Fabrication Toolkit 插件 |
| 固件 | STM32CubeIDE 2.1（gcc 14.3）、STM32CubeMX、STM32CubeProgrammer |
| 算法和仿真 | MATLAB / Simulink R2026a，Embedded Coder、MATLAB Coder、DSP System Toolbox |
| 外壳 | Autodesk Fusion（API 脚本），Python 3（numpy、Pillow），MATLAB（两色网格缝合） |
| 切片 | Bambu Studio 2.0（Bambu Lab X2D） |
| PC 端程序 | Windows PowerShell 5.1 + C#（WinForms、WASAPI），不用另外安装 |

## 项目状态和已知限制

**状态：能用的原型。** 三块板都已打样，固件已在板子上运行。声音、三种指向、校准、闭麦、电平表都在实物上验证过（2026-11）。

还没做或者要注意的：

- 降噪只有下行扩展（噪声门）。你说话的同时旁边很吵，那部分噪声压不掉。谱减法、RNNoise 还没做。
- 写校准值时要擦一个 128 KB 的 Flash 扇区，主循环会停 1–2 秒。校准时本来就是静音，所以没影响。
- 不能从固件直接跳进 DFU，更新固件要按 BOOT 键。
- 只有 UAC2：Windows 10/11 实测可用；macOS 和 Linux 自带 UAC2 驱动，但没测过；PS5、Switch 等游戏机需要 UAC1，用不了。
- USB VID `0xCAFE` 是 TinyUSB 的测试 VID，只能自己用，不能拿去卖。
- 全指向模式 7–8 kHz 有一个约 −10 dB 的凹陷，是麦头外壳前端面的反射造成的（§35.5 有可选的改法）。
- 底座约 190 g。麦头往右侧（旋钮那边）伸得太远，底座可能会翻。地板中间还有空位，可以再加一排配重螺母（§32.7）。
- 麦头外壳 v9 还在试装，固件参数是按 v5 定的。

## 许可证

本项目分两部分授权，详见 [LICENSE](LICENSE)：

- **代码**（`固件/`、`仿真/`、`外壳/脚本/`、`资料/` 里的 PC 端程序）：[MIT](LICENSES/MIT.txt)。
- **硬件**（`电路板/` 里的 KiCad 工程、下单文件和导出文件，`外壳/` 里的 3MF、STL、STEP，`采购清单BOM.xlsx`）：[CERN-OHL-P-2.0](LICENSES/CERN-OHL-P-2.0.txt)。
- 文档（README、`设计参考.md`、说明书）：MIT。
- 第三方部分保留原来的许可证：STM32 HAL（`固件/Drivers/STM32H7xx_HAL_Driver/`，BSD-3-Clause）、CMSIS（`固件/Drivers/CMSIS/`，Apache-2.0）、TinyUSB（`固件/Middlewares/Third_Party/tinyusb/`，MIT）、`电路板/厂家3D模型/` 里的厂家模型。

## 致谢

- [TinyUSB](https://github.com/hathach/tinyusb)：USB 协议栈。
- [STM32CubeH7](https://github.com/STMicroelectronics/STM32CubeH7)：HAL 驱动和 CMSIS。
- [KiCad](https://www.kicad.org/) 和 [Fabrication Toolkit](https://github.com/bennymeg/Fabrication-Toolkit)。
