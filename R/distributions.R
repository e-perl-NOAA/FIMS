# Distributions: log densities for data, processes and priors
#
# These return log densities, and model_likelihood() negates their sum.

fims_inverse_link_function <- function(link) {
  switch(link,
    "identity" = identity,
    "log" = exp,
    "logit" = function(x) 1 / (1 + exp(-x)),
    "cloglog" = function(x) 1 - exp(-exp(x)),
    cli::cli_abort(
      c(
        "Unsupported link {.val {link}}.",
        "i" = "Supported links are {.val {c('identity', 'log', 'logit', 'cloglog')}}."
      )
    )
  )
}

#' S7 Distribution Class for FIMS
#'
#' Encapsulates distribution family metadata, likelihood computation (log-density),
#' random variable simulation, and link functions using functional OOP (S7).
#'
#' @export
FIMSDistribution <- S7::new_class(
  "FIMSDistribution",
  properties = list(
    name           = S7::class_character,
    has_dispersion = S7::new_property(S7::class_logical, default = FALSE),
    default_link   = S7::new_property(S7::class_character, default = "identity"),
    link           = S7::new_property(S7::class_character, default = "identity"),
    lpdf           = S7::class_function,
    simulate       = S7::class_function,
    inverse_link   = S7::new_property(
      S7::class_function,
      getter = function(self) fims_inverse_link_function(self@link)
    )
  )
)

#' Create a FIMS distribution definition
#'
#' @param name Character string identifying the distribution family.
#' @param lpdf Function evaluating the AD-capable log probability density: `function(observed, expected, scale, ...)`.
#' @param simulate Function drawing random variates: `function(n, expected, scale, ...)`.
#' @param link Character string naming the default link function.
#' @param inverse_link Function applying the inverse link to convert linear predictors to the natural expectation scale.
#' @param has_dispersion Logical indicating whether the family requires a scale parameter.
#' @return A `FIMSDistribution` object.
#' @export
fims_distribution <- function(
  name,
  lpdf,
  simulate,
  link = "identity",
  inverse_link = NULL,
  has_dispersion = FALSE
) {
  obj <- FIMSDistribution(
    name = name,
    has_dispersion = has_dispersion,
    default_link = link,
    link = link,
    lpdf = lpdf,
    simulate = simulate
  )
  structure(
    obj,
    class = c(paste0("dist_", name), "fims_distribution", class(obj))
  )
}

#' @export
`$.fims_distribution` <- function(x, name) {
  if (name %in% c("name", "has_dispersion", "default_link", "link", "lpdf", "simulate", "inverse_link")) {
    return(S7::prop(x, name))
  }
  NextMethod("$")
}

#' Distribution registry instances
#' @export
dist_fixed <- fims_distribution(
  name = "fixed",
  lpdf = function(observed, expected, scale = NULL, ...) {
    rep(0, length(observed))
  },
  simulate = function(n, expected, scale = NULL, ...) {
    rep_len(expected, n)
  },
  link = "identity",
  has_dispersion = FALSE
)

#' @export
dist_normal <- fims_distribution(
  name = "normal",
  lpdf = function(observed, expected, scale, ...) {
    RTMB::dnorm(observed, expected, scale, log = TRUE)
  },
  simulate = function(n, expected, scale, ...) {
    stats::rnorm(n, expected, scale)
  },
  link = "identity",
  has_dispersion = TRUE
)

#' @export
dist_gamma <- fims_distribution(
  name = "gamma",
  lpdf = function(observed, expected, scale, ...) {
    RTMB::dgamma(observed, shape = scale^-2, scale = expected * scale^2, log = TRUE)
  },
  simulate = function(n, expected, scale, ...) {
    stats::rgamma(n, shape = scale^-2, scale = expected * scale^2)
  },
  link = "log",
  has_dispersion = TRUE
)

