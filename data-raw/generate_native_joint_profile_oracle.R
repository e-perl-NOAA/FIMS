# Run in fresh R from the candidate root with the historical native checkout.
generate_native_joint_profile_oracle <- function(native_source, output) {
  stopifnot(!"FIMS" %in% loadedNamespaces(), !file.exists(output))
  generator <- file.path("data-raw", "generate_native_joint_profile_oracle.R")
  fixture <- file.path("tests", "testthat", "fixtures", "native-configuration-oracle.rds")
  reference <- readRDS(fixture)
  source_case <- reference[["cases"]][["EWAA-joint-priors"]]
  progress <- function(message) {
    cat(message, "\n")
    cat(message, "\n", file = paste0(output, ".progress"), append = TRUE)
  }
  utils::Rprof(paste0(output, ".Rprof"), interval = 0.02)
  on.exit(utils::Rprof(NULL), add = TRUE)
  options(FIMS.disable_julia = TRUE)
  pkgload::load_all(native_source, compile = FALSE, quiet = TRUE, helpers = FALSE)
  dll <- getLoadedDLLs()[["FIMS"]][["path"]]
  stopifnot(identical(unname(tools::md5sum(dll)),
    reference[["provenance"]][["native_dll_md5"]]))
  input <- FIMS::initialize_fims(source_case[["parameters"]],
    FIMS::FIMSFrame(source_case[["data"]]), backend = "tmb")
  initial_fit <- FIMS::fit_fims(input, optimize = FALSE, get_sd = FALSE)
  metadata <- FIMS::get_estimates(initial_fit)
  objective <- FIMS::get_obj(initial_fit)
  native_names <- c(names(objective[["par"]]),
    names(FIMS::get_random_names(input[["parameters"]][["re"]])))
  native_keys <- purrr::map_chr(strsplit(native_names, ".", fixed = TRUE),
    \(parts) paste(parts[1:4], collapse = "."))
  metadata_keys <- metadata |>
    dplyr::transmute(key = paste(.data$module_name, .data$module_id,
      .data$label, .data$parameter_id, sep = ".")) |> dplyr::pull(.data$key)
  keys <- c("module_name", "fleet", "label", "year_i", "age", "length")
  parameter_rows <- metadata[match(native_keys, metadata_keys), keys] |>
    dplyr::mutate(estimation_type = c(rep("fixed_effects", 6L), rep("random_effects", 4L)),
      transform = "identity")
  stopifnot(!anyNA(parameter_rows[["module_name"]]),
    identical(parameter_rows, source_case[["parameters_table"]][names(parameter_rows)]))
  fixed_count <- length(objective[["par"]])
  profile_slot <- which(parameter_rows[["module_name"]] == "Recruitment" &
    parameter_rows[["label"]] == "log_rzero")
  stopifnot(fixed_count == 6L, length(input[["parameters"]][["p"]]) == 6L,
    length(input[["parameters"]][["re"]]) == 4L, length(profile_slot) == 1L)
  priors <- source_case[["priors"]]
  prior_locations <- parameter_rows |>
    dplyr::mutate(coordinate = dplyr::row_number()) |>
    dplyr::rename(timing = "year_i") |>
    dplyr::select(dplyr::all_of(c("module_name", "fleet", "label", "timing", "age", "coordinate")))
  prior_indices <- priors |>
    dplyr::left_join(prior_locations,
      by = c("module_name", "fleet", "label", "timing", "age"), relationship = "many-to-one") |>
    dplyr::pull(.data$coordinate)
  stopifnot(nrow(priors) == 6L, !anyNA(prior_indices),
    all(prior_indices <= fixed_count), !anyDuplicated(prior_indices),
    all(priors[["distribution"]] %in% c("dnorm", "dlnorm")))
  prior <- function(fixed) {
    values <- fixed[prior_indices]
    normal <- priors[["distribution"]] == "dnorm"
    components <- score <- numeric(length(values))
    components[normal] <- -stats::dnorm(values[normal], priors[["mean"]][normal],
      priors[["sd"]][normal], log = TRUE)
    components[!normal] <- -stats::dlnorm(values[!normal], priors[["mean"]][!normal],
      priors[["sd"]][!normal], log = TRUE)
    score[normal] <- (values[normal] - priors[["mean"]][normal]) / priors[["sd"]][normal]^2
    score[!normal] <- (1 + (log(values[!normal]) - priors[["mean"]][!normal]) /
      priors[["sd"]][!normal]^2) / values[!normal]
    gradient <- numeric(fixed_count)
    gradient[prior_indices] <- score
    list(components = components, value = sum(components), gradient = gradient)
  }
  capture <- function(value = NULL) {
    progress(if (is.null(value)) "optimize unrestricted joint model" else
      paste("profile log_rzero", format(value, digits = 16)))
    parameters <- input[["parameters"]]
    map <- input[["map"]]
    active_fixed <- seq_len(fixed_count)
    if (!is.null(value)) {
      parameters[["p"]][[profile_slot]] <- value
      fixed_map <- seq_len(fixed_count)
      fixed_map[[profile_slot]] <- NA_integer_
      map[["p"]] <- factor(fixed_map)
      active_fixed <- setdiff(active_fixed, profile_slot)
    }
    integrated <- TMB::MakeADFun(data = list(), parameters = parameters, map = map,
      random = "re", DLL = "FIMS", silent = TRUE)
    joint <- TMB::MakeADFun(data = list(), parameters = parameters, map = map,
      random = NULL, DLL = "FIMS", silent = TRUE)
    expand_fixed <- function(fixed) {
      result <- unname(unlist(parameters[["p"]]))
      result[active_fixed] <- fixed
      result
    }
    fn <- \(fixed) integrated[["fn"]](fixed) + prior(expand_fixed(fixed))[["value"]]
    gr <- \(fixed) as.numeric(integrated[["gr"]](fixed)) +
      prior(expand_fixed(fixed))[["gradient"]][active_fixed]
    lower <- rep(-Inf, length(active_fixed))
    positive <- match(prior_indices[priors[["distribution"]] == "dlnorm"], active_fixed)
    lower[positive[!is.na(positive)]] <- .Machine[["double.eps"]]
    optimum <- stats::nlminb(integrated[["par"]], fn, gr, lower = lower,
      control = list(iter.max = 400, eval.max = 1000))
    for (restart in seq_len(3L)) {
      if (optimum[["convergence"]] == 0L && max(abs(gr(optimum[["par"]]))) < 1e-4) break
      optimum <- stats::nlminb(optimum[["par"]], fn, gr, lower = lower,
        control = list(iter.max = 400, eval.max = 1000))
    }
    gradient <- gr(optimum[["par"]])
    stopifnot(optimum[["convergence"]] == 0L, max(abs(gradient)) < 1e-3)
    hessian <- stats::optimHess(optimum[["par"]], fn, gr,
      control = list(ndeps = rep(1e-4, length(active_fixed))))
    check_hessian <- stats::optimHess(optimum[["par"]], fn, gr,
      control = list(ndeps = rep(5e-5, length(active_fixed))))
    stopifnot(isTRUE(all.equal(chol2inv(chol(hessian)),
      chol2inv(chol(check_hessian)), tolerance = 1e-5)))
    uncertainty <- TMB::sdreport(integrated, par.fixed = optimum[["par"]],
      hessian.fixed = hessian, getJointPrecision = TRUE, getReportCovariance = FALSE)
    stopifnot(uncertainty[["pdHess"]])
    covariance <- unname(as.matrix(solve(uncertainty[["jointPrecision"]])))
    chol(covariance)
    fn(optimum[["par"]])
    full <- unname(integrated[["env"]][["last.par"]])
    full_fixed <- expand_fixed(optimum[["par"]])
    random <- seq.int(length(active_fixed) + 1L, length(full))
    joint_gradient <- as.numeric(joint[["gr"]](full))
    joint_hessian <- joint[["he"]](full)
    stopifnot(max(abs(joint_gradient[random])) < 1e-6)
    report <- joint[["report"]](full)
    prior_components <- prior(full_fixed)[["components"]]
    report[["jnll"]] <- as.numeric(report[["jnll"]]) + sum(prior_components)
    adjustment <- sum(log(diag(chol(joint_hessian[random, random])))) -
      length(random) * log(2 * pi) / 2
    stopifnot(abs(fn(optimum[["par"]]) - report[["jnll"]] - adjustment) < 1e-8,
      abs(sum(report[["nll_components"]]) + sum(prior_components) - report[["jnll"]]) < 1e-8)
    parameters_table <- parameter_rows[c(active_fixed, 7:10), ] |>
      dplyr::mutate(estimated = full, uncertainty = sqrt(diag(covariance)))
    report_summary <- summary(uncertainty, "report")
    report_rows <- tibble::tibble(label = rownames(report_summary),
      estimate = report_summary[, "Estimate"], uncertainty = report_summary[, "Std. Error"]) |>
      dplyr::group_by(.data$label) |> dplyr::mutate(oracle_id = dplyr::row_number()) |>
      dplyr::ungroup()
    derived <- source_case[["derived"]] |> dplyr::select(dplyr::all_of(keys)) |>
      dplyr::group_by(.data$label) |> dplyr::mutate(oracle_id = dplyr::row_number()) |>
      dplyr::ungroup() |>
      dplyr::left_join(report_rows, by = c("label", "oracle_id"), relationship = "one-to-one") |>
      dplyr::select(-dplyr::all_of("oracle_id"))
    stopifnot(nrow(derived) == 2216L, all(is.finite(derived[["uncertainty"]])))
    progress(paste("convergence", optimum[["convergence"]], "gradient", max(abs(gradient)),
      "marginal", format(optimum[["objective"]], digits = 16)))
    list(value = value, marginal = optimum[["objective"]], report = report,
      prior_nll_components = prior_components, full_fixed = unname(full_fixed),
      parameters_table = parameters_table, covariance = covariance, derived = derived,
      optimum = optimum, gradient = gradient, joint_gradient = joint_gradient,
      joint_hessian = joint_hessian, fixed_hessian = hessian, check_fixed_hessian = check_hessian,
      laplace_adjustment = adjustment)
  }
  base <- capture()
  stopifnot(abs(base[["marginal"]] - source_case[["marginal"]]) < 1e-6,
    isTRUE(all.equal(base[["parameters_table"]][["estimated"]],
      source_case[["parameters_table"]][["estimated"]], tolerance = 1e-4)))
  offsets <- c(-0.1, 0, 0.1)
  values <- base[["full_fixed"]][[profile_slot]] + offsets
  points <- purrr::map(values, capture)
  stopifnot(which.min(purrr::map_dbl(points, "marginal")) == 2L,
    abs(points[[2]][["marginal"]] - base[["marginal"]]) < 1e-6,
    max(abs(points[[1]][["full_fixed"]][-profile_slot] -
      points[[3]][["full_fixed"]][-profile_slot])) > 1e-3,
    max(abs(tail(points[[1]][["parameters_table"]][["estimated"]], 4L) -
      tail(points[[3]][["parameters_table"]][["estimated"]], 4L))) > 1e-3)
  native_sources <- list.files(file.path(native_source, "R"), "\\.R$", full.names = TRUE)
  source_md5 <- tools::md5sum(native_sources)
  names(source_md5) <- basename(names(source_md5))
  result <- list(provenance = list(
    native_declared_revision = reference[["provenance"]][["revision"]],
    native_dll_md5 = unname(tools::md5sum(dll)), native_R_source_md5 = as.list(source_md5),
    input_fixture_md5 = unname(tools::md5sum(fixture)),
    generator_md5 = unname(tools::md5sum(generator)),
    R = R.version.string, TMB = as.character(utils::packageVersion("TMB")),
    optimizer_control = list(iter.max = 400L, eval.max = 1000L, maximum_restarts = 3L),
    method = paste("Fresh native Laplace fits with independent R fixed-effect priors.",
      "Six fixed/four random unrestricted, five fixed/four random at each of three held log_rzero values.",
      "Held parameter mapped constant in native TMB; its prior remains in the objective.",
      "Complete covariance and native AD report uncertainty; halved Hessian step check.",
      "No Julia evaluation, native source changes or compilation.")),
    data = source_case[["data"]], parameters = source_case[["parameters"]], priors = priors,
    profile = list(module_name = "Recruitment", parameter_name = "log_rzero",
      offsets = offsets, values = values), base = base, points = points)
  portable <- function(value) {
    stopifnot(!typeof(value) %in% c("externalptr", "weakref", "environment", "closure"))
    if (is.character(value)) stopifnot(!any(grepl(
      "Users|AppData|copilot-worktrees", value, ignore.case = TRUE), na.rm = TRUE))
    if (is.list(value)) invisible(purrr::walk(value, portable))
    if (length(attributes(value))) invisible(purrr::walk(attributes(value), portable))
  }
  portable(result)
  saveRDS(result, output, compress = "xz")
  progress(paste("saved", basename(output)))
  invisible(result)
}

if (sys.nframe() == 0L) {
  arguments <- commandArgs(TRUE)
  if (length(arguments) != 2L) stop("Supply native checkout and NEW output RDS path.")
  generate_native_joint_profile_oracle(arguments[[1]], arguments[[2]])
}
