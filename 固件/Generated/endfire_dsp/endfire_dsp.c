/*
 * Academic License - for use in teaching, academic research, and meeting
 * course requirements at degree granting institutions only.  Not for
 * government, commercial, or other organizational use.
 *
 * File: endfire_dsp.c
 *
 * Code generated for Simulink model 'endfire_dsp'.
 *
 * Model version                  : 1.1
 * Simulink Coder version         : 26.1 (R2026a) 20-Nov-2025
 * C/C++ source code generated on : Fri Nov  6 21:07:54 2026
 *
 * Target selection: ert.tlc
 * Embedded hardware selection: ARM Compatible->ARM Cortex-M
 * Code generation objectives: Unspecified
 * Validation result: Not run
 */

#include "endfire_dsp.h"
#include "endfire_dsp_types.h"
#include "rtwtypes.h"
#include "endfire_dsp_private.h"
#include <math.h>
#include <string.h>
#include "rt_nonfinite.h"

/* Block states (default storage) */
DW_endfire_dsp_T endfire_dsp_DW;

/* External inputs (root inport signals with default storage) */
ExtU_endfire_dsp_T endfire_dsp_U;

/* External outputs (root outports fed by signals with default storage) */
ExtY_endfire_dsp_T endfire_dsp_Y;

/* Real-time model */
static RT_MODEL_endfire_dsp_T endfire_dsp_M_;
RT_MODEL_endfire_dsp_T *const endfire_dsp_M = &endfire_dsp_M_;

/* Forward declaration for local functions */
static void e_FIRHalfbandDecimator_stepImpl(dsp_simulink_FIRHalfbandDecim_T *obj,
  const real32_T Input[96], real32_T LPOutputFinal[48]);
real_T rt_powd_snf(real_T u0, real_T u1)
{
  real_T y;
  if (rtIsNaN(u0) || rtIsNaN(u1)) {
    y = (rtNaN);
  } else {
    real_T tmp;
    real_T tmp_0;
    tmp = fabs(u0);
    tmp_0 = fabs(u1);
    if (rtIsInf(u1)) {
      if (tmp == 1.0) {
        y = 1.0;
      } else if (tmp > 1.0) {
        if (u1 > 0.0) {
          y = (rtInf);
        } else {
          y = 0.0;
        }
      } else if (u1 > 0.0) {
        y = 0.0;
      } else {
        y = (rtInf);
      }
    } else if (tmp_0 == 0.0) {
      y = 1.0;
    } else if (tmp_0 == 1.0) {
      if (u1 > 0.0) {
        y = u0;
      } else {
        y = 1.0 / u0;
      }
    } else if (u1 == 2.0) {
      y = u0 * u0;
    } else if ((u1 == 0.5) && (u0 >= 0.0)) {
      y = sqrt(u0);
    } else if ((u0 < 0.0) && (u1 > floor(u1))) {
      y = (rtNaN);
    } else {
      y = pow(u0, u1);
    }
  }

  return y;
}

