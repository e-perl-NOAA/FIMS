# fims_dsem() and add_dsem(): a dynamic structural equation model (DSEM) on
# recruitment deviations, written into the parameter tibble. The DSEM replaces
# the iid recruitment process: the deviations are the `recdevs` states of the
# DSEM, so they have 1 density and no iid log_sd. The DSEM's own parameters are
# scalar rows of the tibble (labels starting with "dsem_"), and the states of
# latent or noisy covariates are random effects by year.

#' Model recruitment deviations with a dynamic structural equation model
#'
#' `fims_dsem()` describes a dynamic structural equation model (DSEM) that links
#' recruitment deviations to environmental covariates, following
#' [dsem::dsem()]. `add_dsem()` writes it into the parameter tibble, where it
#' replaces the iid recruitment process.
#'
#' The recruitment deviations are the variable `recdevs` of the DSEM. Its mean
#' is fixed at 0 so that it does not alias `log_rzero`, and its SD is the
#' two-headed path `recdevs <-> recdevs`, which starts at the SD of the iid
#' process it replaces. Each covariate has an estimated mean when it has
#' observations, an observation SD for the `"normal"`, `"gamma"` and
#' `"lognormal"` families, and states that are random effects unless they are
#' observed with the `"fixed"` family. Recruitment is the median
#' (no bias correction), as with the iid process.
#'
#' The DSEM's parameters are rows of the tibble whose `target_label` is
#' `log_devs` and whose `label` starts with `dsem_`: `dsem_beta_<path name>`,
#' `dsem_lnsigma_<variable>`, `dsem_mu_<covariate>`, `dsem_delta0_<variable>`
#' and `dsem_x_<covariate>` (1 row per year). They can be fixed or given
#' starting values like other rows. The specification is kept as the
#' `"fims_process"` attribute of the tibble, which dplyr verbs keep.
#'
#' @param parameters A parameter tibble, e.g., from
#'   [setup_default_parameters()].
#' @param spec A DSEM specification from `fims_dsem()`.
#' @param sem The paths of the DSEM as text, 1 per line, in the form
#'   `from -> to, lag, name[, start]` or `from <-> to, 0, name[, start]`, as in
#'   [dsem::dsem()]. Paths that share a name share 1 parameter, and a path
#'   named `NA` is fixed at its start value. An empty `sem` is an iid process.
#'   Moderated paths (with `~`) are not supported.
#' @param env_data A data frame, matrix, or `ts` object with a numeric `year`
#'   column (or row names / time index) and 1 numeric column per covariate, or
#'   `NULL` for no covariates. `NA` values are latent states. Years outside the
#'   recruitment deviation years are dropped and missing years are `NA`.
#' @param family The observation family of each covariate: `"fixed"` (the
#'   default; observed without error), `"normal"`, `"gamma"`, `"lognormal"`,
#'   `"bernoulli"` or `"poisson"`, or family objects as accepted by
#'   [dsem::dsem()]. A single value applies to every covariate.
#' @param constant_variance Which variance is constant over time:
#'   `"conditional"`, `"marginal"` or `"diagonal"`, as in
#'   [dsem::dsem_control()].
#' @param estimate_delta0 Whether to estimate an initial offset for each
#'   variable.
#' @param sigmaR_prior_sd The SD of a normal prior on the recruitment deviation
#'   SD, centered on its starting value. `NA` (the default) for no prior.
#' @param target The parameter whose values are the `recdev_name` states, by
#'   `module_name` and `label`. Only recruitment deviations are supported.
#' @param recdev_name Character string naming the recruitment deviation variable
#'   in the DSEM. Defaults to `"recdevs"`.
#' @return `fims_dsem()` returns a DSEM specification of class
#'   `FIMSDSEM`. `add_dsem()` returns the parameter
#'   tibble with the DSEM's rows.
#' @keywords setup_default_parameters
#' @export
#' @examples
#' \dontrun{
#' data("data_big", package = "FIMS")
#' data_4_model <- FIMSFrame(data_big)
#' env_data <- data.frame(year = 1:30, temperature = rnorm(30))
#' parameters <- setup_default_parameters(data_4_model) |>
#'   add_dsem(fims_dsem(
#'     sem = "temperature -> recdevs, 1, beta_temperature
#'       temperature -> temperature, 1, rho_temperature",
#'     env_data = env_data,
#'     family = "normal"
#'   ))
#' fit <- parameters |>
#'   initialize_fims(data = data_4_model) |>
#'   fit_fims()
#' }
add_dsem <- function(parameters, spec) {
  if (!S7::S7_inherits(spec, FIMSDSEM)) {
    cli::cli_abort(c(
      "x" = "{.var spec} is of class {.cls {class(spec)}}.",
      "i" = "Create it with {.fn fims_dsem}."
    ))
  }
  parameters <- add_process_columns(parameters)
  target <- spec@options[["target"]]
  is_target <- parameters[["module_name"]] %in% target[["module_name"]] &
    parameters[["label"]] %in% target[["label"]] &
    is.na(parameters[["target_label"]])
  target_rows <- parameters[is_target, ]
  if (nrow(target_rows) == 0 || anyNA(target_rows[["timing"]])) {
    cli::cli_abort(c(
      "x" = "The parameter tibble has no {.val {target[['label']]}} rows by
      year in the {.val {target[['module_name']]}} module.",
      "i" = "{.fn setup_default_parameters} writes them."
    ))
  }
  if (any(!is.na(target_rows[["re_structure"]]))) {
    cli::cli_abort(c(
      "x" = "{.val {target[['label']]}} already has a
      {.val {unique(stats::na.omit(target_rows[['re_structure']]))}} process.",
      "i" = "A DSEM replaces the default iid process. Start from the tibble
      of {.fn setup_default_parameters}."
    ))
  }

  years <- sort(unique(target_rows[["timing"]]))
  spec@times <- years
  spec@data <- dsem_data_by_year(spec, years)
  structures <- build_process_structures(spec)
  defaults <- dsem_default_parameters(structures, spec@options[["estimate_delta0"]])
  labels <- dsem_parameter_labels(structures, spec@options[["estimate_delta0"]])

  is_iid_sd <- parameters[["module_name"]] %in% target[["module_name"]] &
    parameters[["label"]] %in% "log_sd" &
    parameters[["distribution_type"]] %in% "process" &
    (is.na(parameters[["target_label"]]) |
      parameters[["target_label"]] %in% target[["label"]])
  recdev_name <- spec@options[["recdev_name"]] %||% "recdevs"
  beta_start <- structures[["beta_start"]]
  variance_index <- dsem_variance_index(structures, recdev_name)
  if (!is.na(variance_index) && any(is_iid_sd) &&
    is.na(dsem_path_start(structures, variance_index))) {
    beta_start[variance_index] <- exp(parameters[["value"]][is_iid_sd][1])
  }
  if (!is.na(spec@options[["sigmaR_prior_sd"]])) {
    if (is.na(variance_index)) {
      cli::cli_abort(c(
        "x" = "{.var sigmaR_prior_sd} is given, but the path
        {.code {recdev_name} <-> {recdev_name}} is fixed in {.var sem}.",
        "i" = "Estimate the path or set {.code sigmaR_prior_sd = NA}."
      ))
    }
    spec@options[["sigmaR_prior_mean"]] <- beta_start[variance_index]
  }

  template <- target_rows |>
    dplyr::slice(1) |>
    dplyr::mutate(
      age = NA_real_, timing = NA_real_, estimation_type = "fixed_effects",
      map_group = NA_integer_, re_structure = NA_character_,
      target_label = target[["label"]], distribution_type = NA_character_,
      distribution = NA_character_
    )

  x_map <- matrix(defaults[["map"]][["x_tj"]], nrow = length(years))
  covariates <- names(labels[["x_tj"]])

  new_data <- tibble::tibble(
    label = c(
      labels[["beta_z"]],
      labels[["lnsigma_z"]],
      labels[["mu_j"]],
      labels[["delta0_j"]]
    ),
    value = c(
      beta_start,
      rep(0, length(labels[["lnsigma_z"]])),
      rep(0, length(labels[["mu_j"]])),
      rep(0, length(labels[["delta0_j"]]))
    ),
    estimation_type = "fixed_effects",
    timing = NA_real_
  )

  if (length(covariates) > 0) {
    cov_data <- purrr::map_dfr(covariates, \(covariate) {
      column <- match(covariate, structures[["variables"]])
      tibble::tibble(
        label = labels[["x_tj"]][[covariate]],
        value = defaults[["parameters"]][["x_tj"]][, column],
        estimation_type = dplyr::if_else(is.na(x_map[, column]), "constant", "random_effects"),
        timing = years
      )
    })
    new_data <- dplyr::bind_rows(new_data, cov_data)
  }

  dsem_rows <- template |>
    dplyr::slice(rep(1, nrow(new_data))) |>
    dplyr::mutate(
      label = new_data[["label"]],
      value = new_data[["value"]],
      estimation_type = new_data[["estimation_type"]],
      timing = new_data[["timing"]]
    )

  parameters[is_target, "re_structure"] <- "dsem"
  parameters[is_target, "distribution_type"] <- "process"
  parameters[is_target, "distribution"] <- "Dnorm"
  result <- dplyr::bind_rows(parameters[!is_iid_sd, ], dsem_rows)
  attr(result, "fims_process") <- spec
  result
}

