(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/ncalg math/nf math/csa *)
(* M22 black-box acceptance tests for lib/math/csa Part 2: CsAlg. *)

structure CsAlgTest =
struct
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zStr (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => raise Fail ("bad IntInf string: " ^ s)

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intVec (xs : int list) : R.t vector =
    Vector.fromList (List.map R.fromInt xs)

  fun ratMat (rows : int list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map intVec rows))

  fun intPolyDesc (cs : int list) : IntPoly.t =
    IntPoly.fromDescCoeffs (List.map z cs)

  fun nfInit (coeffsDesc : int list) : Nf.t =
    Nf.init {poly = intPolyDesc coeffsDesc, prec = 64, partialMaxOrder = false}

  fun nfFromRat (k : Nf.t, r : R.t) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const r)

  fun nfFromInt (k : Nf.t, n : int) : Nf.elt =
    nfFromRat (k, R.fromInt n)

  fun nfFromAlgCoeffs (k : Nf.t, ascInts : int list) : Nf.elt =
    Nf.algToBasis (k, RatPoly.fromCoeffs (intVec ascInts))

  fun nfPoly (k : Nf.t, ascElts : Nf.elt list) : Nf.elt PolyCtx.poly =
    let
      val rCtx = #ring (Nf.fieldCtx k)
    in
      PolyCtx.normalize rCtx (Vector.fromList ascElts)
    end

  fun nfPolyInt (k : Nf.t, ascInts : int list) : Nf.elt PolyCtx.poly =
    nfPoly (k, List.map (fn n => nfFromInt (k, n)) ascInts)

  fun basisElt (a : CsAlg.t, idx : int) : CsAlg.elt =
    let
      val dimQ = RatMat.rows (CsAlg.basis a)
      val v = Vector.tabulate (dimQ, fn j => if j = idx then R.one else R.zero)
    in
      CsAlg.basisToAlg (a, v)
    end

  fun allBasisElts (a : CsAlg.t) : CsAlg.elt list =
    let val dimQ = RatMat.rows (CsAlg.basis a) in
      List.tabulate (dimQ, fn i => basisElt (a, i))
    end

  fun evalAlgPoly (a : CsAlg.t, p : Nf.elt PolyCtx.poly, x : CsAlg.elt) : CsAlg.elt =
    let
      val n = Vector.length p
      fun loop (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = CsAlg.eltFromNf (a, Vector.sub (p, i))
          in
            loop (i - 1, CsAlg.add (a, CsAlg.mul (a, acc, x), ci))
          end
    in
      loop (n - 1, CsAlg.zero a)
    end

  fun matMulNf (k : Nf.t, m1 : Nf.elt vector vector, m2 : Nf.elt vector vector)
        : Nf.elt vector vector =
    let val fCtx = Nf.fieldCtx k in
      MatCtx.mul (#ring fCtx) (m1, m2)
    end

  fun matAddNf (k : Nf.t, m1 : Nf.elt vector vector, m2 : Nf.elt vector vector)
        : Nf.elt vector vector =
    let val fCtx = Nf.fieldCtx k in
      MatCtx.add (#ring fCtx) (m1, m2)
    end

  fun matIdNf (k : Nf.t, d : int) : Nf.elt vector vector =
    let
      val zeroK = Nf.zero k
      val oneK = Nf.one k
    in
      Vector.tabulate (d, fn r =>
        Vector.tabulate (d, fn c => if r = c then oneK else zeroK))
    end

  fun matZeroNf (k : Nf.t, d : int) : Nf.elt vector vector =
    let val zeroK = Nf.zero k in
      Vector.tabulate (d, fn _ => Vector.tabulate (d, fn _ => zeroK))
    end

  fun matTraceNf (k : Nf.t, m : Nf.elt vector vector) : Nf.elt =
    let
      val d = Vector.length m
      fun go (i, acc) =
        if i >= d then acc
        else go (i + 1, Nf.eltAdd (k, acc, Vector.sub (Vector.sub (m, i), i)))
    in
      go (0, Nf.zero k)
    end

  fun matDetNf (k : Nf.t, m : Nf.elt vector vector) : Nf.elt =
    MatCtx.det (Nf.fieldCtx k) m

  fun firstPrimeAbove (k : Nf.t, p : int) : Nf.prime_ideal =
    case Ideal.primeDec (k, z p, NONE) of
      pr :: _ => pr
    | [] => raise Fail ("no prime above " ^ Int.toString p)

  fun mathErrorKindStr (k : MathError.kind) : string =
    case k of
      MathError.Domain => "Domain"
    | MathError.DivByZero => "DivByZero"
    | MathError.Singular => "Singular"
    | MathError.NotPrime => "NotPrime"
    | MathError.NotIrreducible => "NotIrreducible"
    | MathError.DimensionMismatch => "DimensionMismatch"
    | MathError.RingMismatch => "RingMismatch"
    | MathError.Precision => "Precision"
    | MathError.Budget => "Budget"
    | MathError.DataMissing => "DataMissing"
    | MathError.Unsupported => "Unsupported"

  fun expectAnyMathError (label : string, kinds : MathError.kind list, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": expected MathError, succeeded", false))
    handle MathError.Error {kind, msg, ...} =>
      if List.exists (fn k => k = kind) kinds then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    expectAnyMathError (label, [expected], f)

  (* Verify Hilbert reciprocity sum hasse(v) == 0 mod 1 and consistency across all Hasse functions *)
  fun verifyHasseReciprocity (label : string, a : CsAlg.t) : unit =
    let
      val hf = CsAlg.hasseFinite a
      val hi = CsAlg.hasseInf a
      val d = CsAlg.degree a
      val k = CsAlg.centerNf a
      val (r1, _) = Nf.sign k
      val () = Expect.eq Int.toString (label ^ " hasseInf len = r1", r1, fn () => Vector.length hi)
      val sumFin = List.foldl (fn ((pr, h), acc) =>
        let
          val hQuery = CsAlg.hasse (a, CsAlg.FinitePlace pr)
          val () = Expect.eq R.toString (label ^ " hasse(fin) matches hasseFinite", h, fn () => hQuery)
          val () = Expect.that (label ^ " hasse(fin) in (0,1)", R.> (h, R.zero) andalso R.< (h, R.one))
          val locIdx = CsAlg.index (a, SOME (CsAlg.FinitePlace pr))
          val () = Expect.eq IntInf.toString (label ^ " local index = den(h)", R.den h, fn () => z locIdx)
          val () = Expect.that (label ^ " isRamified finite", CsAlg.isRamified (a, CsAlg.FinitePlace pr))
        in
          R.+ (acc, h)
        end) R.zero hf
      val sumReal =
        let
          fun go (i, acc) =
            if i >= r1 then acc
            else
              let
                val h = Vector.sub (hi, i)
                val hQuery = CsAlg.hasse (a, CsAlg.RealPlace i)
                val () = Expect.eq R.toString (label ^ " hasse(real) matches hasseInf", h, fn () => hQuery)
                val () = Expect.that (label ^ " hasse(real) in {0, 1/2}", h = R.zero orelse h = q (1, 2))
                val () = Expect.eq Bool.toString (label ^ " isRamified(real)", not (R.isZero h),
                  fn () => CsAlg.isRamified (a, CsAlg.RealPlace i))
              in
                go (i + 1, R.+ (acc, h))
              end
        in
          go (0, R.zero)
        end
      val total = R.+ (sumFin, sumReal)
      val () = Expect.that (label ^ " Hilbert reciprocity: sum hasse == 0 mod 1 (got " ^ R.toString total ^ ")",
        R.isInt total)
      val ram = CsAlg.ramifiedPlaces a
      val expectedRamCount =
        List.length hf +
        Vector.foldl (fn (h, acc) => if R.isZero h then acc else acc + 1) 0 hi
      val () = Expect.eq Int.toString (label ^ " ramifiedPlaces count", expectedRamCount, fn () => List.length ram)
      val () = List.app (fn pl =>
        Expect.that (label ^ " ramifiedPlaces entry isRamified", CsAlg.isRamified (a, pl))) ram
      (* Check global index divides d and lcm of local indices divides global index *)
      val gIdx = CsAlg.index (a, NONE)
      val () = Expect.that (label ^ " global index >= 1 and | d", gIdx >= 1 andalso d mod gIdx = 0)
      val () = List.app (fn (pr, h) =>
        let val li = IntInf.toInt (R.den h) in
          Expect.that (label ^ " local index divides global index", gIdx mod li = 0)
        end) hf
    in
      Expect.eq Bool.toString (label ^ " isSplit <=> index = 1", gIdx = 1, fn () => CsAlg.isSplit a)
    end

  (* ---- 1. Cyclic, quaternion, and Hasse-defined CSAs; bases & conversions ---- *)

  fun testInitBasesAndConversions () : unit =
    let
      val kQ = nfInit [1, 0]
      val kI = nfInit [1, 0, 1]
      val kSqrt5 = nfInit [1, 0, ~5]
      val k7Plus = nfInit [1, 1, ~2, ~1]

      (* 1a. Hurwitz quaternion algebra (-1, -1)_Q *)
      val m1Q = nfFromInt (kQ, ~1)
      val h11 = CsAlg.initQuaternion {center = kQ, a = m1Q, b = m1Q, maxOrder = true}
      val () = Expect.eq Int.toString ("(-1,-1)_Q degree", 2, fn () => CsAlg.degree h11)
      val () = Expect.eq IntInf.toString ("(-1,-1)_Q disc (PARI -64)", z ~64, fn () => CsAlg.disc h11)
      val () = Expect.eq Int.toString ("(-1,-1)_Q index (PARI 2)", 2, fn () => CsAlg.index (h11, NONE))
      val () = Expect.eq Int.toString ("(-1,-1)_Q center degree", 1, fn () => Nf.degree (CsAlg.centerNf h11))
      val () = Expect.eq Int.toString ("(-1,-1)_Q basis is 4x4", 4, fn () => RatMat.rows (CsAlg.basis h11))
      val () = Expect.that ("(-1,-1)_Q basis * invBasis = I_4",
        RatMat.mul (CsAlg.basis h11, CsAlg.invBasis h11) = RatMat.identity 4)
      val () = Expect.that ("(-1,-1)_Q isQuatAlg = SOME (-1, -1)",
        case CsAlg.isQuatAlg h11 of
          SOME (a, b) => a = m1Q andalso b = m1Q
        | NONE => false)
      val () = Expect.that ("(-1,-1)_Q bElem = -1", CsAlg.bElem h11 = m1Q)
      val () = Expect.that ("(-1,-1)_Q aut degree = 1", PolyCtx.degree (CsAlg.aut h11) = 1)

      (* Quaternion basis conversions and relations i^2 = a, j^2 = b, ij = -ji = k *)
      val qI = Vector.fromList [nfFromInt (kQ, 0), nfFromInt (kQ, 1), nfFromInt (kQ, 0), nfFromInt (kQ, 0)]
      val qJ = Vector.fromList [nfFromInt (kQ, 0), nfFromInt (kQ, 0), nfFromInt (kQ, 1), nfFromInt (kQ, 0)]
      val qK = Vector.fromList [nfFromInt (kQ, 0), nfFromInt (kQ, 0), nfFromInt (kQ, 0), nfFromInt (kQ, 1)]
      val iElt = CsAlg.basisToAlg (h11, CsAlg.quatToBasis (h11, qI))
      val jElt = CsAlg.basisToAlg (h11, CsAlg.quatToBasis (h11, qJ))
      val kElt = CsAlg.basisToAlg (h11, CsAlg.quatToBasis (h11, qK))
      val () = Expect.that ("i^2 = -1 in (-1,-1)_Q", CsAlg.sqr (h11, iElt) = CsAlg.eltFromNf (h11, m1Q))
      val () = Expect.that ("j^2 = -1 in (-1,-1)_Q", CsAlg.sqr (h11, jElt) = CsAlg.eltFromNf (h11, m1Q))
      val () = Expect.that ("i*j = k in (-1,-1)_Q", CsAlg.mul (h11, iElt, jElt) = kElt)
      val () = Expect.that ("j*i = -k in (-1,-1)_Q", CsAlg.mul (h11, jElt, iElt) = CsAlg.neg (h11, kElt))
      val sampleQ = Vector.fromList [nfFromInt (kQ, 3), nfFromInt (kQ, ~2), nfFromInt (kQ, 5), nfFromInt (kQ, 7)]
      val bCoords = CsAlg.quatToBasis (h11, sampleQ)
      val () = Expect.that ("basisToQuat(quatToBasis(v)) = v", CsAlg.basisToQuat (h11, bCoords) = sampleQ)
      val sampleElt = CsAlg.basisToAlg (h11, bCoords)
      val () = Expect.that ("algToBasis(basisToAlg(c)) = c", CsAlg.algToBasis (h11, sampleElt) = bCoords)

      (* relMulTable check: dim d^2 x d^2 x d^2 over K *)
      val rmt = CsAlg.relMulTable h11
      val () = Expect.eq Int.toString ("relMulTable len = d^2", 4, fn () => Vector.length rmt)
      val () = Expect.eq Int.toString ("relMulTable[0] len = d^2", 4, fn () => Vector.length (Vector.sub (rmt, 0)))
      val () = Expect.eq Int.toString ("relMulTable[0][0] len = d^2", 4,
        fn () => Vector.length (Vector.sub (Vector.sub (rmt, 0), 0)))

      (* 1b. Quaternion (2, 3)_Q and split (2, 7)_Q *)
      val q23 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, 2), b = nfFromInt (kQ, 3), maxOrder = true}
      val () = Expect.eq IntInf.toString ("(2,3)_Q disc (PARI -576)", z ~576, fn () => CsAlg.disc q23)
      val () = Expect.eq Int.toString ("(2,3)_Q index (PARI 2)", 2, fn () => CsAlg.index (q23, NONE))

      val q27 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, 2), b = nfFromInt (kQ, 7), maxOrder = true}
      val () = Expect.eq IntInf.toString ("(2,7)_Q disc (PARI -16)", z ~16, fn () => CsAlg.disc q27)
      val () = Expect.eq Int.toString ("(2,7)_Q index (PARI 1)", 1, fn () => CsAlg.index (q27, NONE))
      val () = Expect.that ("(2,7)_Q isSplit", CsAlg.isSplit q27)

      (* 1c. Quaternion over Q(i) where a = -1 is a square, and (2, 3)_{Q(i)} *)
      val m1I = nfFromInt (kI, ~1)
      val h11I = CsAlg.initQuaternion {center = kI, a = m1I, b = m1I, maxOrder = true}
      val () = Expect.that ("(-1,-1)_{Q(i)} isSplit", CsAlg.isSplit h11I)
      val () = Expect.eq Int.toString ("(-1,-1)_{Q(i)} basis dim_Q = 8", 8, fn () => RatMat.rows (CsAlg.basis h11I))
      val () = Expect.that ("(-1,-1)_{Q(i)} isQuatAlg = SOME (-1,-1)",
        case CsAlg.isQuatAlg h11I of SOME (a, b) => a = m1I andalso b = m1I | NONE => false)

      val q23I = CsAlg.initQuaternion {center = kI, a = nfFromInt (kI, 2), b = nfFromInt (kI, 3), maxOrder = true}
      val () = Expect.eq IntInf.toString ("(2,3)_{Q(i)} disc (PARI 65536)", z 65536, fn () => CsAlg.disc q23I)
      val () = Expect.that ("(2,3)_{Q(i)} isSplit", CsAlg.isSplit q23I)

      (* 1d. Quaternion (-1, -1)_{Q(sqrt(5))} (unramified at all finite primes, ramified at both real places) *)
      val m1S5 = nfFromInt (kSqrt5, ~1)
      val h11S5 = CsAlg.initQuaternion {center = kSqrt5, a = m1S5, b = m1S5, maxOrder = true}
      val () = Expect.eq IntInf.toString ("(-1,-1)_{Q(sqrt(5))} disc (PARI 160000)", z 160000, fn () => CsAlg.disc h11S5)
      val () = Expect.eq Int.toString ("(-1,-1)_{Q(sqrt(5))} index (PARI 2)", 2, fn () => CsAlg.index (h11S5, NONE))

      (* 1e. Cyclic degree 3 over Q: (Q(zeta_7)^+ / Q, y -> y^2 - 2, b = 2) and b = 1 *)
      val relP3 = nfPolyInt (kQ, [~1, ~2, 1, 1])
      val aut3 = nfPolyInt (kQ, [~2, 0, 1])
      val cyc3 = CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = aut3, b = nfFromInt (kQ, 2), maxOrder = true}
      val () = Expect.eq Int.toString ("cyc3 degree", 3, fn () => CsAlg.degree cyc3)
      val () = Expect.eq IntInf.toString ("cyc3 disc (PARI -148203857088)", zStr "-148203857088", fn () => CsAlg.disc cyc3)
      val () = Expect.eq Int.toString ("cyc3 index (PARI 3)", 3, fn () => CsAlg.index (cyc3, NONE))
      val () = Expect.that ("cyc3 isQuatAlg = NONE", not (Option.isSome (CsAlg.isQuatAlg cyc3)))

      val cyc3Split = CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = aut3, b = nfFromInt (kQ, 1), maxOrder = true}
      val () = Expect.eq IntInf.toString ("cyc3Split disc (PARI -19683)", z ~19683, fn () => CsAlg.disc cyc3Split)
      val () = Expect.that ("cyc3Split isSplit", CsAlg.isSplit cyc3Split)

      (* 1f. Cyclic degree 4 over Q: (Q(zeta_5)/Q, y -> y^2, b = 3) *)
      val relP4 = nfPolyInt (kQ, [1, 1, 1, 1, 1])
      val aut4 = nfPolyInt (kQ, [0, 0, 1])
      val cyc4 = CsAlg.initCyclic {center = kQ, relPoly = relP4, aut = aut4, b = nfFromInt (kQ, 3), maxOrder = true}
      val () = Expect.eq Int.toString ("cyc4 degree", 4, fn () => CsAlg.degree cyc4)
      val () = Expect.eq IntInf.toString ("cyc4 disc (PARI 557256278016000000000000)",
        zStr "557256278016000000000000", fn () => CsAlg.disc cyc4)
      val () = Expect.eq Int.toString ("cyc4 index (PARI 4)", 4, fn () => CsAlg.index (cyc4, NONE))

      (* 1g. Cyclic degree 3 over Q(i) with b = 1 + i *)
      val relP3I = nfPolyInt (kI, [~1, ~2, 1, 1])
      val aut3I = nfPolyInt (kI, [~2, 0, 1])
      val bOnePlusI = nfFromAlgCoeffs (kI, [1, 1])
      val cyc3I = CsAlg.initCyclic {center = kI, relPoly = relP3I, aut = aut3I, b = bOnePlusI, maxOrder = true}
      val () = Expect.eq Int.toString ("cyc3 over Q(i) degree", 3, fn () => CsAlg.degree cyc3I)
      val () = Expect.eq IntInf.toString ("cyc3 over Q(i) disc (PARI -89966113815594302831591424)",
        zStr "-89966113815594302831591424", fn () => CsAlg.disc cyc3I)
      val () = Expect.eq Int.toString ("cyc3 over Q(i) index (PARI 3)", 3, fn () => CsAlg.index (cyc3I, NONE))

      (* 1h. newPrec and makeIntegral *)
      val h11Prec = CsAlg.newPrec (h11, 128)
      val () = Expect.eq Int.toString ("newPrec preserves degree", 2, fn () => CsAlg.degree h11Prec)
      val () = Expect.eq IntInf.toString ("newPrec preserves disc", z ~64, fn () => CsAlg.disc h11Prec)
      val () = Expect.eq Int.toString ("newPrec preserves index", 2, fn () => CsAlg.index (h11Prec, NONE))

      (* Non-integral multiplication table for quaternion (1/4, 1/9)_Q in basis [1, i, j, k] *)
      val half = q (1, 2)
      val qMulTabs = Vector.fromList [
        ratMat [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]],
        RatMat.fromRows (Vector.fromList [
          Vector.fromList [R.zero, q (1, 4), R.zero, R.zero],
          Vector.fromList [R.one, R.zero, R.zero, R.zero],
          Vector.fromList [R.zero, R.zero, R.zero, R.~ (q (1, 4))],
          Vector.fromList [R.zero, R.zero, R.~ R.one, R.zero]
        ]),
        RatMat.fromRows (Vector.fromList [
          Vector.fromList [R.zero, R.zero, q (1, 9), R.zero],
          Vector.fromList [R.zero, R.zero, R.zero, q (1, 9)],
          Vector.fromList [R.one, R.zero, R.zero, R.zero],
          Vector.fromList [R.zero, R.one, R.zero, R.zero]
        ]),
        RatMat.fromRows (Vector.fromList [
          Vector.fromList [R.zero, R.zero, R.zero, R.~ (q (1, 36))],
          Vector.fromList [R.zero, R.zero, R.~ (q (1, 9)), R.zero],
          Vector.fromList [R.zero, q (1, 4), R.zero, R.zero],
          Vector.fromList [R.one, R.zero, R.zero, R.zero]
        ])
      ]
      val (intTabs, denom) = CsAlg.makeIntegral (qMulTabs, false)
      val () = Expect.that ("makeIntegral denom >= 1", IntInf.> (denom, z 0))
      val () = Expect.eq Int.toString ("makeIntegral table count = 4", 4, fn () => Vector.length intTabs)
      val intTabsRat = Vector.map RatMat.fromIntMat intTabs
      val () = Expect.that ("makeIntegral produces associative tables",
        AssocAlg.isAssociative (intTabsRat, NONE))
      val (maxTabs, maxDen) = CsAlg.makeIntegral (qMulTabs, true)
      val () = Expect.that ("makeIntegral maxOrder=true denom >= 1", IntInf.> (maxDen, z 0))
      val () = Expect.that ("makeIntegral maxOrder=true associative",
        AssocAlg.isAssociative (Vector.map RatMat.fromIntMat maxTabs, NONE))
      val _ = (half, k7Plus)
    in
      ()
    end

  (* ---- 2. Element arithmetic, reduced norm, trace, and Cayley-Hamilton ---- *)

  fun checkAlgArithmetic (label : string, a : CsAlg.t) : unit =
    let
      val k = CsAlg.centerNf a
      val d = CsAlg.degree a
      val rCtx = #ring (Nf.fieldCtx k)
      val zeroA = CsAlg.zero a
      val oneA = CsAlg.one a
      val bs = allBasisElts a
      val x = List.foldl (fn (b, acc) => CsAlg.add (a, acc, b)) zeroA
        (List.take (bs, Int.min (3, List.length bs)))
      val y = CsAlg.add (a, oneA, List.nth (bs, Int.min (1, List.length bs - 1)))
      val zElt = CsAlg.sub (a, CsAlg.mul (a, x, y), oneA)

      val () = Expect.that (label ^ " 0 + x = x", CsAlg.add (a, zeroA, x) = x)
      val () = Expect.that (label ^ " x - x = 0", CsAlg.sub (a, x, x) = zeroA)
      val () = Expect.that (label ^ " x + (-x) = 0", CsAlg.add (a, x, CsAlg.neg (a, x)) = zeroA)
      val () = Expect.that (label ^ " 1 * x = x", CsAlg.mul (a, oneA, x) = x)
      val () = Expect.that (label ^ " sqr(x) = x*x", CsAlg.sqr (a, x) = CsAlg.mul (a, x, x))
      val () = Expect.that (label ^ " pow(x, 0) = 1", CsAlg.pow (a, x, z 0) = oneA)
      val () = Expect.that (label ^ " pow(x, 3) = x*x*x",
        CsAlg.pow (a, x, z 3) = CsAlg.mul (a, CsAlg.sqr (a, x), x))

      (* Reduced trace linearity and scalar embedding *)
      val cK = nfFromInt (k, 5)
      val cA = CsAlg.eltFromNf (a, cK)
      val () = Expect.that (label ^ " trd(c) = d * c",
        CsAlg.trace (a, cA) = Nf.eltMul (k, nfFromInt (k, d), cK))
      val () = Expect.that (label ^ " trd(x+y) = trd(x)+trd(y)",
        CsAlg.trace (a, CsAlg.add (a, x, y)) = Nf.eltAdd (k, CsAlg.trace (a, x), CsAlg.trace (a, y)))
      val () = Expect.that (label ^ " trd(x*y) = trd(y*x)",
        CsAlg.trace (a, CsAlg.mul (a, x, y)) = CsAlg.trace (a, CsAlg.mul (a, y, x)))

      (* Reduced norm multiplicativity *)
      val nx = CsAlg.norm (a, x)
      val ny = CsAlg.norm (a, y)
      val nxy = CsAlg.norm (a, CsAlg.mul (a, x, y))
      val () = Expect.that (label ^ " nrd(x*y) = nrd(x)*nrd(y)", nxy = Nf.eltMul (k, nx, ny))
      val () = Expect.that (label ^ " nrd(c) = c^d",
        CsAlg.norm (a, cA) = Nf.eltPow (k, cK, z d))

      (* Inverse & negative powers *)
      val () =
        case CsAlg.invOpt (a, zElt) of
          NONE => Expect.that (label ^ " non-invertible has nrd = 0", CsAlg.norm (a, zElt) = Nf.zero k)
        | SOME zInv =>
            let
              val () = Expect.that (label ^ " z * z^-1 = 1", CsAlg.mul (a, zElt, zInv) = oneA)
              val () = Expect.that (label ^ " z^-1 * z = 1", CsAlg.mul (a, zInv, zElt) = oneA)
              val () = Expect.that (label ^ " pow(z, -2) = (z^-1)^2",
                CsAlg.pow (a, zElt, z ~2) = CsAlg.sqr (a, zInv))
              val () = Expect.that (label ^ " nrd(z) * nrd(z^-1) = 1",
                Nf.eltMul (k, CsAlg.norm (a, zElt), CsAlg.norm (a, zInv)) = Nf.one k)
            in
              ()
            end

      (* Reduced characteristic polynomial & Cayley-Hamilton *)
      val cp = CsAlg.charPoly (a, zElt)
      val () = Expect.eq Int.toString (label ^ " deg(charPoly) = d", d, fn () => PolyCtx.degree cp)
      val () = Expect.that (label ^ " charPoly is monic",
        Vector.sub (cp, d) = Nf.one k)
      val () = Expect.that (label ^ " charPoly[d-1] = -trd(z)",
        Vector.sub (cp, d - 1) = #neg rCtx (CsAlg.trace (a, zElt)))
      val signTerm = if d mod 2 = 0 then CsAlg.norm (a, zElt) else #neg rCtx (CsAlg.norm (a, zElt))
      val () = Expect.that (label ^ " charPoly[0] = (-1)^d * nrd(z)",
        Vector.sub (cp, 0) = signTerm)
      val () = Expect.that (label ^ " Cayley-Hamilton charPoly(z) = 0",
        evalAlgPoly (a, cp, zElt) = zeroA)
    in
      ()
    end

  fun testArithmeticNormTraceCharPoly () : unit =
    let
      val kQ = nfInit [1, 0]
      val kI = nfInit [1, 0, 1]
      val kSqrt5 = nfInit [1, 0, ~5]

      val h11 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, ~1), b = nfFromInt (kQ, ~1), maxOrder = true}
      val q27 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, 2), b = nfFromInt (kQ, 7), maxOrder = true}
      val relP3 = nfPolyInt (kQ, [~1, ~2, 1, 1])
      val aut3 = nfPolyInt (kQ, [~2, 0, 1])
      val cyc3 = CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = aut3, b = nfFromInt (kQ, 2), maxOrder = true}
      val cyc3Split = CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = aut3, b = nfFromInt (kQ, 1), maxOrder = true}
      val relP4 = nfPolyInt (kQ, [1, 1, 1, 1, 1])
      val aut4 = nfPolyInt (kQ, [0, 0, 1])
      val cyc4 = CsAlg.initCyclic {center = kQ, relPoly = relP4, aut = aut4, b = nfFromInt (kQ, 3), maxOrder = true}
      val h11I = CsAlg.initQuaternion {center = kI, a = nfFromInt (kI, ~1), b = nfFromInt (kI, ~1), maxOrder = true}
      val h11S5 = CsAlg.initQuaternion {center = kSqrt5, a = nfFromInt (kSqrt5, ~1), b = nfFromInt (kSqrt5, ~1), maxOrder = true}

      (* Explicit zero-divisor check in split quaternion algebra (1, 1)_Q *)
      val q11 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, 1), b = nfFromInt (kQ, 1), maxOrder = true}
      val i11 = CsAlg.basisToAlg (q11, CsAlg.quatToBasis (q11,
        Vector.fromList [nfFromInt (kQ, 0), nfFromInt (kQ, 1), nfFromInt (kQ, 0), nfFromInt (kQ, 0)]))
      val zd1 = CsAlg.sub (q11, CsAlg.one q11, i11)
      val zd2 = CsAlg.add (q11, CsAlg.one q11, i11)
      val () = Expect.that ("(1-i)*(1+i) = 0 in (1,1)_Q", CsAlg.mul (q11, zd1, zd2) = CsAlg.zero q11)
      val () = Expect.that ("invOpt on zero-divisor = NONE", not (Option.isSome (CsAlg.invOpt (q11, zd1))))
      val () = Expect.that ("norm of zero-divisor = 0", CsAlg.norm (q11, zd1) = Nf.zero kQ)
    in
      checkAlgArithmetic ("(-1,-1)_Q", h11);
      checkAlgArithmetic ("(2,7)_Q", q27);
      checkAlgArithmetic ("cyc3(d=3)", cyc3);
      checkAlgArithmetic ("cyc3Split(d=3)", cyc3Split);
      checkAlgArithmetic ("cyc4(d=4)", cyc4);
      checkAlgArithmetic ("(-1,-1)_Q(i)", h11I);
      checkAlgArithmetic ("(-1,-1)_Q(sqrt5)", h11S5)
    end

  (* ---- 3. Local & global invariants + Hilbert reciprocity (d = 2, 3, 4, 5, 6) ---- *)

  fun testHasseInvariantsAndHilbertReciprocity () : unit =
    let
      val kQ = nfInit [1, 0]
      val kI = nfInit [1, 0, 1]
      val kSqrt5 = nfInit [1, 0, ~5]
      val k7Plus = nfInit [1, 1, ~2, ~1]

      val p2Q = firstPrimeAbove (kQ, 2)
      val p3Q = firstPrimeAbove (kQ, 3)
      val p5Q = firstPrimeAbove (kQ, 5)
      val p7Q = firstPrimeAbove (kQ, 7)

      (* Cyclic & quaternion algebras *)
      val h11 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, ~1), b = nfFromInt (kQ, ~1), maxOrder = true}
      val () = verifyHasseReciprocity ("(-1,-1)_Q", h11)
      val () = Expect.eq R.toString ("(-1,-1)_Q hasse(2) = 1/2", q (1, 2), fn () => CsAlg.hasse (h11, CsAlg.FinitePlace p2Q))
      val () = Expect.eq R.toString ("(-1,-1)_Q hasse(3) = 0", R.zero, fn () => CsAlg.hasse (h11, CsAlg.FinitePlace p3Q))
      val () = Expect.eq R.toString ("(-1,-1)_Q hasse(inf0) = 1/2", q (1, 2), fn () => CsAlg.hasse (h11, CsAlg.RealPlace 0))

      val q23 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, 2), b = nfFromInt (kQ, 3), maxOrder = true}
      val () = verifyHasseReciprocity ("(2,3)_Q", q23)
      val () = Expect.eq R.toString ("(2,3)_Q hasse(2) = 1/2", q (1, 2), fn () => CsAlg.hasse (q23, CsAlg.FinitePlace p2Q))
      val () = Expect.eq R.toString ("(2,3)_Q hasse(3) = 1/2", q (1, 2), fn () => CsAlg.hasse (q23, CsAlg.FinitePlace p3Q))
      val () = Expect.eq R.toString ("(2,3)_Q hasse(inf0) = 0", R.zero, fn () => CsAlg.hasse (q23, CsAlg.RealPlace 0))

      val relP3 = nfPolyInt (kQ, [~1, ~2, 1, 1])
      val aut3 = nfPolyInt (kQ, [~2, 0, 1])
      val cyc3 = CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = aut3, b = nfFromInt (kQ, 2), maxOrder = true}
      val () = verifyHasseReciprocity ("cyc3(d=3)", cyc3)
      val () = Expect.eq R.toString ("cyc3 hasse(2) = 1/3", q (1, 3), fn () => CsAlg.hasse (cyc3, CsAlg.FinitePlace p2Q))
      val () = Expect.eq R.toString ("cyc3 hasse(7) = 2/3", q (2, 3), fn () => CsAlg.hasse (cyc3, CsAlg.FinitePlace p7Q))

      val relP4 = nfPolyInt (kQ, [1, 1, 1, 1, 1])
      val aut4 = nfPolyInt (kQ, [0, 0, 1])
      val cyc4 = CsAlg.initCyclic {center = kQ, relPoly = relP4, aut = aut4, b = nfFromInt (kQ, 3), maxOrder = true}
      val () = verifyHasseReciprocity ("cyc4(d=4)", cyc4)

      val h11S5 = CsAlg.initQuaternion {center = kSqrt5, a = nfFromInt (kSqrt5, ~1), b = nfFromInt (kSqrt5, ~1), maxOrder = true}
      val () = verifyHasseReciprocity ("(-1,-1)_Q(sqrt5)", h11S5)

      val relP3I = nfPolyInt (kI, [~1, ~2, 1, 1])
      val aut3I = nfPolyInt (kI, [~2, 0, 1])
      val cyc3I = CsAlg.initCyclic {center = kI, relPoly = relP3I, aut = aut3I,
        b = nfFromAlgCoeffs (kI, [1, 1]), maxOrder = true}
      val () = verifyHasseReciprocity ("cyc3_Q(i)", cyc3I)

      (* Hasse-defined CSAs for d = 2, 3, 4, 5, 6 over Q *)
      val hasseQ2 = CsAlg.initFromHasse {
        center = kQ, degree = 2,
        finiteHasse = [(p3Q, 1), (p5Q, 1)],
        realHasse = Vector.fromList [0],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q, d=2)", hasseQ2)
      val () = Expect.eq Int.toString ("Hasse(Q, d=2) idx", 2, fn () => CsAlg.index (hasseQ2, NONE))
      val () = Expect.eq R.toString ("Hasse(Q, d=2) hasse(3)=1/2", q (1, 2),
        fn () => CsAlg.hasse (hasseQ2, CsAlg.FinitePlace p3Q))
      val () = Expect.eq R.toString ("Hasse(Q, d=2) hasse(5)=1/2", q (1, 2),
        fn () => CsAlg.hasse (hasseQ2, CsAlg.FinitePlace p5Q))

      val hasseQ3 = CsAlg.initFromHasse {
        center = kQ, degree = 3,
        finiteHasse = [(p2Q, 1), (p5Q, 2)],
        realHasse = Vector.fromList [0],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q, d=3)", hasseQ3)
      val () = Expect.eq Int.toString ("Hasse(Q, d=3) idx (PARI 3)", 3, fn () => CsAlg.index (hasseQ3, NONE))
      val () = Expect.eq R.toString ("Hasse(Q, d=3) hasse(2)=1/3", q (1, 3),
        fn () => CsAlg.hasse (hasseQ3, CsAlg.FinitePlace p2Q))
      val () = Expect.eq R.toString ("Hasse(Q, d=3) hasse(5)=2/3", q (2, 3),
        fn () => CsAlg.hasse (hasseQ3, CsAlg.FinitePlace p5Q))
      val () = Expect.eq IntInf.toString ("Hasse(Q, d=3) disc (PARI -19683000000)",
        zStr "-19683000000", fn () => CsAlg.disc hasseQ3)

      val hasseQ4 = CsAlg.initFromHasse {
        center = kQ, degree = 4,
        finiteHasse = [(p3Q, 1), (p5Q, 1)],
        realHasse = Vector.fromList [2],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q, d=4)", hasseQ4)
      val () = Expect.eq Int.toString ("Hasse(Q, d=4) idx", 4, fn () => CsAlg.index (hasseQ4, NONE))
      val () = Expect.eq R.toString ("Hasse(Q, d=4) hasse(3)=1/4", q (1, 4),
        fn () => CsAlg.hasse (hasseQ4, CsAlg.FinitePlace p3Q))
      val () = Expect.eq R.toString ("Hasse(Q, d=4) hasse(5)=1/4", q (1, 4),
        fn () => CsAlg.hasse (hasseQ4, CsAlg.FinitePlace p5Q))
      val () = Expect.eq R.toString ("Hasse(Q, d=4) hasse(inf0)=1/2", q (1, 2),
        fn () => CsAlg.hasse (hasseQ4, CsAlg.RealPlace 0))

      val hasseQ5 = CsAlg.initFromHasse {
        center = kQ, degree = 5,
        finiteHasse = [(p2Q, 2), (p3Q, 3)],
        realHasse = Vector.fromList [],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q, d=5)", hasseQ5)
      val () = Expect.eq Int.toString ("Hasse(Q, d=5) idx (PARI 5)", 5, fn () => CsAlg.index (hasseQ5, NONE))
      val () = Expect.eq R.toString ("Hasse(Q, d=5) hasse(2)=2/5", q (2, 5),
        fn () => CsAlg.hasse (hasseQ5, CsAlg.FinitePlace p2Q))
      val () = Expect.eq R.toString ("Hasse(Q, d=5) hasse(3)=3/5", q (3, 5),
        fn () => CsAlg.hasse (hasseQ5, CsAlg.FinitePlace p3Q))
      val () = Expect.eq IntInf.toString ("Hasse(Q, d=5) disc (PARI)",
        zStr "1089620125312500000000000000000000", fn () => CsAlg.disc hasseQ5)

      val hasseQ6NonMax = CsAlg.initFromHasse {
        center = kQ, degree = 6,
        finiteHasse = [(p2Q, 1), (p3Q, 2)],
        realHasse = Vector.fromList [3],
        maxOrder = false
      }
      val () = verifyHasseReciprocity ("Hasse(Q, d=6, maxOrder=false)", hasseQ6NonMax)
      val () = Expect.eq Int.toString ("Hasse(Q, d=6, maxOrder=false) idx", 6,
        fn () => CsAlg.index (hasseQ6NonMax, NONE))
      val () = Expect.eq R.toString ("Hasse(Q, d=6) hasse(2)=1/6", q (1, 6),
        fn () => CsAlg.hasse (hasseQ6NonMax, CsAlg.FinitePlace p2Q))
      val () = Expect.eq R.toString ("Hasse(Q, d=6) hasse(3)=1/3", q (1, 3),
        fn () => CsAlg.hasse (hasseQ6NonMax, CsAlg.FinitePlace p3Q))
      val () = Expect.eq R.toString ("Hasse(Q, d=6) hasse(inf0)=1/2", q (1, 2),
        fn () => CsAlg.hasse (hasseQ6NonMax, CsAlg.RealPlace 0))

      val hasseQ6_57 = CsAlg.initFromHasse {
        center = kQ, degree = 6,
        finiteHasse = [(p5Q, 1), (p7Q, 5)],
        realHasse = Vector.fromList [0],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q, d=6, 5&7, maxOrder=true)", hasseQ6_57)
      val () = Expect.eq Int.toString ("Hasse(Q, d=6, 5&7) idx", 6,
        fn () => CsAlg.index (hasseQ6_57, NONE))
      val () = Expect.eq R.toString ("Hasse(Q, d=6, 5&7) hasse(5)=1/6", q (1, 6),
        fn () => CsAlg.hasse (hasseQ6_57, CsAlg.FinitePlace p5Q))
      val () = Expect.eq R.toString ("Hasse(Q, d=6, 5&7) hasse(7)=5/6", q (5, 6),
        fn () => CsAlg.hasse (hasseQ6_57, CsAlg.FinitePlace p7Q))

      (* Hasse-defined CSAs over Q(i), Q(sqrt(5)), Q(zeta_7)^+ *)
      val prs5I = Ideal.primeDec (kI, z 5, NONE)
      val () = Expect.eq Int.toString ("5 splits in Q(i)", 2, fn () => List.length prs5I)
      val p5I0 = List.nth (prs5I, 0)
      val p5I1 = List.nth (prs5I, 1)
      val hasseI3 = CsAlg.initFromHasse {
        center = kI, degree = 3,
        finiteHasse = [(p5I0, 1), (p5I1, 2)],
        realHasse = Vector.fromList [],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q(i), d=3)", hasseI3)
      val () = Expect.eq R.toString ("Hasse(Q(i), d=3) hasse(p5_0)=1/3", q (1, 3),
        fn () => CsAlg.hasse (hasseI3, CsAlg.FinitePlace p5I0))
      val () = Expect.eq R.toString ("Hasse(Q(i), d=3) hasse(p5_1)=2/3", q (2, 3),
        fn () => CsAlg.hasse (hasseI3, CsAlg.FinitePlace p5I1))
      val () = Expect.eq IntInf.toString ("Hasse(Q(i), d=3) disc (PARI)",
        zStr "-24794911296000000000000", fn () => CsAlg.disc hasseI3)

      val p2S5 = firstPrimeAbove (kSqrt5, 2)
      val p3S5 = firstPrimeAbove (kSqrt5, 3)
      val hasseS5_4 = CsAlg.initFromHasse {
        center = kSqrt5, degree = 4,
        finiteHasse = [(p2S5, 1), (p3S5, 1)],
        realHasse = Vector.fromList [2, 0],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q(sqrt5), d=4)", hasseS5_4)
      val () = Expect.eq Int.toString ("Hasse(Q(sqrt5), d=4) idx", 4, fn () => CsAlg.index (hasseS5_4, NONE))
      val () = Expect.eq R.toString ("Hasse(Q(sqrt5), d=4) hasse(2)=1/4", q (1, 4),
        fn () => CsAlg.hasse (hasseS5_4, CsAlg.FinitePlace p2S5))
      val () = Expect.eq R.toString ("Hasse(Q(sqrt5), d=4) hasse(3)=1/4", q (1, 4),
        fn () => CsAlg.hasse (hasseS5_4, CsAlg.FinitePlace p3S5))
      val () = Expect.eq R.toString ("Hasse(Q(sqrt5), d=4) hasse(inf0)=1/2", q (1, 2),
        fn () => CsAlg.hasse (hasseS5_4, CsAlg.RealPlace 0))
      val () = Expect.eq R.toString ("Hasse(Q(sqrt5), d=4) hasse(inf1)=0", R.zero,
        fn () => CsAlg.hasse (hasseS5_4, CsAlg.RealPlace 1))

      val hasse7p2 = CsAlg.initFromHasse {
        center = k7Plus, degree = 2,
        finiteHasse = [],
        realHasse = Vector.fromList [1, 1, 0],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q(zeta_7)^+, d=2)", hasse7p2)
      val () = Expect.eq R.toString ("Hasse(Q(zeta_7)^+, d=2) hasse(inf0)=1/2", q (1, 2),
        fn () => CsAlg.hasse (hasse7p2, CsAlg.RealPlace 0))
      val () = Expect.eq R.toString ("Hasse(Q(zeta_7)^+, d=2) hasse(inf1)=1/2", q (1, 2),
        fn () => CsAlg.hasse (hasse7p2, CsAlg.RealPlace 1))
      val () = Expect.eq R.toString ("Hasse(Q(zeta_7)^+, d=2) hasse(inf2)=0", R.zero,
        fn () => CsAlg.hasse (hasse7p2, CsAlg.RealPlace 2))
      val () = Expect.eq IntInf.toString ("Hasse(Q(zeta_7)^+, d=2) disc (PARI -23612624896)",
        zStr "-23612624896", fn () => CsAlg.disc hasse7p2)

      (* Hasse-defined with index < degree: d = 4 with invariants (1/2, 1/2) => index = 2 *)
      val hasseQ4Idx2 = CsAlg.initFromHasse {
        center = kQ, degree = 4,
        finiteHasse = [(p2Q, 2), (p3Q, 2)],
        realHasse = Vector.fromList [0],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q, d=4, idx=2)", hasseQ4Idx2)
      val () = Expect.eq Int.toString ("Hasse(Q, d=4, idx=2) index = 2", 2,
        fn () => CsAlg.index (hasseQ4Idx2, NONE))
      val () = Expect.eq R.toString ("Hasse(Q, d=4, idx=2) hasse(2) = 1/2", q (1, 2),
        fn () => CsAlg.hasse (hasseQ4Idx2, CsAlg.FinitePlace p2Q))
    in
      ()
    end

  (* ---- 4. Splitting & Skolem-Noether ---- *)

  fun verifySplitIso (label : string, a : CsAlg.t) : unit =
    let
      val k = CsAlg.centerNf a
      val d = CsAlg.degree a
      val () = Expect.that (label ^ " isSplit", CsAlg.isSplit a)
      val phi =
        case CsAlg.split a of
          SOME f => f
        | NONE => raise Fail (label ^ ": split returned NONE")
      val bs = allBasisElts a
      val x = CsAlg.add (a, CsAlg.one a, List.nth (bs, Int.min (1, List.length bs - 1)))
      val y = CsAlg.add (a, List.nth (bs, Int.min (2, List.length bs - 1)), CsAlg.neg (a, CsAlg.one a))
      val mx = phi x
      val my = phi y
      val mxy = phi (CsAlg.mul (a, x, y))
      val mxpy = phi (CsAlg.add (a, x, y))
      val () = Expect.eq Int.toString (label ^ " matrix rows = d", d, fn () => Vector.length mx)
      val () = Expect.that (label ^ " phi(0) = 0", phi (CsAlg.zero a) = matZeroNf (k, d))
      val () = Expect.that (label ^ " phi(1) = I_d", phi (CsAlg.one a) = matIdNf (k, d))
      val () = Expect.that (label ^ " phi(x+y) = phi(x)+phi(y)", mxpy = matAddNf (k, mx, my))
      val () = Expect.that (label ^ " phi(x*y) = phi(x)*phi(y)", mxy = matMulNf (k, mx, my))
      val () = Expect.that (label ^ " tr(phi(x)) = trd(x)", matTraceNf (k, mx) = CsAlg.trace (a, x))
      val () = Expect.that (label ^ " det(phi(x)) = nrd(x)", matDetNf (k, mx) = CsAlg.norm (a, x))
      val () = List.app (fn b =>
        Expect.that (label ^ " phi(basisElt) <> 0", phi b <> matZeroNf (k, d))) bs
    in
      ()
    end

  fun testSplittingAndSkolemNoether () : unit =
    let
      val kQ = nfInit [1, 0]
      val kI = nfInit [1, 0, 1]
      val kSqrt5 = nfInit [1, 0, ~5]

      (* Split algebras over Q, Q(i), Q(sqrt(5)), d = 2, 3, 4 *)
      val q27 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, 2), b = nfFromInt (kQ, 7), maxOrder = true}
      val () = verifySplitIso ("split (2,7)_Q", q27)

      val relP3 = nfPolyInt (kQ, [~1, ~2, 1, 1])
      val aut3 = nfPolyInt (kQ, [~2, 0, 1])
      val cyc3Split = CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = aut3, b = nfFromInt (kQ, 1), maxOrder = true}
      val () = verifySplitIso ("split cyc3(b=1)", cyc3Split)

      val h11I = CsAlg.initQuaternion {center = kI, a = nfFromInt (kI, ~1), b = nfFromInt (kI, ~1), maxOrder = true}
      val () = verifySplitIso ("split (-1,-1)_Q(i)", h11I)

      val splitS5_3 = CsAlg.initFromHasse {
        center = kSqrt5, degree = 3, finiteHasse = [], realHasse = Vector.fromList [0, 0], maxOrder = true
      }
      val () = verifySplitIso ("split Hasse(Q(sqrt5), d=3)", splitS5_3)

      val splitQ4 = CsAlg.initFromHasse {
        center = kQ, degree = 4, finiteHasse = [], realHasse = Vector.fromList [0], maxOrder = true
      }
      val () = verifySplitIso ("split Hasse(Q, d=4)", splitQ4)

      (* Non-split algebras return split = NONE *)
      val h11 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, ~1), b = nfFromInt (kQ, ~1), maxOrder = true}
      val () = Expect.that ("(-1,-1)_Q split = NONE", not (Option.isSome (CsAlg.split h11)))

      (* splittingData and splittingField *)
      val (rnfS, sigmaS, bS) = CsAlg.splittingData h11
      val sf = CsAlg.splittingField h11
      val () = Expect.eq Int.toString ("splittingField abs deg = 2", 2, fn () => Nf.degree (Rnf.absNf sf))
      val () = Expect.eq Int.toString ("splittingData abs deg = 2", 2, fn () => Nf.degree (Rnf.absNf rnfS))
      val () = Expect.that ("splittingData aut matches CsAlg.aut", sigmaS = CsAlg.aut h11)
      val () = Expect.that ("splittingData b matches CsAlg.bElem", bS = CsAlg.bElem h11)

      (* Skolem-Noether conjugation check: phi(x) = v * x * v^-1 *)
      val bsH = allBasisElts h11
      val vH = CsAlg.add (h11, CsAlg.one h11,
        CsAlg.add (h11, List.nth (bsH, 1), CsAlg.add (h11, List.nth (bsH, 2), List.nth (bsH, 2))))
      val vHInv = valOf (CsAlg.invOpt (h11, vH))
      fun phiH x = CsAlg.mul (h11, vH, CsAlg.mul (h11, x, vHInv))
      val uH = CsAlg.skolemNoether (h11, phiH)
      val uHInv = valOf (CsAlg.invOpt (h11, uH))
      val () = List.app (fn b =>
        Expect.that ("skolemNoether (-1,-1)_Q conjugates basis",
          CsAlg.mul (h11, uH, CsAlg.mul (h11, b, uHInv)) = phiH b)) bsH

      (* Skolem-Noether on degree 3 cyclic division algebra *)
      val cyc3 = CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = aut3, b = nfFromInt (kQ, 2), maxOrder = true}
      val bs3 = allBasisElts cyc3
      val v3 = CsAlg.add (cyc3, CsAlg.one cyc3, CsAlg.add (cyc3, List.nth (bs3, 1), List.nth (bs3, 4)))
      val v3Inv = valOf (CsAlg.invOpt (cyc3, v3))
      fun phi3 x = CsAlg.mul (cyc3, v3, CsAlg.mul (cyc3, x, v3Inv))
      val u3 = CsAlg.skolemNoether (cyc3, phi3)
      val u3Inv = valOf (CsAlg.invOpt (cyc3, u3))
      val () = List.app (fn b =>
        Expect.that ("skolemNoether cyc3 conjugates basis",
          CsAlg.mul (cyc3, u3, CsAlg.mul (cyc3, b, u3Inv)) = phi3 b)) bs3
    in
      ()
    end

  (* ---- 5. Eichler orders, modPr / modPrLift, and lattice / transporter arithmetic ---- *)

  fun matMulFF (ff : FiniteField.field, m1 : FiniteField.elt vector vector,
                m2 : FiniteField.elt vector vector) : FiniteField.elt vector vector =
    let val fCtx = FiniteField.fieldCtx ff in
      MatCtx.mul (#ring fCtx) (m1, m2)
    end

  fun matAddFF (ff : FiniteField.field, m1 : FiniteField.elt vector vector,
                m2 : FiniteField.elt vector vector) : FiniteField.elt vector vector =
    let val fCtx = FiniteField.fieldCtx ff in
      MatCtx.add (#ring fCtx) (m1, m2)
    end

  fun matIdFF (ff : FiniteField.field, d : int) : FiniteField.elt vector vector =
    let
      val zFF = FiniteField.zero ff
      val oFF = FiniteField.one ff
    in
      Vector.tabulate (d, fn r => Vector.tabulate (d, fn c => if r = c then oFF else zFF))
    end

  fun checkModPr (label : string, a : CsAlg.t, pr : Nf.prime_ideal) : unit =
    let
      val mp = CsAlg.modPrInit (a, pr)
      val ff = FiniteField.init (#p pr, #f pr)
      val d = CsAlg.degree a
      val bs = allBasisElts a
      val x = CsAlg.add (a, CsAlg.one a, List.nth (bs, Int.min (1, List.length bs - 1)))
      val y = CsAlg.add (a, List.nth (bs, Int.min (2, List.length bs - 1)), List.nth (bs, 0))
      val mx = CsAlg.modPr (a, x, mp)
      val my = CsAlg.modPr (a, y, mp)
      val () = Expect.that (label ^ " modPr(1) = I_d", CsAlg.modPr (a, CsAlg.one a, mp) = matIdFF (ff, d))
      val () = Expect.that (label ^ " modPr(x+y) = mx + my",
        CsAlg.modPr (a, CsAlg.add (a, x, y), mp) = matAddFF (ff, mx, my))
      val () = Expect.that (label ^ " modPr(x*y) = mx * my",
        CsAlg.modPr (a, CsAlg.mul (a, x, y), mp) = matMulFF (ff, mx, my))
      val lifted = CsAlg.modPrLift (a, mx, mp)
      val () = Expect.that (label ^ " modPr(modPrLift(mx)) = mx",
        CsAlg.modPr (a, lifted, mp) = mx)
      val oALat = CsAlg.latHnf (a, RatMat.identity (RatMat.rows (CsAlg.basis a)))
      val () = Expect.that (label ^ " modPrLift lies in O_A",
        Option.isSome (CsAlg.latContains (a, oALat, lifted)))
    in
      ()
    end

  fun checkLatBasisAllIn (a : CsAlg.t, lat : CsAlg.lattice) : CsAlg.elt list =
    let
      val dimQ = RatMat.rows (CsAlg.basis a)
    in
      List.tabulate (dimQ, fn j =>
        CsAlg.latElement (a, lat, Vector.tabulate (dimQ, fn i => if i = j then z 1 else z 0)))
    end

  fun testEichlerModPrAndLattices () : unit =
    let
      val kQ = nfInit [1, 0]
      val kI = nfInit [1, 0, 1]

      val h11 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, ~1), b = nfFromInt (kQ, ~1), maxOrder = true}
      val relP3 = nfPolyInt (kQ, [~1, ~2, 1, 1])
      val aut3 = nfPolyInt (kQ, [~2, 0, 1])
      val cyc3 = CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = aut3, b = nfFromInt (kQ, 2), maxOrder = true}
      val h11I = CsAlg.initQuaternion {center = kI, a = nfFromInt (kI, ~1), b = nfFromInt (kI, ~1), maxOrder = true}

      (* 5a. modPrInit / modPr / modPrLift *)
      val p3Q = firstPrimeAbove (kQ, 3)
      val p5Q = firstPrimeAbove (kQ, 5)
      val () = checkModPr ("modPr (-1,-1)_Q at 3", h11, p3Q)
      val () = checkModPr ("modPr (-1,-1)_Q at 5", h11, p5Q)
      val () = checkModPr ("modPr cyc3 at 3", cyc3, p3Q)
      val p3I = firstPrimeAbove (kI, 3) (* inert, f = 2 *)
      val p5I = firstPrimeAbove (kI, 5) (* split, f = 1 *)
      val () = checkModPr ("modPr (-1,-1)_Q(i) at inert 3", h11I, p3I)
      val () = checkModPr ("modPr (-1,-1)_Q(i) at split 5", h11I, p5I)

      (* 5b. Eichler orders *)
      val oA = CsAlg.latHnf (h11, RatMat.identity 4)
      val eich3 = CsAlg.eichlerBasis (h11, Ideal.fromInt (kQ, z 3))
      val eich5 = CsAlg.eichlerBasis (h11, Ideal.fromInt (kQ, z 5))
      val eich9 = CsAlg.eichlerBasis (h11, Ideal.fromInt (kQ, z 9))
      val eich15 = CsAlg.eichlerBasis (h11, Ideal.fromInt (kQ, z 15))
      (* For d = 2, Eichler order of level p^e in M_2(Z_p) has index (p+1)*p^(e-1) or p^e?
         Here index in O_A = prod_{p^e || N} p^(e-1)*(p+1) or p^e depending on P^1 vs Borel;
         check it is an order containing 1, strictly inside O_A, closed under mul, and eich15 = eich3 cap eich5! *)
      val () = Expect.that ("eich3 <= O_A", Option.isSome (CsAlg.latSubset (h11, eich3, oA)))
      val () = Expect.that ("eich3 contains 1", Option.isSome (CsAlg.latContains (h11, eich3, CsAlg.one h11)))
      val () = Expect.that ("eich3 is an order (E * E = E)", CsAlg.latMul (h11, eich3, eich3) = eich3)
      val () = Expect.that ("eich5 is an order (E * E = E)", CsAlg.latMul (h11, eich5, eich5) = eich5)
      val () = Expect.that ("eich9 <= eich3", Option.isSome (CsAlg.latSubset (h11, eich9, eich3)))
      val () = Expect.that ("eich9 is an order", CsAlg.latMul (h11, eich9, eich9) = eich9)
      val () = Expect.that ("eich15 = eich3 cap eich5",
        CsAlg.latInter (h11, eich3, eich5) = eich15)
      val idx3 = CsAlg.latIndex (h11, eich3, oA)
      val idx5 = CsAlg.latIndex (h11, eich5, oA)
      val idx15 = CsAlg.latIndex (h11, eich15, oA)
      val () = Expect.that ("index(eich3) > 1", R.> (idx3, R.one))
      val () = Expect.eq R.toString ("[O_A : eich15] = [O_A : eich3] * [O_A : eich5]",
        R.* (idx3, idx5), fn () => idx15)

      (* Eichler order of cyc3 at level (5) *)
      val oA3 = CsAlg.latHnf (cyc3, RatMat.identity 9)
      val eichCyc5 = CsAlg.eichlerBasis (cyc3, Ideal.fromInt (kQ, z 5))
      val () = Expect.that ("cyc3 eich5 <= O_A", Option.isSome (CsAlg.latSubset (cyc3, eichCyc5, oA3)))
      val () = Expect.that ("cyc3 eich5 is an order", CsAlg.latMul (cyc3, eichCyc5, eichCyc5) = eichCyc5)

      (* Eichler order over Q(i) at prime above 5 *)
      val oAI = CsAlg.latHnf (h11I, RatMat.identity 8)
      val eichI5 = CsAlg.eichlerBasis (h11I, Ideal.fromPrime (kI, p5I))
      val () = Expect.that ("Q(i) eich(pr5) <= O_A", Option.isSome (CsAlg.latSubset (h11I, eichI5, oAI)))
      val () = Expect.that ("Q(i) eich(pr5) is an order", CsAlg.latMul (h11I, eichI5, eichI5) = eichI5)

      (* 5c. Lattice arithmetic & transporters in (-1, -1)_Q *)
      val bs = allBasisElts h11
      val gen1 = CsAlg.add (h11, CsAlg.one h11, List.nth (bs, 1))
      val gen2 = CsAlg.add (h11, CsAlg.eltFromNf (h11, nfFromInt (kQ, 2)), List.nth (bs, 2))
      val col1 = RatMat.fromRows (Vector.tabulate (4, fn r =>
        Vector.fromList [Vector.sub (CsAlg.algToBasis (h11, gen1), r)]))
      val col2 = RatMat.fromRows (Vector.tabulate (4, fn r =>
        Vector.fromList [Vector.sub (CsAlg.algToBasis (h11, gen2), r)]))
      (* 1-col latHnf constructs principal right ideal x * O_A *)
      val l1 = CsAlg.latHnf (h11, col1)
      val l2 = CsAlg.latHnf (h11, col2)
      val () = Expect.that ("gen1 in gen1 * O_A", Option.isSome (CsAlg.latContains (h11, l1, gen1)))
      val () = List.app (fn b =>
        let
          val prod = CsAlg.mul (h11, gen1, b)
        in
          case CsAlg.latContains (h11, l1, prod) of
            NONE => Expect.that ("gen1 * b in l1", false)
          | SOME cs => Expect.that ("latElement roundtrips latContains",
              CsAlg.latElement (h11, l1, cs) = prod)
        end) bs

      val lSum = CsAlg.latAdd (h11, l1, l2)
      val lCap = CsAlg.latInter (h11, l1, l2)
      val lProd = CsAlg.latMul (h11, l1, l2)
      val () = Expect.that ("l1 <= l1 + l2", Option.isSome (CsAlg.latSubset (h11, l1, lSum)))
      val () = Expect.that ("l2 <= l1 + l2", Option.isSome (CsAlg.latSubset (h11, l2, lSum)))
      val () = Expect.that ("l1 cap l2 <= l1", Option.isSome (CsAlg.latSubset (h11, lCap, l1)))
      val () = Expect.that ("l1 cap l2 <= l2", Option.isSome (CsAlg.latSubset (h11, lCap, l2)))
      val () = Expect.that ("l1 * l2 <= l1", Option.isSome (CsAlg.latSubset (h11, lProd, l1)))
      (* Second isomorphism theorem: [l1 + l2 : l1] = [l2 : l1 cap l2] *)
      val () = Expect.eq R.toString ("[l1+l2 : l1] = [l2 : l1 cap l2]",
        CsAlg.latIndex (h11, l1, lSum), fn () => CsAlg.latIndex (h11, lCap, l2))
      (* Not subset check *)
      val () = Expect.that ("O_A is not <= eich3", not (Option.isSome (CsAlg.latSubset (h11, oA, eich3))))

      (* Left and right transporters *)
      val ordL = CsAlg.latLeftTransporter (h11, l1, l1)
      val ordR = CsAlg.latRightTransporter (h11, l1, l1)
      val () = Expect.that ("O_L(l1) is an order", CsAlg.latMul (h11, ordL, ordL) = ordL)
      val () = Expect.that ("O_R(l1) is an order", CsAlg.latMul (h11, ordR, ordR) = ordR)
      val () = Expect.that ("O_L(l1) * l1 = l1", CsAlg.latMul (h11, ordL, l1) = l1)
      val () = Expect.that ("l1 * O_R(l1) = l1", CsAlg.latMul (h11, l1, ordR) = l1)
      (* Since l1 = gen1 * O_A is a right O_A-ideal, O_R(l1) = O_A *)
      val () = Expect.that ("O_R(gen1 * O_A) = O_A", ordR = oA)

      val tLeft = CsAlg.latLeftTransporter (h11, l1, l2)
      val tRight = CsAlg.latRightTransporter (h11, l1, l2)
      val () = Expect.that ("tLeft * l2 <= l1",
        Option.isSome (CsAlg.latSubset (h11, CsAlg.latMul (h11, tLeft, l2), l1)))
      val () = Expect.that ("l2 * tRight <= l1",
        Option.isSome (CsAlg.latSubset (h11, CsAlg.latMul (h11, l2, tRight), l1)))
      val () = List.app (fn x =>
        Expect.that ("element of tLeft satisfies x * gen2 in l1",
          Option.isSome (CsAlg.latContains (h11, l1, CsAlg.mul (h11, x, gen2)))))
        (checkLatBasisAllIn (h11, tLeft))
      val () = List.app (fn x =>
        Expect.that ("element of tRight satisfies gen2 * x in l1",
          Option.isSome (CsAlg.latContains (h11, l1, CsAlg.mul (h11, gen2, x)))))
        (checkLatBasisAllIn (h11, tRight))

      (* Also verify latHnf with full 4x4 scaled rational basis (1/2) * O_A *)
      val halfOA = CsAlg.latHnf (h11, RatMat.scale (q (1, 2), RatMat.identity 4))
      val () = Expect.eq R.toString ("[1/2 O_A : O_A] = 16", R.fromInt 16,
        fn () => CsAlg.latIndex (h11, oA, halfOA))
    in
      ()
    end

  (* ---- 6. Domain, dimension, and edge-case error checks ---- *)

  fun testErrorsAndEdgeCases () : unit =
    let
      val kQ = nfInit [1, 0]
      val kI = nfInit [1, 0, 1]
      val p2Q = firstPrimeAbove (kQ, 2)
      val p3Q = firstPrimeAbove (kQ, 3)

      val h11 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, ~1), b = nfFromInt (kQ, ~1), maxOrder = true}
      val relP3 = nfPolyInt (kQ, [~1, ~2, 1, 1])
      val aut3 = nfPolyInt (kQ, [~2, 0, 1])
      val cyc3 = CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = aut3, b = nfFromInt (kQ, 2), maxOrder = true}

      (* Invalid Hasse sum <> 0 mod 1 *)
      val () = expectMathError ("initFromHasse sum <> 0 mod 1", MathError.Domain, fn () =>
        CsAlg.initFromHasse {
          center = kQ, degree = 3,
          finiteHasse = [(p2Q, 1), (p3Q, 1)],
          realHasse = Vector.fromList [0],
          maxOrder = true
        })

      (* Invalid realHasse length *)
      val () = expectMathError ("initFromHasse wrong realHasse len", MathError.DimensionMismatch, fn () =>
        CsAlg.initFromHasse {
          center = kQ, degree = 2,
          finiteHasse = [(p2Q, 1), (p3Q, 1)],
          realHasse = Vector.fromList [0, 0],
          maxOrder = true
        })

      (* Odd degree with non-zero realHasse *)
      val () = expectMathError ("initFromHasse odd deg nonzero realHasse", MathError.Domain, fn () =>
        CsAlg.initFromHasse {
          center = kQ, degree = 3,
          finiteHasse = [],
          realHasse = Vector.fromList [1],
          maxOrder = true
        })

      (* initCyclic with b = 0 and non-automorphism *)
      val () = expectMathError ("initCyclic b = 0", MathError.Domain, fn () =>
        CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = aut3, b = Nf.zero kQ, maxOrder = true})
      val () = expectMathError ("initCyclic bad aut", MathError.Domain, fn () =>
        CsAlg.initCyclic {center = kQ, relPoly = relP3, aut = nfPolyInt (kQ, [1, 1]),
          b = nfFromInt (kQ, 2), maxOrder = true})

      (* initQuaternion with a = 0 or b = 0 *)
      val () = expectMathError ("initQuaternion a = 0", MathError.Domain, fn () =>
        CsAlg.initQuaternion {center = kQ, a = Nf.zero kQ, b = nfFromInt (kQ, ~1), maxOrder = true})
      val () = expectMathError ("initQuaternion b = 0", MathError.Domain, fn () =>
        CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, ~1), b = Nf.zero kQ, maxOrder = true})

      (* invOpt(0) = NONE *)
      val () = Expect.that ("invOpt(zero) = NONE", not (Option.isSome (CsAlg.invOpt (h11, CsAlg.zero h11))))

      (* Wrong basis lengths *)
      val () = expectMathError ("basisToAlg wrong len", MathError.DimensionMismatch, fn () =>
        CsAlg.basisToAlg (h11, intVec [1, 0]))
      val () = expectMathError ("quatToBasis on degree-3", MathError.Domain, fn () =>
        CsAlg.quatToBasis (cyc3, Vector.fromList [Nf.one kQ, Nf.zero kQ, Nf.zero kQ, Nf.zero kQ]))
      val () = expectMathError ("quatToBasis wrong len", MathError.DimensionMismatch, fn () =>
        CsAlg.quatToBasis (h11, Vector.fromList [Nf.one kQ, Nf.zero kQ]))
      val () = expectMathError ("basisToQuat on degree-3", MathError.Domain, fn () =>
        CsAlg.basisToQuat (cyc3, intVec [1, 0, 0, 0, 0, 0, 0, 0, 0]))

      (* modPrInit at ramified prime *)
      val () = expectMathError ("modPrInit at ramified p=2", MathError.Domain, fn () =>
        CsAlg.modPrInit (h11, p2Q))

      (* eichlerBasis at ramified prime or zero ideal *)
      val () = expectMathError ("eichlerBasis at ramified p=2", MathError.Domain, fn () =>
        CsAlg.eichlerBasis (h11, Ideal.fromPrime (kQ, p2Q)))
      val () = expectMathError ("eichlerBasis zero ideal", MathError.Domain, fn () =>
        CsAlg.eichlerBasis (h11, Ideal.fromInt (kQ, z 0)))

      (* latHnf and latElement dimension mismatch *)
      val () = expectMathError ("latHnf wrong row count", MathError.DimensionMismatch, fn () =>
        CsAlg.latHnf (h11, RatMat.identity 3))
      val oA = CsAlg.latHnf (h11, RatMat.identity 4)
      val () = expectMathError ("latElement wrong coord len", MathError.DimensionMismatch, fn () =>
        CsAlg.latElement (h11, oA, Vector.fromList [z 1, z 0]))

      (* skolemNoether on non-homomorphism *)
      val () = expectMathError ("skolemNoether non-homomorphism", MathError.Domain, fn () =>
        CsAlg.skolemNoether (h11, fn _ => CsAlg.zero h11))

      (* hasse RealPlace out of range *)
      val () = expectAnyMathError ("hasse RealPlace out of range", [MathError.Domain, MathError.DimensionMismatch], fn () =>
        CsAlg.hasse (h11, CsAlg.RealPlace 1))
      val () = expectAnyMathError ("hasse RealPlace on totally complex Q(i)", [MathError.Domain, MathError.DimensionMismatch], fn () =>
        let
          val h11I = CsAlg.initQuaternion {center = kI, a = nfFromInt (kI, ~1), b = nfFromInt (kI, ~1), maxOrder = true}
        in
          CsAlg.hasse (h11I, CsAlg.RealPlace 0)
        end)
    in
      ()
    end

  fun testHasseDeg6MaxOrder () : unit =
    let
      val kQ = nfInit [1, 0]
      val p2Q = firstPrimeAbove (kQ, 2)
      val p3Q = firstPrimeAbove (kQ, 3)
      val hasseQ6 = CsAlg.initFromHasse {
        center = kQ, degree = 6,
        finiteHasse = [(p2Q, 1), (p3Q, 2)],
        realHasse = Vector.fromList [3],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q, d=6, 2&3, maxOrder=true)", hasseQ6)
    in
      Expect.eq Int.toString ("Hasse(Q, d=6, 2&3) idx", 6, fn () => CsAlg.index (hasseQ6, NONE))
    end

  fun testGate2Regressions () : unit =
    let
      (* 1. initFromHasse over Q(zeta_5), d = 4, [(pr_2, 1), (pr_11, 3)] (maxOrder = false; gcd(f, m_pr) > 1) *)
      val kZeta5 = nfInit [1, 1, 1, 1, 1]
      val pr2Z5 = firstPrimeAbove (kZeta5, 2)
      val pr11Z5 = firstPrimeAbove (kZeta5, 11)
      val hasseZ5_4 = CsAlg.initFromHasse {
        center = kZeta5, degree = 4,
        finiteHasse = [(pr2Z5, 1), (pr11Z5, 3)],
        realHasse = Vector.fromList [],
        maxOrder = false
      }
      val () = verifyHasseReciprocity ("Hasse(Q(zeta_5), d=4)", hasseZ5_4)
      val () = Expect.eq Int.toString ("Hasse(Q(zeta_5), d=4) idx", 4,
        fn () => CsAlg.index (hasseZ5_4, NONE))
      val () = Expect.eq R.toString ("Hasse(Q(zeta_5), d=4) hasse(2)=1/4", q (1, 4),
        fn () => CsAlg.hasse (hasseZ5_4, CsAlg.FinitePlace pr2Z5))
      val () = Expect.eq R.toString ("Hasse(Q(zeta_5), d=4) hasse(11)=3/4", q (3, 4),
        fn () => CsAlg.hasse (hasseZ5_4, CsAlg.FinitePlace pr11Z5))

      (* 2. initFromHasse over Q(sqrt(-5)), d = 3 and d = 4 (maxOrder = true) *)
      val kSqrtM5 = nfInit [1, 0, 5]
      val pr2M5 = firstPrimeAbove (kSqrtM5, 2)
      val pr11M5 = firstPrimeAbove (kSqrtM5, 11)

      val hasseM5_3 = CsAlg.initFromHasse {
        center = kSqrtM5, degree = 3,
        finiteHasse = [(pr11M5, 1), (pr2M5, 2)],
        realHasse = Vector.fromList [],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q(sqrt(-5)), d=3)", hasseM5_3)
      val () = Expect.eq Int.toString ("Hasse(Q(sqrt(-5)), d=3) idx", 3,
        fn () => CsAlg.index (hasseM5_3, NONE))
      val () = Expect.eq R.toString ("Hasse(Q(sqrt(-5)), d=3) hasse(11)=1/3", q (1, 3),
        fn () => CsAlg.hasse (hasseM5_3, CsAlg.FinitePlace pr11M5))
      val () = Expect.eq R.toString ("Hasse(Q(sqrt(-5)), d=3) hasse(2)=2/3", q (2, 3),
        fn () => CsAlg.hasse (hasseM5_3, CsAlg.FinitePlace pr2M5))

      val hasseM5_4 = CsAlg.initFromHasse {
        center = kSqrtM5, degree = 4,
        finiteHasse = [(pr11M5, 1), (pr2M5, 3)],
        realHasse = Vector.fromList [],
        maxOrder = true
      }
      val () = verifyHasseReciprocity ("Hasse(Q(sqrt(-5)), d=4)", hasseM5_4)
      val () = Expect.eq Int.toString ("Hasse(Q(sqrt(-5)), d=4) idx", 4,
        fn () => CsAlg.index (hasseM5_4, NONE))
      val () = Expect.eq R.toString ("Hasse(Q(sqrt(-5)), d=4) hasse(11)=1/4", q (1, 4),
        fn () => CsAlg.hasse (hasseM5_4, CsAlg.FinitePlace pr11M5))
      val () = Expect.eq R.toString ("Hasse(Q(sqrt(-5)), d=4) hasse(2)=3/4", q (3, 4),
        fn () => CsAlg.hasse (hasseM5_4, CsAlg.FinitePlace pr2M5))

      (* 3. modPrInit/modPr/modPrLift at ramified base-field prime pr_2 in Q(sqrt(-5)) *)
      val splitM5_2 = CsAlg.initFromHasse {
        center = kSqrtM5, degree = 2,
        finiteHasse = [],
        realHasse = Vector.fromList [],
        maxOrder = true
      }
    in
      checkModPr ("modPr split Q(sqrt(-5)) at ramified pr_2", splitM5_2, pr2M5)
    end

  fun testAuditRegressions () : unit =
    let
      val kQ = nfInit [1, 0]
      val kI = nfInit [1, 0, 1]
      val p3Q = firstPrimeAbove (kQ, 3)
      val pr2I = firstPrimeAbove (kI, 2)
      val pr3I = firstPrimeAbove (kI, 3)

      (* 1. Degree-1 CSAs: initFromHasse and initCyclic (previously crashed with aut^d != identity) *)
      val deg1Q = CsAlg.initFromHasse {
        center = kQ, degree = 1, finiteHasse = [], realHasse = Vector.fromList [0], maxOrder = true
      }
      val deg1I = CsAlg.initFromHasse {
        center = kI, degree = 1, finiteHasse = [], realHasse = Vector.fromList [], maxOrder = true
      }
      val deg1Cyc = CsAlg.initCyclic {
        center = kQ,
        relPoly = nfPolyInt (kQ, [~3, 1]),
        aut = nfPolyInt (kQ, [0, 1]),
        b = nfFromInt (kQ, 5),
        maxOrder = true
      }
      val () =
        (Expect.eq Int.toString ("deg1Q degree", 1, fn () => CsAlg.degree deg1Q);
         Expect.eq IntInf.toString ("deg1Q disc", z 1, fn () => CsAlg.disc deg1Q);
         Expect.eq Int.toString ("deg1I degree", 1, fn () => CsAlg.degree deg1I);
         Expect.eq IntInf.toString ("deg1I disc", z ~4, fn () => CsAlg.disc deg1I);
         Expect.eq Int.toString ("deg1Cyc degree", 1, fn () => CsAlg.degree deg1Cyc);
         verifyHasseReciprocity ("deg1Q", deg1Q);
         verifyHasseReciprocity ("deg1I", deg1I);
         verifyHasseReciprocity ("deg1Cyc", deg1Cyc);
         verifySplitIso ("deg1Q", deg1Q);
         verifySplitIso ("deg1I", deg1I);
         verifySplitIso ("deg1Cyc", deg1Cyc);
         expectMathError ("deg1 initCyclic bogus aut", MathError.Domain, fn () =>
           CsAlg.initCyclic {
             center = kQ,
             relPoly = nfPolyInt (kQ, [~3, 1]),
             aut = nfPolyInt (kQ, [2]),
             b = nfFromInt (kQ, 1),
             maxOrder = false
           }))

      (* 2. Splitting with b <> 1 over K <> Q and degree-3 cyclic split with b = 8 *)
      val split23I = CsAlg.initQuaternion {
        center = kI, a = nfFromInt (kI, 2), b = nfFromInt (kI, 3), maxOrder = true
      }
      val cyc3Split8 = CsAlg.initCyclic {
        center = kQ,
        relPoly = nfPolyInt (kQ, [~1, ~2, 1, 1]),
        aut = nfPolyInt (kQ, [~2, 0, 1]),
        b = nfFromInt (kQ, 8),
        maxOrder = true
      }
      val () =
        (verifyHasseReciprocity ("(2,3)_Q(i)", split23I);
         Expect.that ("(2,3)_Q(i) isSplit", CsAlg.isSplit split23I);
         verifySplitIso ("(2,3)_Q(i)", split23I);
         verifyHasseReciprocity ("cyc3(b=8)", cyc3Split8);
         Expect.that ("cyc3(b=8) isSplit", CsAlg.isSplit cyc3Split8);
         verifySplitIso ("cyc3(b=8)", cyc3Split8))

      (* 3. initFromHasse over Q(i) with d=4, dyadic ramified pr_2 and inert pr_3 *)
      val hasseI4 = CsAlg.initFromHasse {
        center = kI, degree = 4,
        finiteHasse = [(pr3I, 1), (pr2I, 3)],
        realHasse = Vector.fromList [],
        maxOrder = false
      }
      val () =
        (verifyHasseReciprocity ("Hasse(Q(i), d=4, pr3 & pr2)", hasseI4);
         Expect.eq Int.toString ("Hasse(Q(i), d=4) idx", 4, fn () => CsAlg.index (hasseI4, NONE));
         Expect.eq R.toString ("Hasse(Q(i), d=4) hasse(pr3)=1/4", q (1, 4),
           fn () => CsAlg.hasse (hasseI4, CsAlg.FinitePlace pr3I));
         Expect.eq R.toString ("Hasse(Q(i), d=4) hasse(pr2)=3/4", q (3, 4),
           fn () => CsAlg.hasse (hasseI4, CsAlg.FinitePlace pr2I)))

      (* 4. skolemNoether on d=5 split CSA over Q (5^4 = 625 > 512 previously raised Budget) *)
      val splitQ5 = CsAlg.initFromHasse {
        center = kQ, degree = 5,
        finiteHasse = [],
        realHasse = Vector.fromList [0],
        maxOrder = false
      }
      val (g5, g5Inv) =
        let
          fun pick (idx : int) =
            let
              val cand = CsAlg.add (splitQ5, CsAlg.eltFromNf (splitQ5, nfFromInt (kQ, 7)), basisElt (splitQ5, idx))
            in
              case CsAlg.invOpt (splitQ5, cand) of
                SOME inv => (cand, inv)
              | NONE => pick (idx + 1)
            end
        in
          pick 1
        end
      fun phi5 (x : CsAlg.elt) : CsAlg.elt =
        CsAlg.mul (splitQ5, CsAlg.mul (splitQ5, g5, x), g5Inv)
      val u5 = CsAlg.skolemNoether (splitQ5, phi5)
      val () =
        (Expect.that ("skolemNoether d=5 invertible", Option.isSome (CsAlg.invOpt (splitQ5, u5)));
         List.app (fn idx =>
           let val b = basisElt (splitQ5, idx) in
             Expect.that ("skolemNoether d=5 u*b = phi(b)*u (idx=" ^ Int.toString idx ^ ")",
               CsAlg.mul (splitQ5, u5, b) = CsAlg.mul (splitQ5, phi5 b, u5))
           end) [0, 1, 5, 6, 12, 24])

      (* 5. makeIntegral on non-standard-identity rational multiplication table *)
      val halfM2NonStd = Vector.fromList [
        RatMat.scale (q (1, 2), ratMat [[1,0,0,0],[0,1,0,0],[0,0,0,0],[0,0,0,0]]),
        RatMat.scale (q (1, 2), ratMat [[0,0,1,0],[0,0,0,1],[0,0,0,0],[0,0,0,0]]),
        RatMat.scale (q (1, 2), ratMat [[0,0,0,0],[0,0,0,0],[1,0,0,0],[0,1,0,0]]),
        RatMat.scale (q (1, 2), ratMat [[0,0,0,0],[0,0,0,0],[0,0,1,0],[0,0,0,1]])
      ]
      val (intTabsNS, denNS) = CsAlg.makeIntegral (halfM2NonStd, false)
      val (maxTabsNS, maxDenNS) = CsAlg.makeIntegral (halfM2NonStd, true)
      val () =
        (Expect.that ("makeIntegral non-std denom >= 1", IntInf.> (denNS, z 0));
         Expect.that ("makeIntegral non-std associative",
           AssocAlg.isAssociative (Vector.map RatMat.fromIntMat intTabsNS, NONE));
         Expect.that ("makeIntegral non-std maxOrder denom >= 1", IntInf.> (maxDenNS, z 0));
         Expect.that ("makeIntegral non-std maxOrder associative",
           AssocAlg.isAssociative (Vector.map RatMat.fromIntMat maxTabsNS, NONE)))

      (* 6. relMulTable consistency with CsAlg.mul *)
      val h11 = CsAlg.initQuaternion {center = kQ, a = nfFromInt (kQ, ~1), b = nfFromInt (kQ, ~1), maxOrder = true}
      val rmt = CsAlg.relMulTable h11
      val () =
        (Expect.eq Int.toString ("relMulTable len = d^2", 4, fn () => Vector.length rmt);
         Expect.that ("relMulTable matches identity e0*e_c = e_c",
           let
             val m0 = Vector.sub (rmt, 0)
             fun chk (r, c) =
               if r >= 4 then true
               else if c >= 4 then chk (r + 1, 0)
               else if Vector.sub (Vector.sub (m0, r), c) = (if r = c then Nf.one kQ else Nf.zero kQ)
                    then chk (r, c + 1)
               else false
           in
             chk (0, 0)
           end))

      (* 7. modPrInit terminates cleanly on non-maximal order at unramified prime *)
      val h11NonMax = CsAlg.initQuaternion {
        center = kQ, a = nfFromInt (kQ, ~1), b = nfFromInt (kQ, ~9), maxOrder = false
      }
      val () = expectAnyMathError ("modPrInit non-maximal order at p=3",
        [MathError.Domain, MathError.Singular], fn () => CsAlg.modPrInit (h11NonMax, p3Q))

      (* 8. Budget & cross-algebra dimension mismatch guards *)
      val oAH11 = CsAlg.latHnf (h11, RatMat.identity 4)
      val oACyc3 = CsAlg.latHnf (cyc3Split8, RatMat.identity 9)
      val mpH11 = CsAlg.modPrInit (h11, p3Q)
      val splitFn23 =
        case CsAlg.split split23I of
          SOME f => f
        | NONE => raise Fail "expected split23I to split"
      val () =
        (expectMathError ("initFromHasse budget d=30", MathError.Budget, fn () =>
           CsAlg.initFromHasse {center = kQ, degree = 30, finiteHasse = [],
             realHasse = Vector.fromList [0], maxOrder = false});
         expectMathError ("newPrec prec = 0", MathError.Budget, fn () => CsAlg.newPrec (h11, 0));
         expectMathError ("newPrec prec < 0", MathError.Budget, fn () => CsAlg.newPrec (h11, ~16));
         expectMathError ("add elt deg mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.add (h11, CsAlg.one h11, CsAlg.one cyc3Split8));
         expectMathError ("sub elt center mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.sub (h11, CsAlg.one h11, CsAlg.one split23I));
         expectMathError ("mul elt deg mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.mul (h11, CsAlg.one h11, CsAlg.one cyc3Split8));
         expectMathError ("neg elt deg mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.neg (h11, CsAlg.one cyc3Split8));
         expectMathError ("pow elt deg mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.pow (h11, CsAlg.one cyc3Split8, z 2));
         expectMathError ("invOpt elt deg mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.invOpt (h11, CsAlg.one cyc3Split8));
         expectMathError ("norm elt deg mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.norm (h11, CsAlg.one cyc3Split8));
         expectMathError ("trace elt deg mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.trace (h11, CsAlg.one cyc3Split8));
         expectMathError ("charPoly elt deg mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.charPoly (h11, CsAlg.one cyc3Split8));
         expectMathError ("split closure elt mismatch", MathError.DimensionMismatch, fn () =>
           splitFn23 (CsAlg.one h11));
         expectMathError ("eltFromNf center mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.eltFromNf (h11, Nf.one kI));
         expectMathError ("hasse FinitePlace center mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.hasse (h11, CsAlg.FinitePlace pr2I));
         expectMathError ("modPrInit prime center mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.modPrInit (h11, pr2I));
         expectMathError ("modPr mp mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.modPr (cyc3Split8, CsAlg.one cyc3Split8, mpH11));
         expectMathError ("modPrLift mp mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.modPrLift (cyc3Split8, CsAlg.modPr (h11, CsAlg.one h11, mpH11), mpH11));
         expectMathError ("eichlerBasis ideal center mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.eichlerBasis (h11, Ideal.fromPrime (kI, pr3I)));
         expectMathError ("latAdd lattice dim mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.latAdd (h11, oAH11, oACyc3));
         expectMathError ("latInter lattice dim mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.latInter (h11, oAH11, oACyc3));
         expectMathError ("latMul lattice dim mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.latMul (h11, oAH11, oACyc3));
         expectMathError ("latContains lattice dim mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.latContains (h11, oACyc3, CsAlg.one h11));
         expectMathError ("latElement lattice dim mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.latElement (h11, oACyc3, Vector.fromList [z 1, z 0, z 0, z 0]));
         expectMathError ("latIndex lattice dim mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.latIndex (h11, oAH11, oACyc3));
         expectMathError ("latSubset lattice dim mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.latSubset (h11, oAH11, oACyc3));
         expectMathError ("latLeftTransporter lattice dim mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.latLeftTransporter (h11, oAH11, oACyc3));
         expectMathError ("latRightTransporter lattice dim mismatch", MathError.DimensionMismatch, fn () =>
           CsAlg.latRightTransporter (h11, oAH11, oACyc3)))
    in
      ()
    end

  fun testRelQuatHook () : unit =
    let
      fun quatTables (a : int, b : int) : RatMat.t vector =
        Vector.fromList [
          ratMat [[1,0,0,0], [0,1,0,0], [0,0,1,0], [0,0,0,1]],
          ratMat [[0,a,0,0], [1,0,0,0], [0,0,0,a], [0,0,1,0]],
          ratMat [[0,0,b,0], [0,0,0,~b], [1,0,0,0], [0,~1,0,0]],
          ratMat [[0,0,0,~a*b], [0,0,b,0], [0,~a,0,0], [1,0,0,0]]
        ]
      fun polyQuotTables (fCoeffs : int list) : RatMat.t vector =
        let
          val d = List.length fCoeffs - 1
          val cVec = Vector.fromList fCoeffs
          val mx = RatMat.fromRows (Vector.tabulate (d, fn k =>
            Vector.tabulate (d, fn j =>
              if j < d - 1 then (if k = j + 1 then R.one else R.zero)
              else R.fromInt (~ (Vector.sub (cVec, k))))))
          fun powMat (m : RatMat.t, k : int) : RatMat.t =
            if k = 0 then RatMat.identity d else RatMat.mul (m, powMat (m, k - 1))
        in
          Vector.tabulate (d, fn i => powMat (mx, i))
        end
      val mat2Std = Vector.fromList [
        ratMat [[1,0,0,0], [0,1,0,0], [0,0,1,0], [0,0,0,1]],
        ratMat [[0,0,1,0], [1,0,0,1], [0,0,0,0], [0,0,~1,0]],
        ratMat [[0,0,0,0], [0,0,0,0], [1,0,0,0], [0,1,0,0]],
        ratMat [[0,0,0,0], [0,0,0,0], [0,0,1,0], [1,0,0,1]]
      ]
      fun applyMat (m : RatMat.t, x : AssocAlg.elt) : AssocAlg.elt =
        let
          val vx = AssocAlg.toCoords x
          val rows = RatMat.rows m
          val cols = RatMat.cols m
        in
          AssocAlg.fromCoords (Vector.tabulate (rows, fn i =>
            let
              fun loop (j, acc) =
                if j >= cols then acc
                else loop (j + 1, R.+ (acc, R.* (RatMat.sub (m, i, j), Vector.sub (vx, j))))
            in
              loop (0, R.zero)
            end))
        end
      fun verifyHookIsom (label : string, al1 : AssocAlg.t, al2 : AssocAlg.t, isoOpt : RatMat.t option) : unit =
        case isoOpt of
          NONE => Expect.fail (label ^ ": expected SOME isomorphism, got NONE")
        | SOME m =>
            let
              val d = AssocAlg.dim al1
              val one1 = #one (AssocAlg.ringCtx al1)
              val one2 = #one (AssocAlg.ringCtx al2)
              val basis1 = List.tabulate (d, fn i =>
                AssocAlg.fromCoords (Vector.tabulate (d, fn j => if i = j then R.one else R.zero)))
            in
              Expect.eq Int.toString (label ^ " full rank", d, fn () => RatMat.rank m);
              Expect.that (label ^ " phi(1) = 1", applyMat (m, one1) = one2);
              List.app (fn ei =>
                List.app (fn ej =>
                  let
                    val lhs = applyMat (m, AssocAlg.mul (al1, ei, ej))
                    val rhs = AssocAlg.mul (al2, applyMat (m, ei), applyMat (m, ej))
                  in
                    if lhs <> rhs then Expect.fail (label ^ " not multiplicative") else ()
                  end) basis1) basis1;
              Expect.that (label ^ " verified algebra isomorphism", true)
            end

      val aSqrt2 = AssocAlg.tableInit (polyQuotTables [~2, 0, 1], NONE)
      val aSqrt8 = AssocAlg.tableInit (polyQuotTables [~8, 0, 1], NONE)
      val aHm1m1 = AssocAlg.tableInit (quatTables (~1, ~1), NONE)
      val aHm1m2 = AssocAlg.tableInit (quatTables (~1, ~2), NONE)
      val aHm5m5 = AssocAlg.tableInit (quatTables (~5, ~5), NONE)
      val aM2Q = AssocAlg.tableInit (mat2Std, NONE)

      val qSqrt2H11 = AssocAlg.tensor (aSqrt2, aHm1m1)
      val qSqrt8H12 = AssocAlg.tensor (aSqrt8, aHm1m2)
      val qSqrt2H55 = AssocAlg.tensor (aSqrt2, aHm5m5)
      val qSqrt2M2 = AssocAlg.tensor (aSqrt2, aM2Q)
      val qSqrt8M2 = AssocAlg.tensor (aSqrt8, aM2Q)
    in
      Expect.that ("relQuatHook isDivision Q(sqrt2)(x)H(-1,-1) = true",
        AssocAlg.isDivisionWithHook CsAlg.relQuatHook qSqrt2H11);
      Expect.that ("relQuatHook isDivision Q(sqrt2)(x)M2(Q) = false",
        not (AssocAlg.isDivisionWithHook CsAlg.relQuatHook qSqrt2M2));
      Expect.that ("relQuatHook raw isDivision returns NONE on non-quat",
        not (Option.isSome (#isDivision CsAlg.relQuatHook aSqrt2)));
      verifyHookIsom ("relQuatHook Q(sqrt2)(x)H(-1,-1) ~= Q(sqrt8)(x)H(-1,-2)",
        qSqrt2H11, qSqrt8H12, AssocAlg.isIsomWithHook CsAlg.relQuatHook (qSqrt2H11, qSqrt8H12));
      verifyHookIsom ("relQuatHook Q(sqrt2)(x)H(-1,-1) ~= Q(sqrt2)(x)H(-5,-5)",
        qSqrt2H11, qSqrt2H55, AssocAlg.isIsomWithHook CsAlg.relQuatHook (qSqrt2H11, qSqrt2H55));
      Expect.that ("relQuatHook Q(sqrt2)(x)H(-1,-1) !~= Q(sqrt2)(x)M2(Q)",
        not (Option.isSome (AssocAlg.isIsomWithHook CsAlg.relQuatHook (qSqrt2H11, qSqrt2M2))));
      verifyHookIsom ("relQuatHook split Q(sqrt2)(x)M2(Q) ~= Q(sqrt8)(x)M2(Q)",
        qSqrt2M2, qSqrt8M2, AssocAlg.isIsomWithHook CsAlg.relQuatHook (qSqrt2M2, qSqrt8M2))
    end

  val tests =
    Test.describe "math/csa/cs_alg"
      [Test.it "init-bases-and-conversions" testInitBasesAndConversions,
       Test.it "arithmetic-norm-trace-charpoly" testArithmeticNormTraceCharPoly,
       Test.it "hasse-invariants-and-hilbert-reciprocity" testHasseInvariantsAndHilbertReciprocity,
       Test.it "hasse-d6-max-order" testHasseDeg6MaxOrder,
       Test.it "splitting-and-skolem-noether" testSplittingAndSkolemNoether,
       Test.it "eichler-modpr-and-lattices" testEichlerModPrAndLattices,
       Test.it "errors-and-edge-cases" testErrorsAndEdgeCases,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "audit-regressions" testAuditRegressions,
       Test.it "rel-quat-hook" testRelQuatHook]
end

structure CsAlgTestMain =
  Main (struct val name = "math/csa/cs_alg" val tests = CsAlgTest.tests end)
val () = CsAlgTestMain.main ()
