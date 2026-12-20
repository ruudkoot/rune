(* Lazy mathematical streams and fold iterators covering all 12 pure-math
   number-theoretic and combinatorial `for*` generators from PARI/GP 2.19.1.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `forprime`, `forprimestep`, `forcomposite`, `fordiv`,
   `fordivfactored`, `forfactored`, `forsquarefree`, `forpart`, `forperm`,
   `forsubgroup`, `forsubset`, `forvec`. *)
signature MATH_ITER =
sig
  (* ---- Lazy stream type ---- *)

  (* Pure lazy stream node producing one mathematical object at a time with `O(1)` working memory. *)
  datatype 'a stream = Nil | Cons of 'a * (unit -> 'a stream)

  (* `fold f acc s` folds `f` strictly over finite stream `s`. *)
  val fold : ('a * 'b -> 'b) -> 'b -> 'a stream -> 'b

  (* `app f s` applies `f` to every element of finite stream `s`. *)
  val app : ('a -> unit) -> 'a stream -> unit

  (* `take (n, s)` materializes up to the first `n` elements of `s`. *)
  val take : int * 'a stream -> 'a list

  (* ---- Number-theoretic streams ---- *)

  (* `primes (lo, hiOpt)` streams primes `p >= lo` (up to `hi` when `SOME hi`).

     Equivalents: PARI/GP `forprime`. *)
  val primes : IntInf.int * IntInf.int option -> IntInf.int stream

  (* `primeStep (lo, hiOpt, residue, modulus)` streams primes `p >= lo` with `p = residue (mod modulus)`.

     Equivalents: PARI/GP `forprimestep`. *)
  val primeStep : IntInf.int * IntInf.int option * IntInf.int * IntInf.int -> IntInf.int stream

  (* `composites (lo, hiOpt)` streams composite integers `c >= lo` (up to `hi` when `SOME hi`).

     Equivalents: PARI/GP `forcomposite`. *)
  val composites : IntInf.int * IntInf.int option -> IntInf.int stream

  (* `divisors n` streams positive divisors of `|n|` in ascending order.

     Equivalents: PARI/GP `fordiv`. *)
  val divisors : IntInf.int -> IntInf.int stream

  (* `divisorsFactored n` streams `(d, factorization(d))` over positive divisors of `|n|`.

     Equivalents: PARI/GP `fordivfactored`. *)
  val divisorsFactored : IntInf.int -> (IntInf.int * FactorInt.factorization) stream

  (* `factored (lo, hi)` streams `(n, factorization(n))` for `lo <= n <= hi` using a segmented factor sieve.

     Equivalents: PARI/GP `forfactored`. *)
  val factored : IntInf.int * IntInf.int -> (IntInf.int * FactorInt.factorization) stream

  (* `squareFree (lo, hi)` streams squarefree integers `n` in `[lo, hi]` with their factorizations.

     Equivalents: PARI/GP `forsquarefree`. *)
  val squareFree : IntInf.int * IntInf.int -> (IntInf.int * FactorInt.factorization) stream

  (* ---- Combinatorial streams ---- *)

  (* `parts (opts, n)` streams all integer partitions of `n` obeying `opts`.

     Equivalents: PARI/GP `forpart`. *)
  val parts : Comb.part_opts * int -> int vector stream

  (* `perms n` streams all permutations of `{1, ..., n}` in lexicographic order.

     Equivalents: PARI/GP `forperm`. *)
  val perms : int -> Perm.t stream

  (* `subgroups {bound, exactIndex} g` streams subgroups of finite abelian group `g`.

     Equivalents: PARI/GP `forsubgroup`. *)
  val subgroups : {bound : IntInf.int option, exactIndex : bool} -> AbelianGroup.t -> AbelianGroup.subgroup stream

  (* `subsets (n, kOpt)` streams subsets of `{1, ..., n}` (of exact size `k` when `SOME k`, or all sizes when `NONE`).

     Equivalents: PARI/GP `forsubset`. *)
  val subsets : int * int option -> int vector stream

  (* `vecs {bounds, ordering}` streams integer tuples `v` with `lo_i <= v_i <= hi_i` (`ordering`: `0` unrestricted, `1` non-decreasing, `2` strictly increasing).

     Equivalents: PARI/GP `forvec`. *)
  val vecs : {bounds : (IntInf.int * IntInf.int) vector, ordering : int} -> IntInf.int vector stream
end
