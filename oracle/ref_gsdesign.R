# gsDesign 3.11.0 reference for corpora A-D (PREREG.md sections 4-5).
# Writes <OUT>/ref_gsdesign.json: spending values (A) and, per design (B-D), the design at gsDesign defaults (gate 1a)
# and at tol = 1e-12 with the pre-registered fallback ladder 1e-11, 1e-10 (gate 1b).
suppressPackageStartupMessages({ library(gsDesign); library(jsonlite) })
write_lf <- function(x, f) { con <- file(f, "wb"); on.exit(close(con)); writeLines(x, con) }  # LF on every platform
OUT <- if (exists("OUT")) OUT else ".validate-work"
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
SF <- list(LDOF = sfLDOF, LDPocock = sfLDPocock, Power = sfPower, HSD = sfHSD)
num <- function(x) as.numeric(unlist(x))
par_or <- function(p, d) if (is.null(p)) d else p

A <- lapply(corpus$A, function(a) {
  t <- num(a$t)
  list(id = a$id, spend = SF[[a$family]](a$alpha, t, par_or(a$param, if (a$family == "LDOF") NULL else 1))$spend)
})

one <- function(d, tol) {
  sfu <- SF[[d$sfu$family]]; sfl <- SF[[d$sfl$family]]
  args <- list(k = d$k, test.type = d$test_type, alpha = d$alpha, beta = d$beta, timing = num(d$timing),
               sfu = sfu, sfupar = par_or(d$sfu$param, -4), sfl = sfl, sflpar = par_or(d$sfl$param, -2),
               n.fix = par_or(d$n_fix, 1), delta = par_or(d$delta, 0), tol = tol)
  x <- tryCatch(do.call(gsDesign, args), error = function(e) e)
  if (inherits(x, "error")) return(list(status = "error", message = conditionMessage(x), tol = tol))
  r <- list(status = "ok", tol = tol, delta = x$delta, n_fix = x$n.fix, n_I = x$n.I,
            upper_bound = x$upper$bound, upper_spend = x$upper$spend,
            upper_prob0 = x$upper$prob[, 1], upper_prob1 = x$upper$prob[, 2], en = x$en,
            nominal_p = pnorm(-x$upper$bound))
  if (d$test_type >= 2) {
    r$lower_bound <- x$lower$bound; r$lower_spend <- x$lower$spend
    r$lower_prob0 <- x$lower$prob[, 1]; r$lower_prob1 <- x$lower$prob[, 2]
  }
  r
}
t0 <- proc.time()[["elapsed"]]
designs <- lapply(corpus$designs, function(d) {
  def <- one(d, 1e-6)
  tight <- list(status = "not run", message = "gate 1b covers test.type 1 and 4 only (PREREG amendment 2026-10-21)")
  if (d$test_type %in% c(1, 4))
    for (tl in c(1e-12, 1e-11, 1e-10)) { tight <- one(d, tl); if (tight$status == "ok") break }
  cat(d$id, def$status, tight$status, "\n"); flush.console()
  list(id = d$id, default = def, tight = tight)
})
ref <- list(versions = list(R = R.version.string, gsDesign = as.character(packageVersion("gsDesign")),
                            jsonlite = as.character(packageVersion("jsonlite"))),
            A = A, designs = designs)
write_lf(toJSON(ref, auto_unbox = TRUE, digits = NA, null = "null", na = "null"), file.path(OUT, "ref_gsdesign.json"))
st <- function(w) table(vapply(designs, function(x) if (x[[w]]$status == "ok") "ok" else "error", ""))
tl <- table(vapply(designs, function(x) if (x$tight$status == "ok") format(x$tight$tol) else "error", ""))
cat(sprintf("GSDESIGN-REFERENCE: A=%d sets; designs=%d; default ok=%d error=%d; tight %s; %.1f s\n", length(A), length(designs),
            sum(st("default")[names(st("default")) == "ok"]), sum(st("default")[names(st("default")) == "error"]),
            paste(names(tl), tl, sep = ":", collapse = " "), proc.time()[["elapsed"]] - t0))