#' @export
dist_lognormal <- fims_distribution(
  name = "lognormal",
  lpdf = function(observed, expected, scale, ...) {
    RTMB::dnorm(log(observed), log(expected), scale, log = TRUE) - log(observed)
  },
  simulate = function(n, expected, scale, ...) {
    stats::rlnorm(n, log(expected), scale)
  },
  link = "log",
  has_dispersion = TRUE
)

#' @export
dist_poisson <- fims_distribution(
  name = "poisson",
  lpdf = function(observed, expected, scale = NULL, ...) {
    RTMB::dpois(observed, expected, log = TRUE)
  },
  simulate = function(n, expected, scale = NULL, ...) {
    stats::rpois(n, expected)
  },
  link = "log",
  has_dispersion = FALSE
)

#' @export
dist_bernoulli <- fims_distribution(
  name = "bernoulli",
  lpdf = function(observed, expected, scale = NULL, ...) {
    observed * log(expected) + (1 - observed) * log(1 - expected)
  },
  simulate = function(n, expected, scale = NULL, ...) {
    stats::rbinom(n, size = 1, prob = expected)
  },
  link = "logit",
  has_dispersion = FALSE
)

#' Registry lookup for FIMS distributions
#' @param name Character string naming the distribution family, or a `family` object.
#' @param link Optional character string overriding the distribution's link function.
#' @return A `FIMSDistribution` object.
dsem_supported_links <- c("identity", "log", "logit", "cloglog")

#' @export
get_fims_distribution <- function(name, link = NULL) {
  if (inherits(name, "FIMSDistribution") || S7::S7_inherits(name, FIMSDistribution)) {
    if (!is.null(link)) {
      name@link <- link
    }
    return(name)
  }
  if (inherits(name, "family")) {
    fam_name <- name[["family"]]
    link_name <- if (is.null(link)) name[["link"]] else link
    dist <- switch(tolower(fam_name),
      gaussian = dist_normal,
      gamma = dist_gamma,
      poisson = dist_poisson,
      binomial = dist_bernoulli,
      lognormal = dist_lognormal,
      fixed = dist_fixed,
      cli::cli_abort(
        c(
          "Unsupported family object.",
          "i" = "Supported families are {.val {c('fixed', 'gaussian', 'binomial', 'poisson', 'Gamma', 'lognormal')}}."
        )
      )
    )
    dist@link <- link_name
    
    if (!dist@link %in% dsem_supported_links) {
      cli::cli_abort(
        c(
          "Unsupported link {.val {dist@link}} for family {.val {dist@name}}.",
          "i" = "Supported links are {.val {dsem_supported_links}}."
        )
      )
    }
    
    return(dist)
  }
  if (!is.character(name) || length(name) != 1L) {
    cli::cli_abort("{.var name} must be a character string or family object.")
  }
  dist <- switch(tolower(name),
    fixed = dist_fixed,
    normal = ,
    gaussian = dist_normal,
    gamma = dist_gamma,
    lognormal = dist_lognormal,
    poisson = dist_poisson,
    bernoulli = ,
    binomial = dist_bernoulli,
    cli::cli_abort(
      c(
        "Unsupported DSEM family {.val {name}}.",
        "i" = "Use one of {.val {c('fixed', 'normal', 'gamma', 'lognormal', 'bernoulli', 'poisson')}}."
      )
    )
  )
  if (!is.null(link)) {
    dist@link <- link
  }
  
  if (!dist@link %in% dsem_supported_links) {
    cli::cli_abort(
      c(
        "Unsupported link {.val {dist@link}} for family {.val {dist@name}}.",
        "i" = "Supported links are {.val {dsem_supported_links}}."
      )
    )
  }
  
  dist
}

# Data log densities take (observed, predicted, ...): the observations, the
# model's prediction named in the data's uncertainty formula, then the
# family's own parameters (e.g., log_sd) by name. They return 1 value per
# observation, so each can be reported, and the total is sum() of the result.
# Missing observations are NA and contribute 0. Which observations are missing
# is data, so skipping them does not branch on an estimated value.
#
# Process and prior log densities take (values, expected_mean, ...): the
# parameter values, their mean, then the density's parameters (log_sd,
# logit_rho) by name, and return 1 total.
#
# RTMB::dnorm() and the other RTMB:: densities are written out in full: they
# work on both AD values and ordinary numbers, while stats::dnorm() fails on
# AD values.
#
# To add a family or structure, write its functions here and add 1 entry to
# likelihood_families or process_structures at the bottom of this file.

