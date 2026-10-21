# Builds corpus/corpus.json (the pre-registered corpus, PREREG.md section 4) and corpus/vignette_designs.csv.
# Deterministic: no random numbers. Run from the archive root:  Rscript oracle/make_corpus.R <gsDesign source dir>
# The vignette scan reads the vignettes/ folder of the gsDesign 3.11.0 source tarball (refsrc/gsDesign_3.11.0.tar.gz).
suppressPackageStartupMessages({ library(gsDesign); library(jsonlite) })
write_lf <- function(x, f) { con <- file(f, "wb"); on.exit(close(con)); writeLines(x, con) }  # LF on every platform
args <- commandArgs(trailingOnly = TRUE)
vigdir <- if (length(args)) file.path(args[1], "vignettes") else "refsrc/gsDesign/vignettes"
out <- if (exists("CORPUS_OUT")) CORPUS_OUT else "corpus"
dir.create(out, showWarnings = FALSE, recursive = TRUE)

# ---- A. spending-function values ----
tgrid <- c(0.001, 0.01, seq(0.05, 0.95, by = 0.05), 0.99, 1)
tgrid <- round(tgrid, 10)
fams <- c(list(list(family = "LDOF", param = NULL), list(family = "LDPocock", param = NULL)),
          lapply(c(0.5, 1, 2, 3, 4), function(p) list(family = "Power", param = p)),
          lapply(c(-8, -4, -2, -1, 0, 1, 2, 4), function(p) list(family = "HSD", param = p)))
A <- list()
for (f in fams) for (a in c(0.0125, 0.025, 0.05, 0.1))
  A[[length(A) + 1]] <- list(id = sprintf("A-%s%s-a%s", f$family, if (is.null(f$param)) "" else paste0("_", f$param), a),
                             family = f$family, param = f$param, alpha = a, t = tgrid)

# ---- B. pre-registered design grid; C. unequal timing ----
famB <- list(list(family = "LDOF", param = NULL), list(family = "LDPocock", param = NULL),
             list(family = "Power", param = 3), list(family = "HSD", param = -4))
fid <- function(f) paste0(f$family, if (is.null(f$param)) "" else paste0("_", f$param))
D <- list()
for (K in 2:6) for (a in c(0.025, 0.05)) for (b in c(0.1, 0.2)) for (f in famB) for (tt in 1:4)
  D[[length(D) + 1]] <- list(id = sprintf("B-K%d-a%s-b%s-%s-t%d", K, a, b, fid(f), tt), set = "B", k = K, test_type = tt,
                             alpha = a, beta = b, timing = (1:K) / K, sfu = f, sfl = f, n_fix = 1)
timings <- list(c(0.3, 0.6, 1), c(0.5, 0.75, 1), c(0.2, 0.4, 0.7, 1))
for (ti in seq_along(timings)) for (f in famB) for (tt in 1:4)
  D[[length(D) + 1]] <- list(id = sprintf("C-T%d-%s-t%d", ti, fid(f), tt), set = "C", k = length(timings[[ti]]),
                             test_type = tt, alpha = 0.025, beta = 0.1, timing = timings[[ti]], sfu = f, sfl = f, n_fix = 1)

# ---- D. gsDesign vignette designs ----
SF <- c(sfLDOF = "LDOF", sfLDPocock = "LDPocock", sfPower = "Power", sfHSD = "HSD")
ALLOWED <- c("k", "test.type", "alpha", "beta", "timing", "sfu", "sfupar", "sfl", "sflpar", "n.fix", "delta", "delta1",
             "delta0", "endpoint", "tol", "r")
