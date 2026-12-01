# Developers: ----

# This file defines the parent class of FIMSFit and its potential children. The
# class is an S4 class with accessors and validators but no setters. For more
# details on how to create an S4 class in FIMS please see R/fimsframe.R

# TODO: ----

# TODO: Fix "no metadata object found to revise superClass" in sdreportOrList
# TODO: Write more validity checks for FIMSFit
# TODO: Better document the return of [get_estimates()], i.e., columns
# TODO: Make a helper function to add lower and upper CI for users in estimates

# methods::setClass: ----

# Need to use an S3 class for the following S4 class
methods::setOldClass(Classes = "package_version")
methods::setOldClass(Classes = "difftime")
methods::setOldClass(Classes = "sdreport")
methods::setOldClass(Classes = c("FIMSSdreport", "sdreport"))
# Join sdreport and list into a class in case the sdreport is not created
methods::setClassUnion("sdreportOrList", members = c("sdreport", "list"))

methods::setClass(
  Class = "FIMSFit",
  slots = c(
    input = "list",
    obj = "list",
    opt = "list",
    max_gradient = "numeric",
    gradient = "numeric",
    report = "list",
    sdreport = "sdreportOrList",
    number_of_parameters = "integer",
    run_time = "difftime",
    version = "package_version",
    model_output = "character"
  )
)

# methods::setMethod: printers ----
# TODO: add `get_report`, `get_opt`, etc. to the list of available slots in show()?
methods::setMethod(
  f = "show",
  signature = "FIMSFit",
  definition = function(object) {
    cli::cli_inform(c(
      "i" = "The object is of the class FIMSFit v.{get_version(object)}",
      "i" = "The slots can be accessed using {.fn get_*} functions, e.g.,",
      "*" = "{.fn get_model_output}",
      "*" = "{.fn get_obj}",
      "*" = "{.fn get_version}",
      "i" = "The following slots are available: {methods::slotNames(object)}.",
      "i" = "Use {.fn print} to see a summary of the fit."
    ))
  }
)

methods::setMethod(
  f = "print",
  signature = "FIMSFit",
  definition = function(x) {
    rt <- as.numeric(x@run_time[["time_total"]], units = "secs")
    ru <- "seconds"
    if (rt > 60 * 60 * 24) {
      rt <- rt / (60 * 60 * 24)
      ru <- "days"
    } else if (rt > 60 * 60) {
      rt <- rt / (60 * 60)
      ru <- "hours"
    } else if (rt > 60) {
      rt <- rt / 60
      ru <- "minutes"
    }

    number_of_parameters <- paste(
      names(x@number_of_parameters),
      x@number_of_parameters,
      sep = "="
    )
    total_parameters <- sum(x@number_of_parameters)
    all_parameters_info <- c(number_of_parameters, paste(
      "total",
      total_parameters,
      sep = "="
    ))
    div_digit <- cli::cli_div(theme = list(.val = list(digits = 5)))
    terminal_ssb <- sapply(
      x@report[["spawning_biomass"]],
      function(y) utils::tail(y, 1)
    )
    cli::cli_inform(c(
      "i" = "FIMS model version: {.val {x@version}}",
      "i" = "Total run time was {.val {rt}} {ru}",
      "i" = "Number of parameters: {all_parameters_info}",
      "i" = "Maximum gradient= {.val {x@max_gradient}}",
      "i" = "Negative log likelihood (NLL):",
      "*" = "Marginal NLL= {.val {x@opt$objective}}",
      "*" = "Total NLL= {.val {x@report$jnll}}",
      "i" = "Terminal SB= {.val {terminal_ssb}}"
    ))
    cli::cli_end(div_digit)
  }
)

# methods::setMethod: accessors ----

# Accessor functions for a FIMSFit object
# 1 methods::setGeneric() per slot but potentially >1 methods::setMethod() per methods::setGeneric()

#' Get a slot in a FIMSFit object
#'
#' There is an accessor function for each slot in the S4 class `FIMSFit`, where
#' the function is named `get_*()` and the star can be replaced with the slot
#' name, e.g., [get_input()]. These accessor functions are the preferred way
#' to access objects stored in the available slots.
#'
#' @param x Output returned from [fit_fims()].
#' @name get_FIMSFit
#' @seealso
#' * [fit_fims()]
#' * [setup_default_parameters()]
NULL

#' @return
#' [get_input()] returns the list that was used to fit the FIMS model, which
#' is the returned object from [setup_default_parameters()].
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_input", function(x) standardGeneric("get_input"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod("get_input", "FIMSFit", function(x) x@input)

#' @return
#' [get_report()] returns the report produced by the selected backend, including
#' the `nll_components` objective decomposition when the backend supports it.
#' Its `jnll` is the joint negative log likelihood at the fitted parameters;
#' the optimizer objective includes the Laplace adjustment for random effects.
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_report", function(x) standardGeneric("get_report"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod("get_report", "FIMSFit", function(x) x@report)

#' @return
#' [get_obj()] returns the backend objective stored in the fit.
#' For Julia fits, `par` contains fixed effects only. The `fn`, `gr`, `he`,
#' and `report` functions accept a fixed-effect vector and evaluate the model
#' at those values, optimizing random effects conditionally when present.
#' Its `simulate(par = par, complete = FALSE)` function draws observation data
#' conditional on the supplied fixed effects and conditional random-effect modes.
#' It uses R's RNG (`set.seed()`), without sampling random effects or priors.
#' The result contains available `observed_*` arrays in serialized-data layout,
#' preserving missing values and unused fleet length bins. Multinomial sample
#' sizes are rounded effective row totals. With `complete = TRUE`, raw Julia
#' report arrays at the conditioning point are included alongside the draws;
#' those reports are not recalculated from the simulated observations.
#' This approved conditional-observation interface intentionally differs from
#' historical native `simulate()`, which returned deterministic reports without
#' drawing data. Use the `report()` function for deterministic adapted reports.
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_obj", function(x) standardGeneric("get_obj"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod("get_obj", "FIMSFit", function(x) x@obj)

#' @return
#' [get_opt()] returns a summary of Julia's LBFGS optimization with `par`,
#' `objective`, `convergence`, and `message` fields. A zero convergence code
#' means that both fixed- and random-effect optimization converged.
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_opt", function(x) standardGeneric("get_opt"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod("get_opt", "FIMSFit", function(x) x@opt)

#' @return
#' [get_max_gradient()] returns the maximum gradient found when optimizing the
#' model.
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_max_gradient", function(x) standardGeneric("get_max_gradient"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod("get_max_gradient", "FIMSFit", function(x) x@max_gradient)

#' @return
#' [get_gradient()] returns the per-parameter gradient vector at the MLE as
#' stored during fitting. Unlike calling `get_obj(x)[["gr"]](get_opt(x)[["par"]])`
#' this function is safe to call after [clear()] because it reads
#' from a stored R vector. Julia objectives remain usable after [clear()].
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_gradient", function(x) standardGeneric("get_gradient"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod("get_gradient", "FIMSFit", function(x) x@gradient)

#' @return
#' [get_sdreport()] returns the backend's uncertainty report, or an empty list
#' when uncertainty reporting was disabled or not retained.
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_sdreport", function(x) standardGeneric("get_sdreport"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod("get_sdreport", "FIMSFit", function(x) x@sdreport)

#' @return
#' [get_estimates()] returns a tibble of parameter values and their
#' uncertainties from a fitted model. The `year_i` column is a position that
#' starts at 1, and the `age` and `length` columns are the ages and length bins
#' from the data. `age` is `NA` if populations have different ages, and both
#' are `NA` for fits saved before they were added to the output.
#' Rows with `type = "likelihood"` contain one negative-log-likelihood component
#' in `estimated` and its log-likelihood in `lpdf`, including priors and
#' recruitment processes. Their `lpdf` values sum to the joint log-likelihood.
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_estimates", function(x) standardGeneric("get_estimates"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod(
  "get_estimates",
  "FIMSFit",
  function(x) {
    if (is_julia_backend_input(get_input(x))) {
      return(get_input(x)[["julia_estimates"]])
    }

    cli::cli_abort(
      "This fit uses the retired native backend. Refit it with initialize_fims() and fit_fims()."
    )
  }
)

#' @return
#' [get_number_of_parameters()] returns a vector of integers specifying the
#' number of fixed-effect parameters and the number of random-effect parameters
#' in the model.
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric(
  "get_number_of_parameters",
  function(x) standardGeneric("get_number_of_parameters")
)
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod(
  "get_number_of_parameters",
  "FIMSFit",
  function(x) x@number_of_parameters
)

#' @return
#' [get_run_time()] returns the amount of time it took to run the model in
#' seconds as a `difftime` object.
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_run_time", function(x) standardGeneric("get_run_time"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod("get_run_time", "FIMSFit", function(x) x@run_time)

#' @return
#' [get_version()] returns the `package_version` of FIMS that was used to fit
#' the model.
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_version", function(x) standardGeneric("get_version"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod("get_version", "FIMSFit", function(x) x@version)

#' @return
#' [get_model_output()] returns the finalized FIMS output as a JSON list.
#' @export
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setGeneric("get_model_output", function(x) standardGeneric("get_model_output"))
#' @rdname get_FIMSFit
#' @keywords fit_fims
methods::setMethod("get_model_output", "FIMSFit", function(x) x@model_output)

