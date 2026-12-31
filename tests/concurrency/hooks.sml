(* The mutant gmp-hooks (tests/concurrency/mutants.tsv): two VMs of one
   process, a thread each (runevm --copies 2), multiply and divide integers
   whose limbs GMP allocates through its hooks, which the process has once.
   A hook that took the other thread's VM would allocate in its heap, or
   find a primitive entered where none is. Each copy prints one line. *)
val big = IntInf.pow (7, 600)
fun go (0, acc) = acc
  | go (n, acc) =
      let
        val x = big + IntInf.fromInt n
        val p = x * x
      in go (n - 1, if p div x = x andalso p mod x = 0 then acc + 1 else acc) end
val () = print (Int.toString (go (40000, 0)) ^ "\n")
