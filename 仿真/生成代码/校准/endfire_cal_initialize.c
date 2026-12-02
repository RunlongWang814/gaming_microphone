/*
 * Academic License - for use in teaching, academic research, and meeting
 * course requirements at degree granting institutions only.  Not for
 * government, commercial, or other organizational use.
 * File: endfire_cal_initialize.c
 *
 * MATLAB Coder version            : 26.1
 * C/C++ source code generated on  : 06-Nov-2026 21:08:12
 */

/* Include Files */
#include "endfire_cal_initialize.h"
#include "endfire_cal.h"
#include "endfire_cal_data.h"

/* Function Definitions */
/*
 * Arguments    : void
 * Return Type  : void
 */
void endfire_cal_initialize(void)
{
  endfire_cal_init();
  isInitialized_endfire_cal = true;
}

/*
 * File trailer for endfire_cal_initialize.c
 *
 * [EOF]
 */
