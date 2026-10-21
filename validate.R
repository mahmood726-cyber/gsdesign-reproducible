# One-command validation:  Rscript validate.R   (run from the archive root)
# 1. refuses unless R, gsDesign, rpact and jsonlite equal the pinned versions and Node.js >= 18 is available;
# 2. SHA-256 checks the complete inventory (SOURCE_SHA256.json);
# 3. regenerates the pre-registered corpus and requires it to be byte-identical to corpus/;
# 4. recomputes the gsDesign and rpact references from scratch (no archived reference is reused) and checks that the
#    seeded rpact replay data reproduce the archived SHA-256;
# 5. runs the FIXED app (app/fixed, loaded as the page loads it) in Node on the whole corpus, compares it with the fresh
#    references, and compares the archived outputs of the ORIGINAL engines (app/original, app/adaptsim) with the same
#    fresh references;
# 6. runs the planted defects (each must FAIL) and requires every count to equal expected/paper_values.json.
# Any failure exits nonzero. Set R_ENVIRON_USER to an empty file (NUL on Windows) and R_LIBS_USER to the library holding
# the pinned packages; NODE may point to the node executable. No package is installed and no network access is needed.
start <- proc.time()[["elapsed"]]
source("analysis/versions.R")
cat(".libPaths():\n"); print(.libPaths())
cat(R.version.string, "\n")
actual <- installed_versions(); print(actual)
node_version <- check_versions(actual)
cat("Version check PASS (node ", node_version, ")\n", sep = "")
suppressPackageStartupMessages(library(jsonlite))
pins <- fromJSON("SOURCE_SHA256.json", simplifyVector = FALSE)
files <- list.files(".", recursive = TRUE, all.files = TRUE, no.. = TRUE)
files <- files[!grepl("^(\\.git|\\.validate-work)/", files) & files != "SOURCE_SHA256.json"]
if (!setequal(files, names(pins)) || length(files) != length(pins))
  stop("Source inventory mismatch: missing ", paste(head(setdiff(names(pins), files), 3), collapse = ", "),
       "; extra ", paste(head(setdiff(files, names(pins)), 3), collapse = ", "))
bad <- names(pins)[unname(tools::sha256sum(names(pins))) != unlist(pins, use.names = FALSE)]
if (length(bad)) stop("Input SHA-256 mismatch: ", paste(head(bad, 5), collapse = ", "))
cat(sprintf("Input SHA-256 checks PASS: %d files\n", length(pins)))

work <- ".validate-work"
if (file.exists(work)) stop("Existing .validate-work refused (stale-result guard); move it aside before a new run")
dir.create(work)
step <- function(label, expr) { t0 <- proc.time()[["elapsed"]]; force(expr); cat(sprintf("%s: %.1f s\n", label, proc.time()[["elapsed"]] - t0)); flush.console() }

# 3. corpus
step("Corpus regeneration", local({
  CORPUS_OUT <- file.path(work, "corpus")
  sys.source("oracle/make_corpus.R", envir = list2env(list(CORPUS_OUT = CORPUS_OUT), parent = globalenv()), keep.source = FALSE)
}))
for (f in c("corpus.json", "vignette_designs.csv"))
  if (!identical(unname(tools::sha256sum(file.path(work, "corpus", f))), unname(tools::sha256sum(file.path("corpus", f)))))
    stop("Regenerated corpus differs from the archived corpus/", f)
cat("Corpus regeneration PASS (byte-identical)\n")

# 4. fresh references
step("gsDesign reference", sys.source("oracle/ref_gsdesign.R", envir = list2env(list(OUT = work), parent = globalenv()), keep.source = FALSE))
step("rpact reference", sys.source("oracle/ref_rpact.R", envir = list2env(list(OUT = work), parent = globalenv()), keep.source = FALSE))
rs <- fromJSON("results/replay_sha256.json", simplifyVector = FALSE)
for (nm in names(rs)) if (!identical(unname(tools::sha256sum(file.path(work, nm))), rs[[nm]])) stop("rpact replay data not reproduced: ", nm)
cat(sprintf("rpact replay data reproduced: %d files, SHA-256 identical\n", length(rs)))

# 5. app runs and comparisons
node <- Sys.getenv("NODE", unset = "node")
st <- system2(node, c("harness/run_app.js", "fixed", "app/fixed", work))
if (!identical(as.integer(st), 0L)) stop("Node run of the fixed app failed")
source("analysis/compare.R")
source("analysis/plant.R")
res <- list(fixed = compare_variant(work, "fixed", file.path(work, "app_fixed.json")),
            original = compare_variant(work, "original", "results/app_original.json"),
            adaptsim = compare_variant(work, "adaptsim", "results/app_adaptsim.json"))
plants <- plant_all(work)

# 6. expected counts
exp <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)
ok <- TRUE; lines <- character(0)
for (v in names(res)) for (g in names(res[[v]])) {
  got <- c(pass = res[[v]][[g]]$pass, n = res[[v]][[g]]$n); want <- exp[[v]][[g]]
  same <- !is.null(want) && got[["pass"]] == want$pass && got[["n"]] == want$n
  ok <- ok && same
  lines <- c(lines, sprintf("%-8s %-6s %d/%d checks pass%s", v, g, got[["pass"]], got[["n"]],
                            if (same) " - matches expected/paper_values.json" else " - DIFFERS from expected/paper_values.json"))
}
cat(lines, sep = "\n")
if (!ok) stop("Counts differ from expected/paper_values.json")
cat(sprintf("Runtime: %.1f seconds\n", proc.time()[["elapsed"]] - start))
tot <- Reduce(`+`, lapply(res$fixed, function(g) c(g$pass, g$n)))
cat(sprintf("%d/%d checks pass (fixed app, allmeta %s)\n", tot[1], tot[2], readLines("app/fixed/COMMIT")[1]))