# methods::setValidity ----

methods::setValidity(
  Class = "FIMSFit",
  method = function(object) {
    errors <- character()

    required <- c("par", "fn", "gr", "he", "report", "simulate", "env")
    if (!all(required %in% names(object@obj)) ||
      !all(vapply(object@obj[c("fn", "gr", "he", "report", "simulate")], is.function, logical(1)))) {
      errors <- c(errors, "obj must contain the Julia objective, derivative, report and simulation functions.")
    }

    # Return
    if (length(errors) == 0) {
      return(TRUE)
    } else {
      return(errors)
    }
  }
)

# methods::setMethod: is.FIMSFit ----

#' Check if an object is of class FIMSFit
#'
#' @param x Returned list from [fit_fims()].
#' @keywords fit_fims
#' @export
is.FIMSFit <- function(x) {
  inherits(x, "FIMSFit")
}

# Internal helpers for Julia-backed fits ----

is_julia_backend_input <- function(x) {
  identical(attr(x, "backend"), "julia")
}

as_julia_backend_numeric <- function(x) {
  as.numeric(unlist(x, recursive = TRUE, use.names = FALSE))
}

as_julia_backend_matrix <- function(x, nrow = NULL, byrow = TRUE) {
  if (is.matrix(x)) {
    return(x)
  }

  values <- as_julia_backend_numeric(x)
  if (is.null(nrow)) {
    return(matrix(values, nrow = 1))
  }

  matrix(values, nrow = nrow, byrow = byrow)
}

build_julia_backend_report <- function(julia_input, fit_result) {
  report <- fit_result[["report"]]
  data <- julia_input[["data"]]
  parameters <- julia_input[["parameters"]]
  report_years <- length(report[["spawning_biomass"]])
  optional_report_array <- function(name) {
    value <- report[[name]]
    if (is.null(value)) {
      return(NULL)
    }
    list(as.array(value))
  }
  optional_report_numeric <- function(name) {
    value <- report[[name]]
    if (is.null(value)) {
      return(NULL)
    }
    list(as_julia_backend_numeric(value))
  }
  optional_report_year_age <- function(name, nrow = report_years) {
    value <- report[[name]]
    if (is.null(value)) {
      return(NULL)
    }
    values <- as_julia_backend_matrix(value, nrow = nrow)
    if (NROW(values) < nrow) {
      cli::cli_abort("Julia report field {.val {name}} has fewer rows than expected.")
    }
    if (NROW(values) > nrow) {
      values <- values[seq_len(nrow), , drop = FALSE]
    }
    list(as.numeric(t(values)))
  }
  report_fleet_vectors <- function(name) {
    value <- report[[name]]
    if (is.null(value)) {
      return(NULL)
    }
    value <- as.array(value)
    dimensions <- dim(value)
    if (length(dimensions) <= 1L) {
      return(list(as_julia_backend_numeric(value)))
    }
    if (length(dimensions) != 2L) {
      cli::cli_abort("Julia report field {.val {name}} must have at most two dimensions.")
    }
    lapply(seq_len(dimensions[[2]]), \(fleet_index) {
      as_julia_backend_numeric(value[, fleet_index])
    })
  }
  report_fleet_matrices <- function(name, length_bins = FALSE) {
    value <- report[[name]]
    if (is.null(value)) {
      return(NULL)
    }
    value <- as.array(value)
    dimensions <- dim(value)
    if (length(dimensions) == 2L) {
      return(list(as.numeric(t(value))))
    }
    if (length(dimensions) != 3L) {
      cli::cli_abort("Julia report field {.val {name}} must have two or three dimensions.")
    }
    lapply(seq_len(dimensions[[3]]), \(fleet_index) {
      fleet_values <- matrix(value[, , fleet_index], nrow = dimensions[[1]])
      if (length_bins) {
        fleet_values <- fleet_values[
          , julia_fleet_length_indices(data, fleet_index), drop = FALSE
        ]
      }
      as.numeric(t(fleet_values))
    })
  }
  report_fleet_derived_weights <- function() {
    value <- report[["growth_derived_mean_WAA_by_fleet"]]
    used <- report[["age_to_length_conversion_derived_used"]]
    n_fleets <- length(data[["fleets"]])
    if (is.null(value) || is.null(used)) {
      return(rep(list(numeric()), n_fleets))
    }
    value <- as.array(value)
    used <- as.logical(used)
    if (length(dim(value)) != 3L || length(used) != n_fleets) {
      cli::cli_abort("Julia growth-derived report dimensions must match the fleet count.")
    }
    lapply(seq_len(n_fleets), \(fleet_index) {
      if (!used[[fleet_index]]) {
        return(numeric())
      }
      as.numeric(t(as.matrix(value[, , fleet_index])))
    })
  }
  report_fleet_conversion_usage <- function() {
    used <- report[["age_to_length_conversion_derived_used"]]
    if (is.null(used)) {
      return(rep(list(0), length(data[["fleets"]])))
    }
    used <- as.numeric(used)
    if (length(used) != length(data[["fleets"]])) {
      cli::cli_abort("Julia age-to-length conversion usage must match the fleet count.")
    }
    lapply(used, identity)
  }
  report_fleet_derived_conversions <- function() {
    conversion <- report[["age_to_length_conversion_derived"]]
    if (is.null(conversion)) {
      return(rep(list(numeric()), length(data[["fleets"]])))
    }
    conversions <- report_fleet_conversions("age_to_length_conversion_derived")
    used <- as.logical(report[["age_to_length_conversion_derived_used"]])
    lapply(seq_along(conversions), \(fleet_index) {
      if (!used[[fleet_index]]) {
        return(numeric())
      }
      rep(conversions[[fleet_index]], times = data[["n_years"]])
    })
  }
  report_fleet_conversions <- function(name) {
    value <- report[[name]]
    if (is.null(value)) {
      return(NULL)
    }
    value <- as.array(value)
    dimensions <- dim(value)
    if (length(dimensions) == 2L) {
      conversion <- as.numeric(t(value))
      return(rep(list(conversion), length(data[["fleets"]])))
    }
    if (length(dimensions) != 3L) {
      cli::cli_abort("Julia report field {.val {name}} must have two or three dimensions.")
    }
    lapply(seq_len(dimensions[[3]]), \(fleet_index) {
      fleet_conversion <- matrix(value[, , fleet_index], nrow = dimensions[[1]])
      if (!is.null(data[["lengths_by_fleet"]])) {
        fleet_conversion <- fleet_conversion[
          , julia_fleet_length_indices(data, fleet_index), drop = FALSE
        ]
      }
      as.numeric(t(fleet_conversion))
    })
  }

  list(
    numbers_at_age = list(as.numeric(t(as_julia_backend_matrix(
      report[["numbers_at_age"]],
      nrow = report_years
    )))),
    catch_numbers_at_age = report_fleet_matrices("catch_numbers_at_age_by_fleet"),
    biomass = list(as_julia_backend_numeric(report[["biomass"]])),
    spawning_biomass = list(as_julia_backend_numeric(report[["spawning_biomass"]])),
    expected_recruitment = list(as_julia_backend_numeric(report[["expected_recruitment"]])),
    mortality_F = optional_report_year_age("mortality_F", data[["n_years"]]),
    mortality_M = optional_report_year_age("mortality_M", data[["n_years"]]),
    mortality_Z = optional_report_year_age("mortality_Z", data[["n_years"]]),
    proportion_mature_at_age = list(as.numeric(t(as.matrix(report[["proportion_mature_at_age"]])))),
    weight_at_age = list(as.numeric(t(as.matrix(report[["weights_at_age"]])))),
    mean_length_at_age = if (is.null(report[["mean_length_at_age"]])) {
      NULL
    } else {
      list(as.numeric(t(as.matrix(report[["mean_length_at_age"]]))))
    },
    growth_mean_LAA = optional_report_year_age("mean_length_at_age", data[["n_years"]]),
    sd_length_at_age = if (is.null(report[["sd_length_at_age"]])) {
      NULL
    } else {
      list(as.numeric(t(as.matrix(report[["sd_length_at_age"]]))))
    },
    growth_sd_LAA = optional_report_year_age("sd_length_at_age", data[["n_years"]]),
    growth_mean_WAA = if (is.null(report[["mean_length_at_age"]])) {
      NULL
    } else {
      optional_report_year_age("weights_at_age", data[["n_years"]])
    },
    growth_derived_mean_WAA = report_fleet_derived_weights(),
    age_to_length_conversion = report_fleet_conversions("age_to_length_conversion_fixed") %||%
      rep(list(numeric()), length(data[["fleets"]])),
    age_to_length_conversion_derived = report_fleet_derived_conversions(),
    age_to_length_conversion_derived_used = report_fleet_conversion_usage(),
    sum_selectivity = optional_report_year_age("sum_selectivity", data[["n_years"]]),
    log_recruit_dev = list(as_julia_backend_numeric(parameters[["log_devs"]])),
    log_r = list(as_julia_backend_numeric(parameters[["log_r"]])),
    catch_expected = report_fleet_vectors("catch_expected_by_fleet"),
    index_expected = report_fleet_vectors("index_expected_by_fleet"),
    total_catch_numbers = list(as_julia_backend_numeric(report[["total_catch_numbers"]])),
    total_catch_weight = list(as_julia_backend_numeric(report[["total_catch_weight"]])),
    unfished_biomass = optional_report_numeric("unfished_biomass"),
    unfished_numbers_at_age = optional_report_year_age("unfished_numbers_at_age"),
    unfished_spawning_biomass = optional_report_numeric("unfished_spawning_biomass"),
    spawning_biomass_ratio = optional_report_numeric("spawning_biomass_ratio"),
    catch_expected_by_fleet = list(as.array(report[["catch_expected_by_fleet"]])),
    index_expected_by_fleet = list(as.array(report[["index_expected_by_fleet"]])),
    catch_numbers_at_age_by_fleet = list(as.array(report[["catch_numbers_at_age_by_fleet"]])),
    index_numbers_at_age_by_fleet = list(as.array(report[["index_numbers_at_age_by_fleet"]])),
    catch_numbers_by_fleet = list(as.array(report[["catch_numbers_by_fleet"]])),
    index_numbers_by_fleet = list(as.array(report[["index_numbers_by_fleet"]])),
    index_numbers_at_age = report_fleet_matrices("index_numbers_at_age_by_fleet"),
    catch_numbers = report_fleet_vectors("catch_numbers_by_fleet"),
    index_numbers = report_fleet_vectors("index_numbers_by_fleet"),
    catch_weight = report_fleet_vectors("catch_weight_by_fleet"),
    index_weight = report_fleet_vectors("index_weight_by_fleet"),
    catch_weight_at_age = report_fleet_matrices("catch_weight_at_age_by_fleet"),
    index_weight_at_age = report_fleet_matrices("index_weight_at_age_by_fleet"),
    catch_weight_by_fleet = optional_report_array("catch_weight_by_fleet"),
    index_weight_by_fleet = optional_report_array("index_weight_by_fleet"),
    catch_weight_at_age_by_fleet = list(as.array(report[["catch_weight_at_age_by_fleet"]])),
    index_weight_at_age_by_fleet = list(as.array(report[["index_weight_at_age_by_fleet"]])),
    catch_numbers_at_length_by_fleet = optional_report_array("catch_numbers_at_length_by_fleet"),
    index_numbers_at_length_by_fleet = optional_report_array("index_numbers_at_length_by_fleet"),
    catch_numbers_at_length = report_fleet_matrices("catch_numbers_at_length_by_fleet", length_bins = TRUE),
    index_numbers_at_length = report_fleet_matrices("index_numbers_at_length_by_fleet", length_bins = TRUE),
    agecomp_expected = report_fleet_matrices("agecomp_expected"),
    agecomp_proportion = report_fleet_matrices("agecomp_proportion"),
    lengthcomp_expected = report_fleet_matrices("lengthcomp_expected", length_bins = TRUE),
    lengthcomp_proportion = report_fleet_matrices("lengthcomp_proportion", length_bins = TRUE),
    log_index_expected = report_fleet_vectors("log_index_expected_by_fleet"),
    log_catch_expected = report_fleet_vectors("log_catch_expected_by_fleet"),
    agecomp_expected_by_fleet = list(as.array(report[["agecomp_expected"]])),
    agecomp_proportion_by_fleet = optional_report_array("agecomp_proportion"),
    lengthcomp_expected_by_fleet = list(as.array(report[["lengthcomp_expected"]])),
    lengthcomp_proportion_by_fleet = optional_report_array("lengthcomp_proportion"),
    log_index_expected_by_fleet = optional_report_array("log_index_expected_by_fleet"),
    log_catch_expected_by_fleet = optional_report_array("log_catch_expected_by_fleet"),
    nll_components = as_julia_backend_numeric(report[["nll_components"]]),
    nll_component_labels = as.character(report[["nll_component_labels"]]),
    nll_component_fleets = as.character(report[["nll_component_fleets"]]),
    jnll = as.numeric(fit_result[["joint_nll"]] %||% fit_result[["nll"]])
  )
}