static void e_FIRHalfbandDecimator_stepImpl(dsp_simulink_FIRHalfbandDecim_T *obj,
  const real32_T Input[96], real32_T LPOutputFinal[48])
{
  b_dsp_Delay_3_endfire_dsp_T *obj_0;
  b_dsp_FIRFilter_endfire_dsp_T *obj_1;
  int32_T i;
  int32_T n;
  int32_T startIdx;
  real32_T DelayOut[48];
  real32_T DelayOutputTemp[48];
  obj_1 = obj->HFilter;

  /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
  if (obj_1->isInitialized != 1) {
    obj_1->isSetupComplete = false;
    obj_1->isInitialized = 1;
    obj_1->isSetupComplete = true;

    /* System object Initialization function: dsp.FIRFilter */
    obj_1->cSFunObject.W4_StateBuffIdx = 56;
    for (i = 0; i < 57; i++) {
      obj_1->cSFunObject.W0_states[i] = obj_1->cSFunObject.P0_InitialStates;
    }
  }

  /* System object Outputs function: dsp.FIRFilter */
  startIdx = obj_1->cSFunObject.W4_StateBuffIdx;
  for (i = 0; i < 48; i++) {
    real32_T LPOutputFinal_0;
    real32_T acc1;
    real32_T acc2;
    LPOutputFinal_0 = Input[i << 1];
    LPOutputFinal[i] = LPOutputFinal_0;

    /* load input sample */
    if (startIdx == -1) {
      startIdx = 56;
    }

    /* compute first tap */
    acc1 = obj_1->cSFunObject.P1_Coefficients[0] * LPOutputFinal_0;

    /* compute remaining taps */
    for (n = 1; n <= 56 - startIdx; n++) {
      acc2 = obj_1->cSFunObject.W0_states[startIdx + n] *
        obj_1->cSFunObject.P1_Coefficients[n];
      acc1 += acc2;
    }

    for (n = 0; n <= startIdx; n++) {
      acc2 = obj_1->cSFunObject.P1_Coefficients[(n - startIdx) + 57] *
        obj_1->cSFunObject.W0_states[n];
      acc1 += acc2;
    }

    /* store output sample */
    LPOutputFinal[i] = acc1;

    /* update state */
    obj_1->cSFunObject.W0_states[startIdx] = LPOutputFinal_0;
    startIdx--;
  }

  obj_1->cSFunObject.W4_StateBuffIdx = startIdx;
  obj_0 = obj->HDelay;
  if (obj_0->S0_isInitialized != 1) {
    obj_0->S0_isInitialized = 1;

    /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
    /* System object Initialization function: dsp.Delay */
    obj_0->W0_CIRC_BUF_IDX = 0;
    for (i = 0; i < 28; i++) {
      /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
      obj_0->W1_IC_BUFF[i] = obj_0->P0_IC;
    }
  }

  /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
  /* System object Outputs function: dsp.Delay */
  n = obj_0->W0_CIRC_BUF_IDX;

  /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
  for (i = 0; i < 28 - n; i++) {
    DelayOut[i] = obj_0->W1_IC_BUFF[n + i];
  }

  for (i = 0; i < n; i++) {
    /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
    DelayOut[(i - n) + 28] = obj_0->W1_IC_BUFF[i];
  }

  for (i = 0; i < 20; i++) {
    /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
    DelayOut[i + 28] = Input[(i << 1) + 1];
  }

  /* System object Update function: dsp.Delay */
  for (i = 0; i < 28; i++) {
    /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
    obj_0->W1_IC_BUFF[i] = Input[((i + 20) << 1) + 1];
  }

  /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
  obj_0->W0_CIRC_BUF_IDX = 0;
  for (i = 0; i < 48; i++) {
    /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
    DelayOut[i] /= 2.0F;
  }

  DelayOutputTemp[0] = obj->partialAcc;
  memcpy(&DelayOutputTemp[1], &DelayOut[0], 47U * sizeof(real32_T));
  for (i = 0; i < 48; i++) {
    LPOutputFinal[i] += DelayOutputTemp[i];
  }

  if (!obj->isPartialAccEmpty) {
    obj->partialAcc = DelayOut[47];
  }
}

