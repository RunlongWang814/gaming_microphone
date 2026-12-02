/* controls.h —— 侧面操作件：指向开关 SW5（PB12/PB13）、增益旋钮 RV1（PA6 ADC1_INP3）、降噪键（PC13）和降噪灯（PB8）。
 * 设计参考 §17、§18、§21。 */
#ifndef CONTROLS_H
#define CONTROLS_H

#include <stdbool.h>
#include <stdint.h>

void controls_init(void);          /* ADC 校准，读一次开关和旋钮（上电先读，再开始送音频） */
void controls_tick(void);          /* 每 10 ms */

uint8_t controls_mode(void);       /* 1 心形、2 超心形、3 全指向 */
float controls_gain_db(void);
bool controls_mode_changed(void);  /* 上次调用以来指向开关拨过（给电平表做提示） */

#endif
