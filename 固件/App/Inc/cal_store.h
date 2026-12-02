/* cal_store.h —— 出厂校准值存 Flash：bank 2 最后两个扇区轮流写，各带 CRC，启动时取校验通过、序号大的那份
 * （设计参考 §3.5、§11.3）。平时运行不写 Flash，只有校准成功时写一次。 */
#ifndef CAL_STORE_H
#define CAL_STORE_H

#include <stdbool.h>

typedef struct {
  float gain_db;   /* B 比 A 高多少 dB */
  float dt_us;     /* B 比 A 晚多少 us */
  float m;         /* 校准时的直达声比例，只做记录 */
  bool valid;      /* false = 没校准过（或两份都坏了），处理时按 0、0 */
} cal_values_t;

void cal_store_load(cal_values_t *v);
bool cal_store_save(float gain_db, float dt_us, float m);   /* 擦除一个 128 KB 扇区约 1–2 s，期间主循环停住 */

#endif
