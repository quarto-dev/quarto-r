test_that("quarto_version returns a numeric version", {
  skip_if_no_quarto()
  expect_s3_class(quarto_version(), "numeric_version")
})

test_that("quarto_run gives guidance in error", {
  # we need to skip previous versions because 1.5.41 introduced an issue solved completely in 1.5.56
  skip_if_quarto_between("1.5.41", "1.5.55")
  local_reproducible_output(width = 1000)
  expect_snapshot(
    error = TRUE,
    quarto_run(c("rend", "--quiet")),
    transform = transform_quarto_cli_in_output()
  )
})

test_that("quarto_run report full quarto cli error message", {
  skip_if_no_quarto()
  local_reproducible_output(width = 1000)
  # Ensure we don't have colors in the output for quarto-cli error
  withr::local_envvar(list(NO_COLOR = 1L))
  # https://github.com/quarto-dev/quarto-r/issues/235
  tmp_proj <- local_quarto_project(type = "book")
  withr::local_dir(tmp_proj)
  # simulate an error by renaming the intro.qmd
  file.rename(from = "intro.qmd", to = "no_intro.qmd")
  expect_snapshot(
    error = TRUE,
    quarto_inspect(),
    transform = transform_quarto_cli_in_output(
      full_path = TRUE,
      dir_only = TRUE,
      hide_stack = TRUE
    )
  )
})

test_that("is_using_quarto correctly check directory", {
  qmd <- local_qmd_file(c("content"))
  # Only qmd
  expect_true(is_using_quarto(dirname(qmd)))
  expect_snapshot(is_using_quarto(dirname(qmd), verbose = TRUE))
  # qmd and _quarto.yml
  write_yaml(
    list(project = list(type = "default")),
    file = file.path(dirname(qmd), "_quarto.yml")
  )
  expect_true(is_using_quarto(dirname(qmd)))
  expect_snapshot(is_using_quarto(dirname(qmd), verbose = TRUE))
  # Only _quarto.yml
  unlink(qmd)
  expect_true(is_using_quarto(dirname(qmd)))
  expect_snapshot(is_using_quarto(dirname(qmd), verbose = TRUE))
  # Empty dir
  unlink(file.path(dirname(qmd), "_quarto.yml"))
  expect_false(is_using_quarto(dirname(qmd)))
  expect_snapshot(is_using_quarto(dirname(qmd), verbose = TRUE))
  # Non empty dir
  withr::local_dir(dirname(qmd))
  withr::local_file("test.txt")
})

test_that("quarto CLI sitrep", {
  skip_if_no_quarto()
  skip_on_cran()
  local_reproducible_output(width = 1000)
  dummy_quarto_path <- xfun::normalize_path("dummy")
  withr::with_envvar(
    list(QUARTO_PATH = dummy_quarto_path, RSTUDIO_QUARTO = NA),
    expect_snapshot(
      quarto_binary_sitrep(debug = TRUE),
      transform = function(lines) {
        gsub(dummy_quarto_path, "<QUARTO_PATH path>", lines, fixed = TRUE)
      }
    )
  )
  withr::with_envvar(
    list(QUARTO_PATH = NA, RSTUDIO_QUARTO = dummy_quarto_path),
    expect_snapshot(
      quarto_binary_sitrep(debug = TRUE),
      transform = function(lines) {
        lines <- gsub(
          dummy_quarto_path,
          "<RSTUDIO_QUARTO path>",
          lines,
          fixed = TRUE
        )
        transform_quarto_cli_in_output(full_path = TRUE)(
          lines
        )
      }
    )
  )

  withr::with_envvar(
    list(QUARTO_PATH = NA, RSTUDIO_QUARTO = NA),
    expect_snapshot(
      quarto_binary_sitrep(debug = TRUE),
      transform = transform_quarto_cli_in_output(
        full_path = TRUE
      )
    )
  )

  # Mock no quarto found
  with_mocked_bindings(
    quarto_path = function(...) NULL,
    expect_snapshot(
      quarto_binary_sitrep(debug = TRUE)
    )
  )
})


