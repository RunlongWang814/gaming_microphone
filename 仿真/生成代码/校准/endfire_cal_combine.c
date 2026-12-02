/*
 * Academic License - for use in teaching, academic research, and meeting
 * course requirements at degree granting institutions only.  Not for
 * government, commercial, or other organizational use.
 * File: endfire_cal_combine.c
 *
 * MATLAB Coder version            : 26.1
 * C/C++ source code generated on  : 06-Nov-2026 21:08:12
 */

/* Include Files */
#include "endfire_cal_combine.h"
#include "endfire_cal_data.h"
#include "endfire_cal_initialize.h"
#include <math.h>

/* Function Definitions */
/*
 * ENDFIRE_CAL_COMBINE  把两次测量（正对声源、转 180°
 * 背对声源）合成最终的校准值。 gFront / tauFront：麦头正对声源时 endfire_cal
 * 的结果（dB、us） gBack  / tauBack ：麦头转 180°、背对声源时的结果 gain_dB：B
 * 比 A 高多少 dB → 存进 Flash，作为 endfire_dsp 的 cal_gain_dB dt_us  ：B 比 A
 * 晚多少 us（两颗麦本身的差别）→ 存进 Flash，作为 endfire_dsp 的 cal_dt_us m
 * ：直达声比例（理想 1；房间反射越多越小），只用来判断测量是否可信 status ：0
 * 成功；2 结果超出合理范围；5 两次测量对不上（没转身、混响太大或声源在侧面）
 *
 *    原理：正对时测到 τ₁ = m·T + Δt，背对时 τ₂ = −m·T + Δt。m
 * 是房间里各个方向来的声音按能量平均的 方向余弦，转身前后它只变号。所以 Δt =
 * (τ₁ + τ₂)/2 和房间、声源偏角都无关；增益也一样取平均，
 *    近场造成的“离声源远的那颗麦声音小一点”在两次里正好相反，也抵消了。
 *
 * Arguments    : float gFront
 *                float tauFront
 *                float gBack
 *                float tauBack
 *                float *gain_dB
 *                float *dt_us
 *                float *m
 *                unsigned char *status
 * Return Type  : void
 */
void endfire_cal_combine(float gFront, float tauFront, float gBack,
                         float tauBack, float *gain_dB, float *dt_us, float *m,
                         unsigned char *status)
{
  if (!isInitialized_endfire_cal) {
    endfire_cal_initialize();
  }
  *gain_dB = (float)(((double)gFront + gBack) / 2.0);
  *dt_us = (float)(((double)tauFront + tauBack) / 2.0);
  *m = (float)(((double)tauFront - tauBack) / 50.72886297376093);
  if ((fabsf(*gain_dB) > 3.0F) || (fabsf(*dt_us) > 15.0F)) {
    *status = 2U;
  } else if ((*m < 0.08) || (*m > 1.1)) {
    *status = 5U;
  } else {
    *status = 0U;
  }
}

/*
 * File trailer for endfire_cal_combine.c
 *
 * [EOF]
 */