# every call to gsDesign() in the parsed code, via the parser's token table
find_calls <- function(code) {
  # parse data is only kept when these options are on (sys.source(keep.source = FALSE) turns keep.source off)
  op <- options(keep.source = TRUE, keep.parse.data = TRUE); on.exit(options(op))
  ex <- parse(text = code, keep.source = TRUE)
  pd <- utils::getParseData(ex, includeText = TRUE)
  fc <- pd[pd$token == "SYMBOL_FUNCTION_CALL" & pd$text == "gsDesign", ]
  lapply(seq_len(NROW(fc)), function(i) {
    callid <- pd$parent[pd$id == pd$parent[pd$id == fc$id[i]]]   # SYMBOL_FUNCTION_CALL -> expr -> call expr
    parse(text = pd$text[pd$id == callid], keep.source = FALSE)[[1]]
  })
}
rows <- list(); vig <- list()
for (f in sort(list.files(vigdir, pattern = "\\.Rmd$", full.names = TRUE))) {
  L <- readLines(f, warn = FALSE); inside <- FALSE; chunks <- list(); code <- character(0)
  for (ln in L) {
    if (!inside && grepl("^\\s*```\\s*\\{r", ln)) { inside <- TRUE; code <- character(0); next }
    if (inside && grepl("^\\s*```\\s*$", ln)) { inside <- FALSE; chunks[[length(chunks) + 1]] <- code; next }
    if (inside) code <- c(code, ln)
  }
  calls <- list()
  for (ch in chunks) {
    if (!any(grepl("gsDesign\\(", ch))) next
    cc <- tryCatch(find_calls(ch), error = function(e) NULL)
    if (is.null(cc)) rows[[length(rows) + 1]] <- data.frame(vignette = basename(f), call = paste(trimws(ch[grepl("gsDesign\\(", ch)]), collapse = " ; "),
                                                       included = FALSE, reason = "chunk code does not parse as R", id = "")
    else calls <- c(calls, cc)
  }
  for (cl in calls) {
    txt <- paste(deparse(cl, width.cutoff = 500L), collapse = " ")
    m <- tryCatch(match.call(gsDesign::gsDesign, cl), error = function(e) NULL)
    reason <- ""; spec <- NULL
    if (is.null(m)) reason <- "call cannot be matched to gsDesign()"
    else {
      a <- as.list(m)[-1]
      bad <- setdiff(names(a), ALLOWED)
      if (length(bad)) reason <- paste0("argument(s) outside app scope: ", paste(bad, collapse = ", "))
      else {
        env <- new.env(parent = asNamespace("gsDesign"))
        val <- tryCatch(lapply(a, eval, envir = env), error = function(e) e)
        if (inherits(val, "error")) reason <- "argument depends on objects defined earlier in the vignette"
        else {
          g <- function(n, d) if (is.null(val[[n]])) d else val[[n]]
          sfname <- function(arg, def) {
            if (is.null(a[[arg]])) return(def)
            s <- a[[arg]]; s <- if (is.name(s)) as.character(s) else if (is.call(s) && identical(s[[1]], as.name("::"))) as.character(s[[3]]) else ""
            if (s %in% names(SF)) SF[[s]] else NA_character_
          }
          tt <- g("test.type", 4); k <- g("k", 3); fu <- sfname("sfu", "HSD"); fl <- sfname("sfl", "HSD")
          if (!(tt %in% 1:4)) reason <- paste0("test.type ", tt, " outside app scope (1-4)")
          else if (is.na(fu) || (tt >= 3 && is.na(fl))) reason <- "spending function outside the four app families"
          else {
            tim <- g("timing", 1); if (length(tim) == 1 && tim == 1) tim <- (1:k) / k
            if (length(tim) == k - 1) tim <- c(tim, 1)
            pu <- if (fu %in% c("Power", "HSD")) g("sfupar", -4) else NULL
            pl <- if (fl %in% c("Power", "HSD")) g("sflpar", -2) else NULL
            spec <- list(id = sprintf("D-%s-%d", sub("\\.Rmd$", "", basename(f)), length(vig) + 1), set = "D", k = k,
                         test_type = tt, alpha = g("alpha", 0.025), beta = g("beta", 0.1), timing = tim,
                         sfu = list(family = fu, param = pu), sfl = list(family = fl, param = pl),
                         n_fix = g("n.fix", 1), delta = g("delta", 0), source_call = txt)
          }
        }
      }
    }
    if (!is.null(spec)) {
      key <- toJSON(spec[c("k", "test_type", "alpha", "beta", "timing", "sfu", "sfl", "n_fix", "delta")], auto_unbox = TRUE, digits = NA)
      dup <- any(vapply(vig, function(v) identical(v$key, key), TRUE))
      if (dup) { reason <- "duplicate of an earlier included vignette design"; spec <- NULL }
      else { spec$key <- key; vig[[length(vig) + 1]] <- spec }
    }
    rows[[length(rows) + 1]] <- data.frame(vignette = basename(f), call = txt, included = !is.null(spec),
                                           reason = if (is.null(spec)) reason else "in scope", id = if (is.null(spec)) "" else spec$id)
  }
}
vtab <- do.call(rbind, lapply(rows, function(r) { if (is.null(r$id)) r$id <- ""; r }))
local({ con <- file(file.path(out, "vignette_designs.csv"), "wb"); on.exit(close(con)); write.csv(vtab, con, row.names = FALSE) })
for (v in vig) { v$key <- NULL; D[[length(D) + 1]] <- v }

