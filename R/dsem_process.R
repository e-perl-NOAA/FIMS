# Dynamic structural equation model (DSEM) process built on the
# `fims_gmrf_spec` seam in gmrf_utils.R. The likelihood mirrors
# dsem::dsem() (dsem >= 3.0.0) and only uses exported dsem functions.



#' Build plain-data structures for a DSEM
#'
#' Compiles the SEM path model, data matrix, observation families, and RAM
#' specification into plain-data matrices and index vectors.
#'
#' @param sem Character string defining SEM paths.
#' @param data Matrix of observations (or NA for latent states) with one row per
#'   time step and one named column per variable.
#' @param times Numeric vector of time steps corresponding to the rows of
#'   `data`.
#' @param family Family specification for each variable (character or list of
#'   family objects).
#' @param covs Character vector of exogenous variables that receive automatic
#'   variance paths if not specified in `sem`.
#' @param gmrf_parameterization Character scalar; `"full"` parameterizes the
#'   random effects as the full state vector, while `"project"` parameterizes
#'   them as standard-normal innovations.
#' @param constant_variance Character scalar; `"conditional"`, `"marginal"`,
#'   or `"diagonal"`.
#' @param stabilize_q Logical; whether to add a small ridge to `gamma' gamma`
#'   before inversion.
#' @param call Execution environment for error reporting.
#' @return A named list containing the compiled DSEM structures.
#' @noRd
build_dsem_structures <- function(
  sem,
  data,
  times = seq_len(nrow(data)),
  family = NULL,
  covs = colnames(data),
  gmrf_parameterization = c("full", "project"),
  constant_variance = c("conditional", "marginal", "diagonal"),
  stabilize_q = FALSE,
  call = rlang::caller_env()
) {
  rlang::check_installed("dsem", version = "3.0.0")
  gmrf_parameterization <- rlang::arg_match(gmrf_parameterization)
  constant_variance <- rlang::arg_match(constant_variance)
  data <- as.matrix(data)
  variables <- colnames(data)
  if (is.null(variables) || anyDuplicated(variables) > 0) {
    cli::cli_abort(
      "{.var data} must have unique column names.",
      call = call
    )
  }
  if (length(times) != nrow(data)) {
    cli::cli_abort(
      "{.var times} must have length {nrow(data)}, not {length(times)}.",
      call = call
    )
  }

  ram <- tryCatch(
    dsem::make_dsem_ram(
      sem = sem,
      times = times,
      variables = variables,
      covs = covs,
      quiet = TRUE
    ),
    error = function(e) {
      if (grepl("must be positive", e$message) || grepl("out of bounds", e$message)) {
        cli::cli_abort(
          c(
            "The DSEM needs more time steps than its largest lag.",
            "x" = "There {?is/are} {length(times)} time step{?s}."
          ),
          call = call
        )
      } else {
        cli::cli_abort(e$message, call = call)
      }
    }
  )
  model <- as.data.frame(ram[["model"]], stringsAsFactors = FALSE) |>
    dplyr::mutate(
      dplyr::across(dplyr::everything(), as.character),
      dplyr::across(c("lag", "parameter", "direction"), as.integer),
      dplyr::across("start", \(x) suppressWarnings(as.numeric(x)))
    )
  max_lag <- max(c(0L, as.integer(model[["lag"]])))
  if (length(times) <= max_lag) {
    cli::cli_abort(
      c(
        "The DSEM needs more time steps than its largest lag.",
        "x" = "There {?is/are} {length(times)} time step{?s} and the largest
               lag is {max_lag}."
      ),
      call = call
    )
  }

  if (is.null(family)) {
    family <- "fixed"
  }
  if (inherits(family, "family") || S7::S7_inherits(family, FIMSDistribution) || is.character(family)) {
    family <- if (is.character(family)) as.list(family) else list(family)
  }
  if (!is.list(family)) {
    cli::cli_abort(
      "{.var family} must be a character vector or a list of family objects.",
      call = call
    )
  }
  if (length(family) == 1 && length(variables) > 1 && is.null(names(family))) {
    family <- rep(family, length(variables))
  }
  if (!is.null(names(family))) {
    missing_variables <- setdiff(variables, names(family))
    if (length(missing_variables) > 0) {
      cli::cli_abort(
        c(
          "{.var family} must have an element for every variable.",
          "x" = "Missing: {.val {missing_variables}}."
        ),
        call = call
      )
    }
    family <- family[variables]
  }
  if (length(family) != length(variables)) {
    cli::cli_abort(
      c(
        "{.var family} must have length 1 or {length(variables)}.",
        "i" = "It has length {length(family)}."
      ),
      call = call
    )
  }

  families <- lapply(family, get_fims_distribution)
  names(families) <- variables
  has_dispersion <- purrr::map_lgl(families, \(x) x@has_dispersion)
  n_sigma <- as.integer(has_dispersion)
  sigma_start <- cumsum(c(0L, n_sigma))[seq_along(n_sigma)] + 1L
  sigma_start[n_sigma == 0] <- NA_integer_

  is_observed <- !is.na(data)
  if (gmrf_parameterization == "project" &&
    any(is_observed[, purrr::map_chr(families, \(x) x@name) == "fixed"])) {
    cli::cli_abort(
      c(
        "{.code gmrf_parameterization = \"project\"} cannot condition on
         data for variables with a {.val fixed} family.",
        "i" = "Use {.code gmrf_parameterization = \"full\"} or a different
               family."
      ),
      call = call
    )
  }

  # Like dsem, one-headed paths start at 0.01 and two-headed paths at 1 unless
  # every path sharing the parameter's name gives a start value.
  n_beta <- max(c(0L, model[["parameter"]]))
  estimated <- model[model[["parameter"]] > 0, , drop = FALSE]
  paths_by_beta <- split(
    estimated,
    factor(estimated[["parameter"]], levels = seq_len(n_beta))
  )
  beta_start <- purrr::map_dbl(paths_by_beta, \(paths) {
    start <- mean(paths[["start"]])
    if (is.na(start)) c(0.01, 1)[max(paths[["direction"]])] else start
  })
  beta_names <- purrr::map_chr(paths_by_beta, \(paths) paths[["name"]][1])

  list(
    model = model,
    data = unname(data),
    times = as.numeric(times),
    variables = variables,
    dims = c(n_times = length(times), n_variables = length(variables)),
    dimnames = list(as.character(times), variables),
    distributions = unname(families),
    n_sigma = n_sigma,
    sigma_start = sigma_start,
    n_beta = n_beta,
    beta_start = unname(beta_start),
    beta_names = unname(beta_names),
    max_lag = max_lag,
    gmrf_parameterization = gmrf_parameterization,
    constant_variance = constant_variance,
    stabilize_q = isTRUE(stabilize_q)
  )
}

