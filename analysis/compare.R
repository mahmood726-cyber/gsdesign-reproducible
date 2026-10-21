# Gate comparisons (PREREG.md section 5). compare_variant(work, variant, app_file) returns a list of gate results and writes
# <work>/comparison_<variant>.json (counts, maximum normalised differences and every failing check).
suppressPackageStartupMessages(library(jsonlite))
write_lf <- function(x, f) { con <- file(f, "wb"); on.exit(close(con)); writeLines(x, con) }  # LF on every platform
TOL <- 1e-9
nv <- function(x) if (is.null(x)) NULL else as.numeric(vapply(x, function(v) if (is.null(v)) NA_real_ else as.numeric(v), 0))

new_gate <- function(name) { g <- new.env(); g$name <- name; g$n <- 0L; g$pass <- 0L; g$maxdiff <- 0; g$fails <- list(); g$excluded <- list(); g }
record <- function(g, ok, id, what, app = NA, ref = NA, d = NA) {
  g$n <- g$n + 1L
  if (isTRUE(ok)) g$pass <- g$pass + 1L
  else if (length(g$fails) < 100000) g$fails[[length(g$fails) + 1]] <- list(id = id, what = what, app = app, ref = ref, diff = d)
  if (is.finite(d)) g$maxdiff <- max(g$maxdiff, d)
}
# numeric vector check: 1e-9 x max(1,|R|); NA in R must be NA in the app
check_vec <- function(g, id, what, app, ref) {
  ref <- nv(ref); absent <- is.null(app); app <- nv(app)
  for (i in seq_along(ref)) {
    a <- if (length(app) >= i) app[i] else NA_real_; r <- ref[i]
    if (absent || length(app) < i) { record(g, FALSE, id, sprintf("%s[%d] (no app output)", what, i), NA, r); next }
    if (is.na(r)) { record(g, is.na(a), id, sprintf("%s[%d]", what, i), a, r); next }
    d <- abs(a - r) / max(1, abs(r))
    record(g, is.finite(d) && d <= TOL, id, sprintf("%s[%d]", what, i), a, r, if (is.finite(d)) d else NA)
  }
}
gate_summary <- function(g) list(name = g$name, pass = g$pass, n = g$n, max_normalised_diff = g$maxdiff,
                                 fails = g$fails, excluded = g$excluded)

DFIELDS <- c("n_I", "upper_bound", "upper_spend", "upper_prob0", "upper_prob1", "en", "nominal_p")
LFIELDS <- c("lower_bound", "lower_spend", "lower_prob0", "lower_prob1")

gate1 <- function(ref, app, which) {
  g <- new_gate(if (which == "default") "gate1a" else "gate1b")
  if (which == "default") {
    am <- setNames(app$A, vapply(app$A, function(a) a$id, ""))
    for (a in ref$A) check_vec(g, a$id, "spend", if (is.null(am[[a$id]])) NULL else am[[a$id]]$spend, a$spend)
  }
  dm <- setNames(app$designs, vapply(app$designs, function(d) d$id, ""))
  for (d in ref$designs) {
    r <- d[[which]]
    if (is.null(r) || r$status != "ok") {
      g$excluded[[length(g$excluded) + 1]] <- list(id = d$id, reason = if (is.null(r)) "no reference" else paste(r$status, r$message),
                                                  app_status = if (is.null(dm[[d$id]][[which]])) "absent" else dm[[d$id]][[which]]$status)
      next
    }
    a <- dm[[d$id]][[which]]
    if (!is.null(a) && !identical(a$status, "ok")) a <- NULL
    flds <- c(DFIELDS, if (!is.null(r$lower_bound)) LFIELDS)
    for (f in flds) check_vec(g, d$id, f, if (is.null(a)) NULL else a[[f]], r[[f]])
  }
  g
}

read_replay <- function(f) read.csv(gzfile(f), na.strings = "NA", colClasses = "numeric")

