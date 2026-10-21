# rpact 4.4.0 reference for the simulation corpus (PREREG.md sections 4E and 5, gates 2 and 3).
# Writes to <OUT>:
#   ref_rpact.json          designs (critical values, futility bounds, information rates), exact OC of the G grid
#                           (getPowerMeans, normal approximation), per-scenario replay summaries and Monte Carlo summaries;
#   replay_<S>.csv.gz       rpact raw simulation data (getData) for the replay gate, 17 significant digits.
suppressPackageStartupMessages({ library(rpact); library(jsonlite) })
write_lf <- function(x, f) { con <- file(f, "wb"); on.exit(close(con)); writeLines(x, con) }  # LF on every platform
OUT <- if (exists("OUT")) OUT else ".validate-work"
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
num <- function(x) as.numeric(vapply(x, function(v) if (is.null(v)) NA_real_ else as.numeric(v), 0))
t0 <- proc.time()[["elapsed"]]

mkdesign <- function(s) {
  a <- list(kMax = s$kMax, alpha = 0.025, sided = 1, typeOfDesign = s$typeOfDesign)
  if (!is.null(s$gammaA)) a$gammaA <- s$gammaA
  fb <- if (!is.null(s$futilityBounds)) num(s$futilityBounds) else if (isTRUE(s$futility)) rep(0, s$kMax - 1) else NULL
  if (!is.null(fb)) { a$futilityBounds <- fb; a$bindingFutility <- FALSE }
  if (identical(s$design, "IN")) do.call(getDesignInverseNormal, a) else do.call(getDesignGroupSequential, a)
}
dinfo <- function(d) list(kMax = d$kMax, informationRates = d$informationRates, criticalValues = d$criticalValues,
                          futilityBounds = d$futilityBounds,
                          method = if (inherits(d, "TrialDesignInverseNormal")) "inverseNormal" else "groupSequential")

# ---- G grid: exact operating characteristics ----
G <- lapply(corpus$G, function(s) {
  d <- mkdesign(s)
  p <- getPowerMeans(d, groups = 2, normalApproximation = TRUE, alternative = num(s$alternative), stDev = s$stDev,
                     maxNumberOfSubjects = max(num(s$plannedSubjects)))
  K <- s$kMax
  rps <- matrix(p$rejectPerStage, nrow = K); fps <- if (K > 1) matrix(p$futilityPerStage, nrow = K - 1) else NULL
  # SD of the total sample size from the exact stopping distribution (for the expected-N tolerance)
  n <- num(s$plannedSubjects)
  sdN <- vapply(seq_along(num(s$alternative)), function(j) {
    stopk <- rps[, j] + c(if (K > 1) fps[, j] else numeric(0), 0)
    stopk[K] <- 1 - sum(stopk[-K])
    m <- sum(stopk * n); sqrt(max(0, sum(stopk * n^2) - m^2))
  }, 0)
  list(id = s$id, design = dinfo(d), alternative = num(s$alternative),
       overallReject = p$overallReject, rejectPerStage = lapply(seq_len(ncol(rps)), function(j) rps[, j]),
       futilityPerStage = if (K > 1 && isTRUE(s$futility)) lapply(seq_len(ncol(fps)), function(j) fps[, j]) else NULL,
       expectedNumberOfSubjects = p$expectedNumberOfSubjects, sdNumberOfSubjects = sdN)
})
cat(sprintf("RPACT G grid: %d designs (%.1f s)\n", length(G), proc.time()[["elapsed"]] - t0)); flush.console()

