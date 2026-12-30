(* Rule-based test levels (`milestone`, `campaign`, `nightly`) and CPU budgeting
   (docs/plans/testing/testing-time.md, D1, D4, D5 and M4; docs/testing.md, Levels).

   Selects `milestone` within `campaign` within `nightly` by inventory rules and
   tracks the CPU budget of `milestone`.

   - `campaign` is every test of the tags `check` and `nightly` but those
     of `measure` and the hosts' (a test that needs a compiler other than
     Rune's, by the inventory's rule, or waits for a test that does);
   - `milestone` is the tests of `campaign` that are of `check` too and
     that the milestone's rule holds: a base of the tests the inventory
     calls always in it, and of those it calls small under the file's
     threshold of CPU; the tests the file names (a catalogued fault's, a
     mutant's catcher, a pair of a program and a way); then the programs
     of the file's order, each with its differential checks and its way,
     as many as the budget leaves; and then, in what still remains, a
     window of the rest that moves with a seed, so that each program comes
     round;
   - `nightly` is every test of `check` and `nightly`, the hosts' among
     them.

   The file of the levels is lines of fields apart by tabs; a line that
   begins with # and an empty line say nothing:

   - `budget CPU` and `threshold CPU`, in seconds;
   - `suite NAME BASE_TESTS BASE_CPU TESTS CPU`: the CPU of record of the
     suite's tests in the base, and of its tests of the level `nightly`
     with no line of their own, from whose means a test with no line of
     its own is predicted;
   - `slow PATH CPU`: a small test that takes the threshold or more, with
     the tests it waits for outside the base, and so is out of it;
   - `cpu PATH CPU`: a test of the level `nightly` of 10 s or more that no
     other line names, predicted by its own CPU;
   - `fault PATH CPU IDS`, `catch PATH CPU IDS` and `pair PATH CPU`: a test
     in the level, with why;
   - `order PROGRAM CPU` and `rotate PROGRAM CPU`: the programs, first
     first, with the CPU of their checks and way.

   The CPU of record is user and system time from the events of runs, as
   `bin/rune-test levels --write RUN...` writes them; a prediction is that
   CPU, or its suite's mean for a test it does not know.

   Area: Testing *)
signature LEVELS =
sig
  (* What a test is to the rule of the level `milestone`.

     `Check p` is a differential check of the program `p`, and `Way p` a
     run of `p` that comes with its checks; the base holds `Always` and
     `Small` (under the threshold), and no `Other`. *)
  datatype kind = Always | Small | Check of string | Way of string | Other

  (* The inventory's rule: the kind of the test of a path, and whether a
     test, by its tags and what it requires, is a host's. *)
  type rules = {kind : string -> kind, host : {tags : string list, requires : string list} -> bool}

  (* `noRules` calls every test `Other` and none a host's. *)
  val noRules : rules

  (* A file of the levels, read. *)
  type record

  (* `empty` is the file with no line: a budget of 0 s and nothing named. *)
  val empty : record

  (* `parse text` is the file of the lines of `text`.

     Raises: `Fail` with the line's number when a line is not one of the
     file's.

     Example: `Real.== (budget (parse "budget\t11500\n# prose\nthreshold\t5\n"), 11500.0)`

     Example: `Real.== (threshold (parse "budget\t100\nthreshold\t2.5\n"), 2.5)` *)
  val parse : string -> record

  (* `read file` is the file of the levels `file`.

     Raises: `Fail` when it cannot be read or a line is not one of the
     file's. *)
  val read : string -> record

  (* `budget r` is the CPU in seconds that the level `milestone` may take. *)
  val budget : record -> real

  (* `threshold r` is the CPU in seconds under which a small test is in
     the base. *)
  val threshold : record -> real

  (* `select name` is the filter of `--level name`: the tag `name`, but
     `check` is `campaign` and `check` together, and `nightly` is `check`
     and `nightly` together.

     `check` was the tier `make check` ran; for a release it selects what
     it did and the level `campaign` besides.

     Example: `select "milestone" = "tag:milestone"`

     Example: `select "check" = "tag:campaign | tag:check"` *)
  val select : string -> string

  (* `strict (name, tags)` is whether a run of the level `name` makes a
     missing capability of a test of `tags` an error, not a skip.

     It does for the tests of `check` in the levels `milestone`,
     `campaign` and `check`, as `make check` did.

     Example: `strict ("campaign", ["check"]) andalso not (strict ("campaign", ["nightly"]))` *)
  val strict : string * string list -> bool

  (* `tag {rules, record, seed, after} tests` is `tests`, those of the
     level `campaign` tagged `campaign`, those of `milestone` `milestone`,
     and the hosts' `flaky`.

     A host's test runs once more when it fails, and a pass then is
     `FLAKY` (docs/testing.md, Flaky tests); Rune's own never do.

     What a test tagged `quick` waits for is tagged `quick` too, since a
     run of the level runs it (`lang/test/X`'s compile `compile/stack/X`):
     `bin/rune-test levels` counts it, and `slow` holds it to the 5 s.

     `seed` picks the window of the programs that rotate: the window of a
     seed is the next after that of the seed before. `after leaf` is the
     paths of the tests a test waits for: the levels milestone and quick
     hold them too, and the milestone's budget pays for them. *)
  val tag : {rules : rules, record : record, seed : int, after : 'a -> string list}
            -> {path : string, meta : Test.meta, leaf : 'a} list -> {path : string, meta : Test.meta, leaf : 'a} list

  (* `cost {rules, record, after} tests` is the CPU in seconds the file
     predicts of the test of a path among `tests`, and 0 of another path.

     It is the test's own line's CPU, or its suite's mean, as the budget of
     `milestone` counts it; the shards of a run are balanced by it
     (`Shards`), since it is the same in every job of a workflow, as the
     history of each is not. *)
  val cost : {rules : rules, record : record, after : 'a -> string list}
             -> {path : string, meta : Test.meta, leaf : 'a} list -> string -> real

  (* `report {rules, record, seed, after, tests}` is the text of
     `bin/rune-test levels` and whether the levels hold.

     `tests` are tagged by `tag`. The text gives each level's tests and
     predicted CPU, the parts of `milestone` and its window of programs,
     and a line `FAIL` for each test of `milestone` not in `campaign`, of
     `campaign` not in `nightly`, of `campaign` that waits for one not in
     it, each line of the file that names a test or program the level
     does not have, and the budget when `milestone` is over it; they hold
     when there is none. *)
  val report : {rules : rules, record : record, seed : int, after : 'a -> string list,
                tests : {path : string, meta : Test.meta, leaf : 'a} list} -> {text : string, ok : bool}

  (* `write {rules, record, after, tests, cpu, source}` is the file
     `record` made anew for `tests`, its CPU of record by `cpu`, and its
     lines dropped.

     `cpu path` is the CPU in seconds of the test of `path`, or `NONE`
     when no run measured it; `source` names the runs in the file's head.
     A small test is slow when its CPU, and that of the tests it waits for
     (`after`) outside the base, is the threshold or more.
     A line that names a test, or a program, no longer of the level is
     dropped; the programs that rotate keep their order, and new ones
     follow it by name. *)
  val write : {rules : rules, record : record, after : 'a -> string list,
               tests : {path : string, meta : Test.meta, leaf : 'a} list, cpu : string -> real option, source : string}
              -> {text : string, dropped : string list}
end