gate2 <- function(work, refR, app, corpus) {
  g <- new_gate("gate2")
  for (s in refR$S) {
    rf <- file.path(work, sprintf("replay_%s.csv.gz", s$id)); af <- file.path(work, sprintf("app_%s_replay_%s.csv.gz", app$variant, s$id))
    R <- read_replay(rf)
    A <- if (file.exists(af)) read_replay(af) else NULL
    keyok <- !is.null(A) && nrow(A) == nrow(R) && all(A$alternative == R$alternative) && all(A$iteration == R$iteration) && all(A$stage == R$stage)
    cols <- c("subjects", "cumSubjects", "testStatistic", "effectEstimate", "conditionalPowerAchieved")
    flags <- c("reject", "futility", "trialStop")
    if (!keyok) {
      g$n <- g$n + nrow(R) * (length(cols) + length(flags)); g$fails[[length(g$fails) + 1]] <- list(id = s$id, what = "replay rows missing or misaligned")
    } else {
      for (cl in cols) {
        r <- R[[cl]]; a <- A[[cl]]
        d <- abs(a - r) / pmax(1, abs(r))
        ok <- ifelse(is.na(r), is.na(a), !is.na(d) & d <= TOL)
        g$n <- g$n + length(ok); g$pass <- g$pass + sum(ok)
        if (any(is.finite(d))) g$maxdiff <- max(g$maxdiff, max(d[is.finite(d)]))
        for (i in head(which(!ok), 50)) g$fails[[length(g$fails) + 1]] <- list(id = s$id, what = sprintf("%s row %d (alt %g it %d stage %d)", cl, i, R$alternative[i], R$iteration[i], R$stage[i]), app = a[i], ref = r[i])
      }
      for (cl in flags) {
        ok <- A[[cl]] == R[[cl]]
        g$n <- g$n + length(ok); g$pass <- g$pass + sum(ok)
        for (i in head(which(!ok), 50)) g$fails[[length(g$fails) + 1]] <- list(id = s$id, what = sprintf("%s row %d", cl, i), app = A[[cl]][i], ref = R[[cl]][i])
      }
    }
    # summaries per alternative
    as <- NULL; for (x in app$S) if (identical(x$id, s$id)) as <- x$replay_summary
    rs <- s$replay_summary; K <- s$design$kMax
    for (j in seq_along(nv(s$alternative))) {
      a <- if (is.null(as)) NULL else as[[j]]; id <- sprintf("%s alt=%g", s$id, nv(s$alternative)[j])
      for (f in c("overallReject", "futilityStop", "earlyStop", "expectedNumberOfSubjects")) check_vec(g, id, f, a[[f]], nv(rs[[f]])[j])
      for (f in c("rejectPerStage", "sampleSizes", "conditionalPowerAchieved")) check_vec(g, id, f, a[[f]], rs[[f]][[j]])
      if (K > 1) check_vec(g, id, "futilityPerStage", a$futilityPerStage, rs$futilityPerStage[[j]])
    }
  }
  g
}

# exact binomial interval check (gate 3, exact reference)
binom_ok <- function(x, N, p) { if (is.na(x)) return(FALSE); lo <- qbinom(5e-7, N, p); hi <- qbinom(1 - 5e-7, N, p); x >= lo && x <= hi }
# exact conditional test of equal proportions (gate 3, simulated reference)
twosample_ok <- function(x1, x2, N1, N2) {
  if (is.na(x1)) return(FALSE)
  if (x1 + x2 == 0) return(TRUE)
  binom.test(x1, x1 + x2, N1 / (N1 + N2))$p.value >= 1e-6
}

