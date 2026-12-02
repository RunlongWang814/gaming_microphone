/* dsp_chain.c —— 固件信号链（设计参考 §3.3）。
 * 指向性部分（分数延时、差分、补偿 EQ、250 Hz 分频、96→48 kHz 半带）是 Simulink 生成的 endfire_dsp，
 * 这里只做它前后的事：原始数据转浮点、开麦 / 闭麦 / 换模式的静音和淡入淡出、80 Hz 高通、降噪、增益、限幅。 */
#include <math.h>
#include <string.h>
#include "main.h"
#include "dsp_chain.h"
#include "cal_mode.h"
#include "endfire_dsp.h"

typedef enum { ST_OFF, ST_STARTING, ST_RUNNING } mic_state_t;

typedef struct { float b0, b1, b2, a1, a2, z1, z2; } biquad_t;

static mic_state_t s_state = ST_OFF;
static uint32_t s_on_count;        /* MIC_ON 连续为高的块数（开麦消抖） */
static uint32_t s_start_ms;        /* 启动过程已经过去多少 ms */

static uint8_t s_mode = MODE_CARDIOID;
static uint8_t s_mode_req = MODE_CARDIOID;
static uint32_t s_hold_ms;         /* 换模式时静音保持 */

static float s_cal_gain_db, s_cal_dt_us;

static float s_fade, s_fade_target, s_fade_step;
static float s_gain_target = 1.0f, s_gain = 1.0f, s_gain_k;
static float s_host = 1.0f;
static bool s_nr;
static float s_nr_env, s_nr_gain = 1.0f, s_nr_att, s_nr_rel, s_nr_thr, s_nr_floor;
static float s_lim_env, s_lim_rel, s_lim_ceil;
static biquad_t s_hpf;
static float s_peak;

static float ms_coef(float ms)
{
  return 1.0f - expf(-1.0f / (ms * 1e-3f * (float)AUDIO_FS_OUT));
}

static void hpf_design(biquad_t *q, float f0, float fs)
{
  float w0 = 2.0f * 3.14159265f * f0 / fs;
  float c = cosf(w0), alpha = sinf(w0) / (2.0f * 0.70710678f);
  float a0 = 1.0f + alpha;
  q->b0 = (1.0f + c) / 2.0f / a0;
  q->b1 = -(1.0f + c) / a0;
  q->b2 = (1.0f + c) / 2.0f / a0;
  q->a1 = -2.0f * c / a0;
  q->a2 = (1.0f - alpha) / a0;
  q->z1 = q->z2 = 0.0f;
}

static inline float biquad(biquad_t *q, float x)
{
  float y = q->b0 * x + q->z1;          /* 转置直接 II 型 */
  q->z1 = q->b1 * x - q->a1 * y + q->z2;
  q->z2 = q->b2 * x - q->a2 * y;
  return y;
}

static void fade_to(float target, uint32_t ms)
{
  s_fade_target = target;
  s_fade_step = 1.0f / (float)(ms * (AUDIO_FS_OUT / 1000u));
}

static void reset_filters(void)
{
  endfire_dsp_initialize();             /* 指向性处理的所有滤波器状态清零 */
  s_hpf.z1 = s_hpf.z2 = 0.0f;
  s_nr_env = 0.0f;
  s_nr_gain = 1.0f;
  s_lim_env = 0.0f;
}

void chain_init(uint8_t mode, float gain_db, float cal_gain_db, float cal_dt_us)
{
  s_mode = s_mode_req = mode;
  s_cal_gain_db = cal_gain_db;
  s_cal_dt_us = cal_dt_us;
  s_gain_k = ms_coef(GAIN_SMOOTH_MS);
  chain_set_gain_db(gain_db);
  s_gain = s_gain_target;
  s_nr_att = ms_coef(NR_ATTACK_MS);
  s_nr_rel = ms_coef(NR_RELEASE_MS);
  s_nr_thr = powf(10.0f, NR_THRESHOLD_DBFS / 20.0f);
  s_nr_floor = powf(10.0f, NR_FLOOR_DB / 20.0f);
  s_lim_ceil = powf(10.0f, LIMIT_CEIL_DBFS / 20.0f);
  s_lim_rel = expf(-1.0f / (LIMIT_RELEASE_MS * 1e-3f * (float)AUDIO_FS_OUT));
  hpf_design(&s_hpf, OUT_HPF_HZ, (float)AUDIO_FS_OUT);
  s_fade = s_fade_target = 0.0f;
  s_state = ST_OFF;
  reset_filters();
}

