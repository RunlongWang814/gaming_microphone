/* dsp_chain.h —— 每 1 ms 一块：原始 PDM 数据 → endfire_dsp（指向性）→ 80 Hz 高通 → 降噪 → 增益 → 限幅 → USB。
 * 也负责开麦 / 闭麦、切换指向模式时的静音和淡入淡出（§17.3、§20.4）。 */
#ifndef DSP_CHAIN_H
#define DSP_CHAIN_H

#include <stdbool.h>
#include <stdint.h>
#include "app_config.h"

void chain_init(uint8_t mode, float gain_db, float cal_gain_db, float cal_dt_us);

/* 处理一块：a、b 是 DFSDM 原始数据各 96 个；out 是 48 个 24 位样本（左对齐在 32 位里，给 USB）。 */
void chain_process(const int32_t *a, const int32_t *b, int32_t out[AUDIO_BLOCK_OUT]);

void chain_request_mode(uint8_t mode);     /* 1 心形、2 超心形、3 全指向；带淡出淡入 */
uint8_t chain_mode(void);
void chain_set_gain_db(float db);          /* 增益旋钮 */
void chain_set_nr(bool on);                /* 降噪键 */
void chain_set_host(int16_t vol_256db, bool mute);   /* 电脑端的音量滑块 / 静音 */
void chain_set_cal(float gain_db, float dt_us);      /* 校准值（B 比 A 高多少 dB、晚多少 us） */

bool chain_running(void);                  /* 麦头开着、启动过程已经结束 */
float chain_take_peak(void);               /* 上次调用以来的峰值（线性，增益之后、限幅之前），给电平表 */

#endif