#' Stop unless there is 1 expected value per observation, and each family
#' parameter has 1 value or 1 per observation
#'
#' Recycling a vector of another length would compare observations with the
#' wrong expected values, with no error. Expected values come from the model,
#' such as the expected growth increments from a growth module, so each
#' observation needs its own. A family parameter, such as the sd, can be 1
#' value shared by all observations.
#'
#' @param n_observations Number of observations.
#' @param ... The expected values first, by the name the family uses (such
#'   as `log_expected`), then the family's own parameters by name (such as
#'   `log_sd`).
#' @noRd
check_density_lengths <- function(n_observations, ...) {
  input_lengths <- vapply(list(...), length, integer(1))
  # The first input is the expected values, which need 1 per observation.
  is_wrong <- c(
    input_lengths[1] != n_observations,
    !input_lengths[-1] %in% c(1L, n_observations)
  )
  if (any(is_wrong)) {
    cli::cli_abort(c(
      "x" = "{.val {names(input_lengths)[is_wrong]}} {?has/have} length{?s}
      {.val {input_lengths[is_wrong]}} for {.val {n_observations}}
      observation{?s}.",
      "i" = "Expected values need 1 value per observation. The family's
      parameters, such as the standard deviation, need 1 value, or 1 per
      observation.",
      "i" = "Check that the model gives 1 expected value per data row. Count
      the rows by fleet and type with
      {.code dplyr::count(get_data(data), fleet, type)}."
    ))
  }
  invisible(n_observations)
}

#' Normal log density for data
#'
#' @param observed Observed values.
#' @param expected Expected values, same length as `observed`.
#' @param log_sd Log standard deviation, same length as `observed` or length 1.
#' @param osa_observed The non-missing observations, in the order of
#'   `observed[!is.na(observed)]`. model_likelihood() passes them marked with
#'   RTMB::OBS(), for OSA residuals (osa_residuals()).
#' @noRd
normal_lpdf <- function(observed, expected, log_sd,
                        osa_observed = observed[!is.na(observed)]) {
  # RTMB: lets `x[i] <- value` store AD values in a plain vector.
  "[<-" <- RTMB::ADoverload("[<-")
  n_observations <- length(observed)
  check_density_lengths(n_observations, expected = expected, log_sd = log_sd)
  standard_deviation <- rep_len(exp(log_sd), n_observations)
  # `osa_observed` has only the non-missing observations, so the missing ones
  # are found from `observed`.
  is_observed <- !is.na(observed)
  log_density <- numeric(n_observations)
  log_density[is_observed] <- RTMB::dnorm(
    osa_observed, expected[is_observed],
    standard_deviation[is_observed],
    log = TRUE
  )
  # Compositions keep their years-by-ages (or bins) shape, so each cell's log
  # density stays with its year in the report.
  if (is.matrix(observed)) {
    log_density <- RTMB::matrix(log_density, nrow(observed), ncol(observed))
  }
  log_density
}

