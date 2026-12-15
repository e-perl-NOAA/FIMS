# `build_process_structures()` returns correct error messages

    Code
      case
    Output
      [1] "no more time steps than the largest lag"
    Code
      rlang::exec("build_dsem_structures", !!!arguments, .env = asNamespace("FIMS"))
    Condition
      Error:
      ! The DSEM needs more time steps than its largest lag.
      x There are 3 time steps.

---

    Code
      case
    Output
      [1] "projection with fixed-family data"
    Code
      rlang::exec("build_dsem_structures", !!!arguments, .env = asNamespace("FIMS"))
    Condition
      Error:
      ! `gmrf_parameterization = "project"` cannot condition on data for variables with a "fixed" family.
      i Use `gmrf_parameterization = "full"` or a different family.

---

    Code
      case
    Output
      [1] "unsupported family shorthand"
    Code
      rlang::exec("build_dsem_structures", !!!arguments, .env = asNamespace("FIMS"))
    Condition
      Error in `FUN()`:
      ! Unsupported DSEM family "tweedie".
      i Use one of "fixed", "normal", "gamma", "lognormal", "bernoulli", and "poisson".

---

    Code
      case
    Output
      [1] "unsupported link"
    Code
      rlang::exec("build_dsem_structures", !!!arguments, .env = asNamespace("FIMS"))
    Condition
      Error in `FUN()`:
      ! Unsupported link "inverse" for family "gamma".
      i Supported links are "identity", "log", "logit", and "cloglog".

---

    Code
      FIMS:::truncate_process_years(FIMS:::new_fims_dsem(ar1_sem, test_data), 14)
    Condition
      Error in `S7::S7_dispatch()`:
      ! object 'new_fims_dsem' not found

