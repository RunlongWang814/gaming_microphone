# 游戏麦克风固件（STM32H743VIT6）

固件版本 0.1.0（`app_config.h` 的 `FW_VERSION`）。2026-11-06 搭好工程，2026-11-27 起在板子上运行：USB 识别、两路声音、三种指向、闭麦、增益旋钮、电平表和两次法校准都在实物上验证过。设计依据见上一级的 `设计参考.md`（§3 固件参考、§16–§21 操作件、§24 校准、§36 本工程说明）。

## 目录

| 路径 | 内容 | 谁写的 |
|---|---|---|
| `gaming_mic_fw.ioc` | CubeMX 工程（引脚、时钟、外设），引脚分配以这份为准 | CubeMX |
| `Src/`、`Inc/`、`startup_stm32h743xx.s`、`cmake/` | CubeMX 生成的初始化代码。`main.c` 只在三个 USER CODE 段里调 `app_early_init()` / `app_init()` / `app_loop()` | CubeMX |
| `STM32H743xx_FLASH.ld` | 链接脚本，CubeMX 生成后改了两处（搜 `gaming_mic`）：Flash 留出最后 256 KB 给校准值；加 `.dma_buffer` 段放进 D2 SRAM | CubeMX + 手改 |
| `Drivers/` | ST 的 HAL 和 CMSIS（只提交了用到的头文件，见仓库 `.gitignore`） | CubeMX 拷贝 |
| `App/` | 应用层，全部手写 | 手写 |
| `Generated/endfire_dsp/` | 指向性处理链，从 `仿真/生成代码/` 复制（Simulink Embedded Coder） | MATLAB |
| `Generated/endfire_cal/` | 出厂校准算法，从 `仿真/生成代码/校准/` 复制（MATLAB Coder） | MATLAB |
| `Middlewares/Third_Party/tinyusb/` | TinyUSB 0.21.0 的 `src/`（MIT 许可，去掉了主机端和 Type-C） | 第三方 |
| `tools/build.ps1` | 命令行编译 | 手写 |
| `tools/cubemx_generate.txt` | CubeMX 命令行重新生成用的脚本 | 手写 |

### App/ 里的模块

| 文件 | 作用 |
|---|---|
| `app.c` | 主流程：MPU 和缓存、各模块初始化、主循环；`g_app_debug` 调试计数 |
| `app_config.h` | 所有可调常数：PDM 采样沿、增益范围、淡入淡出时间、降噪门限、电平表、校准存储地址、调试开关 |
| `audio_in.c` | DFSDM1 两路 PDM：通道 1（PB1，A 前麦）→ FLT0，通道 2（PC5，B 后麦）→ FLT1（RSYNC 同步）；Sinc4、FOSR 32 → 96 kHz；DMA1 Stream0/1 循环双缓冲，每 1 ms 一块 |
| `dsp_chain.c` | 原始数据转浮点 → `endfire_dsp` → 80 Hz 高通 → 降噪（下行扩展）→ 增益 → 主机音量 → 限幅 → 24 位；开麦 / 闭麦 / 换模式的静音和淡入淡出 |
| `controls.c` | 指向开关（PB12/PB13）、增益旋钮（PA6 ADC）、降噪键（PC13）和降噪灯（PB8） |
| `level_meter.c` | 12 段电平表（PE0–PE11，低电平亮），快上慢下、峰值保持 1 s |
| `cal_mode.c` | 两次法校准的状态机，电平表做进度条和结果提示 |
| `cal_store.c` | 校准值存 Flash：bank 2 扇区 6、7 轮流写，带 CRC |
| `usb_audio.c`、`usb_descriptors.c`、`tusb_config.h` | TinyUSB：UAC2 单声道麦克风，48 kHz、24 位（4 字节子槽），异步 IN 端点；序列号用芯片唯一 ID |

## 编译

要装 STM32CubeIDE 2.1（用它自带的 gcc 14.3、cmake、ninja）。在 PowerShell 里：

```bash
powershell -ExecutionPolicy Bypass -File C:\stm32\gaming_mic_fw\tools\build.ps1 Release
```

