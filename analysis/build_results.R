# Archive build (run once by the authors, before validate.R): computes the references and the fixed-app outputs into a
# work directory outside the archive (P27_BUILD_WORK), compares all three variants, and writes results/replay_sha256.json, expected/paper_values.json and the
# archived comparison reports. validate.R then repeats everything from scratch and must reproduce these files' counts.
# Needs results/app_original.json and results/app_adaptsim.json (outputs of the original engines; see README).
suppressPackageStartupMessages(library(jsonlite))
write_lf <- function(x, f) { con <- file(f, "wb"); on.exit(close(con)); writeLines(x, con) }  # LF on every platform
work <- Sys.getenv("P27_BUILD_WORK", unset = "../gsdesign-build-work")   # outside the archive: the replay files are large
if (file.exists(work)) stop(work, " exists; move it aside")
dir.create(work, recursive = TRUE)
sys.source("oracle/ref_gsdesign.R", envir = list2env(list(OUT = work), parent = globalenv()), keep.source = FALSE)
sys.source("oracle/ref_rpact.R", envir = list2env(list(OUT = work), parent = globalenv()), keep.source = FALSE)
sys.source("oracle/worked_example.R", envir = list2env(list(OUT = work), parent = globalenv()), keep.source = FALSE)
rf <- list.files(work, pattern = "^replay_S[0-9]+\\.csv\\.gz$")
write_lf(toJSON(setNames(as.list(unname(tools::sha256sum(file.path(work, rf)))), rf), auto_unbox = TRUE, pretty = TRUE), "results/replay_sha256.json")
node <- Sys.getenv("NODE", unset = "node")
if (system2(node, c("harness/run_app.js", "fixed", "app/fixed", work)) != 0) stop("fixed app run failed")
if (system2(node, c("analysis/extras.js", work)) != 0) stop("extras failed")
source("analysis/compare.R"); source("analysis/plant.R")
res <- list(fixed = compare_variant(work, "fixed", file.path(work, "app_fixed.json")),
            original = compare_variant(work, "original", "results/app_original.json"),
            adaptsim = compare_variant(work, "adaptsim", "results/app_adaptsim.json"))
plant_all(work)
exp <- lapply(res, function(v) lapply(v, function(g) list(pass = g$pass, n = g$n, max_normalised_diff = g$max_normalised_diff)))
exp[["_note"]] <- "pass/n per variant and gate; validate.R requires these exactly (max_normalised_diff is informative)"
dir.create("expected", showWarnings = FALSE)
write_lf(toJSON(exp, auto_unbox = TRUE, pretty = TRUE, digits = NA), "expected/paper_values.json")
keep <- c("ref_gsdesign.json", "ref_rpact.json", "worked_example_gsdesign.json", "app_fixed.json", "extras.json",
          "comparison_fixed.json", "comparison_original.json", "comparison_adaptsim.json", "planted_defects.json")
if (!all(file.copy(file.path(work, keep), file.path("results", keep), overwrite = TRUE))) stop("copy to results/ failed")
for (v in names(res)) for (g in names(res[[v]])) cat(sprintf("%-8s %-6s %d/%d (max %.3g)\n", v, g, res[[v]][[g]]$pass, res[[v]][[g]]$n, res[[v]][[g]]$max_normalised_diff))
