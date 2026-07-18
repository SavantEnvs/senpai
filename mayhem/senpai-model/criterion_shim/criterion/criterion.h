/*
 * criterion/criterion.h — a minimal, offline Criterion-compatible shim.
 *
 * The base image ships no libcriterion, so upstream's own tests/vec3.c (which does
 * `#include <criterion/criterion.h>` and defines 24 `Test(...)` cases) can't build against the real
 * framework. This header implements just the subset that repo's existing suite uses, so the SAME
 * unmodified test source compiles and runs and executes the SAME assertions:
 *
 *   - Test(suite, name)      -> defines a test fn and auto-registers it via a constructor
 *   - cr_assert_eq / _neq    -> equality / inequality assertions
 *   - cr_assert_null         -> pointer-is-NULL assertion
 *   - cr_assert_float_eq(a,b,eps) -> |a-b| <= eps
 *
 * The runner (cr_main.c) executes every registered test in-process, isolating each with
 * setjmp/longjmp (a failed assertion aborts only that test), prints one ok/FAIL line per test and a
 * final "CRITERION-DONE ..." sentinel. mayhem/test.sh keys off that sentinel so a neutered binary
 * (which never reaches the runner) is detected as a failure rather than a silent pass.
 */
#ifndef CRITERION_SHIM_CRITERION_H
#define CRITERION_SHIM_CRITERION_H

#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <setjmp.h>

typedef void (*cr_test_fn_t)(void);

#define CR_MAX_TESTS 4096
extern cr_test_fn_t cr_test_fns_[CR_MAX_TESTS];
extern const char  *cr_test_suites_[CR_MAX_TESTS];
extern const char  *cr_test_names_[CR_MAX_TESTS];
extern int          cr_ntests_;
extern jmp_buf      cr_jmp_;
extern int          cr_cur_failed_;

void cr_register_(const char *suite, const char *name, cr_test_fn_t fn);

/* Test(suite, name[, ...opts]) — opts (e.g. .init/.fini) are accepted and ignored. */
#define Test(suite, name, ...)                                                        \
    static void cr_fn_##suite##_##name(void);                                         \
    __attribute__((constructor)) static void cr_reg_##suite##_##name(void) {          \
        cr_register_(#suite, #name, cr_fn_##suite##_##name);                          \
    }                                                                                 \
    static void cr_fn_##suite##_##name(void)

#define CR_FAIL_(...) do {                                                            \
        fprintf(stderr, "      assertion failed (%s:%d) ", __FILE__, __LINE__);       \
        fprintf(stderr, " " __VA_ARGS__);                                             \
        fprintf(stderr, "\n");                                                        \
        cr_cur_failed_ = 1;                                                           \
        longjmp(cr_jmp_, 1);                                                          \
    } while (0)

#define cr_assert_eq(a, b, ...)   do { if ((a) != (b)) CR_FAIL_(__VA_ARGS__); } while (0)
#define cr_assert_neq(a, b, ...)  do { if ((a) == (b)) CR_FAIL_(__VA_ARGS__); } while (0)
#define cr_assert_null(p, ...)    do { if ((p) != NULL) CR_FAIL_(__VA_ARGS__); } while (0)
#define cr_assert_float_eq(a, b, eps, ...) \
    do { if (fabs((double)(a) - (double)(b)) > (double)(eps)) CR_FAIL_(__VA_ARGS__); } while (0)

#endif /* CRITERION_SHIM_CRITERION_H */