不带参数是 Debug。输出在 `C:\stm32\gaming_mic_fw\build\<Debug|Release>\`，有 `.elf` 和 `.hex`。

**一定要在 `C:\stm32\gaming_mic_fw` 里编译**，不要在仓库的中文路径下。这是一个指向本文件夹的目录联接（junction）。系统代码页是 1252，路径里有中文时 gcc 会出错。换电脑以后重新建：

```bash
powershell -Command "New-Item -ItemType Junction -Path C:\stm32\gaming_mic_fw -Target '<仓库路径>\固件'"
```

在 IDE 里打开：
- **STM32CubeIDE 2.x**：直接导入这个 CMake 工程，从 `C:\stm32\gaming_mic_fw` 打开。
- **VS Code**：用 STM32Cube 扩展打开同一个文件夹。

## 烧录

- **USB（DFU）**：按设计参考 §13.3 做。按住 BOOT 再打开电源开关，然后在 CubeProgrammer 里选 USB，烧 `.hex`。命令行也可以：

  ```bash
  STM32_Programmer_CLI -c port=USB1 -w C:\stm32\gaming_mic_fw\build\Release\gaming_mic_fw.hex -v
  ```

- **ST-LINK（SWD）**：单步调试用这个，CubeIDE 里直接 Debug。

## 改了 CubeMX 配置以后

1. 用 CubeMX 打开 `C:\stm32\gaming_mic_fw\gaming_mic_fw.ioc` 改、生成。也可以用命令行：

   ```bash
   cd %LOCALAPPDATA%\Programs\STM32CubeMX && jre\bin\java -jar STM32CubeMX.exe -q C:\stm32\gaming_mic_fw\tools\cubemx_generate.txt
   ```

2. 不会丢的部分：
   - `main.c` 的 USER CODE 段；
   - 顶层 `CMakeLists.txt`（CubeMX 只生成一次）。
3. 要检查的部分：
   - **链接脚本**：重新生成后，那两处 `gaming_mic` 修改还在不在。
   - **Advanced Settings**：`MX_DFSDM1_Init` 和 `MX_USB_OTG_FS_PCD_Init` 都要保持勾着 “Do Not Generate Function Call”。DFSDM 由 `audio_in.c` 配，USB 由 TinyUSB 管。
4. 不要在 CubeMX 里打开 DFSDM 的滤波器 / DMA，也不要打开 USB 的中断或 USB_DEVICE 中间件，否则会和 `App/` 里的中断处理函数重名。

`仿真/` 里重新生成了 `endfire_dsp` 或 `endfire_cal` 以后，把 `.c` / `.h` 复制到 `Generated/` 对应文件夹。`ert_main.c` 不要复制。

## 运行方式

没有 RTOS。中断优先级：
- DMA1 Stream0/1：1；
- USB：3；
- SysTick：15。

主循环做这几件事：
1. 一直调 `tud_task()`。
2. 有新的 1 ms 数据块，就跑处理链，把 48 个样本写进 TinyUSB 的 FIFO。TinyUSB 按 FIFO 水位每帧发 47/48/49 个样本。
3. 每 10 ms 轮询一次开关、旋钮、按键，跑一步校准状态机。
4. 每 20 ms 刷新一次电平表。

开麦 / 闭麦（§20.4）：
- 每 1 ms 读一次 MIC_ON（PB9），一变低立刻静音。
- 变高要连续 30 ms 才算开麦。之后丢掉 50 ms 数据，清零滤波器，再让处理链空跑 30 ms，最后淡入 20 ms。
- 原始输入超过 ±0.9 满量程时，也走一遍上面的启动过程。

## 调试

- `g_app_debug`：接上调试器，在 Live Expressions 里看。
  - `proc_cycles_last` / `_max`：处理一块要多少 CPU 周期（399 360 = 100 %）。
  - `overruns`：主循环来不及处理的块数。
  - `cal_valid`：Flash 里有没有校准值。
- `app_config.h` 里的 `APP_DEBUG_RAW_OUTPUT`：
  - 设成 1，USB 直接送 A 路原始信号；设成 2，送 B 路。
  - 用 Audacity 录下来，就能分别确认两颗麦都有声音、PDM 采样沿对不对。
- USART1（PA9/PA10）已经初始化，但还没往里打印东西。

## 新板子上电检查

每块新焊好的板子，烧完固件后按这个顺序查一遍：

1. 插上电脑，设备管理器里出现 “麦克风 (USB Gaming Mic)”（名字在 `App/Inc/app_config.h` 的 `USB_PRODUCT_NAME` 里改），Windows 声音设置里能选它，格式只有 48 kHz、24 位一项。
2. 设 `APP_DEBUG_RAW_OUTPUT` = 1 和 2，分别录 A、B 两路。
   - 两路都应该是干净的语音。
   - 如果是噪声或满幅，把 `MIC_SPI_EDGE` 改成下降沿再试（§3.2）。
3. 拨指向开关，电平表亮的段数对应模式：1 段 = 全指向，2 段 = 心形，3 段 = 超心形。拨到一头反了，就对调 `controls.c` 里 `read_mode_pins()` 的两行。
4. 旋钮顺时针，增益应该变大，电平表上升。
5. 按闭麦键（硬件锁存）：输出立刻变静音，不应该有“砰”声；再打开，约 0.1 s 后淡入。
6. 看 `g_app_debug.proc_cycles_max`，确认算力够；`overruns` 应该一直是 0。
7. 按 §24.2 做一次校准，确认结果能写进 Flash，断电后还在（`cal_valid` = true）。
8. 校准时在室外或空旷的地方，看报出来的 m。约 0.98 说明有效间距 8.7 mm 是对的（§35.5）。

## 还没做的

- 降噪只有下行扩展（噪声门），谱减法、RNNoise 还没写（§21.3）。
- 写校准值时，擦一个 128 KB 扇区约 1–2 s，主循环会停住。校准时本来就静音，所以先不管。
- 没做：从固件直接跳进 DFU（§13.4）、UAC1 兼容游戏机、HID 静音上报、电平表 PWM 渐变。
- USB 的 VID 0xCAFE 是 TinyUSB 的测试 VID，自己用可以，不能拿去卖。
