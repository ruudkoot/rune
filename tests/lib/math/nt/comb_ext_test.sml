(* libraries: test/unit rational random math/algebra math/realinf math/nt *)
(* Unit tests for extended H157 Enumerative Combinatorics in lib/math/nt Comb. *)

structure CombExtTest =
struct
  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf literal: " ^ s)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun intListShow (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun infListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun intListListShow (xss : int list list) : string =
    "[" ^ String.concatWith ", " (List.map intListShow xss) ^ "]"

  fun sumList (xs : int list) : int = List.foldl (op +) 0 xs

  fun allDistinct (eq : 'a * 'a -> bool) (xs : 'a list) : bool =
    case xs of
      [] => true
    | y :: ys => not (List.exists (fn u => eq (u, y)) ys) andalso allDistinct eq ys

  (* ---- 1. Stirling numbers (signed, unsigned, 2nd kind) and inversion ---- *)
  fun testStirling () =
    let
      val () =
        Expect.equal (fn (a, b) => a = b, infListShow) ("stirling1Unsigned-5",
          [z 0, z 24, z 50, z 35, z 10, z 1],
          fn () => List.tabulate (6, fn k => Comb.stirling1Unsigned (5, k)))
      val () = Expect.eq IntInf.toString ("stirling1Unsigned-0-0", z 1, fn () => Comb.stirling1Unsigned (0, 0))
      val () = Expect.eq IntInf.toString ("stirling1Unsigned-7-3", z 1624, fn () => Comb.stirling1Unsigned (7, 3))
      val () = Expect.eq IntInf.toString ("stirling1Unsigned-oob-neg", z 0, fn () => Comb.stirling1Unsigned (5, ~1))
      val () = Expect.eq IntInf.toString ("stirling1Unsigned-oob-hi", z 0, fn () => Comb.stirling1Unsigned (5, 6))
      val () = expectMathError ("stirling1Unsigned-neg-n", MathError.Domain, fn () => Comb.stirling1Unsigned (~1, 0))

      (* Sum_k c(n, k) = n! and sign relation s(n, k) = (-1)^(n-k) c(n, k) *)
      val () = List.app
        (fn n =>
          let
            val rowSum =
              List.foldl (fn (k, acc) => IntInf.+ (acc, Comb.stirling1Unsigned (n, k)))
                (z 0) (List.tabulate (n + 1, fn k => k))
            val signOk =
              List.all (fn k =>
                let
                  val s = Comb.stirling1 (n, k)
                  val u = Comb.stirling1Unsigned (n, k)
                  val expected = if (n - k) mod 2 = 0 then u else IntInf.~ u
                in
                  s = expected
                end) (List.tabulate (n + 1, fn k => k))
          in
            Expect.eq IntInf.toString ("stirling1u-sum-" ^ Int.toString n, Comb.factorial n, fn () => rowSum);
            Expect.that ("stirling1-sign-" ^ Int.toString n, signOk)
          end)
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]

      (* Matrix orthogonality: sum_j s(n, j) S(j, k) = delta_{n,k} and sum_j S(n, j) s(j, k) = delta_{n,k} *)
      val () = List.app
        (fn n =>
          List.app (fn k =>
            let
              val delta = if n = k then z 1 else z 0
              val sum1 =
                List.foldl (fn (j, acc) => IntInf.+ (acc, IntInf.* (Comb.stirling1 (n, j), Comb.stirling2 (j, k))))
                  (z 0) (List.tabulate (n + 1, fn j => j))
              val sum2 =
                List.foldl (fn (j, acc) => IntInf.+ (acc, IntInf.* (Comb.stirling2 (n, j), Comb.stirling1 (j, k))))
                  (z 0) (List.tabulate (n + 1, fn j => j))
            in
              Expect.eq IntInf.toString ("stirling-inv1-" ^ Int.toString n ^ "-" ^ Int.toString k, delta, fn () => sum1);
              Expect.eq IntInf.toString ("stirling-inv2-" ^ Int.toString n ^ "-" ^ Int.toString k, delta, fn () => sum2)
            end) (List.tabulate (n + 1, fn k => k)))
        [0, 1, 2, 3, 4, 5, 6, 7]
    in
      ()
    end

  (* ---- 2. Bell, Catalan, Eulerian, and Multinomial ---- *)
  fun testBellCatalanEulerianMultinomial () =
    let
      (* Bell numbers B_0..B_12 and B_20 *)
      val bellKnown =
        [z 1, z 1, z 2, z 5, z 15, z 52, z 203, z 877, z 4140,
         z 21147, z 115975, z 678570, z 4213597]
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("bell-0..12",
        bellKnown, fn () => List.tabulate (13, Comb.bell))
      val () = Expect.eq IntInf.toString ("bell-20", zs "51724158235372", fn () => Comb.bell 20)
      val () = expectMathError ("bell-neg", MathError.Domain, fn () => Comb.bell ~1)
      val () = expectMathError ("bell-budget", MathError.Budget, fn () => Comb.bell 10000)

      (* B_n = sum_k S(n, k) and recurrence B_{n+1} = sum_k C(n, k) B_k *)
      val () = List.app
        (fn n =>
          let
            val sSum =
              List.foldl (fn (k, acc) => IntInf.+ (acc, Comb.stirling2 (n, k)))
                (z 0) (List.tabulate (n + 1, fn k => k))
            val recSum =
              List.foldl (fn (k, acc) => IntInf.+ (acc, IntInf.* (Comb.binomial (z n, k), Comb.bell k)))
                (z 0) (List.tabulate (n + 1, fn k => k))
          in
            Expect.eq IntInf.toString ("bell-stirling-" ^ Int.toString n, Comb.bell n, fn () => sSum);
            Expect.eq IntInf.toString ("bell-recurrence-" ^ Int.toString n, Comb.bell (n + 1), fn () => recSum)
          end)
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]

      (* Catalan numbers C_0..C_12 and C_25 + Segner recurrence *)
      val catKnown =
        [z 1, z 1, z 2, z 5, z 14, z 42, z 132, z 429, z 1430,
         z 4862, z 16796, z 58786, z 208012]
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("catalan-0..12",
        catKnown, fn () => List.tabulate (13, Comb.catalan))
      val () = Expect.eq IntInf.toString ("catalan-25", zs "4861946401452", fn () => Comb.catalan 25)
      val () = expectMathError ("catalan-neg", MathError.Domain, fn () => Comb.catalan ~1)
      val () = List.app
        (fn n =>
          let
            val conv =
              List.foldl (fn (i, acc) => IntInf.+ (acc, IntInf.* (Comb.catalan i, Comb.catalan (n - i))))
                (z 0) (List.tabulate (n + 1, fn i => i))
          in
            Expect.eq IntInf.toString ("catalan-segner-" ^ Int.toString n, Comb.catalan (n + 1), fn () => conv)
          end)
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]

      (* Eulerian numbers A(n, k): known rows, symmetry, sum = n!, Worpitzky, direct perm ascent count *)
      val () = Expect.eq IntInf.toString ("eulerian-0-0", z 1, fn () => Comb.eulerian (0, 0))
      val () = Expect.eq IntInf.toString ("eulerian-0-1", z 0, fn () => Comb.eulerian (0, 1))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("eulerian-4",
        [z 1, z 11, z 11, z 1], fn () => List.tabulate (4, fn k => Comb.eulerian (4, k)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("eulerian-5",
        [z 1, z 26, z 66, z 26, z 1], fn () => List.tabulate (5, fn k => Comb.eulerian (5, k)))
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("eulerian-6",
        [z 1, z 57, z 302, z 302, z 57, z 1], fn () => List.tabulate (6, fn k => Comb.eulerian (6, k)))
      val () = Expect.eq IntInf.toString ("eulerian-oob", z 0, fn () => Comb.eulerian (5, 5))
      val () = expectMathError ("eulerian-neg", MathError.Domain, fn () => Comb.eulerian (~1, 0))

      fun countAscents [] = 0
        | countAscents [_] = 0
        | countAscents (a :: (rest as b :: _)) = (if a < b then 1 else 0) + countAscents rest

      val () = List.app
        (fn n =>
          let
            val perms = Comb.permutations (List.tabulate (n, fn i => i + 1))
            val ks = List.tabulate (n, fn k => k)
            val rowSum = List.foldl (fn (k, acc) => IntInf.+ (acc, Comb.eulerian (n, k))) (z 0) ks
          in
            Expect.eq IntInf.toString ("eulerian-sum-" ^ Int.toString n, Comb.factorial n, fn () => rowSum);
            List.app (fn k =>
              let
                val direct = List.length (List.filter (fn p => countAscents p = k) perms)
              in
                Expect.eq IntInf.toString ("eulerian-direct-" ^ Int.toString n ^ "-" ^ Int.toString k,
                  z direct, fn () => Comb.eulerian (n, k));
                Expect.eq IntInf.toString ("eulerian-sym-" ^ Int.toString n ^ "-" ^ Int.toString k,
                  Comb.eulerian (n, n - 1 - k), fn () => Comb.eulerian (n, k))
              end) ks
          end)
        [1, 2, 3, 4, 5]

      (* Worpitzky identity: x^n = sum_{k=0}^{n-1} A(n, k) C(x + k, n) *)
      val () = List.app
        (fn (n, x) =>
          let
            val lhs = IntInf.pow (z x, n)
            val rhs =
              List.foldl (fn (k, acc) =>
                IntInf.+ (acc, IntInf.* (Comb.eulerian (n, k), Comb.binomial (z (x + k), n))))
                (z 0) (List.tabulate (n, fn k => k))
          in
            Expect.eq IntInf.toString ("worpitzky-" ^ Int.toString n ^ "-" ^ Int.toString x, lhs, fn () => rhs)
          end)
        [(1, 5), (2, 4), (3, 5), (4, 6), (5, 4), (6, 3)]

      (* Multinomial coefficients *)
      val () = Expect.eq IntInf.toString ("multinomial-0-empty", z 1, fn () => Comb.multinomial (0, []))
      val () = Expect.eq IntInf.toString ("multinomial-5-5", z 1, fn () => Comb.multinomial (5, [5]))
      val () = Expect.eq IntInf.toString ("multinomial-5-221", z 30, fn () => Comb.multinomial (5, [2, 2, 1]))
      val () = Expect.eq IntInf.toString ("multinomial-5-023", z 10, fn () => Comb.multinomial (5, [0, 2, 3]))
      val () = Expect.eq IntInf.toString ("multinomial-10-3322", z 25200, fn () => Comb.multinomial (10, [3, 3, 2, 2]))
      val () = Expect.eq IntInf.toString ("multinomial-12-444", z 34650, fn () => Comb.multinomial (12, [4, 4, 4]))
      val () = expectMathError ("multinomial-neg-n", MathError.Domain, fn () => Comb.multinomial (~1, []))
      val () = expectMathError ("multinomial-neg-k", MathError.Domain, fn () => Comb.multinomial (2, [3, ~1]))
      val () = expectMathError ("multinomial-sum-mismatch", MathError.Domain, fn () => Comb.multinomial (5, [2, 2]))
    in
      ()
    end

  (* ---- 3. Partitions: partitionCount, restrictedPartitions, conjugatePartition, dominates ---- *)
  fun testPartitionsExt () =
    let
      (* partitionCount agrees with numbPart and length (partitions opts n) *)
      val () = List.app
        (fn n =>
          Expect.eq IntInf.toString ("partCount-unconstrained-" ^ Int.toString n,
            Comb.numbPart n, fn () => Comb.partitionCount Comb.unconstrainedPart n))
        [0, 1, 2, 5, 10, 20, 30]

      val optCases : (string * Comb.part_opts) list = [
        ("unconstrained", Comb.unconstrainedPart),
        ("maxP3", {minPart = NONE, maxPart = SOME 3, minLen = NONE, maxLen = NONE}),
        ("minP2", {minPart = SOME 2, maxPart = NONE, minLen = NONE, maxLen = NONE}),
        ("range2..4", {minPart = SOME 2, maxPart = SOME 4, minLen = NONE, maxLen = NONE}),
        ("len2..3", {minPart = NONE, maxPart = NONE, minLen = SOME 2, maxLen = SOME 3}),
        ("exactLen3", {minPart = NONE, maxPart = NONE, minLen = SOME 3, maxLen = SOME 3}),
        ("fullConstrained", {minPart = SOME 2, maxPart = SOME 5, minLen = SOME 2, maxLen = SOME 4})
      ]
      val () = List.app
        (fn (tag, opts) =>
          List.app (fn n =>
            let
              val cnt = Comb.partitionCount opts n
              val listed = Comb.partitions opts n
            in
              Expect.eq IntInf.toString ("partCount-vs-enum-" ^ tag ^ "-" ^ Int.toString n,
                z (List.length listed), fn () => cnt)
            end) [0, 1, 3, 6, 9, 12])
        optCases
      val () = Expect.eq IntInf.toString ("partCount-neg", z 0,
        fn () => Comb.partitionCount Comb.unconstrainedPart ~3)

      (* Euler's theorem: partitions into odd parts == partitions into distinct parts *)
      fun countDistinctParts (n : int) : int =
        let
          fun isStrictAsc [] = true
            | isStrictAsc [_] = true
            | isStrictAsc (a :: (rest as b :: _)) = a < b andalso isStrictAsc rest
          fun vecToList v = List.tabulate (Vector.length v, fn i => Vector.sub (v, i))
        in
          List.length (List.filter (fn v => isStrictAsc (vecToList v))
            (Comb.partitions Comb.unconstrainedPart n))
        end

      val () = List.app
        (fn n =>
          let
            val oddAllowed = List.filter (fn x => x mod 2 = 1) (List.tabulate (n, fn i => i + 1))
            val oddParts = Comb.restrictedPartitions (n, oddAllowed)
          in
            Expect.eq Int.toString ("euler-odd-vs-distinct-" ^ Int.toString n,
              countDistinctParts n, fn () => List.length oddParts);
            Expect.that ("restricted-all-sum-" ^ Int.toString n,
              List.all (fn p => sumList p = n) oddParts);
            Expect.that ("restricted-all-distinct-" ^ Int.toString n,
              allDistinct (op =) oddParts)
          end)
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 15]

      val () = Expect.eq Int.toString ("restricted-coins-10", 10,
        fn () => List.length (Comb.restrictedPartitions (10, [5, 1, 2, 2])))
      val () = Expect.equal (fn (a, b) => a = b, intListListShow) ("restricted-neg",
        [], fn () => Comb.restrictedPartitions (~1, [1, 2]))
      val () = expectMathError ("restricted-zero-part", MathError.Domain,
        fn () => Comb.restrictedPartitions (5, [1, 0, 2]))

      (* conjugatePartition & dominates *)
      val () = Expect.equal (fn (a, b) => a = b, intListShow) ("conj-empty",
        [], fn () => Comb.conjugatePartition [])
      val () = Expect.equal (fn (a, b) => a = b, intListShow) ("conj-421",
        [3, 2, 1, 1], fn () => Comb.conjugatePartition [4, 2, 1])
      val () = Expect.equal (fn (a, b) => a = b, intListShow) ("conj-self-321",
        [3, 2, 1], fn () => Comb.conjugatePartition [3, 2, 1])
      val () = expectMathError ("conj-unsorted", MathError.Domain,
        fn () => Comb.conjugatePartition [1, 2])
      val () = expectMathError ("conj-nonpos", MathError.Domain,
        fn () => Comb.conjugatePartition [2, 0])

      (* Incomparable pair at n = 6: [3, 3] vs [4, 1, 1] *)
      val () = Expect.eq Bool.toString ("dom-incomp-33-411", false,
        fn () => Comb.dominates ([3, 3], [4, 1, 1]))
      val () = Expect.eq Bool.toString ("dom-incomp-411-33", false,
        fn () => Comb.dominates ([4, 1, 1], [3, 3]))
      val () = Expect.eq Bool.toString ("dom-diff-weight", false,
        fn () => Comb.dominates ([3, 1], [2, 1]))

      (* Involution and dominance anti-automorphism over all partitions of n = 1..7 *)
      val () = List.app
        (fn n =>
          let
            val parts = Comb.restrictedPartitions (n, List.tabulate (n, fn i => i + 1))
          in
            List.app (fn p =>
              let
                val pc = Comb.conjugatePartition p
              in
                Expect.equal (fn (a, b) => a = b, intListShow) ("conj-invol", p,
                  fn () => Comb.conjugatePartition pc);
                Expect.eq Int.toString ("conj-weight", n, fn () => sumList pc);
                Expect.that ("dom-refl", Comb.dominates (p, p));
                List.app (fn q =>
                  let
                    val dPQ = Comb.dominates (p, q)
                    val dQP = Comb.dominates (q, p)
                    val dConj = Comb.dominates (Comb.conjugatePartition q, pc)
                  in
                    Expect.eq Bool.toString ("dom-conj-rev", dPQ, fn () => dConj);
                    Expect.that ("dom-antisym", not (dPQ andalso dQP) orelse p = q)
                  end) parts
              end) parts
          end)
        [1, 2, 3, 4, 5, 6, 7]
    in
      ()
    end

  (* ---- 4. kSubsets, permutations, derangements, compositions ---- *)
  fun testEnumerations () =
    let
      (* kSubsets *)
      val () = Expect.equal (fn (a, b) => a = b, intListListShow) ("kSubsets-3-2",
        [[1, 2], [1, 3], [2, 3]], fn () => Comb.kSubsets ([1, 2, 3], 2))
      val () = Expect.equal (fn (a, b) => a = b, intListListShow) ("kSubsets-3-0",
        [[]], fn () => Comb.kSubsets ([1, 2, 3], 0))
      val () = Expect.equal (fn (a, b) => a = b, intListListShow) ("kSubsets-3-4",
        [], fn () => Comb.kSubsets ([1, 2, 3], 4))
      val () = List.app (fn n =>
        List.app (fn k =>
          let
            val subs = Comb.kSubsets (List.tabulate (n, fn i => i + 1), k)
          in
            Expect.eq IntInf.toString ("kSubsets-cnt-" ^ Int.toString n ^ "-" ^ Int.toString k,
              Comb.binomial (z n, k), fn () => z (List.length subs));
            Expect.that ("kSubsets-distinct", allDistinct (op =) subs)
          end) (List.tabulate (n + 2, fn k => k))) [0, 1, 2, 3, 4, 5, 6]
      val () = expectMathError ("kSubsets-neg", MathError.Domain, fn () => Comb.kSubsets ([1, 2], ~1))
      val () = expectMathError ("kSubsets-budget", MathError.Budget,
        fn () => Comb.kSubsets (List.tabulate (30, fn i => i), 15))

      (* permutations *)
      val () = Expect.equal (fn (a, b) => a = b, intListListShow) ("perms-0",
        [[]], fn () => Comb.permutations [])
      val () = Expect.equal (fn (a, b) => a = b, intListListShow) ("perms-3",
        [[1, 2, 3], [1, 3, 2], [2, 1, 3], [2, 3, 1], [3, 1, 2], [3, 2, 1]],
        fn () => Comb.permutations [1, 2, 3])
      val () = List.app (fn n =>
        let
          val ps = Comb.permutations (List.tabulate (n, fn i => i + 1))
        in
          Expect.eq IntInf.toString ("perms-len-" ^ Int.toString n, Comb.factorial n, fn () => z (List.length ps));
          Expect.that ("perms-distinct-" ^ Int.toString n, allDistinct (op =) ps)
        end) [0, 1, 2, 3, 4, 5]
      val () = expectMathError ("perms-budget", MathError.Budget,
        fn () => Comb.permutations (List.tabulate (13, fn i => i)))

      (* derangementCount & derangements *)
      val derKnown =
        [z 1, z 0, z 1, z 2, z 9, z 44, z 265, z 1854, z 14833, z 133496, z 1334961]
      val () = Expect.equal (fn (a, b) => a = b, infListShow) ("derangementCount-0..10",
        derKnown, fn () => List.tabulate (11, Comb.derangementCount))
      val () = expectMathError ("derangementCount-neg", MathError.Domain, fn () => Comb.derangementCount ~1)

      (* Identity: sum_{k=0}^n C(n, k) !(n - k) = n! *)
      val () = List.app (fn n =>
        let
          val s =
            List.foldl (fn (k, acc) =>
              IntInf.+ (acc, IntInf.* (Comb.binomial (z n, k), Comb.derangementCount (n - k))))
              (z 0) (List.tabulate (n + 1, fn k => k))
        in
          Expect.eq IntInf.toString ("derangement-id-" ^ Int.toString n, Comb.factorial n, fn () => s)
        end) [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]

      fun isDerangement (n : int) (p : int list) : bool =
        let
          fun check (_, []) = true
            | check (i, x :: xs) = x <> i andalso x >= 1 andalso x <= n andalso check (i + 1, xs)
        in
          List.length p = n andalso check (1, p) andalso allDistinct (op =) p
        end

      val () = List.app (fn n =>
        let
          val ds = Comb.derangements n
        in
          Expect.eq IntInf.toString ("derangements-len-" ^ Int.toString n,
            Comb.derangementCount n, fn () => z (List.length ds));
          Expect.that ("derangements-valid-" ^ Int.toString n, List.all (isDerangement n) ds);
          Expect.that ("derangements-distinct-" ^ Int.toString n, allDistinct (op =) ds)
        end) [0, 1, 2, 3, 4, 5, 6]
      val () = expectMathError ("derangements-budget", MathError.Budget, fn () => Comb.derangements 13)

      (* compositions *)
      val () = Expect.equal (fn (a, b) => a = b, intListListShow) ("comp-0-NONE",
        [[]], fn () => Comb.compositions (0, NONE))
      val () = Expect.equal (fn (a, b) => a = b, intListListShow) ("comp-0-SOME0",
        [[]], fn () => Comb.compositions (0, SOME 0))
      val () = Expect.equal (fn (a, b) => a = b, intListListShow) ("comp-3-SOME0",
        [], fn () => Comb.compositions (3, SOME 0))
      val () = Expect.equal (fn (a, b) => a = b, intListListShow) ("comp-3-SOME4",
        [], fn () => Comb.compositions (3, SOME 4))
      val () = List.app (fn n =>
        let
          val allC = Comb.compositions (n, NONE)
          val expectedCnt = if n = 0 then z 1 else IntInf.pow (z 2, n - 1)
        in
          Expect.eq IntInf.toString ("comp-all-len-" ^ Int.toString n, expectedCnt, fn () => z (List.length allC));
          Expect.that ("comp-all-sum-" ^ Int.toString n, List.all (fn c => sumList c = n andalso List.all (fn x => x > 0) c) allC);
          Expect.that ("comp-all-distinct-" ^ Int.toString n, allDistinct (op =) allC);
          List.app (fn k =>
            let
              val ck = Comb.compositions (n, SOME k)
              val expK =
                if n = 0 andalso k = 0 then z 1
                else if k = 0 orelse k > n then z 0
                else Comb.binomial (z (n - 1), k - 1)
            in
              Expect.eq IntInf.toString ("comp-k-len-" ^ Int.toString n ^ "-" ^ Int.toString k,
                expK, fn () => z (List.length ck));
              Expect.that ("comp-k-valid", List.all (fn c => List.length c = k andalso sumList c = n) ck);
              Expect.that ("comp-k-distinct", allDistinct (op =) ck)
            end) (List.tabulate (n + 2, fn k => k))
        end) [0, 1, 2, 3, 4, 5, 6, 7]
      val () = expectMathError ("comp-neg-n", MathError.Domain, fn () => Comb.compositions (~1, NONE))
      val () = expectMathError ("comp-neg-k", MathError.Domain, fn () => Comb.compositions (3, SOME ~1))
      val () = expectMathError ("comp-budget", MathError.Budget, fn () => Comb.compositions (35, NONE))
    in
      ()
    end

  val tests =
    Test.describe "math/nt/comb-ext"
      [Test.it "stirling-ext" testStirling,
       Test.it "bell-catalan-eulerian-multinomial" testBellCatalanEulerianMultinomial,
       Test.it "partitions-ext" testPartitionsExt,
       Test.it "enumerations" testEnumerations]
end

structure CombExtTestMain =
  Main (struct val name = "math/nt/comb-ext" val tests = CombExtTest.tests end)
val () = CombExtTestMain.main ()