julia_estimate_distribution <- function(distribution) {
  labels <- c(dnorm = "normal", dlnorm = "lognormal", dmultinom = "multinomial")
  dplyr::coalesce(unname(labels[tolower(distribution)]), distribution)
}

julia_fleet_length_indices <- function(data, fleet_index) {
  if (is.null(data[["lengths_by_fleet"]])) {
    return(seq_len(data[["n_lengths"]]))
  }
  fleet_lengths <- data[["lengths_by_fleet"]][
    seq_len(data[["n_lengths_by_fleet"]][[fleet_index]]), fleet_index
  ]
  indices <- match(fleet_lengths, data[["lengths"]])
  if (anyNA(indices)) {
    cli::cli_abort("Julia fleet length bins must belong to the global length-bin vector.")
  }
  indices
}

flatten_julia_parameter_rows <- function(parameter_info, estimates, standard_errors) {
  if (is.null(parameter_info) || !tibble::is_tibble(parameter_info)) {
    return(tibble::tibble())
  }

  growth_component_map <- c(
    growth_log_mean_length_young = "mean_length_young",
    growth_log_mean_length_old = "mean_length_old",
    growth_log_coefficient = "growth_coefficient",
    growth_reference_age_young = "reference_age_for_length_young",
    growth_reference_age_old = "reference_age_for_length_old",
    growth_log_length_weight_a = "length_weight_a",
    growth_log_length_weight_b = "length_weight_b",
    growth_log_length_sd_at_young = "length_at_age_sd_at_reference_ages",
    growth_log_length_sd_at_old = "length_at_age_sd_at_reference_ages",
    growth_log_sd_mean_length_young = "log_sd_mean_length_young",
    growth_log_sd_mean_length_old = "log_sd_mean_length_old",
    growth_log_sd_growth_coefficient = "log_sd_growth_coefficient",
    growth_mean_length_young_mean_length_old_logit_corr =
      "mean_length_young_mean_length_old_logit_corr",
    growth_mean_length_young_growth_coefficient_logit_corr =
      "mean_length_young_growth_coefficient_logit_corr",
    growth_mean_length_old_growth_coefficient_logit_corr =
      "mean_length_old_growth_coefficient_logit_corr"
  )
  growth_components_on_natural_scale <- c(
    "growth_log_mean_length_young",
    "growth_log_mean_length_old",
    "growth_log_coefficient",
    "growth_log_length_weight_a",
    "growth_log_length_weight_b",
    "growth_log_length_sd_at_young",
    "growth_log_length_sd_at_old"
  )
  component_labels <- c(
    stats::setNames(
      setdiff(names(estimates), names(growth_component_map)),
      setdiff(names(estimates), names(growth_component_map))
    ),
    growth_component_map
  )
  parameter_labels <- dplyr::if_else(
    parameter_info[["module_name"]] == "Maturity",
    paste0("maturity_", parameter_info[["label"]]),
    parameter_info[["label"]]
  )
  component_labels <- component_labels[
    component_labels %in% unique(parameter_labels)
  ]
  mapped_labels <- unique(unname(component_labels))
  if (length(mapped_labels) == 0L) {
    return(tibble::tibble())
  }
  parameter_offsets <- cumsum(lengths(estimates)) - lengths(estimates)
  serialized_fleets <- unique(parameter_info[["fleet"]][!is.na(parameter_info[["fleet"]])])

  purrr::map_dfr(mapped_labels, function(label_name) {
    rows <- parameter_info |>
      dplyr::filter(.env$parameter_labels == .env$label_name)
    if (identical(label_name, "length_at_age_sd_at_reference_ages")) {
      rows <- rows |>
        dplyr::arrange(.data$age)
    } else if (identical(label_name, "proportion_female")) {
      rows <- rows |>
        dplyr::arrange(.data$age)
    } else if (identical(label_name, "logit_sel_at_age")) {
      fleet_order <- unique(rows[["fleet"]])
      rows <- rows |>
        dplyr::arrange(
          match(.data$fleet, .env$fleet_order),
          .data$timing,
          .data$age
        )
    }
    component_names <- names(component_labels)[component_labels == label_name]
    if (identical(label_name, "length_at_age_sd_at_reference_ages") &&
      all(c(
        "growth_log_length_sd_at_young",
        "growth_log_length_sd_at_old"
      ) %in% component_names)) {
      component_names <- c(
        "growth_log_length_sd_at_young",
        "growth_log_length_sd_at_old"
      )
    }
    parameter_indices <- unlist(lapply(component_names, function(component_name) {
      parameter_offsets[[component_name]] + seq_along(estimates[[component_name]])
    }), use.names = FALSE)
    estimate_values <- unlist(lapply(component_names, function(component_name) {
      values <- if (component_name %in% names(estimates)) {
        as_julia_backend_numeric(estimates[[component_name]])
      } else {
        numeric()
      }
      if (component_name %in% growth_components_on_natural_scale) exp(values) else values
    }), use.names = FALSE)
    se_values <- unlist(lapply(component_names, function(component_name) {
      if (is.null(standard_errors[[component_name]])) {
        return(rep(NA_real_, length(estimates[[component_name]])))
      }
      values <- as_julia_backend_numeric(standard_errors[[component_name]])
      if (component_name %in% growth_components_on_natural_scale) {
        values <- exp(as_julia_backend_numeric(estimates[[component_name]])) * values
      }
      values
    }), use.names = FALSE)
    if (label_name %in% c(
      "inflection_point", "slope", "inflection_point_asc", "slope_asc",
      "inflection_point_desc", "slope_desc"
    )) {
      # Scalar selectivity vectors retain unused slots for other fleet models.
      fleet_indices <- match(rows[["fleet"]], serialized_fleets)
      parameter_indices <- parameter_indices[fleet_indices]
      estimate_values <- estimate_values[fleet_indices]
      se_values <- se_values[fleet_indices]
    }
    if (identical(label_name, "log_M") && length(component_names) == 1L &&
      is.matrix(estimates[[component_names[[1]]]])) {
      estimate_values <- as.numeric(t(estimates[[component_names[[1]]]]))
      parameter_indices <- as.numeric(t(matrix(
        parameter_indices, nrow = nrow(estimates[[component_names[[1]]]])
      )))
      se_values <- if (!is.null(standard_errors[[component_names[[1]]]])) {
        as.numeric(t(standard_errors[[component_names[[1]]]]))
      } else {
        rep(NA_real_, length(estimate_values))
      }
    }
    if (length(se_values) == 0L) {
      se_values <- rep(NA_real_, length(estimate_values))
    }

    if (nrow(rows) == 0 || length(estimate_values) != nrow(rows)) {
      return(tibble::tibble())
    }

    module_ids <- if ("module_id" %in% names(rows)) {
      dplyr::coalesce(as.integer(rows[["module_id"]]), 1L)
    } else {
      rep(1L, nrow(rows))
    }
    distributions <- if ("distribution" %in% names(rows)) {
      rows[["distribution"]]
    } else {
      rep(NA_character_, nrow(rows))
    }

    rows |>
      dplyr::mutate(
        module_id = module_ids,
        parameter_id = as.integer(parameter_indices),
        type = "parameter",
        type_id = dplyr::row_number(),
        input = .data$value,
        year_i = .data$timing,
        estimated = estimate_values,
        expected = NA_real_,
        observed = NA_real_,
        distribution = julia_estimate_distribution(distributions),
        input_type = .data$estimation_type,
        lpdf = NA_real_,
        likelihood = NA_real_,
        log_sd = NA_real_,
        uncertainty = se_values,
        gradient = NA_real_
      )
  })
}