#' Lognormal log density for data
#'
#' log(observed) ~ Normal(log_expected, sd), as the density of the observation
#' itself: dlnorm(x) = dnorm(log(x)) - log(x). So it includes the -log(x)
#' Jacobian term. The term does not depend on the parameters, so it changes
#' the objective but not the estimates.
#'
#' @param observed Observed values on the natural scale.
#' @param log_expected Expected values on the log scale.
#' @param log_sd Log of the standard deviation of log(observed).
#' @param osa_observed log() of the non-missing observations, in the order of
#'   `observed[!is.na(observed)]`. model_likelihood() passes them marked with
#'   RTMB::OBS(), for OSA residuals (osa_residuals()).
#' @noRd
lognormal_lpdf <- function(observed, log_expected, log_sd,
                           osa_observed = log(observed[!is.na(observed)])) {
  # RTMB: lets `x[i] <- value` store AD values in a plain vector.
  "[<-" <- RTMB::ADoverload("[<-")
  n_observations <- length(observed)
  check_density_lengths(
    n_observations,
    log_expected = log_expected, log_sd = log_sd
  )
  standard_deviation <- rep_len(exp(log_sd), n_observations)
  # `osa_observed` has only the non-missing observations, so the missing ones
  # are found from `observed`.
  is_observed <- !is.na(observed)
  log_density <- numeric(n_observations)
  # dnorm(log(x)) - log(x), as RTMB::dlnorm() computes it. The log
  # observations are marked because they are normal, which the fullGaussian
  # OSA method needs. The -log(x) Jacobian uses the data, not the marked
  # values, so the marked log values keep a normal density.
  log_density[is_observed] <- RTMB::dnorm(
    osa_observed, log_expected[is_observed],
    standard_deviation[is_observed],
    log = TRUE
  ) - log(observed[is_observed])
  # Compositions keep their years-by-ages (or bins) shape, so each cell's log
  # density stays with its year in the report.
  if (is.matrix(observed)) {
    log_density <- RTMB::matrix(log_density, nrow(observed), ncol(observed))
  }
  log_density
}

#' Multinomial log probability for data
#'
#' log p(x) = lgamma(sum(x) + 1) - sum(lgamma(x + 1)) + sum(x log(prob))
#'
#' Counts are not rounded (stats::dmultinom() rounds them) and `prob` is used
#' as given, so each row should already sum to 1. A row with any missing value
#' is skipped. Each row's value is shared equally among its bins, so the
#' per-bin values in get_estimates() sum to the row's value.
#'
#' @param observed Matrix of observed counts, 1 row per year (or length bin).
#' @param prob Matrix of expected proportions, same shape as `observed`.
#' @return Matrix the same shape as `observed`.
#' @noRd
multinomial_lpmf <- function(observed, prob) {
  # RTMB: lets `x[i, ] <- value` store AD values in a plain matrix.
  "[<-" <- RTMB::ADoverload("[<-")
  check_density_lengths(length(observed), prob = prob)
  # Each row of `prob` is read with the same row of `observed`, so a `prob`
  # of the right length but another shape would give each year the wrong
  # proportions with no error.
  if (!identical(dim(prob), dim(observed))) {
    cli::cli_abort(c(
      "x" = "{.var prob} has {.val {NROW(prob)}} row{?s} and
      {.val {NCOL(prob)}} column{?s} for {.val {nrow(observed)}} row{?s} and
      {.val {ncol(observed)}} column{?s} of observed counts.",
      "i" = "Expected proportions need the shape of the observed counts: 1
      row per year (or length bin) and 1 column per bin."
    ))
  }
  log_probability <- matrix(0, nrow(observed), ncol(observed))
  for (row_index in seq_len(nrow(observed))) {
    counts <- observed[row_index, ]
    if (anyNA(counts)) {
      next
    }
    row_value <- lgamma(sum(counts) + 1) - sum(lgamma(counts + 1)) +
      sum(counts * log(prob[row_index, ]))
    log_probability[row_index, ] <- row_value / ncol(observed)
  }
  log_probability
}

# Draws for simulation -----------------------------------------------------
#
# 1 per data family, with the same arguments, returning new observations the
# same shape as `observed` (NA where `observed` is NA). Used by
# simulate_fims(), with ordinary numbers.

lognormal_draw <- function(observed, log_expected, log_sd) {
  n_observations <- length(observed)
  draws <- exp(stats::rnorm(
    n_observations, rep_len(log_expected, n_observations),
    rep_len(exp(log_sd), n_observations)
  ))
  # rnorm() returns a vector, so rebuild a composition matrix.
  if (is.matrix(observed)) {
    draws <- matrix(draws, nrow(observed), ncol(observed))
  }
  replace(draws, is.na(observed), NA)
}

