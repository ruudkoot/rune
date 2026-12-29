(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* M15 black-box acceptance tests for lib/math/nf Part 1: Nf. *)

structure NfCoreTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun ratPoly (cs : R.t list) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.fromList cs)

  fun ratPolyInt (cs : int list) : RatPoly.t =
    ratPoly (List.map R.fromInt cs)

  fun intPolyToRat (p : IntPoly.t) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.map (fn c => R.make (c, z 1)) (IntPoly.toCoeffs p))

  fun mathErrorKindStr (k : MathError.kind) : string =
    case k of
      MathError.Domain => "Domain"
    | MathError.DimensionMismatch => "DimensionMismatch"
    | MathError.DivByZero => "DivByZero"
    | MathError.RingMismatch => "RingMismatch"
    | MathError.Budget => "Budget"
    | MathError.Precision => "Precision"
    | MathError.NotIrreducible => "NotIrreducible"
    | _ => "Other"

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": expected " ^ mathErrorKindStr expected ^ ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun expectAnyMathError (label : string, kinds : MathError.kind list, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if List.exists (fn k => k = kind) kinds then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  (* Evaluate RatPoly at RatPoly modulo modulus *)
  fun evalRatPolyMod (p : RatPoly.t, a : RatPoly.t, modulus : RatPoly.t) : RatPoly.t =
    let
      val cs = RatPoly.toCoeffs p
      val n = Vector.length cs
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val prod = RatPoly.mul (acc, a)
            val added = RatPoly.add (prod, ratPoly [Vector.sub (cs, i)])
            val (_, rem) = RatPoly.divRem (added, modulus)
          in
            go (i - 1, rem)
          end
    in
      go (n - 1, RatPoly.zero)
    end

  fun evalIntPolyAtRatPolyMod (p : IntPoly.t, a : RatPoly.t, modulus : RatPoly.t) : RatPoly.t =
    evalRatPolyMod (intPolyToRat p, a, modulus)

  (* Evaluate RatPoly at ComplexBall *)
  fun evalIntPolyCB (prec : int, p : IntPoly.t, x : CB.t) : CB.t =
    let
      val cs = IntPoly.toCoeffs p
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val c = CB.fromRealBall (RB.fromRational prec (R.make (Vector.sub (cs, i), z 1)))
          in
            go (i - 1, CB.add prec (CB.mul prec (acc, x), c))
          end
    in
      go (Vector.length cs - 1, CB.zero)
    end

  fun cbContainsZero (c : CB.t) : bool =
    RB.containsZero (CB.re c) andalso RB.containsZero (CB.im c)

  fun rbOverlapsZero (b : RB.t) : bool =
    RB.overlaps (b, RB.zero)

  fun cbOverlaps (a : CB.t, b : CB.t) : bool =
    RB.overlaps (CB.re a, CB.re b) andalso RB.overlaps (CB.im a, CB.im b)

  (* Check that coordinates of an Nf.elt are all integers (i.e. element lies in O_K) *)
  fun isIntegralElt (x : Nf.elt) : bool =
    let
      val cs = Nf.toCoords x
    in
      List.all (fn c => R.den c = z 1) (vecToList cs)
    end

  (* Build elt from integer coordinates in Z_K *)
  fun fromIntCoords (xs : int list) : Nf.elt =
    Nf.fromCoords (Vector.fromList (List.map R.fromInt xs))

  (* Build elt from rational poly in theta *)
  fun alg (k : Nf.t, cs : R.t list) : Nf.elt =
    Nf.algToBasis (k, ratPoly cs)

  fun algInt (k : Nf.t, cs : int list) : Nf.elt =
    Nf.algToBasis (k, ratPolyInt cs)

  (* Local helpers for 'a PolyCtx.poly (coefficient vectors over RingCtx.ring_ctx) *)
  fun polyTrim (isZero : 'a -> bool, cs : 'a vector) : 'a vector =
    let
      fun lastNz i =
        if i < 0 then 0
        else if isZero (Vector.sub (cs, i)) then lastNz (i - 1)
        else i + 1
      val len = lastNz (Vector.length cs - 1)
    in
      Vector.tabulate (len, fn i => Vector.sub (cs, i))
    end

  fun polyFromList (r : 'a RingCtx.ring_ctx, cs : 'a list) : 'a PolyCtx.poly =
    polyTrim (#isZero r, Vector.fromList cs)

  fun polyDeg (p : 'a PolyCtx.poly) : int = Vector.length p - 1

  fun polyAdd (r : 'a RingCtx.ring_ctx, p : 'a PolyCtx.poly, q : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let
      val np = Vector.length p
      val nq = Vector.length q
      val n = Int.max (np, nq)
      val cs = Vector.tabulate (n, fn i =>
        let
          val a = if i < np then Vector.sub (p, i) else #zero r
          val b = if i < nq then Vector.sub (q, i) else #zero r
        in
          (#add r) (a, b)
        end)
    in
      polyTrim (#isZero r, cs)
    end

  fun polySub (r : 'a RingCtx.ring_ctx, p : 'a PolyCtx.poly, q : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let
      val np = Vector.length p
      val nq = Vector.length q
      val n = Int.max (np, nq)
      val cs = Vector.tabulate (n, fn i =>
        let
          val a = if i < np then Vector.sub (p, i) else #zero r
          val b = if i < nq then Vector.sub (q, i) else #zero r
        in
          (#sub r) (a, b)
        end)
    in
      polyTrim (#isZero r, cs)
    end

  fun polyMul (r : 'a RingCtx.ring_ctx, p : 'a PolyCtx.poly, q : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let
      val np = Vector.length p
      val nq = Vector.length q
    in
      if np = 0 orelse nq = 0 then Vector.fromList []
      else
        let
          val arr = Array.array (np + nq - 1, #zero r)
          fun loopI i =
            if i >= np then ()
            else
              let
                val ai = Vector.sub (p, i)
                fun loopJ j =
                  if j >= nq then ()
                  else
                    let
                      val cur = Array.sub (arr, i + j)
                      val prod = (#mul r) (ai, Vector.sub (q, j))
                    in
                      Array.update (arr, i + j, (#add r) (cur, prod));
                      loopJ (j + 1)
                    end
              in
                loopJ 0;
                loopI (i + 1)
              end
        in
          loopI 0;
          polyTrim (#isZero r, Array.vector arr)
        end
    end

  fun polyEq (r : 'a RingCtx.ring_ctx, p : 'a PolyCtx.poly, q : 'a PolyCtx.poly) : bool =
    let
      val pt = polyTrim (#isZero r, p)
      val qt = polyTrim (#isZero r, q)
    in
      Vector.length pt = Vector.length qt andalso
      List.all (fn i => (#equal r) (Vector.sub (pt, i), Vector.sub (qt, i)))
        (List.tabulate (Vector.length pt, fn i => i))
    end

  (* Canonical test polynomials *)
  val pDedekind = intPoly [~8, ~2, ~1, 1]       (* x^3 - x^2 - 2x - 8, disc = -503, idx = 2 *)
  val pSqrtM5 = intPoly [5, 0, 1]               (* x^2 + 5, disc = -20 *)
  val pCbrt2 = intPoly [~2, 0, 0, 1]            (* x^3 - 2, disc = -108 *)
  val pZeta5 = intPoly [1, 1, 1, 1, 1]          (* x^4 + x^3 + x^2 + x + 1, disc = 125 *)
  val pZeta8 = intPoly [1, 0, 0, 0, 1]          (* x^4 + 1, disc = 256 *)
  val pZeta8Alt = intPoly [9, 0, ~2, 0, 1]      (* x^4 - 2x^2 + 9, disc = 256, idx > 1 *)
  val pSqrt2Sqrt3 = intPoly [1, 0, ~10, 0, 1]   (* x^4 - 10x^2 + 1, disc = 2304, idx > 1 *)
  val pSqrt2 = intPoly [~2, 0, 1]               (* x^2 - 2, disc = 8 *)
  val pSqrt3 = intPoly [~3, 0, 1]               (* x^2 - 3, disc = 12 *)
  val pI = intPoly [1, 0, 1]                    (* x^2 + 1, disc = -4 *)
  val pZeta3 = intPoly [1, 1, 1]                (* x^2 + x + 1, disc = -3 *)
  val pD4 = intPoly [~2, 0, 0, 0, 1]            (* x^4 - 2 *)
  val pNonMonicQuad = intPoly [~1, 0, 2]        (* 2x^2 - 1 ~ Q(sqrt(2)), disc = 8 *)
  val pNonMonicDedekind = intPoly [~16, ~4, ~2, 2] (* 2(x^3 - x^2 - 2x - 8), disc = -503 *)

  (* ---- 1. Maximal orders, discriminants, nfinit, Minkowski/T2, and polred* ---- *)
  fun testInitAndOrders () =
    let
      val kDed = Nf.init {poly = pDedekind, prec = 128, partialMaxOrder = false}
      val kSqrtM5 = Nf.init {poly = pSqrtM5, prec = 128, partialMaxOrder = false}
      val kCbrt2 = Nf.init {poly = pCbrt2, prec = 128, partialMaxOrder = false}
      val kZeta5 = Nf.init {poly = pZeta5, prec = 128, partialMaxOrder = false}
      val kZeta8 = Nf.init {poly = pZeta8, prec = 128, partialMaxOrder = false}
      val kZeta8Alt = Nf.init {poly = pZeta8Alt, prec = 128, partialMaxOrder = false}
      val k23 = Nf.init {poly = pSqrt2Sqrt3, prec = 128, partialMaxOrder = false}
      val kNonMonic = Nf.init {poly = pNonMonicQuad, prec = 128, partialMaxOrder = false}
      val kNonMonicDed = Nf.init {poly = pNonMonicDedekind, prec = 128, partialMaxOrder = false}
      val pNonMonicCbrt = intPoly [~2, 0, 0, 3] (* 3x^3 - 2 => y^3 - 18 = 0, d_K = -972 *)
      val kNonMonicCbrt = Nf.init {poly = pNonMonicCbrt, prec = 128, partialMaxOrder = false}

      fun checkMaxOrder (tag : string, k : Nf.t, expDeg : int, expSign : int * int, expDisc : IntInf.int) =
        let
          val n = Nf.degree k
          val zkVec = Nf.zk k
          val zkElts = Vector.map (fn wp => Nf.algToBasis (k, wp)) zkVec
          val t = Nf.pol k
          val d = Nf.fieldDisc k
          val cert = Nf.certify k
          val rootsVec = Nf.roots k
          val (r1, r2) = Nf.sign k
          val diffM = Nf.diff k
          val codiffM = Nf.codiff k
          val diffCols = vecToList (IntMat.toCols diffM)
          val codiffCols = vecToList (RatMat.toRows (RatMat.transpose codiffM))
          val diffElts = List.map (fn c => Nf.fromCoords (Vector.map (fn x => R.make (x, z 1)) c)) diffCols
          val codiffElts = List.map Nf.fromCoords codiffCols
          val t2 = Nf.t2Matrix k
          val prec = 128
          val embeds = Vector.map (fn w => Nf.eltEmbed prec (k, w)) zkElts
        in
          Expect.eq Int.toString (tag ^ "-deg", expDeg, fn () => n);
          Expect.that (tag ^ "-sign", Nf.sign k = expSign);
          Expect.eq IntInf.toString (tag ^ "-disc", expDisc, fn () => d);
          Expect.that (tag ^ "-certify-empty", List.null cert);
          Expect.eq Int.toString (tag ^ "-zk-len", n, fn () => Vector.length zkVec);
          Expect.that (tag ^ "-pol-monic",
            Vector.sub (IntPoly.toCoeffs t, IntPoly.degree t) = z 1);
          (* O_K closed under multiplication with integral traces and norms *)
          Expect.that (tag ^ "-zk-closed-mul",
            List.all (fn i =>
              let
                val wi = Vector.sub (zkElts, i)
                val tr = Nf.eltTrace (k, wi)
                val nm = Nf.eltNorm (k, wi)
              in
                R.den tr = z 1 andalso R.den nm = z 1 andalso
                List.all (fn j =>
                  isIntegralElt (Nf.eltMul (k, wi, Vector.sub (zkElts, j))))
                  (List.tabulate (n, fn m => m))
              end) (List.tabulate (n, fn m => m)));
          (* roots: length r1 + r2, first r1 real, next r2 im > 0, all satisfy T(r) = 0 *)
          Expect.eq Int.toString (tag ^ "-roots-len", r1 + r2, fn () => Vector.length rootsVec);
          Expect.that (tag ^ "-roots-real-part",
            List.all (fn i =>
              RB.containsZero (CB.im (Vector.sub (rootsVec, i))))
              (List.tabulate (r1, fn m => m)));
          Expect.that (tag ^ "-roots-cplx-uhp",
            List.all (fn j =>
              let val im = CB.im (Vector.sub (rootsVec, r1 + j))
              in not (RB.containsZero im) andalso RB.isPositive im
              end) (List.tabulate (r2, fn m => m)));
          Expect.that (tag ^ "-roots-satisfy-T",
            List.all (fn r => cbContainsZero (evalIntPolyCB (prec, t, r)))
              (vecToList rootsVec));
          (* diff & codiff: |det(diff)| = |d_K|, |det(codiff)| = 1/|d_K|,
             Tr(codiff * O_K) subset Z, diff * codiff subset O_K *)
          Expect.eq IntInf.toString (tag ^ "-diff-det", IntInf.abs expDisc,
            fn () => IntInf.abs (IntMat.det diffM));
          Expect.eq R.toString (tag ^ "-codiff-det", R.make (z 1, IntInf.abs expDisc),
            fn () => R.abs (RatMat.det codiffM));
          Expect.that (tag ^ "-codiff-trace-dual",
            List.all (fn c =>
              List.all (fn w => R.den (Nf.eltTrace (k, Nf.eltMul (k, c, w))) = z 1)
                (vecToList zkElts))
              codiffElts);
          Expect.that (tag ^ "-diff-mul-codiff-in-OK",
            List.all (fn de =>
              List.all (fn ce => isIntegralElt (Nf.eltMul (k, de, ce)))
                codiffElts)
              diffElts);
          (* T2 matrix matches Minkowski inner product of eltEmbed *)
          Expect.eq Int.toString (tag ^ "-t2-rows", n, fn () => BallLinAlg.realRows t2);
          Expect.eq Int.toString (tag ^ "-t2-cols", n, fn () => BallLinAlg.realCols t2);
          Expect.that (tag ^ "-t2-matches-embeddings",
            List.all (fn i =>
              List.all (fn j =>
                let
                  val ei = Vector.sub (embeds, i)
                  val ej = Vector.sub (embeds, j)
                  val realSum =
                    List.foldl (fn (v, acc) =>
                      let
                        val a = CB.re (Vector.sub (ei, v))
                        val b = CB.re (Vector.sub (ej, v))
                      in
                        RB.add prec (acc, RB.mul prec (a, b))
                      end) RB.zero (List.tabulate (r1, fn m => m))
                  val cplxSum =
                    List.foldl (fn (v, acc) =>
                      let
                        val av = Vector.sub (ei, r1 + v)
                        val bv = Vector.sub (ej, r1 + v)
                        val reProd = RB.add prec
                          (RB.mul prec (CB.re av, CB.re bv),
                           RB.mul prec (CB.im av, CB.im bv))
                      in
                        RB.add prec (acc, RB.mul prec (RB.fromInt 2, reProd))
                      end) RB.zero (List.tabulate (r2, fn m => m))
                  val expected = RB.add prec (realSum, cplxSum)
                in
                  RB.overlaps (BallLinAlg.realSub (t2, i, j), expected)
                end) (List.tabulate (n, fn m => m)))
              (List.tabulate (n, fn m => m)))
        end

      val (dDed, fDed) = Nf.discFactors pDedekind
      val (dZ5, fZ5) = Nf.discFactors pZeta5
      val (dNonM, _) = Nf.discFactors pNonMonicQuad

      val kDed256 = Nf.newPrec (kDed, 256)
      val r128 = Vector.sub (Nf.roots kDed, 0)
      val r256 = Vector.sub (Nf.roots kDed256, 0)
      val kDedPartial = Nf.init {poly = pDedekind, prec = 128, partialMaxOrder = true}
      fun factorProd (fs : FactorInt.factorization) : IntInf.int =
        IntInf.* (z (#sign fs),
          List.foldl (fn ((p, e), acc) => IntInf.* (acc, IntInf.pow (p, e))) (z 1) (#factors fs))
    in
      checkMaxOrder ("Dedekind", kDed, 3, (1, 1), z ~503);
      Expect.eq IntInf.toString ("Dedekind-index", z 2, fn () => Nf.index kDed);

      checkMaxOrder ("SqrtM5", kSqrtM5, 2, (0, 1), z ~20);
      Expect.eq IntInf.toString ("SqrtM5-index", z 1, fn () => Nf.index kSqrtM5);

      checkMaxOrder ("Cbrt2", kCbrt2, 3, (1, 1), z ~108);
      Expect.eq IntInf.toString ("Cbrt2-index", z 1, fn () => Nf.index kCbrt2);

      checkMaxOrder ("Zeta5", kZeta5, 4, (0, 2), z 125);
      Expect.eq IntInf.toString ("Zeta5-index", z 1, fn () => Nf.index kZeta5);

      checkMaxOrder ("Zeta8", kZeta8, 4, (0, 2), z 256);
      checkMaxOrder ("Zeta8Alt", kZeta8Alt, 4, (0, 2), z 256);
      Expect.that ("Zeta8Alt-index-gt-1", Nf.index kZeta8Alt > z 1);

      checkMaxOrder ("Sqrt2Sqrt3", k23, 4, (4, 0), z 2304);
      Expect.that ("Sqrt2Sqrt3-index-gt-1", Nf.index k23 > z 1);

      (* Non-monic defining polynomials *)
      checkMaxOrder ("NonMonicQuad", kNonMonic, 2, (2, 0), z 8);
      checkMaxOrder ("NonMonicDedekind", kNonMonicDed, 3, (1, 1), z ~503);
      Expect.eq IntInf.toString ("NonMonicDedekind-index", z 2, fn () => Nf.index kNonMonicDed);
      checkMaxOrder ("NonMonicCbrt", kNonMonicCbrt, 3, (1, 1), z ~972);
      Expect.eq IntInf.toString ("NonMonic-disc", z 8,
        fn () => Nf.disc {poly = pNonMonicQuad, maxPrimeOpt = NONE});
      Expect.eq IntInf.toString ("NonMonic-discFactors-d", z 8, fn () => dNonM);
      Expect.eq Int.toString ("NonMonic-basis-len", 2,
        fn () => Vector.length (Nf.basis {poly = pNonMonicQuad, maxPrimeOpt = NONE}));

      (* basis, disc, discFactors, partialMaxOrder, newPrec *)
      Expect.eq IntInf.toString ("Dedekind-disc-fn", z ~503,
        fn () => Nf.disc {poly = pDedekind, maxPrimeOpt = NONE});
      Expect.eq IntInf.toString ("Dedekind-disc-prime2", z ~503,
        fn () => Nf.disc {poly = pDedekind, maxPrimeOpt = SOME (z 2)});
      Expect.eq Int.toString ("Dedekind-basis-len", 3,
        fn () => Vector.length (Nf.basis {poly = pDedekind, maxPrimeOpt = NONE}));
      Expect.eq IntInf.toString ("Dedekind-discFactors-d", z ~503, fn () => dDed);
      Expect.eq IntInf.toString ("Dedekind-discFactors-prod", z ~503,
        fn () => factorProd fDed);
      Expect.eq IntInf.toString ("Zeta5-discFactors-d", z 125, fn () => dZ5);
      Expect.eq IntInf.toString ("Zeta5-discFactors-prod", z 125,
        fn () => factorProd fZ5);
      Expect.eq IntInf.toString ("Dedekind-partial-disc", z ~503,
        fn () => Nf.fieldDisc kDedPartial);

      Expect.eq IntInf.toString ("newPrec-same-disc", z ~503, fn () => Nf.fieldDisc kDed256);
      Expect.that ("newPrec-overlaps", cbOverlaps (r128, r256));
      Expect.that ("newPrec-eval-256-zero",
        cbContainsZero (evalIntPolyCB (256, Nf.pol kDed256, r256)))
    end

  fun testPolRed () =
    let
      val rng0 = Random.fromSeed (LargeWord.fromInt 12345)
      val (pTsch, rng1) = Nf.polTschirnhaus (rng0, pCbrt2)
      val (pTsch2, _) = Nf.polTschirnhaus (rng1, pZeta8)

      val kCbrt2 = Nf.init {poly = pCbrt2, prec = 128, partialMaxOrder = false}
      val kTsch = Nf.init {poly = pTsch, prec = 128, partialMaxOrder = false}
      val kZeta8 = Nf.init {poly = pZeta8, prec = 128, partialMaxOrder = false}
      val kZeta8Alt = Nf.init {poly = pZeta8Alt, prec = 128, partialMaxOrder = false}
      val kTschZ8 = Nf.init {poly = pTsch2, prec = 128, partialMaxOrder = false}

      val redsZ8 = Nf.polRed pZeta8Alt
      val (bestZ8, mapBest) = Nf.polRedBest pZeta8Alt
      val (absZ8a, mapAbsA) = Nf.polRedAbs pZeta8Alt
      val (absZ8b, mapAbsB) = Nf.polRedAbs pTsch2
      val (absCbrt, mapCbrt) = Nf.polRedAbs pTsch
      val (absNonMonicQ, _) = Nf.polRedAbs pNonMonicQuad
      val pNonMonicCbrt = intPoly [~2, 0, 0, 3]
      val (bestNonMonicC, _) = Nf.polRedBest pNonMonicCbrt
      val kBestNonMonicC = Nf.init {poly = bestNonMonicC, prec = 128, partialMaxOrder = false}
      val kNonMonicCbrt = Nf.init {poly = pNonMonicCbrt, prec = 128, partialMaxOrder = false}
      val ordDed = Nf.polRedOrd pDedekind

      val kBestZ8 = Nf.init {poly = bestZ8, prec = 128, partialMaxOrder = false}
      val kAbsZ8a = Nf.init {poly = absZ8a, prec = 128, partialMaxOrder = false}
      val kAbsCbrt = Nf.init {poly = absCbrt, prec = 128, partialMaxOrder = false}

      (* Check isomorphism map + modReverse *)
      fun checkRedPair (tag : string, pOrig : IntPoly.t, pRed : IntPoly.t, mapPoly : RatPoly.t) =
        let
          val mOrig = intPolyToRat pOrig
          val mRed = intPolyToRat pRed
          val fwdOk = RatPoly.isZero (evalIntPolyAtRatPolyMod (pOrig, mapPoly, mRed))
          val bwdOk = RatPoly.isZero (evalIntPolyAtRatPolyMod (pRed, mapPoly, mOrig))
        in
          if fwdOk then
            let
              val rev = Nf.modReverse (mapPoly, mRed)
              val comp1 = evalRatPolyMod (rev, mapPoly, mRed)
              val comp2 = evalRatPolyMod (mapPoly, rev, mOrig)
            in
              Expect.that (tag ^ "-modReverse-left", comp1 = ratPolyInt [0, 1]);
              Expect.that (tag ^ "-modReverse-right", comp2 = ratPolyInt [0, 1]);
              Expect.that (tag ^ "-rev-kills-pRed",
                RatPoly.isZero (evalIntPolyAtRatPolyMod (pRed, rev, mOrig)))
            end
          else if bwdOk then
            let
              val rev = Nf.modReverse (mapPoly, mOrig)
              val comp1 = evalRatPolyMod (rev, mapPoly, mOrig)
              val comp2 = evalRatPolyMod (mapPoly, rev, mRed)
            in
              Expect.that (tag ^ "-modReverse-left", comp1 = ratPolyInt [0, 1]);
              Expect.that (tag ^ "-modReverse-right", comp2 = ratPolyInt [0, 1]);
              Expect.that (tag ^ "-rev-kills-pOrig",
                RatPoly.isZero (evalIntPolyAtRatPolyMod (pOrig, rev, mRed)))
            end
          else
            Expect.fail (tag ^ ": mapPoly satisfies neither pOrig mod pRed nor pRed mod pOrig")
        end

      (* Direct modReverse check on non-trivial generator a = x^2 + 1 mod (x^3 - 2) *)
      val mCbrt = intPolyToRat pCbrt2
      val genA = ratPolyInt [1, 0, 1]
      val revA = Nf.modReverse (genA, mCbrt)
      val roundtripA = evalRatPolyMod (revA, genA, mCbrt)
    in
      Expect.eq Int.toString ("polTschirnhaus-deg", 3, fn () => IntPoly.degree pTsch);
      Expect.that ("polTschirnhaus-isom-cbrt2", not (List.null (Nf.isIsom (kCbrt2, kTsch))));
      Expect.that ("polTschirnhaus-isom-zeta8", not (List.null (Nf.isIsom (kZeta8, kTschZ8))));

      Expect.that ("polRed-nonempty", not (List.null redsZ8));
      Expect.that ("polRed-contains-deg4-isom",
        List.exists (fn p =>
          IntPoly.degree p = 4 andalso
          not (List.null (Nf.isIsom (kZeta8Alt, Nf.init {poly = p, prec = 128, partialMaxOrder = false}))))
          redsZ8);

      Expect.eq Int.toString ("polRedBest-deg", 4, fn () => IntPoly.degree bestZ8);
      Expect.that ("polRedBest-isom", not (List.null (Nf.isIsom (kZeta8, kBestZ8))));
      checkRedPair ("polRedBest-Z8Alt", pZeta8Alt, bestZ8, mapBest);

      Expect.eq Int.toString ("polRedAbs-deg", 4, fn () => IntPoly.degree absZ8a);
      Expect.that ("polRedAbs-canonical-Z8", absZ8a = absZ8b);
      Expect.that ("polRedAbs-isom-Z8", not (List.null (Nf.isIsom (kZeta8, kAbsZ8a))));
      checkRedPair ("polRedAbs-Z8Alt", pZeta8Alt, absZ8a, mapAbsA);
      checkRedPair ("polRedAbs-TschZ8", pTsch2, absZ8b, mapAbsB);

      Expect.that ("polRedAbs-isom-Cbrt2", not (List.null (Nf.isIsom (kCbrt2, kAbsCbrt))));
      checkRedPair ("polRedAbs-Cbrt2", pTsch, absCbrt, mapCbrt);
      Expect.that ("polRedAbs-nonMonicQuad-is-x2m2", absNonMonicQ = pSqrt2);
      Expect.that ("polRedBest-nonMonicCbrt-isom",
        not (List.null (Nf.isIsom (kNonMonicCbrt, kBestNonMonicC))));
      let
        val pDeg1NonMonic = intPoly [~3, 2]
        val (absDeg1, revAbsDeg1) = Nf.polRedAbs pDeg1NonMonic
        val (bestDeg1, revBestDeg1) = Nf.polRedBest pDeg1NonMonic
        val expX = intPoly [0, 1]
        val expRev = ratPoly [q (3, 2)]
      in
        Expect.that ("polRedAbs-deg1-nonMonic-poly", absDeg1 = expX);
        Expect.that ("polRedAbs-deg1-nonMonic-rev", revAbsDeg1 = expRev);
        Expect.that ("polRedAbs-deg1-nonMonic-eval",
          RatPoly.isZero (evalIntPolyAtRatPolyMod (pDeg1NonMonic, revAbsDeg1, intPolyToRat absDeg1)));
        Expect.that ("polRedBest-deg1-nonMonic-poly", bestDeg1 = expX);
        Expect.that ("polRedBest-deg1-nonMonic-rev", revBestDeg1 = expRev);
        Expect.that ("polRedBest-deg1-nonMonic-eval",
          RatPoly.isZero (evalIntPolyAtRatPolyMod (pDeg1NonMonic, revBestDeg1, intPolyToRat bestDeg1)))
      end;

      Expect.that ("polRedOrd-nonempty", not (List.null ordDed));
      Expect.that ("polRedOrd-has-deg3",
        List.exists (fn p => IntPoly.degree p = 3) ordDed);

      Expect.that ("modReverse-cbrt2", roundtripA = ratPolyInt [0, 1])
    end

  (* ---- 2. Element arithmetic & residue fields ---- *)
  fun testElementArithmetic () =
    let
      val kDed = Nf.init {poly = pDedekind, prec = 128, partialMaxOrder = false}
      val kSqrtM5 = Nf.init {poly = pSqrtM5, prec = 128, partialMaxOrder = false}
      val kCbrt2 = Nf.init {poly = pCbrt2, prec = 128, partialMaxOrder = false}
      val kZeta5 = Nf.init {poly = pZeta5, prec = 128, partialMaxOrder = false}
      val k23 = Nf.init {poly = pSqrt2Sqrt3, prec = 128, partialMaxOrder = false}

      val zDed = Nf.zero kDed
      val oDed = Nf.one kDed
      val thDed = algInt (kDed, [0, 1])
      val a = Nf.fromCoords (Vector.fromList [q (1, 2), q (3, 1), q (~2, 3)])
      val b = Nf.fromCoords (Vector.fromList [q (2, 1), q (~1, 4), q (1, 2)])
      val aPoly = Nf.basisToAlg (kDed, a)
      val aRound = Nf.algToBasis (kDed, aPoly)

      val sumAB = Nf.eltAdd (kDed, a, b)
      val diffAB = Nf.eltSub (kDed, a, b)
      val prodAB = Nf.eltMul (kDed, a, b)
      val quotAB = Nf.eltDiv (kDed, prodAB, b)
      val invA = Nf.eltDiv (kDed, oDed, a)
      val pow3 = Nf.eltPow (kDed, a, z 3)
      val powM2 = Nf.eltPow (kDed, a, z ~2)
      val pow0 = Nf.eltPow (kDed, a, z 0)

      val mIn = Vector.fromList [Vector.fromList [ratPolyInt [1, 1], ratPolyInt [0, 0, 1]]]
      val mElts = Nf.matAlgToBasis (kDed, mIn)
      val mBack = Nf.matBasisToAlg (kDed, mElts)

      (* eltDivRem on Dedekind's cubic *)
      val xInt = fromIntCoords [5, ~3, 7]
      val yInt = fromIntCoords [2, 1, ~1]
      val (qDiv, rDiv) = Nf.eltDivRem (kDed, xInt, yInt)
      val recon = Nf.eltAdd (kDed, Nf.eltMul (kDed, qDiv, yInt), rDiv)

      (* eltReduce modulo 5 * Z_K *)
      val mod5Hnf = IntMat.scale (z 5, IntMat.identity 3)
      val xRed = Nf.eltReduce (kDed, xInt, mod5Hnf)
      val diffRed = Nf.eltSub (kDed, xInt, xRed)

      (* fieldCtx *)
      val ctx = Nf.fieldCtx kDed

      (* eltSign *)
      val sgnDedTh = Nf.eltSign (kDed, thDed)
      val sgnSqrtM5 = Nf.eltSign (kSqrtM5, algInt (kSqrtM5, [0, 1]))
      val th23 = algInt (k23, [0, 1]) (* sqrt(2) + sqrt(3) has 2 pos, 2 neg embeddings *)
      val sgn23 = Nf.eltSign (k23, th23)
      val sgnSq23 = Nf.eltSign (k23, Nf.eltMul (k23, th23, th23))

      (* eltIsSquare & eltIsPower *)
      val thC = algInt (kCbrt2, [0, 1])
      val sqSrc = fromIntCoords [2, ~1, 3]
      val sqVal = Nf.eltMul (kCbrt2, sqSrc, sqSrc)
      val mOneC = Nf.eltSub (kCbrt2, Nf.zero kCbrt2, Nf.one kCbrt2)
      val cbSrc = fromIntCoords [1, 2, ~1]
      val cbVal = Nf.eltPow (kCbrt2, cbSrc, z 3)
      val mEightC = algInt (kCbrt2, [~8])
      val pow5Src = fromIntCoords [1, ~1, 0, 1]
      val pow5Val = Nf.eltPow (kZeta5, pow5Src, z 5)
      val twoZ5 = algInt (kZeta5, [2])
    in
      Expect.that ("algToBasis-roundtrip", aRound = a);
      Expect.that ("matAlgToBasis-roundtrip",
        Nf.algToBasis (kDed, Vector.sub (Vector.sub (mBack, 0), 0)) =
        Vector.sub (Vector.sub (mElts, 0), 0));
      Expect.that ("eltAdd-sub", Nf.eltSub (kDed, sumAB, b) = a);
      Expect.that ("eltSub-add", Nf.eltAdd (kDed, diffAB, b) = a);
      Expect.that ("eltDiv-mul", quotAB = a);
      Expect.that ("eltInv-via-div", Nf.eltMul (kDed, a, invA) = oDed);
      Expect.that ("eltPow-0", pow0 = oDed);
      Expect.that ("eltPow-3", pow3 = Nf.eltMul (kDed, a, Nf.eltMul (kDed, a, a)));
      Expect.that ("eltPow-neg2",
        Nf.eltMul (kDed, powM2, Nf.eltMul (kDed, a, a)) = oDed);

      Expect.eq R.toString ("eltNorm-theta-Dedekind", R.fromInt 8, fn () => Nf.eltNorm (kDed, thDed));
      Expect.eq R.toString ("eltTrace-theta-Dedekind", R.fromInt 1, fn () => Nf.eltTrace (kDed, thDed));
      Expect.eq R.toString ("eltNorm-mult",
        R.* (Nf.eltNorm (kDed, a), Nf.eltNorm (kDed, b)),
        fn () => Nf.eltNorm (kDed, prodAB));
      Expect.eq R.toString ("eltTrace-add",
        R.+ (Nf.eltTrace (kDed, a), Nf.eltTrace (kDed, b)),
        fn () => Nf.eltTrace (kDed, sumAB));
      Expect.eq R.toString ("eltNorm-one", R.one, fn () => Nf.eltNorm (kDed, oDed));
      Expect.eq R.toString ("eltTrace-one", R.fromInt 3, fn () => Nf.eltTrace (kDed, oDed));
      Expect.eq R.toString ("eltNorm-zero", R.zero, fn () => Nf.eltNorm (kDed, zDed));

      Expect.that ("eltDivRem-integral-q", isIntegralElt qDiv);
      Expect.that ("eltDivRem-recon", recon = xInt);

      Expect.that ("eltReduce-mod5",
        List.all (fn c => R.den c = z 1 andalso IntInf.rem (R.num c, z 5) = z 0)
          (vecToList (Nf.toCoords diffRed)));

      (* fieldCtx *)
      Expect.that ("fieldCtx-zero-one",
        (#zero (#ring ctx)) = zDed andalso (#one (#ring ctx)) = oDed);
      Expect.that ("fieldCtx-add-mul",
        (#add (#ring ctx)) (a, b) = sumAB andalso (#mul (#ring ctx)) (a, b) = prodAB);
      Expect.that ("fieldCtx-inv",
        (#mul (#ring ctx)) (a, (#inv ctx) a) = oDed);
      Expect.that ("fieldCtx-divF",
        (#divF ctx) (prodAB, b) = a);
      Expect.that ("fieldCtx-fromRational",
        (#fromRational ctx) (q (3, 4)) = Nf.algToBasis (kDed, ratPoly [q (3, 4)]));
      Expect.that ("fieldCtx-equal", (#equal (#ring ctx)) (a, aRound));

      (* eltSign *)
      Expect.eq Int.toString ("eltSign-Dedekind-len", 1, fn () => Vector.length sgnDedTh);
      Expect.eq Int.toString ("eltSign-Dedekind-val", 1, fn () => Vector.sub (sgnDedTh, 0));
      Expect.eq Int.toString ("eltSign-SqrtM5-len", 0, fn () => Vector.length sgnSqrtM5);
      Expect.eq Int.toString ("eltSign-23-len", 4, fn () => Vector.length sgn23);
      Expect.that ("eltSign-23-two-pos-two-neg",
        List.length (List.filter (fn s => s = 1) (vecToList sgn23)) = 2 andalso
        List.length (List.filter (fn s => s = ~1) (vecToList sgn23)) = 2);
      Expect.that ("eltSign-23-sq-all-pos",
        List.all (fn s => s = 1) (vecToList sgnSq23));
      Expect.that ("eltSign-zero",
        Vector.sub (Nf.eltSign (kDed, zDed), 0) = 0);

      (* eltIsSquare & eltIsPower *)
      (case Nf.eltIsSquare (kCbrt2, sqVal) of
         NONE => Expect.fail "eltIsSquare-cbrt2-sq"
       | SOME s => Expect.that ("eltIsSquare-cbrt2-sq-check", Nf.eltMul (kCbrt2, s, s) = sqVal));
      Expect.that ("eltIsSquare-m1-in-cbrt2-NONE",
        Nf.eltIsSquare (kCbrt2, mOneC) = NONE);
      Expect.that ("eltIsSquare-theta-in-cbrt2-NONE",
        Nf.eltIsSquare (kCbrt2, thC) = NONE);
      (case Nf.eltIsSquare (kCbrt2, Nf.zero kCbrt2) of
         NONE => Expect.fail "eltIsSquare-zero"
       | SOME s => Expect.that ("eltIsSquare-zero-val", s = Nf.zero kCbrt2));

      (case Nf.eltIsPower (kCbrt2, cbVal, 3) of
         NONE => Expect.fail "eltIsPower-cbrt2-cube"
       | SOME r => Expect.that ("eltIsPower-cbrt2-cube-check", Nf.eltPow (kCbrt2, r, z 3) = cbVal));
      (case Nf.eltIsPower (kCbrt2, mEightC, 3) of
         NONE => Expect.fail "eltIsPower-m8-cube"
       | SOME r => Expect.that ("eltIsPower-m8-cube-check", Nf.eltPow (kCbrt2, r, z 3) = mEightC));
      Expect.that ("eltIsPower-3-in-cbrt2-NONE",
        Nf.eltIsPower (kCbrt2, algInt (kCbrt2, [3]), 3) = NONE);
      (case Nf.eltIsPower (kZeta5, pow5Val, 5) of
         NONE => Expect.fail "eltIsPower-zeta5-5th"
       | SOME r => Expect.that ("eltIsPower-zeta5-5th-check", Nf.eltPow (kZeta5, r, z 5) = pow5Val));
      Expect.that ("eltIsPower-2-in-zeta5-5th-NONE",
        Nf.eltIsPower (kZeta5, twoZ5, 5) = NONE)
    end

  fun testValuationsAndModPr () =
    let
      val kSqrtM5 = Nf.init {poly = pSqrtM5, prec = 128, partialMaxOrder = false}
      val kCbrt2 = Nf.init {poly = pCbrt2, prec = 128, partialMaxOrder = false}
      val kZeta5 = Nf.init {poly = pZeta5, prec = 128, partialMaxOrder = false}

      (* Primes in Q(sqrt(-5)) above 2, 3, 5:
         p=2 ramified: (2, 1 + sqrt(-5)), antiUniformizer = 1 + sqrt(-5)
         p=3 split: pr3a = (3, sqrt(-5) - 1), pr3b = (3, sqrt(-5) + 1)
         p=5 ramified: (5, sqrt(-5)) *)
      val thM5 = algInt (kSqrtM5, [0, 1])
      val pr2M5 : Nf.prime_ideal = {
        p = z 2,
        gen = algInt (kSqrtM5, [1, 1]),
        e = 2,
        f = 1,
        antiUniformizer = algInt (kSqrtM5, [1, 1])
      }
      val pr3aM5 : Nf.prime_ideal = {
        p = z 3,
        gen = algInt (kSqrtM5, [~1, 1]),
        e = 1,
        f = 1,
        antiUniformizer = algInt (kSqrtM5, [1, 1]) (* (sqrt(-5)+1)(sqrt(-5)-1) = -6 = 0 mod 3 *)
      }
      val pr3bM5 : Nf.prime_ideal = {
        p = z 3,
        gen = algInt (kSqrtM5, [1, 1]),
        e = 1,
        f = 1,
        antiUniformizer = algInt (kSqrtM5, [~1, 1])
      }
      val pr5M5 : Nf.prime_ideal = {
        p = z 5,
        gen = thM5,
        e = 2,
        f = 1,
        antiUniformizer = thM5
      }

      (* Primes in Q(cbrt(2)):
         p=2 totally ramified: (2, cbrt(2)), e=3, f=1, antiUniformizer = cbrt(2)^2
         p=3 totally ramified: (3, cbrt(2) + 1), e=3, f=1, antiUniformizer = (cbrt(2)+1)^2
         p=5 splits: (5, cbrt(2) - 3) (e=1, f=1) and (5, cbrt(2)^2 + 3 cbrt(2) + 4) (e=1, f=2) *)
      val pr2C3 : Nf.prime_ideal = {
        p = z 2,
        gen = algInt (kCbrt2, [0, 1]),
        e = 3,
        f = 1,
        antiUniformizer = algInt (kCbrt2, [0, 0, 1])
      }
      val pr3C3 : Nf.prime_ideal = {
        p = z 3,
        gen = algInt (kCbrt2, [1, 1]),
        e = 3,
        f = 1,
        antiUniformizer = algInt (kCbrt2, [1, 2, 1])
      }
      val pr5C3Deg1 : Nf.prime_ideal = {
        p = z 5,
        gen = algInt (kCbrt2, [~3, 1]),
        e = 1,
        f = 1,
        antiUniformizer = algInt (kCbrt2, [4, 3, 1])
      }
      val pr5C3Deg2 : Nf.prime_ideal = {
        p = z 5,
        gen = algInt (kCbrt2, [4, 3, 1]),
        e = 1,
        f = 2,
        antiUniformizer = algInt (kCbrt2, [~3, 1])
      }

      (* Inert prime p=2 in Q(zeta_5): e=1, f=4 *)
      val pr2Z5 : Nf.prime_ideal = {
        p = z 2,
        gen = algInt (kZeta5, [2]),
        e = 1,
        f = 4,
        antiUniformizer = Nf.one kZeta5
      }

      (* Fractional element with p | den *)
      val frac6 = Nf.algToBasis (kSqrtM5, ratPoly [q (1, 6), q (1, 2)]) (* (1 + 3 sqrt(-5)) / 6 *)
      (* 1 + 3 sqrt(-5): norm = 1 + 45 = 46 = 2 * 23 -> v_pr2(1 + 3 sqrt(-5)) = 1, v_pr2(6) = 2 -> v_pr2(frac6) = -1 *)
      (* at pr3a: 1 + 3 sqrt(-5) == 1 mod 3 -> v = 0, v(6) = 1 -> v = -1 *)
      val frac5 = Nf.algToBasis (kCbrt2, ratPoly [q (0, 1), q (1, 5)]) (* cbrt(2) / 5 *)

      (* modpr tests *)
      val mp3a = Nf.modPrInit (kSqrtM5, pr3aM5)
      val mp5Deg2 = Nf.modPrInit (kCbrt2, pr5C3Deg2)
      val mp2Z5 = Nf.modPrInit (kZeta5, pr2Z5)

      val e1 = algInt (kCbrt2, [2, 1, 3])
      val e2 = algInt (kCbrt2, [~1, 4, 2])
      val fe1 = Nf.modPr (kCbrt2, e1, mp5Deg2)
      val fe2 = Nf.modPr (kCbrt2, e2, mp5Deg2)
      val lift1 = Nf.modPrLift (kCbrt2, fe1, mp5Deg2)
      val mulMod = Nf.eltMulModPr (kCbrt2, e1, e2, mp5Deg2)
      val divMod = Nf.eltDivModPr (kCbrt2, e1, e2, mp5Deg2)
      val powMod = Nf.eltPowModPr (kCbrt2, e1, z 24, mp5Deg2) (* p^f - 1 = 24 *)

      (* kerModPr & solveModPr over F_{5^2} *)
      val cZero = Nf.zero kCbrt2
      val cOne = Nf.one kCbrt2
      val cTwo = algInt (kCbrt2, [2])
      val thC = algInt (kCbrt2, [0, 1])
      (* Matrix [[1, th], [2, 2*th]] mod pr5C3Deg2 has rank 1 *)
      val matSing = Vector.fromList
        [Vector.fromList [cOne, thC],
         Vector.fromList [cTwo, Nf.eltMul (kCbrt2, cTwo, thC)]]
      val ker = Nf.kerModPr (kCbrt2, matSing, mp5Deg2)
      val rhsOk = Vector.fromList [algInt (kCbrt2, [3, 1]), algInt (kCbrt2, [6, 2])]
      val rhsBad = Vector.fromList [cOne, cOne]
      val solOk = Nf.solveModPr (kCbrt2, matSing, rhsOk, mp5Deg2)
      val solBad = Nf.solveModPr (kCbrt2, matSing, rhsBad, mp5Deg2)

      (* factorPolyMod: y^4 - 1 over F_{5^2} splits completely into 4 linear factors! *)
      val polyCtx = #ring (Nf.fieldCtx kCbrt2)
      val pY4M1 = polyFromList (polyCtx,
        [Nf.eltSub (kCbrt2, cZero, cOne), cZero, cZero, cZero, cOne])
      val fMod = Nf.factorPolyMod (kCbrt2, pY4M1, pr5C3Deg2)
      val pOne = polyFromList (polyCtx, [cOne])
      val reconMod = List.foldl (fn ((fac, mult), acc) =>
        let
          fun powP (0, pAcc) = pAcc
            | powP (m, pAcc) = powP (m - 1, polyMul (polyCtx, pAcc, fac))
        in
          polyMul (polyCtx, acc, powP (mult, pOne))
        end) pOne fMod

      fun polyAllZeroModPr (p : Nf.elt PolyCtx.poly, mp : Nf.modpr) : bool =
        List.all (fn c => FiniteField.isZero (Nf.modPr (kCbrt2, c, mp))) (vecToList p)

      (* Also factorPolyMod on f=4 (p=2 in Q(zeta_5)): y^2 + y + 1 splits over F_{2^4} = F_{16}! *)
      val z5Ctx = #ring (Nf.fieldCtx kZeta5)
      val z5One = Nf.one kZeta5
      val pY2Y1 = polyFromList (z5Ctx, [z5One, z5One, z5One])
      val fModZ5 = Nf.factorPolyMod (kZeta5, pY2Y1, pr2Z5)
    in
      (* Valuations *)
      Expect.that ("eltVal-zero-NONE", Nf.eltVal (kSqrtM5, Nf.zero kSqrtM5, pr2M5) = NONE);
      Expect.that ("eltVal-M5-2-at-pr2", Nf.eltVal (kSqrtM5, algInt (kSqrtM5, [2]), pr2M5) = SOME 2);
      Expect.that ("eltVal-M5-gen-at-pr2", Nf.eltVal (kSqrtM5, #gen pr2M5, pr2M5) = SOME 1);
      Expect.that ("eltVal-M5-gen-at-pr3a", Nf.eltVal (kSqrtM5, #gen pr3aM5, pr3aM5) = SOME 1);
      Expect.that ("eltVal-M5-gen3b-at-pr3a", Nf.eltVal (kSqrtM5, #gen pr3bM5, pr3aM5) = SOME 0);
      Expect.that ("eltVal-M5-5-at-pr5", Nf.eltVal (kSqrtM5, algInt (kSqrtM5, [5]), pr5M5) = SOME 2);
      Expect.that ("eltVal-M5-theta-at-pr5", Nf.eltVal (kSqrtM5, thM5, pr5M5) = SOME 1);
      Expect.that ("eltVal-M5-frac-at-pr2", Nf.eltVal (kSqrtM5, frac6, pr2M5) = SOME ~1);
      Expect.that ("eltVal-M5-frac-at-pr3a", Nf.eltVal (kSqrtM5, frac6, pr3aM5) = SOME ~1);

      Expect.that ("eltVal-C3-2-at-pr2", Nf.eltVal (kCbrt2, algInt (kCbrt2, [2]), pr2C3) = SOME 3);
      Expect.that ("eltVal-C3-3-at-pr3", Nf.eltVal (kCbrt2, algInt (kCbrt2, [3]), pr3C3) = SOME 3);
      Expect.that ("eltVal-C3-gen5-1-at-pr5-deg1", Nf.eltVal (kCbrt2, #gen pr5C3Deg1, pr5C3Deg1) = SOME 2);
      Expect.that ("eltVal-C3-unif5-1-at-pr5-deg1", Nf.eltVal (kCbrt2, algInt (kCbrt2, [2, 1]), pr5C3Deg1) = SOME 1);
      Expect.that ("eltVal-C3-gen5-2-at-pr5-deg2", Nf.eltVal (kCbrt2, #gen pr5C3Deg2, pr5C3Deg2) = SOME 1);
      Expect.that ("eltVal-C3-frac5-at-pr5-deg1", Nf.eltVal (kCbrt2, frac5, pr5C3Deg1) = SOME ~1);
      Expect.that ("eltVal-Z5-2-at-pr2-inert", Nf.eltVal (kZeta5, algInt (kZeta5, [2]), pr2Z5) = SOME 1);

      (* modPr arithmetic *)
      Expect.that ("modPr-gen-zero", FiniteField.isZero (Nf.modPr (kSqrtM5, #gen pr3aM5, mp3a)));
      Expect.that ("modPr-lift-roundtrip",
        Nf.modPr (kCbrt2, lift1, mp5Deg2) = fe1);
      Expect.that ("modPr-eltMulModPr",
        Nf.modPr (kCbrt2, mulMod, mp5Deg2) =
        Nf.modPr (kCbrt2, Nf.eltMul (kCbrt2, e1, e2), mp5Deg2));
      Expect.that ("modPr-eltDivModPr",
        Nf.modPr (kCbrt2, Nf.eltMul (kCbrt2, divMod, e2), mp5Deg2) = fe1);
      Expect.that ("modPr-FLT-F25",
        Nf.modPr (kCbrt2, powMod, mp5Deg2) = Nf.modPr (kCbrt2, cOne, mp5Deg2));
      Expect.that ("modPr-F16-FLT",
        Nf.modPr (kZeta5,
          Nf.eltPowModPr (kZeta5, algInt (kZeta5, [1, 1]), z 15, mp2Z5), mp2Z5) =
        Nf.modPr (kZeta5, Nf.one kZeta5, mp2Z5));

      (* kerModPr & solveModPr: ker is returned as row-major n x nullity matrix *)
      Expect.eq Int.toString ("kerModPr-rows", 2, fn () => Vector.length ker);
      Expect.that ("kerModPr-cols-1",
        Vector.length ker = 2 andalso Vector.length (Vector.sub (ker, 0)) = 1 andalso
        Vector.length (Vector.sub (ker, 1)) = 1);
      Expect.that ("kerModPr-valid",
        if Vector.length ker <> 2 orelse Vector.length (Vector.sub (ker, 0)) <> 1 then false
        else
          let
            val v0 = Vector.sub (Vector.sub (ker, 0), 0)
            val v1 = Vector.sub (Vector.sub (ker, 1), 0)
            val r0 = Nf.eltAdd (kCbrt2, v0, Nf.eltMul (kCbrt2, thC, v1))
          in
            (not (FiniteField.isZero (Nf.modPr (kCbrt2, v0, mp5Deg2))) orelse
             not (FiniteField.isZero (Nf.modPr (kCbrt2, v1, mp5Deg2)))) andalso
            FiniteField.isZero (Nf.modPr (kCbrt2, r0, mp5Deg2))
          end);
      (* 2 x 3 rank-1 matrix over F_{5^2} -> 3 x 2 kernel *)
      let
        val mat2x3 = Vector.fromList
          [Vector.fromList [cOne, thC, cTwo],
           Vector.fromList [cTwo, Nf.eltMul (kCbrt2, cTwo, thC), algInt (kCbrt2, [4])]]
        val ker2x3 = Nf.kerModPr (kCbrt2, mat2x3, mp5Deg2)
      in
        Expect.eq Int.toString ("kerModPr-2x3-rows", 3, fn () => Vector.length ker2x3);
        Expect.that ("kerModPr-2x3-cols-2",
          Vector.length ker2x3 = 3 andalso
          List.all (fn r => Vector.length r = 2) (vecToList ker2x3));
        Expect.that ("kerModPr-2x3-valid",
          List.all (fn col =>
            let
              val x0 = Vector.sub (Vector.sub (ker2x3, 0), col)
              val x1 = Vector.sub (Vector.sub (ker2x3, 1), col)
              val x2 = Vector.sub (Vector.sub (ker2x3, 2), col)
              val dot = Nf.eltAdd (kCbrt2, x0,
                Nf.eltAdd (kCbrt2, Nf.eltMul (kCbrt2, thC, x1), Nf.eltMul (kCbrt2, cTwo, x2)))
            in
              FiniteField.isZero (Nf.modPr (kCbrt2, dot, mp5Deg2))
            end) [0, 1])
      end;
      (case solOk of
         NONE => Expect.fail "solveModPr-ok"
       | SOME v =>
           if Vector.length v <> 2 then
             Expect.fail ("solveModPr-ok-len=" ^ Int.toString (Vector.length v))
           else
             let
               val v0 = Vector.sub (v, 0)
               val v1 = Vector.sub (v, 1)
               val lhs0 = Nf.eltAdd (kCbrt2, v0, Nf.eltMul (kCbrt2, thC, v1))
               val diff0 = Nf.eltSub (kCbrt2, lhs0, Vector.sub (rhsOk, 0))
             in
               Expect.that ("solveModPr-ok-valid", FiniteField.isZero (Nf.modPr (kCbrt2, diff0, mp5Deg2)))
             end);
      Expect.that ("solveModPr-inconsistent-NONE", solBad = NONE);

      (* factorPolyMod *)
      Expect.eq Int.toString ("factorPolyMod-y4m1-4-linear", 4, fn () => List.length fMod);
      Expect.that ("factorPolyMod-y4m1-recon",
        polyAllZeroModPr (polySub (polyCtx, pY4M1, reconMod), mp5Deg2));
      Expect.eq Int.toString ("factorPolyMod-y2y1-F16-2-linear", 2, fn () => List.length fModZ5)
    end

  (* ---- 3. Local arithmetic: hilbert, isLocalPower, reciprocity ---- *)
  fun testLocalArithmetic () =
    let
      val kI = Nf.init {poly = pI, prec = 128, partialMaxOrder = false}
      val kSqrt2 = Nf.init {poly = pSqrt2, prec = 128, partialMaxOrder = false}
      val kCbrt2 = Nf.init {poly = pCbrt2, prec = 128, partialMaxOrder = false}
      val kZeta8 = Nf.init {poly = pZeta8, prec = 128, partialMaxOrder = false}

      (* Primes for Q(i) *)
      val iElt = algInt (kI, [0, 1])
      val pr2I : Nf.prime_ideal = {
        p = z 2, gen = algInt (kI, [1, 1]), e = 2, f = 1, antiUniformizer = algInt (kI, [1, 1])
      }
      val pr3I : Nf.prime_ideal = {
        p = z 3, gen = algInt (kI, [3]), e = 1, f = 2, antiUniformizer = Nf.one kI
      }
      val pr5aI : Nf.prime_ideal = {
        p = z 5, gen = algInt (kI, [~2, 1]), e = 1, f = 1, antiUniformizer = algInt (kI, [2, 1])
      }
      val pr5bI : Nf.prime_ideal = {
        p = z 5, gen = algInt (kI, [2, 1]), e = 1, f = 1, antiUniformizer = algInt (kI, [~2, 1])
      }

      (* Primes for Q(sqrt(2)) *)
      val s2Elt = algInt (kSqrt2, [0, 1])
      val pr2S2 : Nf.prime_ideal = {
        p = z 2, gen = s2Elt, e = 2, f = 1, antiUniformizer = s2Elt
      }
      val pr3S2 : Nf.prime_ideal = {
        p = z 3, gen = algInt (kSqrt2, [3]), e = 1, f = 2, antiUniformizer = Nf.one kSqrt2
      }
      val pr7aS2 : Nf.prime_ideal = {
        p = z 7, gen = algInt (kSqrt2, [~3, 1]), e = 1, f = 1, antiUniformizer = algInt (kSqrt2, [3, 1])
      }
      val pr7bS2 : Nf.prime_ideal = {
        p = z 7, gen = algInt (kSqrt2, [3, 1]), e = 1, f = 1, antiUniformizer = algInt (kSqrt2, [~3, 1])
      }

      (* Primes for Q(zeta_8) *)
      val z8Elt = algInt (kZeta8, [0, 1])
      val z8M1 = algInt (kZeta8, [~1, 1])
      (* (zeta_8 - 1)^3 = zeta_8^3 - 3 zeta_8^2 + 3 zeta_8 - 1 *)
      val pr2Z8 : Nf.prime_ideal = {
        p = z 2,
        gen = z8M1,
        e = 4,
        f = 1,
        antiUniformizer = Nf.eltPow (kZeta8, z8M1, z 3)
      }
      val pr3aZ8 : Nf.prime_ideal = {
        p = z 3,
        gen = algInt (kZeta8, [~1, ~1, 1]), (* x^2 - x - 1 *)
        e = 1,
        f = 2,
        antiUniformizer = algInt (kZeta8, [~1, 1, 1]) (* x^2 + x - 1 *)
      }
      val pr3bZ8 : Nf.prime_ideal = {
        p = z 3,
        gen = algInt (kZeta8, [~1, 1, 1]),
        e = 1,
        f = 2,
        antiUniformizer = algInt (kZeta8, [~1, ~1, 1])
      }

      (* Prime 5 in Q(cbrt(2)) *)
      val pr5C3Deg1 : Nf.prime_ideal = {
        p = z 5,
        gen = algInt (kCbrt2, [~3, 1]),
        e = 1,
        f = 1,
        antiUniformizer = algInt (kCbrt2, [4, 3, 1])
      }

      val m1I = algInt (kI, [~1])
      val twoI = algInt (kI, [2])
      val onePlusI = algInt (kI, [1, 1])
      val onePlus2I = algInt (kI, [1, 2])
      val threeI = algInt (kI, [3])

      val m1S2 = algInt (kSqrt2, [~1])
      val uS2 = algInt (kSqrt2, [1, 1]) (* 1 + sqrt(2) *)
      val uConjS2 = algInt (kSqrt2, [1, ~1]) (* 1 - sqrt(2) *)
      val threeS2 = algInt (kSqrt2, [3])
      val sevenS2 = algInt (kSqrt2, [7])

      val m1Z8 = algInt (kZeta8, [~1])
      val iZ8 = algInt (kZeta8, [0, 0, 1]) (* zeta_8^2 = i *)
      val s2Z8 = algInt (kZeta8, [0, 1, 0, ~1]) (* zeta_8 - zeta_8^3 = sqrt(2) *)
      val threeZ8 = algInt (kZeta8, [3])
    in
      (* Infinite places *)
      Expect.eq Int.toString ("hilbert-cbrt2-inf-m1-m1", ~1,
        fn () => Nf.hilbert (kCbrt2, algInt (kCbrt2, [~1]), algInt (kCbrt2, [~1]), NONE));
      Expect.eq Int.toString ("hilbert-cbrt2-inf-theta-m1", 1,
        fn () => Nf.hilbert (kCbrt2, algInt (kCbrt2, [0, 1]), algInt (kCbrt2, [~1]), NONE));
      (* Product over all real places of Q(sqrt(2)) for (sqrt(2), -1): (+1)*(-1) = -1 *)
      Expect.eq Int.toString ("hilbert-sqrt2-inf-1-1", 1,
        fn () => Nf.hilbert (kSqrt2, Nf.one kSqrt2, Nf.one kSqrt2, NONE));
      Expect.eq Int.toString ("hilbert-sqrt2-inf-3-7", 1,
        fn () => Nf.hilbert (kSqrt2, threeS2, sevenS2, NONE));
      Expect.eq Int.toString ("hilbert-sqrt2-inf-m1-m1", 1,
        fn () => Nf.hilbert (kSqrt2, m1S2, m1S2, NONE));
      Expect.eq Int.toString ("hilbert-sqrt2-inf-1ps2-1ms2", 1,
        fn () => Nf.hilbert (kSqrt2, uS2, uConjS2, NONE));
      Expect.eq Int.toString ("hilbert-sqrt2-inf-s2-m1", ~1,
        fn () => Nf.hilbert (kSqrt2, s2Elt, m1S2, NONE));

      (* Tame odd primes: symmetry, Steinberg, bimultiplicativity *)
      Expect.eq Int.toString ("hilbert-steinberg-pr3I", 1,
        fn () => Nf.hilbert (kI, twoI, Nf.eltSub (kI, Nf.one kI, twoI), SOME pr3I));
      Expect.eq Int.toString ("hilbert-sym-pr5aI",
        Nf.hilbert (kI, onePlusI, threeI, SOME pr5aI),
        fn () => Nf.hilbert (kI, threeI, onePlusI, SOME pr5aI));
      Expect.eq Int.toString ("hilbert-bimult-pr5aI",
        Nf.hilbert (kI, Nf.eltMul (kI, onePlusI, threeI), onePlus2I, SOME pr5aI),
        fn () => Nf.hilbert (kI, onePlusI, onePlus2I, SOME pr5aI) *
                 Nf.hilbert (kI, threeI, onePlus2I, SOME pr5aI));

      (* Wild p=2 in Q(i) and reciprocity:
         a = 1 + i, b = 1 + 2i (only supported at pr2I and pr5bI? N(1+2i) = 5 = (1+2i)(1-2i) -> pr5aI = (5, i-2) divides 1+2i? Wait: at pr5aI, i == 2 mod pr5aI so 1+2i == 5 == 0 mod pr5aI! Thus 1+2i is a uniformizer at pr5aI and unit at pr5bI!) *)
      Expect.eq Int.toString ("hilbert-Qi-recip-1pi-1p2i", 1,
        fn () => Nf.hilbert (kI, onePlusI, onePlus2I, SOME pr2I) *
                 Nf.hilbert (kI, onePlusI, onePlus2I, SOME pr5aI));
      Expect.eq Int.toString ("hilbert-Qi-recip-i-1p2i", 1,
        fn () => Nf.hilbert (kI, iElt, onePlus2I, SOME pr2I) *
                 Nf.hilbert (kI, iElt, onePlus2I, SOME pr5aI));
      Expect.eq Int.toString ("hilbert-Qi-recip-2-3", 1,
        fn () => Nf.hilbert (kI, twoI, threeI, SOME pr2I) *
                 Nf.hilbert (kI, twoI, threeI, SOME pr3I));
      let
        val fiveI = algInt (kI, [5])
        val h5 = Nf.hilbert (kI, fiveI, onePlusI, SOME pr2I)
        val hPi = Nf.hilbert (kI, onePlusI, onePlusI, SOME pr2I)
        val hProd = Nf.hilbert (kI, Nf.eltMul (kI, fiveI, onePlusI), onePlusI, SOME pr2I)
      in
        Expect.eq Int.toString ("hilbert-Qi-pr2-oddval-mult", hProd, fn () => h5 * hPi)
      end;
      (* Q(sqrt(2), sqrt(5)): x^4 - 14x^2 + 9, level-2e bit on odd-valuation elements *)
      let
        val p25 = intPoly [9, 0, ~14, 0, 1]
        val k25 = Nf.init {poly = p25, prec = 128, partialMaxOrder = false}
        (* theta = sqrt(2) + sqrt(5) => sqrt(2) = (theta^3 - 11*theta)/6, w = (6 + 17*theta - theta^3)/12 *)
        val pi25 = Nf.algToBasis (k25, ratPoly [R.zero, q (~11, 6), R.zero, q (1, 6)])
        val w25 = Nf.algToBasis (k25, ratPoly [q (1, 2), q (17, 12), R.zero, q (~1, 12)])
        val onePlus4w = Nf.eltAdd (k25, Nf.one k25, Nf.eltMul (k25, algInt (k25, [4]), w25))
        val pr2_25 : Nf.prime_ideal = {
          p = z 2, gen = pi25, e = 2, f = 2, antiUniformizer = pi25
        }
        val hPiPi = Nf.hilbert (k25, pi25, pi25, SOME pr2_25)
        val h1p4wPi = Nf.hilbert (k25, onePlus4w, pi25, SOME pr2_25)
        val hBothPi = Nf.hilbert (k25, Nf.eltMul (k25, pi25, onePlus4w), pi25, SOME pr2_25)
      in
        Expect.eq Int.toString ("hilbert-Q25-pr2-level2e-val", ~1, fn () => hBothPi);
        Expect.eq Int.toString ("hilbert-Q25-pr2-level2e-mult", hBothPi, fn () => hPiPi * h1p4wPi)
      end;

      (* Wild p=2 in Q(sqrt(2)) and reciprocity with real places *)
      Expect.eq Int.toString ("hilbert-S2-recip-s2-m1", 1,
        fn () => Nf.hilbert (kSqrt2, s2Elt, m1S2, NONE) *
                 Nf.hilbert (kSqrt2, s2Elt, m1S2, SOME pr2S2));
      Expect.eq Int.toString ("hilbert-S2-recip-u-m1", 1,
        fn () => Nf.hilbert (kSqrt2, uS2, m1S2, NONE) *
                 Nf.hilbert (kSqrt2, uS2, m1S2, SOME pr2S2));
      let
        val hInf = Nf.hilbert (kSqrt2, threeS2, sevenS2, NONE)
        val h2 = Nf.hilbert (kSqrt2, threeS2, sevenS2, SOME pr2S2)
        val h3 = Nf.hilbert (kSqrt2, threeS2, sevenS2, SOME pr3S2)
        val h7a = Nf.hilbert (kSqrt2, threeS2, sevenS2, SOME pr7aS2)
        val h7b = Nf.hilbert (kSqrt2, threeS2, sevenS2, SOME pr7bS2)
        val prod = hInf * h2 * h3 * h7a * h7b
      in
        Expect.eq Int.toString ("hilbert-S2-recip-3-7: inf=" ^ Int.toString hInf ^
          " p2=" ^ Int.toString h2 ^ " p3=" ^ Int.toString h3 ^
          " p7a=" ^ Int.toString h7a ^ " p7b=" ^ Int.toString h7b,
          1, fn () => prod)
      end;

      (* Wild p=2 in Q(zeta_8) and reciprocity *)
      Expect.eq Int.toString ("hilbert-Z8-recip-z8-3", 1,
        fn () => Nf.hilbert (kZeta8, z8Elt, threeZ8, SOME pr2Z8) *
                 Nf.hilbert (kZeta8, z8Elt, threeZ8, SOME pr3aZ8) *
                 Nf.hilbert (kZeta8, z8Elt, threeZ8, SOME pr3bZ8));
      Expect.eq Int.toString ("hilbert-Z8-m1-s2-pr2", 1,
        fn () => Nf.hilbert (kZeta8, m1Z8, s2Z8, SOME pr2Z8));
      Expect.eq Int.toString ("hilbert-Z8-i-1pz8m1-recip", 1,
        fn () => Nf.hilbert (kZeta8, iZ8, z8M1, SOME pr2Z8));

      (* isLocalPower: odd primes and wild p=2 (2^r-th powers) *)
      (* In Q(i) mod pr5aI (N=5): 2 is non-square, -1 = 2^2 is square, 2 is not 4th power *)
      Expect.that ("isLocalPower-pr5aI-m1-sq", Nf.isLocalPower (kI, pr5aI, m1I, 2));
      Expect.that ("isLocalPower-pr5aI-2-nonsq", not (Nf.isLocalPower (kI, pr5aI, twoI, 2)));
      Expect.that ("isLocalPower-pr5aI-1-4th", Nf.isLocalPower (kI, pr5aI, Nf.one kI, 4));
      (* In Q(cbrt(2)) mod pr5C3Deg1 (N=5): gcd(3, 4) = 1 so every unit is a cube! *)
      Expect.that ("isLocalPower-pr5C3-2-cube", Nf.isLocalPower (kCbrt2, pr5C3Deg1, algInt (kCbrt2, [2]), 3));
      Expect.that ("isLocalPower-pr5C3-gen-not-cube",
        not (Nf.isLocalPower (kCbrt2, pr5C3Deg1, #gen pr5C3Deg1, 3)));
      (* Wild p=2 in Q(i): -1 = i^2 IS a square, i is NOT a square, 9 is a square, 5 is NOT a square *)
      Expect.that ("isLocalPower-pr2I-m1-sq", Nf.isLocalPower (kI, pr2I, m1I, 2));
      Expect.that ("isLocalPower-pr2I-i-nonsq", not (Nf.isLocalPower (kI, pr2I, iElt, 2)));
      Expect.that ("isLocalPower-pr2I-9-sq", Nf.isLocalPower (kI, pr2I, algInt (kI, [9]), 2));
      Expect.that ("isLocalPower-pr2I-5-nonsq", not (Nf.isLocalPower (kI, pr2I, algInt (kI, [5]), 2)));
      (* Wild p=2 in Q(zeta_8): zeta_2 = -1 IS a 4th power (since zeta_8 in K)!
         And 1 + 2^5 = 33 is an 8th power at pr2Z8! *)
      Expect.that ("isLocalPower-pr2Z8-m1-4th", Nf.isLocalPower (kZeta8, pr2Z8, m1Z8, 4));
      Expect.that ("isLocalPower-pr2Z8-m1-not-8th", not (Nf.isLocalPower (kZeta8, pr2Z8, m1Z8, 8)));
      Expect.that ("isLocalPower-pr2Z8-33-8th", Nf.isLocalPower (kZeta8, pr2Z8, algInt (kZeta8, [33]), 8));
      Expect.that ("isLocalPower-pr2Z8-gen-not-sq", not (Nf.isLocalPower (kZeta8, pr2Z8, z8M1, 2)));
      (* Fractional element square *)
      Expect.that ("isLocalPower-pr2S2-frac-sq",
        Nf.isLocalPower (kSqrt2, pr2S2, Nf.algToBasis (kSqrt2, ratPoly [q (1, 2)]), 2));
      (* Critical-level p^r branching when (p-1) | e in Q(sqrt(2)) at pr2 *)
      Expect.that ("isLocalPower-pr2S2-u4-4th",
        Nf.isLocalPower (kSqrt2, pr2S2, Nf.eltPow (kSqrt2, uS2, z 4), 4));
      Expect.that ("isLocalPower-pr2S2-u8-8th",
        Nf.isLocalPower (kSqrt2, pr2S2, Nf.eltPow (kSqrt2, uS2, z 8), 8));
      Expect.that ("isLocalPower-pr2S2-u2-not-4th",
        not (Nf.isLocalPower (kSqrt2, pr2S2, Nf.eltPow (kSqrt2, uS2, z 2), 4)))
    end

  (* ---- 4. Polynomials, subfields, Galois & Diophantine ---- *)
  fun testPolyGaloisSubfields () =
    let
      val kSqrt2 = Nf.init {poly = pSqrt2, prec = 128, partialMaxOrder = false}
      val kSqrt3 = Nf.init {poly = pSqrt3, prec = 128, partialMaxOrder = false}
      val kI = Nf.init {poly = pI, prec = 128, partialMaxOrder = false}
      val kZeta3 = Nf.init {poly = pZeta3, prec = 128, partialMaxOrder = false}
      val kCbrt2 = Nf.init {poly = pCbrt2, prec = 128, partialMaxOrder = false}
      val kZeta5 = Nf.init {poly = pZeta5, prec = 128, partialMaxOrder = false}
      val kZeta8 = Nf.init {poly = pZeta8, prec = 128, partialMaxOrder = false}
      val k23 = Nf.init {poly = pSqrt2Sqrt3, prec = 128, partialMaxOrder = false}
      val kD4 = Nf.init {poly = pD4, prec = 128, partialMaxOrder = false}
      val kDed = Nf.init {poly = pDedekind, prec = 128, partialMaxOrder = false}

      (* factorPoly over Q(sqrt(2)) *)
      val s2Ctx = #ring (Nf.fieldCtx kSqrt2)
      val s2 = algInt (kSqrt2, [0, 1])
      val s2One = Nf.one kSqrt2
      val s2Two = algInt (kSqrt2, [2])
      val s2Three = algInt (kSqrt2, [3])
      (* f = (2 y - sqrt(2))^2 * (3 y^2 + sqrt(2) y + 1) *)
      val lin = polyFromList (s2Ctx, [Nf.eltSub (kSqrt2, Nf.zero kSqrt2, s2), s2Two])
      val quad = polyFromList (s2Ctx, [s2One, s2, s2Three])
      val fPoly = polyMul (s2Ctx, polyMul (s2Ctx, lin, lin), quad)
      val (lc, facs) = Nf.factorPoly (kSqrt2, fPoly)
      val s2PolyOne = polyFromList (s2Ctx, [s2One])
      val recon = List.foldl (fn ((fac, mult), acc) =>
        let
          fun powP (0, pAcc) = pAcc
            | powP (m, pAcc) = powP (m - 1, polyMul (s2Ctx, pAcc, fac))
        in
          polyMul (s2Ctx, acc, powP (mult, s2PolyOne))
        end) (polyFromList (s2Ctx, [lc])) facs

      (* factorPoly of y^5 - 1 over Q(zeta_5) *)
      val z5Ctx = #ring (Nf.fieldCtx kZeta5)
      val z5Zero = Nf.zero kZeta5
      val z5One = Nf.one kZeta5
      val y5M1 = polyFromList (z5Ctx,
        [Nf.eltSub (kZeta5, z5Zero, z5One), z5Zero, z5Zero, z5Zero, z5Zero, z5One])
      val (_, facsZ5) = Nf.factorPoly (kZeta5, y5M1)

      (* rootsPoly *)
      val rtsZ8 = Nf.rootsPoly (kZeta8, polyFromList (#ring (Nf.fieldCtx kZeta8),
        [Nf.one kZeta8, Nf.zero kZeta8, Nf.zero kZeta8, Nf.zero kZeta8, Nf.one kZeta8]))
      val rtsCbrt2 = Nf.rootsPoly (kCbrt2, polyFromList (#ring (Nf.fieldCtx kCbrt2),
        [algInt (kCbrt2, [~2]), Nf.zero kCbrt2, Nf.zero kCbrt2, Nf.one kCbrt2]))

      (* polSturm over Q(sqrt(2)): (y - 1)(y - sqrt(2)) *)
      val fSturm = polyMul (s2Ctx,
        polyFromList (s2Ctx, [Nf.eltSub (kSqrt2, Nf.zero kSqrt2, s2One), s2One]),
        polyFromList (s2Ctx, [Nf.eltSub (kSqrt2, Nf.zero kSqrt2, s2), s2One]))
      val stAll = Nf.polSturm (kSqrt2, fSturm, NONE)
      val stHalf = Nf.polSturm (kSqrt2, fSturm, SOME (R.zero, R.one))   (* (0, 1]: 1 is in at both, +/-sqrt(2) excluded *)
      val stMid = Nf.polSturm (kSqrt2, fSturm, SOME (R.one, q (3, 2))) (* (1, 3/2]: +sqrt(2) is in at 1 place, -sqrt(2) out *)
      val stNeg = Nf.polSturm (kSqrt2, fSturm, SOME (q (~2, 1), R.zero)) (* (-2, 0]: -sqrt(2) is in at 1 place *)

      (* rootsOf1 *)
      val (oZ5, gZ5) = Nf.rootsOf1 kZeta5
      val (oZ8, gZ8) = Nf.rootsOf1 kZeta8
      val (oZ3, gZ3) = Nf.rootsOf1 kZeta3
      val (oS2, gS2) = Nf.rootsOf1 kSqrt2
      val (oDed, _) = Nf.rootsOf1 kDed

      fun checkRootOf1 (tag : string, k : Nf.t, ord : int, gen : Nf.elt, expOrd : int) : unit =
        (Expect.eq Int.toString (tag ^ "-order", expOrd, fn () => ord);
         Expect.that (tag ^ "-pow-ord-is-1", Nf.eltPow (k, gen, z ord) = Nf.one k);
         Expect.that (tag ^ "-primitive",
           List.all (fn d =>
             if d < ord andalso ord mod d = 0 then Nf.eltPow (k, gen, z d) <> Nf.one k
             else true) (List.tabulate (ord, fn i => i + 1))))

      (* weilHeight *)
      val hZero = Nf.weilHeight 128 (kZeta5, Nf.zero kZeta5)
      val hZeta5 = Nf.weilHeight 128 (kZeta5, algInt (kZeta5, [0, 1]))
      val hZeta8 = Nf.weilHeight 128 (kZeta8, algInt (kZeta8, [0, 1]))
      val h35 = Nf.weilHeight 128 (kSqrt2, Nf.algToBasis (kSqrt2, ratPoly [q (3, 5)]))
      val hS2 = Nf.weilHeight 128 (kSqrt2, s2)
      val hU = Nf.weilHeight 128 (kSqrt2, algInt (kSqrt2, [1, 1]))
      val hU3 = Nf.weilHeight 128 (kSqrt2, Nf.eltPow (kSqrt2, algInt (kSqrt2, [1, 1]), z 3))

      (* isIsom, isIncl, compositum, splittingField *)
      val isomsZ8 = Nf.isIsom (kZeta8, Nf.init {poly = pZeta8Alt, prec = 128, partialMaxOrder = false})
      val inclS2Z8 = Nf.isIncl (kSqrt2, kZeta8)
      val inclIZ8 = Nf.isIncl (kI, kZeta8)
      val inclS3Z8 = Nf.isIncl (kSqrt3, kZeta8)
      val inclS2_23 = Nf.isIncl (kSqrt2, k23)
      val inclS3_23 = Nf.isIncl (kSqrt3, k23)
      val comp23 = Nf.compositum (pSqrt2, pSqrt3)
      val splitCbrt2 = Nf.splittingField (pCbrt2, NONE)
      val kSplitCbrt2 = Nf.init {poly = splitCbrt2, prec = 128, partialMaxOrder = false}
      val splitCtx = #ring (Nf.fieldCtx kSplitCbrt2)
      val rtsSplitCbrt2 = Nf.rootsPoly (kSplitCbrt2, polyFromList (splitCtx,
        [algInt (kSplitCbrt2, [~2]), Nf.zero kSplitCbrt2, Nf.zero kSplitCbrt2, Nf.one kSplitCbrt2]))

      (* subfields *)
      val subsZ8_2 = Nf.subfields (kZeta8, SOME 2)
      val subsZ8_all = Nf.subfields (kZeta8, NONE)
      val subsZ8_max = Nf.subfieldsMax kZeta8
      val subsZ8_cm = Nf.subfieldsCm kZeta8
      val subs23_2 = Nf.subfields (k23, SOME 2)
      val subs23_cm = Nf.subfieldsCm k23
      val subsS3_2 = Nf.subfields (kSplitCbrt2, SOME 2)
      val subsS3_3 = Nf.subfields (kSplitCbrt2, SOME 3)
      val subsS3_cm = Nf.subfieldsCm kSplitCbrt2
      val subsD4_2 = Nf.subfields (kD4, SOME 2)

      (* galoisConj & galoisApply *)
      val galZ5 = Nf.galoisConj kZeta5
      val gal23 = Nf.galoisConj k23
      val galCbrt2 = Nf.galoisConj kCbrt2
      val galD4 = Nf.galoisConj kD4

      (* bestApprNf *)
      val targetElt = Nf.fromCoords (Vector.fromList [q (2, 3), q (~1, 5), q (1, 2)])
      val targetBall = Vector.sub (Nf.eltEmbed 128 (kDed, targetElt), 0)
      val approx = Nf.bestApprNf 128 (kDed, targetBall, z 100)
    in
      (* factorPoly *)
      Expect.that ("factorPoly-recon", polyEq (s2Ctx, recon, fPoly));
      Expect.eq Int.toString ("factorPoly-num-factors", 2, fn () => List.length facs);
      Expect.that ("factorPoly-mults",
        List.exists (fn (fac, m) => polyDeg fac = 1 andalso m = 2) facs andalso
        List.exists (fn (fac, m) => polyDeg fac = 2 andalso m = 1) facs);
      Expect.eq Int.toString ("factorPoly-y5m1-5-linear", 5, fn () => List.length facsZ5);

      (* rootsPoly *)
      Expect.eq Int.toString ("rootsPoly-Z8-x4p1-4", 4, fn () => List.length rtsZ8);
      Expect.eq Int.toString ("rootsPoly-Cbrt2-x3m2-1", 1, fn () => List.length rtsCbrt2);
      Expect.that ("rootsPoly-Cbrt2-root-is-theta", hd rtsCbrt2 = algInt (kCbrt2, [0, 1]));

      (* polSturm *)
      Expect.that ("polSturm-all-2-2", stAll = Vector.fromList [2, 2]);
      Expect.that ("polSturm-half-(0,1]-1-1", stHalf = Vector.fromList [1, 1]);
      Expect.that ("polSturm-mid-(1,3/2]-1-0",
        stMid = Vector.fromList [1, 0] orelse stMid = Vector.fromList [0, 1]);
      Expect.that ("polSturm-neg-(-2,0]-1-0",
        stNeg = Vector.fromList [1, 0] orelse stNeg = Vector.fromList [0, 1]);

      (* rootsOf1 *)
      checkRootOf1 ("rootsOf1-Zeta5", kZeta5, oZ5, gZ5, 10);
      checkRootOf1 ("rootsOf1-Zeta8", kZeta8, oZ8, gZ8, 8);
      checkRootOf1 ("rootsOf1-Zeta3", kZeta3, oZ3, gZ3, 6);
      checkRootOf1 ("rootsOf1-Sqrt2", kSqrt2, oS2, gS2, 2);
      Expect.eq Int.toString ("rootsOf1-Dedekind", 2, fn () => oDed);

      (* weilHeight *)
      Expect.that ("weilHeight-zero", rbOverlapsZero hZero);
      Expect.that ("weilHeight-zeta5", rbOverlapsZero hZeta5);
      Expect.that ("weilHeight-zeta8", rbOverlapsZero hZeta8);
      Expect.that ("weilHeight-3/5=log5",
        let
          fun logFrac (a : int, b : int, terms : int) : R.t =
            let
              val u = q (a, b)
              val u2 = R.* (u, u)
              fun go (k, upow, acc) =
                if k >= terms then R.* (R.fromInt 2, acc)
                else go (k + 1, R.* (upow, u2), R.+ (acc, R.* (upow, q (1, 2 * k + 1))))
            in
              go (0, u, R.zero)
            end
          val ln2 = RB.fromRational 128 (logFrac (1, 3, 60))
          val ln54 = RB.fromRational 128 (logFrac (1, 9, 40))
          val ln5 = RB.add 128 (RB.mul 128 (RB.fromInt 2, ln2), ln54)
        in
          RB.overlaps (h35, ln5)
        end);
      Expect.that ("weilHeight-sqrt2=log2/2",
        let
          fun logFrac (a : int, b : int, terms : int) : R.t =
            let
              val u = q (a, b)
              val u2 = R.* (u, u)
              fun go (k, upow, acc) =
                if k >= terms then R.* (R.fromInt 2, acc)
                else go (k + 1, R.* (upow, u2), R.+ (acc, R.* (upow, q (1, 2 * k + 1))))
            in
              go (0, u, R.zero)
            end
          val ln2 = RB.fromRational 128 (logFrac (1, 3, 60))
        in
          RB.overlaps (hS2, RB.mul 128 (RB.fromRational 128 (q (1, 2)), ln2))
        end);
      Expect.that ("weilHeight-u^3=3*h(u)",
        RB.overlaps (hU3, RB.mul 128 (RB.fromInt 3, hU)));

      (* isIsom, isIncl, compositum, splittingField *)
      Expect.eq Int.toString ("isIsom-Z8-4-automs", 4, fn () => List.length isomsZ8);
      Expect.eq Int.toString ("isIncl-S2-Z8", 2, fn () => List.length inclS2Z8);
      Expect.eq Int.toString ("isIncl-I-Z8", 2, fn () => List.length inclIZ8);
      Expect.eq Int.toString ("isIncl-S3-Z8-none", 0, fn () => List.length inclS3Z8);
      Expect.eq Int.toString ("isIncl-S2-23", 2, fn () => List.length inclS2_23);
      Expect.eq Int.toString ("isIncl-S3-23", 2, fn () => List.length inclS3_23);

      Expect.eq Int.toString ("compositum-S2-S3-len", 1, fn () => List.length comp23);
      let
        val {poly = cp, emb1 = e1, emb2 = e2, ...} = hd comp23
        val cpRat = intPolyToRat cp
      in
        Expect.eq Int.toString ("compositum-S2-S3-deg", 4, fn () => IntPoly.degree cp);
        Expect.that ("compositum-emb1-kills-p1",
          RatPoly.isZero (evalIntPolyAtRatPolyMod (pSqrt2, e1, cpRat)));
        Expect.that ("compositum-emb2-kills-p2",
          RatPoly.isZero (evalIntPolyAtRatPolyMod (pSqrt3, e2, cpRat)))
      end;

      Expect.eq Int.toString ("splittingField-x3m2-deg6", 6, fn () => IntPoly.degree splitCbrt2);
      Expect.eq Int.toString ("splittingField-x3m2-3-roots", 3, fn () => List.length rtsSplitCbrt2);

      (* subfields *)
      Expect.eq Int.toString ("subfields-Z8-deg2-count3", 3, fn () => List.length subsZ8_2);
      Expect.that ("subfields-Z8-deg2-valid-embs",
        List.all (fn (sp, emb) =>
          IntPoly.degree sp = 2 andalso
          RatPoly.isZero (evalIntPolyAtRatPolyMod (sp, emb, intPolyToRat pZeta8)))
          subsZ8_2);
      Expect.eq Int.toString ("subfields-Z8-all-count5", 5, fn () => List.length subsZ8_all);
      Expect.eq Int.toString ("subfieldsMax-Z8-count3", 3, fn () => List.length subsZ8_max);
      Expect.that ("subfieldsCm-Z8-SOME-deg4",
        case subsZ8_cm of SOME (sp, _) => IntPoly.degree sp = 4 | NONE => false);
      Expect.eq Int.toString ("subfields-23-deg2-count3", 3, fn () => List.length subs23_2);
      Expect.that ("subfieldsCm-23-NONE", subs23_cm = NONE);
      Expect.eq Int.toString ("subfields-S3-deg2-count1", 1, fn () => List.length subsS3_2);
      Expect.eq Int.toString ("subfields-S3-deg3-count3", 3, fn () => List.length subsS3_3);
      Expect.that ("subfieldsCm-S3-SOME-deg2",
        case subsS3_cm of SOME (sp, _) => IntPoly.degree sp = 2 | NONE => false);
      Expect.eq Int.toString ("subfields-D4-deg2-count1", 1, fn () => List.length subsD4_2);

      (* galoisConj & galoisApply *)
      Expect.eq Int.toString ("galoisConj-Zeta5-4", 4, fn () => List.length galZ5);
      Expect.eq Int.toString ("galoisConj-23-4", 4, fn () => List.length gal23);
      Expect.eq Int.toString ("galoisConj-Cbrt2-1", 1, fn () => List.length galCbrt2);
      Expect.eq Int.toString ("galoisConj-D4-2", 2, fn () => List.length galD4);
      let
        val xA = algInt (k23, [1, 2, ~1, 3])
        val xB = algInt (k23, [~2, 1, 0, 2])
      in
        Expect.that ("galoisApply-homomorphism",
          List.all (fn sigma =>
            let
              val sa = Nf.galoisApply (k23, sigma, xA)
              val sb = Nf.galoisApply (k23, sigma, xB)
              val sSum = Nf.galoisApply (k23, sigma, Nf.eltAdd (k23, xA, xB))
              val sProd = Nf.galoisApply (k23, sigma, Nf.eltMul (k23, xA, xB))
            in
              sSum = Nf.eltAdd (k23, sa, sb) andalso
              sProd = Nf.eltMul (k23, sa, sb)
            end) gal23)
      end;

      (* bestApprNf *)
      Expect.that ("bestApprNf-Dedekind", approx = targetElt)
    end

  (* ---- 5. Error handling ---- *)
  fun testErrors () =
    let
      val kSqrt2 = Nf.init {poly = pSqrt2, prec = 128, partialMaxOrder = false}
      val zeroE = Nf.zero kSqrt2
      val oneE = Nf.one kSqrt2
      val reducible = intPoly [~1, 0, 1] (* x^2 - 1 *)
      val sqFactor = intPoly [1, 0, 2, 0, 1] (* (x^2 + 1)^2 *)
      val badPrime : Nf.prime_ideal = {
        p = z 4, gen = algInt (kSqrt2, [4]), e = 1, f = 1, antiUniformizer = oneE
      }
      val badPrimeZero : Nf.prime_ideal = {
        p = z 0, gen = zeroE, e = 1, f = 1, antiUniformizer = oneE
      }
    in
      expectAnyMathError ("err-init-reducible", [MathError.NotIrreducible, MathError.Domain],
        fn () => Nf.init {poly = reducible, prec = 128, partialMaxOrder = false});
      expectAnyMathError ("err-init-sqfactor", [MathError.NotIrreducible, MathError.Domain],
        fn () => Nf.init {poly = sqFactor, prec = 128, partialMaxOrder = false});
      expectAnyMathError ("err-init-const", [MathError.NotIrreducible, MathError.Domain],
        fn () => Nf.init {poly = intPoly [5], prec = 128, partialMaxOrder = false});
      expectMathError ("err-hilbert-zero-a", MathError.Domain,
        fn () => Nf.hilbert (kSqrt2, zeroE, oneE, NONE));
      expectMathError ("err-hilbert-zero-b", MathError.Domain,
        fn () => Nf.hilbert (kSqrt2, oneE, zeroE, NONE));

      expectMathError ("err-eltDiv-zero", MathError.DivByZero,
        fn () => Nf.eltDiv (kSqrt2, oneE, zeroE));
      expectMathError ("err-eltDivRem-zero", MathError.DivByZero,
        fn () => Nf.eltDivRem (kSqrt2, oneE, zeroE));
      expectMathError ("err-eltPow-zero-neg", MathError.DivByZero,
        fn () => Nf.eltPow (kSqrt2, zeroE, z ~1));

      expectMathError ("err-modPrInit-composite-p", MathError.Domain,
        fn () => Nf.modPrInit (kSqrt2, badPrime));
      expectMathError ("err-eltVal-composite-p", MathError.Domain,
        fn () => Nf.eltVal (kSqrt2, oneE, badPrime));
      expectAnyMathError ("err-eltVal-zero-p", [MathError.Domain, MathError.DivByZero],
        fn () => Nf.eltVal (kSqrt2, oneE, badPrimeZero));
      expectMathError ("err-hilbert-composite-p", MathError.Domain,
        fn () => Nf.hilbert (kSqrt2, oneE, oneE, SOME badPrime));
      expectMathError ("err-isLocalPower-composite-p", MathError.Domain,
        fn () => Nf.isLocalPower (kSqrt2, badPrime, oneE, 2));

      expectAnyMathError ("err-modPr-div-zero", [MathError.DivByZero, MathError.Domain],
        fn () =>
          let
            val pr3 : Nf.prime_ideal = {
              p = z 3, gen = algInt (kSqrt2, [3]), e = 1, f = 2, antiUniformizer = oneE
            }
            val mp = Nf.modPrInit (kSqrt2, pr3)
          in
            Nf.eltDivModPr (kSqrt2, oneE, algInt (kSqrt2, [3]), mp)
          end);
      expectAnyMathError ("err-splittingField-degBound", [MathError.Budget, MathError.Domain],
        fn () => Nf.splittingField (pCbrt2, SOME 4))
    end

  (* ---- 6. Audit regression tests ---- *)
  fun testAuditRegressions () =
    let
      val kSqrt2 = Nf.init {poly = pSqrt2, prec = 128, partialMaxOrder = false}
      val kDed = Nf.init {poly = pDedekind, prec = 128, partialMaxOrder = false}
      val reducible = intPoly [~1, 0, 1] (* x^2 - 1 *)
      val sqFactor = intPoly [1, 0, 2, 0, 1] (* (x^2 + 1)^2 *)
      val rng0 = Random.fromSeed 0w12345

      (* Non-squarefree and reducible polynomial rejections *)
      val () =
        (expectMathError ("reg-basis-sqfactor", MathError.Domain,
           fn () => Nf.basis {poly = sqFactor, maxPrimeOpt = NONE});
         expectMathError ("reg-disc-sqfactor", MathError.Domain,
           fn () => Nf.disc {poly = sqFactor, maxPrimeOpt = NONE});
         expectMathError ("reg-polTschirnhaus-sqfactor", MathError.Domain,
           fn () => Nf.polTschirnhaus (rng0, sqFactor));
         expectMathError ("reg-compositum-sqfactor", MathError.Domain,
           fn () => Nf.compositum (sqFactor, pSqrt2));
         expectMathError ("reg-splittingField-const", MathError.Domain,
           fn () => Nf.splittingField (intPoly [5], NONE));
         expectMathError ("reg-polRedAbs-reducible", MathError.NotIrreducible,
           fn () => Nf.polRedAbs reducible);
         expectMathError ("reg-polRedBest-reducible", MathError.NotIrreducible,
           fn () => Nf.polRedBest reducible))

      (* Dimension mismatch and singular idealHnf checks *)
      val badElt1 = Nf.fromCoords (Vector.fromList [R.one])
      val singHnf = IntMat.fromRows (Vector.fromList [
        Vector.fromList [z 2, z 0],
        Vector.fromList [z 0, z 0]
      ])
      val () =
        (expectMathError ("reg-eltMul-dim", MathError.DimensionMismatch,
           fn () => Nf.eltMul (kSqrt2, badElt1, Nf.one kSqrt2));
         expectMathError ("reg-eltTrace-dim", MathError.DimensionMismatch,
           fn () => Nf.eltTrace (kSqrt2, badElt1));
         expectMathError ("reg-eltReduce-dim", MathError.DimensionMismatch,
           fn () => Nf.eltReduce (kSqrt2, badElt1, IntMat.identity 2));
         expectMathError ("reg-eltReduce-singular", MathError.Singular,
           fn () => Nf.eltReduce (kSqrt2, Nf.one kSqrt2, singHnf)))

      (* eltPow fast paths *)
      val hugeEven = IntInf.<< (z 1, 0w70)
      val hugeOdd = IntInf.+ (hugeEven, z 1)
      val negOneS2 = Nf.eltSub (kSqrt2, Nf.zero kSqrt2, Nf.one kSqrt2)
      val () =
        (Expect.that ("reg-eltPow-zero-pos", Nf.eltPow (kSqrt2, Nf.zero kSqrt2, z 5) = Nf.zero kSqrt2);
         Expect.that ("reg-eltPow-one-huge", Nf.eltPow (kSqrt2, Nf.one kSqrt2, hugeOdd) = Nf.one kSqrt2);
         Expect.that ("reg-eltPow-neg1-even", Nf.eltPow (kSqrt2, negOneS2, hugeEven) = Nf.one kSqrt2);
         Expect.that ("reg-eltPow-neg1-odd", Nf.eltPow (kSqrt2, negOneS2, hugeOdd) = negOneS2))

      (* eltIsPower on Dedekind's cubic (index 2, exercises fixed Nf.primeDec) & composite n *)
      val aDed = algInt (kDed, [2, 1, ~1])
      val aDed6 = Nf.eltPow (kDed, aDed, z 6)
      val aDedNeg2 = Nf.eltPow (kDed, aDed, z ~2)
      val uS2 = algInt (kSqrt2, [1, 1]) (* 1 + sqrt(2), norm -1 *)
      val uS2Pow4 = Nf.eltPow (kSqrt2, uS2, z 4) (* (+(1+sqrt2)^2) is a square, -(1+sqrt2)^2 is not *)
      val () =
        (case Nf.eltIsPower (kDed, aDed6, 6) of
           SOME r => Expect.that ("reg-eltIsPower-Dedekind-6", Nf.eltPow (kDed, r, z 6) = aDed6)
         | NONE => Expect.that ("reg-eltIsPower-Dedekind-6-found", false);
         case Nf.eltIsPower (kDed, aDedNeg2, ~2) of
           SOME r => Expect.that ("reg-eltIsPower-Dedekind-neg2", Nf.eltPow (kDed, r, z ~2) = aDedNeg2)
         | NONE => Expect.that ("reg-eltIsPower-Dedekind-neg2-found", false);
         case Nf.eltIsPower (kSqrt2, uS2Pow4, 4) of
           SOME r => Expect.that ("reg-eltIsPower-S2-4", Nf.eltPow (kSqrt2, r, z 4) = uS2Pow4)
         | NONE => Expect.that ("reg-eltIsPower-S2-4-found", false);
         Expect.that ("reg-eltIsPower-S2-non4",
           not (Option.isSome (Nf.eltIsPower (kSqrt2, algInt (kSqrt2, [3, 1]), 4)))))

      (* isLocalPower with large prime p = 1009 (exercises modular powModPrPow) *)
      val pr1009 = hd (Ideal.primeDec (kSqrt2, z 1009, NONE))
      val eltBase = algInt (kSqrt2, [3, 1])
      val () =
        (Expect.that ("reg-isLocalPower-1009-one",
           Nf.isLocalPower (kSqrt2, pr1009, Nf.one kSqrt2, 1009));
         Expect.that ("reg-isLocalPower-1009-nonpow",
           not (Nf.isLocalPower (kSqrt2, pr1009, algInt (kSqrt2, [1010, 0]), 1009)));
         Expect.that ("reg-isLocalPower-1009-pow",
           Nf.isLocalPower (kSqrt2, pr1009, Nf.eltPow (kSqrt2, eltBase, z 1009), 1009)))

      (* Int.minInt overflow safety in isLocalPower and eltIsPower *)
      val () =
        case Int.minInt of
          NONE => ()
        | SOME minI =>
            (Expect.that ("reg-isLocalPower-minInt-one",
               Nf.isLocalPower (kSqrt2, pr1009, Nf.one kSqrt2, minI));
             Expect.that ("reg-eltIsPower-minInt-one",
               Nf.eltIsPower (kSqrt2, Nf.one kSqrt2, minI) = SOME (Nf.one kSqrt2)))

      (* rootsOf1 on composite & prime-power cyclotomic fields: Q(zeta_12), Q(zeta_9), Q(zeta_15) *)
      fun checkRootsOf1 (tag : string, pol : IntPoly.t, expW : int, primesW : int list) =
        let
          val k = Nf.init {poly = pol, prec = 128, partialMaxOrder = false}
          val (w, zeta) = Nf.rootsOf1 k
        in
          Expect.eq Int.toString (tag ^ "-w", expW, fn () => w);
          Expect.that (tag ^ "-pow-w-is-1", Nf.eltPow (k, zeta, z w) = Nf.one k);
          Expect.that (tag ^ "-primitive",
            List.all (fn q => Nf.eltPow (k, zeta, z (w div q)) <> Nf.one k) primesW)
        end
      val () =
        (checkRootsOf1 ("reg-rootsOf1-Z12", intPoly [1, 0, ~1, 0, 1], 12, [2, 3]);
         checkRootsOf1 ("reg-rootsOf1-Z9", intPoly [1, 0, 0, 1, 0, 0, 1], 18, [2, 3]);
         checkRootsOf1 ("reg-rootsOf1-Z15", intPoly [1, ~1, 0, 1, ~1, 1, 0, ~1, 1], 30, [2, 3, 5]))
    in
      ()
    end

  val tests =
    Test.describe "math/nf/nf_core"
      [Test.it "init-and-orders" testInitAndOrders,
       Test.it "polred-and-modreverse" testPolRed,
       Test.it "element-arithmetic" testElementArithmetic,
       Test.it "valuations-and-modpr" testValuationsAndModPr,
       Test.it "local-arithmetic" testLocalArithmetic,
       Test.it "poly-galois-subfields" testPolyGaloisSubfields,
       Test.it "errors" testErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure NfCoreTestMain =
  Main (struct val name = "math/nf/nf_core" val tests = NfCoreTest.tests end)
val () = NfCoreTestMain.main ()
