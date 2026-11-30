test_that("high-level Julia projections preserve missing data and fishing scenarios", {
  skip_if(Sys.getenv("FIMS_RUN_JULIA_INTEGRATION") != "true",
    "Set FIMS_RUN_JULIA_INTEGRATION=true to exercise real Julia projections.")
  raw <- data_big |>
    dplyr::filter(
      !.data$type %in% c("length_comp", "age_to_length_conversion"),
      dplyr::if_else(.data$type == "weight_at_age", .data$timing <= 6, .data$timing <= 3)
    ) |>
    dplyr::add_row(type = "catch", fleet = "fleet1", timing = 5,
      observed = -999, unit = "mt",
      uncertainty = "~ dlnorm(meanlog = log_catch_expected, sdlog = 0.1)")
  data <- FIMSFrame(raw)
  parameters <- setup_default_parameters(data) |>
    dplyr::mutate(estimation_type = "constant")
  reports <- lapply(c(0.1, 0.5), function(fishing_mortality) {
    scenario <- parameters |>
      dplyr::mutate(value = dplyr::if_else(
        .data$label == "log_Fmort" & .data$fleet == "fleet1" & .data$timing > 3,
        log(fishing_mortality), .data$value
      ))
    input <- initialize_fims(scenario, data)
    observed <- attr(input, "julia_input")[["data"]][["observed_catch"]]
    expect_true(all(observed[4:5, ] == -999))
    fit <- fit_fims(input, optimize = FALSE, get_sd = FALSE)
    report <- get_report(fit)
    expect_length(report[["biomass"]][[1]], 6L)
    expect_true(all(is.finite(report[["spawning_biomass"]][[1]])))
    simulated <- get_obj(fit)[["simulate"]]()
    expect_equal(simulated[["observed_catch"]][4:5, ], observed[4:5, ])
    clear()
    report
  })
  expect_gt(tail(reports[[1]][["spawning_biomass"]][[1]], 1),
    tail(reports[[2]][["spawning_biomass"]][[1]], 1))
  expect_lt(reports[[1]][["total_catch_numbers"]][[1]][[4]],
    reports[[2]][["total_catch_numbers"]][[1]][[4]])
})

test_that("native full-model projection reference retains five-year scenario layouts", {
  reference <- readRDS(testthat::test_path("fixtures", "native-projection-oracle.rds"))
  provenance <- reference[["provenance"]]
  historical <- readRDS(testthat::test_path("fixtures", "native-backend-oracle.rds"))
  expect_identical(provenance[["native_dll_md5"]],
    historical[["provenance"]][["native_dll_md5"]])
  expect_equal(reference[["baseline"]][["report"]][["jnll"]],
    readRDS(testthat::test_path("fixtures", "native-full-model-oracle.rds"))[["joint"]],
    tolerance = 1e-8)
  expect_identical(provenance[["input_fixture_md5"]], unname(tools::md5sum(
    testthat::test_path("fixtures", "native-full-model-oracle.rds"))))
  expect_equal(reference[["forecast_years"]], 31:35)
  expect_equal(reference[["baseline"]][["n_years"]], 30L)
  for (scenario in reference[["scenarios"]]) {
    data <- FIMSFrame(scenario[["data"]])
    expect_equal(get_n_years(data), 35L)
    expect_equal(get_n_ages(data), 12L)
    expect_equal(get_n_lengths(data), 23L)
    expect_identical(get_fleets(data), c("fleet1", "survey1"))
    expect_setequal(unique(scenario[["data"]][["type"]]),
      unique(reference[["baseline"]][["data"]][["type"]]))
    future_parameters <- scenario[["parameters"]] |>
      dplyr::filter(.data$timing > 30)
    expect_equal(nrow(future_parameters), 75L)
    expect_true(all(future_parameters[["estimation_type"]] == "constant"))
    expect_true(all(is.na(future_parameters[["distribution"]])))
    fishing <- future_parameters |>
      dplyr::filter(.data$label == "log_Fmort", .data$fleet == "fleet1")
    expect_equal(fishing[["timing"]], 31:35)
    expect_equal(exp(fishing[["value"]]), rep(scenario[["fishing_mortality"]], 5L))
    expect_equal(scenario[["report"]][["jnll"]] -
      reference[["baseline"]][["report"]][["jnll"]],
      reference[["forecast_process_nll"]], tolerance = 1e-8)
  }
})

