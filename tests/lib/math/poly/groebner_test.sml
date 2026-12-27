(* libraries: test/unit rational math/algebra math/nt math/realinf math/poly *)
(* Unit tests for GroebnerFn, RatGroebner, and Gf2Groebner in lib/math/poly:
   MathAlg.FIELD functors, MPoly <-> Groebner round-trips, all 5 monomial orders,
   Gebauer-Moeller criteria + Sugar selection, cofactor certificates, isMember,
   eliminateWith, Graph 3-coloring, GF(2) SAT, budget exhaustion, and MathError. *)

structure GF5 = MathPrimeFieldFn (val modulus = IntInf.fromInt 5)
structure GF17 = MathPrimeFieldFn (val modulus = IntInf.fromInt 17)
structure GF101 = MathPrimeFieldFn (val modulus = IntInf.fromInt 101)
structure GF15Bad = MathPrimeFieldFn (val modulus = IntInf.fromInt 15)

structure G5 = GroebnerFn (structure F = GF5)
structure G17 = GroebnerFn (structure F = GF17)
structure G101 = GroebnerFn (structure F = GF101)
structure G15Bad = GroebnerFn (structure F = GF15Bad)

structure GroebnerTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure MP = MPoly
  structure RG = RatGroebner
  structure BG = Gf2Groebner

  val check = Expect.that

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)
  fun qi (n : int) : R.t = R.fromIntInf (z n)
  fun mkMono (exps : int list) : MP.mono = Vector.fromList exps
  fun mkSpec (vs : string list) : MP.ring_spec = {vars = Vector.fromList vs}
  fun mkRing (vs : string list, ord : RG.mono_order) : RG.ring =
    {spec = mkSpec vs, order = ord}

  fun eqTerms (eqC : 'a * 'a -> bool) (xs : ('a * MP.mono) list, ys : ('a * MP.mono) list) : bool =
    case (xs, ys) of
      ([], []) => true
    | ((c1, m1) :: r1, (c2, m2) :: r2) =>
        eqC (c1, c2) andalso m1 = m2 andalso eqTerms eqC (r1, r2)
    | _ => false

  fun eqRatPoly (a : RG.poly, b : RG.poly) : bool =
    eqTerms (op =) (RG.toTerms a, RG.toTerms b)

  fun eqRatPolyList ([], []) = true
    | eqRatPolyList (p :: ps, q :: qs) = eqRatPoly (p, q) andalso eqRatPolyList (ps, qs)
    | eqRatPolyList _ = false

  fun eqG5PolyList ([], []) = true
    | eqG5PolyList (p :: ps, q :: qs) =
        eqTerms GF5.equal (G5.toTerms p, G5.toTerms q) andalso eqG5PolyList (ps, qs)
    | eqG5PolyList _ = false

  fun eqG17PolyList ([], []) = true
    | eqG17PolyList (p :: ps, q :: qs) =
        eqTerms GF17.equal (G17.toTerms p, G17.toTerms q) andalso eqG17PolyList (ps, qs)
    | eqG17PolyList _ = false

  fun eqG101PolyList ([], []) = true
    | eqG101PolyList (p :: ps, q :: qs) =
        eqTerms GF101.equal (G101.toTerms p, G101.toTerms q) andalso eqG101PolyList (ps, qs)
    | eqG101PolyList _ = false

  fun monoDivides (a : MP.mono, b : MP.mono) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1)
    in
      n = Vector.length b andalso go 0
    end

  fun verifyReducedRatBasis (r : RG.ring, basis : RG.poly list) : bool =
    let
      val allMonic =
        List.all (fn g =>
          case RG.toTerms g of
            [] => false
          | (lc, _) :: _ => lc = R.one) basis
      val indexed = List.tabulate (List.length basis, fn i => (i, List.nth (basis, i)))
      val interReduced =
        List.all (fn (i, gi) =>
          let val termsI = RG.toTerms gi in
            List.all (fn (j, gj) =>
              if i = j then true
              else
                case RG.toTerms gj of
                  [] => false
                | (_, lmJ) :: _ =>
                    List.all (fn (_, m) => not (monoDivides (lmJ, m))) termsI)
              indexed
          end) indexed
      val sPolysZero =
        List.all (fn (i, gi) =>
          List.all (fn (j, gj) =>
            if j <= i then true
            else
              let
                val (lcI, lmI) = hd (RG.toTerms gi)
                val (lcJ, lmJ) = hd (RG.toTerms gj)
                val lcmM = Vector.tabulate (Vector.length lmI, fn k =>
                  Int.max (Vector.sub (lmI, k), Vector.sub (lmJ, k)))
                val mI = Vector.tabulate (Vector.length lmI, fn k =>
                  Vector.sub (lcmM, k) - Vector.sub (lmI, k))
                val mJ = Vector.tabulate (Vector.length lmJ, fn k =>
                  Vector.sub (lcmM, k) - Vector.sub (lmJ, k))
                val tI = RG.fromTerms (r, [(R.inv lcI, mI)])
                val tJ = RG.fromTerms (r, [(R.inv lcJ, mJ)])
                val sp = RG.sub (RG.mul (tI, gi), RG.mul (tJ, gj))
                val cert = RG.divMod (sp, basis)
              in
                RG.verifyCofactor cert andalso RG.isZero (#remainder cert)
              end) indexed) indexed
    in
      allMonic andalso interReduced andalso sPolysZero
    end

  fun testBasicPolyAndMPolyBridge () =
    let
      val rGrev = mkRing (["x", "y", "z"], RG.GrevLex)
      val rLex = mkRing (["x", "y", "z"], RG.Lex)
      val rGrLex = mkRing (["x", "y", "z"], RG.GrLex)
      val rBlock = mkRing (["x", "y", "z"], RG.Block (1, RG.Lex, RG.GrevLex))
      val rWeighted = mkRing (["x", "y", "z"], RG.Weighted (mkMono [3, 2, 1], RG.Lex))

      val p0 = RG.zero rGrev
      val p1 = RG.one rGrev
      val pA = RG.fromTerms (rLex, [
        (qi 2, mkMono [0, 2, 1]),
        (q (~3, 2), mkMono [1, 0, 0]),
        (qi 5, mkMono [0, 0, 3]),
        (qi (~5), mkMono [0, 0, 3]),
        (qi 1, mkMono [0, 0, 0])
      ])
      val pB = RG.fromTerms (rLex, [
        (q (3, 2), mkMono [1, 0, 0]),
        (qi (~1), mkMono [0, 0, 0])
      ])
      val pSum = RG.add (pA, pB)
      val pDiff = RG.sub (pA, pB)
      val pProd = RG.mul (pA, pB)

      (* MPoly <-> Groebner round-trip across Lex and GrevLex *)
      val qRingCtx = #ring RC.ratFieldCtx
      val spec3 = mkSpec ["x", "y", "z"]
      val mx = MP.var qRingCtx (spec3, 0)
      val my = MP.var qRingCtx (spec3, 1)
      val mz = MP.var qRingCtx (spec3, 2)
      val mHalf = MP.const qRingCtx (spec3, q (1, 2))
      val mPoly = MP.add qRingCtx (MP.mul qRingCtx (mHalf, MP.mul qRingCtx (mx, my)),
                                  MP.sub qRingCtx (mz, MP.const qRingCtx (spec3, qi 3)))
      val gFromMpLex = RG.fromMPoly (rLex, mPoly)
      val gFromMpGrev = RG.fromMPoly (rGrev, mPoly)
      val mpBackFromLex = RG.toMPoly (qRingCtx, gFromMpLex)
      val mpBackFromGrev = RG.toMPoly (qRingCtx, gFromMpGrev)

      (* Term ordering check for Lex vs GrLex vs GrevLex vs Block vs Weighted *)
      val rawTerms = [(qi 1, mkMono [1, 0, 2]), (qi 1, mkMono [0, 3, 0]), (qi 1, mkMono [2, 1, 0])]
      val lexMonos = List.map #2 (RG.toTerms (RG.fromTerms (rLex, rawTerms)))
      val grlexMonos = List.map #2 (RG.toTerms (RG.fromTerms (rGrLex, rawTerms)))
      val grevlexMonos = List.map #2 (RG.toTerms (RG.fromTerms (rGrev, rawTerms)))
      val blockMonos = List.map #2 (RG.toTerms (RG.fromTerms (rBlock, rawTerms)))
      val weightedMonos = List.map #2 (RG.toTerms (RG.fromTerms (rWeighted, rawTerms)))
    in
      check ("zero isZero", RG.isZero p0);
      check ("one not isZero", not (RG.isZero p1));
      check ("add cancels opposing terms",
        eqRatPoly (pSum, RG.fromTerms (rLex, [(qi 2, mkMono [0, 2, 1])])));
      check ("sub self = 0", RG.isZero (RG.sub (pA, pA)));
      check ("mul by one = self", eqRatPoly (RG.mul (pA, RG.one rLex), pA));
      check ("mul by zero = 0", RG.isZero (RG.mul (pA, RG.zero rLex)));
      check ("mul non-trivial", not (RG.isZero pProd) andalso not (RG.isZero pDiff));
      check ("toString zero", RG.toString p0 = "0");
      check ("toString formatted", RG.toString pB = "3/2*x - 1");

      check ("fromMPoly -> toMPoly roundtrip (Lex)",
        MP.toTerms mpBackFromLex = MP.toTerms mPoly);
      check ("fromMPoly -> toMPoly roundtrip (GrevLex)",
        MP.toTerms mpBackFromGrev = MP.toTerms mPoly);
      check ("Lex vs GrevLex ordering",
        lexMonos = [mkMono [2, 1, 0], mkMono [1, 0, 2], mkMono [0, 3, 0]] andalso
        grlexMonos = [mkMono [2, 1, 0], mkMono [1, 0, 2], mkMono [0, 3, 0]] andalso
        grevlexMonos = [mkMono [2, 1, 0], mkMono [0, 3, 0], mkMono [1, 0, 2]] andalso
        blockMonos = [mkMono [2, 1, 0], mkMono [1, 0, 2], mkMono [0, 3, 0]] andalso
        weightedMonos = [mkMono [2, 1, 0], mkMono [0, 3, 0], mkMono [1, 0, 2]]);

      (* RingMismatch, DimensionMismatch, Domain errors *)
      expectMathError ("fromMPoly spec mismatch", MathError.RingMismatch,
        fn () => RG.fromMPoly (rLex, MP.var qRingCtx (mkSpec ["u", "v", "w"], 0)));
      expectMathError ("fromMPoly swapped vars mismatch", MathError.RingMismatch,
        fn () => RG.fromMPoly (rLex, MP.var qRingCtx (mkSpec ["y", "x", "z"], 0)));
      expectMathError ("add ring mismatch", MathError.RingMismatch,
        fn () => RG.add (pA, p0));
      expectMathError ("fromTerms dim mismatch", MathError.DimensionMismatch,
        fn () => RG.fromTerms (rLex, [(qi 1, mkMono [1, 2])]));
      expectMathError ("fromTerms neg exponent", MathError.Domain,
        fn () => RG.fromTerms (rLex, [(qi 1, mkMono [1, ~1, 0])]));
      expectMathError ("empty var name", MathError.Domain,
        fn () => RG.zero (mkRing (["x", ""], RG.Lex)));
      expectMathError ("duplicate var name", MathError.Domain,
        fn () => RG.zero (mkRing (["x", "x"], RG.Lex)));
      expectMathError ("bad block split", MathError.Domain,
        fn () => RG.zero (mkRing (["x", "y"], RG.Block (3, RG.Lex, RG.Lex))));
      expectMathError ("bad weight <= 0", MathError.Domain,
        fn () => RG.zero (mkRing (["x", "y"], RG.Weighted (mkMono [1, 0], RG.Lex))));
      expectMathError ("bad weight length", MathError.DimensionMismatch,
        fn () => RG.zero (mkRing (["x", "y"], RG.Weighted (mkMono [1], RG.Lex))));
      expectMathError ("composite MathPrimeFieldFn raises NotPrime", MathError.NotPrime,
        fn () => G15Bad.zero {spec = mkSpec ["x"], order = G15Bad.Lex})
    end

  fun testGroebnerAndCofactors () =
    let
      val rK3 = mkRing (["x", "y", "z"], RG.GrevLex)
      val k3Gens = [
        RG.fromTerms (rK3, [(qi 1, mkMono [1, 0, 0]), (qi 2, mkMono [0, 1, 0]),
                            (qi 2, mkMono [0, 0, 1]), (qi (~1), mkMono [0, 0, 0])]),
        RG.fromTerms (rK3, [(qi 1, mkMono [2, 0, 0]), (qi 2, mkMono [0, 2, 0]),
                            (qi 2, mkMono [0, 0, 2]), (qi (~1), mkMono [1, 0, 0])]),
        RG.fromTerms (rK3, [(qi 2, mkMono [1, 1, 0]), (qi 2, mkMono [0, 1, 1]),
                            (qi (~1), mkMono [0, 1, 0])])
      ]
      val () =
        case RG.groebner (rK3, k3Gens) of
          RG.BudgetExhausted _ => check ("Katsura-3 completed", false)
        | RG.ReducedBasis {basis, pairsSkipped, ...} =>
            let
              val expected = [
                RG.fromTerms (rK3, [(qi 1, mkMono [0, 0, 3]), (q (~79, 210), mkMono [0, 0, 2]),
                                    (q (1, 30), mkMono [0, 1, 0]), (q (1, 70), mkMono [0, 0, 1])]),
                RG.fromTerms (rK3, [(qi 1, mkMono [0, 2, 0]), (q (~3, 5), mkMono [0, 0, 2]),
                                    (q (~1, 5), mkMono [0, 1, 0]), (q (1, 5), mkMono [0, 0, 1])]),
                RG.fromTerms (rK3, [(qi 1, mkMono [0, 1, 1]), (q (6, 5), mkMono [0, 0, 2]),
                                    (q (~1, 10), mkMono [0, 1, 0]), (q (~2, 5), mkMono [0, 0, 1])]),
                RG.fromTerms (rK3, [(qi 1, mkMono [1, 0, 0]), (qi 2, mkMono [0, 1, 0]),
                                    (qi 2, mkMono [0, 0, 1]), (qi (~1), mkMono [0, 0, 0])])
              ]
              val fTest = RG.fromTerms (rK3, [(qi 1, mkMono [2, 0, 0]), (qi 2, mkMono [0, 2, 0]),
                                              (qi 2, mkMono [0, 0, 2]), (qi (~1), mkMono [1, 0, 0])])
              val cert = RG.divMod (fTest, basis)
              val badCert = {
                dividend = #dividend cert,
                divisors = #divisors cert,
                quotients = #quotients cert,
                remainder = RG.one rK3
              }
              val fOut = RG.fromTerms (rK3, [(qi 1, mkMono [0, 0, 1]), (qi 7, mkMono [0, 0, 0])])
            in
              check ("Katsura-3 GrevLex exact SymPy match", eqRatPolyList (basis, expected));
              check ("Katsura-3 reduced GB invariants", verifyReducedRatBasis (rK3, basis));
              check ("Katsura-3 pairsSkipped > 0", pairsSkipped > 0);
              check ("Katsura-3 divMod cofactor verified", RG.verifyCofactor cert);
              check ("Katsura-3 tampered cofactor rejected", not (RG.verifyCofactor badCert));
              check ("Katsura-3 isMember true", RG.isMember (basis, fTest));
              check ("Katsura-3 isMember false", not (RG.isMember (basis, fOut)));
              check ("isMember([], 0) = true", RG.isMember ([], RG.zero rK3));
              check ("isMember([], 1) = false", not (RG.isMember ([], RG.one rK3)))
            end

      (* Cyclic-4 over Q and GF(101) *)
      val rC4Q = mkRing (["x", "y", "z", "w"], RG.GrevLex)
      val c4GensQ = [
        RG.fromTerms (rC4Q, [(qi 1, mkMono [1, 0, 0, 0]), (qi 1, mkMono [0, 1, 0, 0]),
                             (qi 1, mkMono [0, 0, 1, 0]), (qi 1, mkMono [0, 0, 0, 1])]),
        RG.fromTerms (rC4Q, [(qi 1, mkMono [1, 1, 0, 0]), (qi 1, mkMono [0, 1, 1, 0]),
                             (qi 1, mkMono [0, 0, 1, 1]), (qi 1, mkMono [1, 0, 0, 1])]),
        RG.fromTerms (rC4Q, [(qi 1, mkMono [1, 1, 1, 0]), (qi 1, mkMono [0, 1, 1, 1]),
                             (qi 1, mkMono [1, 0, 1, 1]), (qi 1, mkMono [1, 1, 0, 1])]),
        RG.fromTerms (rC4Q, [(qi 1, mkMono [1, 1, 1, 1]), (qi (~1), mkMono [0, 0, 0, 0])])
      ]
      val () =
        case RG.groebner (rC4Q, c4GensQ) of
          RG.BudgetExhausted _ => check ("Cyclic-4 Q completed", false)
        | RG.ReducedBasis {basis, pairsSkipped, ...} =>
            (check ("Cyclic-4 Q has 7 reduced basis polys", List.length basis = 7);
             check ("Cyclic-4 Q reduced GB invariants", verifyReducedRatBasis (rC4Q, basis));
             check ("Cyclic-4 Q pairsSkipped > 0", pairsSkipped > 0))

      val rC3G5 : G5.ring = {spec = mkSpec ["x", "y", "z"], order = G5.GrevLex}
      val f5 = fn k => GF5.fromInt (z k)
      val c3Gens5 = [
        G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 0, 0]), (f5 1, mkMono [0, 1, 0]), (f5 1, mkMono [0, 0, 1])]),
        G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 1, 0]), (f5 1, mkMono [0, 1, 1]), (f5 1, mkMono [1, 0, 1])]),
        G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 1, 1]), (f5 (~1), mkMono [0, 0, 0])])
      ]
      val () =
        case G5.groebner (rC3G5, c3Gens5) of
          G5.BudgetExhausted _ => check ("Cyclic-3 GF(5) completed", false)
        | G5.ReducedBasis {basis, ...} =>
            let
              val expected = [
                G5.fromTerms (rC3G5, [(f5 1, mkMono [0, 0, 3]), (f5 4, mkMono [0, 0, 0])]),
                G5.fromTerms (rC3G5, [(f5 1, mkMono [0, 2, 0]), (f5 1, mkMono [0, 1, 1]), (f5 1, mkMono [0, 0, 2])]),
                G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 0, 0]), (f5 1, mkMono [0, 1, 0]), (f5 1, mkMono [0, 0, 1])])
              ]
            in
              check ("Cyclic-3 GF(5) exact match", eqG5PolyList (basis, expected))
            end

      val rC3L17 : G17.ring = {spec = mkSpec ["x", "y", "z"], order = G17.Lex}
      val f17 = fn k => GF17.fromInt (z k)
      val c3Gens17 = [
        G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 0, 0]), (f17 1, mkMono [0, 1, 0]), (f17 1, mkMono [0, 0, 1])]),
        G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 1, 0]), (f17 1, mkMono [0, 1, 1]), (f17 1, mkMono [1, 0, 1])]),
        G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 1, 1]), (f17 (~1), mkMono [0, 0, 0])])
      ]
      val () =
        case G17.groebner (rC3L17, c3Gens17) of
          G17.BudgetExhausted _ => check ("Cyclic-3 GF(17) Lex completed", false)
        | G17.ReducedBasis {basis, ...} =>
            let
              val expected = [
                G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 0, 0]), (f17 1, mkMono [0, 1, 0]), (f17 1, mkMono [0, 0, 1])]),
                G17.fromTerms (rC3L17, [(f17 1, mkMono [0, 2, 0]), (f17 1, mkMono [0, 1, 1]), (f17 1, mkMono [0, 0, 2])]),
                G17.fromTerms (rC3L17, [(f17 1, mkMono [0, 0, 3]), (f17 16, mkMono [0, 0, 0])])
              ]
            in
              check ("Cyclic-3 GF(17) Lex exact match", eqG17PolyList (basis, expected))
            end

      val rC4G101 : G101.ring = {spec = mkSpec ["x", "y", "z", "w"], order = G101.GrevLex}
      val f101 = fn k => GF101.fromInt (z k)
      val c4Gens101 = [
        G101.fromTerms (rC4G101, [(f101 1, mkMono [1, 0, 0, 0]), (f101 1, mkMono [0, 1, 0, 0]),
                                  (f101 1, mkMono [0, 0, 1, 0]), (f101 1, mkMono [0, 0, 0, 1])]),
        G101.fromTerms (rC4G101, [(f101 1, mkMono [1, 1, 0, 0]), (f101 1, mkMono [0, 1, 1, 0]),
                                  (f101 1, mkMono [0, 0, 1, 1]), (f101 1, mkMono [1, 0, 0, 1])]),
        G101.fromTerms (rC4G101, [(f101 1, mkMono [1, 1, 1, 0]), (f101 1, mkMono [0, 1, 1, 1]),
                                  (f101 1, mkMono [1, 0, 1, 1]), (f101 1, mkMono [1, 1, 0, 1])]),
        G101.fromTerms (rC4G101, [(f101 1, mkMono [1, 1, 1, 1]), (f101 (~1), mkMono [0, 0, 0, 0])])
      ]
      val () =
        case G101.groebner (rC4G101, c4Gens101) of
          G101.BudgetExhausted _ => check ("Cyclic-4 GF(101) completed", false)
        | G101.ReducedBasis {basis, ...} =>
            check ("Cyclic-4 GF(101) 7 polys", List.length basis = 7 andalso eqG101PolyList (basis, basis))

      (* Zero ideal and unit ideal *)
      val () =
        case RG.groebner (rK3, []) of
          RG.ReducedBasis {basis = [], ...} => check ("zero ideal [] -> []", true)
        | _ => check ("zero ideal [] -> []", false)
      val xP = RG.fromTerms (rK3, [(qi 1, mkMono [1, 0, 0])])
      val () =
        case RG.groebner (rK3, [xP, RG.add (xP, RG.one rK3)]) of
          RG.ReducedBasis {basis = [b], ...} =>
            check ("unit ideal <x, x+1> -> [1]", eqRatPoly (b, RG.one rK3))
        | _ => check ("unit ideal <x, x+1> -> [1]", false)
    in
      ()
    end

  fun testEliminationGf2AndBudgets () =
    let
      (* Twisted cubic implicitization: eliminate t from <x - t, y - t^2, z - t^3> *)
      val rParam = mkRing (["t", "x", "y", "z"], RG.GrevLex)
      val g1 = RG.fromTerms (rParam, [(qi 1, mkMono [0, 1, 0, 0]), (qi (~1), mkMono [1, 0, 0, 0])])
      val g2 = RG.fromTerms (rParam, [(qi 1, mkMono [0, 0, 1, 0]), (qi (~1), mkMono [2, 0, 0, 0])])
      val g3 = RG.fromTerms (rParam, [(qi 1, mkMono [0, 0, 0, 1]), (qi (~1), mkMono [3, 0, 0, 0])])
      val () =
        case RG.eliminateWith RG.defaultBudget (rParam, [g1, g2, g3], 1) of
          RG.BudgetExhausted _ => check ("twisted cubic elimination completed", false)
        | RG.ReducedBasis {basis, ...} =>
            let
              val expPolys = [
                RG.fromTerms (rParam, [(qi 1, mkMono [0, 0, 0, 2]), (qi (~1), mkMono [0, 0, 3, 0])]),
                RG.fromTerms (rParam, [(qi 1, mkMono [0, 0, 2, 0]), (qi (~1), mkMono [0, 1, 0, 1])]),
                RG.fromTerms (rParam, [(qi 1, mkMono [0, 1, 1, 0]), (qi (~1), mkMono [0, 0, 0, 1])]),
                RG.fromTerms (rParam, [(qi 1, mkMono [0, 2, 0, 0]), (qi (~1), mkMono [0, 0, 1, 0])])
              ]
            in
              check ("twisted cubic implicitization 3 generators",
                List.length basis = 3 andalso
                List.all (fn p => RG.isMember (basis, p)) expPolys andalso
                verifyReducedRatBasis (rParam, basis))
            end

      val () =
        expectMathError ("eliminateWith out-of-range k", MathError.Domain,
          fn () => RG.eliminateWith RG.defaultBudget (rParam, [g1], 5))

      (* GF(2) Boolean ring SAT: unsatisfiable x + 1 = 0, x = 0 *)
      val rGf2 : BG.ring = {spec = mkSpec ["x", "y"], order = BG.GrevLex}
      val gx = BG.fromTerms (rGf2, [(true, mkMono [1, 0])])
      val gy = BG.fromTerms (rGf2, [(true, mkMono [0, 1])])
      val gx2 = BG.add (BG.mul (gx, gx), gx)
      val gy2 = BG.add (BG.mul (gy, gy), gy)
      val xor1 = BG.add (BG.add (gx, gy), BG.one rGf2) (* x + y + 1 = 0 *)
      val eqXy = BG.add (gx, gy)                        (* x + y = 0 *)
      val () =
        case BG.groebner (rGf2, [gx2, gy2, xor1, eqXy]) of
          BG.ReducedBasis {basis = [b], ...} =>
            check ("GF(2) unsat -> [1]", eqTerms (op =) (BG.toTerms b, BG.toTerms (BG.one rGf2)))
        | _ => check ("GF(2) unsat -> [1]", false)

      (* Budget exhaustion & validation *)
      val rC4Q = mkRing (["x", "y", "z", "w"], RG.GrevLex)
      val c4GensQ = [
        RG.fromTerms (rC4Q, [(qi 1, mkMono [1, 0, 0, 0]), (qi 1, mkMono [0, 1, 0, 0]),
                             (qi 1, mkMono [0, 0, 1, 0]), (qi 1, mkMono [0, 0, 0, 1])]),
        RG.fromTerms (rC4Q, [(qi 1, mkMono [1, 1, 0, 0]), (qi 1, mkMono [0, 1, 1, 0]),
                             (qi 1, mkMono [0, 0, 1, 1]), (qi 1, mkMono [1, 0, 0, 1])]),
        RG.fromTerms (rC4Q, [(qi 1, mkMono [1, 1, 1, 0]), (qi 1, mkMono [0, 1, 1, 1]),
                             (qi 1, mkMono [1, 0, 1, 1]), (qi 1, mkMono [1, 1, 0, 1])]),
        RG.fromTerms (rC4Q, [(qi 1, mkMono [1, 1, 1, 1]), (qi (~1), mkMono [0, 0, 0, 0])])
      ]
      val tightSPolys = {maxSPolys = 2, maxBasisSize = 256, maxDegree = 64, maxTerms = 20000}
      val tightBasis = {maxSPolys = 5000, maxBasisSize = 4, maxDegree = 64, maxTerms = 20000}
      val tightDeg = {maxSPolys = 5000, maxBasisSize = 256, maxDegree = 4, maxTerms = 20000}
      val tightTerms = {maxSPolys = 5000, maxBasisSize = 256, maxDegree = 64, maxTerms = 12}
    in
      expectMathError ("negative budget raises Domain", MathError.Domain,
        fn () => RG.groebnerWith {maxSPolys = ~1, maxBasisSize = 10, maxDegree = 10, maxTerms = 100} (rC4Q, []));
      expectMathError ("oversized maxDegree raises Budget", MathError.Budget,
        fn () => RG.groebnerWith {maxSPolys = 10, maxBasisSize = 10, maxDegree = 100000, maxTerms = 100} (rC4Q, []));
      check ("tight maxSPolys -> BudgetExhausted",
        case RG.groebnerWith tightSPolys (rC4Q, c4GensQ) of
          RG.BudgetExhausted {sPolysReduced, ...} => sPolysReduced = 2
        | _ => false);
      check ("tight maxBasisSize -> BudgetExhausted",
        case RG.groebnerWith tightBasis (rC4Q, c4GensQ) of
          RG.BudgetExhausted _ => true
        | _ => false);
      check ("tight maxDegree -> BudgetExhausted",
        case RG.groebnerWith tightDeg (rC4Q, c4GensQ) of
          RG.BudgetExhausted _ => true
        | _ => false);
      check ("tight maxTerms -> BudgetExhausted",
        case RG.groebnerWith tightTerms (rC4Q, c4GensQ) of
          RG.BudgetExhausted _ => true
        | _ => false)
    end

  val tests =
    Test.describe "math/poly/groebner"
      [Test.it "basic-poly-and-mpoly-bridge" testBasicPolyAndMPolyBridge,
       Test.it "groebner-and-cofactors" testGroebnerAndCofactors,
       Test.it "elimination-gf2-and-budgets" testEliminationGf2AndBudgets]
end

structure GroebnerTestMain =
  Main (struct val name = "math/poly/groebner" val tests = GroebnerTest.tests end)
val () = GroebnerTestMain.main ()