#' Generate default parameters and estimation map for a DSEM
#'
#' Mirrors [dsem::dsem()] parameter defaults and map configuration: observed
#' states of variables with fixed families and means of entirely latent
#' variables are mapped off (fixed at starting values).
#'
#' @param structures A compiled DSEM structure list from
#'   [build_dsem_structures()].
#' @param estimate_delta0 Logical; whether to estimate an initial condition
#'   offset for each variable.
#' @return A list with components `parameters` and `map`.
#' @noRd
dsem_default_parameters <- function(structures, estimate_delta0 = FALSE) {
  data <- structures[["data"]]
  n_variables <- structures[["dims"]][["n_variables"]]
  is_observed <- !is.na(data)
  x_tj <- ifelse(is_observed, data, 0)
  parameters <- list(
    beta_z = structures[["beta_start"]],
    lnsigma_z = rep(0, sum(structures[["n_sigma"]])),
    mu_j = rep(0, n_variables),
    delta0_j = if (isTRUE(estimate_delta0)) rep(0, n_variables) else numeric(0),
    x_tj = x_tj
  )

  is_fixed <- is_observed &
    col(data) %in% which(purrr::map_chr(structures[["distributions"]], \(x) x@name) == "fixed")
  x_map <- replace(seq_along(x_tj), is_fixed, NA)
  mu_map <- replace(seq_len(n_variables), colSums(is_observed) == 0, NA)
  list(
    parameters = parameters,
    map = list(x_tj = factor(x_map), mu_j = factor(mu_map))
  )
}