make_julia_matrix_estimate_rows <- function(label,
                                            matrix_values,
                                            module_name = "Population",
                                            module_id = 1L,
                                            estimation_type = "derived_quantity",
                                            fleet = NA_character_,
                                            distribution = NA_character_,
                                            observed_matrix = NULL,
                                            uncertainty = NA_real_,
                                            row_log_likelihood = NULL,
                                            length_values = NULL) {
  matrix_values <- as.matrix(matrix_values)
  observed_values <- if (is.null(observed_matrix)) {
    rep(NA_real_, length(matrix_values))
  } else {
    as.numeric(t(as.matrix(observed_matrix)))
  }

  tibble::tibble(
    module_name = module_name,
    module_id = as.integer(module_id),
    module_type = module_name,
    label = label,
    type = "derived_quantity",
    type_id = seq_along(as.numeric(t(matrix_values))),
    parameter_id = NA_integer_,
    fleet = fleet,
    year_i = rep(seq_len(nrow(matrix_values)), each = ncol(matrix_values)),
    age_i = if (is.null(length_values)) {
      rep(seq_len(ncol(matrix_values)), times = nrow(matrix_values))
    } else {
      NA_integer_
    },
    length = if (is.null(length_values)) {
      NA_real_
    } else {
      rep(length_values, times = nrow(matrix_values))
    },
    input = NA_real_,
    estimated = as.numeric(t(matrix_values)),
    expected = if (all(is.na(observed_values))) NA_real_ else as.numeric(t(matrix_values)),
    observed = observed_values,
    estimation_type = estimation_type,
    distribution = distribution,
    input_type = estimation_type,
    lpdf = if (is.null(row_log_likelihood)) NA_real_ else sum(row_log_likelihood),
    likelihood = if (is.null(row_log_likelihood)) {
      NA_real_
    } else {
      rep(row_log_likelihood, each = ncol(matrix_values))
    },
    log_sd = NA_real_,
    uncertainty = uncertainty,
    gradient = NA_real_
  )
}

make_julia_vector_estimate_rows <- function(label,
                                            vector_values,
                                            module_name = "Population",
                                            module_id = 1L,
                                            estimation_type = "derived_quantity",
                                            fleet = NA_character_,
                                            distribution = NA_character_,
                                            observed_values = NULL,
                                            uncertainty = NA_real_) {
  vector_values <- as.numeric(vector_values)
  observed_values <- if (is.null(observed_values)) {
    rep(NA_real_, length(vector_values))
  } else {
    as.numeric(observed_values)
  }

  tibble::tibble(
    module_name = module_name,
    module_id = as.integer(module_id),
    module_type = module_name,
    label = label,
    type = "derived_quantity",
    type_id = seq_along(vector_values),
    parameter_id = NA_integer_,
    fleet = fleet,
    year_i = seq_along(vector_values),
    input = NA_real_,
    estimated = vector_values,
    expected = if (all(is.na(observed_values))) NA_real_ else vector_values,
    observed = observed_values,
    estimation_type = estimation_type,
    distribution = distribution,
    input_type = estimation_type,
    lpdf = NA_real_,
    likelihood = NA_real_,
    log_sd = NA_real_,
    uncertainty = uncertainty,
    gradient = NA_real_
  )
}