test_that("quarto.quiet options controls echo and overwrite function argument", {
  skip_if_no_quarto()
  skip_on_cran()
  qmd <- local_qmd_file("content")
  withr::with_options(list(quarto.quiet = TRUE), {
    expect_output(quarto_render(qmd, quiet = FALSE), regexp = NA)
  })
  withr::with_options(list(quarto.quiet = FALSE), {
    expect_output(quarto_render(qmd, quiet = TRUE))
  })
})

test_that("quarto_available()", {
  expect_error(
    quarto_available("1.5", "1.4"),
    regexp = "Minimum version .* cannot be greater than maximum version .*"
  )

  # Mock no quarto found
  with_mocked_bindings(
    quarto_version = function(...) NULL,
    {
      expect_false(quarto_available())
      expect_error(quarto_available(error = TRUE))
    }
  )

  local_mocked_bindings(
    quarto_version = function(...) as.numeric_version("1.8.4")
  )

  expect_true(quarto_available())
  expect_true(quarto_available("1", "2"))
  expect_false(quarto_available(max = "1.5"))
  expect_error(
    quarto_available(max = "1.6", error = TRUE),
    regexp = "Maximum version expected is 1.6"
  )
  expect_true(quarto_available(min = "1.8.4"))
  expect_false(quarto_available(min = "1.9.5"))
  expect_error(
    quarto_available(min = "1.9.5", error = TRUE),
    regexp = "Minimum version expected is 1.9.5"
  )
})

test_that("quarto sees same libpaths as main process", {
  skip_if_no_quarto()
  skip_on_cran()
  # Issue on windows with libpaths
  # https://github.com/quarto-dev/quarto-r/issues/217
  skip_on_os("windows")
  qmd <- local_qmd_file(c("```{r}", "#| echo: false", ".libPaths()", "```"))
  tmp_lib <- withr::local_tempdir("tmp_libpath")
  withr::local_libpaths(tmp_lib, action = "prefix")
  withr::local_dir(dirname(qmd))
  out <- "out.md"
  # .libPaths() is known in Quarto render
  out <- .render_and_read(qmd, output_format = "gfm")
  expect_match(out, basename(tmp_lib), all = FALSE, fixed = TRUE)
  # Opting-out globally
  withr::with_options(
    list(quarto.use_libpaths = FALSE),
    out <- .render_and_read(qmd, output_format = "gfm")
  )
  expect_no_match(out, basename(tmp_lib), fixed = TRUE)
  # Opting-out at command
  out <- .render_and_read(qmd, output_format = "gfm", libpaths = NULL)
  expect_no_match(out, basename(tmp_lib), fixed = TRUE)
})

make_fake_quarto <- function(dir, version = "1.7.0") {
  if (.Platform$OS.type == "windows") {
    bin <- file.path(dir, "quarto.cmd")
    xfun::write_utf8(c("@echo off", paste("echo", version)), bin)
  } else {
    bin <- file.path(dir, "quarto")
    xfun::write_utf8(c("#!/bin/sh", paste("echo", version)), bin)
    Sys.chmod(bin, "0755")
  }
  xfun::normalize_path(bin)
}

