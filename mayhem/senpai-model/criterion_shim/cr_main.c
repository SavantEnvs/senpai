/*
 * cr_main.c — runner + storage for the offline Criterion shim (see criterion/criterion.h).
 * Linked into the test binary in place of libcriterion. Runs every registered Test() in-process,
 * isolating each with setjmp/longjmp, and prints a machine-readable completion sentinel.
 */
#include "criterion/criterion.h"

cr_test_fn_t cr_test_fns_[CR_MAX_TESTS];
const char  *cr_test_suites_[CR_MAX_TESTS];
const char  *cr_test_names_[CR_MAX_TESTS];
int          cr_ntests_ = 0;
jmp_buf      cr_jmp_;
int          cr_cur_failed_ = 0;

void cr_register_(const char *suite, const char *name, cr_test_fn_t fn) {
    if (cr_ntests_ < CR_MAX_TESTS) {
        cr_test_suites_[cr_ntests_] = suite;
        cr_test_names_[cr_ntests_]  = name;
        cr_test_fns_[cr_ntests_]    = fn;
        cr_ntests_++;
    }
}

int main(void) {
    int passed = 0, failed = 0;
    for (int i = 0; i < cr_ntests_; i++) {
        cr_cur_failed_ = 0;
        if (setjmp(cr_jmp_) == 0) {
            cr_test_fns_[i]();
        }
        if (cr_cur_failed_) {
            printf("  FAIL - %s::%s\n", cr_test_suites_[i], cr_test_names_[i]);
            failed++;
        } else {
            printf("  ok   - %s::%s\n", cr_test_suites_[i], cr_test_names_[i]);
            passed++;
        }
    }
    printf("CRITERION-DONE passed=%d failed=%d total=%d\n", passed, failed, cr_ntests_);
    return failed ? 1 : 0;
}
