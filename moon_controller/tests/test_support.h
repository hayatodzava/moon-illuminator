#pragma once

#include <math.h>
#include <stdio.h>

static int gChecks = 0;
static int gFailures = 0;

#define CHECK(condition)                                                   \
  do {                                                                     \
    ++gChecks;                                                             \
    if (!(condition)) {                                                    \
      ++gFailures;                                                         \
      printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #condition);         \
    }                                                                      \
  } while (0)

#define CHECK_NEAR(actual, expected, tolerance)                            \
  do {                                                                     \
    ++gChecks;                                                             \
    const double a_ = static_cast<double>(actual);                         \
    const double e_ = static_cast<double>(expected);                       \
    if (fabs(a_ - e_) > static_cast<double>(tolerance)) {                  \
      ++gFailures;                                                         \
      printf("FAIL %s:%d: %s = %.6f, expected %.6f (+/- %.6f)\n", __FILE__, \
             __LINE__, #actual, a_, e_, static_cast<double>(tolerance));   \
    }                                                                      \
  } while (0)

static inline int testSummary(const char* name) {
  printf("%s: checks=%d failures=%d\n", name, gChecks, gFailures);
  return gFailures == 0 ? 0 : 1;
}