normal_draw <- function(observed, expected, log_sd) {
  n_observations <- length(observed)
  draws <- stats::rnorm(
    n_observations, rep_len(expected, n_observations),
    rep_len(exp(log_sd), n_observations)
  )
  # rnorm() returns a vector, so rebuild a composition matrix.
  if (is.matrix(observed)) {
    draws <- matrix(draws, nrow(observed), ncol(observed))
  }
  replace(draws, is.na(observed), NA)
}

#' Multinomial draws, 1 row at a time
#'
#' The sample size is the observed row total, rounded. Observed counts are
#' proportions times a sample size, so they need not be whole numbers.
#' @noRd
multinomial_draw <- function(observed, prob) {
  draws <- observed
  for (row_index in seq_len(nrow(observed))) {
    if (anyNA(observed[row_index, ])) {
      next
    }
    draws[row_index, ] <- stats::rmultinom(1, round(sum(observed[row_index, ])), prob[row_index, ])
  }
  draws
}

# Process and prior log densities --------------------------------------------
#
# `values` is a parameter that varies by year (a vector, or a years-by-ages
# matrix for iid), and `expected_mean` is its mean with the same shape (or
# 0). The SD is the year-to-year (innovation) SD in every case. Correlation
# rho is estimated as logit_rho, with rho = 2 / (1 + exp(-logit_rho)) - 1. So
# rho is between -1 and 1, and logit_rho = log(3) gives rho = 0.5.

#' Stop unless a process mean and sd have 1 value or 1 per process value
#'
#' Recycling a vector of another length would score a value with the mean or
#' sd of another value, with no error.
#' @noRd
check_process_lengths <- function(n_values, ...) {
  input_lengths <- vapply(list(...), length, integer(1))
  is_wrong <- !input_lengths %in% c(1L, n_values)
  if (any(is_wrong)) {
    cli::cli_abort(c(
      "x" = "{.val {names(input_lengths)[is_wrong]}} {?has/have} length{?s}
      {.val {input_lengths[is_wrong]}} for {.val {n_values}} process
      value{?s}.",
      "i" = "A process mean or sd needs 1 value, or 1 per process value.",
      "i" = "Count the rows of each process and prior with
      {.code dplyr::count(parameters, module_name, fleet, label,
      target_label)}."
    ))
  }
  invisible(n_values)
}

#' Independent normal deviations around the mean (iid)
#'
#' x_t ~ Normal(m_t, sd), independently for every value (each year, or each
#' age and year).
#'
#' @param values The process values.
#' @param expected_mean Their mean, the same shape or 1 value.
#' @param log_sd Log of the SD, the same shape or 1 value.
#' @noRd
iid_process_lpdf <- function(values, expected_mean, log_sd) {
  check_process_lengths(
    length(values),
    expected_mean = expected_mean, log_sd = log_sd
  )
  expected_mean <- rep_len(as.vector(expected_mean), length(values))
  standard_deviation <- rep_len(exp(log_sd), length(values))
  sum(RTMB::dnorm(values, expected_mean, standard_deviation, log = TRUE))
}

