(* The C test of the heap of timers: tests/runtime/timer_test.c, built of
   the runtime's file with no VM. Its FAIL lines fail it. *)
structure IoTests =
struct
  open Sh
  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  fun run (name, program, args) =
    Test.needs [program]
      (Test.it name {program = fromRoot program, args = fromRoot program :: args, env = NONE, dir = NONE, stdin = NONE,
                     timeout = Time.fromSeconds 600, cap = 0, cpus = 2, memory = 200, pools = [], exclusive = false, after = [],
                     judge = failLines} : Run.command Test.tree)

  fun tree () =
    tagged ["component:runtime"] (Test.describe "io"
      [tagged ["check", "test-low-level"] (Test.describe ""
         [run ("timers", "build/timer_test", [])])])
end