#' Construct process matrices and mean vector for a DSEM
#'
#' Constructs the path matrices `(I - rho)` and `gamma` via
#' [dsem::make_matrices()], applies variance rescaling, and adds any
#' propagated initial condition offsets to the variable means.
#'
#' @inheritParams dsem_default_parameters
#' @param parameters Named list of DSEM parameters including `beta_z`,
#'   `mu_j`, and optionally `delta0_j`.
#' @return A list with rescaled `i_minus_rho`, `gamma`, and stacked `mean`
#'   vector across time within variables.
#' @noRd
dsem_process_matrices <- function(parameters, structures) {
  n_times <- structures[["dims"]][["n_times"]]
  path_matrices <- dsem::make_matrices(
    beta_p = parameters[["beta_z"]],
    model = structures[["model"]],
    times = structures[["times"]],
    variables = structures[["variables"]]
  )
  n_states <- nrow(path_matrices[["P_kk"]])
  i_minus_rho <- Matrix::Diagonal(n_states) -
    RTMB::AD(path_matrices[["P_kk"]])
  gamma <- RTMB::AD(path_matrices[["G_kk"]])
  rescaled <- gmrf_rescale_variance(
    i_minus_rho,
    gamma,
    structures[["constant_variance"]]
  )
  initial_condition <- gmrf_solve_system(
    rescaled[["i_minus_rho"]],
    initial_offset = parameters[["delta0_j"]],
    n_times = n_times
  )
  list(
    i_minus_rho = rescaled[["i_minus_rho"]],
    gamma = rescaled[["gamma"]],
    mean = rep(parameters[["mu_j"]], each = n_times) + initial_condition
  )
}



#' S7 Process Class for DSEM
#'
#' @export
FIMSDSEM <- S7::new_class(
  "FIMSDSEM",
  parent = FIMSProcess,
  properties = list(
    sem = S7::class_character,
    covs = S7::class_character
  )
)

#' @export
S7::method(build_process_structures, FIMSDSEM) <- function(process, ...) {
  arguments <- list(
    sem = process@sem,
    data = process@data,
    times = process@times,
    family = process@distributions,
    covs = process@covs,
    gmrf_parameterization = process@options[["gmrf_parameterization"]] %||% "full",
    constant_variance = process@options[["constant_variance"]] %||% "conditional",
    stabilize_q = FALSE
  )
  rlang::exec(build_dsem_structures, !!!arguments)
}

#' Identify the index of the variance parameter for a DSEM variable
#'
#' Finds the index in `beta_z` of the lag-0 two-headed covariance path from
#' `variable` to itself, or returns `NA_integer_` if that path is fixed.
#'
#' @param structures A compiled DSEM structure list from
#'   [build_dsem_structures()].
#' @param variable Character scalar naming the variable.
#' @return Integer parameter index in `beta_z`, or `NA_integer_`.
#' @noRd
dsem_variance_index <- function(structures, variable) {
  model <- structures[["model"]]
  row <- which(
    model[["direction"]] == 2L & model[["lag"]] == 0L &
      model[["first"]] == variable & model[["second"]] == variable
  )
  index <- model[["parameter"]][row[1]]
  if (is.na(index) || index == 0L) NA_integer_ else index
}

#' @export
S7::method(evaluate_process_lpdf, FIMSDSEM) <- function(process, parameters, structures, ...) {
  "c" <- RTMB::ADoverload("c")
  "[<-" <- RTMB::ADoverload("[<-")
  n_times <- structures[["dims"]][["n_times"]]
  n_variables <- structures[["dims"]][["n_variables"]]
  states <- as.vector(parameters[["x_tj"]])
  
  process_matrices <- dsem_process_matrices(parameters, structures)
  if (structures[["gmrf_parameterization"]] == "full") {
    z_k <- states
    precision <- gmrf_build_precision(
      process_matrices[["i_minus_rho"]],
      process_matrices[["gamma"]],
      constant_variance = "conditional",
      stabilize = structures[["stabilize_q"]]
    )
    lpdf <- gmrf_lpdf(states, process_matrices[["mean"]], precision)
  } else {
    z_k <- gmrf_solve_system(
      process_matrices[["i_minus_rho"]], process_matrices[["gamma"]],
      innovations = states
    ) + process_matrices[["mean"]]
    lpdf <- sum(RTMB::dnorm(states, 0, 1, log = TRUE))
  }

  for (v in seq_len(n_variables)) {
    dist <- structures[["distributions"]][[v]]
    obs <- structures[["data"]][, v]
    obs_t <- which(!is.na(obs))
    if (dist@name == "fixed" || length(obs_t) == 0) next
    
    expected <- dist@inverse_link(z_k[(v - 1) * n_times + obs_t])
    scale <- if (is.na(structures[["sigma_start"]][v])) NULL else exp(parameters[["lnsigma_z"]][structures[["sigma_start"]][v]])
    lpdf <- lpdf + sum(dist@lpdf(obs[obs_t], expected, scale))
  }

  prior_sd <- process@options[["sigmaR_prior_sd"]]
  if (!is.null(prior_sd) && !is.na(prior_sd)) {
    idx <- dsem_variance_index(structures, structures[["variables"]][1])
    lpdf <- lpdf + RTMB::dnorm(parameters[["beta_z"]][idx], process@options[["sigmaR_prior_mean"]], prior_sd, log = TRUE)
  }
  
  lpdf
}

