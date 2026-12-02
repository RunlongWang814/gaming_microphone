/*
 * Academic License - for use in teaching, academic research, and meeting
 * course requirements at degree granting institutions only.  Not for
 * government, commercial, or other organizational use.
 *
 * File: endfire_dsp_types.h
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

#ifndef endfire_dsp_types_h_
#define endfire_dsp_types_h_
#include "rtwtypes.h"
#ifndef struct_tag_m8ZIQHtEbnsBRXXR6nEZ3
#define struct_tag_m8ZIQHtEbnsBRXXR6nEZ3

struct tag_m8ZIQHtEbnsBRXXR6nEZ3
{
  int32_T S0_isInitialized;
  real32_T W0_states[57];
  real32_T W1_simContextBuf[114];
  real32_T W2_simRevCoeff[58];
  int32_T W3_halideSimTBBGrainSize;
  int32_T W4_StateBuffIdx;
  real32_T P0_InitialStates;
  real32_T P1_Coefficients[58];
};

#endif                                 /* struct_tag_m8ZIQHtEbnsBRXXR6nEZ3 */

#ifndef typedef_b_dsp_FIRFilter_2_endfire_dsp_T
#define typedef_b_dsp_FIRFilter_2_endfire_dsp_T

typedef struct tag_m8ZIQHtEbnsBRXXR6nEZ3 b_dsp_FIRFilter_2_endfire_dsp_T;

#endif                             /* typedef_b_dsp_FIRFilter_2_endfire_dsp_T */

#ifndef struct_tag_YWTBcnCzbnxZwhsOy6SZQH
#define struct_tag_YWTBcnCzbnxZwhsOy6SZQH

struct tag_YWTBcnCzbnxZwhsOy6SZQH
{
  int32_T isInitialized;
  boolean_T isSetupComplete;
  b_dsp_FIRFilter_2_endfire_dsp_T cSFunObject;
};

#endif                                 /* struct_tag_YWTBcnCzbnxZwhsOy6SZQH */

#ifndef typedef_b_dsp_FIRFilter_endfire_dsp_T
#define typedef_b_dsp_FIRFilter_endfire_dsp_T

typedef struct tag_YWTBcnCzbnxZwhsOy6SZQH b_dsp_FIRFilter_endfire_dsp_T;

#endif                               /* typedef_b_dsp_FIRFilter_endfire_dsp_T */

#ifndef struct_tag_96L9YIlJEgaukRV6FwHjPH
#define struct_tag_96L9YIlJEgaukRV6FwHjPH

struct tag_96L9YIlJEgaukRV6FwHjPH
{
  int32_T S0_isInitialized;
  int32_T W0_CIRC_BUF_IDX;
  real32_T W1_IC_BUFF[28];
  int32_T W2_PrevNumChan;
  boolean_T W3_NeedsToInit;
  real32_T P0_IC;
};

#endif                                 /* struct_tag_96L9YIlJEgaukRV6FwHjPH */

#ifndef typedef_b_dsp_Delay_3_endfire_dsp_T
#define typedef_b_dsp_Delay_3_endfire_dsp_T

typedef struct tag_96L9YIlJEgaukRV6FwHjPH b_dsp_Delay_3_endfire_dsp_T;

#endif                                 /* typedef_b_dsp_Delay_3_endfire_dsp_T */

#ifndef struct_tag_BlgwLpgj2bjudmbmVKWwDE
#define struct_tag_BlgwLpgj2bjudmbmVKWwDE

struct tag_BlgwLpgj2bjudmbmVKWwDE
{
  uint32_T f1[8];
};

#endif                                 /* struct_tag_BlgwLpgj2bjudmbmVKWwDE */

#ifndef typedef_cell_wrap_endfire_dsp_T
#define typedef_cell_wrap_endfire_dsp_T

typedef struct tag_BlgwLpgj2bjudmbmVKWwDE cell_wrap_endfire_dsp_T;

#endif                                 /* typedef_cell_wrap_endfire_dsp_T */

#ifndef struct_tag_yYBQiJOJZcmayTV2Ts4EjF
#define struct_tag_yYBQiJOJZcmayTV2Ts4EjF

struct tag_yYBQiJOJZcmayTV2Ts4EjF
{
  boolean_T matlabCodegenIsDeleted;
  int32_T isInitialized;
  boolean_T isSetupComplete;
  cell_wrap_endfire_dsp_T inputVarSize;
  b_dsp_FIRFilter_endfire_dsp_T *HFilter;
  b_dsp_Delay_3_endfire_dsp_T *HDelay;
  int32_T NumChannels;
  real32_T partialAcc;
  boolean_T isPartialAccEmpty;
  b_dsp_Delay_3_endfire_dsp_T coder_buffer_pobj0;
  b_dsp_FIRFilter_endfire_dsp_T coder_buffer_pobj1;
};

#endif                                 /* struct_tag_yYBQiJOJZcmayTV2Ts4EjF */

#ifndef typedef_dsp_simulink_FIRHalfbandDecim_T
#define typedef_dsp_simulink_FIRHalfbandDecim_T

typedef struct tag_yYBQiJOJZcmayTV2Ts4EjF dsp_simulink_FIRHalfbandDecim_T;

#endif                             /* typedef_dsp_simulink_FIRHalfbandDecim_T */

/* Forward declaration for rtModel */
typedef struct tag_RTM_endfire_dsp_T RT_MODEL_endfire_dsp_T;

#endif                                 /* endfire_dsp_types_h_ */

/*
 * File trailer for generated code.
 *
 * [EOF]
 */