/* Model step function */
void endfire_dsp_step(void)
{
  real_T Dp;
  real_T d;
  real_T p;
  int32_T D_tmp;
  int32_T i;
  int32_T rtb_Bd_tmp;
  int32_T y;
  real32_T x[104];
  real32_T Bc[96];
  real32_T rtb_Ad[96];
  real32_T rtb_Bc1[96];
  real32_T rtb_Bd[96];
  real32_T s[6];
  real32_T hs[4];
  real32_T LR4_HP_FILT_STATES;
  real32_T LR4_HP_FILT_STATES_0;
  real32_T LR4_HP_FILT_STATES_1;
  real32_T LR4_HP_FILT_STATES_2;
  real32_T LR4_LP_FILT_STATES;
  real32_T LR4_LP_FILT_STATES_0;
  real32_T LR4_LP_FILT_STATES_1;
  real32_T LR4_LP_FILT_STATES_2;
  real32_T hs_0;
  real32_T hs_1;
  real32_T s_0;
  real32_T v;
  real32_T w;
  static const real_T b[3] = { 2.5364431486880466E-5, 1.4635276967930027E-5, 0.0
  };

  static const real_T b_0[18] = { 1.7590771647254384, 1.6834516734237515, 1.0,
    -2.428706188088642, -1.9389674154445338, 0.0, 0.939120921571341,
    0.6614698308055704, 0.0, 1.0, 1.0, 1.0, -1.150023536071465,
    -0.870538174016538, 0.0, 0.41951543427960164, 0.27649226280132544, 0.0 };

  static const real_T c[6] = { 0.1026028657384962, 0.13012411634558807, 1.0,
    0.1026028657384962, 0.13012411634558807, 0.0 };

  static const real_T d_0[6] = { 1.0, 1.0, 1.0, -0.9986918592371316,
    -0.9986918592371316, 0.0 };

  /* MATLAB Function: '<Root>/FracDelay_B' incorporates:
   *  Inport: '<Root>/A_96k'
   *  Inport: '<Root>/B_96k'
   *  Inport: '<Root>/cal_dt_us'
   *  Inport: '<Root>/cal_gain_dB'
   *  Inport: '<Root>/mode'
   *  MATLAB Function: '<Root>/EQ_diff'
   */
  Dp = rt_powd_snf(10.0, -(real_T)endfire_dsp_U.cal_gain_dB / 20.0);
  for (i = 0; i < 96; i++) {
    Bc[i] = endfire_dsp_U.B_96k[i] * (real32_T)Dp;
  }

  D_tmp = (int32_T)fmin(fmax(endfire_dsp_U.mode, 1.0), 3.0);
  Dp = fmin(fmax((b[D_tmp - 1] - endfire_dsp_U.cal_dt_us * 1.0E-6) * 96000.0 +
                 1.0, 1.0), 5.0);
  y = (int32_T)floor(Dp);
  Dp -= (real_T)y - 1.0;
  for (i = 0; i < 4; i++) {
    p = 1.0;
    if (i != 0) {
      p = Dp / (real_T)i;
    }

    if (i != 1) {
      p = (Dp - 1.0) * p / ((real_T)i - 1.0);
    }

    if (i != 2) {
      p = (Dp - 2.0) * p / ((real_T)i - 2.0);
    }

    if (i != 3) {
      p = (Dp - 3.0) * p / ((real_T)i - 3.0);
    }

    hs[i] = (real32_T)p;
  }

  for (i = 0; i < 8; i++) {
    x[i] = endfire_dsp_DW.hB[i];
  }

  for (i = 0; i < 96; i++) {
    x[i + 8] = Bc[i];
    rtb_Bd[i] = 0.0F;
  }

  w = hs[0];
  v = hs[1];
  hs_0 = hs[2];
  hs_1 = hs[3];
  for (i = 0; i < 96; i++) {
    rtb_Bd_tmp = i - y;
    rtb_Bd[i] = (((x[rtb_Bd_tmp + 9] * w + rtb_Bd[i]) + x[rtb_Bd_tmp + 8] * v) +
                 x[rtb_Bd_tmp + 7] * hs_0) + x[rtb_Bd_tmp + 6] * hs_1;
  }

  rtb_Ad[0] = endfire_dsp_DW.hA;
  rtb_Bc1[0] = endfire_dsp_DW.hB[7];
  memcpy(&rtb_Ad[1], &endfire_dsp_U.A_96k[0], 95U * sizeof(real32_T));
  memcpy(&rtb_Bc1[1], &Bc[0], 95U * sizeof(real32_T));
  endfire_dsp_DW.hA = endfire_dsp_U.A_96k[95];
  for (i = 0; i < 8; i++) {
    endfire_dsp_DW.hB[i] = x[i + 96];
  }

  /* End of MATLAB Function: '<Root>/FracDelay_B' */

  /* S-Function (sdspbiquad): '<Root>/LR4_LP' */
  LR4_LP_FILT_STATES = endfire_dsp_DW.LR4_LP_FILT_STATES[0];
  LR4_LP_FILT_STATES_0 = endfire_dsp_DW.LR4_LP_FILT_STATES[1];
  LR4_LP_FILT_STATES_1 = endfire_dsp_DW.LR4_LP_FILT_STATES[2];
  LR4_LP_FILT_STATES_2 = endfire_dsp_DW.LR4_LP_FILT_STATES[3];
  for (i = 0; i < 96; i++) {
    /* Sum: '<Root>/Sum_AB' */
    w = rtb_Ad[i];

    /* Gain: '<Root>/Half' incorporates:
     *  Sum: '<Root>/Sum_AB'
     */
    hs_1 = (w + rtb_Bc1[i]) * 0.5F;
    rtb_Bc1[i] = hs_1;

    /* S-Function (sdspbiquad): '<Root>/LR4_LP' incorporates:
     *  Gain: '<Root>/Half'
     */
    v = 6.616554E-5F * hs_1;
    hs_0 = v + LR4_LP_FILT_STATES;
    LR4_LP_FILT_STATES = (0.00013233109F * hs_1 + LR4_LP_FILT_STATES_0) -
      -1.976861F * hs_0;
    LR4_LP_FILT_STATES_0 = v - 0.97712564F * hs_0;
    v = 6.616554E-5F * hs_0;
    hs_1 = v + LR4_LP_FILT_STATES_1;
    LR4_LP_FILT_STATES_1 = (0.00013233109F * hs_0 + LR4_LP_FILT_STATES_2) -
      -1.976861F * hs_1;
    LR4_LP_FILT_STATES_2 = v - 0.97712564F * hs_1;
    Bc[i] = hs_1;

    /* Sum: '<Root>/Diff' */
    rtb_Ad[i] = w - rtb_Bd[i];
  }

  /* S-Function (sdspbiquad): '<Root>/LR4_LP' */
  endfire_dsp_DW.LR4_LP_FILT_STATES[3] = LR4_LP_FILT_STATES_2;
  endfire_dsp_DW.LR4_LP_FILT_STATES[2] = LR4_LP_FILT_STATES_1;
  endfire_dsp_DW.LR4_LP_FILT_STATES[1] = LR4_LP_FILT_STATES_0;
  endfire_dsp_DW.LR4_LP_FILT_STATES[0] = LR4_LP_FILT_STATES;

  /* MATLAB Function: '<Root>/EQ_diff' */
  for (y = 0; y < 6; y++) {
    s[y] = (real32_T)b_0[(3 * y + D_tmp) - 1];
  }

  Dp = c[D_tmp - 1];
  p = c[D_tmp + 2];
  d = d_0[D_tmp + 2];
  LR4_LP_FILT_STATES = s[0];
  LR4_LP_FILT_STATES_0 = s[1];
  LR4_LP_FILT_STATES_1 = s[4];
  LR4_LP_FILT_STATES_2 = s[2];
  s_0 = s[5];

  /* S-Function (sdspbiquad): '<Root>/LR4_HP' */
  LR4_HP_FILT_STATES = endfire_dsp_DW.LR4_HP_FILT_STATES[0];
  LR4_HP_FILT_STATES_0 = endfire_dsp_DW.LR4_HP_FILT_STATES[1];
  LR4_HP_FILT_STATES_1 = endfire_dsp_DW.LR4_HP_FILT_STATES[2];
  LR4_HP_FILT_STATES_2 = endfire_dsp_DW.LR4_HP_FILT_STATES[3];
  for (i = 0; i < 96; i++) {
    /* MATLAB Function: '<Root>/EQ_diff' incorporates:
     *  Sum: '<Root>/Diff'
     */
    w = rtb_Ad[i];
    v = (real32_T)Dp * w + endfire_dsp_DW.z1;
    endfire_dsp_DW.z1 = (real32_T)p * w - (real32_T)d * v;
    w = LR4_LP_FILT_STATES * v + endfire_dsp_DW.z2;
    endfire_dsp_DW.z2 = (LR4_LP_FILT_STATES_0 * v - LR4_LP_FILT_STATES_1 * w) +
      endfire_dsp_DW.z3;
    endfire_dsp_DW.z3 = LR4_LP_FILT_STATES_2 * v - s_0 * w;

    /* S-Function (sdspbiquad): '<Root>/LR4_HP' incorporates:
     *  MATLAB Function: '<Root>/EQ_diff'
     */
    v = 0.98849666F * w;
    hs_0 = v + LR4_HP_FILT_STATES;
    LR4_HP_FILT_STATES = (-1.9769933F * w + LR4_HP_FILT_STATES_0) - -1.976861F *
      hs_0;
    LR4_HP_FILT_STATES_0 = v - 0.97712564F * hs_0;
    v = 0.98849666F * hs_0;
    hs_1 = v + LR4_HP_FILT_STATES_1;
    LR4_HP_FILT_STATES_1 = (-1.9769933F * hs_0 + LR4_HP_FILT_STATES_2) -
      -1.976861F * hs_1;
    LR4_HP_FILT_STATES_2 = v - 0.97712564F * hs_1;
    rtb_Bd[i] = hs_1;
  }

  /* S-Function (sdspbiquad): '<Root>/LR4_HP' */
  endfire_dsp_DW.LR4_HP_FILT_STATES[3] = LR4_HP_FILT_STATES_2;
  endfire_dsp_DW.LR4_HP_FILT_STATES[2] = LR4_HP_FILT_STATES_1;
  endfire_dsp_DW.LR4_HP_FILT_STATES[1] = LR4_HP_FILT_STATES_0;
  endfire_dsp_DW.LR4_HP_FILT_STATES[0] = LR4_HP_FILT_STATES;

  /* Switch: '<Root>/Omni_bypass' incorporates:
   *  Constant: '<S3>/Constant'
   *  Inport: '<Root>/mode'
   *  RelationalOperator: '<S3>/Compare'
   */
  if (endfire_dsp_U.mode != 3) {
    /* Switch: '<Root>/Omni_bypass' incorporates:
     *  S-Function (sdspbiquad): '<Root>/LR4_HP'
     *  S-Function (sdspbiquad): '<Root>/LR4_LP'
     *  Sum: '<Root>/Sum_LP_HP'
     */
    for (i = 0; i < 96; i++) {
      rtb_Bc1[i] = Bc[i] + rtb_Bd[i];
    }
  }

  /* End of Switch: '<Root>/Omni_bypass' */

  /* MATLABSystem: '<Root>/Halfband_96to48k' incorporates:
   *  Outport: '<Root>/Y_48k'
   *  Switch: '<Root>/Omni_bypass'
   */
  e_FIRHalfbandDecimator_stepImpl(&endfire_dsp_DW.obj, rtb_Bc1,
    endfire_dsp_Y.Y_48k);
}

