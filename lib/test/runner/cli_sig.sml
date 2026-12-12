(* The runner's command line (docs/plans/unit-testing.md, D19):

   - `list [FILTER] [--needs]`: the tests, with their tags, and nothing
     run; `--needs` adds the targets each needs made and the capabilities
     it requires;
   - `run [FILTER] [--tier T] [-j N] [--mem MB] [--keep] [--failed]
     [--no-build] [--dry-run]`: the tests the filter selects (and the tier,
     a tag), on `N` processors (by default those of the machine less its
     load from outside, and at least half of them) and `MB` megabytes,
     after a make of the targets they need (`Run.run`); `--failed` runs the
     tests that failed last time, `--keep` keeps every test's directory,
     `--accept` writes what the tests printed into their golden files
     (`Run.accept`), `--no-build` makes nothing and fails a test whose
     target is missing or out of date, and `--dry-run` says which targets
     the run would make (each up to date or not, by `Run.stale`) and which
     tests it would run, skip or fail for a capability, and makes and runs
     nothing;
   - `explain PATH`: a test's command, directory and needs: its CPUs and
     memory, pools, edges, capabilities, targets and timeout;
   - `stats [RUN] [--tsv]`: what a run cost, per suite and per tag, and
     its critical path (`Costs.stats`), then the flakiest tests in the
     history;
   - `slow [RUN] [--over S] [--tsv]`: the tests of a run that break the
     limits on a test's CPU, with their reasons, or every test of `S`
     seconds of CPU or more (`Costs.slow`);
   - `doctor [FILTER]`: the capabilities the tests require, each probed,
     with how to get those that are missing (it fails when one is).

   A run of the tier check, or with `--strict`, fails a test whose
   capability is missing; any other run skips it. The make of a run is the
   one in `MAKE` (the Makefile passes its own), or `make`; a run that make
   started (`MAKELEVEL`) prints the command that runs it without make. For flaky tests
   (docs/plans/unit-testing.md, D17): `--repeat N` runs the selection N
   times, `--until-fail` until a run fails (at most N times, 100 by
   default), and `--under-load` keeps every processor busy beside it.

   A filter is the language of `TestFilter`; two or more of them select
   the tests any of them selects. The tests a selected test waits for are
   selected with it, and a run runs the tests tagged `always` as well.
   `--profile P` is `--tier P`.

   The tier quick, and `--informed`, add every test that failed last time
   or whose verdict has changed between runs, by the history.

   `--affected` keeps, of what is selected, the tests that cover a path
   changed since `HEAD` (in the work tree, or not yet known to git);
   `--since REV` since `REV`, and `--changed FILE` the paths that `FILE`
   lists, one to a line. A test covers the paths its tags `covers:GLOB`
   match; a changed path that no test covers keeps every test. `--root DIR` is the directory of the tree (default `.`), `--out DIR` where
   runs go (default `tests/out/r`; `stats` and `slow` read the last run
   there that has ended, or the run `RUN` names: its directory, its file
   of events, or its name under `--out`), `--history FILE` the history (default
   `build/test-history.tsv`). A run ends the program with success when every
   test passed, with failure otherwise, and with 2 for a mistake in the
   command line.

   Area: Running tests *)
signature CLI =
sig
  (* `main tests` runs the command line's command over `tests`. *)
  val main : Run.command Test.tree -> unit

  (* `mainWith {tests, capabilities, quarantine, forced, listed}` is
     `main (tests ())`, with what the machine and the Makefile give.

     `capabilities` are what tests may require (`Requirements`),
     `quarantine` the file of the quarantine's expectations ("" for none),
     and `forced` the phony targets of the tree's Makefile that make a rule
     run every time (`Run.make`). `listed` are targets whose files the
     inventory reads to know its tests, such as the examples that runedoc
     writes: a run that builds makes those its selected tests need first
     (`Run.makeFirst`) and then reads the inventory, `tests ()`, again.
     `list`, `explain` and dry runs read it once, as it is. *)
  val mainWith : {tests : unit -> Run.command Test.tree, capabilities : Requirements.capability list, quarantine : string,
                  forced : string list, listed : string list} -> unit
end
