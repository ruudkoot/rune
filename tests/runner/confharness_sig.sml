(* Extended shared CLI, tallying, directory walking, process capture, tool
   lookup, numeric tolerance, and temp-dir lifecycle harness for conformance
   test runners (`tests/runner/*conf.sml`).

   Area: Testing *)
signature CONF_HARNESS =
sig
  (* Parsed standard conformance-runner CLI options plus unrecognized trailing
     or suite-specific flags in `rest`. *)
  type cli_options = {
    filter : string option,
    maxPrint : int,
    listOnly : bool,
    verbose : bool,
    rest : string list
  }

  (* Mutable pass/skip/fail accumulator for a single conformance suite run. *)
  type tally

  (* `parseCliWith {defaultMaxPrint} args` parses standard flags (`--filter`,
     `--max-print`, `--max-errors`, `--list`, `--verbose`, `-v`) using
     `defaultMaxPrint` when not overridden on the command line.

     Example: `#maxPrint (ConfHarness.parseCliWith {defaultMaxPrint = 40} [])` *)
  val parseCliWith : {defaultMaxPrint : int} -> string list -> cli_options

  (* `parseCli args` splits standard flags (`--filter`, `--max-print`,
     `--max-errors`, `--list`, `--verbose`, `-v`) out of `args` with
     `defaultMaxPrint = 20`, returning unknown flags and positional arguments
     in `rest`.

     Example: `#listOnly (ConfHarness.parseCli ["--list"])` *)
  val parseCli : string list -> cli_options

  (* `newTally {suite, maxPrint}` creates a fresh conformance tally for
     `suite`, capping detailed failure prints at `maxPrint`. *)
  val newTally : {suite : string, maxPrint : int} -> tally

  (* `recordPass (t, name)` records a passing check `name` in `t`. *)
  val recordPass : tally * string -> unit

  (* `recordSkip (t, name, reason)` records a skipped check `name` with
     `reason` in `t`. *)
  val recordSkip : tally * string * string -> unit

  (* `recordFail (t, name, detail)` records a failing check `name` with
     failure `detail` in `t`. *)
  val recordFail : tally * string * string -> unit

  (* `matchesFilter (opts, name)` returns `true` when `opts` has no filter or
     when the filter pattern is a substring of `name`. *)
  val matchesFilter : cli_options * string -> bool

  (* `walkFiles {root, exts}` recursively lists all regular files under
     `root` whose names end with any extension in `exts` (or all non-hidden
     files if `exts` is empty), in sorted path order. *)
  val walkFiles : {root : string, exts : string list} -> string list

  (* `withTempDir prefix f` creates a unique temporary directory prefixed by
     `prefix`, runs `f dir`, and recursively removes `dir` on normal exit or
     exception. *)
  val withTempDir : string -> (string -> 'a) -> 'a

  (* `withWorkDir {prefix, keep} f` runs `f dir` in a unique temporary
     directory, preserving `dir` when `keep = true` and removing it otherwise. *)
  val withWorkDir : {prefix : string, keep : bool} -> (string -> 'a) -> 'a

  (* `whichTool name` searches `PATH` for an executable named `name`, returning
     its full path or `NONE`. *)
  val whichTool : string -> string option

  (* `runShellCapture cmd` runs shell command `cmd` capturing stdout and exit
     status via a private temp file. *)
  val runShellCapture : string -> {status : OS.Process.status, stdout : string}

  (* `parseReal s` parses a standard or scientific decimal real (handling
     leading `-`, `nan`, `inf`). *)
  val parseReal : string -> real option

  (* `approxAbs tol (actual, expected)` returns `true` iff both values are
     finite and `|actual - expected| <= tol`. *)
  val approxAbs : real -> real * real -> bool

  (* `approxRel {rtol, atol} (actual, expected)` returns `true` iff both
     values are finite and `|actual - expected| <= atol + rtol * |expected|`. *)
  val approxRel : {rtol : real, atol : real} -> real * real -> bool

  (* `finish t` prints up to `maxPrint` recorded failures and the summary line
     for `t`, returning `OS.Process.success` iff zero failures occurred. *)
  val finish : tally -> OS.Process.status
end
