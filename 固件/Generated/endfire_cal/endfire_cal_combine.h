/*
 * Academic License - for use in teaching, academic research, and meeting
 * course requirements at degree granting institutions only.  Not for
 * government, commercial, or other organizational use.
 * File: endfire_cal_combine.h
 *
 * MATLAB Coder version            : 26.1
 * C/C++ source code generated on  : 06-Nov-2026 21:08:12
 */

#ifndef ENDFIRE_CAL_COMBINE_H
#define ENDFIRE_CAL_COMBINE_H

/* Include Files */
#include "rtwtypes.h"
#include <stddef.h>
#include <stdlib.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Function Declarations */
extern void endfire_cal_combine(float gFront, float tauFront, float gBack,
                                float tauBack, float *gain_dB, float *dt_us,
                                float *m, unsigned char *status);

#ifdef __cplusplus
}
#endif

#endif
/*
 * File trailer for endfire_cal_combine.h
 *
 * [EOF]
 */
