# Run in fresh R from the candidate root with the historical native checkout.
generate_native_projection_oracle <- function(native_source, output) {
  stopifnot(!"FIMS" %in% loadedNamespaces(), !file.exists(output))
  generator <- file.path("data-raw", "generate_native_projection_oracle.R")
  harness <- file.path("data-raw", "benchmark_backends.R")
  helpers <- new.env(parent = globalenv())
  source(harness, local = helpers)
  bundle <- helpers[["benchmark_case"]](normalizePath("."), "full",
    list("iter-max" = 400L, "eval-max" = 1000L, "restarts" = 3L))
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
    bundle[["native_provenance"]][["native_dll_md5"]]))
  historical_parameters <- bundle[["parameters"]] |>
    dplyr::mutate(estimation_type = dplyr::if_else(
      .data$estimation_type == "random_effects", "fixed_effects", .data$estimation_type
    ))
  historical_data <- bundle[["data"]]
  terminal_year <- max(historical_data[["timing"]][historical_data[["type"]] == "catch"])
  forecast_years <- terminal_year + seq_len(5L)
  anchor <- historical_data |>
    dplyr::filter(.data$type == "catch", .data$timing == terminal_year) |>
    dplyr::mutate(timing = max(forecast_years), observed = -999)
  weights <- historical_data |> dplyr::filter(.data$type == "weight_at_age")
  future_weights <- purrr::map_dfr(max(weights[["timing"]]) + seq_len(5L),
    \(year) weights |> dplyr::filter(.data$timing == max(.data$timing)) |>
      dplyr::mutate(timing = year))
  projection_data <- dplyr::bind_rows(historical_data, anchor, future_weights) |>
    FIMS::FIMSFrame() |> FIMS::get_data() |>
    dplyr::group_by(.data$type, .data$fleet) |>
    tidyr::fill(dplyr::all_of("uncertainty"), .direction = "downup") |>
    dplyr::ungroup()
  capture <- function(name, fishing_mortality = NULL) {
    progress(paste("native point projection", name))
    data <- if (is.null(fishing_mortality)) historical_data else projection_data
    parameters <- historical_parameters
    if (!is.null(fishing_mortality)) {
      future_parameters <- purrr::map_dfr(forecast_years, \(year) {
        historical_parameters |>
          dplyr::filter(!is.na(.data$timing), .data$timing == terminal_year) |>
          dplyr::mutate(
            timing = year,
            estimation_type = "constant",
            value = dplyr::case_when(
              .data$module_name == "Recruitment" & .data$label == "log_devs" ~ 0,
              .data$module_name == "Fleet" & .data$label == "log_Fmort" &
                .data$fleet == "fleet1" ~ log(fishing_mortality),
              .default = .data$value
            ),
            distribution_type = NA_character_, distribution = NA_character_
          )
      })
      parameters <- dplyr::bind_rows(parameters, future_parameters)
    }
    FIMS::clear()
    frame <- FIMS::FIMSFrame(data)
    input <- FIMS::initialize_fims(parameters, frame, backend = "tmb")
    fit <- FIMS::fit_fims(input, optimize = FALSE, get_sd = FALSE)
    report <- FIMS::get_report(fit)
    stopifnot(all(is.finite(unlist(report))), is.finite(report[["jnll"]]))
    result <- list(name = name, fishing_mortality = fishing_mortality,
      data = data, parameters = parameters, n_years = FIMS::get_n_years(frame),
      report = report, estimates = FIMS::get_estimates(fit))
    saveRDS(result, paste0(output, ".", name, ".rds"), version = 3)
    progress(paste(name, "years", result[["n_years"]], "joint",
      format(report[["jnll"]], digits = 17)))
    result
  }
  baseline <- capture("baseline")
  scenarios <- list(low = capture("low", 0.1), high = capture("high", 0.5))
  log_sd <- historical_parameters |>
    dplyr::filter(.data$module_name == "Recruitment", .data$label == "log_sd") |>
    dplyr::pull(.data$value)
  forecast_process_nll <- -sum(stats::dnorm(rep(0, 5L), 0, exp(log_sd), log = TRUE))
  stopifnot(baseline[["n_years"]] == 30L,
    all(purrr::map_int(scenarios, "n_years") == 35L),
    all(abs(purrr::map_dbl(scenarios, \(point) point[["report"]][["jnll"]]) -
      baseline[["report"]][["jnll"]] - forecast_process_nll) < 1e-8))
  source_files <- list.files(file.path(native_source, "R"), "\\.R$", full.names = TRUE)
  hashes <- tools::md5sum(source_files)
  names(hashes) <- basename(names(hashes))
  fixture <- file.path("tests", "testthat", "fixtures", "native-full-model-oracle.rds")
  result <- list(provenance = list(
    native_declared_revision = bundle[["native_provenance"]][["revision"]],
    native_dll_md5 = unname(tools::md5sum(dll)), native_R_source_md5 = as.list(hashes),
    input_fixture_md5 = unname(tools::md5sum(fixture)),
    generator_md5 = unname(tools::md5sum(generator)),
    harness_md5 = unname(tools::md5sum(harness)),
    R = R.version.string, TMB = as.character(utils::packageVersion("TMB")),
    workflow = "FIMSFrame -> initialize_fims -> fit_fims(optimize=FALSE,get_sd=FALSE)",
    method = paste("Conditional point forecasts at the full native fitted parameter values.",
      "Historical random modes are evaluated as fixed effects, without optimization",
      "or uncertainty; original process metadata is retained.",
      "Five future zero deviations and fishing mortalities are constant.",
      "Carry forward terminal natural mortality and biological weights.",
      "Retain both fleets, age/length observations and static conversion rows.",
      "Missing observation uncertainties carry forward within each stream.",
      "Preserve the historical native process density on constant deviations;",
      "its five extra normal terms are checked analytically, separately from",
      "missing observation likelihoods. No Julia evaluation or native source edits."),
    threads = as.list(Sys.getenv(c("JULIA_NUM_THREADS", "OPENBLAS_NUM_THREADS",
      "OMP_NUM_THREADS", "MKL_NUM_THREADS")))),
    forecast_years = forecast_years, forecast_process_nll = forecast_process_nll,
    baseline = baseline, scenarios = scenarios)
  portable <- function(value) {
    stopifnot(!typeof(value) %in% c("externalptr", "weakref", "environment", "closure"))
    if (is.character(value)) stopifnot(!any(grepl(
      "Users|AppData|copilot-worktrees", value, ignore.case = TRUE), na.rm = TRUE))
    if (is.list(value)) invisible(purrr::walk(value, portable))
    if (length(attributes(value))) invisible(purrr::walk(attributes(value), portable))
  }
  portable(result)
  saveRDS(result, output, compress = "xz", version = 3)
  FIMS::clear()
  progress("native projection reference complete")
  invisible(result)
}

if (sys.nframe() == 0L) {
  arguments <- commandArgs(TRUE)
  if (length(arguments) != 2L) stop("Supply native checkout and NEW output RDS path.")
  generate_native_projection_oracle(arguments[[1]], arguments[[2]])
}
