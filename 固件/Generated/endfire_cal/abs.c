/*
 * Academic License - for use in teaching, academic research, and meeting
 * course requirements at degree granting institutions only.  Not for
 * government, commercial, or other organizational use.
 * File: abs.c
 *
 * MATLAB Coder version            : 26.1
 * C/C++ source code generated on  : 06-Nov-2026 21:08:12
 */

/* Include Files */
#include "abs.h"
#include <math.h>

/* Function Definitions */
/*
 * Arguments    : const creal_T x[81]
 *                double y[81]
 * Return Type  : void
 */
void b_abs(const creal_T x[81], double y[81])
{
  int k;
  for (k = 0; k < 81; k++) {
    double a;
    double b;
    a = fabs(x[k].re);
    b = fabs(x[k].im);
    if (a < b) {
      a /= b;
      y[k] = b * sqrt(a * a + 1.0);
    } else if (a > b) {
      b /= a;
      y[k] = a * sqrt(b * b + 1.0);
    } else {
      y[k] = a * 1.4142135623730951;
    }
  }
}

/*
 * File trailer for abs.c
 *
 * [EOF]
 */
