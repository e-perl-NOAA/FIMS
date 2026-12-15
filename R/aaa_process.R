# Generic process seam using S7.
#
# A process is described by an S7 object inheriting from FIMSProcess.
# Each subclass implements the generics below.

#' S7 Process Class for FIMS
#'
#' Encapsulates process structure, data, and metadata using functional OOP (S7).
#' Subclasses (like FIMSDSEM or FIMSSpatial) implement specific processes.
#'
#' @export
FIMSProcess <- S7::new_class(
  "FIMSProcess",
  properties = list(
    data = S7::class_any,
    times = S7::class_numeric,
    distributions = S7::class_list,
    options = S7::class_list
  )
)

#' Build the plain-data structures used to evaluate or simulate a process
#'
#' @param process An S7 object inheriting from FIMSProcess.
#' @param ... Additional arguments.
#' @return A list containing precomputed plain-data structures required by the process.
#' @export
build_process_structures <- S7::new_generic("build_process_structures", "process")

#' Evaluate the scalar log density of a process
#'
#' @param process An S7 object inheriting from FIMSProcess.
#' @param parameters A named list of (possibly automatic-differentiation) model parameters.
#' @param structures Precomputed structures from build_process_structures().
#' @param ... Additional arguments.
#' @return A scalar (numeric or AD) representing the log probability density.
#' @export
evaluate_process_lpdf <- S7::new_generic("evaluate_process_lpdf", "process")

#' Simulate latent states and observations from a process
#'
#' @param process An S7 object inheriting from FIMSProcess.
#' @param parameters A named list of model parameters.
#' @param structures Precomputed structures.
#' @param ... Additional arguments.
#' @return A named list containing simulated matrices.
#' @export
simulate_process_states <- S7::new_generic("simulate_process_states", "process")

#' Remove terminal years from a process specification
#'
#' @param process An S7 object inheriting from FIMSProcess.
#' @param n_years_to_remove Non-negative integer count of terminal years to remove.
#' @param ... Additional arguments.
#' @return A modified process specification with terminal years truncated.
#' @export
truncate_process_years <- S7::new_generic("truncate_process_years", "process")


#' Construct an AD-compatible sparse diagonal or identity matrix
#'
#' @param values Numeric or AD vector, or a positive integer dimension `n`.
#' @param n Optional integer matrix dimension if `values` is a scalar to be recycled.
#' @return A sparse `dgTMatrix` or `dgCMatrix` preserving AD taping in its `@x` slot.
#' @export
sparse_diag <- function(values, n = length(values)) {
  if (length(values) == 1L && missing(n) && values == as.integer(values)) {
    n <- as.integer(values)
    values <- rep(1, n)
  } else if (length(values) == 1L) {
    values <- rep(values, n)
  }

  mat <- Matrix::sparseMatrix(
    i = seq_len(n),
    j = seq_len(n),
    x = rep(1, n),
    dims = c(n, n)
  )
  mat <- RTMB::AD(mat)
  mat@x <- RTMB::AD(values)
  mat
}

#' Element-wise square of entries in a dense or sparse matrix
#'
#' Squares every stored entry in a matrix while preserving sparsity structure
#' and supporting automatic-differentiation types.
#'
#' @param matrix_values A numeric, sparse, or AD matrix.
#' @return A matrix of the same class and dimensions with squared entries.
#' @noRd
gmrf_square_entries <- function(matrix_values) {
  if (isS4(matrix_values) && methods::.hasSlot(matrix_values, "x")) {
    matrix_values@x <- matrix_values@x^2
    return(matrix_values)
  }
  matrix_values * matrix_values
}

#' Build a consolidated GMRF precision matrix
#'
#' Rescales path matrices for constant variance options (`"conditional"`,
#' `"marginal"`, or `"diagonal"`) and computes the sparse precision matrix
#' `Q = (I - rho)' (gamma' gamma)^-1 (I - rho)`. When `stabilize = TRUE`,
#' adds `1e-10 * I` to `gamma' gamma` prior to inversion to guard against
#' non-positive definite covariance structures.
#'
#' @param i_minus_rho Sparse or dense square matrix `(I - rho)`.
#' @param gamma Sparse or dense square matrix `gamma`.
#' @param constant_variance Character scalar; one of `"conditional"`,
#'   `"marginal"`, or `"diagonal"`.
#' @param stabilize Logical; whether to add a small ridge penalty to the
#'   exogenous covariance matrix before inversion.
#' @return A sparse precision matrix `Q`.
#' @export
gmrf_build_precision <- function(
  i_minus_rho,
  gamma,
  constant_variance = c("conditional", "marginal", "diagonal"),
  stabilize = FALSE
) {
  rescaled <- gmrf_rescale_variance(i_minus_rho, gamma, constant_variance)
  exogenous_covariance <- Matrix::t(rescaled[["gamma"]]) %*% rescaled[["gamma"]]
  if (isTRUE(stabilize)) {
    exogenous_covariance <- exogenous_covariance +
      1e-10 * sparse_diag(nrow(rescaled[["gamma"]]))
  }
  Matrix::t(rescaled[["i_minus_rho"]]) %*% Matrix::solve(exogenous_covariance) %*% rescaled[["i_minus_rho"]]
}

