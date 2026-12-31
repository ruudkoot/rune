(* The sieve of primes as a chain of filters: what does not depend on how its
   parts are run. The first FIBERS primes are wanted, a filter for each; the
   numbers from 2 go down the chain in batches of GRAIN. SIZE is not used. *)
structure Sieve =
struct
  (* the k numbers from n *)
  fun batch (n, k) = List.tabulate (Int.max (1, k), fn i => n + i)
  (* what the filter of the prime p lets through *)
  fun pass (p, numbers) = List.filter (fn n => n mod p <> 0) numbers
  fun result (primes, last, sum) =
    "sieve: " ^ Int.toString primes ^ " primes, the last " ^ Int.toString last ^ ", their sum " ^ Int.toString sum
end