test_that("quarto_path() and find_quarto() use QUARTO_BIN_PATH", {
  empty_dir <- withr::local_tempdir("empty_path_")
  bin_dir <- withr::local_tempdir("quarto_bin_")
  bin_file <- make_fake_quarto(bin_dir, "1.8.10")
  other_dir <- withr::local_tempdir("other_bin_")
  other_file <- make_fake_quarto(other_dir, "1.5.0")

  withr::with_envvar(
    list(
      QUARTO_PATH = NA,
      QUARTO_BIN_PATH = bin_dir,
      QUARTO_EXECUTE_INFO = NA,
      PATH = empty_dir
    ),
    {
      expect_identical(quarto_path(), bin_file)
      expect_identical(find_quarto(), bin_file)
      expect_identical(
        xfun::normalize_path(quarto_path(normalize = FALSE)),
        bin_file
      )
      expect_identical(quarto_version(), as.numeric_version("1.8.10"))
    }
  )

  # QUARTO_BIN_PATH takes precedence over PATH
  withr::with_envvar(
    list(
      QUARTO_PATH = NA,
      QUARTO_BIN_PATH = bin_dir,
      QUARTO_EXECUTE_INFO = NA,
      PATH = other_dir
    ),
    {
      expect_identical(quarto_path(), bin_file)
    }
  )

  # QUARTO_PATH takes precedence over QUARTO_BIN_PATH
  withr::with_envvar(
    list(
      QUARTO_PATH = other_file,
      QUARTO_BIN_PATH = bin_dir,
      PATH = empty_dir
    ),
    {
      expect_identical(quarto_path(), other_file)
    }
  )

  # Nonexistent QUARTO_BIN_PATH falls back to PATH
  withr::with_envvar(
    list(
      QUARTO_PATH = NA,
      QUARTO_BIN_PATH = empty_dir,
      PATH = other_dir
    ),
    {
      expect_identical(quarto_path(), other_file)
    }
  )
})

test_that("quarto_version() uses QUARTO_EXECUTE_INFO", {
  empty_dir <- withr::local_tempdir("empty_path_")
  exec_info <- withr::local_tempfile(fileext = ".json")
  jsonlite::write_json(
    list(format = list(metadata = list("quarto-version" = "1.8.24"))),
    exec_info,
    auto_unbox = TRUE
  )

  withr::with_envvar(
    list(
      QUARTO_PATH = NA,
      QUARTO_BIN_PATH = NA,
      QUARTO_EXECUTE_INFO = exec_info,
      PATH = empty_dir
    ),
    {
      expect_s3_class(quarto_version(), "numeric_version")
      expect_identical(quarto_version(), as.numeric_version("1.8.24"))
      expect_true(quarto_available(min = "1.8"))
      expect_false(quarto_available(min = "1.9"))
    }
  )

  # QUARTO_PATH takes precedence over QUARTO_EXECUTE_INFO
  bin_dir <- withr::local_tempdir("quarto_bin_")
  override_bin <- make_fake_quarto(bin_dir, "1.6.0")
  withr::with_envvar(
    list(
      QUARTO_PATH = override_bin,
      QUARTO_BIN_PATH = NA,
      QUARTO_EXECUTE_INFO = exec_info,
      PATH = empty_dir
    ),
    {
      expect_identical(quarto_version(), as.numeric_version("1.6.0"))
    }
  )

  # Invalid or incomplete QUARTO_EXECUTE_INFO falls back to find_quarto()
  bad_json <- withr::local_tempfile(fileext = ".json")
  xfun::write_utf8("{invalid json", bad_json)
  no_ver_json <- withr::local_tempfile(fileext = ".json")
  jsonlite::write_json(list(format = list()), no_ver_json, auto_unbox = TRUE)

  for (bad_path in c(tempfile(), bad_json, no_ver_json)) {
    withr::with_envvar(
      list(
        QUARTO_PATH = NA,
        QUARTO_BIN_PATH = NA,
        QUARTO_EXECUTE_INFO = bad_path,
        PATH = empty_dir
      ),
      {
        expect_error(
          quarto_version(),
          "Quarto command-line tools path not found"
        )
      }
    )
  }
})

test_that("quarto_path() and quarto_version() work inside a Quarto document", {
  skip_if_no_quarto()
  skip_on_cran()
  install_dev_package()
  expected_path <- quarto_path()
  expected_version <- as.character(quarto_version())
  qmd <- local_qmd_file(c(
    "```{r}",
    "#| echo: false",
    "cat('PATH:', quarto::quarto_path(), '\\n', sep = '')",
    "cat('VERSION:', as.character(quarto::quarto_version()), '\\n', sep = '')",
    "```"
  ))
  out <- .render_and_read(qmd, output_format = "gfm")
  expect_match(out, paste0("PATH:", expected_path), all = FALSE, fixed = TRUE)
  expect_match(
    out,
    paste0("VERSION:", expected_version),
    all = FALSE,
    fixed = TRUE
  )
})