build_julia_backend_estimates <- function(input, fit_result, report) {
  julia_input <- attr(input, "julia_input")
  parameter_info <- attr(input, "parameter_info")
  estimates <- fit_result[["estimates"]]
  standard_errors <- fit_result[["standard_errors"]]
  report_standard_errors <- fit_result[["report_standard_errors"]]
  composition_log_likelihood <- function(label, fleet_index) {
    values <- fit_result[["report"]][[paste0(label, "_log_likelihood_by_fleet")]]
    if (is.null(values)) {
      return(NULL)
    }
    as_julia_backend_matrix(values, nrow = julia_input[["data"]][["n_years"]])[, fleet_index]
  }
  model_config <- attr(input, "julia_model_config")
  data <- julia_input[["data"]]
  raw_data <- data[["data"]]
  n_years <- data[["n_years"]]
  n_report_years <- length(report[["spawning_biomass"]][[1]])
  n_ages <- data[["n_ages"]]
  n_lengths <- data[["n_lengths"]]
  fleet_names <- data[["fleets"]]
  n_fleets <- length(fleet_names)
  fleet_distribution <- function(name, fleet_index) {
    family <- model_config[[paste0(name, "_distribution")]]
    family <- if (is.matrix(family)) {
      family[, fleet_index]
    } else {
      rep_len(family, n_fleets)[[fleet_index]]
    }
    julia_estimate_distribution(family)
  }

  report_se_vector <- function(name, n_values) {
    if (is.null(report_standard_errors) || is.null(report_standard_errors[[name]])) {
      return(rep(NA_real_, n_values))
    }
    as_julia_backend_numeric(report_standard_errors[[name]])
  }
  report_se_matrix <- function(name, n_rows, n_columns, flatten = FALSE) {
    if (is.null(report_standard_errors) || is.null(report_standard_errors[[name]])) {
      values <- matrix(NA_real_, nrow = n_rows, ncol = n_columns)
    } else {
      values <- as.matrix(report_standard_errors[[name]])
    }
    if (flatten) {
      as.numeric(t(values))
    } else {
      values
    }
  }
  report_se_array <- function(name, dimensions) {
    if (is.null(report_standard_errors) || is.null(report_standard_errors[[name]])) {
      return(array(NA_real_, dim = dimensions))
    }
    as.array(report_standard_errors[[name]])
  }
  report_se_fleet_matrix <- function(name, dimensions, fleet_index, length_bins = FALSE) {
    values <- report_se_array(name, dimensions)
    fleet_values <- matrix(values[, , fleet_index], nrow = dimensions[[1]])
    if (length_bins) {
      fleet_values <- fleet_values[
        , julia_fleet_length_indices(data, fleet_index), drop = FALSE
      ]
    }
    as.numeric(t(fleet_values))
  }

  parameter_rows <- flatten_julia_parameter_rows(
    parameter_info = parameter_info |>
      dplyr::arrange(match(.data$fleet, .env$fleet_names)),
    estimates = estimates[names(julia_input[["parameters"]])],
    standard_errors = standard_errors
  )
  if (!isTRUE(model_config[["recruitment_process_active"]])) {
    parameter_rows <- parameter_rows |>
      dplyr::filter(!(.data$module_name == "Recruitment" & .data$label == "log_sd"))
  }

  output <- list(
    parameter_rows,
    make_julia_matrix_estimate_rows(
      label = "numbers_at_age",
      matrix_values = matrix(
        report[["numbers_at_age"]][[1]],
        nrow = n_report_years,
        byrow = TRUE
      ),
      uncertainty = report_se_matrix(
        "numbers_at_age",
        n_report_years,
        n_ages,
        flatten = TRUE
      )
    ),
    make_julia_vector_estimate_rows(
      label = "biomass",
      vector_values = report[["biomass"]][[1]],
      uncertainty = report_se_vector("biomass", n_report_years)
    ),
    make_julia_vector_estimate_rows(
      label = "spawning_biomass",
      vector_values = report[["spawning_biomass"]][[1]],
      uncertainty = report_se_vector("spawning_biomass", n_report_years)
    ),
    make_julia_vector_estimate_rows(
      label = "expected_recruitment",
      vector_values = report[["expected_recruitment"]][[1]],
      uncertainty = report_se_vector("expected_recruitment", n_report_years)
    ),
    make_julia_matrix_estimate_rows(
      label = "mortality_F",
      matrix_values = matrix(
        report[["mortality_F"]][[1]],
        nrow = n_years,
        byrow = TRUE
      ),
      uncertainty = report_se_matrix(
        "mortality_F",
        n_years,
        n_ages,
        flatten = TRUE
      )
    ),
    make_julia_matrix_estimate_rows(
      label = "mortality_M",
      matrix_values = matrix(
        report[["mortality_M"]][[1]],
        nrow = n_years,
        byrow = TRUE
      ),
      uncertainty = report_se_matrix(
        "mortality_M",
        n_years,
        n_ages,
        flatten = TRUE
      )
    ),
    make_julia_matrix_estimate_rows(
      label = "mortality_Z",
      matrix_values = matrix(
        report[["mortality_Z"]][[1]],
        nrow = n_years,
        byrow = TRUE
      ),
      uncertainty = report_se_matrix(
        "mortality_Z",
        n_years,
        n_ages,
        flatten = TRUE
      )
    ),
    make_julia_matrix_estimate_rows(
      label = "proportion_mature_at_age",
      matrix_values = matrix(
        report[["proportion_mature_at_age"]][[1]],
        nrow = n_report_years,
        byrow = TRUE
      ),
      uncertainty = report_se_matrix(
        "proportion_mature_at_age",
        n_report_years,
        n_ages,
        flatten = TRUE
      )
    ),
    make_julia_matrix_estimate_rows(
      label = "weight_at_age",
      matrix_values = matrix(
        report[["weight_at_age"]][[1]],
        nrow = n_report_years,
        byrow = TRUE
      ),
      module_name = "Growth",
      estimation_type = if (identical(model_config[["growth_model_type"]], "EWAA")) {
        "constant"
      } else {
        "derived_quantity"
      }
    ),
    make_julia_matrix_estimate_rows(
      label = "sum_selectivity",
      matrix_values = matrix(
        report[["sum_selectivity"]][[1]],
        nrow = n_years,
        byrow = TRUE
      ),
      uncertainty = report_se_matrix(
        "sum_selectivity",
        n_years,
        n_ages,
        flatten = TRUE
      )
    ),
    make_julia_vector_estimate_rows(
      label = "total_catch_numbers",
      vector_values = report[["total_catch_numbers"]][[1]],
      uncertainty = report_se_vector("total_catch_numbers", n_years)
    ),
    make_julia_vector_estimate_rows(
      label = "total_catch_weight",
      vector_values = report[["total_catch_weight"]][[1]],
      uncertainty = report_se_vector("total_catch_weight", n_years)
    )
  )
  if (!is.null(report[["unfished_numbers_at_age"]])) {
    output[[length(output) + 1]] <- make_julia_matrix_estimate_rows(
      label = "unfished_numbers_at_age",
      matrix_values = matrix(
        report[["unfished_numbers_at_age"]][[1]],
        nrow = n_report_years,
        byrow = TRUE
      ),
      uncertainty = report_se_matrix(
        "unfished_numbers_at_age",
        n_report_years,
        n_ages,
        flatten = TRUE
      )
    )
  }
  for (label in c(
    "unfished_biomass",
    "unfished_spawning_biomass",
    "spawning_biomass_ratio"
  )) {
    if (!is.null(report[[label]])) {
      output[[length(output) + 1]] <- make_julia_vector_estimate_rows(
        label = label,
        vector_values = report[[label]][[1]],
        uncertainty = report_se_vector(label, n_report_years)
      )
    }
  }
  for (growth_label in c("mean_length_at_age", "sd_length_at_age")) {
    if (!is.null(report[[growth_label]])) {
      output[[length(output) + 1]] <- make_julia_matrix_estimate_rows(
        label = growth_label,
        matrix_values = matrix(
          report[[growth_label]][[1]],
          nrow = n_years,
          byrow = TRUE
        ),
        uncertainty = report_se_matrix(
          growth_label,
          n_years,
          n_ages,
          flatten = TRUE
        )
      )
    }
  }

  for (fleet_index in seq_along(fleet_names)) {
    fleet_name <- fleet_names[[fleet_index]]
    if (!is.null(data[["observed_catch"]])) {
      output[[length(output) + 1]] <- make_julia_matrix_estimate_rows(
        label = "catch_numbers_at_age",
        matrix_values = report[["catch_numbers_at_age_by_fleet"]][[1]][, , fleet_index],
        module_name = "Fleet",
        module_id = as.integer(fleet_index),
        fleet = fleet_name,
        uncertainty = report_se_fleet_matrix(
          "catch_numbers_at_age_by_fleet",
          c(n_years, n_ages, n_fleets),
          fleet_index
        )
      )
      output[[length(output) + 1]] <- make_julia_vector_estimate_rows(
        label = "catch_expected",
        vector_values = report[["catch_expected_by_fleet"]][[1]][, fleet_index],
        module_name = "Fleet",
        module_id = as.integer(fleet_index),
        fleet = fleet_name,
        distribution = fleet_distribution("catch", fleet_index),
        observed_values = if (any(raw_data$type == "catch" & raw_data$fleet == fleet_name)) {
          data[["observed_catch"]][, fleet_index]
        } else {
          NULL
        },
        uncertainty = report_se_matrix(
          "catch_expected_by_fleet",
          n_years,
          n_fleets
        )[, fleet_index]
      )
    }

    if (!is.null(data[["observed_index"]])) {
      output[[length(output) + 1]] <- make_julia_vector_estimate_rows(
        label = "index_expected",
        vector_values = report[["index_expected_by_fleet"]][[1]][, fleet_index],
        module_name = "Fleet",
        module_id = as.integer(fleet_index),
        fleet = fleet_name,
        distribution = fleet_distribution("index", fleet_index),
        observed_values = if (any(raw_data$type == "index" & raw_data$fleet == fleet_name)) {
          data[["observed_index"]][, fleet_index]
        } else {
          NULL
        },
        uncertainty = report_se_matrix(
          "index_expected_by_fleet",
          n_years,
          n_fleets
        )[, fleet_index]
      )
    }

    for (data_type in c("catch", "index")) {
      label <- paste0("log_", data_type, "_expected")
      if (!is.null(report[[label]])) {
        values <- report[[label]][[fleet_index]]
        output[[length(output) + 1L]] <- make_julia_vector_estimate_rows(
          label = label,
          vector_values = dplyr::if_else(is.finite(values), values, -999),
          module_name = "Fleet",
          module_id = as.integer(fleet_index),
          fleet = fleet_name,
          uncertainty = report_se_matrix(
            paste0(label, "_by_fleet"), n_years, n_fleets
          )[, fleet_index]
        )
      }
    }

    for (label in c("catch_numbers", "index_numbers", "catch_weight", "index_weight")) {
      if (!is.null(report[[label]])) {
        output[[length(output) + 1L]] <- make_julia_vector_estimate_rows(
          label = label,
          vector_values = report[[label]][[fleet_index]],
          module_name = "Fleet",
          module_id = as.integer(fleet_index),
          fleet = fleet_name,
          uncertainty = report_se_matrix(
            paste0(label, "_by_fleet"), n_years, n_fleets
          )[, fleet_index]
        )
      }
    }
    for (label in c(
      "index_numbers_at_age", "catch_weight_at_age", "index_weight_at_age",
      "catch_numbers_at_length", "index_numbers_at_length",
      "agecomp_proportion", "lengthcomp_proportion"
    )) {
      if (is.null(report[[label]]) || length(report[[label]][[fleet_index]]) == 0L) {
        next
      }
      values <- matrix(report[[label]][[fleet_index]], nrow = n_years, byrow = TRUE)
      is_length_report <- grepl("_at_length$|^lengthcomp_", label)
      se_label <- if (label %in% c("agecomp_proportion", "lengthcomp_proportion")) {
        label
      } else {
        paste0(label, "_by_fleet")
      }
      output[[length(output) + 1L]] <- make_julia_matrix_estimate_rows(
        label = label,
        matrix_values = values,
        module_name = "Fleet",
        module_id = as.integer(fleet_index),
        fleet = fleet_name,
        length_values = if (is_length_report) {
          data[["lengths"]][julia_fleet_length_indices(data, fleet_index)]
        } else {
          NULL
        },
        uncertainty = report_se_fleet_matrix(
          se_label, c(n_years, if (is_length_report) n_lengths else ncol(values), n_fleets),
          fleet_index, length_bins = is_length_report
        )
      )
    }

    if (!is.null(report[["agecomp_expected_by_fleet"]])) {
      has_observations <- !is.null(data[["observed_age_comp"]]) &&
        any(raw_data$type == "age_comp" & raw_data$fleet == fleet_name)
      output[[length(output) + 1]] <- make_julia_matrix_estimate_rows(
        label = "agecomp_expected",
        matrix_values = report[["agecomp_expected_by_fleet"]][[1]][, , fleet_index],
        module_name = "Fleet",
        module_id = as.integer(fleet_index),
        fleet = fleet_name,
        distribution = if (has_observations) "multinomial" else NA_character_,
        observed_matrix = if (has_observations) data[["observed_age_comp"]][, , fleet_index] else NULL,
        row_log_likelihood = if (has_observations) composition_log_likelihood("agecomp", fleet_index) else NULL,
        uncertainty = report_se_fleet_matrix(
          "agecomp_expected",
          c(n_years, n_ages, n_fleets),
          fleet_index
        )
      )
    }

    fleet_length_indices <- julia_fleet_length_indices(data, fleet_index)
    if (!is.null(report[["lengthcomp_expected_by_fleet"]]) && length(fleet_length_indices) > 0L) {
      has_observations <- !is.null(data[["observed_length_comp"]]) &&
        any(raw_data$type == "length_comp" & raw_data$fleet == fleet_name)
      output[[length(output) + 1]] <- make_julia_matrix_estimate_rows(
        label = "lengthcomp_expected",
        matrix_values = matrix(
          report[["lengthcomp_expected_by_fleet"]][[1]][
            , fleet_length_indices, fleet_index, drop = FALSE
          ], nrow = n_years
        ),
        module_name = "Fleet",
        module_id = as.integer(fleet_index),
        fleet = fleet_name,
        distribution = if (has_observations) "multinomial" else NA_character_,
        length_values = data[["lengths"]][fleet_length_indices],
        observed_matrix = if (has_observations) {
          matrix(data[["observed_length_comp"]][
            , fleet_length_indices, fleet_index, drop = FALSE
          ], nrow = n_years)
        } else {
          NULL
        },
        row_log_likelihood = if (has_observations) composition_log_likelihood("lengthcomp", fleet_index) else NULL,
        uncertainty = report_se_fleet_matrix(
          "lengthcomp_expected",
          c(n_years, n_lengths, n_fleets),
          fleet_index, length_bins = TRUE
        )
      )
    }
  }

  component_labels <- report[["nll_component_labels"]]
  if (length(component_labels) > 0L) {
    component_values <- report[["nll_components"]]
    component_fleets <- report[["nll_component_fleets"]]
    if (length(component_values) != length(component_labels) ||
      length(component_fleets) != length(component_labels)) {
      cli::cli_abort("Likelihood component values, labels and fleets must have matching lengths.")
    }
    output[[length(output) + 1L]] <- tibble::tibble(
      module_name = "Likelihood",
      label = component_labels,
      fleet = dplyr::na_if(component_fleets, ""),
      type = "likelihood",
      type_id = seq_along(component_values),
      estimation_type = "likelihood",
      input_type = "likelihood",
      estimated = component_values,
      lpdf = -component_values,
      likelihood = exp(-component_values)
    )
  }
  dplyr::bind_rows(output) |>
    dplyr::mutate(
      module_id = dplyr::if_else(
        .data$module_name %in% c("Fleet", "Selectivity"),
        match(.data$fleet, fleet_names),
        .data$module_id
      ),
      age = dplyr::if_else(
        !is.na(.data$age_i) & !grepl("_at_length$|^lengthcomp_", .data$label),
        data[["ages"]][.data$age_i],
        .data$age
      ),
      length = dplyr::if_else(
        !is.na(.data$age_i) & grepl("_at_length$|^lengthcomp_", .data$label),
        data[["lengths"]][.data$age_i],
        .data$length
      ),
      log_like_cv = NA_real_
    ) |>
    dplyr::select(
      "module_name", "module_id", "module_type", "label", "type", "type_id",
      "parameter_id", "fleet", "year_i", "age", "length",
      "input", "estimated", "expected", "observed",
      "estimation_type", "uncertainty", "distribution", "input_type",
      "lpdf", "likelihood", "log_sd", "log_like_cv", "gradient"
    )
}