test_that("real Julia full-model five-year projections match independent native scenarios", {
  skip_if(Sys.getenv("FIMS_RUN_JULIA_INTEGRATION") != "true",
    "Set FIMS_RUN_JULIA_INTEGRATION=true to exercise real Julia projections.")
  reference <- readRDS(testthat::test_path("fixtures", "native-projection-oracle.rds"))
  cases <- c(list(baseline = reference[["baseline"]]), reference[["scenarios"]])
  point_results <- list()
  for (name in names(cases)) {
    native <- cases[[name]]
    frame <- FIMSFrame(native[["data"]])
    input <- initialize_fims(native[["parameters"]], frame)
    serialized <- attr(input, "julia_input")[["data"]]
    n_years <- native[["n_years"]]
    expect_equal(serialized[["n_years"]], n_years)
    for (field in c("observed_catch", "observed_index")) {
      expect_equal(dim(serialized[[field]]), c(n_years, 2L))
    }
    expect_equal(dim(serialized[["observed_age_comp"]]), c(n_years, 12L, 2L))
    expect_equal(dim(serialized[["observed_length_comp"]]), c(n_years, 23L, 2L))
    if (name != "baseline") {
      for (field in c("observed_catch", "observed_index")) {
        expect_true(all(serialized[[field]][31:35, ] == -999))
      }
      for (field in c("observed_age_comp", "observed_length_comp")) {
        expect_true(all(serialized[[field]][31:35, , ] == -999))
      }
    }
    fit <- fit_fims(input, optimize = FALSE, get_sd = FALSE)
    expect_equal(get_number_of_parameters(fit),
      c(fixed_effects = 78L, random_effects = 0L))
    report <- get_report(fit)
    estimates <- get_estimates(fit)
    for (field in setdiff(names(native[["report"]]), "nll_components")) {
      actual <- as.numeric(unlist(report[[field]], use.names = FALSE))
      expected <- as.numeric(unlist(native[["report"]][[field]], use.names = FALSE))
      expect_true(all(is.finite(actual)), info = paste(name, field))
      expect_equal(actual, expected, tolerance = 1e-8, info = paste(name, field))
    }
    expect_equal(sort(report[["nll_components"]]),
      sort(native[["report"]][["nll_components"]]), tolerance = 1e-8)
    expect_equal(sum(report[["nll_components"]]), report[["jnll"]], tolerance = 1e-8)
    expect_length(report[["numbers_at_age"]][[1]], (n_years + 1L) * 12L)
    for (field in c("biomass", "spawning_biomass", "expected_recruitment",
      "unfished_biomass", "unfished_spawning_biomass", "spawning_biomass_ratio")) {
      expect_length(report[[field]][[1]], n_years + 1L)
    }
    for (field in c("catch_expected", "index_expected", "catch_numbers",
      "index_numbers", "catch_weight", "index_weight")) {
      expect_equal(lengths(report[[field]]), rep(n_years, 2L))
    }
    for (field in c("catch_numbers_at_age", "index_numbers_at_age",
      "catch_weight_at_age", "index_weight_at_age", "agecomp_expected",
      "agecomp_proportion")) {
      expect_equal(lengths(report[[field]]), rep(n_years * 12L, 2L))
    }
    for (field in c("catch_numbers_at_length", "index_numbers_at_length",
      "lengthcomp_expected", "lengthcomp_proportion")) {
      expect_equal(lengths(report[[field]]), rep(n_years * 23L, 2L))
    }
    expect_equal(dim(report[["catch_numbers_at_age_by_fleet"]][[1]]),
      c(n_years, 12L, 2L))
    expect_equal(dim(report[["lengthcomp_expected_by_fleet"]][[1]]),
      c(n_years, 23L, 2L))
    keys <- c("module_name", "fleet", "label", "year_i", "age", "length")
    native_rows <- native[["estimates"]] |>
      dplyr::filter(.data$estimation_type == "derived_quantity") |>
      dplyr::select(dplyr::all_of(keys))
    actual_rows <- estimates |>
      dplyr::filter(.data$estimation_type == "derived_quantity",
        .data$label %in% native_rows[["label"]]) |>
      dplyr::select(dplyr::all_of(keys))
    expect_equal(nrow(dplyr::inner_join(actual_rows, native_rows,
      by = keys, relationship = "one-to-one")), nrow(native_rows))
    derived <- estimates |>
      dplyr::filter(.data$estimation_type == "derived_quantity")
    expect_true(all(is.finite(derived[["estimated"]])))
    expect_true(all(is.na(derived[["uncertainty"]])))
    likelihood <- estimates |> dplyr::filter(.data$type == "likelihood")
    expect_equal(-sum(likelihood[["lpdf"]]), report[["jnll"]], tolerance = 1e-8)
    native_biomass <- native[["report"]][["spawning_biomass"]][[1]]
    public_biomass <- estimates |>
      dplyr::filter(.data$label == "spawning_biomass") |>
      dplyr::arrange(.data$year_i)
    expect_equal(public_biomass[["year_i"]], seq_len(n_years + 1L))
    expect_equal(public_biomass[["estimated"]], native_biomass, tolerance = 1e-8)
    raw_report <- environment(get_obj(fit)[["fn"]])[["fit_result"]][["report"]]
    if (name != "baseline") {
      for (field in c("agecomp_log_likelihood_by_fleet",
        "lengthcomp_log_likelihood_by_fleet")) {
        expect_true(all(raw_report[[field]][31:35, ] == 0))
      }
    }
    point_results[[name]] <- list(report = report, estimates = estimates,
      serialized = serialized, raw_report = raw_report)
    clear()
  }
  baseline <- point_results[["baseline"]][["report"]]
  for (name in c("low", "high")) {
    report <- point_results[[name]][["report"]]
    expect_identical(report[["nll_component_labels"]], baseline[["nll_component_labels"]])
    observation <- report[["nll_component_labels"]] != "recruitment_process"
    expect_equal(report[["nll_components"]][observation],
      baseline[["nll_components"]][observation], tolerance = 1e-8)
    parameters <- cases[[name]][["parameters"]]
    log_sd <- parameters |>
      dplyr::filter(.data$module_name == "Recruitment", .data$label == "log_sd") |>
      dplyr::pull(.data$value)
    process_difference <- -sum(stats::dnorm(rep(0, 5L), 0, exp(log_sd), log = TRUE))
    expect_equal(report[["nll_components"]][!observation] -
      baseline[["nll_components"]][!observation], process_difference, tolerance = 1e-8)
    expect_equal(report[["jnll"]] - baseline[["jnll"]],
      process_difference, tolerance = 1e-8)
    expect_equal(report[["numbers_at_age"]][[1]][seq_len(31L * 12L)],
      baseline[["numbers_at_age"]][[1]], tolerance = 1e-8)
  }
  low <- point_results[["low"]][["report"]]
  high <- point_results[["high"]][["report"]]
  expect_gt(low[["spawning_biomass"]][[1]][[36]],
    high[["spawning_biomass"]][[1]][[36]])
  expect_gt(low[["biomass"]][[1]][[36]], high[["biomass"]][[1]][[36]])
  expect_lt(low[["total_catch_numbers"]][[1]][[31]],
    high[["total_catch_numbers"]][[1]][[31]])
  expect_equal(low[["catch_numbers"]][[1]], low[["total_catch_numbers"]][[1]])
  expect_equal(high[["catch_weight"]][[1]], high[["total_catch_weight"]][[1]])
})