/* Model initialize function */
void endfire_dsp_initialize(void)
{
  {
    b_dsp_Delay_3_endfire_dsp_T *obj;
    int32_T i;
    boolean_T flag;
    static const real32_T tmp[58] = { 7.372479E-5F, -9.345455E-5F,
      0.00015074461F, -0.00022940192F, 0.00033444195F, -0.000471537F,
      0.00064708997F, -0.00086820463F, 0.0011428503F, -0.0014798568F,
      0.0018891315F, -0.0023818319F, 0.002970685F, -0.0036704384F, 0.0044986205F,
      -0.005476634F, 0.006631385F, -0.007997839F, 0.009623137F, -0.011573405F,
      0.0139453F, -0.016886892F, 0.020637805F, -0.025613364F, 0.03260061F,
      -0.043290496F, 0.06208673F, -0.10515154F, 0.31799152F, 0.31799152F,
      -0.10515154F, 0.06208673F, -0.043290496F, 0.03260061F, -0.025613364F,
      0.020637805F, -0.016886892F, 0.0139453F, -0.011573405F, 0.009623137F,
      -0.007997839F, 0.006631385F, -0.005476634F, 0.0044986205F, -0.0036704384F,
      0.002970685F, -0.0023818319F, 0.0018891315F, -0.0014798568F, 0.0011428503F,
      -0.00086820463F, 0.00064708997F, -0.000471537F, 0.00033444195F,
      -0.00022940192F, 0.00015074461F, -9.345455E-5F, 7.372479E-5F };

    /* Start for MATLABSystem: '<Root>/Halfband_96to48k' */
    endfire_dsp_DW.obj.matlabCodegenIsDeleted = false;
    endfire_dsp_DW.obj.isInitialized = 1;
    endfire_dsp_DW.obj.NumChannels = 1;
    endfire_dsp_DW.obj.partialAcc = 0.0F;
    endfire_dsp_DW.obj.coder_buffer_pobj1.isInitialized = 0;

    /* System object Constructor function: dsp.FIRFilter */
    endfire_dsp_DW.obj.coder_buffer_pobj1.cSFunObject.P0_InitialStates = 0.0F;
    memset(&endfire_dsp_DW.obj.coder_buffer_pobj1.cSFunObject.P1_Coefficients[0],
           0, 58U * sizeof(real32_T));
    endfire_dsp_DW.obj.HFilter = &endfire_dsp_DW.obj.coder_buffer_pobj1;
    flag = (endfire_dsp_DW.obj.isInitialized == 1);
    if (flag) {
      endfire_dsp_DW.obj.HFilter->isSetupComplete = false;
      endfire_dsp_DW.obj.HFilter->isInitialized = 1;
      endfire_dsp_DW.obj.HFilter->isSetupComplete = true;
      memcpy(&endfire_dsp_DW.obj.HFilter->cSFunObject.P1_Coefficients[0], &tmp[0],
             58U * sizeof(real32_T));
    }

    /* System object Constructor function: dsp.Delay */
    endfire_dsp_DW.obj.coder_buffer_pobj0.S0_isInitialized = 0;
    endfire_dsp_DW.obj.coder_buffer_pobj0.P0_IC = 0.0F;
    endfire_dsp_DW.obj.HDelay = &endfire_dsp_DW.obj.coder_buffer_pobj0;
    endfire_dsp_DW.obj.isSetupComplete = true;

    /* InitializeConditions for MATLABSystem: '<Root>/Halfband_96to48k' */
    if (endfire_dsp_DW.obj.HFilter->isInitialized == 1) {
      /* System object Initialization function: dsp.FIRFilter */
      endfire_dsp_DW.obj.HFilter->cSFunObject.W4_StateBuffIdx = 56;
      for (i = 0; i < 57; i++) {
        endfire_dsp_DW.obj.HFilter->cSFunObject.W0_states[i] =
          endfire_dsp_DW.obj.HFilter->cSFunObject.P0_InitialStates;
      }
    }

    obj = endfire_dsp_DW.obj.HDelay;
    if (endfire_dsp_DW.obj.HDelay->S0_isInitialized == 1) {
      /* System object Initialization function: dsp.Delay */
      endfire_dsp_DW.obj.HDelay->W0_CIRC_BUF_IDX = 0;
      for (i = 0; i < 28; i++) {
        obj->W1_IC_BUFF[i] = obj->P0_IC;
      }
    }

    endfire_dsp_DW.obj.partialAcc = 0.0F;
    endfire_dsp_DW.obj.isPartialAccEmpty = false;

    /* End of InitializeConditions for MATLABSystem: '<Root>/Halfband_96to48k' */
  }
}

