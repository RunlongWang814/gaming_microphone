/* level_meter.h —— 灯板 12 段电平表（设计参考 §16.4、§29）。
 * LVL1–LVL12 = PE0–PE11，开漏输出，低电平点亮；1–6 绿、7–9 黄、10–11 橙、12 红。 */
#ifndef LEVEL_METER_H
#define LEVEL_METER_H

#include <stdbool.h>
#include <stdint.h>

void meter_init(void);

/* 每 20 ms 调一次：peak 是这 20 ms 的峰值（线性满量程 1），active = false 时显示复位、全灭。
 * 返回该亮哪几段（bit0 = 第 1 段），快上慢下，最高段保持 1 s。 */
uint16_t meter_level_mask(float peak, bool active);

/* 直接写 12 段（1 = 亮）。一次写 GPIOE->BSRR，整条同时刷新，不会闪。 */
void meter_write(uint16_t mask);

#endif
