(* Shared CLI, tallying, directory walking, and temp-dir lifecycle harness
   for conformance test runners (`tests/runner/*conf.sml`).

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

  (* `parseCli args` splits standard flags (`--filter`, `--max-print`,
     `--list`, `--verbose`, `-v`) out of `args`, returning unknown flags and
     positional arguments in `rest`.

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

  (* `finish t` prints up to `maxPrint` recorded failures and the summary line
     for `t`, returning `OS.Process.success` iff no failures were recorded. *)
  val finish : tally -> OS.Process.status
end
