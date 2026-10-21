write_lf <- function(x, f) { con <- file(f, "wb"); on.exit(close(con)); writeLines(x, con) }  # LF on every platform
# Planted defects (PREREG.md section 6). Each must make its gate FAIL; plant_all(work) stops otherwise.
plant_all <- function(work) {
  app <- fromJSON(file.path(work, "app_fixed.json"), simplifyVector = FALSE)
  corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
  refG <- fromJSON(file.path(work, "ref_gsdesign.json"), simplifyVector = FALSE)
  refR <- fromJSON(file.path(work, "ref_rpact.json"), simplifyVector = FALSE)
  out <- list()
  # P1: one upper bound x (1 + 1e-8)
  p1 <- app; id1 <- "B-K4-a0.025-b0.1-LDOF-t1"
  i <- which(vapply(p1$designs, function(d) d$id, "") == id1)
  p1$designs[[i]]$default$upper_bound[[2]] <- p1$designs[[i]]$default$upper_bound[[2]] * (1 + 1e-8)
  g <- gate1(refG, p1, "default")
  out$P1 <- list(defect = sprintf("%s upper bound look 2 x (1 + 1e-8)", id1), gate = "gate1a", pass = g$pass, n = g$n, failed = g$pass < g$n)
  # P2: drop one configuration (first design of corpus C)
  p2 <- app; idc <- vapply(p2$designs, function(d) d$id, "")
  drop <- which(startsWith(idc, "C-"))[1]
  out$P2 <- list(defect = sprintf("configuration %s dropped from the app output", idc[drop]), gate = "gate1a")
  p2$designs <- p2$designs[-drop]
  g <- gate1(refG, p2, "default")
  out$P2 <- c(out$P2, list(pass = g$pass, n = g$n, failed = g$pass < g$n))
  # P3: flip one replay rejection flag (S2, first trial rejecting at stage 2)
  for (s in refR$S) file.copy(file.path(work, sprintf("app_fixed_replay_%s.csv.gz", s$id)),
                              file.path(work, sprintf("app_plant3_replay_%s.csv.gz", s$id)), overwrite = TRUE)
  f <- file.path(work, "app_plant3_replay_S2.csv.gz")
  L <- readLines(gzfile(f)); h <- strsplit(L[1], ",")[[1]]
  v <- strsplit(L[-1], ","); st <- as.integer(vapply(v, `[`, "", which(h == "stage"))); rj <- vapply(v, `[`, "", which(h == "reject"))
  k <- which(st == 2 & rj == "1")[1]
  x <- v[[k]]; x[which(h == "reject")] <- "0"; L[k + 1] <- paste(x, collapse = ",")
  con <- gzfile(f, "w"); writeLines(L, con); close(con)
  p3 <- app; p3$variant <- "plant3"
  g <- gate2(work, refR, p3, corpus)
  out$P3 <- list(defect = sprintf("S2 replay row %d: rejection flag flipped 1 -> 0", k), gate = "gate2", pass = g$pass, n = g$n, failed = g$pass < g$n)
  write_lf(toJSON(out, auto_unbox = TRUE, pretty = TRUE), file.path(work, "planted_defects.json"))
  for (nm in names(out)) {
    cat(sprintf("Planted defect %s (%s): %s %d/%d -> %s\n", nm, out[[nm]]$defect, out[[nm]]$gate, out[[nm]]$pass, out[[nm]]$n,
                if (out[[nm]]$failed) "FAIL as required" else "NOT DETECTED"))
  }
  if (!all(vapply(out, function(o) o$failed, TRUE))) stop("A planted defect was not detected")
  invisible(out)
}
