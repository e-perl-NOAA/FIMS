# Run in fresh R from the candidate root with the historical native checkout.
generate_native_retrospective_oracle <- function(native_source, output) {
  stopifnot(!"FIMS" %in% loadedNamespaces(), !file.exists(output))
  generator <- file.path("data-raw", "generate_native_retrospective_oracle.R")
  harness <- file.path("data-raw", "benchmark_backends.R")
  helpers <- new.env(parent = globalenv())
  source(harness, local = helpers)
  bundle <- helpers[["benchmark_case"]](normalizePath("."), "full",
    list("iter-max" = 400L, "eval-max" = 1000L, "restarts" = 3L))
  polishing_control <- list(rel.tol = 1e-12, sing.tol = 1e-15)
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
    bundle[["native_provenance"]][["native_dll_md5"]]), is.null(bundle[["priors"]]))
  trace("sdreport", where = asNamespace("TMB"), print = FALSE,
    tracer = quote(getJointPrecision <- TRUE))
  on.exit(untrace("sdreport", where = asNamespace("TMB")), add = TRUE)
  observation_years <- bundle[["data"]] |>
    dplyr::filter(!.data$type %in% c("weight_at_age", "age_to_length_conversion")) |>
    dplyr::pull(.data$timing)
  original_end <- max(observation_years)
  capture <- function(peel) {
    terminal_year <- original_end - peel
    data <- bundle[["data"]]
    parameters <- bundle[["parameters"]]
    if (peel > 0L) {
      # Construct the reference independently, not with the candidate peel helper.
      data <- data |>
        dplyr::filter(
          .data$type == "age_to_length_conversion" | is.na(.data$timing) |
            .data$timing <= terminal_year +
              dplyr::if_else(.data$type == "weight_at_age", 1, 0)
        )
      parameters <- parameters |>
        dplyr::filter(is.na(.data$timing) | .data$timing <= terminal_year)
    }
    expected <- c(fixed_effects = 49L - peel, random_effects = 29L - peel)
    stopifnot(sum(parameters[["estimation_type"]] %in% "fixed_effects") == expected[[1]],
      sum(parameters[["estimation_type"]] %in% "random_effects") == expected[[2]])
    progress(paste("native peel", peel, "terminal year", terminal_year,
      "fixed", expected[[1]], "random", expected[[2]], "initialization"))
    FIMS::clear()
    frame <- FIMS::FIMSFrame(data)
    stopifnot(FIMS::get_end_year(frame) == terminal_year,
      FIMS::get_n_years(frame) == 30L - peel)
    input <- FIMS::initialize_fims(parameters, frame, backend = "tmb")
    optimizer_controls <- list()
    select_control <- function() {
      call <- length(optimizer_controls) + 1L
      stopifnot(call <= 4L)
      # Polish native contrasts, then confirm with the original stopping controls.
      control <- if (call < 4L) {
        utils::modifyList(bundle[["control"]], polishing_control)
      } else {
        bundle[["control"]]
      }
      optimizer_controls[[call]] <<- control
      control
    }
    trace("try_nlminb", where = asNamespace("FIMS"), print = FALSE,
      tracer = substitute(control_list <- SELECT(),
        list(SELECT = select_control)))
    on.exit(untrace("try_nlminb", where = asNamespace("FIMS")), add = TRUE)
    progress(paste("native peel", peel, "fit with complete uncertainty"))
    fit <- FIMS::fit_fims(input, get_sd = TRUE, save_sd = TRUE,
      number_of_loops = bundle[["restarts"]], control = bundle[["control"]],
      getReportCovariance = FALSE)
    stopifnot(length(optimizer_controls) == 4L,
      identical(optimizer_controls[[4L]], bundle[["control"]]))
    peel_bundle <- bundle
    peel_bundle[["parameters"]] <- parameters
    peel_bundle[["data"]] <- data
    peel_bundle[["counts"]] <- expected
    result <- helpers[["benchmark_extract"]](fit, input, "native",
      input[["parameters"]], peel_bundle)
    chol(result[["covariance"]])
    stopifnot(length(unique(result[["derived"]][["label"]])) == 32L,
      all(result[["derived"]][["year_i"]] <= 31L - peel, na.rm = TRUE))
    progress(paste("native peel", peel, "complete; marginal",
      format(result[["marginal"]], digits = 16), "joint",
      format(result[["joint"]], digits = 16), "gradient", result[["max_gradient"]]))
    snapshot <- list(peel = peel, terminal_year = terminal_year,
      n_years = FIMS::get_n_years(frame), data = data, parameters = parameters,
      priors = NULL, optimizer_controls = optimizer_controls, result = result)
    saveRDS(snapshot, paste0(output, ".peel-", peel, ".rds"), compress = "xz")
    snapshot
  }
  points <- purrr::map(0:1, capture)
  native_sources <- list.files(file.path(native_source, "R"), "\\.R$", full.names = TRUE)
  source_md5 <- tools::md5sum(native_sources)
  names(source_md5) <- basename(names(source_md5))
  fixtures <- c("native-backend-oracle.rds", "native-full-model-oracle.rds",
    "native-full-uncertainty-oracle.rds")
  fixture_md5 <- tools::md5sum(file.path("tests", "testthat", "fixtures", fixtures))
  names(fixture_md5) <- fixtures
  result <- list(provenance = list(
    native_declared_revision = bundle[["native_provenance"]][["revision"]],
    native_dll_md5 = unname(tools::md5sum(dll)), native_R_source_md5 = as.list(source_md5),
    input_fixture_md5 = as.list(fixture_md5),
    generator_md5 = unname(tools::md5sum(generator)),
    harness_md5 = unname(tools::md5sum(harness)),
    R = R.version.string, TMB = as.character(utils::packageVersion("TMB")),
    optimizer_control = bundle[["control"]], maximum_restarts = bundle[["restarts"]],
    polishing_control = polishing_control,
    method = paste("Fresh historical native zero/one-year full-model peels.",
      "P3/P6 full-precision starts and estimation masks; no parameter resetting.",
      "Initial native optimization and first two restarts polish at relative",
      "objective/singularity tolerances 1e-12/1e-15; the final restart confirms",
      "convergence with the original native stopping controls.",
      "All observations end at the peeled terminal year; weights retain one extra year.",
      "Time-indexed parameters are shortened; static conversion rows remain.",
      "Complete native joint precision and AD report uncertainty.",
      "The full reference has no parameter priors; no Julia evaluation or native source edits.")),
    data = bundle[["data"]], parameters = bundle[["parameters"]], priors = NULL,
    points = points)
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
  generate_native_retrospective_oracle(arguments[[1]], arguments[[2]])
}
