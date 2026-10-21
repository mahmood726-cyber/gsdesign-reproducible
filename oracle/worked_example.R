# Worked example (not part of the gated counts): the COLCORONA interim-monitoring plan
# (Tardif et al., Lancet Respir Med 2021; doi:10.1016/S2213-2600(21)00222-8): efficacy analyses after 25%, 50% and 75% of
# primary-endpoint events and a final analysis, Lan-DeMets O'Brien-Fleming alpha spending, two-sided alpha 0.05, power 80%.
# gsDesign test.type = 2 (symmetric two-sided, alpha 0.025 per side). Writes <OUT>/worked_example_gsdesign.json.
suppressPackageStartupMessages({ library(gsDesign); library(jsonlite) })
write_lf <- function(x, f) { con <- file(f, "wb"); on.exit(close(con)); writeLines(x, con) }  # LF on every platform
OUT <- if (exists("OUT")) OUT else ".validate-work"
x <- gsDesign(k = 4, test.type = 2, alpha = 0.025, beta = 0.2, timing = c(0.25, 0.5, 0.75, 1), sfu = sfLDOF)
# operating characteristics for the normal approximation used in the page's simulation panel:
# difference in proportions 7% vs 5.25% (the trial's planning assumption), N = 6000, per-patient SD from the pooled rate
p <- (0.07 + 0.0525) / 2
res <- list(upper_bound = x$upper$bound, lower_bound = x$lower$bound, n_I = x$n.I,
            cum_alpha_two_sided = 2 * cumsum(x$upper$spend), upper_prob1 = x$upper$prob[, 2], en = x$en,
            nominal_p_two_sided = 2 * pnorm(-x$upper$bound),
            sim_inputs = list(sd = sqrt(p * (1 - p)), delta = 0.0175, N = 6000))
write_lf(toJSON(res, auto_unbox = TRUE, digits = NA), file.path(OUT, "worked_example_gsdesign.json"))
print(gsBoundSummary(x))
cat(sprintf("WORKED EXAMPLE: upper bounds %s; inflation %.6f\n", paste(sprintf("%.4f", x$upper$bound), collapse = ", "), x$n.I[4]))