#' @rdname add_dsem
#' @export
fims_dsem <- function(sem = "",
                      env_data = NULL,
                      family = NULL,
                      constant_variance = c(
                        "conditional", "marginal", "diagonal"
                      ),
                      estimate_delta0 = FALSE,
                      sigmaR_prior_sd = NA_real_,
                      target = c(module_name = "Recruitment", label = "log_devs"),
                      recdev_name = "recdevs") {
  rlang::check_installed("dsem", version = "3.0.0")
  constant_variance <- rlang::arg_match(constant_variance)
  
  if (!rlang::is_string(recdev_name) || !nzchar(recdev_name) || !grepl("^[A-Za-z][A-Za-z0-9_]*$", recdev_name)) {
    cli::cli_abort(c("x" = "{.var recdev_name} must be a single variable name starting with a letter and containing only letters, numbers, and underscores.", "i" = "It was {.val {recdev_name}}."))
  }
  if (!identical(unname(target[c("module_name", "label")]), c("Recruitment", "log_devs"))) {
    cli::cli_abort(c("x" = "{.var target} must be the Recruitment {.val log_devs}.", "i" = "Other DSEM targets are not supported yet."))
  }
  if (!rlang::is_bool(estimate_delta0)) {
    cli::cli_abort("{.var estimate_delta0} must be {.val TRUE} or {.val FALSE}.")
  }
  if (!rlang::is_scalar_double(sigmaR_prior_sd) && !identical(sigmaR_prior_sd, NA)) {
    cli::cli_abort("{.var sigmaR_prior_sd} must be 1 number or {.val NA}.")
  }
  if (!is.na(sigmaR_prior_sd) && sigmaR_prior_sd <= 0) {
    cli::cli_abort(c("x" = "{.var sigmaR_prior_sd} is {.val {sigmaR_prior_sd}}.", "i" = "It must be > 0, or {.val NA} for no prior."))
  }

  prepared <- prepare_dsem_env_data(env_data, recdev_name)
  env_data <- prepared[["env_data"]]
  covariates <- prepared[["covariates"]]

  if (length(covariates) == 0 && !is.null(family)) {
    cli::cli_abort(c("x" = "{.var family} is given, but there are no covariates.", "i" = "Give the covariates in {.var env_data}."))
  }

  variables <- c(recdev_name, covariates)
  families <- list("fixed")
  names(families) <- recdev_name
  
  if (length(covariates) > 0) {
    family <- family %||% "fixed"
    if (!is.list(family)) family <- as.list(family)
    if (length(family) == 1 && is.null(names(family))) {
      family <- rep(family, length(covariates))
      names(family) <- covariates
    } else if (!is.null(names(family))) {
      family <- family[covariates]
    }
    families <- c(families, family)
  }
  
  FIMSDSEM(
    sem = sem,
    data = matrix(numeric(0), nrow = 0, ncol = length(variables), dimnames = list(NULL, variables)),
    times = numeric(0),
    distributions = families,
    covs = variables,
    options = list(
      gmrf_parameterization = "full",
      constant_variance = constant_variance,
      estimate_delta0 = estimate_delta0,
      target = as.list(target),
      env_data = if (length(covariates) > 0) env_data,
      sigmaR_prior_sd = as.numeric(sigmaR_prior_sd),
      recdev_name = recdev_name
    )
  )
}