sim <- function(s, d, iters, seed) {
  a <- list(design = d, groups = 2, normalApproximation = TRUE, alternative = num(s$alternative), stDev = s$stDev,
            plannedSubjects = num(s$plannedSubjects), maxNumberOfIterations = iters, seed = seed)
  if (!identical(s$ssr, "none")) {
    a$conditionalPower <- s$conditionalPower
    a$minNumberOfSubjectsPerStage <- num(s$minN); a$maxNumberOfSubjectsPerStage <- num(s$maxN)
    if (!is.null(s$thetaH1)) a$thetaH1 <- s$thetaH1
    if (!is.null(s$stDevH1)) a$stDevH1 <- s$stDevH1
  }
  if (identical(s$ssr, "first")) {
    # the calcSubjectsFunction example of rpact's help page for getSimulationMeans (re-estimation at the first interim only)
    a$calcSubjectsFunction <- function(..., stage, minNumberOfSubjectsPerStage, maxNumberOfSubjectsPerStage,
                                       sampleSizesPerStage, conditionalPower, conditionalCriticalValue,
                                       allocationRatioPlanned, thetaH1, stDevH1) {
      if (stage <= 2) {
        stageSubjects <- (1 + allocationRatioPlanned[stage])^2 / allocationRatioPlanned[stage] *
          (max(0, conditionalCriticalValue + stats::qnorm(conditionalPower)))^2 / (max(1e-12, thetaH1 / stDevH1))^2
        stageSubjects <- min(max(minNumberOfSubjectsPerStage[stage], stageSubjects), maxNumberOfSubjectsPerStage[stage])
      } else {
        stageSubjects <- sampleSizesPerStage[stage - 1]
      }
      return(stageSubjects)
    }
  }
  do.call(getSimulationMeans, a)
}
summ <- function(x, K) {
  m <- function(v, r) { v <- as.matrix(v); lapply(seq_len(ncol(v)), function(j) v[, j]) }
  list(overallReject = x$overallReject, rejectPerStage = m(x$rejectPerStage), futilityPerStage = if (K > 1) m(x$futilityPerStage) else NULL,
       futilityStop = x$futilityStop, earlyStop = x$earlyStop, expectedNumberOfSubjects = x$expectedNumberOfSubjects,
       sampleSizes = m(x$sampleSizes), iterations = m(x$iterations), conditionalPowerAchieved = m(x$conditionalPowerAchieved))
}
f17 <- function(v) ifelse(is.na(v), "NA", sprintf("%.17g", v))
S <- lapply(corpus$S, function(s) {
  d <- mkdesign(s); K <- s$kMax
  # replay data
  x <- sim(s, d, corpus$replay_iterations, corpus$seeds$replay)
  dat <- getData(x)
  dat <- dat[order(dat$alternative, dat$iterationNumber, dat$stageNumber), ]
  fn <- file.path(OUT, sprintf("replay_%s.csv.gz", s$id))
  con <- gzfile(fn, "w")
  writeLines("alternative,iteration,stage,subjects,cumSubjects,stageZ,testStatistic,effectEstimate,conditionalPowerAchieved,reject,futility,trialStop", con)
  writeLines(paste(f17(dat$alternative), dat$iterationNumber, dat$stageNumber, f17(dat$numberOfSubjects), f17(dat$numberOfCumulatedSubjects),
                   f17(dat$testStatisticsPerStage), f17(dat$testStatistic), f17(dat$effectEstimate), f17(dat$conditionalPowerAchieved),
                   as.integer(dat$rejectPerStage), as.integer(dat$futilityPerStage), as.integer(dat$trialStop), sep = ","), con)
  close(con)
  # Monte Carlo reference (gate 3)
  y <- sim(s, d, corpus$mc_iterations, corpus$seeds$rpact_mc)
  dy <- getData(y)
  tot <- aggregate(numberOfSubjects ~ alternative + iterationNumber, data = dy, FUN = sum)
  sdN <- vapply(num(s$alternative), function(a) sd(tot$numberOfSubjects[tot$alternative == a]), 0)
  cnt <- function(v) round(as.matrix(v) * corpus$mc_iterations)
  list(id = s$id, design = dinfo(d), alternative = num(s$alternative), replay_rows = nrow(dat),
       replay_summary = summ(x, K), mc_summary = summ(y, K), mc_sdNumberOfSubjects = sdN,
       mc_counts = list(reject = lapply(seq_len(ncol(cnt(y$rejectPerStage))), function(j) cnt(y$rejectPerStage)[, j]),
                        futility = if (K > 1) lapply(seq_len(ncol(cnt(y$futilityPerStage))), function(j) cnt(y$futilityPerStage)[, j]) else NULL,
                        overallReject = round(y$overallReject * corpus$mc_iterations),
                        futilityStop = round(y$futilityStop * corpus$mc_iterations)))
})
cat(sprintf("RPACT S scenarios: %d (%.1f s)\n", length(S), proc.time()[["elapsed"]] - t0)); flush.console()
ref <- list(versions = list(R = R.version.string, rpact = as.character(packageVersion("rpact")),
                            jsonlite = as.character(packageVersion("jsonlite"))), G = G, S = S)
write_lf(toJSON(ref, auto_unbox = TRUE, digits = NA, null = "null", na = "null"), file.path(OUT, "ref_rpact.json"))
cat(sprintf("RPACT-REFERENCE: G=%d exact designs, S=%d scenarios, replay rows=%d (%.1f s)\n", length(G), length(S),
            sum(vapply(S, function(s) s$replay_rows, 0)), proc.time()[["elapsed"]] - t0))