#' @export
S7::method(simulate_process_states, FIMSDSEM) <- function(process, parameters, structures, simulate_states = TRUE, ...) {
  n_times <- structures[["dims"]][["n_times"]]
  n_variables <- structures[["dims"]][["n_variables"]]
  process_matrices <- dsem_process_matrices(parameters, structures)
  
  if (isTRUE(simulate_states)) {
    if (structures[["gmrf_parameterization"]] == "full") {
      precision <- gmrf_build_precision(
        process_matrices[["i_minus_rho"]], process_matrices[["gamma"]],
        constant_variance = "conditional", stabilize = structures[["stabilize_q"]]
      )
      parameters[["x_tj"]][] <- as.vector(gmrf_draw(1, process_matrices[["mean"]], precision))
    } else {
      parameters[["x_tj"]][] <- stats::rnorm(n_times * n_variables)
    }
  }
  
  states <- as.vector(parameters[["x_tj"]])
  if (structures[["gmrf_parameterization"]] == "full") {
    z_k <- states
  } else {
    z_k <- gmrf_solve_system(
      process_matrices[["i_minus_rho"]], process_matrices[["gamma"]],
      innovations = states
    ) + process_matrices[["mean"]]
  }

  z_tj <- matrix(z_k, nrow = n_times, ncol = n_variables)
  y_tj <- z_tj
  for (v in seq_len(n_variables)) {
    dist <- structures[["distributions"]][[v]]
    expected <- dist@inverse_link(z_tj[, v])
    scale <- if (is.na(structures[["sigma_start"]][v])) NULL else exp(parameters[["lnsigma_z"]][structures[["sigma_start"]][v]])
    y_tj[, v] <- dist@simulate(n_times, expected, scale)
  }
  dimnames(z_tj) <- dimnames(y_tj) <- structures[["dimnames"]]
  
  list(
    x_tj = matrix(states, nrow = n_times, ncol = n_variables),
    z_tj = z_tj,
    y_tj = y_tj
  )
}

#' @export
S7::method(truncate_process_years, FIMSDSEM) <- function(process, n_years_to_remove, ...) {
  n_times <- nrow(process@data)
  remaining_years <- n_times - n_years_to_remove
  ram <- tryCatch(
    dsem::make_dsem_ram(
      sem = process@sem,
      times = seq_len(remaining_years),
      variables = colnames(process@data),
      covs = process@covs,
      quiet = TRUE
    ),
    error = function(e) {
      if (grepl("must be positive", e$message) || grepl("out of bounds", e$message)) {
        cli::cli_abort(
          c(
            "Cannot remove {n_years_to_remove} year{?s} from the DSEM.",
            "x" = "{remaining_years} year{?s} would remain, which is not more
                   than the largest lag."
          )
        )
      } else {
        cli::cli_abort(e$message)
      }
    }
  )
  max_lag <- max(c(0L, as.integer(ram[["model"]][, "lag"])))
  if (remaining_years <= max_lag) {
    cli::cli_abort(
      c(
        "Cannot remove {n_years_to_remove} year{?s} from the DSEM.",
        "x" = "{remaining_years} year{?s} would remain, which is not more
               than the largest lag ({max_lag})."
      )
    )
  }
  keep <- seq_len(remaining_years)
  if (!is.null(process@options[["env_data"]]) && length(process@times) > 0) {
    last_year <- process@times[remaining_years]
    env_data <- process@options[["env_data"]]
    process@options[["env_data"]] <- env_data[env_data[["year"]] <= last_year, , drop = FALSE]
  }
  process@data <- process@data[keep, , drop = FALSE]
  process@times <- process@times[keep]
  process
}