#' Coerce and check environmental data for a DSEM
#' @return A list with the formatted `env_data` data frame and `covariates` character vector.
#' @noRd
prepare_dsem_env_data <- function(env_data, recdev_name = "recdevs", call = rlang::caller_env()) {
  if (is.null(env_data)) {
    return(list(env_data = NULL, covariates = character(0)))
  }
  
  if (stats::is.ts(env_data)) {
    df <- as.data.frame(env_data)
    if (!"year" %in% names(df)) df <- cbind(year = as.numeric(stats::time(env_data)), df)
    env_data <- df
  } else if (is.matrix(env_data)) {
    df <- as.data.frame(env_data)
    if (!"year" %in% names(df) && !is.null(rownames(env_data))) {
      suppressWarnings(year_num <- as.numeric(rownames(env_data)))
      if (!anyNA(year_num)) df <- cbind(year = year_num, df)
    }
    env_data <- df
  } else if (is.data.frame(env_data)) {
    env_data <- as.data.frame(env_data)
  }

  check_columns <- "Check the columns with {.code str(env_data)}."
  if (!is.data.frame(env_data) || !is.numeric(env_data[["year"]])) {
    cli::cli_abort(c("x" = "{.var env_data} must be a data frame with a numeric {.val year} column.", "i" = check_columns), call = call)
  }
  
  years <- env_data[["year"]]
  if (anyNA(years) || anyDuplicated(years) > 0 || any(diff(sort(years)) != 1)) {
    cli::cli_abort(c("x" = "The years of {.var env_data} must be unique and consecutive.", "i" = "Give missing years as rows of {.code NA}."), call = call)
  }
  
  covariates <- setdiff(names(env_data), "year")
  is_bad_name <- !grepl("^[A-Za-z][A-Za-z0-9_]*$", covariates) | covariates == recdev_name
  is_bad_type <- !purrr::map_lgl(env_data[covariates], is.numeric)
  
  if (length(covariates) == 0 || any(is_bad_name | is_bad_type)) {
    cli::cli_abort(c(
      "x" = "{.var env_data} needs 1 or more numeric covariate columns named with letters, numbers and underscores, other than {.val {recdev_name}}.",
      "i" = "Invalid columns: {.val {covariates[is_bad_name | is_bad_type]}}.",
      "i" = check_columns
    ), call = call)
  }
  
  list(env_data = env_data, covariates = covariates)
}