build_julia_backend_sdreport <- function(input, fit_result) {
  julia_input <- attr(input, "julia_input")
  model_config <- attr(input, "julia_model_config")
  parameters <- fit_result[["estimates"]][names(julia_input[["parameters"]])]
  parameter_values <- purrr::flatten_dbl(parameters)
  fixed_mask <- as.logical(model_config[["fixed_parameter_mask"]])
  random_mask <- as.logical(model_config[["random_parameter_mask"]])
  fixed_indices <- which(fixed_mask)
  random_indices <- which(random_mask)
  parameter_names <- names(parameter_values)
  if (is.null(parameter_names) || length(parameter_names) != length(parameter_values)) {
    parameter_names <- paste0("parameter_", seq_along(parameter_values))
  }
  covariance <- as.matrix(fit_result[["covariance"]])
  dimnames(covariance) <- list(parameter_names, parameter_names)
  fixed_covariance <- covariance[fixed_indices, fixed_indices, drop = FALSE]
  random_covariance <- covariance[random_indices, random_indices, drop = FALSE]
  fixed_parameters <- stats::setNames(
    as.numeric(fit_result[["fixed_parameters"]]),
    parameter_names[fixed_indices]
  )
  random_parameters <- stats::setNames(
    parameter_values[random_indices],
    parameter_names[random_indices]
  )
  report_values <- as.numeric(fit_result[["report_values"]])
  report_sd <- fit_result[["report_standard_errors_flat"]]
  report_sd <- if (is.null(report_sd)) {
    rep(NA_real_, length(report_values))
  } else {
    as.numeric(report_sd)
  }
  report_names <- as.character(fit_result[["report_value_names"]])
  if (length(report_names) == length(report_values)) {
    names(report_values) <- report_names
    names(report_sd) <- report_names
  }

  structure(
    list(
      value = report_values,
      sd = report_sd,
      cov = fit_result[["report_covariance"]] %||% NA_real_,
      par.fixed = fixed_parameters,
      cov.fixed = fixed_covariance,
      par.random = random_parameters,
      cov.random = random_covariance,
      diag.cov.random = diag(random_covariance),
      pdHess = isTRUE(fit_result[["pd_hessian"]]),
      uncertainty_status = fit_result[["uncertainty_status"]],
      unbiased = list(value = NULL, sd = NULL)
    ),
    class = c("FIMSSdreport", "sdreport")
  )
}

build_julia_backend_obj <- function(parameters, report, fit_result,
                                    julia_input, model_config) {
  parameters <- parameters[names(julia_input[["parameters"]])]
  parameter_vector <- purrr::flatten_dbl(parameters)
  fixed_indices <- which(as.logical(model_config[["fixed_parameter_mask"]]))
  random_indices <- which(as.logical(model_config[["random_parameter_mask"]]))
  fixed_parameters <- parameter_vector[fixed_indices]
  gradient_vector <- if (!is.null(fit_result[["fixed_gradient"]])) {
    as.numeric(fit_result[["fixed_gradient"]])
  } else if (!is.null(fit_result[["gradient"]])) {
    as.numeric(fit_result[["gradient"]])[fixed_indices]
  } else {
    rep(NA_real_, length(fixed_parameters))
  }
  validate_parameters <- function(par) {
    if (!is.numeric(par) || length(par) != length(fixed_parameters) ||
      any(!is.finite(par))) {
      cli::cli_abort("Objective parameters must be finite numeric values matching the fixed-effect count.")
    }
    as.numeric(par)
  }
  evaluate <- function(par, derivative_order) {
    par <- validate_parameters(par)
    evaluate_julia_fixed_objective(
      julia_input, model_config, par, derivative_order
    )
  }
  objective_function <- function(par = fixed_parameters) {
    par <- validate_parameters(par)
    if (identical(par, as.numeric(fixed_parameters)) &&
      !(identical(fit_result[["convergence_code"]], "not_optimized") &&
        length(random_indices) > 0L)) {
      return(as.numeric(fit_result[["nll"]]))
    }
    as.numeric(evaluate(par, 0L))
  }
  gradient_function <- function(par = fixed_parameters) {
    par <- validate_parameters(par)
    if (identical(par, as.numeric(fixed_parameters)) &&
      all(is.finite(gradient_vector))) {
      return(gradient_vector)
    }
    as.numeric(evaluate(par, 1L))
  }
  hessian_function <- function(par = fixed_parameters) {
    par <- validate_parameters(par)
    if (identical(par, as.numeric(fixed_parameters)) &&
      !is.null(fit_result[["fixed_hessian"]]) &&
      (length(random_indices) == 0L || isTRUE(model_config[["compute_standard_errors"]]))) {
      return(as.matrix(fit_result[["fixed_hessian"]]))
    }
    as.matrix(evaluate(par, 2L))
  }
  report_function <- function(par = fixed_parameters) {
    par <- validate_parameters(par)
    if (identical(par, as.numeric(fixed_parameters))) {
      return(report)
    }
    evaluated <- evaluate(par, 3L)
    report_input <- julia_input
    report_input[["parameters"]] <- evaluated[["estimates"]]
    build_julia_backend_report(report_input, evaluated)
  }
  par_list_function <- function(...) {
    list(
      p = fixed_parameters, re = parameter_vector[random_indices]
    )
  }
  joint_hessian_function <- function(random = FALSE) {
    joint_hessian <- fit_result[["hessian"]]
    if (is.null(joint_hessian) ||
      identical(fit_result[["convergence_code"]], "not_optimized")) {
      cli::cli_abort("A fitted model is required to inspect the joint Hessian.")
    }
    indices <- if (isTRUE(random)) random_indices else c(fixed_indices, random_indices)
    as.matrix(joint_hessian)[indices, indices, drop = FALSE]
  }

  list(
    par = fixed_parameters,
    fn = objective_function,
    gr = gradient_function,
    he = hessian_function,
    hessian = hessian_function,
    method = "JuliaCall",
    retape = function(...) NULL,
    env = list(
      last.par.best = parameter_vector,
      parameters = par_list_function(),
      parList = par_list_function,
      random = random_indices,
      spHess = joint_hessian_function
    ),
    report = report_function,
    simulate = function(par = fixed_parameters, complete = FALSE) {
      par <- validate_parameters(par)
      evaluated <- evaluate(par, 3L)
      simulate_julia_observations(julia_input[["data"]], model_config, evaluated[["report"]], complete)
    }
  )
}

