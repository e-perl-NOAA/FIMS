# fims_dsem() and add_dsem() return correct error messages

    Code
      fims_dsem(env_data = data.frame(temperature = 1))
    Condition
      Error in `fims_dsem()`:
      x `env_data` must be a data frame with a numeric "year" column.
      i Check the columns with `str(env_data)`.

---

    Code
      fims_dsem(env_data = data.frame(year = c(1, 3), temperature = 1))
    Condition
      Error in `fims_dsem()`:
      x The years of `env_data` must be unique and consecutive.
      i Give missing years as rows of `NA`.

---

    Code
      fims_dsem(env_data = data.frame(year = 1:3, recdevs = 1))
    Condition
      Error in `fims_dsem()`:
      x `env_data` needs 1 or more numeric covariate columns named with letters, numbers and underscores, other than "recdevs".
      i Invalid columns: "recdevs".
      i Check the columns with `str(env_data)`.

---

    Code
      fims_dsem(family = "normal")
    Condition
      Error in `fims_dsem()`:
      x `family` is given, but there are no covariates.
      i Give the covariates in `env_data`.

---

    Code
      fims_dsem(sigmaR_prior_sd = -1)
    Condition
      Error in `fims_dsem()`:
      x `sigmaR_prior_sd` is -1.
      i It must be > 0, or "NA" for no prior.

---

    Code
      fims_dsem(estimate_delta0 = NA)
    Condition
      Error in `fims_dsem()`:
      ! `estimate_delta0` must be "TRUE" or "FALSE".

---

    Code
      fims_dsem(target = c(module_name = "Fleet", label = "log_q"))
    Condition
      Error in `fims_dsem()`:
      x `target` must be the Recruitment "log_devs".
      i Other DSEM targets are not supported yet.

---

    Code
      add_dsem(default_parameters, list())
    Condition
      Error in `add_dsem()`:
      x `spec` is of class <list>.
      i Create it with `fims_dsem()`.

---

    Code
      add_dsem(parameters, fims_dsem())
    Condition
      Error in `add_dsem()`:
      x "log_devs" already has a "dsem" process.
      i A DSEM replaces the default iid process. Start from the tibble of `setup_default_parameters()`.

---

    Code
      add_dsem(default_parameters, fims_dsem("recdevs <-> recdevs, 0, NA, 0.5",
        sigmaR_prior_sd = 1))
    Condition
      Error in `add_dsem()`:
      x `sigmaR_prior_sd` is given, but the path `recdevs <-> recdevs` is fixed in `sem`.
      i Estimate the path or set `sigmaR_prior_sd = NA`.

---

    Code
      initialize_fims(parameters, data_4_model)
    Condition
      Error in `dsem_density()`:
      x "Recruitment.log_devs" has a "dsem" process, but the parameter tibble has no DSEM specification.
      i Add the DSEM with `add_dsem()`. Its specification is the "fims_process" attribute of the tibble, which base R subsetting can drop.

# peel_dsem_parameters() returns correct error messages

    Code
      FIMS:::peel_dsem_parameters(parameters, length(deviation_years) - 1)
    Condition
      Error in `value[[3L]]()`:
      ! Cannot remove 28 years from the DSEM.
      x 1 year would remain, which is not more than the largest lag.

