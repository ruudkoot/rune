(* Shared 16 MiB capped-heap DoS bomb and constant-memory streaming proof harness
   for `tests/runner/*-bomb-bound.sml` and `*-stream-bound.sml`.

   Area: Testing *)
signature BOMB_HARNESS =
sig
  (* `repeatStr (s, n)` concatenates `n` copies of `s` in O(n * size s) via `CharBuf`.

     Example: `BombHarness.repeatStr ("ab", 3) = "ababab"` *)
  val repeatStr : string * int -> string

  (* `expectReject {name, run, isExpected}` runs `run ()`, succeeding iff it raises an exception accepted by `isExpected`. *)
  val expectReject : {name : string, run : unit -> 'a, isExpected : exn -> bool} -> bool

  (* `runSuite {suite, checks}` executes all named bomb checks, prints standardized `PASS`/`FAIL` lines, and exits non-zero on failure. *)
  val runSuite : {suite : string, checks : (string * (unit -> bool)) list} -> unit

  (* `parseTargetBytes {defaultBytes, args}` parses an optional target byte count for streaming bound proofs. *)
  val parseTargetBytes : {defaultBytes : IntInf.int, args : string list} -> IntInf.int
end