#' First-order autoregressive process around the mean (AR1)
#'
#' x_t - m_t = rho (x_(t-1) - m_(t-1)) + e_t, e_t ~ Normal(0, sd). The first
#' year comes from the stationary distribution, x_1 ~ Normal(m_1,
#' sd / sqrt(1 - rho^2)). With rho = 0 this is the iid process.
#'
#' @inheritParams iid_process_lpdf
#' @param logit_rho The correlation on the logit scale.
#'   rho = inv_logit(-1, 1, logit_rho) is between -1 and 1.
#' @param steps Steps from each value to the next, or NULL for 1 each.
#' @noRd
ar1_process_lpdf <- function(values, expected_mean, log_sd, logit_rho,
                             steps = NULL) {
  if (is.matrix(values) && ncol(values) > 1) {
    cli::cli_abort(c(
      "x" = "This parameter has {.val {ncol(values)}} columns (ages), so it
      varies by year and by age.",
      "i" = "An AR1 process varies by year or by age, not both. Use an iid
      process, {.code (1 | age:year)}, for a parameter that varies by age and
      year.",
      "i" = "Check the target rows with {.code dplyr::filter(parameters,
      re_structure == \"ar1\")}."
    ))
  }
  # The first value comes from the stationary distribution, which needs the
  # same sd and rho for every value.
  if (length(log_sd) != 1 || length(logit_rho) != 1) {
    cli::cli_abort(c(
      "x" = "An AR1 process has {.val {length(log_sd)}} sd value{?s} and
      {.val {length(logit_rho)}} rho value{?s}.",
      "i" = "An AR1 process has 1 sd and 1 rho for all its values. Give 1
      {.val log_sd} row and 1 {.val logit_rho} row with no {.var timing},
      as {.fn add_process} does.",
      "i" = "Count the rows with {.code dplyr::filter(parameters,
      label %in% c(\"log_sd\", \"logit_rho\")) |> dplyr::count(module_name,
      fleet, label, target_label)}."
    ))
  }
  check_process_lengths(length(values), expected_mean = expected_mean)
  deviation <- values - rep_len(as.vector(expected_mean), length(values))
  standard_deviation <- exp(log_sd)
  rho <- inv_logit(-1, 1, logit_rho)
  n_values <- length(deviation)
  step_rho <- rho
  step_sd <- standard_deviation
  if (!is.null(steps)) {
    step_rho <- rho^steps
    step_sd <- standard_deviation * sqrt((1 - rho^(2 * steps)) / (1 - rho^2))
  }
  RTMB::dnorm(
    deviation[1], 0, standard_deviation / sqrt(1 - rho^2),
    log = TRUE
  ) +
    sum(RTMB::dnorm(
      deviation[-1], step_rho * deviation[-n_values], step_sd,
      log = TRUE
    ))
}

#' Random walk
#'
#' x_t = x_(t-1) + e_t, e_t ~ Normal(0, sd). A random walk has no mean, so
#' `expected_mean` is ignored. It is an argument only so every process
#' density is called the same way. The first year has no density term
#' because it is a fixed effect (add_process() makes it one).
#'
#' @inheritParams iid_process_lpdf
#' @noRd
random_walk_process_lpdf <- function(values, expected_mean, log_sd,
                                     steps = NULL) {
  if (is.matrix(values) && ncol(values) > 1) {
    cli::cli_abort(c(
      "x" = "This parameter has {.val {ncol(values)}} columns (ages), so it
      varies by year and by age.",
      "i" = "A random walk varies by year or by age, not both. Use an iid
      process, {.code (1 | age:year)}, for a parameter that varies by age and
      year.",
      "i" = "Check the target rows with {.code dplyr::filter(parameters,
      re_structure == \"rw\")}."
    ))
  }
  # n values have n - 1 steps, so an sd for each value would need a rule for
  # which value each step belongs to.
  if (length(log_sd) != 1) {
    cli::cli_abort(c(
      "x" = "A random walk has {.val {length(log_sd)}} sd values.",
      "i" = "A random walk has 1 sd for every step. Give 1 {.val log_sd} row
      with no {.var timing}, as {.fn add_process} does.",
      "i" = "Count the rows with {.code dplyr::filter(parameters,
      label == \"log_sd\") |> dplyr::count(module_name, fleet,
      target_label)}."
    ))
  }
  n_values <- length(values)
  step_sd <- exp(log_sd)
  if (!is.null(steps)) {
    step_sd <- step_sd * sqrt(steps)
  }
  sum(RTMB::dnorm(values[-1], values[-n_values], step_sd, log = TRUE))
}

# Draws from the process densities, for simulation. Each takes the arguments
# of its log density and returns new values the same shape as `values`.

iid_process_draw <- function(values, expected_mean, log_sd) {
  values[] <- stats::rnorm(
    length(values), rep_len(as.vector(expected_mean), length(values)),
    exp(log_sd)
  )
  values
}