gate3 <- function(refR, app, corpus) {
  g <- new_gate("gate3"); N <- corpus$mc_iterations
  gm <- setNames(app$G, vapply(app$G, function(x) x$id, ""))
  for (s in refR$G) {
    K <- s$design$kMax; alts <- nv(s$alternative); res <- gm[[s$id]]$results
    for (j in seq_along(alts)) {
      id <- sprintf("%s alt=%g", s$id, alts[j]); a <- if (is.null(res)) NULL else res[[j]]
      cnt <- if (is.null(a)) NULL else a$counts
      rec <- function(what, x, p) record(g, binom_ok(if (is.null(x)) NA else x, N, p), id, what, if (is.null(x)) NA else x / N, p)
      rec("overallReject", cnt$overallReject, nv(s$overallReject)[j])
      for (k in 1:K) rec(sprintf("rejectPerStage[%d]", k), nv(cnt$reject)[k], nv(s$rejectPerStage[[j]])[k])
      if (!is.null(s$futilityPerStage)) for (k in 1:(K - 1)) rec(sprintf("futilityPerStage[%d]", k), nv(cnt$futility)[k], nv(s$futilityPerStage[[j]])[k])
      en <- if (is.null(a)) NA else a$expectedNumberOfSubjects; ref <- nv(s$expectedNumberOfSubjects)[j]; se <- nv(s$sdNumberOfSubjects)[j] / sqrt(N)
      record(g, !is.na(en) && abs(en - ref) <= 5 * se, id, "expectedNumberOfSubjects", en, ref, abs(en - ref) / max(se, 1e-300))
    }
  }
  sm <- setNames(app$S, vapply(app$S, function(x) x$id, ""))
  for (s in refR$S) {
    K <- s$design$kMax; alts <- nv(s$alternative); mc <- sm[[s$id]]$mc; rc <- s$mc_counts
    for (j in seq_along(alts)) {
      id <- sprintf("%s alt=%g", s$id, alts[j]); a <- if (is.null(mc)) NULL else mc[[j]]; cnt <- if (is.null(a)) NULL else a$counts
      rec <- function(what, x1, x2) record(g, twosample_ok(if (length(x1) == 0) NA else x1, x2, N, N), id, what,
                                           if (length(x1) == 0) NA else x1 / N, x2 / N)
      rec("overallReject", cnt$overallReject, nv(rc$overallReject)[j])
      rec("futilityStop", cnt$futilityStop, nv(rc$futilityStop)[j])
      for (k in 1:K) rec(sprintf("rejectPerStage[%d]", k), nv(cnt$reject)[k], nv(rc$reject[[j]])[k])
      if (K > 1) for (k in 1:(K - 1)) rec(sprintf("futilityPerStage[%d]", k), nv(cnt$futility)[k], nv(rc$futility[[j]])[k])
      en <- if (is.null(a)) NA else a$expectedNumberOfSubjects; ref <- nv(s$mc_summary$expectedNumberOfSubjects)[j]
      s2 <- nv(s$mc_sdNumberOfSubjects)[j]; s1 <- if (is.null(a$sdNumberOfSubjects)) s2 else a$sdNumberOfSubjects
      se <- sqrt(s1^2 / N + s2^2 / N)
      record(g, !is.na(en) && abs(en - ref) <= 5 * se, id, "expectedNumberOfSubjects", en, ref, abs(en - ref) / max(se, 1e-300))
    }
  }
  g
}

compare_variant <- function(work, variant, app_file) {
  corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
  refG <- fromJSON(file.path(work, "ref_gsdesign.json"), simplifyVector = FALSE)
  refR <- fromJSON(file.path(work, "ref_rpact.json"), simplifyVector = FALSE)
  app <- fromJSON(app_file, simplifyVector = FALSE)
  app$variant <- variant
  gates <- list(gate1a = gate1(refG, app, "default"), gate1b = gate1(refG, app, "tight"),
                gate2 = gate2(work, refR, app, corpus), gate3 = gate3(refR, app, corpus))
  res <- lapply(gates, gate_summary)
  write_lf(toJSON(list(variant = variant, gates = res), auto_unbox = TRUE, digits = NA, null = "null", na = "null"),
             file.path(work, sprintf("comparison_%s.json", variant)))
  res
}