#' The DSEM data matrix in the years of the recruitment deviations
#'
#' The `recdevs` column is `NA`, as its states are the deviations.
#' @noRd
dsem_data_by_year <- function(spec, years) {
  variables <- colnames(spec@data)
  data <- matrix(
    NA_real_,
    nrow = length(years),
    ncol = length(variables),
    dimnames = list(NULL, variables)
  )
  env_data <- spec@options[["env_data"]]
  if (is.null(env_data)) {
    return(data)
  }
  dropped <- setdiff(env_data[["year"]], years)
  if (length(dropped) > 0) {
    cli::cli_inform(c(
      "i" = "The DSEM drops {.var env_data} for year{?s} {.val {dropped}},
      which {?is/are} not a recruitment deviation year."
    ))
  }
  covariates <- variables[-1]
  data[, covariates] <- as.matrix(
    env_data[match(years, env_data[["year"]]), covariates, drop = FALSE]
  )
  data
}

#' The start value of the paths of 1 DSEM parameter, or NA
#' @noRd
dsem_path_start <- function(structures, index) {
  model <- structures[["model"]]
  start <- model[["start"]][model[["parameter"]] == index]
  if (all(is.na(start))) NA_real_ else mean(start, na.rm = TRUE)
}

#' The labels of the DSEM's rows in the parameter tibble
#'
#' Path names are made safe for parameter names, e.g., `V[recdevs]` becomes
#' `V_recdevs`. Means are kept for covariates with observations only, as the
#' mean of `recdevs` and of latent covariates is 0.
#' @return A list by DSEM parameter of labels named by path or variable.
#' @noRd
dsem_parameter_labels <- function(structures, estimate_delta0) {
  variables <- structures[["variables"]]
  has_observations <- colSums(!is.na(structures[["data"]])) > 0
  path_names <- gsub("[^[:alnum:]_]+", "_", structures[["beta_names"]])
  path_names <- make.unique(sub("_$", "", path_names), sep = "_")
  named_labels <- function(prefix, names) {
    stats::setNames(paste0("dsem_", prefix, "_", names, recycle0 = TRUE), names)
  }
  list(
    beta_z = named_labels("beta", path_names),
    lnsigma_z = named_labels(
      "lnsigma", variables[structures[["n_sigma"]] == 1]
    ),
    mu_j = named_labels("mu", variables[-1][has_observations[-1]]),
    delta0_j = named_labels(
      "delta0", if (isTRUE(estimate_delta0)) variables else character(0)
    ),
    x_tj = named_labels("x", variables[-1])
  )
}