# Constructors ----

#' Class constructors for class `FIMSFit` and associated child classes
#'
#' Create an object with the class of `FIMSFit` after running a FIMS model. This
#' is typically done within [fit_fims()] but it can be create manually by the
#' user if they have used their own bespoke code to fit a FIMS model.
#'
#' @inheritParams fit_fims
#' @param obj A backend objective object returned by [fit_fims()].
#' @param opt An object returned from an optimizer, typically from
#'   [stats::nlminb()] or the Julia backend.
#' @param sdreport An object containing uncertainty estimates returned by the
#'   backend.
#' @param run_time A vector of at least length one, where all entries are of the
#'   `timediff` class and at least one is named "time_total". This information
#'   is available in [fit_fims()] and added to this argument internally but if
#'   you are a more advanced user you can calculate the time it took to run your model
#'   by subtracting two [Sys.time()] objects.
#' @param version The version of FIMS that was used to optimize the model. If
#'   [fit_fims()] was not used to optimize the model, then the default is to
#'   use the current version of the package that is loaded.
#'
#' @return
#' An object with an S4 class of `FIMSFit` is returned. The object will have the
#' following slots:
#'   \describe{
#'     \item{\code{input}:}{
#'       A list containing the model setup in the same form it was passed.
#'     }
#'     \item{\code{obj}:}{
#'       The backend objective object in the same form it was passed.
#'     }
#'     \item{\code{opt}:}{
#'       A list containing the optimized model in the same form it was passed.
#'     }
#'     \item{\code{max_gradient}:}{
#'       The maximum gradient found when optimizing the model. The default is
#'       `NA`, which means that the model was not optimized.
#'     }
#'     \item{\code{report}:}{
#'       A list containing the model report from `obj[["report"]]()`.
#'     }
#'     \item{\code{sdreport}:}{
#'       An object with the `sdreport` class containing the output from
#'       The backend uncertainty report.
#'     }
#'     \item{\code{run_time}:}{
#'       The length of time it took to run the model if it was optimized.
#'     }
#'     \item{\code{version}:}{
#'       The package version of FIMS used to fit the model or at least the
#'       version used to create this output, which will not always be the same
#'       if you are running this function yourself.
#'     }
#'     \item{\code{model_output}:}{
#'       The FIMS model output as a JSON string.
#'     }
#'   }
#' @keywords fit_fims
#' @export
FIMSFit <- function(
  input,
  obj,
  opt = list(),
  sdreport = list(),
  run_time = c("time_total" = as.difftime(0, units = "secs")),
  version = utils::packageVersion("FIMS")
) {
  if (is_julia_backend_input(input)) {
    optimized_parameters <- if (length(opt) > 0 && !is.null(opt[["par"]])) {
      opt[["par"]]
    } else {
      obj[["par"]]
    }
    fixed_effect_count <- as.integer(
      input[["julia_fixed_parameter_count"]] %||% length(optimized_parameters)
    )
    gradient_vector <- if (length(opt) > 0 && !is.null(obj[["gr"]])) {
      as.numeric(obj[["gr"]](optimized_parameters))
    } else {
      rep(NA_real_, fixed_effect_count)
    }
    max_gradient <- if (length(gradient_vector) > 0 && any(is.finite(gradient_vector))) {
      max(abs(gradient_vector), na.rm = TRUE)
    } else {
      NA_real_
    }
    if (is.null(input[["julia_estimates"]])) {
      input[["julia_estimates"]] <- tibble::tibble()
    }

    return(methods::new(
      "FIMSFit",
      input = input,
      obj = obj,
      opt = opt,
      max_gradient = max_gradient,
      gradient = gradient_vector,
      report = obj[["report"]](),
      sdreport = sdreport,
      number_of_parameters = c(
        fixed_effects = fixed_effect_count,
        random_effects = as.integer(input[["julia_random_parameter_count"]] %||% 0L)
      ),
      run_time = run_time,
      version = version,
      model_output = as.character(
        jsonlite::toJSON(list(backend = "julia", estimates = input[["julia_estimates"]], report = obj[["report"]]()), auto_unbox = TRUE, na = "null", digits = NA)
      )
    ))
  }

  cli::cli_abort(
    "FIMSFit requires Julia input from initialize_fims(); native model objects are no longer supported."
  )
}

