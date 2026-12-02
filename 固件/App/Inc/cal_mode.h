/* cal_mode.h —— 出厂校准“两次法”的操作流程（设计参考 §24.2）。
 *   长按降噪键 5 s 进入 → 电平表全亮一下 → 第一次测量 10 s（电平表从左到右当进度条）
 *   → 电平表整条闪：把麦头转 180°，短按降噪键 → 第二次测量 10 s → 合成、写 Flash
 *   → 成功：绿色段（1–6）闪 3 下；失败：红色段（12）亮，前面亮几段表示原因代码，持续 3 s。
 * 算法本身是 MATLAB 生成的 endfire_cal / endfire_cal_combine（和仿真里是同一份代码）。 */
#ifndef CAL_MODE_H
#define CAL_MODE_H

#include <stdbool.h>
#include <stdint.h>

/* 失败代码：1–5 和 §24.2 的表一样（声音太小 / 超范围 / 前后两半不一致 / 相位不成直线 / 两次对不上），
 * 另外 6 = 测量时麦头没开，7 = 等转身超时，8 = 写 Flash 失败。 */

void cal_mode_init(void);
bool cal_mode_active(void);
void cal_mode_start(void);              /* 长按降噪键 */
void cal_mode_button(void);             /* 校准中短按降噪键 */
void cal_mode_feed(const float *a, const float *b, bool mic_running);   /* 每 1 ms 一块原始数据，各 96 个 */
void cal_mode_tick(void);               /* 每 10 ms：超时、写 Flash、显示 */
uint16_t cal_mode_meter(void);          /* 校准中电平表该亮哪几段（bit0 = 第 1 段） */

#endif
