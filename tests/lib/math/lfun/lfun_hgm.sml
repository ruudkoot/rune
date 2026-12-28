(* libraries: test/unit rational math/algebra math/nt math/poly math/linalg math/realinf math/nf math/curve math/modform math/lfun *)
(* M29 black-box acceptance tests for lib/math/lfun: LFun & Hgm. *)

structure LFunHgmTest =
struct
  structure R = Rational
  structure Z = IntInf
  structure IP = IntPoly
  structure RP = RatPoly
  structure IM = IntMat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure CE = ComplexElem
  structure BA = BallAnalysis
  structure BL = BallLinAlg
  structure LS = LSeries
  structure ZS = ZnStar
  structure AG = AbelianGroup
  structure MF = ModForm

  val P = 96
  val P64 = 64
  val PL = 40
  val PHI = 128

  fun z (n : int) : Z.int = Z.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intPoly (cs : int list) : IP.t =
    IP.fromCoeffs (Vector.fromList (List.map z cs))

  fun ratPolyVec (cs : int list) : R.t vector =
    PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.fromList (List.map R.fromInt cs))

  fun boolVec (bs : bool list) : bool vector = Vector.fromList bs

  fun parseRB (prec : int, s : string) : RB.t =
    case RB.fromString prec s of
      SOME b => b
    | NONE => Expect.fail ("bad RealBall literal: " ^ s)

  fun parseCB (prec : int, reStr : string, imStr : string) : CB.t =
    CB.rect (parseRB (prec, reStr), parseRB (prec, imStr))

  fun expectRBClose (label : string, prec : int, tolExp : int, actual : RB.t, expected : RB.t) : unit =
    let
      val diff = RB.abs (RB.sub prec (actual, expected))
      val tol = RB.mul2Exp (RB.one, z tolExp)
    in
      if RB.isFinite actual andalso RB.provablyLe (diff, tol) then
        Expect.that (label, true)
      else
        Expect.that
          (label ^ ": actual=" ^ RB.toString {digits = 20, mode = RB.FmtBall} actual ^
           ", expected=" ^ RB.toString {digits = 20, mode = RB.FmtBall} expected,
           false)
    end

  fun expectCBClose (label : string, prec : int, tolExp : int, actual : CB.t, expected : CB.t) : unit =
    let
      val diff = CB.abs prec (CB.sub prec (actual, expected))
      val tol = RB.mul2Exp (RB.one, z tolExp)
    in
      if CB.isFinite actual andalso RB.provablyLe (diff, tol) then
        Expect.that (label, true)
      else
        Expect.that
          (label ^ ": actual=" ^ CB.toString {digits = 20, mode = RB.FmtBall} actual ^
           ", expected=" ^ CB.toString {digits = 20, mode = RB.FmtBall} expected,
           false)
    end

  fun expectAnPrefix (label : string, prec : int, expected : CB.t list, l : LFun.t) : unit =
    let
      val n = List.length expected
      val got = LFun.an prec (l, n)
      fun checkIdx i =
        expectCBClose (label ^ "[" ^ Int.toString (i + 1) ^ "]", prec, ~50,
          Vector.sub (got, i), List.nth (expected, i))
    in
      Expect.eq Int.toString (label ^ " len", n, fn () => Vector.length got);
      List.tabulate (n, checkIdx);
      ()
    end

  fun expectAnIntPrefix (label : string, prec : int, expected : int list, l : LFun.t) : unit =
    expectAnPrefix (label, prec, List.map CB.fromInt expected, l)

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

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": expected " ^ mathErrorKindStr expected ^
        ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun expectAnyMathError (label : string, kinds : MathError.kind list, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if List.exists (fn k => k = kind) kinds then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun initL (prec : int, l : LFun.t, center : R.t, halfW : int, tMax : int, deriv : int) : LS.ldata =
    LS.init prec (LFun.toSpec l, {
      center = RB.fromRational prec center,
      halfWidth = RB.fromInt halfW,
      tMax = if tMax = 0 then RB.zero else RB.fromInt tMax,
      derivOrder = deriv
    })

  fun initLHw0 (prec : int, l : LFun.t, center : R.t) : LS.ldata =
    LS.init prec (LFun.toSpec l, {
      center = RB.fromRational prec center,
      halfWidth = RB.zero,
      tMax = RB.zero,
      derivOrder = 0
    })

  fun costCheck (prec : int, l : LFun.t, center : R.t) : unit =
    let
      val c = LS.cost prec (LFun.toSpec l, {
        center = RB.fromRational prec center,
        halfWidth = RB.zero,
        tMax = RB.zero,
        derivOrder = 0
      })
    in
      Expect.that ("LSeries.cost terms > 0", #terms c > 0 andalso #workBits c >= prec)
    end

  fun conrey (n : int, m : int) : ZS.group * ZS.dchar =
    let
      val g = ZS.init (z n)
    in
      (g, ZS.conreyChar (g, z m))
    end

  fun mkCurveQ (a1 : int, a2 : int, a3 : int, a4 : int, a6 : int) : Ell.curve_q =
    Ell.initQ {
      model = {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3,
               a4 = R.fromInt a4, a6 = R.fromInt a6},
      prec = P
    }

  fun kroneckerSymbol (d : Z.int, p : Z.int) : Z.int =
    if Z.rem (d, p) = z 0 then z 0
    else if p = z 2 then
      let val m8 = Z.mod (d, z 8)
      in if m8 = z 1 orelse m8 = z 7 then z 1 else z ~1 end
    else
      let
        val halfP = Z.quot (Z.- (p, z 1), z 2)
        fun powMod (a, e, m) =
          let
            fun loop (b, k, acc) =
              if k = z 0 then acc
              else
                let
                  val acc' = if Z.rem (k, z 2) = z 1 then Z.mod (Z.* (acc, b), m) else acc
                  val b' = Z.mod (Z.* (b, b), m)
                in
                  loop (b', Z.quot (k, z 2), acc')
                end
          in
            loop (Z.mod (a, m), e, z 1)
          end
        val r = powMod (d, halfP, p)
      in
        if r = z 1 then z 1 else z ~1
      end

  (* ======================================================================== *)
  (* 1. LFun: create, riemannZeta, large, zeros, conductor                    *)
  (* ======================================================================== *)

  fun testZetaCreateLargeConductor () =
    let
      val lz = LFun.riemannZeta ()
      val pz = LFun.params lz
      val hz = LS.init 48 (LFun.toSpec lz, {
        center = RB.fromRational 48 (q (1, 2)),
        halfWidth = RB.fromInt 2,
        tMax = RB.fromInt 15,
        derivOrder = 0
      })
      val feqZ = LS.checkFeq 48 (hz, NONE)
      val z2 = LS.eval 48 (hz, CB.fromInt 2, 0)
      val z3 = LS.eval 48 (hz, CB.fromInt 3, 0)
      val zHalf = LS.eval 48 (hz, CB.fromRational 48 (q (1, 2)), 0)
      val ordZ = LS.orderZero 48 (hz, NONE)
      val zerosZ = LS.zeros 48 (hz, (RB.fromInt 14, RB.fromRational 48 (q (29, 2))))

      (* Reference values from PARI/GP *)
      val refZ2 = parseCB (48, "1.644934066848226436472415166646025189219", "0")
      val refZ3 = parseCB (48, "1.202056903159594285399738161511449990765", "0")
      val refZHalf = parseCB (48, "-1.460354508809586812889499152515298012467", "0")
      val refZero1 = parseRB (48, "14.13472514173469379045725198356247027078")

      (* LFun.large at t = 50 and t = 100 *)
      val s50 = CB.rect (RB.fromRational PHI (q (1, 2)), RB.fromInt 50)
      val s100 = CB.rect (RB.fromRational PHI (q (1, 2)), RB.fromInt 100)
      val large50 = LFun.large PHI (lz, s50)
      val large100 = LFun.large PHI (lz, s100)
      val ref50 = parseCB (PHI, "-0.08171210832097997504819314680222547174054",
                                "0.3307921940386612955878152740144968974933")
      val ref100 = parseCB (PHI, "2.692619885681324090476096470521590577063",
                                 "-0.02038602960259816177072685329832152099173")

      (* LFun.create wrapping a custom LSeries.spec for chi_{-4} *)
      val customChi4Spec : LS.spec = {
        an = fn _ => fn n => Vector.tabulate (n, fn i =>
          let val k = i + 1
          in
            if k mod 2 = 0 then CB.zero
            else if k mod 4 = 1 then CB.one
            else CB.neg CB.one
          end),
        dualAn = NONE,
        gammaShifts = [CB.one],
        weight = 1,
        conductor = RB.fromInt 4,
        rootNumber = SOME CB.one,
        poles = []
      }
      val lCustom = LFun.create customChi4Spec
      val hCustom = initL (P64, lCustom, q (1, 2), 2, 0, 0)
      val vCustom1 = LS.eval P64 (hCustom, CB.one, 0)
      val refPi4 = CB.fromRealBall (RB.mul2Exp (RC.pi (P64 + 32), z ~2))

      (* LFun.conductor numerical recovery on 11a1 and chi_{-4} with perturbed conductor *)
      val ell11 = mkCurveQ (0, ~1, 1, ~10, ~20)
      val spec11 = LFun.toSpec (LFun.fromEll ell11)
      val spec11Perturbed : LS.spec = {
        an = #an spec11,
        dualAn = #dualAn spec11,
        gammaShifts = #gammaShifts spec11,
        weight = #weight spec11,
        conductor = RB.fromInt 1,
        rootNumber = NONE,
        poles = #poles spec11
      }
      val cond11Opt = LFun.conductor PL (LFun.create spec11Perturbed, SOME (z 1, z 300))
      val specChi4Perturbed : LS.spec = {
        an = #an customChi4Spec,
        dualAn = NONE,
        gammaShifts = #gammaShifts customChi4Spec,
        weight = 1,
        conductor = RB.fromInt 1,
        rootNumber = NONE,
        poles = []
      }
      val cond4Opt = LFun.conductor PL (LFun.create specChi4Perturbed, SOME (z 2, z 6))
      val specZeta = LFun.toSpec lz
      val specZetaPerturbed : LS.spec = {
        an = #an specZeta,
        dualAn = #dualAn specZeta,
        gammaShifts = #gammaShifts specZeta,
        weight = #weight specZeta,
        conductor = RB.fromInt 5,
        rootNumber = NONE,
        poles = #poles specZeta
      }
      val lZetaPerturbed = LFun.create specZetaPerturbed
      val condZeta10Opt = LFun.conductor PL (lZetaPerturbed, SOME (z 1, z 10))
      val condZeta300Opt = LFun.conductor PL (lZetaPerturbed, SOME (z 1, z 300))
    in
      expectRBClose ("zeta conductor = 1", P64, ~50, #conductor pz, RB.one);
      Expect.eq Int.toString ("zeta weight = 1", 1, fn () => #weight pz);
      Expect.eq Int.toString ("zeta gammaShifts len = 1", 1, fn () => List.length (#gammaShifts pz));
      expectAnIntPrefix ("zeta an", P64, [1, 1, 1, 1, 1, 1, 1, 1, 1, 1], lz);
      Expect.that ("zeta checkFeq < -22", feqZ < ~22);
      expectCBClose ("zeta(2)", 48, ~30, #value z2, refZ2);
      expectCBClose ("zeta(3)", 48, ~30, #value z3, refZ3);
      expectCBClose ("zeta(1/2)", 48, ~30, #value zHalf, refZHalf);
      Expect.eq Int.toString ("zeta orderZero(1/2) = 0", 0, fn () => #order (#value ordZ));
      Expect.eq Int.toString ("zeta zeros(14..14.5) count = 1", 1, fn () => List.length (#value zerosZ));
      expectRBClose ("zeta zero #1", 48, ~24, List.nth (#value zerosZ, 0), refZero1);

      expectCBClose ("large zeta(1/2 + 50i)", PHI, ~40, #value large50, ref50);
      expectCBClose ("large zeta(1/2 + 100i)", PHI, ~40, #value large100, ref100);

      Expect.that ("create(chi4) checkFeq < -25", LS.checkFeq P64 (hCustom, NONE) < ~25);
      expectCBClose ("create(chi4) L(1) = pi/4", P64, ~35, #value vCustom1, refPi4);
      Expect.eq Int.toString ("toSpec(create) weight = 1", 1, fn () => #weight (LFun.toSpec lCustom));

      Expect.eq (fn opt => case opt of SOME n => Z.toString n | NONE => "NONE")
        ("conductor(11a1, 1..300) = SOME 11", SOME (z 11), fn () => cond11Opt);
      Expect.eq (fn opt => case opt of SOME n => Z.toString n | NONE => "NONE")
        ("conductor(chi_{-4}) = SOME 4", SOME (z 4), fn () => cond4Opt);
      Expect.eq (fn opt => case opt of SOME n => Z.toString n | NONE => "NONE")
        ("conductor(zeta perturbed, 1..10) = SOME 1", SOME (z 1), fn () => condZeta10Opt);
      Expect.eq (fn opt => case opt of SOME n => Z.toString n | NONE => "NONE")
        ("conductor(zeta perturbed, 1..300) = SOME 1", SOME (z 1), fn () => condZeta300Opt)
    end

  (* ======================================================================== *)
  (* 2. LFun: fromDirichlet, fromNf, fromHecke, fromGChar                     *)
  (* ======================================================================== *)

  fun testDirichletNfHeckeGChar () =
    let
      (* Dirichlet odd primitive mod 4 (Conrey 3) and even/complex mod 5 (Conrey 4, 2) *)
      val lChi4 = LFun.fromDirichlet (conrey (4, 3))
      val hChi4 = initL (P64, lChi4, q (1, 2), 2, 0, 0)
      val lChi5Even = LFun.fromDirichlet (conrey (5, 4))
      val hChi5Even = initL (P64, lChi5Even, q (1, 2), 2, 0, 0)
      val lChi5Odd4 = LFun.fromDirichlet (conrey (5, 2))
      val hChi5Odd4 = initL (P64, lChi5Odd4, q (1, 2), 2, 0, 0)

      val refChi4L1 = parseCB (P64, "0.7853981633974483096156608458198757210493", "0")
      val refChi5EvenL1 = parseCB (P64, "0.4304089409640040388894332329506054254246", "0")
      val refChi5EvenL2 = parseCB (P64, "0.7062114032597409699310031757625640276602", "0")
      val refChi5Odd4L1 = parseCB (P64, "0.8648062659772099672311820658586233370383",
                                     "0.2041530661383851461940023066482593028632")

      (* Dedekind zeta: Q(i), Q(sqrt(5)), Q(2^(1/3)), Q(2^(1/4)) *)
      val nfQi = Nf.init {poly = intPoly [1, 0, 1], prec = P64, partialMaxOrder = false}
      val nfQ5 = Nf.init {poly = intPoly [~1, ~1, 1], prec = P64, partialMaxOrder = false}
      val nfCube2 = Nf.init {poly = intPoly [~2, 0, 0, 1], prec = P64, partialMaxOrder = false}
      val nfQuart2 = Nf.init {poly = intPoly [~2, 0, 0, 0, 1], prec = P64, partialMaxOrder = false}

      val lQi = LFun.fromNf nfQi
      val lQ5 = LFun.fromNf nfQ5
      val lCube2 = LFun.fromNf nfCube2
      val lQuart2 = LFun.fromNf nfQuart2

      val hQi = initL (P64, lQi, q (1, 2), 2, 0, 0)
      val hQ5 = initL (P64, lQ5, q (1, 2), 2, 0, 0)

      val refQi2 = CB.fromRealBall (RB.mul P64 (RB.divide P64 (RB.sqr P64 (RC.pi (P64 + 32)), RB.fromInt 6), RC.catalan (P64 + 32)))

      (* Hecke L-function: ray class character of Q(sqrt(-23)) mod (1), h = 3 *)
      val bnf23 = Bnf.certify (Bnf.init {poly = intPoly [6, 1, 1], prec = P, tech = NONE})
      val k23 = Bnf.nf bnf23
      val r23 = Bnr.init (bnf23, (Ideal.fromInt (k23, z 1), boolVec []), true)
      val grp23 = Bnr.group r23
      val trivSub23 = List.hd (AG.subgroupList {bound = SOME (z 3), exactIndex = true} grp23)
      val chars23 = Bnr.charList (r23, trivSub23, NONE)
      val chi23 =
        case List.find (fn c => AG.charOrder (grp23, c) = z 3) chars23 of
          SOME c => c
        | NONE => Expect.fail "missing order-3 ray class char for Q(sqrt(-23))"
      val lHecke23 = LFun.fromHecke (r23, chi23)
      val hHecke23 = initL (PL, lHecke23, q (3, 2), 1, 0, 0)
      val refHecke23L1 = parseCB (PL, "0.3684093207158268211118684666288852698579", "0")
      val refHecke23L2 = parseCB (PL, "0.6747996946478415582970908730470440237935", "0")

      (* Grossencharacter: Q(i), mod (1), algebraic weight [4, 0] (weight 5) *)
      val bnfQi = Bnf.certify (Bnf.init {poly = intPoly [1, 0, 1], prec = P64, tech = NONE})
      val gcQi = GChar.init P64 (bnfQi, (Ideal.fromInt (Bnf.nf bnfQi, z 1), boolVec []))
      val chiGc4 = GChar.algebraic (gcQi, Vector.fromList [4, 0], [])
      val lGc4 = LFun.fromGChar (gcQi, chiGc4)
      val pGc4 = LFun.params lGc4
      val hGc4 = initL (PL, lGc4, q (7, 2), 1, 0, 0)
      val refGc4L3 = parseCB (PL, "0.6269137085916264061746820544764722651821", "0")
      val refGc4L4 = parseCB (PL, "0.7878030005384743845544224855621721391614", "0")

      (* Grossencharacter regression: Q trivial character (has s = 1 pole) & Q(i) mod (3) weight [1, 0] *)
      val bnfQ = Bnf.certify (Bnf.init {poly = intPoly [0, 1], prec = P64, tech = NONE})
      val gcQ = GChar.init P64 (bnfQ, (Ideal.fromInt (Bnf.nf bnfQ, z 1), boolVec [false]))
      val chiGQ0 = GChar.algebraic (gcQ, Vector.fromList [0], [])
      val lGQ0 = LFun.fromGChar (gcQ, chiGQ0)
      val hGQ0 = initLHw0 (PL, lGQ0, q (2, 1))
      val refZ2 = parseCB (PL, "1.644934066848226436472415166646025189219", "0")

      val gcQi3 = GChar.init P64 (bnfQi, (Ideal.fromInt (Bnf.nf bnfQi, z 3), boolVec []))
      val chiQi3 = GChar.algebraic (gcQi3, Vector.fromList [1, 0], [])
      val lGcQi3 = LFun.fromGChar (gcQi3, chiQi3)
      val hGcQi3 = initLHw0 (PL, lGcQi3, q (1, 1))
    in
      expectAnIntPrefix ("chi4 an", P64, [1, 0, ~1, 0, 1, 0, ~1, 0, 1, 0], lChi4);
      Expect.that ("chi4 checkFeq < -25", LS.checkFeq P64 (hChi4, NONE) < ~25);
      expectCBClose ("L(1, chi_{-4})", P64, ~35, #value (LS.eval P64 (hChi4, CB.one, 0)), refChi4L1);

      expectAnIntPrefix ("chi5(4) an", P64, [1, ~1, ~1, 1, 0, 1, ~1, ~1, 1, 0], lChi5Even);
      Expect.that ("chi5(4) checkFeq < -25", LS.checkFeq P64 (hChi5Even, NONE) < ~25);
      expectCBClose ("L(1, chi5(4))", P64, ~35, #value (LS.eval P64 (hChi5Even, CB.one, 0)), refChi5EvenL1);
      expectCBClose ("L(2, chi5(4))", P64, ~35, #value (LS.eval P64 (hChi5Even, CB.fromInt 2, 0)), refChi5EvenL2);

      expectAnPrefix ("chi5(2) an", P64,
        [CB.one, CB.i, CB.neg CB.i, CB.neg CB.one, CB.zero, CB.one, CB.i, CB.neg CB.i], lChi5Odd4);
      Expect.that ("chi5(2) checkFeq < -25", LS.checkFeq P64 (hChi5Odd4, NONE) < ~25);
      expectCBClose ("L(1, chi5(2))", P64, ~35, #value (LS.eval P64 (hChi5Odd4, CB.one, 0)), refChi5Odd4L1);

      expectRBClose ("Q(i) conductor = 4", P64, ~50, #conductor (LFun.params lQi), RB.fromInt 4);
      expectRBClose ("Q(sqrt(5)) conductor = 5", P64, ~50, #conductor (LFun.params lQ5), RB.fromInt 5);
      expectRBClose ("Q(2^(1/3)) conductor = 108", P64, ~50, #conductor (LFun.params lCube2), RB.fromInt 108);
      Expect.eq Int.toString ("Q(2^(1/3)) gammaShifts len = 3", 3, fn () => List.length (#gammaShifts (LFun.params lCube2)));
      expectAnIntPrefix ("Q(2^(1/3)) an", P64, [1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 0, 1], lCube2);
      costCheck (PL, lCube2, q (1, 2));
      expectRBClose ("Q(2^(1/4)) conductor = 2048", P64, ~50, #conductor (LFun.params lQuart2), RB.fromInt 2048);
      Expect.eq Int.toString ("Q(2^(1/4)) gammaShifts len = 4", 4, fn () => List.length (#gammaShifts (LFun.params lQuart2)));
      expectAnIntPrefix ("Q(2^(1/4)) an", P64, [1, 1, 0, 1, 0, 0, 2, 1, 2, 0, 0, 0, 0, 2, 0], lQuart2);
      costCheck (PL, lQuart2, q (1, 2));
      Expect.that ("zeta_{Q(i)} checkFeq < -25", LS.checkFeq P64 (hQi, NONE) < ~25);
      Expect.that ("zeta_{Q(sqrt(5))} checkFeq < -25", LS.checkFeq P64 (hQ5, NONE) < ~25);
      expectCBClose ("zeta_{Q(i)}(2)", P64, ~35, #value (LS.eval P64 (hQi, CB.fromInt 2, 0)), refQi2);

      expectRBClose ("Hecke23 conductor = 23", P64, ~50, #conductor (LFun.params lHecke23), RB.fromInt 23);
      Expect.that ("Hecke23 checkFeq < -20", LS.checkFeq PL (hHecke23, NONE) < ~20);
      expectCBClose ("Hecke23 L(1)", PL, ~24, #value (LS.eval PL (hHecke23, CB.one, 0)), refHecke23L1);
      expectCBClose ("Hecke23 L(2)", PL, ~24, #value (LS.eval PL (hHecke23, CB.fromInt 2, 0)), refHecke23L2);

      expectRBClose ("GChar Qi w=4 conductor = 4", P64, ~50, #conductor pGc4, RB.fromInt 4);
      Expect.eq Int.toString ("GChar Qi w=4 weight = 5", 5, fn () => #weight pGc4);
      expectAnIntPrefix ("GChar Qi w=4 an", P64,
        [1, ~4, 0, 16, ~14, 0, 0, ~64, 81, 56, 0, 0, ~238, 0, 0], lGc4);
      Expect.that ("GChar Qi w=4 checkFeq < -20", LS.checkFeq PL (hGc4, NONE) < ~20);
      expectCBClose ("GChar Qi w=4 L(3)", PL, ~24, #value (LS.eval PL (hGc4, CB.fromInt 3, 0)), refGc4L3);
      expectCBClose ("GChar Qi w=4 L(4)", PL, ~24, #value (LS.eval PL (hGc4, CB.fromInt 4, 0)), refGc4L4);

      expectRBClose ("GChar Q trivial conductor = 1", P64, ~50, #conductor (LFun.params lGQ0), RB.one);
      Expect.eq Int.toString ("GChar Q trivial weight = 1", 1, fn () => #weight (LFun.params lGQ0));
      Expect.that ("GChar Q trivial has pole", not (List.null (#poles (LFun.toSpec lGQ0))));
      Expect.that ("GChar Q trivial checkFeq < -20", LS.checkFeq PL (hGQ0, NONE) < ~20);
      expectCBClose ("GChar Q trivial L(2) = zeta(2)", PL, ~24, #value (LS.eval PL (hGQ0, CB.fromInt 2, 0)), refZ2);

      expectRBClose ("GChar Qi mod 3 w=1 conductor = 36", P64, ~50, #conductor (LFun.params lGcQi3), RB.fromInt 36);
      Expect.that ("GChar Qi mod 3 w=1 checkFeq < -20", LS.checkFeq PL (hGcQi3, NONE) < ~20)
    end

  (* ======================================================================== *)
  (* 3. LFun: fromEll, fromGenus2, fromMf, fromEtaQuo, fromQf, mfSpec, mfFromLfun *)
  (* ======================================================================== *)

  fun testCurvesMfEtaQf () =
    let
      (* Elliptic curves 11a1 and 37a1 *)
      val e11 = mkCurveQ (0, ~1, 1, ~10, ~20)
      val e37 = mkCurveQ (0, 0, 1, ~1, 0)
      val l11 = LFun.fromEll e11
      val l37 = LFun.fromEll e37
      val h11 = initL (P64, l11, q (1, 1), 1, 0, 0)
      val h37 = initL (P64, l37, q (1, 1), 1, 0, 1)
      val ord37 = LS.orderZero P64 (h37, NONE)

      val ref11L1 = parseCB (P64, "0.2538418608559106843377589233509094610439", "0")
      val ref11L2 = parseCB (P64, "0.5460480362150135183341266604334443385907", "0")
      val ref37L1p = parseCB (P64, "0.3059997738340523018204836833216764744526", "0")

      (* Genus-2 curve y^2 + (x^3 + x + 1)*y = x^5 + x^4, conductor 169 *)
      val c169 : R.t Hyperell.curve = {
        p = ratPolyVec [0, 0, 0, 0, 1, 1],
        q = ratPolyVec [1, 1, 0, 1]
      }
      val lC169 = LFun.fromGenus2 c169
      val pC169 = LFun.params lC169

      (* Modular forms: Delta (S_12(1)), f11 (S_2(11)), f5_4 (S_4(5)), f3_6 (S_6(3)) *)
      val g1 = ZS.init (z 1)
      val triv1 = (g1, ZS.conreyChar (g1, z 1))
      val g11 = ZS.init (z 11)
      val triv11 = (g11, ZS.conreyChar (g11, z 1))
      val g5 = ZS.init (z 5)
      val triv5 = (g5, ZS.conreyChar (g5, z 1))
      val g3 = ZS.init (z 3)
      val triv3 = (g3, ZS.conreyChar (g3, z 1))

      val s12 = MF.init ({level = 1, weight = R.fromInt 12, nebentypus = triv1}, MF.NewCuspidal)
      val s11 = MF.init ({level = 11, weight = R.fromInt 2, nebentypus = triv11}, MF.NewCuspidal)
      val s54 = MF.init ({level = 5, weight = R.fromInt 4, nebentypus = triv5}, MF.NewCuspidal)
      val s36 = MF.init ({level = 3, weight = R.fromInt 6, nebentypus = triv3}, MF.NewCuspidal)

      val delta = MF.delta ()
      val f11 = List.hd (MF.eigenBasis s11)
      val f54 = List.hd (MF.eigenBasis s54)
      val f36 = List.hd (MF.eigenBasis s36)

      val lDelta = LFun.fromMf (s12, delta)
      val hDelta = initL (P64, lDelta, q (6, 1), 6, 0, 0)
      val refDeltaL6 = parseCB (P64, "0.7921228386460305693559448904867358381519", "0")
      val refDeltaL7 = parseCB (P64, "0.8773541253886609164532184375607212211209", "0")

      val lMf11 = LFun.fromMf (s11, f11)
      val lMf54 = LFun.fromMf (s54, f54)
      val lMf36 = LFun.fromMf (s36, f36)

      (* mfSpec period polynomials (check ratios so invariant to omega^+/omega^- scaling) *)
      val (veDelta, voDelta) = LFun.mfSpec P (lDelta, s12)
      val (ve54, vo54) = LFun.mfSpec P (lMf54, s54)
      val (ve36, vo36) = LFun.mfSpec P (lMf36, s36)

      (* mfFromLfun reconstruction *)
      val recDelta = LFun.mfFromLfun (lDelta, s12)
      val recF11 = LFun.mfFromLfun (l11, s11)
      val recMiss = LFun.mfFromLfun (l37, s11)

      (* Eta quotients: eta(z)^24 = Delta, eta(z)^2*eta(11z)^2 = f11, eta(z)^4*eta(5z)^4 *)
      val lEtaDelta = LFun.fromEtaQuo [(1, 24)]
      val lEta11 = LFun.fromEtaQuo [(1, 2), (11, 2)]
      val lEta5 = LFun.fromEtaQuo [(1, 4), (5, 4)]
      val hEta5 = initL (P64, lEta5, q (2, 1), 2, 0, 0)
      val refEta5L2 = parseCB (P64, "0.4118613283861991710154635203403986501988", "0")

      (* Quadratic forms: [[2,1],[1,2]], 2*I_4, and E_8 *)
      val gramHex = IM.fromRows (Vector.fromList [
        Vector.fromList [z 2, z 1],
        Vector.fromList [z 1, z 2]
      ])
      val gram2I4 = IM.fromRows (Vector.fromList [
        Vector.fromList [z 2, z 0, z 0, z 0],
        Vector.fromList [z 0, z 2, z 0, z 0],
        Vector.fromList [z 0, z 0, z 2, z 0],
        Vector.fromList [z 0, z 0, z 0, z 2]
      ])
      val gramE8 = IM.fromRows (Vector.fromList [
        Vector.fromList [z 2, z ~1, z 0, z 0, z 0, z 0, z 0, z 0],
        Vector.fromList [z ~1, z 2, z ~1, z 0, z 0, z 0, z 0, z 0],
        Vector.fromList [z 0, z ~1, z 2, z ~1, z 0, z 0, z 0, z ~1],
        Vector.fromList [z 0, z 0, z ~1, z 2, z ~1, z 0, z 0, z 0],
        Vector.fromList [z 0, z 0, z 0, z ~1, z 2, z ~1, z 0, z 0],
        Vector.fromList [z 0, z 0, z 0, z 0, z ~1, z 2, z ~1, z 0],
        Vector.fromList [z 0, z 0, z 0, z 0, z 0, z ~1, z 2, z 0],
        Vector.fromList [z 0, z 0, z ~1, z 0, z 0, z 0, z 0, z 2]
      ])
      val lQfHex = LFun.fromQf gramHex
      val lQfI4 = LFun.fromQf gram2I4
      val lQfE8 = LFun.fromQf gramE8
      val hQfHex = initL (P64, lQfHex, q (1, 2), 2, 0, 0)
      val hQfI4 = initL (P64, lQfI4, q (1, 1), 2, 0, 0)
      val refQfHexL2 = parseCB (P64, "7.711145732904896417505070792197447623815", "0")
      val refQfI4L3 = parseCB (P64, "14.82978262722972088647814081113844179062", "0")
    in
      expectRBClose ("11a1 conductor = 11", P, ~50, #conductor (LFun.params l11), RB.fromInt 11);
      Expect.eq Int.toString ("11a1 weight = 2", 2, fn () => #weight (LFun.params l11));
      expectAnIntPrefix ("11a1 an", P, [1, ~2, ~1, 2, 1, 2, ~2, 0, ~2, ~2], l11);
      Expect.that ("11a1 checkFeq < -25", LS.checkFeq P64 (h11, NONE) < ~25);
      expectCBClose ("L(11a1, 1)", P64, ~35, #value (LS.eval P64 (h11, CB.one, 0)), ref11L1);
      expectCBClose ("L(11a1, 2)", P64, ~35, #value (LS.eval P64 (h11, CB.fromInt 2, 0)), ref11L2);

      expectRBClose ("37a1 conductor = 37", P, ~50, #conductor (LFun.params l37), RB.fromInt 37);
      Expect.that ("37a1 checkFeq < -25", LS.checkFeq P64 (h37, NONE) < ~25);
      Expect.eq Int.toString ("37a1 analytic rank = 1", 1, fn () => #order (#value ord37));
      expectCBClose ("L'(37a1, 1)", P64, ~30, #leadingCoeff (#value ord37), ref37L1p);

      expectRBClose ("C169 conductor = 169", P, ~50, #conductor pC169, RB.fromInt 169);
      Expect.eq Int.toString ("C169 weight = 2", 2, fn () => #weight pC169);
      Expect.eq Int.toString ("C169 gammaShifts len = 4", 4, fn () => List.length (#gammaShifts pC169));
      expectAnIntPrefix ("C169 an", P, [1, ~3, ~2, 4], lC169);
      costCheck (PL, lC169, q (1, 1));

      Expect.eq Int.toString ("Delta weight = 12", 12, fn () => #weight (LFun.params lDelta));
      expectAnIntPrefix ("Delta an", P, [1, ~24, 252, ~1472, 4830, ~6048, ~16744, 84480], lDelta);
      Expect.that ("Delta checkFeq < -25", LS.checkFeq P64 (hDelta, NONE) < ~25);
      expectCBClose ("L(Delta, 6)", P64, ~35, #value (LS.eval P64 (hDelta, CB.fromInt 6, 0)), refDeltaL6);
      expectCBClose ("L(Delta, 7)", P64, ~35, #value (LS.eval P64 (hDelta, CB.fromInt 7, 0)), refDeltaL7);
      expectAnIntPrefix ("fromMf(f11) matches 11a1 an", P, [1, ~2, ~1, 2, 1, 2, ~2, 0, ~2, ~2], lMf11);

      Expect.eq Int.toString ("mfSpec(Delta) ve len = 5", 5, fn () => Vector.length veDelta);
      Expect.eq Int.toString ("mfSpec(Delta) vo len = 6", 6, fn () => Vector.length voDelta);
      expectCBClose ("mfSpec(Delta) ve[1]/ve[0] = 25/48", P, ~40,
        CB.divide P (Vector.sub (veDelta, 1), Vector.sub (veDelta, 0)), CB.fromRational P (q (25, 48)));
      expectCBClose ("mfSpec(Delta) ve[2]/ve[0] = 5/12", P, ~40,
        CB.divide P (Vector.sub (veDelta, 2), Vector.sub (veDelta, 0)), CB.fromRational P (q (5, 12)));
      expectCBClose ("mfSpec(Delta) ve[4]/ve[0] = 1", P, ~40,
        CB.divide P (Vector.sub (veDelta, 4), Vector.sub (veDelta, 0)), CB.one);
      expectCBClose ("mfSpec(Delta) vo[0]/vo[1] = 1620/691", P, ~40,
        CB.divide P (Vector.sub (voDelta, 0), Vector.sub (voDelta, 1)), CB.fromRational P (q (1620, 691)));
      expectCBClose ("mfSpec(Delta) vo[2]/vo[1] = 9/14", P, ~40,
        CB.divide P (Vector.sub (voDelta, 2), Vector.sub (voDelta, 1)), CB.fromRational P (q (9, 14)));
      expectCBClose ("mfSpec(Delta) vo[5]/vo[1] = 1620/691", P, ~40,
        CB.divide P (Vector.sub (voDelta, 5), Vector.sub (voDelta, 1)), CB.fromRational P (q (1620, 691)));

      Expect.eq Int.toString ("mfSpec(S_4(5)) ve len = 1", 1, fn () => Vector.length ve54);
      Expect.eq Int.toString ("mfSpec(S_4(5)) vo len = 2", 2, fn () => Vector.length vo54);
      expectCBClose ("mfSpec(S_4(5)) vo[0]/vo[1] = 1", P, ~40,
        CB.divide P (Vector.sub (vo54, 0), Vector.sub (vo54, 1)), CB.one);

      Expect.eq Int.toString ("mfSpec(S_6(3)) ve len = 2", 2, fn () => Vector.length ve36);
      Expect.eq Int.toString ("mfSpec(S_6(3)) vo len = 3", 3, fn () => Vector.length vo36);
      expectCBClose ("mfSpec(S_6(3)) ve[0]/ve[1] = 1", P, ~40,
        CB.divide P (Vector.sub (ve36, 0), Vector.sub (ve36, 1)), CB.one);
      expectCBClose ("mfSpec(S_6(3)) vo[0]/vo[1] = 18/13", P, ~40,
        CB.divide P (Vector.sub (vo36, 0), Vector.sub (vo36, 1)), CB.fromRational P (q (18, 13)));

      Expect.that ("mfFromLfun(Delta, S_12(1)) = SOME Delta",
        case recDelta of SOME f => MF.isEqual (f, delta) | NONE => false);
      Expect.that ("mfFromLfun(11a1, S_2(11)) = SOME f11",
        case recF11 of SOME f => MF.isEqual (f, f11) | NONE => false);
      Expect.that ("mfFromLfun(37a1, S_2(11)) = NONE",
        not (Option.isSome recMiss));

      expectAnIntPrefix ("fromEtaQuo [(1,24)] = Delta", P, [1, ~24, 252, ~1472, 4830, ~6048], lEtaDelta);
      expectAnIntPrefix ("fromEtaQuo [(1,2),(11,2)] = f11", P, [1, ~2, ~1, 2, 1, 2, ~2, 0], lEta11);
      expectRBClose ("fromEtaQuo [(1,4),(5,4)] conductor = 5", P, ~50, #conductor (LFun.params lEta5), RB.fromInt 5);
      Expect.eq Int.toString ("fromEtaQuo [(1,4),(5,4)] weight = 4", 4, fn () => #weight (LFun.params lEta5));
      expectAnIntPrefix ("fromEtaQuo [(1,4),(5,4)] an", P, [1, ~4, 2, 8, ~5, ~8, 6, 0, ~23, 20], lEta5);
      Expect.that ("fromEtaQuo [(1,4),(5,4)] checkFeq < -25", LS.checkFeq P64 (hEta5, NONE) < ~25);
      expectCBClose ("L(eta(z)^4*eta(5z)^4, 2)", P64, ~35, #value (LS.eval P64 (hEta5, CB.fromInt 2, 0)), refEta5L2);

      expectRBClose ("fromQf(hex) conductor = 3", P, ~50, #conductor (LFun.params lQfHex), RB.fromInt 3);
      expectAnIntPrefix ("fromQf(hex) an", P, [6, 0, 6, 6, 0, 0, 12, 0, 6, 0, 0, 6], lQfHex);
      Expect.that ("fromQf(hex) checkFeq < -25", LS.checkFeq P64 (hQfHex, NONE) < ~25);
      expectCBClose ("Z_hex(2)", P64, ~35, #value (LS.eval P64 (hQfHex, CB.fromInt 2, 0)), refQfHexL2);

      expectRBClose ("fromQf(2*I4) conductor = 4", P, ~50, #conductor (LFun.params lQfI4), RB.fromInt 4);
      expectAnIntPrefix ("fromQf(2*I4) an", P, [8, 24, 32, 24, 48, 96, 64, 24, 104, 144], lQfI4);
      Expect.that ("fromQf(2*I4) checkFeq < -25", LS.checkFeq P64 (hQfI4, NONE) < ~25);
      expectCBClose ("Z_{2*I4}(3)", P64, ~35, #value (LS.eval P64 (hQfI4, CB.fromInt 3, 0)), refQfI4L3);

      expectRBClose ("fromQf(E8) conductor = 1", P, ~50, #conductor (LFun.params lQfE8), RB.fromInt 1);
      Expect.eq Int.toString ("fromQf(E8) weight = 4", 4, fn () => #weight (LFun.params lQfE8));
      expectAnIntPrefix ("fromQf(E8) an", P, [240, 2160], lQfE8);
      costCheck (PL, lQfE8, q (5, 2))
    end

  (* ======================================================================== *)
  (* 4. LFun: fromArtin (S_3 2D irrep & A_4 3D irrep)                         *)
  (* ======================================================================== *)

  fun mat2 (a, b, c, d) : BL.complex_mat =
    BL.complexFromLists [[a, b], [c, d]]

  fun mat3 (r0, r1, r2) : BL.complex_mat =
    BL.complexFromLists [r0, r1, r2]

  fun testArtin () =
    let
      (* 4A. S_3 2D irreducible representation over x^6 + 108 (splitting field of x^3 - 2) *)
      val pS3 = intPoly [108, 0, 0, 0, 0, 0, 1]
      val kS3 = Nf.init {poly = pS3, prec = P, partialMaxOrder = false}
      val galS3 =
        case Galois.init (pS3, NONE) of
          SOME g => g
        | NONE => Expect.fail "Galois.init(x^6+108) returned NONE"
      val grpS3 = Galois.group galS3
      val idS3 = Perm.identity 6
      val rS3 =
        case List.find (fn p => Perm.order p = z 3) grpS3 of
          SOME p => p
        | NONE => Expect.fail "missing order-3 element in S_3"
      val sS3 =
        case List.find (fn p => Perm.order p = z 2) grpS3 of
          SOME p => p
        | NONE => Expect.fail "missing order-2 element in S_3"
      val r2S3 = Perm.compose (rS3, rS3)
      val rsS3 = Perm.compose (rS3, sS3)
      val r2sS3 = Perm.compose (r2S3, sS3)

      val twoPi3 = CB.divide P (CB.fromRealBall (RC.tau (P + 32)), CB.fromInt 3)
      val omega = CE.exp P (CB.mul P (CB.i, twoPi3))
      val omega2 = CB.conj omega
      val mId2 = mat2 (CB.one, CB.zero, CB.zero, CB.one)
      val mR = mat2 (omega, CB.zero, CB.zero, omega2)
      val mR2 = mat2 (omega2, CB.zero, CB.zero, omega)
      val mS = mat2 (CB.zero, CB.one, CB.one, CB.zero)
      val mRS = BL.complexMul P (mR, mS)
      val mR2S = BL.complexMul P (mR2, mS)

      fun s3RepOf (p : Perm.t) : BL.complex_mat =
        if p = idS3 then mId2
        else if p = rS3 then mR
        else if p = r2S3 then mR2
        else if p = sS3 then mS
        else if p = rsS3 then mRS
        else if p = r2sS3 then mR2S
        else Expect.fail "unexpected S_3 element"

      val repsS3 = List.map s3RepOf grpS3
      val lArtinS3 = LFun.fromArtin (kS3, galS3, repsS3, 3)
      val pArtinS3 = LFun.params lArtinS3
      val hArtinS3 = initL (48, lArtinS3, q (1, 2), 2, 4, 0)
      val zerosS3 = LS.zeros 48 (hArtinS3, (RB.fromRational 48 (q (5, 2)), RB.fromRational 48 (q (13, 4))))
      val refS3L1 = parseCB (48, "0.81462405926114105707399267898663199536", "0")
      val refS3L2 = parseCB (48, "0.97430243205505570642066082934628866191", "0")
      val refS3Zero1 = parseRB (48, "2.8216141092351216778860760896696359448")

      (* Verify Dedekind factorization zeta_{Q(2^(1/3))}(s) = zeta(s) * L(rho_2, s) on Dirichlet series *)
      val lProdS3 = LFun.mul (LFun.riemannZeta (), lArtinS3)
      val kCube2 = Nf.init {poly = intPoly [~2, 0, 0, 1], prec = P64, partialMaxOrder = false}
      val lCube2 = LFun.fromNf kCube2
      val anProdS3 = LFun.an P64 (lProdS3, 15)
      val anCube2 = LFun.an P64 (lCube2, 15)

      (* 4B. D_4 2D dihedral irreducible representation over splitting field x^8 + 28*x^4 + 2500 of x^4 - 2 *)
      val pD4 = intPoly [2500, 0, 0, 0, 28, 0, 0, 0, 1]
      val kD4 = Nf.init {poly = pD4, prec = P64, partialMaxOrder = false}
      val galD4 =
        case Galois.init (pD4, NONE) of
          SOME g => g
        | NONE => Expect.fail "Galois.init(x^8+28x^4+2500) returned NONE"
      val grpD4 = Galois.group galD4
      val idD4 = Perm.identity 8
      val rD4 =
        case List.find (fn p => Perm.order p = z 4) grpD4 of
          SOME p => p
        | NONE => Expect.fail "missing order-4 element in D_4"
      val r2D4 = Perm.compose (rD4, rD4)
      val r3D4 = Perm.compose (r2D4, rD4)
      val sD4 =
        case List.find (fn p => Perm.order p = z 2 andalso p <> r2D4) grpD4 of
          SOME p => p
        | NONE => Expect.fail "missing reflection element in D_4"
      val rsD4 = Perm.compose (rD4, sD4)
      val r2sD4 = Perm.compose (r2D4, sD4)
      val r3sD4 = Perm.compose (r3D4, sD4)

      val oneC = CB.one
      val z0 = CB.zero
      val m1 = CB.neg CB.one
      val mIdD4 = mat2 (oneC, z0, z0, oneC)
      val mRD4 = mat2 (z0, m1, oneC, z0)
      val mSD4 = mat2 (oneC, z0, z0, m1)
      val mR2D4 = BL.complexMul P64 (mRD4, mRD4)
      val mR3D4 = BL.complexMul P64 (mR2D4, mRD4)
      val mRSD4 = BL.complexMul P64 (mRD4, mSD4)
      val mR2SD4 = BL.complexMul P64 (mR2D4, mSD4)
      val mR3SD4 = BL.complexMul P64 (mR3D4, mSD4)

      fun d4RepOf (p : Perm.t) : BL.complex_mat =
        if p = idD4 then mIdD4
        else if p = rD4 then mRD4
        else if p = r2D4 then mR2D4
        else if p = r3D4 then mR3D4
        else if p = sD4 then mSD4
        else if p = rsD4 then mRSD4
        else if p = r2sD4 then mR2SD4
        else if p = r3sD4 then mR3SD4
        else Expect.fail "unexpected D_4 element"

      val repsD4 = List.map d4RepOf grpD4
      val lArtinD4 = LFun.fromArtin (kD4, galD4, repsD4, 1)
      val pArtinD4 = LFun.params lArtinD4
      val hArtinD4 = initLHw0 (P64, lArtinD4, q (1, 2))
      val refD4L1 = parseCB (P64, "0.9615050277861738136744613352069894723756", "0")
      val refD4L2 = parseCB (P64, "1.003615599599368578599181373397815715271", "0")
    in
      expectRBClose ("S3 Artin conductor = 108", P64, ~50, #conductor pArtinS3, RB.fromInt 108);
      Expect.eq Int.toString ("S3 Artin weight = 1", 1, fn () => #weight pArtinS3);
      Expect.eq Int.toString ("S3 Artin gammaShifts len = 2", 2, fn () => List.length (#gammaShifts pArtinS3));
      expectAnIntPrefix ("S3 Artin an", P64, [1, 0, 0, 0, 0, 0, ~1, 0, 0, 0, 0, 0, ~1], lArtinS3);
      Expect.that ("S3 Artin checkFeq < -22", LS.checkFeq 48 (hArtinS3, NONE) < ~22);
      expectCBClose ("S3 Artin L(1)", 48, ~30, #value (LS.eval 48 (hArtinS3, CB.one, 0)), refS3L1);
      expectCBClose ("S3 Artin L(2)", 48, ~30, #value (LS.eval 48 (hArtinS3, CB.fromInt 2, 0)), refS3L2);
      Expect.that ("S3 Artin zeros >= 1", not (List.null (#value zerosS3)));
      expectRBClose ("S3 Artin first zero", 48, ~24, List.hd (#value zerosS3), refS3Zero1);
      List.tabulate (15, fn i =>
        expectCBClose ("zeta*L(S3) = zeta_{Q(cbrt(2))} an[" ^ Int.toString (i + 1) ^ "]", P64, ~40,
          Vector.sub (anProdS3, i), Vector.sub (anCube2, i)));

      expectRBClose ("D4 Artin conductor = 256", P64, ~50, #conductor pArtinD4, RB.fromInt 256);
      Expect.eq Int.toString ("D4 Artin weight = 1", 1, fn () => #weight pArtinD4);
      Expect.eq Int.toString ("D4 Artin gammaShifts len = 2", 2, fn () => List.length (#gammaShifts pArtinD4));
      expectAnIntPrefix ("D4 Artin an", P64, [1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0], lArtinD4);
      Expect.that ("D4 Artin checkFeq < -25", LS.checkFeq P64 (hArtinD4, NONE) < ~25);
      expectCBClose ("D4 Artin L(1)", P64, ~35, #value (LS.eval P64 (hArtinD4, CB.one, 0)), refD4L1);
      expectCBClose ("D4 Artin L(2)", P64, ~35, #value (LS.eval P64 (hArtinD4, CB.fromInt 2, 0)), refD4L2)
    end

  (* ======================================================================== *)
  (* 5. LFun: algebraic operations (mul, divL, dual, shift, twist, symPow)    *)
  (* ======================================================================== *)

  fun testAlgebraicOps () =
    let
      val lz = LFun.riemannZeta ()
      val (g4, chi4) = conrey (4, 3)
      val lChi4 = LFun.fromDirichlet (g4, chi4)
      val nfQi = Nf.init {poly = intPoly [1, 0, 1], prec = P, partialMaxOrder = false}
      val lQi = LFun.fromNf nfQi

      (* mul & divL *)
      val lMul = LFun.mul (lz, lChi4)
      val hMul = initL (P64, lMul, q (1, 2), 2, 0, 0)
      val lDiv = LFun.divL (lQi, lz)
      val hDiv = initL (P64, lDiv, q (1, 2), 2, 0, 0)
      val hQi = initL (P64, lQi, q (1, 2), 2, 0, 0)
      val refPi4 = CB.fromRealBall (RB.mul2Exp (RC.pi (P64 + 32), z ~2))

      (* dual on order-4 character mod 5 *)
      val (g5, chi5Order4) = conrey (5, 2)
      val lChi5Order4 = LFun.fromDirichlet (g5, chi5Order4)
      val lDual5 = LFun.dual lChi5Order4
      val hDual5 = initL (P64, lDual5, q (1, 2), 2, 0, 0)
      val refDual5L1 = parseCB (P64, "0.8648062659772099672311820658586233370383",
                                     "-0.2041530661383851461940023066482593028632")

      (* shift: zeta(s - 1) *)
      val lShift = LFun.shift (lz, R.one)
      val hShift = initL (P64, lShift, q (3, 2), 2, 0, 0)
      val refZ2 = parseCB (P64, "1.644934066848226436472415166646025189219", "0")

      (* twist: 11a1 twisted by quadratic character mod 5 *)
      val e11 = mkCurveQ (0, ~1, 1, ~10, ~20)
      val l11 = LFun.fromEll e11
      val (_, chi5Quad) = conrey (5, 4)
      val lTw11 = LFun.twist (l11, g5, chi5Quad)
      val pTw11 = LFun.params lTw11
      val hTw11 = initL (P64, lTw11, q (1, 1), 2, 0, 0)
      val refTw11L1 = parseCB (P64, "2.838038282044296194964667433316368939421", "0")

      (* symPow: Sym^2(11a1) at prec=16 with live LS.init+eval, and Sym^3(11a1) *)
      val lSym2 = LFun.symPow (l11, 2)
      val pSym2 = LFun.params lSym2
      val hSym2 = initLHw0 (16, lSym2, q (2, 1))
      val refSym2L2 = parseCB (P64, "1.057599244590957849347511652323167472519", "0")

      val lSym3 = LFun.symPow (l11, 3)
      val pSym3 = LFun.params lSym3
    in
      Expect.that ("mul(zeta, chi4) checkFeq < -25", LS.checkFeq P64 (hMul, NONE) < ~25);
      expectCBClose ("mul(zeta, chi4)(2) = zeta_{Q(i)}(2)", P64, ~35,
        #value (LS.eval P64 (hMul, CB.fromInt 2, 0)),
        #value (LS.eval P64 (hQi, CB.fromInt 2, 0)));

      Expect.that ("divL(Q(i), zeta) checkFeq < -25", LS.checkFeq P64 (hDiv, NONE) < ~25);
      expectCBClose ("divL(Q(i), zeta)(1) = pi/4", P64, ~35,
        #value (LS.eval P64 (hDiv, CB.one, 0)), refPi4);

      expectAnPrefix ("dual(chi5(2)) an", P64,
        [CB.one, CB.neg CB.i, CB.i, CB.neg CB.one, CB.zero, CB.one, CB.neg CB.i, CB.i], lDual5);
      Expect.that ("dual(chi5(2)) checkFeq < -25", LS.checkFeq P64 (hDual5, NONE) < ~25);
      expectCBClose ("dual(chi5(2)) L(1)", P64, ~35,
        #value (LS.eval P64 (hDual5, CB.one, 0)), refDual5L1);

      Expect.eq Int.toString ("shift(zeta, 1) weight = 3", 3, fn () => #weight (LFun.params lShift));
      Expect.that ("shift(zeta, 1) checkFeq < -25", LS.checkFeq P64 (hShift, NONE) < ~25);
      expectCBClose ("shift(zeta, 1)(3) = zeta(2)", P64, ~35,
        #value (LS.eval P64 (hShift, CB.fromInt 3, 0)), refZ2);

      expectRBClose ("twist(11a1, chi5) conductor = 275", P64, ~50, #conductor pTw11, RB.fromInt 275);
      Expect.eq Int.toString ("twist(11a1, chi5) weight = 2", 2, fn () => #weight pTw11);
      Expect.that ("twist(11a1, chi5) checkFeq < -25", LS.checkFeq P64 (hTw11, NONE) < ~25);
      expectCBClose ("twist(11a1, chi5) L(1)", P64, ~35,
        #value (LS.eval P64 (hTw11, CB.one, 0)), refTw11L1);

      expectRBClose ("Sym^2(11a1) conductor = 121", P64, ~50, #conductor pSym2, RB.fromInt 121);
      Expect.eq Int.toString ("Sym^2(11a1) weight = 3", 3, fn () => #weight pSym2);
      expectAnIntPrefix ("Sym^2(11a1) an", P64, [1, 2, ~2, 0, ~4, ~4, ~3, 0, 10, ~8, 1, 0], lSym2);
      expectCBClose ("Sym^2(11a1) L(2)", P64, ~14, #value (LS.eval 16 (hSym2, CB.fromInt 2, 0)), refSym2L2);

      expectRBClose ("Sym^3(11a1) conductor = 1331", P64, ~50, #conductor pSym3, RB.fromInt 1331);
      Expect.eq Int.toString ("Sym^3(11a1) weight = 4", 4, fn () => #weight pSym3);
      expectAnIntPrefix ("Sym^3(11a1) an", P64, [1, 0, 5, 0, ~9, 0, 20, 0, ~5, 0], lSym3);
      costCheck (PL, lSym3, q (2, 1))
    end

  (* ======================================================================== *)
  (* 6. Hgm: all 12 functions + wild-prime conductor + toLFun checkFeq        *)
  (* ======================================================================== *)

  fun evalGammaIdentity (gammaPairs : (int * int) list, cycA : int list, cycB : int list) : bool =
    let
      val maxV = List.foldl (fn ((v, _), m) => Int.max (v, m)) 1 gammaPairs
      val weightedSum = List.foldl (fn ((v, c), acc) => acc + v * c) 0 gammaPairs
      val allPosV = List.all (fn (v, _) => v > 0) gammaPairs
      (* Evaluate prod (x^v - 1)^c vs prod Phi_a(x) / prod Phi_b(x) at x = 3 *)
      fun powRat (b : R.t, e : int) : R.t =
        if e >= 0 then R.pow (b, e) else R.inv (R.pow (b, ~e))
      fun cyclotomicAt (n : int, x : int) : R.t =
        let
          val xR = R.fromInt x
          fun divisorsOf k =
            List.filter (fn d => k mod d = 0) (List.tabulate (k, fn i => i + 1))
          fun mobius d =
            let
              fun loop (m, p, sign) =
                if m = 1 then sign
                else if m mod p = 0 then
                  if (m div p) mod p = 0 then 0
                  else loop (m div p, p + 1, ~sign)
                else loop (m, p + 1, sign)
            in
              loop (d, 2, 1)
            end
        in
          List.foldl (fn (d, acc) =>
            let
              val mu = mobius (n div d)
              val term = R.- (R.pow (xR, d), R.one)
            in
              if mu = 1 then R.* (acc, term)
              else if mu = ~1 then R./ (acc, term)
              else acc
            end) R.one (divisorsOf n)
        end
      val lhs = List.foldl (fn ((v, c), acc) =>
        R.* (acc, powRat (R.- (R.pow (R.fromInt 3, v), R.one), c))) R.one gammaPairs
      val rhsNum = List.foldl (fn (a, acc) => R.* (acc, cyclotomicAt (a, 3))) R.one cycA
      val rhsDen = List.foldl (fn (b, acc) => R.* (acc, cyclotomicAt (b, 3))) R.one cycB
      val rhs = R./ (rhsNum, rhsDen)
    in
      maxV >= 1 andalso allPosV andalso weightedSum = 0 andalso lhs = rhs
    end

  fun testHgm () =
    let
      (* H0 = ([2], [1]), degree 1, weight 0 *)
      val h0 = Hgm.init ([2], [1])
      val p0 = Hgm.params h0
      val (c0A, c0B) = Hgm.cyclo h0
      val g0 = Hgm.gamma h0
      val coefs0 = Hgm.coefs (h0, R.fromInt 2, 13)
      val ef0_5 = Hgm.eulerFactor (h0, R.fromInt 2, z 5)
      val ef0_7 = Hgm.eulerFactor (h0, R.fromInt 2, z 7)
      val lH0 = Hgm.toLFun (h0, R.fromInt 2)
      val pLH0 = LFun.params lH0
      val hLH0 = initL (P64, lH0, q (1, 2), 2, 0, 0)
      val refH0L1 = parseCB (P64, "0.6232252401402305133940200802505680026507", "0")
      val refH0L2 = parseCB (P64, "0.8723580249548599417696951170211756612400", "0")

      (* H1 = ([1, 1], [2, 2]), degree 2, weight 1, M = 16, symmetrical *)
      val h1 = Hgm.init ([1, 1], [2, 2])
      val p1 = Hgm.params h1
      val (a1, b1) = Hgm.alpha h1
      val g1 = Hgm.gamma h1
      val coefs1_4 = Hgm.coefs (h1, R.fromInt 4, 15)
      val ef1_5 = Hgm.eulerFactor (h1, R.fromInt 4, z 5)
      val ef1_11 = Hgm.eulerFactor (h1, R.fromInt 4, z 11)
      val lH1_4 = Hgm.toLFun (h1, R.fromInt 4)
      val pLH1_4 = LFun.params lH1_4
      val hLH1_4 = initL (P64, lH1_4, q (1, 1), 1, 0, 0)
      val refH1_4L1 = parseCB (P64, "0.5391289118749108088596687497000805072160", "0")

      (* H1 at wild prime t = 2 (conductor 32 = 2^5, curve 32a1) and t = 1/2 (conductor 64 = 2^6, curve 64a1) *)
      val lH1_2 = Hgm.toLFun (h1, R.fromInt 2)
      val pLH1_2 = LFun.params lH1_2
      val hLH1_2 = initLHw0 (PL, lH1_2, q (1, 1))
      val refH1_2L1 = parseCB (PL, "0.65551438857302995261620989747277985342", "0")

      val lH1_half = Hgm.toLFun (h1, q (1, 2))
      val pLH1_half = LFun.params lH1_half
      val hLH1_half = initL (P64, lH1_half, q (1, 1), 1, 0, 0)
      val refH1_halfL1 = parseCB (P64, "0.9270373386506859592169251735976300231088", "0")

      (* H2 = ([4], [3]), degree 2, weight 1, M = 64/27, non-symmetrical *)
      val h2 = Hgm.init ([4], [3])
      val p2 = Hgm.params h2
      val (a2, b2) = Hgm.alpha h2
      val g2 = Hgm.gamma h2
      val coefs2 = Hgm.coefs (h2, q (1, 2), 15)
      val ef2_5 = Hgm.eulerFactor (h2, q (1, 2), z 5)

      (* H3 = ([1, 1, 1], [2, 2, 2]), degree 3, weight 2, M = 1/64 *)
      val h3 = Hgm.init ([1, 1, 1], [2, 2, 2])
      val p3 = Hgm.params h3
      val coefs3_4 = Hgm.coefs (h3, R.fromInt 4, 13)
      val coefs3_quarter = Hgm.coefs (h3, q (1, 4), 13)
      val ef3_5 = Hgm.eulerFactor (h3, R.fromInt 4, z 5)

      (* H4 = ([5], [1, 1, 1, 1]), degree 4, weight 3, M = 3125 *)
      val h4 = Hgm.init ([5], [1, 1, 1, 1])
      val p4 = Hgm.params h4
      val coefs4 = Hgm.coefs (h4, q (1, 2), 13)
      val ef4_7 = Hgm.eulerFactor (h4, q (1, 2), z 7)

      (* Hgm.twist by quadratic discriminant d = 5 and overlapping d = 3 on H1 at t = 4 *)
      val h1Tw5 = Hgm.twist (h1, z 5)
      val p1Tw5 = Hgm.params h1Tw5
      val lH1Tw5 = Hgm.toLFun (h1Tw5, R.fromInt 4)
      val hLH1Tw5 = initL (PL, lH1Tw5, q (1, 1), 1, 0, 0)

      val h1Tw3 = Hgm.twist (h1, z 3)
      val lH1Tw3 = Hgm.toLFun (h1Tw3, R.fromInt 4)
      val pLH1Tw3 = LFun.params lH1Tw3
      val hLH1Tw3 = initLHw0 (PL, lH1Tw3, q (1, 1))

      (* Swap regressions: ([1,2],[3]) t=2, ([3],[1,2]) t=1/2, ([1,1,1,1],[5]) t=2 *)
      val hSwapB = Hgm.init ([1, 2], [3])
      val coefsSwapB = Hgm.coefs (hSwapB, R.fromInt 2, 11)
      val efSwapB_5 = Hgm.eulerFactor (hSwapB, R.fromInt 2, z 5)

      val hSwapC = Hgm.init ([3], [1, 2])
      val coefsSwapC = Hgm.coefs (hSwapC, q (1, 2), 11)
      val lSwapC = Hgm.toLFun (hSwapC, q (1, 2))
      val pLSwapC = LFun.params lSwapC
      val hLSwapC = initLHw0 (PL, lSwapC, q (1, 1))
      val refSwapCL1 = parseCB (PL, "1.29262942292771504142265469896", "0")

      val hSwap4 = Hgm.init ([1, 1, 1, 1], [5])
      val coefsSwap4 = Hgm.coefs (hSwap4, R.fromInt 2, 11)
      val efSwap4_7 = Hgm.eulerFactor (hSwap4, R.fromInt 2, z 7)

      (* Hgm.byDegree enumeration for degrees 1, 2, 3, 4 *)
      val deg1All = Hgm.byDegree (1, NONE)
      val deg2All = Hgm.byDegree (2, NONE)
      val deg2W0 = Hgm.byDegree (2, SOME 0)
      val deg2W1 = Hgm.byDegree (2, SOME 1)
      val deg3All = Hgm.byDegree (3, NONE)
      val deg3W1 = Hgm.byDegree (3, SOME 1)
      val deg3W2 = Hgm.byDegree (3, SOME 2)
      val deg4W0 = Hgm.byDegree (4, SOME 0)
      val deg4W1 = Hgm.byDegree (4, SOME 1)
      val deg4W2 = Hgm.byDegree (4, SOME 2)
      val deg4W3 = Hgm.byDegree (4, SOME 3)
      val deg4All = Hgm.byDegree (4, NONE)
    in
      (* H0 checks *)
      Expect.eq Int.toString ("H0 degree = 1", 1, fn () => #degree p0);
      Expect.eq Int.toString ("H0 weight = 0", 0, fn () => #weight p0);
      Expect.eq (fn xs => String.concatWith "," (List.map Int.toString xs))
        ("H0 hodge = [1]", [1], fn () => vecToList (#hodge p0));
      Expect.eq R.toString ("H0 mConst = 4", R.fromInt 4, fn () => #mConst p0);
      Expect.that ("H0 cyclo = ([2], [1])", c0A = [2] andalso c0B = [1]);
      Expect.that ("H0 gamma identity", evalGammaIdentity (g0, [2], [1]));
      Expect.that ("H0 not symmetrical", not (Hgm.isSymmetrical h0));
      Expect.eq IntInf.toString ("H0(2) coef p=3", z ~1, fn () => Hgm.coef (h0, R.fromInt 2, z 3));
      Expect.eq IntInf.toString ("H0(2) coef p=7", z 1, fn () => Hgm.coef (h0, R.fromInt 2, z 7));
      Expect.that ("H0(2) coefs(13)",
        vecToList coefs0 = List.map z [1, 0, ~1, 0, ~1, 0, 1, 0, 1, 0, ~1, 0, ~1]);
      Expect.that ("H0(2) eulerFactor(5) = x + 1", ef0_5 = intPoly [1, 1]);
      Expect.that ("H0(2) eulerFactor(7) = 1 - x", ef0_7 = intPoly [1, ~1]);
      expectRBClose ("H0(2) toLFun conductor = 8", P64, ~50, #conductor pLH0, RB.fromInt 8);
      Expect.that ("H0(2) toLFun checkFeq < -25", LS.checkFeq P64 (hLH0, NONE) < ~25);
      expectCBClose ("H0(2) L(1)", P64, ~35, #value (LS.eval P64 (hLH0, CB.one, 0)), refH0L1);
      expectCBClose ("H0(2) L(2)", P64, ~35, #value (LS.eval P64 (hLH0, CB.fromInt 2, 0)), refH0L2);

      (* H1 checks *)
      Expect.eq Int.toString ("H1 degree = 2", 2, fn () => #degree p1);
      Expect.eq Int.toString ("H1 weight = 1", 1, fn () => #weight p1);
      Expect.that ("H1 hodge = [1, 1]", vecToList (#hodge p1) = [1, 1]);
      Expect.eq R.toString ("H1 mConst = 1/16", q (1, 16), fn () => #mConst p1);
      Expect.that ("H1 alpha size=2 and beta=[1/2,1/2]",
        Vector.length a1 = 2 andalso vecToList b1 = [q (1, 2), q (1, 2)] andalso
        List.all (fn x => x = R.zero orelse x = R.one) (vecToList a1));
      Expect.that ("H1 gamma identity", evalGammaIdentity (g1, [1, 1], [2, 2]));
      Expect.that ("H1 isSymmetrical = true", Hgm.isSymmetrical h1);
      Expect.eq IntInf.toString ("H1(4) coef p=5", z ~2, fn () => Hgm.coef (h1, R.fromInt 4, z 5));
      Expect.eq IntInf.toString ("H1(4) coef p=11", z 4, fn () => Hgm.coef (h1, R.fromInt 4, z 11));
      Expect.that ("H1(4) coefs(15)",
        vecToList coefs1_4 = List.map z [1, 0, ~1, 0, ~2, 0, 0, 0, 1, 0, 4, 0, ~2, 0, 2]);
      Expect.that ("H1(4) eulerFactor(5) = 1 + 2x + 5x^2", ef1_5 = intPoly [1, 2, 5]);
      Expect.that ("H1(4) eulerFactor(11) = 1 - 4x + 11x^2", ef1_11 = intPoly [1, ~4, 11]);
      expectRBClose ("H1(4) toLFun conductor = 24", P64, ~50, #conductor pLH1_4, RB.fromInt 24);
      Expect.that ("H1(4) toLFun checkFeq < -25", LS.checkFeq P64 (hLH1_4, NONE) < ~25);
      expectCBClose ("H1(4) L(1)", P64, ~35, #value (LS.eval P64 (hLH1_4, CB.one, 0)), refH1_4L1);
      expectRBClose ("H1(2) wild conductor = 32", P64, ~50, #conductor pLH1_2, RB.fromInt 32);
      Expect.that ("H1(2) toLFun checkFeq < -20", LS.checkFeq PL (hLH1_2, NONE) < ~20);
      expectCBClose ("H1(2) L(1)", PL, ~24, #value (LS.eval PL (hLH1_2, CB.one, 0)), refH1_2L1);
      expectRBClose ("H1(1/2) wild conductor = 64", P64, ~50, #conductor pLH1_half, RB.fromInt 64);
      Expect.that ("H1(1/2) toLFun checkFeq < -25", LS.checkFeq P64 (hLH1_half, NONE) < ~25);
      expectCBClose ("H1(1/2) L(1)", P64, ~35, #value (LS.eval P64 (hLH1_half, CB.one, 0)), refH1_halfL1);

      (* H2 checks *)
      Expect.eq Int.toString ("H2 degree = 2", 2, fn () => #degree p2);
      Expect.eq Int.toString ("H2 weight = 1", 1, fn () => #weight p2);
      Expect.eq R.toString ("H2 mConst = 64/27", q (64, 27), fn () => #mConst p2);
      Expect.that ("H2 alpha = ([1/4, 3/4], [1/3, 2/3])",
        vecToList a2 = [q (1, 4), q (3, 4)] andalso vecToList b2 = [q (1, 3), q (2, 3)]);
      Expect.that ("H2 gamma identity", evalGammaIdentity (g2, [4], [3]));
      Expect.that ("H2 isSymmetrical = false", not (Hgm.isSymmetrical h2));
      Expect.that ("H2(1/2) coefs(15)",
        vecToList coefs2 = List.map z [1, 0, 0, 0, ~2, 0, ~2, 0, 0, 0, 4, 0, 2, 0, 0]);
      Expect.that ("H2(1/2) eulerFactor(5) = 1 + 2x + 5x^2", ef2_5 = intPoly [1, 2, 5]);

      (* H3 checks *)
      Expect.eq Int.toString ("H3 degree = 3", 3, fn () => #degree p3);
      Expect.eq Int.toString ("H3 weight = 2", 2, fn () => #weight p3);
      Expect.eq R.toString ("H3 mConst = 1/64", q (1, 64), fn () => #mConst p3);
      Expect.that ("H3 hodge = [1, 1, 1]", vecToList (#hodge p3) = [1, 1, 1]);
      Expect.that ("H3(4) coefs(13)",
        vecToList coefs3_4 = List.map z [1, 0, 0, 0, 5, 0, 9, 0, 9, 0, 11, 0, ~9]);
      Expect.that ("H3(1/4) coefs(13)",
        vecToList coefs3_quarter = List.map z [1, 0, 0, 0, 5, 0, ~9, 0, 9, 0, ~11, 0, ~9]);
      Expect.that ("H3(4) eulerFactor(5) = 1 - 5x - 25x^2 + 125x^3",
        ef3_5 = intPoly [1, ~5, ~25, 125]);

      (* H4 checks *)
      Expect.eq Int.toString ("H4 degree = 4", 4, fn () => #degree p4);
      Expect.eq Int.toString ("H4 weight = 3", 3, fn () => #weight p4);
      Expect.eq R.toString ("H4 mConst = 3125", R.fromInt 3125, fn () => #mConst p4);
      Expect.eq IntInf.toString ("H4(1/2) coef p=7", z ~10, fn () => Hgm.coef (h4, q (1, 2), z 7));
      Expect.eq IntInf.toString ("H4(1/2) coef p=11", z 14, fn () => Hgm.coef (h4, q (1, 2), z 11));
      Expect.eq IntInf.toString ("H4(1/2) coef p=13", z ~85, fn () => Hgm.coef (h4, q (1, 2), z 13));
      Expect.that ("H4(1/2) coefs(13)",
        vecToList coefs4 = List.map z [1, 1, ~5, 1, 0, ~5, ~10, 1, ~20, 0, 14, ~5, ~85]);
      Expect.that ("H4(1/2) eulerFactor(7) = 1 + 10x + 420x^2 + 3430x^3 + 117649x^4",
        ef4_7 = intPoly [1, 10, 420, 3430, 117649]);

      (* twist checks *)
      Expect.eq Int.toString ("twist(H1, 5) degree = 2", 2, fn () => #degree p1Tw5);
      Expect.eq Int.toString ("twist(H1, 5) weight = 1", 1, fn () => #weight p1Tw5);
      List.app (fn pInt =>
        let
          val pZ = z pInt
          val expected = Z.* (kroneckerSymbol (z 5, pZ), Hgm.coef (h1, R.fromInt 4, pZ))
        in
          Expect.eq IntInf.toString ("twist(H1, 5) coef p=" ^ Int.toString pInt,
            expected, fn () => Hgm.coef (h1Tw5, R.fromInt 4, pZ))
        end) [7, 11, 13, 17, 19];
      Expect.that ("twist(H1, 5) toLFun checkFeq < -20", LS.checkFeq PL (hLH1Tw5, NONE) < ~20);

      expectRBClose ("twist(H1, 3) overlapping conductor = 144", P64, ~50, #conductor pLH1Tw3, RB.fromInt 144);
      Expect.eq Int.toString ("twist(H1, 3) weight = 2", 2, fn () => #weight pLH1Tw3);
      Expect.that ("twist(H1, 3) toLFun checkFeq < -20", LS.checkFeq PL (hLH1Tw3, NONE) < ~20);

      Expect.that ("([1,2],[3]) t=2 coefs(11) matches swap dual ([3],[1,2]) t=1/2",
        vecToList coefsSwapB = List.map z [1, 0, 0, 0, ~1, 0, ~1, 0, 0, 0, ~1]);
      Expect.eq IntInf.toString ("([1,2],[3]) t=2 coef p=5", z ~1, fn () => Hgm.coef (hSwapB, R.fromInt 2, z 5));
      Expect.that ("([1,2],[3]) t=2 eulerFactor(5) = 1 + x + x^2", efSwapB_5 = intPoly [1, 1, 1]);

      Expect.that ("([3],[1,2]) t=1/2 coefs(11)",
        vecToList coefsSwapC = List.map z [1, 0, 0, 0, ~1, 0, ~1, 0, 0, 0, ~1]);
      expectRBClose ("([3],[1,2]) t=1/2 conductor = 216", P64, ~50, #conductor pLSwapC, RB.fromInt 216);
      Expect.eq Int.toString ("([3],[1,2]) t=1/2 weight = 1", 1, fn () => #weight pLSwapC);
      Expect.that ("([3],[1,2]) t=1/2 checkFeq < -20", LS.checkFeq PL (hLSwapC, NONE) < ~20);
      expectCBClose ("([3],[1,2]) t=1/2 L(1)", PL, ~24, #value (LS.eval PL (hLSwapC, CB.one, 0)), refSwapCL1);

      Expect.that ("([1,1,1,1],[5]) t=2 coefs(11) matches swap dual ([5],[1,1,1,1]) t=1/2",
        vecToList coefsSwap4 = List.map z [1, 1, ~5, 1, 0, ~5, ~10, 1, ~20, 0, 14]);
      Expect.eq IntInf.toString ("([1,1,1,1],[5]) t=2 coef p=7", z ~10, fn () => Hgm.coef (hSwap4, R.fromInt 2, z 7));
      Expect.that ("([1,1,1,1],[5]) t=2 eulerFactor(7) = 1 + 10x + 420x^2 + 3430x^3 + 117649x^4",
        efSwap4_7 = intPoly [1, 10, 420, 3430, 117649]);

      (* byDegree checks *)
      Expect.eq Int.toString ("byDegree(1, NONE) len = 1", 1, fn () => List.length deg1All);
      Expect.eq Int.toString ("byDegree(2, NONE) len = 13", 13, fn () => List.length deg2All);
      Expect.eq Int.toString ("byDegree(2, SOME 0) len = 3", 3, fn () => List.length deg2W0);
      Expect.eq Int.toString ("byDegree(2, SOME 1) len = 10", 10, fn () => List.length deg2W1);
      Expect.eq Int.toString ("byDegree(3, NONE) len = 13", 13, fn () => List.length deg3All);
      Expect.eq Int.toString ("byDegree(3, SOME 1) len = 0", 0, fn () => List.length deg3W1);
      Expect.eq Int.toString ("byDegree(3, SOME 2) len = 10", 10, fn () => List.length deg3W2);
      Expect.eq Int.toString ("byDegree(4, SOME 0) len = 11", 11, fn () => List.length deg4W0);
      Expect.eq Int.toString ("byDegree(4, SOME 1) len = 74", 74, fn () => List.length deg4W1);
      Expect.eq Int.toString ("byDegree(4, SOME 2) len = 30", 30, fn () => List.length deg4W2);
      Expect.eq Int.toString ("byDegree(4, SOME 3) len = 47", 47, fn () => List.length deg4W3);
      Expect.eq Int.toString ("byDegree(4, NONE) len = 162", 162, fn () => List.length deg4All);
      Expect.that ("byDegree(2, SOME 1) invariants",
        List.all (fn m =>
          let val pm = Hgm.params m in #degree pm = 2 andalso #weight pm = 1 end) deg2W1)
    end

  (* ======================================================================== *)
  (* 7. Boundary & Domain Error Cases                                         *)
  (* ======================================================================== *)

  fun testErrors () =
    let
      val lz = LFun.riemannZeta ()
      val e11 = mkCurveQ (0, ~1, 1, ~10, ~20)
      val l11 = LFun.fromEll e11
      val (g11, chi11) = conrey (11, 2)
      val g1 = ZS.init (z 1)
      val triv1 = (g1, ZS.conreyChar (g1, z 1))
      val s12 = MF.init ({level = 1, weight = R.fromInt 12, nebentypus = triv1}, MF.NewCuspidal)
      val nonPosDef = IM.fromRows (Vector.fromList [
        Vector.fromList [z 1, z 0],
        Vector.fromList [z 0, z ~1]
      ])
      val h1 = Hgm.init ([1, 1], [2, 2])
    in
      expectMathError ("LFun.an negative n", MathError.Domain,
        fn () => LFun.an P (lz, ~1));
      expectMathError ("LFun.symPow negative power", MathError.Domain,
        fn () => LFun.symPow (l11, ~1));
      expectMathError ("LFun.symPow non-GL2", MathError.Domain,
        fn () => LFun.symPow (lz, 2));
      expectMathError ("LFun.twist non-coprime conductors", MathError.Domain,
        fn () => LFun.twist (l11, g11, chi11));
      expectMathError ("LFun.fromEtaQuo empty", MathError.Domain,
        fn () => LFun.fromEtaQuo []);
      expectMathError ("LFun.fromQf indefinite", MathError.Domain,
        fn () => LFun.fromQf nonPosDef);
      expectMathError ("LFun.mfSpec non-modular", MathError.Domain,
        fn () => LFun.mfSpec P (lz, s12));

      expectAnyMathError ("Hgm.init empty", [MathError.Domain, MathError.DimensionMismatch],
        fn () => Hgm.init ([], [1]));
      expectAnyMathError ("Hgm.init degree mismatch", [MathError.Domain, MathError.DimensionMismatch],
        fn () => Hgm.init ([1], [4]));
      expectMathError ("Hgm.init common cyclotomic factor", MathError.Domain,
        fn () => Hgm.init ([1, 2], [1, 3]));
      expectMathError ("Hgm.byDegree deg <= 0", MathError.Domain,
        fn () => Hgm.byDegree (0, NONE));
      expectMathError ("Hgm.coef t = 1 singular", MathError.Domain,
        fn () => Hgm.coef (h1, R.one, z 5));
      expectMathError ("Hgm.coef t = 0 singular", MathError.Domain,
        fn () => Hgm.coef (h1, R.zero, z 5));
      expectAnyMathError ("Hgm.coef non-prime p=4", [MathError.Domain, MathError.NotPrime],
        fn () => Hgm.coef (h1, R.fromInt 2, z 4));
      expectMathError ("Hgm.coefs negative maxN", MathError.Domain,
        fn () => Hgm.coefs (h1, R.fromInt 2, ~1));
      expectMathError ("Hgm.toLFun t = 1 singular", MathError.Domain,
        fn () => Hgm.toLFun (h1, R.one));
      expectMathError ("Hgm.toLFun t = 0 singular", MathError.Domain,
        fn () => Hgm.toLFun (h1, R.zero))
    end

  (* ======================================================================== *)
  (* 8. Deep Audit Regressions (LFun & Hgm correctness, p=2, swap, DoS)       *)
  (* ======================================================================== *)

  fun testAuditRegressions () =
    let
      (* 8A. Odd twists on multi-gamma & shifted L-functions (gammaImagChi) *)
      val (g3, chi3) = conrey (3, 2)
      val (g4, chi4) = conrey (4, 3)
      val (g5, chi5Order4) = conrey (5, 2)
      val lChi4 = LFun.fromDirichlet (g4, chi4)
      val nfQi = Nf.init {poly = intPoly [1, 0, 1], prec = P64, partialMaxOrder = false}
      val lQi = LFun.fromNf nfQi
      val lQiTw3 = LFun.twist (lQi, g3, chi3)
      val pQiTw3 = LFun.params lQiTw3
      val hQiTw3 = initLHw0 (PL, lQiTw3, q (1, 1))
      val refQiTw3L1 = parseCB (PL, "0.45970502822956314757048078696595829272", "0")

      val lChi4Sh = LFun.shift (lChi4, R.one)
      val lChi4ShTw3 = LFun.twist (lChi4Sh, g3, chi3)
      val pChi4ShTw3 = LFun.params lChi4ShTw3
      val hChi4ShTw3 = initLHw0 (PL, lChi4ShTw3, q (2, 1))
      val refChi4ShTw3L2 = parseCB (PL, "0.76034599630094634753109425488040582420", "0")

      val e11 = mkCurveQ (0, ~1, 1, ~10, ~20)
      val l11 = LFun.fromEll e11
      val lSym2_11 = LFun.symPow (l11, 2)
      val lSym2Tw3 = LFun.twist (lSym2_11, g3, chi3)
      val pSym2Tw3 = LFun.params lSym2Tw3

      (* Complex twist preserves dualAn = NONE and passes checkFeq *)
      val l11TwC5 = LFun.twist (l11, g5, chi5Order4)
      val h11TwC5 = initLHw0 (PL, l11TwC5, q (1, 1))
      val ref11TwC5L1 = parseCB (PL, "0.68597671458851643816988951422615875636",
                                     "-1.1099336396952054357138184736558505075")

      (* 8B. symPow local minimal twist at p = 3 (oOrder = 6) & sorted gammaShifts *)
      val e3Base = mkCurveQ (0, 0, 0, ~3, 1)
      val e3Tw12 = Ell.twist (e3Base, z 12)
      val lSym2E3 = LFun.symPow (LFun.fromEll e3Tw12, 2)
      val pSym2E3 = LFun.params lSym2E3
      val pSym2_11 = LFun.params lSym2_11
      val pSym3_11 = LFun.params (LFun.symPow (l11, 3))

      (* 8C. fromGChar imprimitive characters (trivial mod 6, chi_{-4} mod 12) *)
      val bnfQ = Bnf.certify (Bnf.init {poly = intPoly [0, 1], prec = P64, tech = NONE})
      val kQ = Bnf.nf bnfQ
      val gcQ6 = GChar.init P64 (bnfQ, (Ideal.fromInt (kQ, z 6), boolVec [true]))
      val chiQ6Triv = GChar.algebraic (gcQ6, Vector.fromList [0], [])
      val lGQ6Triv = LFun.fromGChar (gcQ6, chiQ6Triv)
      val hGQ6Triv = initLHw0 (PL, lGQ6Triv, q (2, 1))
      val refZ2 = parseCB (PL, "1.644934066848226436472415166646025189219", "0")

      val gcQ12 = GChar.init P64 (bnfQ, (Ideal.fromInt (kQ, z 12), boolVec [true]))
      val chiQ12Chi4 =
        case List.find (fn cs =>
               let val c = GChar.algebraic (gcQ12, Vector.fromList [0], cs) in
                 R.num (Ideal.norm (kQ, GChar.conductor (gcQ12, c))) = z 4
               end)
             [[z 1, z 0], [z 0, z 1], [z 1, z 1]] of
          SOME cs => GChar.algebraic (gcQ12, Vector.fromList [0], cs)
        | NONE => Expect.fail "missing conductor-4 character in GChar(Q, 12*oo)"
      val lGQ12Chi4 = LFun.fromGChar (gcQ12, chiQ12Chi4)
      val hGQ12Chi4 = initLHw0 (PL, lGQ12Chi4, q (1, 1))
      val refPi4 = CB.fromRealBall (RB.mul2Exp (RC.pi (P64 + 32), z ~2))

      (* 8D. fromEtaQuo precision-cache exactness on large tau(41) = 308120442 *)
      val lEtaDelta = LFun.fromEtaQuo [(1, 24)]
      val _ = LFun.an 20 (lEtaDelta, 41)
      val etaAnHi = LFun.an 96 (lEtaDelta, 41)

      (* 8E. LFun.large on Dirichlet character at s = 1 (avoids Hurwitz pole) *)
      val largeChi4At1 = LFun.large P64 (lChi4, CB.one)

      (* 8F. LFun.conductor on real quadratic zeta_{Q(sqrt(5))} and 2-pole fromQf(2*I4) *)
      val nfQ5 = Nf.init {poly = intPoly [~1, ~1, 1], prec = P64, partialMaxOrder = false}
      val specQ5 = LFun.toSpec (LFun.fromNf nfQ5)
      val lQ5Pert = LFun.create {
        an = #an specQ5, dualAn = #dualAn specQ5, gammaShifts = #gammaShifts specQ5,
        weight = #weight specQ5, conductor = RB.one, rootNumber = NONE, poles = #poles specQ5
      }
      val condQ5Opt = LFun.conductor PL (lQ5Pert, SOME (z 2, z 8))

      val gram2I4 = IM.fromRows (Vector.fromList [
        Vector.fromList [z 2, z 0, z 0, z 0],
        Vector.fromList [z 0, z 2, z 0, z 0],
        Vector.fromList [z 0, z 0, z 2, z 0],
        Vector.fromList [z 0, z 0, z 0, z 2]
      ])
      val specQf = LFun.toSpec (LFun.fromQf gram2I4)
      val lQfPert = LFun.create {
        an = #an specQf, dualAn = #dualAn specQf, gammaShifts = #gammaShifts specQf,
        weight = #weight specQf, conductor = RB.one, rootNumber = #rootNumber specQf, poles = #poles specQf
      }
      val condQfOpt = LFun.conductor PL (lQfPert, SOME (z 2, z 6))

      (* 8G. fromGenus2 bad reduction [I{1}-I*{0}-0] at p = 7 & large bad prime p = 147029 *)
      val cBad7 : R.t Hyperell.curve = {
        p = ratPolyVec [~2058, ~980, 245, 43, ~2, 1],
        q = ratPolyVec []
      }
      val lBad7 = LFun.fromGenus2 cBad7
      val anBad7 = LFun.an P64 (lBad7, 7)

      (* 8H. mfFromLfun rejects weight mismatch *)
      val g1 = ZS.init (z 1)
      val s12 = MF.init ({level = 1, weight = R.fromInt 12,
                          nebentypus = (g1, ZS.conreyChar (g1, z 1))}, MF.NewCuspidal)
      val recWrongWt = LFun.mfFromLfun (l11, s12)

      (* 8I. Hgm p = 2 Teichmuller fixes (jordanTame & hgmH) *)
      val h311 = Hgm.init ([3], [1, 1])
      val ef311_24_2 = Hgm.eulerFactor (h311, R.fromInt 24, z 2)
      val h4 = Hgm.init ([5], [1, 1, 1, 1])
      val ef4_3_2 = Hgm.eulerFactor (h4, R.fromInt 3, z 2)

      (* 8J. Hgm C_TAME0 coef & swap eulfacTameInit at p = 2, plus C_FAKE coef/eulerFactor *)
      val hSwap4 = Hgm.init ([1, 1, 1, 1], [5])
      val ef4_half_2 = Hgm.eulerFactor (h4, q (1, 2), z 2)
      val efSwap4_2_2 = Hgm.eulerFactor (hSwap4, R.fromInt 2, z 2)
      val c4_half_2 = Hgm.coef (h4, q (1, 2), z 2)
      val cSwap4_2_2 = Hgm.coef (hSwap4, R.fromInt 2, z 2)

      val h1 = Hgm.init ([1, 1], [2, 2])
      val h1Dual = Hgm.init ([2, 2], [1, 1])
      val ef1_16_2 = Hgm.eulerFactor (h1, R.fromInt 16, z 2)
      val c1_16_2 = Hgm.coef (h1, R.fromInt 16, z 2)
      val c4_fake_5 = Hgm.coef (h4, q (1, 3125), z 5)

      (* 8K. Hgm isPoleHeuristic non-pole on chi_{-163} = H0(1/164) *)
      val h0 = Hgm.init ([2], [1])
      val lH0_163 = Hgm.toLFun (h0, q (1, 164))
      val pH0_163 = LFun.params lH0_163
      val hH0_163 = initLHw0 (PL, lH0_163, q (1, 1))
      val refChi163L1 = parseCB (PL, "0.24606852755296024389785327376014809849", "0")

      (* 8L. Hgm overlapping odd twist (chi_8 x chi_{-4} = chi_{-8}) and pole-inducing twist (chi_8 x chi_8 = zeta) *)
      val lH0TwM4 = Hgm.toLFun (Hgm.twist (h0, z ~4), R.fromInt 2)
      val pH0TwM4 = LFun.params lH0TwM4
      val hH0TwM4 = initLHw0 (PL, lH0TwM4, q (1, 1))
      val refChiM8L1 = parseCB (PL, "1.1107207345395915617539702475151734247", "0")

      val lH0Tw8 = Hgm.toLFun (Hgm.twist (h0, z 8), R.fromInt 2)
      val pH0Tw8 = LFun.params lH0Tw8
      val hH0Tw8 = initLHw0 (PL, lH0Tw8, q (2, 1))

      (* 8M. Hgm.init multi-prime large-lcm cyclotomic indices (no OOM in al2cyE) *)
      val hBigLcm = Hgm.init ([11, 13, 17, 19], [7, 23, 29])
      val pBigLcm = Hgm.params hBigLcm
    in
      (* 8A checks *)
      expectRBClose ("Q(i) x chi_{-3} conductor = 36", P64, ~50, #conductor pQiTw3, RB.fromInt 36);
      Expect.that ("Q(i) x chi_{-3} gammaShifts = [0, 1]",
        List.length (#gammaShifts pQiTw3) = 2 andalso
        CB.overlaps (List.nth (#gammaShifts pQiTw3, 0), CB.zero) andalso
        CB.overlaps (List.nth (#gammaShifts pQiTw3, 1), CB.one));
      Expect.that ("Q(i) x chi_{-3} checkFeq < -20", LS.checkFeq PL (hQiTw3, NONE) < ~20);
      expectCBClose ("Q(i) x chi_{-3} L(1)", PL, ~24, #value (LS.eval PL (hQiTw3, CB.one, 0)), refQiTw3L1);

      expectRBClose ("shift(chi_{-4},1) x chi_{-3} conductor = 12", P64, ~50, #conductor pChi4ShTw3, RB.fromInt 12);
      Expect.that ("shift(chi_{-4},1) x chi_{-3} gammaShifts = [-1]",
        List.length (#gammaShifts pChi4ShTw3) = 1 andalso
        CB.overlaps (List.hd (#gammaShifts pChi4ShTw3), CB.fromInt ~1));
      Expect.that ("shift(chi_{-4},1) x chi_{-3} checkFeq < -20", LS.checkFeq PL (hChi4ShTw3, NONE) < ~20);
      expectCBClose ("shift(chi_{-4},1) x chi_{-3} L(2)", PL, ~24,
        #value (LS.eval PL (hChi4ShTw3, CB.fromInt 2, 0)), refChi4ShTw3L2);

      expectRBClose ("Sym^2(11a1) x chi_{-3} conductor = 3267", P64, ~50, #conductor pSym2Tw3, RB.fromInt 3267);
      Expect.that ("Sym^2(11a1) x chi_{-3} gammaShifts = [-1, 0, 1]",
        List.length (#gammaShifts pSym2Tw3) = 3 andalso
        CB.overlaps (List.nth (#gammaShifts pSym2Tw3, 0), CB.fromInt ~1) andalso
        CB.overlaps (List.nth (#gammaShifts pSym2Tw3, 1), CB.zero) andalso
        CB.overlaps (List.nth (#gammaShifts pSym2Tw3, 2), CB.one));

      Expect.that ("twist(11a1, chi5(2)) dualAn = NONE", not (Option.isSome (#dualAn (LFun.toSpec l11TwC5))));
      Expect.that ("twist(11a1, chi5(2)) checkFeq < -20", LS.checkFeq PL (h11TwC5, NONE) < ~20);
      expectCBClose ("twist(11a1, chi5(2)) L(1)", PL, ~24,
        #value (LS.eval PL (h11TwC5, CB.one, 0)), ref11TwC5L1);

      (* 8B checks *)
      expectRBClose ("Sym^2([0,0,0,-3,1]tw12) conductor = 1296", P64, ~50, #conductor pSym2E3, RB.fromInt 1296);
      expectAnIntPrefix ("Sym^2([0,0,0,-3,1]tw12) an", P64, [1, 0, 3, 0, ~4, 0, 2, 0, 9, 0, 14, 0], lSym2E3);
      Expect.that ("Sym^2(11a1) gammaShifts sorted [0, 0, 1]",
        CB.overlaps (List.nth (#gammaShifts pSym2_11, 0), CB.zero) andalso
        CB.overlaps (List.nth (#gammaShifts pSym2_11, 1), CB.zero) andalso
        CB.overlaps (List.nth (#gammaShifts pSym2_11, 2), CB.one));
      Expect.that ("Sym^3(11a1) gammaShifts sorted [-1, 0, 0, 1]",
        CB.overlaps (List.nth (#gammaShifts pSym3_11, 0), CB.fromInt ~1) andalso
        CB.overlaps (List.nth (#gammaShifts pSym3_11, 1), CB.zero) andalso
        CB.overlaps (List.nth (#gammaShifts pSym3_11, 2), CB.zero) andalso
        CB.overlaps (List.nth (#gammaShifts pSym3_11, 3), CB.one));

      (* 8C checks *)
      expectRBClose ("GChar Q mod 6 trivial conductor = 1", P64, ~50, #conductor (LFun.params lGQ6Triv), RB.one);
      expectAnIntPrefix ("GChar Q mod 6 trivial an", P64, [1, 1, 1, 1, 1, 1], lGQ6Triv);
      expectCBClose ("GChar Q mod 6 trivial L(2) = zeta(2)", PL, ~24,
        #value (LS.eval PL (hGQ6Triv, CB.fromInt 2, 0)), refZ2);

      expectRBClose ("GChar Q mod 12 chi_{-4} conductor = 4", P64, ~50, #conductor (LFun.params lGQ12Chi4), RB.fromInt 4);
      Expect.that ("GChar Q mod 12 chi_{-4} gammaShifts = [1]",
        List.length (#gammaShifts (LFun.params lGQ12Chi4)) = 1 andalso
        CB.overlaps (List.hd (#gammaShifts (LFun.params lGQ12Chi4)), CB.one));
      expectAnIntPrefix ("GChar Q mod 12 chi_{-4} an", P64, [1, 0, ~1, 0, 1, 0, ~1, 0, 1], lGQ12Chi4);
      Expect.that ("GChar Q mod 12 chi_{-4} checkFeq < -20", LS.checkFeq PL (hGQ12Chi4, NONE) < ~20);
      expectCBClose ("GChar Q mod 12 chi_{-4} L(1) = pi/4", PL, ~24,
        #value (LS.eval PL (hGQ12Chi4, CB.one, 0)), refPi4);

      (* 8D check *)
      expectCBClose ("fromEtaQuo Delta tau(41) exact after low-prec cache", 96, ~70,
        Vector.sub (etaAnHi, 40), CB.fromInt 308120442);

      (* 8E check *)
      expectCBClose ("LFun.large(chi_{-4}, 1) = pi/4", P64, ~35, #value largeChi4At1, refPi4);

      (* 8F checks *)
      Expect.eq (fn opt => case opt of SOME n => Z.toString n | NONE => "NONE")
        ("conductor(Q(sqrt(5)), 2..8) = SOME 5", SOME (z 5), fn () => condQ5Opt);
      Expect.eq (fn opt => case opt of SOME n => Z.toString n | NONE => "NONE")
        ("conductor(fromQf(2*I4), 2..6) = SOME 4", SOME (z 4), fn () => condQfOpt);

      (* 8G checks *)
      expectCBClose ("fromGenus2 P4 a_3 = 0", P64, ~40, Vector.sub (anBad7, 2), CB.zero);
      expectCBClose ("fromGenus2 P4 a_5 = -3", P64, ~40, Vector.sub (anBad7, 4), CB.fromInt ~3);
      expectCBClose ("fromGenus2 P4 [I{1}-I*{0}-0] a_7 = 1", P64, ~40, Vector.sub (anBad7, 6), CB.one);

      (* 8H check *)
      Expect.that ("mfFromLfun weight mismatch = NONE", not (Option.isSome recWrongWt));

      (* 8I checks *)
      Expect.that ("H([3],[1,1])(24) p=2 eulerFactor = 1 + 2x^2", ef311_24_2 = intPoly [1, 0, 2]);
      Expect.that ("H([5],[1,1,1,1])(3) p=2 eulerFactor = 1 + x + 6x^2 + 16x^3",
        ef4_3_2 = intPoly [1, 1, 6, 16]);

      (* 8J checks *)
      Expect.eq R.toString ("H1 dual ([2,2],[1,1]) mConst = 16", R.fromInt 16,
        fn () => #mConst (Hgm.params h1Dual));
      Expect.that ("H4(1/2) p=2 tame eulerFactor = 1 - x", ef4_half_2 = intPoly [1, ~1]);
      Expect.that ("H([1,1,1,1],[5])(2) p=2 tame eulerFactor = 1 - x", efSwap4_2_2 = intPoly [1, ~1]);
      Expect.eq IntInf.toString ("H4(1/2) C_TAME0 coef(2) = 1", z 1, fn () => c4_half_2);
      Expect.eq IntInf.toString ("H([1,1,1,1],[5])(2) C_TAME0 coef(2) = 1", z 1, fn () => cSwap4_2_2);
      Expect.that ("H1(16) C_FAKE p=2 eulerFactor = 1 + x + 2x^2", ef1_16_2 = intPoly [1, 1, 2]);
      Expect.eq IntInf.toString ("H1(16) C_FAKE coef(2) = -1", z ~1, fn () => c1_16_2);
      Expect.eq IntInf.toString ("H4(1/3125) C_FAKE coef(5) = 1", z 1, fn () => c4_fake_5);

      (* 8K checks *)
      expectRBClose ("H0(1/164) chi_{-163} conductor = 163", P64, ~50, #conductor pH0_163, RB.fromInt 163);
      Expect.that ("H0(1/164) chi_{-163} has no poles", List.null (#poles (LFun.toSpec lH0_163)));
      Expect.that ("H0(1/164) chi_{-163} checkFeq < -20", LS.checkFeq PL (hH0_163, NONE) < ~20);
      expectCBClose ("H0(1/164) chi_{-163} L(1)", PL, ~24,
        #value (LS.eval PL (hH0_163, CB.one, 0)), refChi163L1);

      (* 8L checks *)
      expectRBClose ("twist(H0, -4)(2) = chi_{-8} conductor = 8", P64, ~50, #conductor pH0TwM4, RB.fromInt 8);
      Expect.that ("twist(H0, -4)(2) gammaShifts = [1]",
        List.length (#gammaShifts pH0TwM4) = 1 andalso
        CB.overlaps (List.hd (#gammaShifts pH0TwM4), CB.one));
      Expect.that ("twist(H0, -4)(2) checkFeq < -20", LS.checkFeq PL (hH0TwM4, NONE) < ~20);
      expectCBClose ("twist(H0, -4)(2) L(1)", PL, ~24,
        #value (LS.eval PL (hH0TwM4, CB.one, 0)), refChiM8L1);

      expectRBClose ("twist(H0, 8)(2) = zeta conductor = 1", P64, ~50, #conductor pH0Tw8, RB.one);
      Expect.that ("twist(H0, 8)(2) has pole", not (List.null (#poles (LFun.toSpec lH0Tw8))));
      expectCBClose ("twist(H0, 8)(2) L(2) = zeta(2)", PL, ~24,
        #value (LS.eval PL (hH0Tw8, CB.fromInt 2, 0)), refZ2);

      (* 8M checks *)
      Expect.eq Int.toString ("Hgm.init large-lcm degree = 56", 56, fn () => #degree pBigLcm);

      (* 8N budget & validation guards *)
      expectMathError ("LFun.an budget guard", MathError.Budget,
        fn () => LFun.an P64 (LFun.riemannZeta (), 3000000));
      expectMathError ("LFun.symPow budget guard", MathError.Budget,
        fn () => LFun.symPow (l11, 300));
      expectMathError ("LFun.conductor huge nMax budget guard", MathError.Budget,
        fn () => LFun.conductor PL (lQ5Pert, SOME (z 1, z 2000000)));
      expectMathError ("LFun.create zero rootNumber rejected", MathError.Domain,
        fn () => LFun.create {
          an = fn _ => fn n => Vector.tabulate (n, fn _ => CB.one),
          dualAn = NONE, gammaShifts = [CB.zero], weight = 1,
          conductor = RB.one, rootNumber = SOME CB.zero, poles = []
        });
      expectMathError ("Hgm.byDegree budget guard", MathError.Budget,
        fn () => Hgm.byDegree (11, NONE));
      expectMathError ("Hgm.coefs budget guard", MathError.Budget,
        fn () => Hgm.coefs (h1, R.fromInt 4, 3000000));
      expectMathError ("Hgm.eulerFactor huge prime budget guard", MathError.Budget,
        fn () => Hgm.eulerFactor (h1, R.fromInt 4, z 1000000007))
    end

  val tests =
    Test.describe "math/lfun/lfun_hgm"
      [Test.it "zeta-create-large-conductor" testZetaCreateLargeConductor,
       Test.it "dirichlet-nf-hecke-gchar" testDirichletNfHeckeGChar,
       Test.it "curves-mf-eta-qf" testCurvesMfEtaQf,
       Test.it "artin" testArtin,
       Test.it "algebraic-ops" testAlgebraicOps,
       Test.it "hgm" testHgm,
       Test.it "errors" testErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure LFunHgmTestMain =
  Main (struct val name = "math/lfun/lfun_hgm" val tests = LFunHgmTest.tests end)
val () = LFunHgmTestMain.main ()
