(* What earlier runs found (docs/plans/unit-testing.md, D13): per test, the
   last wall times and verdicts and how often it flipped, in a table of
   tab-separated lines that each run rewrites. A fresh tree reads a seed
   instead, which only a run of every test may write, since a test missing
   from it would look cheap (HOL4's rule).

   Area: Running tests *)
signature HISTORY =
sig
  (* A test's record: its path, its last wall times, its last verdict, how
     often its verdict changed, and its last verdicts.

     The wall times are in seconds, newest first, at most five, and so are
     the verdicts (`true` a pass); `flips` counts every run whose verdict
     was not the one before. A file of before the verdicts gives the last
     verdict alone. *)
  type entry = {path : string, walls : real list, passed : bool, flips : int, verdicts : bool list}

  (* A history: the records of the tests, by path. *)
  type history

  (* The empty history.

     Example: `not (isSome (cost (empty, "any")))` *)
  val empty : history

  (* `read file` is the history in `file`, or `empty` when there is none. *)
  val read : string -> history

  (* `write (file, h)` writes `h` to `file`, replacing it. *)
  val write : string * history -> unit

  (* `record (h, {path, wall, passed})` is `h` with the run of a test
     added: its wall time and verdict first among their five, and its flips
     counted.

     Example: `Real.== (valOf (cost (record (empty, {path = "t", wall = 2.0, passed = true}), "t")), 2.0)` *)
  val record : history * {path : string, wall : real, passed : bool} -> history

  (* `cost (h, path)` is what the test of `path` is expected to take: the
     longest of its last wall times, or `NONE` for a test never run. *)
  val cost : history * string -> real option

  (* `failedLast (h, path)` says whether the test of `path` failed the last
     time it ran.

     Example: `failedLast (record (empty, {path = "t", wall = 1.0, passed = false}), "t") = true` *)
  val failedLast : history * string -> bool

  (* `shaky e` says whether the test of the record `e` failed the last time
     it ran or its verdict changed among its last five runs.

     These are the tests that the level quick and `--informed` add: a flip
     older than those five runs no longer adds one.

     Example: `not (shaky {path = "t", walls = [], passed = true, flips = 3, verdicts = [true, true, true, true, true]})` *)
  val shaky : entry -> bool

  (* `entries h` is every record of `h`, by path. *)
  val entries : history -> entry list
end
