/* app_config.h —— 固件里可以调的常数（设计参考 §3、§16–§21、§24）。 */
#ifndef APP_CONFIG_H
#define APP_CONFIG_H

/* ---- USB 产品名：Windows 里显示成“麦克风 (USB Gaming Mic)”，最长 32 个字符。也可以在编译命令里用 -D 覆盖 */
#ifndef USB_PRODUCT_NAME
#define USB_PRODUCT_NAME       "USB Gaming Mic"
#endif

/* ---- 采样：DFSDM Sinc4、FOSR 32，CKOUT 3.072 MHz → 96 kHz；处理链输出 48 kHz */
#define AUDIO_FS_IN            96000u
#define AUDIO_FS_OUT           48000u
#define AUDIO_BLOCK_IN         96u      /* 每 1 ms 每路 96 个 96 kHz 样本（= endfire_dsp 的一帧） */
#define AUDIO_BLOCK_OUT        48u      /* 每 1 ms 输出 48 个 48 kHz 样本 */
#define DFSDM_FOSR             32u
#define DFSDM_FULL_SCALE       1048576.0f   /* Sinc4、FOSR 32 的满量程 ±32^4 = ±2^20 */

/* PDM 在哪个时钟沿采样（§3.2）。分析下来是上升沿，有 50–60 ns 裕量，还没实测；
 * 板子回来如果两路都是噪声或者满幅，改成 DFSDM_CHANNEL_SPI_FALLING 再试。 */
#define MIC_SPI_EDGE           DFSDM_CHANNEL_SPI_RISING

/* ---- 开麦（§0 #5、§20.4）：硅麦上电后 50 ms 数据不稳，丢掉，再等滤波器稳定，淡入 20 ms */
#define MIC_STARTUP_DISCARD_MS 50u
#define MIC_SETTLE_MS          30u
#define FADE_IN_MS             20u
#define FADE_OUT_MS            10u
#define MODE_SWITCH_HOLD_MS    5u       /* 切指向模式：淡出 → 换模式 → 静音 5 ms → 淡入 */
#define INPUT_OVERLOAD         0.9f     /* 原始输入超过 ±0.9 满量程：多半是麦头掉电，静音并重新走启动过程 */

/* ---- 增益旋钮（§18.5）：按 dB 线性映射。RV1 1 脚 3.3 V、3 脚 GND，顺时针电压变低 → 增益变大 */
#define GAIN_MIN_DB            0.0f
#define GAIN_MAX_DB            20.0f    /* IM73D122 比 IM69D130 热 10 dB，范围先定 0 → +20 dB（§30.3） */
#define GAIN_SMOOTH_MS         20.0f
#define POT_HYSTERESIS         0.01f    /* 1 % 量程的回差 */

/* ---- 输出处理 */
#define OUT_HPF_HZ             80.0f    /* §3.3 第 1 步：去直流 / 80 Hz 高通（放在 48 kHz 输出端） */
#define LIMIT_CEIL_DBFS        (-1.0f)
#define LIMIT_RELEASE_MS       50.0f

/* ---- 降噪（§21.3）：第一版只做下行扩展（噪声门），谱减法以后再加 */
#define NR_THRESHOLD_DBFS      (-50.0f)
#define NR_RATIO               2.0f     /* 门限以下 1:2 扩展 */
#define NR_FLOOR_DB            (-30.0f) /* 最多压 30 dB */
#define NR_ATTACK_MS           2.0f
#define NR_RELEASE_MS          80.0f

/* ---- 主机（Windows 录音音量滑块）可以设的音量范围，单位 1/256 dB（UAC2 规定） */
#define HOST_VOL_MIN           (-50 * 256)
#define HOST_VOL_MAX           0
#define HOST_VOL_RES           128      /* 0.5 dB 一档 */

/* ---- 电平表（§16.4） */
#define METER_PERIOD_MS        20u
#define METER_RELEASE_DB_S     20.0f
#define METER_HOLD_MS          1000u
#define MODE_SHOW_MS           500u     /* 切换指向模式后，电平表亮 1 / 2 / 3 段 0.5 s 作提示 */

/* ---- 按键 */
#define CTRL_PERIOD_MS         10u
#define DEBOUNCE_TICKS         3u       /* 连续 3 次相同才算（30 ms） */
#define NR_LONG_PRESS_MS       5000u    /* 长按降噪键 5 s 进校准（§24.2） */

/* ---- 校准存储（§11.3、§3.5）：Flash bank 2 最后两个 128 KB 扇区轮流写，带 CRC。
 * 链接脚本里 FLASH 长度要减掉这 256 KB（README 里写了改法）。 */
#define CAL_SECTOR_A_ADDR      0x081C0000u   /* bank 2 sector 6 */
#define CAL_SECTOR_B_ADDR      0x081E0000u   /* bank 2 sector 7 */
#define CAL_SECTOR_A           6u
#define CAL_SECTOR_B           7u
#define CAL_MEAS_MS            10000u   /* 每次测量 10 s，和 EP.cal.seconds 一致 */
#define CAL_TURN_TIMEOUT_MS    60000u   /* 等转身最多 60 s */

/* ---- 调板子用：1 = USB 直接输出 A 路（前麦）原始信号，2 = B 路（后麦），0 = 正常。
 * 原始 96 kHz 隔一个取一个送出去（有混叠，只用来听有没有声音、电平对不对、PDM 采样沿对不对）。 */
#define APP_DEBUG_RAW_OUTPUT   0

/* ---- 固件版本（写进校准记录，方便以后判断格式） */
#define FW_VERSION             0x00000100u   /* 0.1.0 */

/* 指向模式编号和 endfire_dsp 一致：1 心形、2 超心形、3 全指向 */
enum { MODE_CARDIOID = 1, MODE_SUPERCARDIOID = 2, MODE_OMNI = 3 };

#endif