#' Fit a FIMS model (BETA)
#'
#' @param input Input list as returned by [initialize_fims()].
#' @param get_sd A boolean specifying whether parameter and derived-quantity
#'   standard errors should be calculated.
#' @param save_sd A logical, with the default `TRUE`, indicating whether the
#'   uncertainty report is retained in the output. If `FALSE`, the `sdreport`
#'   slot will be empty. For Julia fits, uncertainty values in `estimates` are
#'   retained.
#' @param number_of_loops A non-negative integer specifying the number of
#'   iterations of the optimizer that will be performed to improve the
#'   gradient. The default is three, leading to four total optimization steps.
#' @param optimize Optimize (TRUE, default) or (FALSE) build and return
#'   a list containing the obj and report slot.
#' @param number_of_newton_steps The number of Newton steps using the inverse
#'   Hessian to do after optimization. Not yet implemented.
#' @param control A list with `eval.max = 10000`, `iter.max = 10000`, and
#'   `trace = 0` by default. These settings are mapped to Julia's optimizer.
#'   Other control fields are rejected explicitly.
#' @param filename Character string giving a file name to save the fitted
#'   object as an RDS object. Defaults to 'fit.RDS', and a value of NULL
#'   indicates not to save it. If specified, it must end in .RDS. The file is
#'   written to folder given by `input[["path"]]`. Not yet implemented.
#' @param getReportCovariance A logical, with the default `FALSE`. Standard
#'   errors of all parameters and derived quantities are calculated either way.
#'   If `TRUE`, the full covariance matrix of the derived quantities is also
#'   calculated and stored as `cov` in the `sdreport`; it grows with the square
#'   of the number of derived quantities and can use several GB of memory. If
#'   `FALSE`, `cov` is `NA`.
#' @return
#' An object of class `FIMSFit` is returned, where the structure is the same
#' regardless if `optimize = TRUE` or not. Uncertainty information is only
#' included in the `estimates` slot if `get_sd = TRUE`.
#' @seealso
#' * [FIMSFit()]
#' @details This function is a beta version still and subject to change
#'   without warning.
#' @keywords fit_fims
#' @export
fit_fims <- function(input,
                     get_sd = TRUE,
                     save_sd = TRUE,
                     number_of_loops = 3,
                     optimize = TRUE,
                     number_of_newton_steps = 0,
                     control = list(
                       eval.max = 10000,
                       iter.max = 10000,
                       trace = 0
                     ),
                     filename = NULL,
                     getReportCovariance = FALSE) {
  if (number_of_newton_steps > 0) {
    cli::cli_abort(c(
      "x" = "Newton steps are not implemented yet.",
      "i" = "Use {.code number_of_newton_steps = 0}. To improve the gradient, increase {.arg number_of_loops} instead."
    ))
  }
  if (length(number_of_loops) != 1L ||
    !is.numeric(number_of_loops) ||
    !is.finite(number_of_loops) ||
    number_of_loops < 0 ||
    number_of_loops > .Machine$integer.max ||
    number_of_loops != as.integer(number_of_loops)) {
    cli::cli_abort("number_of_loops must be a non-negative integer.")
  }
  if (is_julia_backend_input(input)) {
    if (!initialize_julia_backend()) {
      cli::cli_abort(c(
        "Julia backend initialization failed before fitting.",
        "i" = "Julia startup is disabled by {.code options(FIMS.disable_julia = TRUE)}; unset this option before fitting."
      ))
    }

    julia_input <- attr(input, "julia_input")
    julia_model_config <- attr(input, "julia_model_config")
    if (!is.list(control)) {
      cli::cli_abort("{.arg control} must be a list for the Julia backend.")
    }
    if (length(control) > 0L &&
      (is.null(names(control)) || anyNA(names(control)) ||
        any(names(control) == "") || anyDuplicated(names(control)) > 0L)) {
      cli::cli_abort("{.arg control} must have unique, non-empty names for the Julia backend.")
    }
    unsupported_control <- setdiff(
      names(control),
      c("eval.max", "iter.max", "trace")
    )
    if (length(unsupported_control) > 0L) {
      cli::cli_abort(
        "Julia backend does not support optimizer control fields: {toString(unsupported_control)}."
      )
    }
    optimizer_eval_max <- control[["eval.max"]] %||% 10000
    optimizer_iter_max <- control[["iter.max"]] %||% 10000
    optimizer_trace <- control[["trace"]] %||% 0
    if (length(optimizer_eval_max) != 1L ||
      !is.numeric(optimizer_eval_max) ||
      !is.finite(optimizer_eval_max) ||
      optimizer_eval_max < 1 ||
      optimizer_eval_max > .Machine$integer.max ||
      optimizer_eval_max != as.integer(optimizer_eval_max)) {
      cli::cli_abort("{.field control$eval.max} must be a positive integer for the Julia backend.")
    }
    if (length(optimizer_iter_max) != 1L ||
      !is.numeric(optimizer_iter_max) ||
      !is.finite(optimizer_iter_max) ||
      optimizer_iter_max < 1 ||
      optimizer_iter_max > .Machine$integer.max ||
      optimizer_iter_max != as.integer(optimizer_iter_max)) {
      cli::cli_abort("{.field control$iter.max} must be a positive integer for the Julia backend.")
    }
    if (length(optimizer_trace) != 1L ||
      !is.numeric(optimizer_trace) ||
      !is.finite(optimizer_trace) ||
      optimizer_trace < 0) {
      cli::cli_abort("{.field control$trace} must be a non-negative number for the Julia backend.")
    }
    if (!is_fims_verbose()) {
      optimizer_trace <- 0
    }
    julia_model_config[["optimizer_max_evaluations"]] <-
      as.integer(optimizer_eval_max)
    julia_model_config[["optimizer_max_iterations"]] <-
      as.integer(optimizer_iter_max)
    julia_model_config[["optimizer_trace"]] <-
      optimizer_trace > 0
    julia_model_config[["optimizer_restarts"]] <-
      as.integer(number_of_loops)
    julia_model_config[["compute_standard_errors"]] <- isTRUE(get_sd)
    julia_model_config[["compute_report_covariance"]] <-
      isTRUE(get_sd) && isTRUE(getReportCovariance)
    assign_julia_backend_input(julia_input)

    t0 <- Sys.time()
    fit_result <- if (optimize) {
      fit_julia_backend_model(
        julia_input = julia_input,
        model_config = julia_model_config
      )
    } else {
      evaluated <- evaluate_julia_backend_model(
        julia_input = julia_input,
        model_config = julia_model_config
      )
      parameter_template <- julia_input[["parameters"]]
      list(
        estimates = parameter_template,
        standard_errors = purrr::map(parameter_template, \(x) rep(NA_real_, length(as_julia_backend_numeric(x)))),
        gradient = rep(NA_real_, length(purrr::flatten_dbl(parameter_template))),
        fixed_gradient = rep(NA_real_, sum(julia_model_config[["fixed_parameter_mask"]])),
        fixed_effect_count = sum(julia_model_config[["fixed_parameter_mask"]]),
        random_effect_count = sum(julia_model_config[["random_parameter_mask"]]),
        hessian = diag(length(purrr::flatten_dbl(parameter_template))),
        nll = evaluated[["nll"]],
        report = evaluated[["report"]],
        convergence = TRUE,
        convergence_code = "not_optimized",
        iterations = 0L
      )
    }
    time_optimization <- Sys.time() - t0

    report_input <- julia_input
    report_input[["parameters"]] <- fit_result[["estimates"]]
    report <- build_julia_backend_report(
      julia_input = report_input,
      fit_result = fit_result
    )
    input[["julia_estimates"]] <- build_julia_backend_estimates(
      input = input,
      fit_result = fit_result,
      report = report
    )

    optimized_parameters <- if (!is.null(fit_result[["fixed_parameters"]])) {
      as.numeric(fit_result[["fixed_parameters"]])
    } else {
      purrr::flatten_dbl(fit_result[["estimates"]])
    }
    input[["julia_fixed_parameter_count"]] <-
      fit_result[["fixed_effect_count"]] %||% length(optimized_parameters)
    input[["julia_random_parameter_count"]] <-
      fit_result[["random_effect_count"]] %||% 0L

    obj <- build_julia_backend_obj(
      parameters = if (!is.null(fit_result[["estimates"]])) fit_result[["estimates"]] else julia_input[["parameters"]],
      report = report,
      fit_result = fit_result,
      julia_input = julia_input,
      model_config = julia_model_config
    )

    run_time <- c(
      time_optimization = time_optimization,
      time_sdreport = as.difftime(0, units = "secs"),
      time_total = Sys.time() - t0
    )
    sdreport <- if (optimize && get_sd && save_sd) {
      build_julia_backend_sdreport(input, fit_result)
    } else {
      list()
    }
    fit <- FIMSFit(
      input = input,
      obj = obj,
      opt = if (optimize) {
        list(
          par = optimized_parameters,
          fixed_effect_count = input[["julia_fixed_parameter_count"]],
          random_effect_count = input[["julia_random_parameter_count"]],
          objective = as.numeric(fit_result[["nll"]]),
          convergence = if (isTRUE(fit_result[["convergence"]])) 0L else 1L,
          message = fit_result[["convergence_code"]]
        )
      } else {
        list()
      },
      sdreport = sdreport,
      run_time = run_time
    )
    if (optimize) {
      if (is.finite(get_max_gradient(fit))) {
        check_mle_convergence(
          input, obj, get_opt(fit), get_max_gradient(fit),
          gradient = get_gradient(fit),
          parameter_names = names(sdreport[["par.fixed"]])
        )
      } else if (!isTRUE(fit_result[["convergence"]])) {
        cli::cli_warn(
          "Optimization failed convergence checks: {fit_result[['convergence_code']]}. Results are for diagnostics only."
        )
      }
      if (length(sdreport) > 0L && sum(get_number_of_parameters(fit)) > 0L) {
        check_sdreport_convergence(
          input, obj, get_opt(fit), sdreport,
          parameter_names = names(sdreport[["par.fixed"]]),
          random_effects_names = names(sdreport[["par.random"]])
        )
      }
      print(fit)
    }
    return(fit)
  }

  cli::cli_abort("fit_fims requires Julia input from initialize_fims(); native model objects are no longer supported.")
}

# we create an as.list method for this new FIMSFit
methods::setMethod("as.list", signature(x = "FIMSFit"), function(x) {
  mapply(
    function(y) {
      # apply as.list if the slot is again an user-defined object
      # therefore, as.list gets applied recursively
      if (inherits(slot(x, y), "FIMSFit")) {
        as.list(slot(x, y))
      } else {
        # otherwise just return the slot
        slot(x, y)
      }
    },
    slotNames(class(x)),
    SIMPLIFY = FALSE
  )
})

# Helper function used within fit_fims
try_nlminb <- function(object, control_list, starting_values) {
  optimized <- tryCatch(
    {
      with(
        object,
        nlminb(
          start = starting_values,
          objective = fn,
          gradient = gr,
          control = control_list
        )
      )
    },
    error = function(e) {
      cli::cli_rule(left = "{.fun stats::nlminb} failure details")
      NULL
    }
  )

  # Handle soft failures where nlminb returns an object but the objective
  # value is not finite (e.g., Inf or NaN). In such cases, convergence and
  # message fields may be unreliable, so treat this as a failure and trigger
  # the fallback logic by setting opt to NULL.
  if (!is.null(optimized) && !is.finite(optimized[["objective"]])) {
    cli::cli_warn(c(
      "x" = "Optimization with {.fun stats::nlminb} returned a non-finite
      objective value."
    ))
    return(NULL)
  }

  return(optimized)
}

return_failed_nlminb <- function(object) {
  failed_nlminb_message <- c(
    "x" = "{.fun fit_fims} did not lead to a converged model.",
    "i" = "The resulting coefficients, probability values, or predictions are
    not accurate or stable and should not be used for management.",
    "i" = "A {.cls FIMSFit} object containing partial results is returned.",
    "i" = "Type the name of the variable you assigned it (e.g.,
           {.code fit <- ...}) to inspect the model inputs and configuration.
           Additionally, try running {.code FIMS::fit_fims(optimize = FALSE)}
           and inspecting the output through {.code get_report(fit)} or by
           viewing the tabular output from {.code View(get_estimates(fit))}."
  )
  cli::cli_warn(message = failed_nlminb_message)
  # Construct a fallback optimizer result with consistent structure, i.e.,
  # convergence = 1L indicates non-convergence
  return(list(
    run_time = c(
      time_optimization = as.difftime(0, units = "secs"),
      time_sdreport = as.difftime(0, units = "secs"),
      time_total = as.difftime(0, units = "secs")
    ),
    opt = list(
      par = object[["par"]],
      objective = NA_real_,
      convergence = 1L,
      message = "Optimization failed"
    )
  ))
}