ar1_process_draw <- function(values, expected_mean, log_sd, logit_rho,
                             steps = NULL) {
  n_values <- length(values)
  standard_deviation <- exp(log_sd)
  rho <- inv_logit(-1, 1, logit_rho)
  step_rho <- rep(rho, n_values - 1)
  step_sd <- rep(standard_deviation, n_values - 1)
  if (!is.null(steps)) {
    step_rho <- rho^steps
    step_sd <- standard_deviation * sqrt((1 - rho^(2 * steps)) / (1 - rho^2))
  }
  deviation <- numeric(n_values)
  deviation[1] <- stats::rnorm(1, 0, standard_deviation / sqrt(1 - rho^2))
  for (value in seq_len(n_values)[-1]) {
    deviation[value] <- step_rho[value - 1] * deviation[value - 1] +
      stats::rnorm(1, 0, step_sd[value - 1])
  }
  values[] <- rep_len(as.vector(expected_mean), n_values) + deviation
  values
}

#' The first value is a fixed effect and keeps its value.
#' @noRd
random_walk_process_draw <- function(values, expected_mean, log_sd,
                                     steps = NULL) {
  n_values <- length(values)
  step_sd <- exp(log_sd)
  if (!is.null(steps)) {
    step_sd <- step_sd * sqrt(steps)
  }
  values[] <- values[1] +
    c(0, cumsum(stats::rnorm(n_values - 1, 0, step_sd)))
  values
}

# Families and structures -----------------------------------------------------
#
# Data families, by the family in the data's uncertainty formula, e.g.,
# "~ dlnorm(meanlog = log_catch_expected, sdlog = 0.01)". Each has:
# - lpdf: the log density.
# - draw: the matching draw for simulate_fims().
# - distribution: its name in the get_estimates() table.
# - parameters: its own parameters from the parsed uncertainty column
#   (parse_data_distribution()), by the names lpdf uses.
likelihood_families <- list(
  dlnorm = list(
    lpdf = lognormal_lpdf,
    draw = lognormal_draw,
    distribution = "log_normal",
    formula = list(
      expected = "meanlog",
      parameters = "sdlog",
      values = function(uncertainty) {
        list(log_sd = log(unlist(uncertainty[["sdlog"]])))
      }
    ),
    parameters = function(uncertainty) {
      list(log_sd = log(unlist(uncertainty[["sdlog"]])))
    }
  ),
  dnorm = list(
    lpdf = normal_lpdf,
    draw = normal_draw,
    distribution = "normal",
    formula = list(
      expected = "mean",
      parameters = "sd",
      values = function(uncertainty) {
        list(log_sd = log(unlist(uncertainty[["sd"]])))
      }
    ),
    parameters = function(uncertainty) {
      list(log_sd = log(unlist(uncertainty[["sd"]])))
    }
  ),
  dmultinom = list(
    lpdf = multinomial_lpmf,
    draw = multinomial_draw,
    distribution = "multinomial",
    formula = list(
      expected = "prob",
      parameters = "size",
      values = function(uncertainty) list()
    ),
    parameters = function(uncertainty) list()
  )
)

# Log density and draw of a GMRF process such as a DSEM (add_dsem()). The
# target's values are the first variable of `parameters[["x_tj"]]`.
gmrf_process_lpdf <- function(values, expected_mean, spec, parameters,
                              structures) {
  evaluate_process_lpdf(spec, parameters, structures)
}

gmrf_process_draw <- function(values, expected_mean, spec, parameters,
                              structures) {
  values[] <- simulate_process(spec, parameters, structures)[["x_tj"]][, 1]
  values
}

# Process and prior structures, by `re_structure` in the parameter tibble.
process_structures <- list(
  iid = list(lpdf = iid_process_lpdf, draw = iid_process_draw),
  ar1 = list(lpdf = ar1_process_lpdf, draw = ar1_process_draw),
  rw = list(lpdf = random_walk_process_lpdf, draw = random_walk_process_draw),
  dsem = list(lpdf = gmrf_process_lpdf, draw = gmrf_process_draw)
)
