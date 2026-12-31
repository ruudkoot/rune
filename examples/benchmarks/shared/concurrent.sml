(* What the suite's concurrent programs share (examples/benchmarks/README.md,
   Concurrent programs; docs/plans/concurrent-runtime/concurrent-runtime.md,
   D60): their three arguments, their one source of numbers and the modulus of
   their checksums. No program of them reads a clock, and what depends on a
   schedule goes to standard error.

   Every value fits a 31-bit int: the congruence is worked out in Word32, and a
   checksum below the modulus leaves room for what is added to it. *)
structure Concurrent =
struct
  (* FIBERS GRAIN SIZE: how many fibers, how much work one does between two
     points where it could be parted from it, and how much work there is *)
  fun arguments name args =
    case args of
      [fibers, grain, size] =>
        let fun number (what, least) text = BenchInput.between (least, 1000000) (BenchInput.integer text)
        in (number ("fibers", 0) fibers, number ("grain", 0) grain, number ("size", 0) size) end
    | _ => raise Fail (name ^ " expects FIBERS GRAIN SIZE")

  (* the numbers after a seed, each below 2^31; `high (s, k)` is one without
     its low k bits, which repeat soonest *)
  fun next (s : Word32.word) : Word32.word = Word32.andb (s * 0w1103515245 + 0w12345, 0wx7FFFFFFF)
  fun high (s : Word32.word, bits : Word.word) : int = Word32.toInt (Word32.>> (s, bits))

  val modulus = 1000000007

  (* f of every i of [lo, hi), in order *)
  fun upto (lo, hi, f : int -> unit) =
    let fun go i = if i >= hi then () else (f i; go (i + 1)) in go lo end

  (* the workers of a program that takes turns without fibers: `turns (workers,
     per, grain, f)` does f (w, i) for the `per` steps i of each worker w, in
     turns of GRAIN steps, a worker after the other *)
  fun turns (workers, per, grain, f : int * int -> unit) =
    let
      val grain = Int.max (1, grain)
      fun round first =
        if first >= per then ()
        else (upto (0, workers, fn w => upto (first, Int.min (per, first + grain), fn i => f (w, i))); round (first + grain))
    in round 0 end
end
