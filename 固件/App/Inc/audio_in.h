/* audio_in.h —— 两颗 PDM 硅麦经 DFSDM1 采集（设计参考 §3.2、§12）。
 *   通道 1：PB1 DATIN1 = A 路（前麦 MK1）→ 滤波器 FLT0
 *   通道 2：PC5 DATIN2 = B 路（后麦 MK2）→ 滤波器 FLT1（RSYNC，跟 FLT0 同步启动）
 *   PB0 CKOUT = 3.072 MHz（PLL3P 49.152 MHz ÷ 16），Sinc4、FOSR 32 → 96 kHz
 *   DMA 循环双缓冲：每 1 ms（96 个样本）半满 / 全满中断一次，缓冲区放在 D2 SRAM（DMA 访问不了 DTCM）。 */
#ifndef AUDIO_IN_H
#define AUDIO_IN_H

#include <stdbool.h>
#include <stdint.h>

/* 配置 DFSDM 通道、滤波器和 DMA（还没开始转换）。返回 false 表示 HAL 初始化失败。 */
bool audio_in_init(void);

/* 开始连续转换。 */
bool audio_in_start(void);

/* 有新的 1 ms 数据块时返回 true，并给出 A、B 两路各 96 个原始样本的指针（DFSDM 数据寄存器原样，
 * 高 24 位是数据）。要在下一个 1 ms 之前处理完，否则 DMA 会覆盖。 */
bool audio_in_fetch(const int32_t **a, const int32_t **b);

/* 主循环来不及处理、被覆盖掉的数据块个数（调试用）。 */
uint32_t audio_in_overruns(void);

#endif