#' Solve the linear GMRF system for projections or simulation draws
#'
#' Solves `(I - rho)^-1 (gamma %*% innovations + delta_0)` to project
#' standard innovations and propagate initial offsets forward in time.
#'
#' @param i_minus_rho Sparse or dense square matrix `(I - rho)`.
#' @param gamma Sparse or dense square matrix `gamma`.
#' @param innovations Optional vector of standard-normal random variates or zeros.
#' @param initial_offset Optional numeric or AD vector of initial offsets per variable.
#' @param n_times Positive integer number of time steps (required if `initial_offset` provided).
#' @return Projected state vector.
#' @export
gmrf_solve_system <- function(
  i_minus_rho,
  gamma = NULL,
  innovations = NULL,
  initial_offset = numeric(0),
  n_times = NULL
) {
  "[<-" <- RTMB::ADoverload("[<-")
  n_total <- nrow(i_minus_rho)
  rhs <- rep(0, n_total)

  if (!is.null(innovations) && !is.null(gamma)) {
    rhs <- rhs + as.vector(gamma %*% as.vector(innovations))
  }

  if (length(initial_offset) > 0 && !is.null(n_times)) {
    first_time_index <- (seq_along(initial_offset) - 1) * n_times + 1
    offset <- rep(0, n_total)
    offset[first_time_index] <- initial_offset
    rhs <- rhs + offset
  }

  as.vector(Matrix::solve(i_minus_rho, rhs))
}

#' Rescale GMRF path matrices for constant variance options
#'
#' The linear structural equation model is formulated as
#' `(I - rho) x = gamma e`, where `rho` represents directed paths and `gamma`
#' represents covariance paths. This function rescales matrices under different
#' variance assumptions: `"conditional"` leaves both unchanged, `"marginal"`
#' standardizes states to the marginal variance implied by `gamma`, and
#' `"diagonal"` adjusts `diag(gamma)` so marginal variances equal
#' `diag(gamma)^2`.
#'
#' @param i_minus_rho Sparse or dense square matrix `(I - rho)`.
#' @param gamma Sparse or dense square matrix `gamma`.
#' @param constant_variance Character scalar; one of `"conditional"`,
#'   `"marginal"`, or `"diagonal"`.
#' @return A named list with modified matrices `i_minus_rho` and `gamma`.
#' @noRd
gmrf_rescale_variance <- function(
  i_minus_rho,
  gamma,
  constant_variance = c("conditional", "marginal", "diagonal")
) {
  "[<-" <- RTMB::ADoverload("[<-")
  constant_variance <- rlang::arg_match(constant_variance)
  if (constant_variance == "conditional") {
    return(list(i_minus_rho = i_minus_rho, gamma = gamma))
  }

  n_states <- nrow(i_minus_rho)
  squared_inverse <- gmrf_square_entries(Matrix::solve(i_minus_rho))
  if (constant_variance == "marginal") {
    ones <- matrix(1, nrow = n_states, ncol = 1)
    conditional_variance <- Matrix::t(gmrf_square_entries(gamma)) %*% ones
    marginal_variance <- Matrix::solve(squared_inverse, conditional_variance)
    i_minus_rho <- sparse_diag(
      1 / sqrt(as.vector(marginal_variance))
    ) %*% i_minus_rho
    gamma <- sparse_diag(
      1 / sqrt(as.vector(conditional_variance))
    ) %*% gamma
  } else {
    target_variance <- Matrix::diag(gamma)^2
    marginal_variance <- Matrix::solve(squared_inverse, target_variance)
    Matrix::diag(gamma) <- sqrt(as.vector(marginal_variance))
  }
  list(i_minus_rho = i_minus_rho, gamma = gamma)
}

#' Log probability density of a GMRF given its mean and sparse precision
#'
#' Evaluates the log probability density under a multivariate normal
#' distribution parameterized by mean vector and sparse precision matrix `Q`
#' via [RTMB::dgmrf()].
#'
#' @param values State values vector (numeric or AD).
#' @param mean Mean vector of the same length as `values`.
#' @param precision Sparse precision matrix `Q`.
#' @return Scalar log probability density.
#' @noRd
gmrf_lpdf <- function(values, mean, precision) {
  RTMB::dgmrf(
    as.vector(values),
    mu = as.vector(mean),
    Q = precision,
    log = TRUE
  )
}

#' Draw sample realizations from a GMRF
#'
#' Draws sample realizations from `Normal(mean, Q^-1)` by Cholesky
#' factorization of the precision matrix `Q = R'R` and backsolving `R x = z`.
#'
#' @param n_draws Positive integer number of sample realizations to draw.
#' @param mean Numeric mean vector.
#' @param precision Square precision matrix `Q`.
#' @return A matrix with `length(mean)` rows and `n_draws` columns.
#' @noRd
gmrf_draw <- function(n_draws = 1, mean, precision) {
  upper_cholesky <- chol(as.matrix(precision))
  standard_normal <- matrix(
    stats::rnorm(length(mean) * n_draws),
    nrow = length(mean),
    ncol = n_draws
  )
  backsolve(upper_cholesky, standard_normal) + as.vector(mean)
}