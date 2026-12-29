(* Cost breakdown, critical path, and CPU-limit checks over test run events
   (docs/plans/testing/testing-time.md, M2 and D10; docs/testing.md, What a run cost).

   Reads a run's events.jsonl to sum CPU and wall time per suite, per
   component, and per tag, compute the critical path, and report tests that
   exceed CPU limits.

   A run's events, the file events.jsonl in its directory, are a line of
   JSON for each test that ended: its path, its verdict, its times, and
   its suite and tags (`Report.test`). The
   events of a run made before they carried a suite and tags have neither,
   and the inventory of today gives them, for the tests it still has. The
   tests a test waits for are always the inventory's.

   The limits are on a test's CPU, user and system together (D10): a test
   of the level `milestone` of 10 s or more says why, with a tag
   `slow:REASON`; no test of `milestone` takes 60 s or more; no test of
   `quick` takes 5 s or more (D1: the level is a smoke test of under a
   minute); and a test of 300 s or more is in neither `quick` nor
   `milestone`. They are reported and fail nothing, since a test's CPU
   depends on the machine and its load.

   Area: Testing *)
signature COSTS =
sig
  (* `suite {path, tags}` is the suite of the test of `path` and `tags`:
     what its tag `suite:NAME` names, or else the first part of its path.

     Example: `suite {path = "lang/stack/rt.gc", tags = ["check"]} = "lang"`

     Example: `suite {path = "hs/simplify/lazy/x", tags = ["suite:hs/simplify"]} = "hs/simplify"` *)
  val suite : {path : string, tags : string list} -> string

  (* `reason tags` is why a test with the tags `tags` is slow: the text of
     its tag `slow:REASON`, or `NONE` when it has none.

     Example: `reason ["check", "slow:it compiles every program"] = SOME "it compiles every program"` *)
  val reason : string list -> string option

  (* A test as a line of a run's events says: its path, its verdict and its
     times, and its suite and tags where the line has them.

     `cpu` is the user and system time of the test's processes; the times
     are in seconds. *)
  type event = {path : string, verdict : string, wall : real, cpu : real, suite : string option,
                tags : string list option}

  (* `event line` is the event of `line`, a line of a run's events, or
     `NONE` when it is not one.

     Example: `Option.map #path (event "{\"path\":\"a/b\",\"verdict\":\"PASS\",\"wall\":2.0,\"user\":1.5,\"system\":0.5}") = SOME "a/b"`

     Example: `not (isSome (event "{\"verdict\":\"PASS\"}"))` *)
  val event : string -> event option

  (* `find {out, run}` is the file of the events of the run `run`, or of
     the last run under the directory of runs `out` that has ended.

     `run` is a file of events, a run's directory, or the name of a
     directory under `out`. A run has ended when its summary is written
     (the file summary.md), whether it passed, failed or was interrupted.

     Raises: `Fail` when there is no such run. *)
  val find : {out : string, run : string option} -> string

  (* A test of a run with what is known of it: its event's path, verdict
     and times, its suite, its tags, and the tests it waits for.

     The suite and tags are the event's, or the inventory's where the
     event has none; `tags` is `NONE` when neither knows the test. `after`
     is the inventory's. *)
  type test = {path : string, verdict : string, wall : real, cpu : real, suite : string,
               tags : string list option, after : string list}

  (* `read {events, inventory}` is the tests of the file of events
     `events`, in its order, and how many of them took their tags from
     `inventory`.

     `inventory path` is the tags and the edges of the test of `path`, or
     `NONE` for a test it does not have. A line that is not an event is
     passed over. *)
  val read : {events : string, inventory : string -> {tags : string list, after : string list} option}
             -> {tests : test list, inventoried : int}

  (* A group of tests and what they cost: how many, their CPU and the sum
     of their walls, in seconds. *)
  type total = {name : string, tests : int, cpu : real, wall : real}

  (* `bySuite tests` is the cost of each suite of `tests`, the most CPU
     first.

     Example: `List.map #name (bySuite [{path = "a/x", verdict = "PASS", wall = 1.0, cpu = 1.0, suite = "a", tags = SOME [], after = []}, {path = "b/y", verdict = "PASS", wall = 1.0, cpu = 3.0, suite = "b", tags = SOME [], after = []}]) = ["b", "a"]` *)
  val bySuite : test list -> total list

  (* `byTag tests` is the cost of each tag of `tests` but its components,
     the most CPU first.

     A test counts under each of its tags, under `(none)` when it has none
     and under `(unknown)` when its tags are not known. *)
  val byTag : test list -> total list

  (* `byComponent tests` is the cost of each component of `tests`, the
     most CPU first.

     A test counts under each component its tags name (`Components.ofTags`),
     under `(none)` when they name none and under `(unknown)` when its tags
     are not known. *)
  val byComponent : test list -> total list

  (* `criticalPath tests` is the longest chain of `tests` through the
     tests each waits for, by their walls: its wall and its tests, the
     first first.

     It is what the run could not take less than with every processor it
     wanted. A test waits only for the tests of `tests`.

     Example: `#tests (criticalPath [{path = "a", verdict = "PASS", wall = 2.0, cpu = 2.0, suite = "a", tags = SOME [], after = []}, {path = "b", verdict = "PASS", wall = 3.0, cpu = 3.0, suite = "b", tags = SOME [], after = ["a"]}, {path = "c", verdict = "PASS", wall = 4.0, cpu = 4.0, suite = "c", tags = SOME [], after = []}]) = ["a", "b"]` *)
  val criticalPath : test list -> {wall : real, tests : string list}

  (* ---- The limits *)

  (* A limit that a test breaks. *)
  datatype breach =
      Night        (* 300 s or more, in `quick` or `milestone` *)
    | Most         (* 60 s or more, in `milestone` *)
    | Quick        (* 5 s or more, in `quick` *)
    | Unexplained  (* 10 s or more, in `milestone`, without a reason *)
    | Unknown      (* 10 s or more, its levels not known *)

  (* `breach t` is the gravest limit that the test `t` breaks, or `NONE`.

     A test whose tags are not known is `Unknown` from the least of the
     limits on.

     Example: `breach {path = "a", verdict = "PASS", wall = 70.0, cpu = 70.0, suite = "a", tags = SOME ["milestone", "slow:it must"], after = []} = SOME Most`

     Example: `breach {path = "a", verdict = "PASS", wall = 6.0, cpu = 6.0, suite = "a", tags = SOME ["milestone", "quick"], after = []} = SOME Quick` *)
  val breach : test -> breach option

  (* ---- The reports *)

  (* `stats {events, read, tsv}` is the report of `bin/rune-test stats` on
     the run whose events are the file `events`.

     `read` is what `read` made of them. The report is the run's CPU and
     wall per suite, per component and per tag, with their totals, and its
     critical path,
     in plain text with aligned columns, or with `tsv` a table of
     tab-separated values with a header line. *)
  val stats : {events : string, read : {tests : test list, inventoried : int}, tsv : bool} -> string

  (* `slow {events, read, over, tsv}` is the report of `bin/rune-test slow`
     on the run whose events are the file `events`.

     `read` is what `read` made of them. The report is the tests of the
     run that break a limit, under the gravest, with the reason each
     gives; or with `over` `SOME s` every test of `s` seconds of CPU or
     more. It is plain text, or with `tsv` a table of tab-separated
     values with a header line. *)
  val slow : {events : string, read : {tests : test list, inventoried : int}, over : real option, tsv : bool} -> string
end
