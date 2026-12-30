(* libraries: test/unit rational math/algebra math/nt math/poly math/realinf math/linalg *)
(* M14 black-box acceptance tests for lib/math/linalg Part 2:
   Lattice and QuadForm. *)

structure LatticeQFormTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun mathErrorKindStr (k : MathError.kind) : string =
    case k of
      MathError.Domain => "Domain"
    | MathError.DimensionMismatch => "DimensionMismatch"
    | MathError.DivByZero => "DivByZero"
    | MathError.RingMismatch => "RingMismatch"
    | MathError.Budget => "Budget"
    | _ => "Other"

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": expected " ^ mathErrorKindStr expected ^ ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")")

  fun expectDomainOrDim (label : string, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = MathError.Domain orelse kind = MathError.DimensionMismatch then
        Expect.that (label ^ "-" ^ mathErrorKindStr kind, true)
      else Expect.fail (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")")

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intMatFromList (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  fun ratMatFromList (rows : R.t list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map Vector.fromList rows))

  fun infVecFromList (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map z xs)

  fun ratVecFromList (xs : R.t list) : R.t vector =
    Vector.fromList xs

  fun intMatShow (m : IntMat.t) : string =
    "[" ^
    String.concatWith "; "
      (List.map
         (fn row =>
            "[" ^ String.concatWith ", " (List.map IntInf.toString (vecToList row)) ^ "]")
         (vecToList (IntMat.toRows m))) ^
    "]"

  fun ratMatShow (m : RatMat.t) : string =
    "[" ^
    String.concatWith "; "
      (List.map
         (fn row =>
            "[" ^ String.concatWith ", " (List.map R.toString (vecToList row)) ^ "]")
         (vecToList (RatMat.toRows m))) ^
    "]"

  fun infVecShow (v : IntInf.int vector) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString (vecToList v)) ^ "]"

  (* Exact rational Gram-Schmidt & LLL verification for column matrices *)
  fun ratDot (u : R.t vector, v : R.t vector) : R.t =
    let
      val n = Vector.length u
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, R.+ (acc, R.* (Vector.sub (u, i), Vector.sub (v, i))))
    in
      go (0, R.zero)
    end

  fun ratVecSubScaled (u : R.t vector, c : R.t, v : R.t vector) : R.t vector =
    Vector.tabulate (Vector.length u, fn i =>
      R.- (Vector.sub (u, i), R.* (c, Vector.sub (v, i))))

  (* Check that columns of B (all nonzero) satisfy size-reduction |mu_{i,j}| <= 1/2
     and Lovasz condition with parameter delta. *)
  fun isLllReducedCols (delta : R.t, cols : IntInf.int vector list) : bool =
    let
      val m = List.length cols
      val bVecs = Array.fromList (List.map (fn c => Vector.map (fn x => R.make (x, z 1)) c) cols)
      val bStar = Array.array (m, Vector.fromList [])
      val norms = Array.array (m, R.zero)
      val mu = Array.tabulate (m, fn _ => Array.array (m, R.zero))
      fun compute i =
        if i >= m then true
        else
          let
            val bi = Array.sub (bVecs, i)
            fun proj (j, cur) =
              if j >= i then cur
              else
                let
                  val nj = Array.sub (norms, j)
                in
                  if R.isZero nj then proj (j + 1, cur)
                  else
                    let
                      val bsj = Array.sub (bStar, j)
                      val mij = R./ (ratDot (bi, bsj), nj)
                    in
                      Array.update (Array.sub (mu, i), j, mij);
                      proj (j + 1, ratVecSubScaled (cur, mij, bsj))
                    end
                end
            val bsi = proj (0, bi)
            val nsi = ratDot (bsi, bsi)
          in
            if R.isZero nsi then false
            else (Array.update (bStar, i, bsi); Array.update (norms, i, nsi); compute (i + 1))
          end
    in
      compute 0 andalso
      List.all (fn i =>
        List.all (fn j =>
          let val mij = Array.sub (Array.sub (mu, i), j)
          in R.<= (R.abs mij, q (1, 2))
          end) (List.tabulate (i, fn j => j)))
        (List.tabulate (m, fn i => i)) andalso
      List.all (fn k =>
        let
          val mkk1 = Array.sub (Array.sub (mu, k), k - 1)
          val lhs = R.* (delta, Array.sub (norms, k - 1))
          val rhs = R.+ (Array.sub (norms, k), R.* (R.* (mkk1, mkk1), Array.sub (norms, k - 1)))
        in
          R.<= (lhs, rhs)
        end) (List.tabulate (Int.max (0, m - 1), fn k => k + 1))
    end

  (* Check Lovasz condition directly on a positive-definite reduced Gram matrix G *)
  fun isLllReducedGram (delta : R.t, g : IntMat.t) : bool =
    let
      val n = IntMat.rows g
      val gRat = RatMat.fromIntMat g
      val mu = Array.tabulate (n, fn _ => Array.array (n, R.zero))
      val bNorm = Array.array (n, R.zero)
      fun compute i =
        if i >= n then true
        else
          let
            fun loopJ j =
              if j >= i then ()
              else
                let
                  val gij = RatMat.sub (gRat, i, j)
                  fun sumK (k, acc) =
                    if k >= j then acc
                    else
                      let
                        val mik = Array.sub (Array.sub (mu, i), k)
                        val mjk = Array.sub (Array.sub (mu, j), k)
                        val nk = Array.sub (bNorm, k)
                      in
                        sumK (k + 1, R.+ (acc, R.* (R.* (mik, mjk), nk)))
                      end
                  val nj = Array.sub (bNorm, j)
                  val mij = R./ (R.- (gij, sumK (0, R.zero)), nj)
                in
                  Array.update (Array.sub (mu, i), j, mij);
                  loopJ (j + 1)
                end
            val () = loopJ 0
            fun sumDiag (k, acc) =
              if k >= i then acc
              else
                let
                  val mik = Array.sub (Array.sub (mu, i), k)
                  val nk = Array.sub (bNorm, k)
                in
                  sumDiag (k + 1, R.+ (acc, R.* (R.* (mik, mik), nk)))
                end
            val ni = R.- (RatMat.sub (gRat, i, i), sumDiag (0, R.zero))
          in
            if R.<= (ni, R.zero) then false
            else (Array.update (bNorm, i, ni); compute (i + 1))
          end
    in
      compute 0 andalso
      List.all (fn i =>
        List.all (fn j =>
          R.<= (R.abs (Array.sub (Array.sub (mu, i), j)), q (1, 2)))
          (List.tabulate (i, fn j => j)))
        (List.tabulate (n, fn i => i)) andalso
      List.all (fn k =>
        let
          val mkk1 = Array.sub (Array.sub (mu, k), k - 1)
          val lhs = R.* (delta, Array.sub (bNorm, k - 1))
          val rhs = R.+ (Array.sub (bNorm, k), R.* (R.* (mkk1, mkk1), Array.sub (bNorm, k - 1)))
        in
          R.<= (lhs, rhs)
        end) (List.tabulate (Int.max (0, n - 1), fn k => k + 1))
    end

  fun isZeroIntVec (v : IntInf.int vector) : bool =
    List.all (fn x => x = z 0) (vecToList v)

  fun evalQuadInt (g : IntMat.t, x : IntInf.int vector) : IntInf.int =
    let
      val xm = IntMat.fromCols (Vector.fromList [x])
      val res = IntMat.mul (IntMat.transpose xm, IntMat.mul (g, xm))
    in
      IntMat.sub (res, 0, 0)
    end

  fun symCongruence (u : IntMat.t, g : IntMat.t) : IntMat.t =
    IntMat.mul (IntMat.transpose u, IntMat.mul (g, u))

  (* Canonical root lattices *)
  val a3Gram : IntMat.t =
    intMatFromList [[2, ~1, 0], [~1, 2, ~1], [0, ~1, 2]]

  val d4Gram : IntMat.t =
    intMatFromList
      [[2, ~1, 0, 0],
       [~1, 2, ~1, ~1],
       [0, ~1, 2, 0],
       [0, ~1, 0, 2]]

  val e8Gram : IntMat.t =
    intMatFromList
      [[2, ~1, 0, 0, 0, 0, 0, 0],
       [~1, 2, ~1, 0, 0, 0, 0, 0],
       [0, ~1, 2, ~1, 0, 0, 0, ~1],
       [0, 0, ~1, 2, ~1, 0, 0, 0],
       [0, 0, 0, ~1, 2, ~1, 0, 0],
       [0, 0, 0, 0, ~1, 2, ~1, 0],
       [0, 0, 0, 0, 0, ~1, 2, 0],
       [0, 0, ~1, 0, 0, 0, 0, 2]]

  (* Helper to build unimodular scramble matrices via shear products *)
  fun makeUnimodular (n : int, ops : (int * int * int) list) : IntMat.t =
    let
      fun step ((i, j, k), acc) =
        let
          val s = IntMat.tabulate (n, n, fn (r, c) =>
            if r = c then z 1
            else if r = i andalso c = j then z k
            else z 0)
        in
          IntMat.mul (acc, s)
        end
    in
      List.foldl step (IntMat.identity n) ops
    end

  (* Ball helpers *)
  fun rbContainsZero (b : RB.t) : bool =
    RB.containsZero b

  fun cbContainsZero (c : CB.t) : bool =
    rbContainsZero (CB.re c) andalso rbContainsZero (CB.im c)

  fun realBallMatFromIntMat (prec : int, m : IntMat.t) : BallLinAlg.real_mat =
    BallLinAlg.realFromRows
      (Vector.map (fn row => Vector.map (fn x => RB.fromRational prec (R.make (x, z 1))) row) (IntMat.toRows m))

  fun realBallMatFromRatMat (prec : int, m : RatMat.t) : BallLinAlg.real_mat =
    BallLinAlg.realFromRows
      (Vector.map (fn row => Vector.map (fn x => RB.fromRational prec x) row) (RatMat.toRows m))

  fun cball (prec : int, re : RB.t, im : RB.t) : CB.t =
    CB.add prec (CB.fromRealBall re, CB.mul prec (CB.i, CB.fromRealBall im))

  fun complexBallMatFromRealMat (m : BallLinAlg.real_mat) : BallLinAlg.complex_mat =
    let
      val r = BallLinAlg.realRows m
      val c = BallLinAlg.realCols m
    in
      BallLinAlg.complexFromRows
        (Vector.tabulate (r, fn i =>
          Vector.tabulate (c, fn j => CB.fromRealBall (BallLinAlg.realSub (m, i, j)))))
    end

  (* ---- 1. Lattice: LLL, lllGram, lllBall ---- *)
  fun testLatticeLll () =
    let
      val delta34 = q (3, 4)
      val delta99 = q (99, 100)
      (* Full-rank skewed basis *)
      val bGood = intMatFromList [[1, 0, 0], [0, 2, 0], [0, 0, 3]]
      val mUnimod = makeUnimodular (3, [(0, 1, 17), (1, 2, ~23), (2, 0, 11), (0, 2, 41)])
      val bSkew = IntMat.mul (bGood, mUnimod)
      val u34 = Lattice.lll {delta = delta34, removeDeps = false} bSkew
      val r34 = IntMat.mul (bSkew, u34)
      val u99 = Lattice.lll {delta = delta99, removeDeps = true} bSkew
      val r99 = IntMat.mul (bSkew, u99)
      val u1 = Lattice.lll {delta = R.one, removeDeps = false} bSkew
      val r1 = IntMat.mul (bSkew, u1)

      (* lllGram on scrambled D4 *)
      val m4 = makeUnimodular (4, [(0, 1, 5), (1, 2, ~7), (2, 3, 4), (3, 0, ~3), (1, 3, 6)])
      val d4Scram = symCongruence (m4, d4Gram)
      val uGram = Lattice.lllGram {delta = delta99} d4Scram
      val d4Red = symCongruence (uGram, d4Scram)

      (* lllBall on scrambled real matrix and near-rational matrix *)
      val bBall = realBallMatFromIntMat (128, bSkew)
      val uBall = Lattice.lllBall 128 {delta = delta99} bBall
      val rBall = IntMat.mul (bSkew, uBall)
      val bTransRat = ratMatFromList
        [[R.one, R.zero, q (314159, 100000)],
         [R.zero, R.one, q (271828, 100000)],
         [R.zero, R.zero, q (1, 10000)]]
      val uBall2 = Lattice.lllBall 128 {delta = delta99} (realBallMatFromRatMat (128, bTransRat))
    in
      (* Full rank lll *)
      Expect.eq IntInf.toString ("lll-unimod-34", z 1, fn () => IntInf.abs (IntMat.det u34));
      Expect.that ("lll-reduced-34", isLllReducedCols (delta34, vecToList (IntMat.toCols r34)));
      Expect.eq IntInf.toString ("lll-unimod-99", z 1, fn () => IntInf.abs (IntMat.det u99));
      Expect.that ("lll-reduced-99", isLllReducedCols (delta99, vecToList (IntMat.toCols r99)));
      Expect.eq IntInf.toString ("lll-unimod-delta1", z 1, fn () => IntInf.abs (IntMat.det u1));
      Expect.that ("lll-reduced-delta1", isLllReducedCols (R.one, vecToList (IntMat.toCols r1)));
      Expect.eq (fn s => s) ("lll-same-hnf-delta1",
        intMatShow (IntMat.hnf bSkew), fn () => intMatShow (IntMat.hnf r1));
      Expect.eq (fn s => s) ("lll-same-hnf",
        intMatShow (IntMat.hnf bSkew), fn () => intMatShow (IntMat.hnf r99));

      (* lllGram *)
      Expect.eq IntInf.toString ("lllGram-unimod", z 1, fn () => IntInf.abs (IntMat.det uGram));
      Expect.that ("lllGram-reduced", isLllReducedGram (delta99, d4Red));
      Expect.that ("lllGram-shrank-diag",
        IntMat.sub (d4Red, 0, 0) < IntMat.sub (d4Scram, 0, 0));

      (* lllBall *)
      Expect.eq IntInf.toString ("lllBall-unimod", z 1, fn () => IntInf.abs (IntMat.det uBall));
      Expect.that ("lllBall-reduced", isLllReducedCols (delta99, vecToList (IntMat.toCols rBall)));
      Expect.eq IntInf.toString ("lllBall-rat-unimod", z 1, fn () => IntInf.abs (IntMat.det uBall2))
    end

  fun testLatticeLllDepKeep () =
    (let
       val delta99 = q (99, 100)
       (* Linearly dependent 3x4 basis (rank 2): c2 = 3*c0 + 2*c1, c3 = c0 - c1 *)
       val bDep = intMatFromList
         [[2, 1, 8, 1],
          [1, 3, 9, ~2],
          [0, 1, 2, ~1]]
       val uDepKeep = Lattice.lll {delta = delta99, removeDeps = false} bDep
       val rDepKeep = IntMat.mul (bDep, uDepKeep)
       val keepCols = vecToList (IntMat.toCols rDepKeep)
       val keepZeroCols = List.filter isZeroIntVec keepCols
       val keepNonzeroCols = List.filter (fn c => not (isZeroIntVec c)) keepCols
     in
       Expect.eq Int.toString ("lll-dep-keep-dim", 4, fn () => IntMat.cols uDepKeep);
       Expect.eq IntInf.toString ("lll-dep-keep-unimod", z 1, fn () => IntInf.abs (IntMat.det uDepKeep));
       Expect.eq Int.toString ("lll-dep-keep-ker-count", 2, fn () => List.length keepZeroCols);
       Expect.eq Int.toString ("lll-dep-keep-basis-count", 2, fn () => List.length keepNonzeroCols);
       Expect.that ("lll-dep-keep-reduced", isLllReducedCols (delta99, keepNonzeroCols));
       Expect.eq (fn s => s) ("lll-dep-keep-same-hnf",
         intMatShow (IntMat.hnf bDep), fn () => intMatShow (IntMat.hnf rDepKeep))
     end)
    handle MathError.Error {kind, oper, msg} =>
      Expect.fail ("lll-dep-keep: " ^ mathErrorKindStr kind ^ " in " ^ oper ^ ": " ^ msg)

  fun testLatticeLllDepRem () =
    (let
       val delta99 = q (99, 100)
       val bDep = intMatFromList
         [[2, 1, 8, 1],
          [1, 3, 9, ~2],
          [0, 1, 2, ~1]]
       val uDepRem = Lattice.lll {delta = delta99, removeDeps = true} bDep
       val rDepRem = IntMat.mul (bDep, uDepRem)
       val remCols = vecToList (IntMat.toCols rDepRem)
     in
       Expect.eq Int.toString ("lll-dep-rem-cols", 2, fn () => IntMat.cols uDepRem);
       Expect.that ("lll-dep-rem-all-nonzero", List.all (fn c => not (isZeroIntVec c)) remCols);
       Expect.that ("lll-dep-rem-reduced", isLllReducedCols (delta99, remCols));
       Expect.eq (fn s => s) ("lll-dep-rem-same-hnf",
         intMatShow (IntMat.hnf (IntMat.fromCols (Vector.fromList (List.take (vecToList (IntMat.toCols bDep), 2))))),
         fn () => intMatShow (IntMat.hnf rDepRem))
     end)
    handle MathError.Error {kind, oper, msg} =>
      Expect.fail ("lll-dep-rem: " ^ mathErrorKindStr kind ^ " in " ^ oper ^ ": " ^ msg)

  fun testLatticeLllDep1 () =
    let
      val delta34 = q (3, 4)
      val bSing = intMatFromList [[1, 2, 3], [4, 5, 6], [7, 8, 9]]
      val uKeep = Lattice.lll {delta = delta34, removeDeps = false} bSing
      val rKeep = IntMat.mul (bSing, uKeep)
      val keepCols = vecToList (IntMat.toCols rKeep)
      val keepZero = List.filter isZeroIntVec keepCols
      val keepNz = List.filter (fn c => not (isZeroIntVec c)) keepCols
      val uRem = Lattice.lll {delta = delta34, removeDeps = true} bSing
      val rRem = IntMat.mul (bSing, uRem)

      (* 3x4 rank 3 (1 dependent column) *)
      val b3x4r3 = intMatFromList [[1, 0, 0, 1], [0, 1, 0, 1], [0, 0, 1, 1]]
      val u3x4Keep = Lattice.lll {delta = delta34, removeDeps = false} b3x4r3
      val r3x4Keep = IntMat.mul (b3x4r3, u3x4Keep)
      val cols3x4Keep = vecToList (IntMat.toCols r3x4Keep)
      val u3x4Rem = Lattice.lll {delta = delta34, removeDeps = true} b3x4r3
      val r3x4Rem = IntMat.mul (b3x4r3, u3x4Rem)

      (* lllGram on rank-2 PSD 3x3 Gram matrix *)
      val gPsd = IntMat.mul (IntMat.transpose bSing, bSing)
      val uPsd = Lattice.lllGram {delta = delta34} gPsd
      val gPsdRed = symCongruence (uPsd, gPsd)
    in
      Expect.eq Int.toString ("lll-dep-sq-keep-cols", 3, fn () => IntMat.cols uKeep);
      Expect.eq IntInf.toString ("lll-dep-sq-keep-unimod", z 1, fn () => IntInf.abs (IntMat.det uKeep));
      Expect.eq Int.toString ("lll-dep-sq-keep-ker", 1, fn () => List.length keepZero);
      Expect.that ("lll-dep-sq-keep-red", isLllReducedCols (delta34, keepNz));
      Expect.eq Int.toString ("lll-dep-sq-rem-cols", 2, fn () => IntMat.cols uRem);
      Expect.that ("lll-dep-sq-rem-red", isLllReducedCols (delta34, vecToList (IntMat.toCols rRem)));

      Expect.eq Int.toString ("lll-3x4-r3-keep-cols", 4, fn () => IntMat.cols u3x4Keep);
      Expect.eq IntInf.toString ("lll-3x4-r3-keep-unimod", z 1, fn () => IntInf.abs (IntMat.det u3x4Keep));
      Expect.eq Int.toString ("lll-3x4-r3-keep-ker", 1,
        fn () => List.length (List.filter isZeroIntVec cols3x4Keep));
      Expect.that ("lll-3x4-r3-keep-red",
        isLllReducedCols (delta34, List.filter (fn c => not (isZeroIntVec c)) cols3x4Keep));
      Expect.eq Int.toString ("lll-3x4-r3-rem-cols", 3, fn () => IntMat.cols u3x4Rem);
      Expect.that ("lll-3x4-r3-rem-red", isLllReducedCols (delta34, vecToList (IntMat.toCols r3x4Rem)));

      Expect.eq IntInf.toString ("lllGram-psd-unimod", z 1, fn () => IntInf.abs (IntMat.det uPsd));
      Expect.that ("lllGram-psd-reduced-diag0", IntMat.sub (gPsdRed, 0, 0) = z 0)
    end

  (* ---- 2. Lattice: linDep and algDep ---- *)
  fun testLatticeLinDepAlgDep () =
    let
      val prec = 256
      (* BBP series for pi/4: 75 terms gives > 300 bits of precision *)
      fun bbpPi4 (n : int) : R.t =
        let
          fun go (k, pow16, acc) =
            if k >= n then R.* (acc, q (1, 4))
            else
              let
                val k8 = 8 * k
                val term = R.- (R.- (q (4, k8 + 1), q (2, k8 + 4)),
                                R.+ (q (1, k8 + 5), q (1, k8 + 6)))
              in
                go (k + 1, R.* (pow16, q (1, 16)), R.+ (acc, R.* (pow16, term)))
              end
        in
          go (0, R.one, R.zero)
        end
      (* Taylor series for atan(1/m) *)
      fun atanInv (m : int, terms : int) : R.t =
        let
          val x = q (1, m)
          val x2 = R.* (x, x)
          fun go (k, xpow, sgn, acc) =
            if k >= terms then acc
            else
              let
                val term = R.* (R.fromInt sgn, R.* (xpow, q (1, 2 * k + 1)))
              in
                go (k + 1, R.* (xpow, x2), ~sgn, R.+ (acc, term))
              end
        in
          go (0, x, 1, R.zero)
        end
      (* Series for log((1+u)/(1-u)) where u = a/b *)
      fun logFrac (a : int, b : int, terms : int) : R.t =
        let
          val u = q (a, b)
          val u2 = R.* (u, u)
          fun go (k, upow, acc) =
            if k >= terms then R.* (R.fromInt 2, acc)
            else
              go (k + 1, R.* (upow, u2), R.+ (acc, R.* (upow, q (1, 2 * k + 1))))
        in
          go (0, u, R.zero)
        end
      (* Rational Newton sqrt *)
      fun ratSqrt (n : int, x0 : R.t, iters : int) : R.t =
        let
          val nr = R.fromInt n
          fun go (i, x) =
            if i <= 0 then x
            else go (i - 1, R.* (q (1, 2), R.+ (x, R./ (nr, x))))
        in
          go (iters, x0)
        end

      val pi4 = RB.fromRational prec (bbpPi4 75)
      val atan15 = RB.fromRational prec (atanInv (5, 70))
      val atan1239 = RB.fromRational prec (atanInv (239, 25))
      val machinVec = Vector.fromList [CB.fromRealBall atan15, CB.fromRealBall atan1239, CB.fromRealBall pi4]
      val relMachin = Lattice.linDep prec {bitDrop = NONE} machinVec
      val relMachinBD = Lattice.linDep prec {bitDrop = SOME 16} machinVec
      val expectedPos = infVecFromList [4, ~1, ~1]
      val expectedNeg = infVecFromList [~4, 1, 1]

      (* log(2) = log(3/2) + log(4/3) *)
      val ln2 = RB.fromRational prec (logFrac (1, 3, 95))
      val ln32 = RB.fromRational prec (logFrac (1, 5, 70))
      val ln43 = RB.fromRational prec (logFrac (1, 7, 60))
      val lnVec = Vector.fromList [CB.fromRealBall ln2, CB.fromRealBall ln32, CB.fromRealBall ln43]
      val relLn = Lattice.linDep prec {bitDrop = NONE} lnVec

      (* algDep: sqrt(2) -> x^2 - 2 *)
      val sqrt2Rat = ratSqrt (2, q (3, 2), 9)
      val sqrt2 = RB.fromRational prec sqrt2Rat
      val pSqrt2 = Lattice.algDep prec {degree = 4, bitDrop = NONE} (CB.fromRealBall sqrt2)
      val expSqrt2A = IntPoly.fromCoeffs (infVecFromList [~2, 0, 1])
      val expSqrt2B = IntPoly.fromCoeffs (infVecFromList [2, 0, ~1])

      (* algDep: sqrt(2) + sqrt(3) -> x^4 - 10x^2 + 1 *)
      val sqrt3Rat = ratSqrt (3, q (7, 4), 9)
      val alpha = RB.fromRational prec (R.+ (sqrt2Rat, sqrt3Rat))
      val pAlpha = Lattice.algDep prec {degree = 6, bitDrop = NONE} (CB.fromRealBall alpha)
      val expAlphaA = IntPoly.fromCoeffs (infVecFromList [1, 0, ~10, 0, 1])
      val expAlphaB = IntPoly.fromCoeffs (infVecFromList [~1, 0, 10, 0, ~1])

      (* algDep complex: 1 + i -> x^2 - 2x + 2 *)
      val onePlusI = cball (200, RB.one, RB.one)
      val pComplex = Lattice.algDep 200 {degree = 4, bitDrop = NONE} onePlusI
      val expCplxA = IntPoly.fromCoeffs (infVecFromList [2, ~2, 1])
      val expCplxB = IntPoly.fromCoeffs (infVecFromList [~2, 2, ~1])
      fun isIntSquare (n : IntInf.int) : bool =
        if n < z 0 then false
        else if n = z 0 then true
        else
          let
            fun go (lo, hi) =
              if lo > hi then false
              else
                let
                  val mid = IntInf.quot (IntInf.+ (lo, hi), z 2)
                  val sq = IntInf.* (mid, mid)
                in
                  case IntInf.compare (sq, n) of
                    EQUAL => true
                  | LESS => go (IntInf.+ (mid, z 1), hi)
                  | GREATER => go (lo, IntInf.- (mid, z 1))
                end
          in
            go (z 1, n)
          end

      fun evalIntPoly (p : IntPoly.t, x : IntInf.int) : IntInf.int =
        let
          val cs = IntPoly.toCoeffs p
          fun go (i, acc) =
            if i < 0 then acc
            else go (i - 1, IntInf.+ (IntInf.* (acc, x), Vector.sub (cs, i)))
        in
          go (Vector.length cs - 1, z 0)
        end

      fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
        if b = z 0 then IntInf.abs a else gcdInf (b, IntInf.mod (a, b))

      fun isPrimitivePoly (p : IntPoly.t) : bool =
        let
          val cs = IntPoly.toCoeffs p
          val g = Vector.foldl (fn (c, acc) => gcdInf (acc, c)) (z 0) cs
        in
          g = z 1
        end

      fun isIrredDeg2 (p : IntPoly.t) : bool =
        IntPoly.degree p = 2 andalso isPrimitivePoly p andalso
        let
          val cs = IntPoly.toCoeffs p
          val c = Vector.sub (cs, 0)
          val b = Vector.sub (cs, 1)
          val a = Vector.sub (cs, 2)
          val disc = IntInf.- (IntInf.* (b, b), IntInf.* (z 4, IntInf.* (a, c)))
        in
          not (isIntSquare disc)
        end

      fun toRatPoly (p : IntPoly.t) : RatPoly.t =
        RatPoly.fromCoeffs (Vector.map (fn c => R.make (c, z 1)) (IntPoly.toCoeffs p))

      fun isIrredDeg4ConstUnit (p : IntPoly.t) : bool =
        IntPoly.degree p = 4 andalso isPrimitivePoly p andalso
        let
          val cs = IntPoly.toCoeffs p
          val d0 = Vector.sub (cs, 0)
          val d4 = Vector.sub (cs, 4)
          val rp = toRatPoly p
        in
          IntInf.abs d0 = z 1 andalso IntInf.abs d4 = z 1 andalso
          evalIntPoly (p, z 1) <> z 0 andalso evalIntPoly (p, z ~1) <> z 0 andalso
          (* No quadratic factor (x^2 + u x + e) with e in {1, -1} *)
          List.all (fn e =>
            List.all (fn u =>
              let
                val qFactor = toRatPoly (IntPoly.fromCoeffs (infVecFromList [e, u, 1]))
                val (_, remP) = RatPoly.divRem (rp, qFactor)
              in
                not (RatPoly.isZero remP)
              end) (List.tabulate (41, fn k => k - 20)))
            [1, ~1]
        end
    in
      Expect.that ("linDep-machin", relMachin = expectedPos orelse relMachin = expectedNeg);
      Expect.that ("linDep-machin-bitDrop", relMachinBD = expectedPos orelse relMachinBD = expectedNeg);
      Expect.that ("linDep-log2-32-43",
        relLn = infVecFromList [1, ~1, ~1] orelse relLn = infVecFromList [~1, 1, 1]);

      Expect.that ("algDep-sqrt2", pSqrt2 = expSqrt2A orelse pSqrt2 = expSqrt2B);
      Expect.that ("algDep-sqrt2-irred", isIrredDeg2 pSqrt2);
      Expect.that ("algDep-sqrt2+sqrt3", pAlpha = expAlphaA orelse pAlpha = expAlphaB);
      Expect.that ("algDep-sqrt2+sqrt3-irred", isIrredDeg4ConstUnit pAlpha);
      Expect.that ("algDep-1+i", pComplex = expCplxA orelse pComplex = expCplxB);
      Expect.that ("algDep-1+i-irred", isIrredDeg2 pComplex)
    end

  (* ---- 3. Lattice: qfMinim, qfCvp, qfRep, forQfVec ---- *)
  fun testLatticeEnumeration () =
    let
      val a3Min = Lattice.qfMinim {gram = a3Gram, boundOpt = NONE, maxVecsOpt = NONE}
      val d4Min = Lattice.qfMinim {gram = d4Gram, boundOpt = NONE, maxVecsOpt = NONE}
      val d4Lim = Lattice.qfMinim {gram = d4Gram, boundOpt = SOME (z 4), maxVecsOpt = SOME 5}
      val e8Min = Lattice.qfMinim {gram = e8Gram, boundOpt = NONE, maxVecsOpt = NONE}

      (* Check distinct half-space representatives *)
      fun noOppositePairs (vs : IntInf.int vector list) : bool =
        let
          fun negV v = Vector.map IntInf.~ v
          fun go [] = true
            | go (v :: rest) =
                not (isZeroIntVec v) andalso
                List.all (fn w => w <> v andalso w <> negV v) rest andalso
                go rest
        in
          go vs
        end

      (* CVP on Z^2 deep hole [1/2, 1/2] *)
      val z2 = IntMat.identity 2
      val targetHole = Vector.fromList [RB.fromRational 128 (q (1, 2)), RB.fromRational 128 (q (1, 2))]
      val cvpHole = Lattice.qfCvp 128 {gram = z2, target = targetHole, boundOpt = NONE, maxVecsOpt = NONE}

      (* CVP on D4 with non-lattice target [1/3, 1/4, 1/5, 1/7] *)
      val targetD4 = Vector.fromList
        [RB.fromRational 128 (q (1, 3)),
         RB.fromRational 128 (q (1, 4)),
         RB.fromRational 128 (q (1, 5)),
         RB.fromRational 128 (q (1, 7))]
      val cvpD4 = Lattice.qfCvp 128 {gram = d4Gram, target = targetD4, boundOpt = NONE, maxVecsOpt = NONE}

      fun distD4Rat (x : IntInf.int vector) : R.t =
        let
          val tRat = [q (1, 3), q (1, 4), q (1, 5), q (1, 7)]
          val diff = Vector.fromList (ListPair.map (fn (xi, ti) => R.- (R.make (xi, z 1), ti)) (vecToList x, tRat))
        in
          QuadForm.eval (RatMat.fromIntMat d4Gram, diff)
        end

      (* qfRep on E8, D4, and Z^2 with oddOnly = true/false *)
      val repE8 = Lattice.qfRep {gram = e8Gram, bound = 2, oddOnly = false}
      val repD4 = Lattice.qfRep {gram = d4Gram, bound = 3, oddOnly = false}
      val repZ2All = Lattice.qfRep {gram = z2, bound = 5, oddOnly = false}
      val repZ2Odd = Lattice.qfRep {gram = z2, bound = 5, oddOnly = true}

      (* qfCvp with boundOpt and maxVecsOpt *)
      val cvpHoleLim = Lattice.qfCvp 128
        {gram = z2, target = targetHole, boundOpt = SOME (RB.fromInt 1), maxVecsOpt = SOME 2}

      (* forQfVec on D4 up to norm 4 *)
      val streamD4 = Lattice.forQfVec (d4Gram, z 4)
      val streamVecs = MathIter.take (100, streamD4)
      val d4Bound4 = Lattice.qfMinim {gram = d4Gram, boundOpt = SOME (z 4), maxVecsOpt = NONE}
    in
      (* qfMinim *)
      Expect.eq IntInf.toString ("qfMinim-A3-count", z 12, fn () => #count a3Min);
      Expect.eq R.toString ("qfMinim-A3-maxNorm", R.fromInt 2, fn () => #maxNorm a3Min);
      Expect.eq IntInf.toString ("qfMinim-D4-count", z 24, fn () => #count d4Min);
      Expect.eq R.toString ("qfMinim-D4-maxNorm", R.fromInt 2, fn () => #maxNorm d4Min);
      Expect.eq Int.toString ("qfMinim-D4-vecs-len", 12, fn () => List.length (#vectors d4Min));
      Expect.that ("qfMinim-D4-norms-2",
        List.all (fn v => evalQuadInt (d4Gram, v) = z 2) (#vectors d4Min));
      Expect.that ("qfMinim-D4-halfspace", noOppositePairs (#vectors d4Min));

      Expect.eq IntInf.toString ("qfMinim-D4-bound4-count", z 48, fn () => #count d4Lim);
      Expect.eq Int.toString ("qfMinim-D4-maxVecs-5", 5, fn () => List.length (#vectors d4Lim));
      Expect.that ("qfMinim-D4-bound4-norms",
        List.all (fn v => let val nv = evalQuadInt (d4Gram, v) in nv > z 0 andalso nv <= z 4 end)
          (#vectors d4Lim));

      Expect.eq IntInf.toString ("qfMinim-E8-count", z 240, fn () => #count e8Min);
      Expect.eq R.toString ("qfMinim-E8-maxNorm", R.fromInt 2, fn () => #maxNorm e8Min);
      Expect.eq Int.toString ("qfMinim-E8-vecs-len", 120, fn () => List.length (#vectors e8Min));
      Expect.that ("qfMinim-E8-norms-2",
        List.all (fn v => evalQuadInt (e8Gram, v) = z 2) (#vectors e8Min));

      (* qfCvp *)
      Expect.eq IntInf.toString ("qfCvp-Z2-hole-count", z 4, fn () => #count cvpHole);
      Expect.eq IntInf.toString ("qfCvp-Z2-hole-lim-count", z 4, fn () => #count cvpHoleLim);
      Expect.eq Int.toString ("qfCvp-Z2-hole-lim-vecs", 2, fn () => List.length (#vectors cvpHoleLim));
      Expect.that ("qfCvp-Z2-hole-maxDist",
        RB.overlaps (#maxDist cvpHole, RB.fromRational 128 (q (1, 2))));
      Expect.that ("qfCvp-D4-nonempty", #count cvpD4 >= z 1 andalso not (List.null (#vectors cvpD4)));
      Expect.that ("qfCvp-D4-closest-ineq",
        let
          val x0 = hd (#vectors cvpD4)
          val d0 = distD4Rat x0
          val basisShifts =
            [infVecFromList [1, 0, 0, 0], infVecFromList [~1, 0, 0, 0],
             infVecFromList [0, 1, 0, 0], infVecFromList [0, ~1, 0, 0],
             infVecFromList [0, 0, 1, 0], infVecFromList [0, 0, ~1, 0],
             infVecFromList [0, 0, 0, 1], infVecFromList [0, 0, 0, ~1]]
          fun addVec (a, b) = Vector.tabulate (4, fn i => IntInf.+ (Vector.sub (a, i), Vector.sub (b, i)))
        in
          List.all (fn v => R.<= (distD4Rat v, d0)) (#vectors cvpD4) andalso
          List.all (fn s => R.<= (d0, distD4Rat (addVec (x0, s)))) basisShifts andalso
          RB.overlaps (#maxDist cvpD4, RB.fromRational 128 d0)
        end);

      (* qfRep *)
      Expect.equal (fn (a, b) => a = b, infVecShow) ("qfRep-E8",
        infVecFromList [120, 1080], fn () => repE8);
      Expect.equal (fn (a, b) => a = b, infVecShow) ("qfRep-D4",
        infVecFromList [12, 12, 48], fn () => repD4);
      (* Z^2: half-reps of n = 1,2,3,4,5 are 2,2,0,2,4; oddOnly keeps n = 1,3,5 -> 2,0,4 or [2,0,2,0,4] *)
      Expect.equal (fn (a, b) => a = b, infVecShow) ("qfRep-Z2-all",
        infVecFromList [2, 2, 0, 2, 4], fn () => repZ2All);
      Expect.that ("qfRep-Z2-oddOnly-valid",
        Vector.length repZ2Odd >= 3 andalso
        Vector.sub (repZ2Odd, 0) = z 2);

      (* forQfVec *)
      Expect.eq Int.toString ("forQfVec-D4-len", 24, fn () => List.length streamVecs);
      Expect.that ("forQfVec-D4-norms",
        List.all (fn v => let val nv = evalQuadInt (d4Gram, v) in nv > z 0 andalso nv <= z 4 end) streamVecs);
      Expect.that ("forQfVec-D4-matches-qfMinim",
        noOppositePairs streamVecs andalso
        IntInf.fromInt (List.length streamVecs) * z 2 = #count d4Bound4)
    end

  (* ---- 4. Lattice: qfAuto, qfAutoExport, qfIsomInit, qfIsom, qfOrbits, qfPerfection ---- *)
  fun testLatticeSymmetries () =
    let
      val a3Auto = Lattice.qfAuto (a3Gram, [])
      val a3Extra = intMatFromList [[1, 0, 0], [0, 0, 0], [0, 0, 0]]
      val a3AutoSub = Lattice.qfAuto (a3Gram, [a3Extra])
      val d4Auto = Lattice.qfAuto (d4Gram, [])
      val e8Auto = Lattice.qfAuto (e8Gram, [])

      val gapStr = Lattice.qfAutoExport (d4Auto, "gap")
      val magmaStr = Lattice.qfAutoExport (d4Auto, "magma")

      (* Scrambling for qfIsom *)
      val m4 = makeUnimodular (4, [(0, 1, 3), (1, 2, ~4), (2, 3, 2), (3, 0, ~5)])
      val d4Scram = symCongruence (m4, d4Gram)
      val d4Init = Lattice.qfIsomInit (d4Gram, NONE)
      val d4InitBounded = Lattice.qfIsomInit (d4Gram, SOME (z 2))
      val d4Iso = Lattice.qfIsom (d4Init, d4Scram)
      val d4IsoBounded = Lattice.qfIsom (d4InitBounded, d4Scram)
      val d4NonIso = Lattice.qfIsom (d4Init, IntMat.identity 4)

      val m8 = makeUnimodular (8, [(0, 3, 2), (3, 7, ~3), (7, 1, 2), (2, 5, ~1), (4, 0, 3)])
      val e8Scram = symCongruence (m8, e8Gram)
      val e8Init = Lattice.qfIsomInit (e8Gram, NONE)
      val e8Iso = Lattice.qfIsom (e8Init, e8Scram)
      val e8NonIso = Lattice.qfIsom (e8Init, IntMat.identity 8)

      (* qfOrbits on D4 roots (24 minimal vectors + 1 norm-4 vector) *)
      val d4MinVecs = #vectors (Lattice.qfMinim {gram = d4Gram, boundOpt = NONE, maxVecsOpt = NONE})
      val allD4Roots = d4MinVecs @ List.map (Vector.map IntInf.~) d4MinVecs
      val orbits24 = Lattice.qfOrbits (d4Auto, allD4Roots)
      val mixedVecs = allD4Roots @ [infVecFromList [1, 0, 1, 1], infVecFromList [~1, 0, ~1, ~1]]
      val orbitsMixed = Lattice.qfOrbits (d4Auto, mixedVecs)

      fun checkGens (gram, gens) =
        List.all (fn g =>
          IntInf.abs (IntMat.det g) = z 1 andalso
          symCongruence (g, gram) = gram) gens
    in
      (* qfAuto *)
      Expect.eq IntInf.toString ("qfAuto-A3-order", z 48, fn () => #order a3Auto);
      Expect.that ("qfAuto-A3-gens", checkGens (a3Gram, #generators a3Auto));
      Expect.that ("qfAuto-A3-extraGrams-subgroup",
        #order a3AutoSub > z 0 andalso #order a3AutoSub <= #order a3Auto andalso
        IntInf.rem (#order a3Auto, #order a3AutoSub) = z 0 andalso
        checkGens (a3Gram, #generators a3AutoSub) andalso
        checkGens (a3Extra, #generators a3AutoSub));
      Expect.eq IntInf.toString ("qfAuto-D4-order", z 1152, fn () => #order d4Auto);
      Expect.that ("qfAuto-D4-gens", checkGens (d4Gram, #generators d4Auto));
      Expect.eq IntInf.toString ("qfAuto-E8-order", Option.valOf (IntInf.fromString "696729600"),
        fn () => #order e8Auto);
      Expect.that ("qfAuto-E8-gens", checkGens (e8Gram, #generators e8Auto));

      (* qfAutoExport *)
      Expect.that ("qfAutoExport-gap", String.size gapStr > 0 andalso String.isSubstring "Group" gapStr);
      Expect.that ("qfAutoExport-magma", String.size magmaStr > 0 andalso String.isSubstring "MatrixGroup" magmaStr);

      (* qfIsom *)
      (case d4Iso of
         NONE => Expect.fail "qfIsom-D4-scram"
       | SOME u =>
           (Expect.eq IntInf.toString ("qfIsom-D4-unimod", z 1, fn () => IntInf.abs (IntMat.det u));
            Expect.eq (fn s => s) ("qfIsom-D4-congruence",
              intMatShow d4Scram, fn () => intMatShow (symCongruence (u, d4Gram)))));
      (case d4IsoBounded of
         NONE => Expect.fail "qfIsom-D4-bounded"
       | SOME u =>
           (Expect.eq IntInf.toString ("qfIsom-D4-bounded-unimod", z 1, fn () => IntInf.abs (IntMat.det u));
            Expect.eq (fn s => s) ("qfIsom-D4-bounded-congruence",
              intMatShow d4Scram, fn () => intMatShow (symCongruence (u, d4Gram)))));
      Expect.that ("qfIsom-D4-I4-NONE", d4NonIso = NONE);

      (case e8Iso of
         NONE => Expect.fail "qfIsom-E8-scram"
       | SOME u =>
           (Expect.eq IntInf.toString ("qfIsom-E8-unimod", z 1, fn () => IntInf.abs (IntMat.det u));
            Expect.eq (fn s => s) ("qfIsom-E8-congruence",
              intMatShow e8Scram, fn () => intMatShow (symCongruence (u, e8Gram)))));
      Expect.that ("qfIsom-E8-I8-NONE", e8NonIso = NONE);

      (* qfOrbits *)
      Expect.eq Int.toString ("qfOrbits-D4-roots-transitive", 1, fn () => List.length orbits24);
      Expect.eq Int.toString ("qfOrbits-D4-roots-size", 24, fn () => List.length (hd orbits24));
      Expect.that ("qfOrbits-D4-mixed-splits",
        List.length orbitsMixed >= 2 andalso
        List.foldl (fn (orb, acc) => acc + List.length orb) 0 orbitsMixed = List.length mixedVecs andalso
        List.all (fn orb =>
          let val n0 = evalQuadInt (d4Gram, hd orb)
          in List.all (fn v => evalQuadInt (d4Gram, v) = n0) orb
          end) orbitsMixed);

      (* qfPerfection *)
      Expect.eq Int.toString ("qfPerfection-A3", 6, fn () => Lattice.qfPerfection a3Gram);
      Expect.eq Int.toString ("qfPerfection-D4", 10, fn () => Lattice.qfPerfection d4Gram);
      Expect.eq Int.toString ("qfPerfection-E8", 36, fn () => Lattice.qfPerfection e8Gram);
      Expect.eq Int.toString ("qfPerfection-diag12", 1,
        fn () => Lattice.qfPerfection (intMatFromList [[1, 0], [0, 2]]))
    end

  (* ---- 5. QuadForm: bil, eval, evalMat, gaussRed, sign ---- *)
  fun testQuadFormExact () =
    let
      val g = ratMatFromList
        [[R.fromInt 2, q (1, 2), R.fromInt ~1],
         [q (1, 2), R.fromInt 3, q (1, 3)],
         [R.fromInt ~1, q (1, 3), R.fromInt 5]]
      val x = ratVecFromList [R.fromInt 2, q (1, 3), R.fromInt ~1]
      val y = ratVecFromList [q (1, 2), R.fromInt ~2, q (3, 4)]
      val xMat = ratMatFromList
        [[R.one, q (1, 2)],
         [R.fromInt 2, R.fromInt ~1],
         [q (1, 3), R.fromInt 3]]

      (* gaussRed: regular, zero-diagonal shear, singular *)
      val gShear = ratMatFromList
        [[R.zero, R.fromInt 1, R.fromInt 2],
         [R.fromInt 1, R.zero, R.fromInt ~1],
         [R.fromInt 2, R.fromInt ~1, R.zero]]
      val gSing = RatMat.fromIntMat (intMatFromList [[1, 2, 3], [2, 4, 6], [3, 6, 9]])

      fun checkGauss (tag : string, m : RatMat.t) =
        let
          val {transform = t, diag = d} = QuadForm.gaussRed m
          val prod = RatMat.mul (RatMat.transpose t, RatMat.mul (m, t))
          val n = RatMat.rows m
          val expDiag = RatMat.fromRows (Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => if i = j then Vector.sub (d, i) else R.zero)))
        in
          Expect.that (tag ^ "-transform-inv", not (R.isZero (RatMat.det t)));
          Expect.eq (fn s => s) (tag ^ "-T^T*G*T=diag", ratMatShow expDiag, fn () => ratMatShow prod)
        end

      val negD4 = RatMat.fromIntMat (IntMat.neg d4Gram)
      val indef2 = ratMatFromList [[R.zero, R.one], [R.one, R.zero]]
      val indef4 = RatMat.fromIntMat (IntMat.diagonal (infVecFromList [2, ~3, 5, ~1]))
      val degZero = RatMat.fromIntMat (IntMat.zero (3, 3))
    in
      Expect.eq R.toString ("bil-sym", QuadForm.bil (g, x, y), fn () => QuadForm.bil (g, y, x));
      Expect.eq R.toString ("bil-diag-equals-eval",
        QuadForm.eval (g, x), fn () => QuadForm.bil (g, x, x));
      Expect.eq (fn s => s) ("evalMat-matches-mul",
        ratMatShow (RatMat.mul (RatMat.transpose xMat, RatMat.mul (g, xMat))),
        fn () => ratMatShow (QuadForm.evalMat (g, xMat)));

      checkGauss ("gaussRed-sym", g);
      checkGauss ("gaussRed-zero-diag-shear", gShear);
      checkGauss ("gaussRed-singular", gSing);

      Expect.that ("sign-D4", QuadForm.sign (RatMat.fromIntMat d4Gram) = (4, 0));
      Expect.that ("sign-negD4", QuadForm.sign negD4 = (0, 4));
      Expect.that ("sign-hyperbolic", QuadForm.sign indef2 = (1, 1));
      Expect.that ("sign-indef4", QuadForm.sign indef4 = (2, 2));
      Expect.that ("sign-rank1", QuadForm.sign gSing = (1, 0));
      Expect.that ("sign-zero", QuadForm.sign degZero = (0, 0))
    end

  (* ---- 6. BallLinAlg: cholesky, jacobi, matQr, matHouseholder, matEigen, normL2, normLp ---- *)
  fun testQuadFormNumerical () =
    let
      val prec = 128
      val pd = realBallMatFromIntMat (prec, intMatFromList [[4, 2, 1], [2, 5, 2], [1, 2, 6]])
      val indef = realBallMatFromIntMat (prec, intMatFromList [[1, 2], [2, 1]])
      val negDef = realBallMatFromIntMat (prec, intMatFromList [[~2, 0], [0, ~3]])

      val trid = realBallMatFromIntMat (prec, intMatFromList [[2, 1, 0], [1, 2, 1], [0, 1, 2]])
      val {values = jVals, vectors = jVecs} = BallLinAlg.jacobi prec trid
      val jVtV = BallLinAlg.realMul prec (BallLinAlg.realTranspose jVecs, jVecs)
      val jVtGV = BallLinAlg.realMul prec (BallLinAlg.realTranspose jVecs, BallLinAlg.realMul prec (trid, jVecs))

      (* Complex QR & Householder *)
      val cMat = BallLinAlg.complexFromRows (Vector.fromList
        [Vector.fromList [cball (prec, RB.fromInt 1, RB.fromInt 1), cball (prec, RB.fromInt 2, RB.fromInt ~1)],
         Vector.fromList [cball (prec, RB.fromInt 0, RB.fromInt 2), cball (prec, RB.fromInt 1, RB.fromInt 3)],
         Vector.fromList [cball (prec, RB.fromInt ~1, RB.fromInt 0), cball (prec, RB.fromInt 0, RB.fromInt 1)]])
      val {q = qMat, r = rMat} = BallLinAlg.matQr prec cMat
      val qhQ = BallLinAlg.complexMul prec (BallLinAlg.complexConjTranspose qMat, qMat)
      val qrProd = BallLinAlg.complexMul prec (qMat, rMat)
      val hhTest = BallLinAlg.matHouseholder prec (qMat, cMat)

      (* matEigen on 3x3 matrix with known eigenvalues 1, 2+i, 3-2i *)
      val eigMat = BallLinAlg.complexFromRows (Vector.fromList
        [Vector.fromList [CB.fromInt 1, cball (prec, RB.fromInt 1, RB.fromInt 0), CB.fromInt 0],
         Vector.fromList [CB.fromInt 0, cball (prec, RB.fromInt 2, RB.fromInt 1), CB.fromInt 1],
         Vector.fromList [CB.fromInt 0, CB.fromInt 0, cball (prec, RB.fromInt 3, RB.fromInt ~2)]])
      val {values = eVals, vectors = eVecs} = BallLinAlg.matEigen prec eigMat

      (* normL2 and normLp *)
      val vNorm = Vector.fromList [cball (prec, RB.fromInt 3, RB.fromInt 4), cball (prec, RB.fromInt 12, RB.zero)]
      val nL2 = BallLinAlg.normL2 prec vNorm
      val nL1 = BallLinAlg.normLp prec (vNorm, SOME RB.one)
      val nLp2 = BallLinAlg.normLp prec (vNorm, SOME (RB.fromInt 2))
      val nLinf = BallLinAlg.normLp prec (vNorm, NONE)

      (* Huge/tiny scale overflow/underflow safety *)
      val pow2_1000 = IntInf.pow (z 2, 1000)
      val bigScale = RB.fromRational prec (R.make (pow2_1000, z 1))
      val smallScale = RB.fromRational prec (R.make (z 1, pow2_1000))
      val vBig = Vector.map (fn c => CB.mul prec (c, CB.fromRealBall bigScale)) vNorm
      val vSmall = Vector.map (fn c => CB.mul prec (c, CB.fromRealBall smallScale)) vNorm
      val nBig1 = BallLinAlg.normLp prec (vBig, SOME RB.one)
      val nSmall1 = BallLinAlg.normLp prec (vSmall, SOME RB.one)
      val nBig2 = BallLinAlg.normLp prec (vBig, SOME (RB.fromInt 2))
      val nSmall2 = BallLinAlg.normLp prec (vSmall, SOME (RB.fromInt 2))
      val nBigInf = BallLinAlg.normLp prec (vBig, NONE)
      val nSmallInf = BallLinAlg.normLp prec (vSmall, NONE)

      fun ballMatEnclosesEq (a : BallLinAlg.real_mat, b : BallLinAlg.real_mat) : bool =
        let
          val ra = BallLinAlg.realRows a
          val ca = BallLinAlg.realCols a
          val rb = BallLinAlg.realRows b
          val cb = BallLinAlg.realCols b
        in
          ra = rb andalso ca = cb andalso
          List.all (fn i =>
            List.all (fn j => RB.overlaps (BallLinAlg.realSub (a, i, j), BallLinAlg.realSub (b, i, j)))
              (List.tabulate (ca, fn k => k)))
            (List.tabulate (ra, fn k => k))
        end

      fun cBallMatEnclosesEq (a : BallLinAlg.complex_mat, b : BallLinAlg.complex_mat) : bool =
        let
          val ra = BallLinAlg.complexRows a
          val ca = BallLinAlg.complexCols a
          val rb = BallLinAlg.complexRows b
          val cb = BallLinAlg.complexCols b
        in
          ra = rb andalso ca = cb andalso
          List.all (fn i =>
            List.all (fn j =>
              let val caV = BallLinAlg.complexSub (a, i, j) val cbV = BallLinAlg.complexSub (b, i, j)
              in RB.overlaps (CB.re caV, CB.re cbV) andalso RB.overlaps (CB.im caV, CB.im cbV)
              end) (List.tabulate (ca, fn k => k)))
            (List.tabulate (ra, fn k => k))
        end
    in
      (* cholesky *)
      (case BallLinAlg.cholesky prec pd of
         NONE => Expect.fail "cholesky-pd"
       | SOME r =>
           let val rtr = BallLinAlg.realMul prec (BallLinAlg.realTranspose r, r)
           in
             Expect.that ("cholesky-upper-tri",
               rbContainsZero (BallLinAlg.realSub (r, 1, 0)) andalso
               rbContainsZero (BallLinAlg.realSub (r, 2, 0)) andalso
               rbContainsZero (BallLinAlg.realSub (r, 2, 1)));
             Expect.that ("cholesky-R^T*R=G", ballMatEnclosesEq (rtr, pd))
           end);
      Expect.that ("cholesky-indef-NONE", not (Option.isSome (BallLinAlg.cholesky prec indef)));
      Expect.that ("cholesky-negdef-NONE", not (Option.isSome (BallLinAlg.cholesky prec negDef)));

      (* jacobi *)
      Expect.that ("jacobi-V^T*V=I", ballMatEnclosesEq (jVtV, realBallMatFromIntMat (prec, IntMat.identity 3)));
      Expect.that ("jacobi-V^T*G*V=diag",
        let
          val diagM = BallLinAlg.realFromRows (Vector.tabulate (3, fn i =>
            Vector.tabulate (3, fn j => if i = j then Vector.sub (jVals, i) else RB.zero)))
        in
          ballMatEnclosesEq (jVtGV, diagM)
        end);
      Expect.that ("jacobi-evals-2-sqrt2-2-2+sqrt2",
        let
          val s2 = RB.sqrt prec (RB.fromInt 2)
          val e1 = RB.sub prec (RB.fromInt 2, s2)
          val e2 = RB.fromInt 2
          val e3 = RB.add prec (RB.fromInt 2, s2)
          val ls = vecToList jVals
        in
          List.exists (fn v => RB.overlaps (v, e1)) ls andalso
          List.exists (fn v => RB.overlaps (v, e2)) ls andalso
          List.exists (fn v => RB.overlaps (v, e3)) ls
        end);

      (* matQr & matHouseholder *)
      Expect.that ("matQr-Q^H*Q=I",
        cBallMatEnclosesEq (qhQ,
          complexBallMatFromRealMat (realBallMatFromIntMat (prec, IntMat.identity (BallLinAlg.complexCols qMat)))));
      Expect.that ("matQr-Q*R=A", cBallMatEnclosesEq (qrProd, cMat));
      Expect.that ("matQr-R-upper-tri",
        let
          val rr = BallLinAlg.complexRows rMat
          val rc = BallLinAlg.complexCols rMat
        in
          List.all (fn i =>
            List.all (fn j =>
              if i > j then cbContainsZero (BallLinAlg.complexSub (rMat, i, j)) else true)
              (List.tabulate (rc, fn k => k)))
            (List.tabulate (rr, fn k => k))
        end);
      Expect.eq Int.toString ("matHouseholder-rows", 3, fn () => BallLinAlg.complexRows hhTest);
      Expect.that ("matHouseholder-apply-Q^H",
        cBallMatEnclosesEq (hhTest, rMat) orelse
        cBallMatEnclosesEq (BallLinAlg.complexMul prec (qMat, hhTest), cMat));

      (* matEigen *)
      Expect.eq Int.toString ("matEigen-count", 3, fn () => List.length eVals);
      Expect.that ("matEigen-known-evals",
        let
          val targets = [CB.fromInt 1, cball (prec, RB.fromInt 2, RB.one), cball (prec, RB.fromInt 3, RB.fromInt ~2)]
        in
          List.all (fn t =>
            List.exists (fn v =>
              RB.overlaps (CB.re v, CB.re t) andalso RB.overlaps (CB.im v, CB.im t)) eVals)
            targets
        end);
      Expect.that ("matEigen-Av=lv",
        let
          val av = BallLinAlg.complexMul prec (eigMat, eVecs)
        in
          List.all (fn j =>
            let
              val lam = List.nth (eVals, j)
            in
              List.all (fn i =>
                let
                  val lhs = BallLinAlg.complexSub (av, i, j)
                  val rhs = CB.mul prec (lam, BallLinAlg.complexSub (eVecs, i, j))
                in
                  RB.overlaps (CB.re lhs, CB.re rhs) andalso RB.overlaps (CB.im lhs, CB.im rhs)
                end) [0, 1, 2]
            end) [0, 1, 2]
        end);

      (* normL2 & normLp *)
      Expect.that ("normL2-169", RB.containsInt (nL2, 169));
      Expect.that ("normLp-1-17", RB.containsInt (nL1, 17));
      Expect.that ("normLp-2-13", RB.containsInt (nLp2, 13));
      Expect.that ("normLp-inf-12", RB.containsInt (nLinf, 12));
      Expect.that ("normLp-big-1-safe",
        RB.overlaps (nBig1, RB.mul prec (RB.fromInt 17, bigScale)));
      Expect.that ("normLp-small-1-safe",
        RB.overlaps (nSmall1, RB.mul prec (RB.fromInt 17, smallScale)));
      Expect.that ("normLp-big-2-safe",
        RB.overlaps (nBig2, RB.mul prec (RB.fromInt 13, bigScale)));
      Expect.that ("normLp-small-2-safe",
        RB.overlaps (nSmall2, RB.mul prec (RB.fromInt 13, smallScale)));
      Expect.that ("normLp-big-inf-safe",
        RB.overlaps (nBigInf, RB.mul prec (RB.fromInt 12, bigScale)));
      Expect.that ("normLp-small-inf-safe",
        RB.overlaps (nSmallInf, RB.mul prec (RB.fromInt 12, smallScale)))
    end

  (* ---- 7. QuadForm: minimize, solve, param ---- *)
  fun testQuadFormArithmetic () =
    let
      (* minimize *)
      val gMin1 = intMatFromList [[1, 0, 0], [0, 2, 0], [0, 0, 2]]
      val {form = m1, transform = t1, scale = s1} = QuadForm.minimize gMin1
      val gMin2 = intMatFromList [[4, 0, 0], [0, 9, 0], [0, 0, 36]]
      val {form = m2, transform = t2, scale = s2} = QuadForm.minimize gMin2
      val gMin3 = IntMat.diagonal (infVecFromList [3, ~3, 1, 1])
      val {form = m3Min, transform = t3Min, scale = s3Min} = QuadForm.minimize gMin3

      (* solve: 3D isotropic, scrambled 4D, 5D Meyer, and Hasse-Minkowski obstructions *)
      val gIso3 = intMatFromList [[1, 0, 0], [0, 1, 0], [0, 0, ~1]]
      val m3 = makeUnimodular (3, [(0, 1, 3), (1, 2, ~4), (2, 0, 2)])
      val gIso3Scram = symCongruence (m3, intMatFromList [[3, 0, 0], [0, 5, 0], [0, 0, ~8]])
      val gObsInf = IntMat.identity 3
      val gObsP3 = intMatFromList [[1, 0, 0], [0, ~3, 0], [0, 0, ~5]]
      val gObsP7 = intMatFromList [[1, 0, 0], [0, ~7, 0], [0, 0, ~13]]
      val gObsP2_4D = intMatFromList [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, ~7]]
      val m4 = makeUnimodular (4, [(0, 2, 2), (2, 3, ~3), (3, 1, 2)])
      val gIso4 = symCongruence (m4, intMatFromList [[1, 0, 0, 0], [0, 2, 0, 0], [0, 0, ~3, 0], [0, 0, 0, ~6]])
      val m5 = makeUnimodular (5, [(0, 1, 2), (2, 4, ~2), (4, 3, 1), (1, 2, 3)])
      val gIso5 = symCongruence (m5, intMatFromList
        [[1, 0, 0, 0, 0],
         [0, 3, 0, 0, 0],
         [0, 0, 5, 0, 0],
         [0, 0, 0, ~7, 0],
         [0, 0, 0, 0, ~11]])
      val gIso4RegA = IntMat.diagonal (infVecFromList [1, ~3, 7, 30])
      val gIso5RegB = IntMat.diagonal (infVecFromList [1, ~3, 7, 30, 30])
      val gIso4RegC = IntMat.diagonal (infVecFromList [1, ~5, 11, 21])

      fun checkIsotropic (tag : string, g : IntMat.t) =
        case QuadForm.solve g of
          QuadForm.Isotropic v =>
            Expect.that (tag ^ "-sol-valid",
              not (isZeroIntVec v) andalso evalQuadInt (g, v) = z 0)
        | QuadForm.LocalObstruction p =>
            Expect.fail (tag ^ ": unexpected LocalObstruction " ^ IntInf.toString p)

      fun checkObstruction (tag : string, g : IntMat.t, expP : IntInf.int) =
        case QuadForm.solve g of
          QuadForm.LocalObstruction p =>
            Expect.eq IntInf.toString (tag ^ "-prime", expP, fn () => p)
        | QuadForm.Isotropic v =>
            Expect.fail (tag ^ ": unexpected Isotropic " ^ infVecShow v)

      (* param *)
      fun checkParam (tag : string, g : IntMat.t, sol : IntInf.int vector, degFlag : bool) =
        let
          val ps = QuadForm.param (g, sol, degFlag)
          val p0 = Vector.sub (ps, 0)
          val p1 = Vector.sub (ps, 1)
          val p2 = Vector.sub (ps, 2)
          val pArr = [p0, p1, p2]
          val polySum =
            List.foldl (fn (i, acc) =>
              List.foldl (fn (j, acc2) =>
                let
                  val gij = IntMat.sub (g, i, j)
                  val prod = IntPoly.mul (List.nth (pArr, i), List.nth (pArr, j))
                in
                  IntPoly.add (acc2, IntPoly.scale (gij, prod))
                end) acc [0, 1, 2])
              IntPoly.zero [0, 1, 2]
        in
          Expect.eq Int.toString (tag ^ "-len3", 3, fn () => Vector.length ps);
          Expect.that (tag ^ "-nondegenerate",
            IntPoly.degree p0 >= 1 orelse IntPoly.degree p1 >= 1 orelse IntPoly.degree p2 >= 1);
          Expect.that (tag ^ "-identity=0", IntPoly.isZero polySum)
        end
    in
      (* minimize *)
      Expect.that ("minimize-diag122-det-shrinks",
        IntInf.abs (IntMat.det m1) < IntInf.abs (IntMat.det gMin1));
      Expect.eq IntInf.toString ("minimize-diag122-det1", z 1, fn () => IntInf.abs (IntMat.det m1));
      Expect.that ("minimize-diag122-equiv",
        not (R.isZero (RatMat.det t1)) andalso
        RatMat.mul (RatMat.transpose t1, RatMat.mul (RatMat.fromIntMat gMin1, t1)) =
        RatMat.scale (R.make (s1, z 1), RatMat.fromIntMat m1));

      Expect.that ("minimize-diag4-9-36-det-shrinks",
        IntInf.abs (IntMat.det m2) < IntInf.abs (IntMat.det gMin2));
      Expect.that ("minimize-diag4-9-36-equiv",
        not (R.isZero (RatMat.det t2)) andalso
        RatMat.mul (RatMat.transpose t2, RatMat.mul (RatMat.fromIntMat gMin2, t2)) =
        RatMat.scale (R.make (s2, z 1), RatMat.fromIntMat m2));
      Expect.eq IntInf.toString ("minimize-diag3-m3-1-1-det1", z 1,
        fn () => IntInf.abs (IntMat.det m3Min));
      Expect.that ("minimize-diag3-m3-1-1-equiv",
        not (R.isZero (RatMat.det t3Min)) andalso
        RatMat.mul (RatMat.transpose t3Min, RatMat.mul (RatMat.fromIntMat gMin3, t3Min)) =
        RatMat.scale (R.make (s3Min, z 1), RatMat.fromIntMat m3Min));

      (* solve *)
      checkIsotropic ("solve-conic-11m1", gIso3);
      checkIsotropic ("solve-conic-scram", gIso3Scram);
      checkObstruction ("solve-obs-inf", gObsInf, z ~1);
      checkObstruction ("solve-obs-p3", gObsP3, z 3);
      checkObstruction ("solve-obs-p7", gObsP7, z 7);
      checkObstruction ("solve-obs-p2-4d", gObsP2_4D, z 2);
      checkIsotropic ("solve-4d", gIso4);
      checkIsotropic ("solve-5d-meyer", gIso5);
      checkIsotropic ("solve-reg-1-m3-7-30", gIso4RegA);
      checkIsotropic ("solve-reg-1-m3-7-30-30", gIso5RegB);
      checkIsotropic ("solve-reg-1-m5-11-21", gIso4RegC);

      (* param *)
      checkParam ("param-11m1-true", gIso3, infVecFromList [1, 0, 1], true);
      checkParam ("param-11m1-false", gIso3, infVecFromList [1, 0, 1], false);
      (case QuadForm.solve gIso3Scram of
         QuadForm.Isotropic v => checkParam ("param-scram-true", gIso3Scram, v, true)
       | QuadForm.LocalObstruction _ => Expect.fail "param-scram-solve")
    end

  (* ---- 8. Error handling ---- *)
  fun testErrors () =
    let
      val r23 = intMatFromList [[1, 2, 3], [4, 5, 6]]
      val indef2 = intMatFromList [[1, 0], [0, ~1]]
      val nonsym2 = intMatFromList [[2, 1], [0, 2]]
      val sing2 = intMatFromList [[1, 1], [1, 1]]
      val g2 = RatMat.identity 2
      val v3 = ratVecFromList [R.one, R.zero, R.one]
      val m33 = RatMat.identity 3
    in
      expectDomainOrDim ("err-lllGram-rect", fn () => Lattice.lllGram {delta = q (3, 4)} r23);
      expectDomainOrDim ("err-lllGram-nonsym", fn () => Lattice.lllGram {delta = q (3, 4)} nonsym2);
      expectMathError ("err-qfMinim-indef", MathError.Domain,
        fn () => Lattice.qfMinim {gram = indef2, boundOpt = NONE, maxVecsOpt = NONE});
      expectMathError ("err-qfMinim-sing", MathError.Domain,
        fn () => Lattice.qfMinim {gram = sing2, boundOpt = NONE, maxVecsOpt = NONE});
      expectDomainOrDim ("err-qfMinim-rect",
        fn () => Lattice.qfMinim {gram = r23, boundOpt = NONE, maxVecsOpt = NONE});
      expectMathError ("err-qfAuto-indef", MathError.Domain, fn () => Lattice.qfAuto (indef2, []));
      expectMathError ("err-qfIsomInit-indef", MathError.Domain, fn () => Lattice.qfIsomInit (indef2, NONE));
      expectMathError ("err-qfIsomInit-nonspanning", MathError.Domain,
        fn () => Lattice.qfIsomInit (intMatFromList [[3, 1, 1], [1, 4, 1], [1, 1, 10]], SOME (z 3)));
      expectMathError ("err-qfPerfection-indef", MathError.Domain, fn () => Lattice.qfPerfection indef2);

      expectMathError ("err-bil-dim", MathError.DimensionMismatch,
        fn () => QuadForm.bil (g2, v3, v3));
      expectMathError ("err-eval-dim", MathError.DimensionMismatch,
        fn () => QuadForm.eval (g2, v3));
      expectMathError ("err-evalMat-dim", MathError.DimensionMismatch,
        fn () => QuadForm.evalMat (g2, m33));
      expectDomainOrDim ("err-gaussRed-rect",
        fn () => QuadForm.gaussRed (RatMat.fromIntMat r23));
      expectDomainOrDim ("err-sign-rect",
        fn () => QuadForm.sign (RatMat.fromIntMat r23));
      expectDomainOrDim ("err-solve-rect",
        fn () => QuadForm.solve r23);
      expectDomainOrDim ("err-param-2x2",
        fn () => QuadForm.param (IntMat.identity 2, infVecFromList [1, 0], false));
      expectMathError ("err-param-noniso", MathError.Domain,
        fn () => QuadForm.param (IntMat.identity 3, infVecFromList [1, 0, 0], false));
      expectMathError ("err-normLp-p0", MathError.Domain,
        fn () => BallLinAlg.normLp 128 (Vector.fromList [CB.one], SOME RB.zero))
    end

  (* ---- 9. Audit regression tests ---- *)
  fun testAuditRegressions () =
    let
      (* High-precision qfCvp (prec = 256) with non-dyadic Cholesky entries *)
      val g31 = intMatFromList [[3, 1], [1, 3]]
      val target256 = Vector.fromList [RB.fromRational 256 (q (1, 3)), RB.fromRational 256 (q (1, 5))]
      val cvp256 = Lattice.qfCvp 256 {gram = g31, target = target256, boundOpt = NONE, maxVecsOpt = NONE}
      val cvp256Bnd = Lattice.qfCvp 256
        {gram = g31, target = target256, boundOpt = SOME (RB.fromRational 256 (q (1, 1))), maxVecsOpt = NONE}
      val cvp0Neg = Lattice.qfCvp 128
        {gram = IntMat.zero (0, 0), target = Vector.fromList [],
         boundOpt = SOME (RB.fromInt ~1), maxVecsOpt = NONE}

      (* Huge-entry Gram matrix (entries ~ 2^100): verifies dynamic Cholesky wp *)
      val scale100 = IntInf.pow (z 2, 100)
      val gHuge = IntMat.scale (scale100, intMatFromList [[2, 1], [1, 2]])
      val hugeMin = Lattice.qfMinim {gram = gHuge, boundOpt = NONE, maxVecsOpt = NONE}
      val hugeStream = MathIter.take (20, Lattice.forQfVec (gHuge, IntInf.* (z 2, scale100)))

      (* qfOrbits dimension mismatch validation *)
      val autoZ2 = Lattice.qfAuto (IntMat.identity 2, [])

      (* QuadForm.solve regressions *)
      val g1Zero = intMatFromList [[0]]
      val g1Pos = intMatFromList [[5]]
      val g2Iso = intMatFromList [[1, 0], [0, ~4]]
      val g2Obs = intMatFromList [[1, 0], [0, ~2]]
      val g3Sing = intMatFromList [[1, 2, 3], [2, 4, 6], [3, 6, 9]]
      val g3EvenP2 = intMatFromList [[2, 1, 0], [1, 2, 0], [0, 0, ~6]]
      val mBig3 = makeUnimodular (3,
        [(0, 1, 13), (1, 2, ~17), (2, 0, 19), (0, 2, ~11),
         (1, 0, 23), (2, 1, ~29), (0, 1, 31), (1, 2, ~37)])
      val g3BigScram = symCongruence (mBig3, intMatFromList [[1, 0, 0], [0, 1, 0], [0, 0, ~1]])
      val g4LeadSing3 = intMatFromList
        [[2, 1, 3, 0],
         [1, 2, 3, 0],
         [3, 3, 6, 1],
         [0, 0, 1, ~3]]
      val g4Sub3Alt = IntMat.diagonal (infVecFromList [1, ~3, 7, 2])

      fun checkIso (tag : string, g : IntMat.t) =
        case QuadForm.solve g of
          QuadForm.Isotropic v =>
            Expect.that (tag ^ "-valid",
              not (isZeroIntVec v) andalso evalQuadInt (g, v) = z 0)
        | QuadForm.LocalObstruction p =>
            Expect.fail (tag ^ ": unexpected LocalObstruction " ^ IntInf.toString p)

      fun checkObs (tag : string, g : IntMat.t, expP : IntInf.int) =
        case QuadForm.solve g of
          QuadForm.LocalObstruction p =>
            Expect.eq IntInf.toString (tag ^ "-prime", expP, fn () => p)
        | QuadForm.Isotropic v =>
            Expect.fail (tag ^ ": unexpected Isotropic " ^ infVecShow v)
    in
      (* High-precision CVP *)
      Expect.eq IntInf.toString ("reg-qfCvp-256-count", z 1, fn () => #count cvp256);
      Expect.that ("reg-qfCvp-256-exact-44/75",
        RB.overlaps (#maxDist cvp256, RB.fromRational 256 (q (44, 75))));
      Expect.that ("reg-qfCvp-256-accuracy",
        RB.relAccuracyBits (#maxDist cvp256) >= 200);
      Expect.eq IntInf.toString ("reg-qfCvp-256-bnd-count", z 1, fn () => #count cvp256Bnd);
      Expect.eq IntInf.toString ("reg-qfCvp-0d-neg-bound", z 0, fn () => #count cvp0Neg);
      Expect.that ("reg-qfCvp-0d-neg-bound-empty", List.null (#vectors cvp0Neg));

      (* Non-finite validation in qfCvp and linDep *)
      expectMathError ("reg-qfCvp-inf-target", MathError.Precision,
        fn () => Lattice.qfCvp 128
          {gram = IntMat.identity 2,
           target = Vector.fromList [RB.posInf, RB.zero],
           boundOpt = NONE, maxVecsOpt = NONE});
      expectMathError ("reg-qfCvp-indet-target", MathError.Precision,
        fn () => Lattice.qfCvp 128
          {gram = IntMat.identity 2,
           target = Vector.fromList [RB.zero, RB.indeterminate],
           boundOpt = NONE, maxVecsOpt = NONE});
      expectMathError ("reg-qfCvp-inf-bound", MathError.Precision,
        fn () => Lattice.qfCvp 128
          {gram = IntMat.identity 2,
           target = Vector.fromList [RB.zero, RB.zero],
           boundOpt = SOME RB.posInf, maxVecsOpt = NONE});
      expectMathError ("reg-qfCvp-0d-indet-bound", MathError.Precision,
        fn () => Lattice.qfCvp 128
          {gram = IntMat.zero (0, 0),
           target = Vector.fromList [],
           boundOpt = SOME RB.indeterminate, maxVecsOpt = NONE});
      expectMathError ("reg-linDep-n1-nonfinite", MathError.Precision,
        fn () => Lattice.linDep 128 {bitDrop = NONE} (Vector.fromList [CB.indeterminate]));

      (* Huge-entry Gram qfMinim & forQfVec *)
      Expect.eq IntInf.toString ("reg-qfMinim-huge-count", z 6, fn () => #count hugeMin);
      Expect.eq R.toString ("reg-qfMinim-huge-norm", R.fromIntInf (IntInf.* (z 2, scale100)),
        fn () => #maxNorm hugeMin);
      Expect.that ("reg-qfMinim-huge-vecs-valid",
        List.length (#vectors hugeMin) = 3 andalso
        List.all (fn v => evalQuadInt (gHuge, v) = IntInf.* (z 2, scale100)) (#vectors hugeMin));
      Expect.eq Int.toString ("reg-forQfVec-huge-len", 3, fn () => List.length hugeStream);

      (* qfOrbits dimension mismatch *)
      expectMathError ("reg-qfOrbits-dim-mismatch", MathError.DimensionMismatch,
        fn () => Lattice.qfOrbits (autoZ2, [infVecFromList [1, 0, 0]]));

      (* QuadForm.solve edge cases & regressions *)
      checkIso ("reg-solve-1d-zero", g1Zero);
      checkObs ("reg-solve-1d-pos", g1Pos, z ~1);
      checkIso ("reg-solve-2d-iso", g2Iso);
      checkObs ("reg-solve-2d-obs2", g2Obs, z 2);
      checkIso ("reg-solve-3d-singular", g3Sing);
      checkIso ("reg-solve-3d-even-p2", g3EvenP2);
      checkIso ("reg-solve-3d-big-unimod", g3BigScram);
      checkIso ("reg-solve-4d-lead-sing3", g4LeadSing3);
      checkIso ("reg-solve-4d-sub3-alt", g4Sub3Alt)
    end

  val tests =
    Test.describe "math/linalg/lattice_qform"
      [Test.it "lattice-lll" testLatticeLll,
       Test.it "lattice-lll-dep-1" testLatticeLllDep1,
       Test.it "lattice-lll-dep-keep" testLatticeLllDepKeep,
       Test.it "lattice-lll-dep-rem" testLatticeLllDepRem,
       Test.it "lattice-lindep-algdep" testLatticeLinDepAlgDep,
       Test.it "lattice-enumeration" testLatticeEnumeration,
       Test.it "lattice-symmetries" testLatticeSymmetries,
       Test.it "quadform-exact" testQuadFormExact,
       Test.it "quadform-numerical" testQuadFormNumerical,
       Test.it "quadform-arithmetic" testQuadFormArithmetic,
       Test.it "errors" testErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure LatticeQFormTestMain =
  Main (struct val name = "math/linalg/lattice_qform" val tests = LatticeQFormTest.tests end)
val () = LatticeQFormTestMain.main ()
