# Run in fresh R from the candidate root with the historical native checkout.
generate_native_simulation_contract <- function(native_source, output) {
  stopifnot(!"FIMS" %in% loadedNamespaces(), !file.exists(output))
  generator <- file.path("data-raw", "generate_native_simulation_contract.R")
  fixture <- file.path("tests", "testthat", "fixtures", "native-configuration-oracle.rds")
  reference <- readRDS(fixture)
  case <- reference[["cases"]][["EWAA-joint"]]
  progress <- function(message) {
    cat(message, "\n")
    cat(message, "\n", file = paste0(output, ".progress"), append = TRUE)
  }
  utils::Rprof(paste0(output, ".Rprof"), interval = 0.02)
  on.exit(utils::Rprof(NULL), add = TRUE)
  options(FIMS.disable_julia = TRUE)
  pkgload::load_all(native_source, compile = FALSE, quiet = TRUE, helpers = FALSE)
  dll <- getLoadedDLLs()[["FIMS"]][["path"]]
  historical <- readRDS(file.path("tests", "testthat", "fixtures", "native-backend-oracle.rds"))
  stopifnot(identical(unname(tools::md5sum(dll)),
    historical[["provenance"]][["native_dll_md5"]]))
  progress("initializing historical six-fixed/four-random public objective")
  input <- FIMS::initialize_fims(case[["parameters"]], FIMS::FIMSFrame(case[["data"]]),
    backend = "tmb")
  fit <- FIMS::fit_fims(input, optimize = FALSE, get_sd = FALSE)
  objective <- FIMS::get_obj(fit)
  set.seed(341)
  seed <- .Random.seed
  first <- objective[["simulate"]]()
  seed_unchanged <- identical(seed, .Random.seed)
  set.seed(342)
  second <- objective[["simulate"]]()
  set.seed(341)
  complete <- objective[["simulate"]](complete = TRUE)
  report <- objective[["report"]]()
  parameters <- objective[["env"]][["last.par.best"]]
  changed <- parameters
  changed[[1]] <- changed[[1]] + 0.2
  set.seed(343)
  changed_seed <- .Random.seed
  changed_simulation <- objective[["simulate"]](changed)
  changed_seed_unchanged <- identical(changed_seed, .Random.seed)
  changed_report <- objective[["report"]](changed)
  fixed_error <- tryCatch({
    objective[["simulate"]](objective[["par"]])
    NULL
  }, error = conditionMessage)
  contract <- list(
    seed_unchanged = seed_unchanged, changed_seed_unchanged = changed_seed_unchanged,
    different_seeds_identical = identical(first, second),
    complete_identical = identical(first, complete),
    simulation_matches_report = isTRUE(all.equal(first, report, tolerance = 1e-12)),
    changed_simulation_matches_report = isTRUE(all.equal(changed_simulation,
      changed_report, tolerance = 1e-12)),
    changed_parameters_change_report = !isTRUE(all.equal(first, changed_simulation)),
    fixed_vector_error = fixed_error,
    formals = lapply(formals(objective[["simulate"]]), \(value) paste(deparse(value), collapse = "")),
    fixed_count = length(objective[["par"]]), full_count = length(parameters),
    report_fields = names(first), observation_fields = grep("^observed_", names(first), value = TRUE))
  stopifnot(all(unlist(contract[seq_len(7L)])), identical(fixed_error, "Wrong parameter length."),
    contract[["fixed_count"]] == 6L, contract[["full_count"]] == 10L,
    length(contract[["observation_fields"]]) == 0L)
  source_files <- file.path(native_source, "inst", "include", "distributions",
    "functors", c("density_components_base.hpp", "normal_lpdf.hpp",
      "lognormal_lpdf.hpp", "multinomial_lpmf.hpp"))
  hashes <- tools::md5sum(source_files)
  names(hashes) <- basename(names(hashes))
  result <- list(provenance = list(
    native_declared_revision = historical[["provenance"]][["revision"]],
    native_dll_md5 = unname(tools::md5sum(dll)), source_md5 = as.list(hashes),
    generator_md5 = unname(tools::md5sum(generator)),
    input_fixture_md5 = unname(tools::md5sum(fixture)),
    R = R.version.string, TMB = as.character(utils::packageVersion("TMB")),
    method = paste("Fresh historical public objective, with four random effects.",
      "Actual default/complete simulation calls under distinct R seeds.",
      "Changed full-vector simulation and report agree; fixed-only input errors.",
      "Native density simulation flags default false; multinomial simulation",
      "is commented out. No flags or native numerical sources were changed.")),
    contract = contract, parameters = unname(parameters), changed_parameters = unname(changed),
    report = report, changed_report = changed_report)
  portable <- function(value) {
    stopifnot(!typeof(value) %in% c("externalptr", "weakref", "environment", "closure"))
    if (is.character(value)) stopifnot(!any(grepl(
      "Users|AppData|copilot-worktrees", value, ignore.case = TRUE), na.rm = TRUE))
    if (is.list(value)) invisible(purrr::walk(value, portable))
    if (length(attributes(value))) invisible(purrr::walk(attributes(value), portable))
  }
  portable(result)
  saveRDS(result, output, compress = "xz")
  FIMS::clear()
  progress("historical simulation contract captured")
  invisible(result)
}

if (sys.nframe() == 0L) {
  arguments <- commandArgs(TRUE)
  if (length(arguments) != 2L) stop("Supply native checkout and NEW output RDS path.")
  generate_native_simulation_contract(arguments[[1]], arguments[[2]])
}
