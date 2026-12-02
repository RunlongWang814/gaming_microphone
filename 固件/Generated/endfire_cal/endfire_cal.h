/*
 * Academic License - for use in teaching, academic research, and meeting
 * course requirements at degree granting institutions only.  Not for
 * government, commercial, or other organizational use.
 * File: endfire_cal.h
 *
 * MATLAB Coder version            : 26.1
 * C/C++ source code generated on  : 06-Nov-2026 21:08:12
 */

#ifndef ENDFIRE_CAL_H
#define ENDFIRE_CAL_H

/* Include Files */
#include "rtwtypes.h"
#include <stddef.h>
#include <stdlib.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Function Declarations */
extern void endfire_cal(const float a[96], const float b[96], bool reset,
                        bool *done, float *gain_dB, float *tau_us,
                        unsigned char *status, float info[4]);

void endfire_cal_init(void);

#ifdef __cplusplus
}
#endif

#endif
/*
 * File trailer for endfire_cal.h
 *
 * [EOF]
 */