/* Model terminate function */
void endfire_dsp_terminate(void)
{
  /* Terminate for MATLABSystem: '<Root>/Halfband_96to48k' */
  if (!endfire_dsp_DW.obj.matlabCodegenIsDeleted) {
    endfire_dsp_DW.obj.matlabCodegenIsDeleted = true;
    if ((endfire_dsp_DW.obj.isInitialized == 1) &&
        endfire_dsp_DW.obj.isSetupComplete) {
      if (endfire_dsp_DW.obj.HFilter->isInitialized == 1) {
        endfire_dsp_DW.obj.HFilter->isInitialized = 2;
      }

      /* System object Destructor function: dsp.Delay */
      if (endfire_dsp_DW.obj.HDelay->S0_isInitialized == 1) {
        endfire_dsp_DW.obj.HDelay->S0_isInitialized = 2;
      }

      endfire_dsp_DW.obj.NumChannels = -1;
    }
  }

  /* System object Destructor function: dsp.Delay */
  if (endfire_dsp_DW.obj.coder_buffer_pobj0.S0_isInitialized == 1) {
    endfire_dsp_DW.obj.coder_buffer_pobj0.S0_isInitialized = 2;
  }

  /* End of Terminate for MATLABSystem: '<Root>/Halfband_96to48k' */
}

/*
 * File trailer for generated code.
 *
 * [EOF]
 */