#' The density of a DSEM process, for process_densities()
#'
#' The hyperparameters are the flat names of the DSEM's rows, by DSEM
#' parameter. The entry keeps the plain-data structures and a spec with no
#' family objects, so the model data hold no functions or environments.
#' @noRd
dsem_density <- function(parameter_table, target, target_rows, spec) {
  if (is.null(spec)) {
    cli::cli_abort(c(
      "x" = "{.val {target}} has a {.val dsem} process, but the parameter
      tibble has no DSEM specification.",
      "i" = "Add the DSEM with {.fn add_dsem}. Its specification is the
      {.val fims_process} attribute of the tibble, which base R subsetting can
      drop."
    ))
  }
  structures <- build_process_structures(spec)
  labels <- dsem_parameter_labels(structures, spec@options[["estimate_delta0"]])
  rows <- dplyr::filter(
    parameter_table,
    .data[["module_name"]] == target_rows[["module_name"]][1],
    .data[["target_label"]] %in% target_rows[["label"]][1]
  )
  hyperparameters <- purrr::map(labels, \(parameter_labels) {
    names <- rows[["name"]][match(parameter_labels, rows[["label"]])]
    if (anyNA(names)) {
      cli::cli_abort(c(
        "x" = "The DSEM on {.val {target}} has no row labeled
        {.val {parameter_labels[is.na(names)]}}.",
        "i" = "Add the DSEM with {.fn add_dsem} and keep its rows."
      ))
    }
    stats::setNames(names, names(parameter_labels))
  })
  list(
    distribution_type = "process",
    target = c(target, unname(hyperparameters[["x_tj"]])),
    family = "dsem",
    structure = "dsem",
    expected = 0,
    hyperparameters = hyperparameters,
    structures = structures,
    spec = spec
  )
}

#' The inputs of a DSEM process density, for density_inputs()
#'
#' The target's values are the `recdevs` states. They are stacked with the
#' covariate states, by variable, into the states of the DSEM. A mean or
#' initial offset with no row is 0.
#' @noRd
dsem_density_inputs <- function(density_entry, parameters) {
  "c" <- RTMB::ADoverload("c")
  hyperparameters <- density_entry[["hyperparameters"]]
  variables <- density_entry[["structures"]][["variables"]]
  stack <- function(values) Reduce(c, values, numeric(0))
  read <- function(sources) {
    stack(lapply(sources, \(src) density_source_value(src, density_entry, parameters, NULL, NULL)))
  }
  by_variable <- function(sources) {
    stack(lapply(variables, \(variable) {
      if (variable %in% names(sources)) {
        density_source_value(sources[[variable]], density_entry, parameters, NULL, NULL)
      } else {
        0
      }
    }))
  }
  x <- density_source_value(density_entry[["observed"]][[1]], density_entry, parameters, NULL, NULL)
  delta0_j <- if (length(hyperparameters[["delta0_j"]]) > 0) {
    by_variable(hyperparameters[["delta0_j"]])
  } else {
    numeric(0)
  }
  list(
    observed = x,
    expected = 0,
    hyperparameters = list(
      spec = density_entry[["spec"]],
      parameters = list(
        beta_z = read(hyperparameters[["beta_z"]]),
        lnsigma_z = read(hyperparameters[["lnsigma_z"]]),
        mu_j = by_variable(hyperparameters[["mu_j"]]),
        delta0_j = delta0_j,
        x_tj = stack(list(x, read(hyperparameters[["x_tj"]])))
      ),
      structures = density_entry[["structures"]]
    )
  )
}

