# Pinned software for validate.R. Any difference stops the run (fail-closed).
PINS <- list(R = "4.6.0", gsDesign = "3.11.0", rpact = "4.4.0", jsonlite = "2.0.0")
NODE_MIN_MAJOR <- 18L
installed_versions <- function() {
  v <- c(R = paste(R.version$major, R.version$minor, sep = "."))
  for (p in setdiff(names(PINS), "R")) v[p] <- tryCatch(as.character(packageVersion(p)), error = function(e) "not installed")
  v
}
check_versions <- function(actual) {
  bad <- names(PINS)[vapply(names(PINS), function(p) !identical(unname(actual[p]), PINS[[p]]), TRUE)]
  if (length(bad)) stop("Version check FAILED (refusing to run): ",
                        paste(sprintf("%s %s (required %s)", bad, actual[bad], unlist(PINS[bad])), collapse = "; "))
  node <- tryCatch(system2(Sys.getenv("NODE", unset = "node"), "--version", stdout = TRUE), error = function(e) "")
  maj <- suppressWarnings(as.integer(sub("^v([0-9]+).*", "\\1", node[1])))
  if (is.na(maj) || maj < NODE_MIN_MAJOR) stop("Node.js >= ", NODE_MIN_MAJOR, " required (found '", node[1], "')")
  node[1]
}
