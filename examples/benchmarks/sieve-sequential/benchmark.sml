(* The chain of filters of shared/concurrent-sieve.sml, a batch through all of
   them before the next: the filters are an array of primes. *)
structure Benchmark =
struct
  val name = "sieve-sequential"
  fun run args =
    let
      val (wanted, grain, _) = Concurrent.arguments name args
      val primes = Array.array (wanted, 0)
      val found = ref 0
      (* a batch at the filter i; the first number to pass the last filter is a prime, and makes the next *)
      fun filters (_, []) = ()
        | filters (i, numbers as p :: rest) =
            if i < !found then filters (i + 1, Sieve.pass (Array.sub (primes, i), numbers))
            else if i = wanted then ()
            else (Array.update (primes, i, p); found := i + 1; filters (i + 1, Sieve.pass (p, rest)))
      fun generate n = if !found = wanted then () else (filters (0, Sieve.batch (n, grain)); generate (n + Int.max (1, grain)))
    in
      generate 2;
      Sieve.result (wanted, if wanted = 0 then 0 else Array.sub (primes, wanted - 1), Array.foldl op+ 0 primes)
    end
end