#' Peel the years of a DSEM for a retrospective run
#'
#' The model keeps its years, but the covariates observed in the last
#' `years_to_remove` years are dropped (truncate_process_years()), so their
#' states become latent. The DSEM's rows are rebuilt with add_dsem() and keep
#' their values and estimation types, except the states of the peeled years,
#' which become random effects.
#' @return The parameter tibble with the peeled DSEM, or `parameters` with no
#'   DSEM or no years removed.
#' @noRd
peel_dsem_parameters <- function(parameters, years_to_remove) {
  spec <- attr(parameters, "fims_process")
  if (is.null(spec) || years_to_remove == 0) {
    return(parameters)
  }
  peeled <- truncate_process_years(spec, years_to_remove)
  target <- spec@options[["target"]]
  parameters <- add_process_columns(parameters)
  in_module <- parameters[["module_name"]] %in% target[["module_name"]]
  is_dsem_row <- in_module &
    parameters[["target_label"]] %in% target[["label"]] &
    startsWith(parameters[["label"]], "dsem_")
  is_target <- in_module & parameters[["label"]] %in% target[["label"]] &
    is.na(parameters[["target_label"]])
  old_rows <- parameters[is_dsem_row, ]
  base <- parameters[!is_dsem_row, ]
  base[is_target[!is_dsem_row], "re_structure"] <- NA_character_
  rebuilt <- add_dsem(base, peeled)
  peeled <- attr(rebuilt, "fims_process")
  peeled@options[["sigmaR_prior_mean"]] <- spec@options[["sigmaR_prior_mean"]]

  key <- function(rows) paste(rows[["label"]], rows[["timing"]])
  is_new_dsem_row <- seq_len(nrow(rebuilt)) > nrow(base)
  old_index <- match(key(rebuilt), key(old_rows))
  old_index[!is_new_dsem_row] <- NA
  is_kept <- !is.na(old_index)
  rebuilt[["value"]][is_kept] <- old_rows[["value"]][old_index[is_kept]]
  is_state <- startsWith(rebuilt[["label"]], "dsem_x_")
  keeps_type <- is_kept & !is_state
  rebuilt[["estimation_type"]][keeps_type] <-
    old_rows[["estimation_type"]][old_index[keeps_type]]
  attr(rebuilt, "fims_process") <- peeled
  rebuilt
}

#' Simulate the DSEMs of a model
#'
#' Covariate observations are drawn from their families given the DSEM's
#' states. With `redraw = TRUE`, the states (recruitment deviations and
#' covariate states that are random effects) are first drawn jointly from the
#' GMRF and written into `parameters`.
#' @return A list with the `parameters` and `env_data`, a data frame of the
#'   simulated covariates by year (NULL with no DSEM covariates).
#' @noRd
simulate_dsem_densities <- function(parameters, input, redraw) {
  splits <- input[["model_data"]][["split_parameters"]]
  env_data <- NULL
  set_random <- function(parameters, name, values) {
    if (name %in% input[["random"]]) {
      parameters[[name]] <- values
    } else if (paste0(name, "|random") %in% input[["random"]]) {
      parameters[[paste0(name, "|random")]] <-
        values[splits[[name]][["random"]]]
    }
    parameters
  }
  for (density_entry in input[["model_data"]][["densities"]]) {
    if (is.null(density_entry[["family"]]) || !identical(density_entry[["family"]], "dsem")) {
      next
    }
    whole <- assemble_split_parameters(parameters, splits)
    inputs <- dsem_density_inputs(density_entry, whole)
    hyperparameters <- inputs[["hyperparameters"]]
    simulated <- simulate_process_states(
      hyperparameters[["spec"]],
      hyperparameters[["parameters"]],
      hyperparameters[["structures"]],
      simulate_states = redraw
    )
    state_names <- density_entry[["target"]]
    if (isTRUE(redraw)) {
      for (column in seq_along(state_names)) {
        parameters <- set_random(
          parameters, state_names[[column]], simulated[["x_tj"]][, column]
        )
      }
    }
    covariates <- names(density_entry[["hyperparameters"]][["x_tj"]])
    if (length(covariates) > 0) {
      env_data <- data.frame(
        year = hyperparameters[["structures"]][["times"]],
        simulated[["y_tj"]][, covariates, drop = FALSE],
        row.names = NULL
      )
    }
  }
  list(parameters = parameters, env_data = env_data)
}