# ---- E. simulation scenarios (rpact) ----
G <- list()
for (K in 2:4) for (tod in c("asOF", "asP", "asKD", "asHSD")) for (fut in c(FALSE, TRUE))
  G[[length(G) + 1]] <- list(id = sprintf("G-K%d-%s-%s", K, tod, if (fut) "fut0" else "nofut"), kMax = K, typeOfDesign = tod,
                             gammaA = switch(tod, asKD = 3, asHSD = -4, NULL), futility = fut,
                             plannedSubjects = 60 * (1:K) / K, alternative = 0:4, stDev = 5)
S <- list(
  list(id = "S1", design = "IN", kMax = 3, typeOfDesign = "OF", futilityBounds = c(0, 0), plannedSubjects = c(20, 40, 60), ssr = "none"),
  list(id = "S2", design = "IN", kMax = 3, typeOfDesign = "OF", futilityBounds = c(0, 0), plannedSubjects = c(20, 40, 60), ssr = "all",
       conditionalPower = 0.8, minN = c(NA, 20, 20), maxN = c(NA, 80, 80)),
  list(id = "S3", design = "IN", kMax = 3, typeOfDesign = "OF", futilityBounds = c(0, 0), plannedSubjects = c(20, 40, 60), ssr = "first",
       conditionalPower = 0.8, minN = c(NA, 20, 20), maxN = c(NA, 80, 80)),
  list(id = "S4", design = "IN", kMax = 2, typeOfDesign = "asOF", plannedSubjects = c(40, 80), ssr = "all",
       conditionalPower = 0.9, minN = c(NA, 40), maxN = c(NA, 160), thetaH1 = 2, stDevH1 = 5),
  list(id = "S5", design = "IN", kMax = 3, typeOfDesign = "asP", futilityBounds = c(-0.5, 0), plannedSubjects = c(30, 60, 90), ssr = "all",
       conditionalPower = 0.8, minN = c(NA, 30, 30), maxN = c(NA, 120, 120)),
  list(id = "S6", design = "GS", kMax = 3, typeOfDesign = "asOF", plannedSubjects = c(20, 40, 60), ssr = "none"))
for (i in seq_along(S)) { S[[i]]$alternative <- 0:4; S[[i]]$stDev <- 5 }

corpus <- list(prereg = "PREREG.md", A = A, designs = D, G = G, S = S,
               replay_iterations = 20000L, mc_iterations = 100000L,
               seeds = list(replay = 20261021L, rpact_mc = 20261022L, app_mc = 20261023L))
write_lf(toJSON(corpus, auto_unbox = TRUE, digits = NA, null = "null", na = "null", pretty = FALSE), file.path(out, "corpus.json"))
cat(sprintf("CORPUS: A=%d spending sets (%d values), designs B=%d C=%d D=%d, G=%d, S=%d; vignette calls scanned=%d\n",
            length(A), sum(vapply(A, function(a) length(a$t), 1L)),
            sum(vapply(D, function(d) d$set == "B", TRUE)), sum(vapply(D, function(d) d$set == "C", TRUE)),
            sum(vapply(D, function(d) d$set == "D", TRUE)), length(G), length(S), nrow(vtab)))
