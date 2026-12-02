/* tusb_config.h —— TinyUSB 0.21.0 配置：USB2 OTG_FS（PA11/PA12）全速设备，一个 UAC2 单声道麦克风
 * （设计参考 §3.4）。48 kHz、24 位放在 4 字节子槽里，IN 端点异步，库按 FIFO 水位每帧发 47/48/49 个样本。 */
#ifndef TUSB_CONFIG_H_
#define TUSB_CONFIG_H_

#define CFG_TUSB_MCU                 OPT_MCU_STM32H7
#define CFG_TUSB_OS                  OPT_OS_NONE
#define CFG_TUSB_DEBUG               0

#define BOARD_TUD_RHPORT             0            /* TinyUSB 把 OTG_FS 记作 0 号口 */
#define CFG_TUD_ENABLED              1
#define CFG_TUD_MAX_SPEED            OPT_MODE_FULL_SPEED

/* 没开 USB 的 DMA（全速用 slave 模式），所以缓冲区放哪都行，不受 D-cache 影响 */
#define CFG_TUSB_MEM_SECTION
#define CFG_TUSB_MEM_ALIGN           __attribute__((aligned(4)))
#define CFG_TUD_ENDPOINT0_SIZE       64

#define CFG_TUD_AUDIO                1
#define CFG_TUD_CDC                  0
#define CFG_TUD_MSC                  0
#define CFG_TUD_HID                  0
#define CFG_TUD_MIDI                 0
#define CFG_TUD_VENDOR               0

/* ---- 音频：这几个只用来写描述符和算端点大小，驱动自己从描述符里读 */
#define CFG_TUD_AUDIO_FUNC_1_SAMPLE_RATE            48000
#define CFG_TUD_AUDIO_FUNC_1_N_BYTES_PER_SAMPLE_TX  4
#define CFG_TUD_AUDIO_FUNC_1_RESOLUTION_TX          24
#define CFG_TUD_AUDIO_FUNC_1_N_CHANNELS_TX          1

#define CFG_TUD_AUDIO_ENABLE_EP_IN                  1
#define CFG_TUD_AUDIO_EP_SZ_IN                      TUD_AUDIO_EP_SIZE(0, CFG_TUD_AUDIO_FUNC_1_SAMPLE_RATE, \
                                                      CFG_TUD_AUDIO_FUNC_1_N_BYTES_PER_SAMPLE_TX, \
                                                      CFG_TUD_AUDIO_FUNC_1_N_CHANNELS_TX)   /* 49 × 4 = 196 B */
#define CFG_TUD_AUDIO_FUNC_1_EP_IN_SZ_MAX           CFG_TUD_AUDIO_EP_SZ_IN
#define CFG_TUD_AUDIO_FUNC_1_EP_IN_SW_BUF_SZ        (4 * CFG_TUD_AUDIO_EP_SZ_IN)   /* 约 4 ms；水位保持在一半 */
#define CFG_TUD_AUDIO_EP_IN_FLOW_CONTROL            1

#endif
