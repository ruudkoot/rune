(* A run of tests that are commands (docs/plans/unit-testing.md, M3): each
   in a directory of its own of a fixed width under the run's directory, or
   in a directory it names; judged when it ends; its directory removed when
   it passed and kept when it did not; its wall time recorded in the
   history; and every outcome reported.

   Area: Running tests *)
signature RUN =
sig
  (* A test that is a command: what runs, where, what it may take, what it
     waits for, and how its verdict is found.

     `after` names the tests it waits for by path. `judge` finds the
     verdict from how the command ended and the files of its output and
     errors: `NONE` passes, and `SOME (verdict, reason)` does not. `dir` is
     `NONE` for a directory of its own. `env` is `NONE` for the runner's
     environment without what would make a `make` inside it a part of the
     runner's own (`MAKELEVEL`, `MFLAGS`, and the jobs and jobserver of
     `MAKEFLAGS`, whose variables stay) or force colour (`FORCE_COLOR`,
     `CLICOLOR_FORCE`). A command takes no more CPUs than the run has, and
     finds how many it has in `RUNE_TEST_CPUS`, the run's directory in
     `RUNE_TEST_RUN` and the tree's in `RUNE_TEST_ROOT`, both absolute;
     `RUNE_TEST_ACCEPT` is 1 in a run that accepts (`accept`), and
     `RUNE_TEST_NO_BUILD` the tree's directory in a run that makes nothing
     (`make`'s `build` false), so that a run inside the test in the same
     tree (a matrix's) makes nothing either. *)
  type command = {program : string, args : string list, env : string list option, dir : string option,
                  stdin : string option, timeout : Time.time, cap : int, cpus : int, memory : int,
                  pools : string list, exclusive : bool, after : string list,
                  judge : Supervisor.result * {stdout : string, stderr : string} -> (string * string) option}

  (* `exitZero (r, files)` is the verdict of a command that passes when it
     exits with 0.

     Otherwise its verdict is `FAIL`, `TIMEOUT`, `CRASH` (a signal) or
     `LEAK` (it left processes behind), with the end of its output. *)
  val exitZero : Supervisor.result * {stdout : string, stderr : string} -> (string * string) option

  (* `shell (script, cpus)` is a command that runs `script` with `/bin/sh -c`
     in the directory of the tree, judged by `exitZero`.

     Its timeout is an hour, and its output has no cap. *)
  val shell : string * int -> command

  (* `index names` finds a name among `names`: its place, or `NONE`.

     Example: `index (Vector.fromList ["b", "a"]) "a" = SOME 1` *)
  val index : string vector -> string -> int option

  (* `tail (n, file)` is the last `n` lines of `file`, or "" when there is
     none. *)
  val tail : int * string -> string

  (* Whether the run accepts what its tests printed as what they should
     print (`--accept`).

     A judge that reads a golden file writes it instead, and says
     `ACCEPTED`. It is `false` unless the command line sets it. *)
  val accept : bool ref

  (* How a run gets the targets of the tree's Makefile that its tests need
     (`Test.needs`; testing-time M8).

     `command` is the make that started the runner (`MAKE`, which the
     Makefile sets) or `make`, as the shell splits it; `forced` the phony
     targets of the Makefile that make a rule run every time, whose rules
     write their files only when what is in them changes (as `FORCE`); and
     `build` whether the run makes the targets, or only asks make whether
     they are up to date (`--no-build`). *)
  type make = {command : string, forced : string list, build : bool}

  (* `stale {make, root, targets, log}` is the targets of `targets` that
     make would make in the tree `root`: missing, or older than what they
     are made of. Nothing is made.

     Make says, as `make -n -k --debug=b`, with each target of `forced`
     taken as old (`-o`), so that a file a forced rule writes counts as it
     is; its output goes to the file `log`. A target whose staleness only
     the program that makes it decides, a forced one, is up to date when
     it is newer than the prerequisites the Makefile names. When make
     cannot read the Makefile, every target is stale. *)
  val stale : {make : make, root : string, targets : string list, log : string} -> string list

  (* `makeFirst {make, root, cpus, targets}` makes the targets of
     `targets` that are missing or out of date, and is whether there were any.

     They are those whose files the inventory reads to know its tests, such
     as the examples runedoc writes, made before a run reads it again. The
     output of make goes to build/rune-test-first.log, as `run`'s to its
     make.log. A target it could not make, with make's errors, is said and
     left to the run, whose tests it turns into errors. *)
  val makeFirst : {make : make, root : string, cpus : int, targets : string list} -> bool

  (* `run {tests, root, out, history, cpus, memory, keep, reader,
     capabilities, strict, quarantine, about, make}` runs `tests` in `out`
     and is whether all passed.

     Each run has a new directory under `out`. Retention removes only
     finished runs, keeping the last five including this run. Active and
     interrupted runs are preserved for explicit cleanup. A directory
     without write permission is made writable before it is removed; a run
     that still cannot be removed is kept, and named on the standard error,
     and the run goes on.

     The tree's directory is `root`; the run has `cpus` processors and
     `memory` megabytes; it reads and rewrites the history file `history`;
     and `keep` keeps every test's directory. A test that requires a
     capability the machine lacks (of `capabilities`) does not run: it is
     skipped with the capability's hint, or is an ERROR when `strict` says
     so of its path and tags, and the tests that wait for it do not start.
     `about` is what the run was asked, the first line of its events
     (`Report.start`).

     Before any test starts, the run makes the targets its tests need
     (those of the tests that run), each once, in one make of them all
     (`-k`, on `cpus` processors, each recipe's output in one piece with
     why its target was made before it: `--output-sync=target --trace`) as
     `make` says, its output in the file make.log of the run's directory,
     while it holds a lock on the file `build/rune-test-make.lock` of the
     tree, so that one make at a time runs there. A target is made when
     make reached it, which make.log.made lists, not a line of make's
     output, which another recipe's half-written line can run into. With
     `make` that does not build, it asks make which of them are missing or
     out of date (`stale`). A test that needs a target not made, or not up
     to date, does not run and is an ERROR that names the make that would
     make it; the run says make's errors, each after the output of the
     recipe that failed (the end of make's output where it said none).
     Ctrl-C in the make ends the run.

     A test tagged `flaky` that fails runs once more, and is `FLAKY` (no
     failure) when it passes then. A failure that a line of `quarantine`
     covers, of the way `rune-test` and the test's path, is `QUARANTINED`
     until the line's date, and a failure again after it. *)
  val run : {tests : (string * Test.meta * command) list, root : string, out : string, history : string,
             cpus : int, memory : int, keep : bool, reader : Report.reader,
             capabilities : Requirements.capability list, strict : {path : string, tags : string list} -> bool,
             quarantine : Expectations.line list, about : (string * string) list, make : make} -> bool
end