void chain_request_mode(uint8_t mode) { s_mode_req = mode; }
uint8_t chain_mode(void) { return s_mode_req; }
void chain_set_gain_db(float db) { s_gain_target = powf(10.0f, db / 20.0f); }
void chain_set_nr(bool on) { s_nr = on; }
void chain_set_host(int16_t vol_256db, bool mute) { s_host = mute ? 0.0f : powf(10.0f, (float)vol_256db / 256.0f / 20.0f); }
void chain_set_cal(float gain_db, float dt_us) { s_cal_gain_db = gain_db; s_cal_dt_us = dt_us; }
bool chain_running(void) { return s_state == ST_RUNNING; }

float chain_take_peak(void)
{
  float p = s_peak;
  s_peak = 0.0f;
  return p;
}

/* 开麦检测：MIC_ON（PB9）一变低立刻静音——麦头断电后数据线是 0，PDM 全 0 是负满幅，
 * 送出去会“砰”一声（§20.4）；变高要连续 30 ms 才算，然后走启动过程。原始输入接近满幅也当成掉电处理。 */
static void update_mic_state(bool pin_on, bool overload)
{
  if (!pin_on) {
    s_state = ST_OFF;
    s_on_count = 0;
    s_fade = s_fade_target = 0.0f;
    return;
  }
  if (overload) {                       /* 运行中原始输入接近满幅：静音并重新走一遍启动（约 80 ms） */
    s_state = ST_STARTING;
    s_start_ms = 0;
    s_fade = s_fade_target = 0.0f;
    return;
  }
  if (s_state == ST_OFF) {
    if (++s_on_count >= 30u) { s_state = ST_STARTING; s_start_ms = 0; }
    return;
  }
  if (s_state == ST_STARTING) {
    s_start_ms++;
    if (s_start_ms == MIC_STARTUP_DISCARD_MS) {
      reset_filters();                   /* 丢掉前 50 ms 以后，滤波器从零开始 */
      s_mode = s_mode_req;
    } else if (s_start_ms >= MIC_STARTUP_DISCARD_MS + MIC_SETTLE_MS) {
      s_state = ST_RUNNING;
      s_fade = 0.0f;
      fade_to(1.0f, FADE_IN_MS);
    }
  }
}

/* 换指向模式：淡出 10 ms → 换 → 静音 5 ms（让滤波器跟上）→ 淡入 20 ms */
static void update_mode(void)
{
  if (s_state != ST_RUNNING) { s_mode = s_mode_req; return; }
  if (s_hold_ms) {
    if (--s_hold_ms == 0) fade_to(1.0f, FADE_IN_MS);
    return;
  }
  if (s_mode_req != s_mode) {
    if (s_fade_target != 0.0f) fade_to(0.0f, FADE_OUT_MS);
    else if (s_fade <= 0.0f) { s_mode = s_mode_req; s_hold_ms = MODE_SWITCH_HOLD_MS; }
  }
}

