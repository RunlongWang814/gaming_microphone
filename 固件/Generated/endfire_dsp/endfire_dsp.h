/*
 * Academic License - for use in teaching, academic research, and meeting
 * course requirements at degree granting institutions only.  Not for
 * government, commercial, or other organizational use.
 *
 * File: endfire_dsp.h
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

#ifndef endfire_dsp_h_
#define endfire_dsp_h_
#ifndef endfire_dsp_COMMON_INCLUDES_
#define endfire_dsp_COMMON_INCLUDES_
#include "rtwtypes.h"
#include "rt_nonfinite.h"
#include "math.h"
#endif                                 /* endfire_dsp_COMMON_INCLUDES_ */

#include "endfire_dsp_types.h"
#include "rtGetInf.h"
#include "rtGetNaN.h"

/* Macros for accessing real-time model data structure */
#ifndef rtmGetErrorStatus
#define rtmGetErrorStatus(rtm)         ((rtm)->errorStatus)
#endif

#ifndef rtmSetErrorStatus
#define rtmSetErrorStatus(rtm, val)    ((rtm)->errorStatus = (val))
#endif

/* Block states (default storage) for system '<Root>' */
typedef struct {
  dsp_simulink_FIRHalfbandDecim_T obj; /* '<Root>/Halfband_96to48k' */
  real32_T LR4_LP_FILT_STATES[4];      /* '<Root>/LR4_LP' */
  real32_T LR4_HP_FILT_STATES[4];      /* '<Root>/LR4_HP' */
  real32_T hA;                         /* '<Root>/FracDelay_B' */
  real32_T hB[8];                      /* '<Root>/FracDelay_B' */
  real32_T z1;                         /* '<Root>/EQ_diff' */
  real32_T z2;                         /* '<Root>/EQ_diff' */
  real32_T z3;                         /* '<Root>/EQ_diff' */
  boolean_T isInitialized;             /* '<Root>/Halfband_96to48k' */
  boolean_T isInitialized_d;           /* '<Root>/Halfband_96to48k' */
  boolean_T isInitialized_l;           /* '<Root>/Halfband_96to48k' */
} DW_endfire_dsp_T;

/* External inputs (root inport signals with default storage) */
typedef struct {
  real32_T A_96k[96];                  /* '<Root>/A_96k' */
  real32_T B_96k[96];                  /* '<Root>/B_96k' */
  uint8_T mode;                        /* '<Root>/mode' */
  real32_T cal_gain_dB;                /* '<Root>/cal_gain_dB' */
  real32_T cal_dt_us;                  /* '<Root>/cal_dt_us' */
} ExtU_endfire_dsp_T;

/* External outputs (root outports fed by signals with default storage) */
typedef struct {
  real32_T Y_48k[48];                  /* '<Root>/Y_48k' */
} ExtY_endfire_dsp_T;

/* Real-time Model Data Structure */
struct tag_RTM_endfire_dsp_T {
  const char_T * volatile errorStatus;
};

/* Block states (default storage) */
extern DW_endfire_dsp_T endfire_dsp_DW;

/* External inputs (root inport signals with default storage) */
extern ExtU_endfire_dsp_T endfire_dsp_U;

/* External outputs (root outports fed by signals with default storage) */
extern ExtY_endfire_dsp_T endfire_dsp_Y;

/* Model entry point functions */
extern void endfire_dsp_initialize(void);
extern void endfire_dsp_step(void);
extern void endfire_dsp_terminate(void);

/* Real-time Model object */
extern RT_MODEL_endfire_dsp_T *const endfire_dsp_M;

/*-
 * The generated code includes comments that allow you to trace directly
 * back to the appropriate location in the model.  The basic format
 * is <system>/block_name, where system is the system number (uniquely
 * assigned by Simulink) and block_name is the name of the block.
 *
 * Use the MATLAB hilite_system command to trace the generated code back
 * to the model.  For example,
 *
 * hilite_system('<S3>')    - opens system 3
 * hilite_system('<S3>/Kp') - opens and selects block Kp which resides in S3
 *
 * Here is the system hierarchy for this model
 *
 * '<Root>' : 'endfire_dsp'
 * '<S1>'   : 'endfire_dsp/EQ_diff'
 * '<S2>'   : 'endfire_dsp/FracDelay_B'
 * '<S3>'   : 'endfire_dsp/Is_omni'
 */
#endif                                 /* endfire_dsp_h_ */

/*
 * File trailer for generated code.
 *
 * [EOF]
 */
