/* controls.c —— 指向开关、增益旋钮、降噪键。都在主循环里每 10 ms 轮询一次。 */
#include <math.h>
#include "main.h"
#include "app_config.h"
#include "controls.h"
#include "dsp_chain.h"
#include "cal_mode.h"

extern ADC_HandleTypeDef hadc1;    /* CubeMX 在 main.c 里定义 */

static uint8_t s_mode = MODE_CARDIOID, s_mode_raw, s_mode_cnt;
static bool s_mode_changed;
static float s_pot = -1.0f;        /* 旋钮位置 0–1（带回差） */
static float s_gain_db;
static bool s_btn, s_btn_raw;
static uint8_t s_btn_cnt;
static uint32_t s_btn_ms;
static bool s_btn_long;
static bool s_nr;

/* SW5 单刀三掷，公共端接地，两端接 PB12 / PB13（内部上拉），中间档两个都是高（§17.2） */
static uint8_t read_mode_pins(void)
{
  bool a = HAL_GPIO_ReadPin(MODE_A_GPIO_Port, MODE_A_Pin) == GPIO_PIN_SET;
  bool b = HAL_GPIO_ReadPin(MODE_B_GPIO_Port, MODE_B_Pin) == GPIO_PIN_SET;
  if (!a && b) return MODE_OMNI;           /* 1 脚那头。哪头是哪头要拿实物确认，反了就对调这两行 */
  if (a && !b) return MODE_SUPERCARDIOID;  /* 4 脚那头 */
  return MODE_CARDIOID;                    /* 中间档；两个都低（不该出现）也按心形 */
}

static uint32_t adc_full_scale(void)
{
  switch (hadc1.Init.Resolution) {
    case ADC_RESOLUTION_16B: return 65535u;
    case ADC_RESOLUTION_14B: return 16383u;
    case ADC_RESOLUTION_12B: return 4095u;
    case ADC_RESOLUTION_10B: return 1023u;
    default: return 255u;
  }
}

/* 读 16 次取平均，返回 0–1 */
static float read_pot(void)
{
  uint32_t sum = 0, n = 0;
  for (int i = 0; i < 16; i++) {
    if (HAL_ADC_Start(&hadc1) != HAL_OK) break;
    if (HAL_ADC_PollForConversion(&hadc1, 2) == HAL_OK) {
      sum += HAL_ADC_GetValue(&hadc1);
      n++;
    }
  }
  HAL_ADC_Stop(&hadc1);
  return n ? (float)sum / (float)n / (float)adc_full_scale() : 0.5f;
}

static void update_pot(bool force)
{
  float x = read_pot();
  if (force || fabsf(x - s_pot) > POT_HYSTERESIS) {
    s_pot = x;
    /* RV1 1 脚接 3.3 V、3 脚接地：顺时针电压变低 → 增益变大（§18.2） */
    s_gain_db = GAIN_MIN_DB + (GAIN_MAX_DB - GAIN_MIN_DB) * (1.0f - s_pot);
    chain_set_gain_db(s_gain_db);
  }
}

void controls_init(void)
{
  /* 电位器内阻几 kΩ，CubeMX 默认的 1.5 周期采样太短，改长 */
  ADC_ChannelConfTypeDef c = {0};
  c.Channel = ADC_CHANNEL_3;
  c.Rank = ADC_REGULAR_RANK_1;
  c.SamplingTime = ADC_SAMPLETIME_64CYCLES_5;
  c.SingleDiff = ADC_SINGLE_ENDED;
  c.OffsetNumber = ADC_OFFSET_NONE;
  c.Offset = 0;
  c.OffsetSignedSaturation = DISABLE;
  HAL_ADC_ConfigChannel(&hadc1, &c);
  HAL_ADCEx_Calibration_Start(&hadc1, ADC_CALIB_OFFSET, ADC_SINGLE_ENDED);

  s_mode = s_mode_raw = read_mode_pins();
  update_pot(true);
  HAL_GPIO_WritePin(NR_LED_GPIO_Port, NR_LED_Pin, GPIO_PIN_RESET);
}

uint8_t controls_mode(void) { return s_mode; }
float controls_gain_db(void) { return s_gain_db; }

bool controls_mode_changed(void)
{
  bool c = s_mode_changed;
  s_mode_changed = false;
  return c;
}

static void on_short_press(void)
{
  if (cal_mode_active()) {
    cal_mode_button();
    return;
  }
  s_nr = !s_nr;
  chain_set_nr(s_nr);
  HAL_GPIO_WritePin(NR_LED_GPIO_Port, NR_LED_Pin, s_nr ? GPIO_PIN_SET : GPIO_PIN_RESET);   /* 高 = 灯亮 */
}

void controls_tick(void)
{
  /* 指向开关：连续 3 次相同才算切换（30 ms 消抖） */
  uint8_t m = read_mode_pins();
  if (m != s_mode_raw) {
    s_mode_raw = m;
    s_mode_cnt = 0;
  } else if (m != s_mode && ++s_mode_cnt >= DEBOUNCE_TICKS) {
    s_mode = m;
    s_mode_changed = true;
    chain_request_mode(m);
  }

  update_pot(false);

  /* 降噪键：低电平 = 按下。短按切换降噪（校准中是“下一步”），长按 5 s 进校准 */
  bool raw = HAL_GPIO_ReadPin(NR_BTN_GPIO_Port, NR_BTN_Pin) == GPIO_PIN_RESET;
  if (raw != s_btn_raw) {
    s_btn_raw = raw;
    s_btn_cnt = 0;
  } else if (raw != s_btn && ++s_btn_cnt >= DEBOUNCE_TICKS) {
    s_btn = raw;
    if (s_btn) {
      s_btn_ms = 0;
      s_btn_long = false;
    } else if (!s_btn_long) {
      on_short_press();
    }
  }
  if (s_btn && !s_btn_long) {
    s_btn_ms += CTRL_PERIOD_MS;
    if (s_btn_ms >= NR_LONG_PRESS_MS) {
      s_btn_long = true;
      if (chain_running()) cal_mode_start();   /* 麦头没开就不进校准 */
    }
  }
}