void chain_process(const int32_t *a, const int32_t *b, int32_t out[AUDIO_BLOCK_OUT])
{
  /* 原始数据 → 浮点（满量程 ±1）。DFSDM 数据寄存器高 24 位是有符号数据，低 8 位是通道号等 */
  const float k = 1.0f / DFSDM_FULL_SCALE;
  float pk = 0.0f;
  for (uint32_t i = 0; i < AUDIO_BLOCK_IN; i++) {
    float xa = (float)(a[i] >> 8) * k;
    float xb = (float)(b[i] >> 8) * k;
    endfire_dsp_U.A_96k[i] = xa;
    endfire_dsp_U.B_96k[i] = xb;
    float m = fmaxf(fabsf(xa), fabsf(xb));
    if (m > pk) pk = m;
  }

#if APP_DEBUG_RAW_OUTPUT
  /* 调板子：不做任何处理，直接把一路原始信号送 USB（加了增益，电平表照常） */
  {
    const float *raw = (APP_DEBUG_RAW_OUTPUT == 2) ? endfire_dsp_U.B_96k : endfire_dsp_U.A_96k;
    s_state = ST_RUNNING;
    for (uint32_t i = 0; i < AUDIO_BLOCK_OUT; i++) {
      float x = raw[2u * i] * s_gain_target;
      float ax = fabsf(x);
      if (ax > s_peak) s_peak = ax;
      if (x > 1.0f) x = 1.0f;
      if (x < -1.0f) x = -1.0f;
      out[i] = (int32_t)((uint32_t)(int32_t)lrintf(x * 8388607.0f) << 8);
    }
    return;
  }
#endif

  bool pin_on = HAL_GPIO_ReadPin(MIC_ON_GPIO_Port, MIC_ON_Pin) == GPIO_PIN_SET;
  update_mic_state(pin_on, s_state == ST_RUNNING && pk > INPUT_OVERLOAD);
  update_mode();

  /* 校准模式：原始两路交给校准算法，输出静音 */
  static bool was_cal;
  if (cal_mode_active()) {
    cal_mode_feed(endfire_dsp_U.A_96k, endfire_dsp_U.B_96k, s_state == ST_RUNNING);
    memset(out, 0, AUDIO_BLOCK_OUT * sizeof(int32_t));
    was_cal = true;
    return;
  }
  if (was_cal) {                        /* 校准结束：处理链停了十几秒，清零滤波器、稳定 30 ms 再淡入 */
    was_cal = false;
    if (s_state == ST_RUNNING) {
      s_state = ST_STARTING;
      s_start_ms = MIC_STARTUP_DISCARD_MS - 1u;
      s_fade = s_fade_target = 0.0f;
    }
  }

  if (s_state == ST_OFF || (s_state == ST_STARTING && s_start_ms < MIC_STARTUP_DISCARD_MS)) {
    memset(out, 0, AUDIO_BLOCK_OUT * sizeof(int32_t));
    return;
  }

  endfire_dsp_U.mode = s_mode;
  endfire_dsp_U.cal_gain_dB = s_cal_gain_db;
  endfire_dsp_U.cal_dt_us = s_cal_dt_us;
  endfire_dsp_step();

  if (s_state != ST_RUNNING) {          /* 启动过程后半段：处理在跑（让滤波器稳定），但还不出声 */
    memset(out, 0, AUDIO_BLOCK_OUT * sizeof(int32_t));
    return;
  }

  for (uint32_t i = 0; i < AUDIO_BLOCK_OUT; i++) {
    float x = biquad(&s_hpf, endfire_dsp_Y.Y_48k[i]);

    if (s_nr) {                         /* 下行扩展：门限以下 1:2，最多压 30 dB */
      float ax = fabsf(x);
      s_nr_env += (ax > s_nr_env ? s_nr_att : s_nr_rel) * (ax - s_nr_env);
      float g = 1.0f;
      if (s_nr_env < s_nr_thr) {
        g = powf(s_nr_env / s_nr_thr, NR_RATIO - 1.0f);
        if (g < s_nr_floor) g = s_nr_floor;
      }
      s_nr_gain += (g > s_nr_gain ? s_nr_att : s_nr_rel) * (g - s_nr_gain);
      x *= s_nr_gain;
    }

    s_gain += s_gain_k * (s_gain_target - s_gain);
    x *= s_gain;
    float ax = fabsf(x);
    if (ax > s_peak) s_peak = ax;       /* 电平表看增益之后、限幅之前，拧旋钮能看出会不会削波 */

    if (s_fade < s_fade_target) {
      s_fade += s_fade_step;
      if (s_fade > s_fade_target) s_fade = s_fade_target;
    } else if (s_fade > s_fade_target) {
      s_fade -= s_fade_step;
      if (s_fade < s_fade_target) s_fade = s_fade_target;
    }
    x *= s_host * s_fade;

    ax = fabsf(x);                      /* 限幅：瞬时起控，50 ms 释放 */
    s_lim_env = fmaxf(ax, s_lim_env * s_lim_rel);
    if (s_lim_env > s_lim_ceil) x *= s_lim_ceil / s_lim_env;

    if (x > 1.0f) x = 1.0f;
    if (x < -1.0f) x = -1.0f;
    int32_t s = (int32_t)lrintf(x * 8388607.0f);
    out[i] = (int32_t)((uint32_t)s << 8);   /* 24 位数据左对齐在 4 字节子槽里 */
  }
}
