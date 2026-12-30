(* libraries: test/unit rational math/algebra math/poly math/linalg math/realinf math/nf *)
(* M19 black-box acceptance tests for lib/math/nf Part 5: Bnr (Ray Class Groups & CFT). *)

structure BnrCftTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun ratPoly (cs : R.t list) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.fromList cs)

  fun ratPolyInt (cs : int list) : RatPoly.t =
    ratPoly (List.map R.fromInt cs)

  fun boolVec (bs : bool list) : bool vector =
    Vector.fromList bs

  fun zVec (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map z xs)

  fun zList (xs : int list) : IntInf.int list =
    List.map z xs

  fun intListStr (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun boolVecStr (v : bool vector) : string =
    "[" ^ String.concatWith ", " (List.map (fn b => if b then "true" else "false") (vecToList v)) ^ "]"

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

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (k, acc) = if k <= 0 then acc else go (k - 1, IntInf.* (acc, b))
    in
      go (e, z 1)
    end

  fun idealOne (k : Nf.t) : Ideal.t = Ideal.fromInt (k, z 1)

  fun idealInt (k : Nf.t, n : int) : Ideal.t = Ideal.fromInt (k, z n)

  fun modInt (k : Nf.t, f : int, arch : bool list) : Ideal.modulus =
    (idealInt (k, f), boolVec arch)

  fun sameModulus (k : Nf.t) ((f1, a1) : Ideal.modulus, (f2, a2) : Ideal.modulus) : bool =
    f1 = f2 andalso a1 = a2

  fun showModulus (k : Nf.t) ((f, a) : Ideal.modulus) : string =
    "(N=" ^ R.toString (Ideal.norm (k, f)) ^ ", " ^ boolVecStr a ^ ")"

  fun expectModulus (label : string, k : Nf.t, expected : Ideal.modulus, actual : Ideal.modulus) : unit =
    Expect.equal (sameModulus k, showModulus k) (label, expected, fn () => actual)

  fun isIntegralElt (x : Nf.elt) : bool =
    List.all (fn c => R.den c = z 1) (vecToList (Nf.toCoords x))

  fun evalIntPolyAtReal (prec : int, p : IntPoly.t, x : RB.t) : RB.t =
    let
      val d = IntPoly.degree p
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val ci = RB.fromIntInf (IntPoly.coeff (p, i)) in
            go (i - 1, RB.add prec (RB.mul prec (acc, x), ci))
          end
    in
      if d < 0 then RB.zero else go (d, RB.zero)
    end

  fun rbClose (prec : int, tolExp : int) (expected : RB.t, actual : RB.t) : bool =
    let
      val diff = RB.abs (RB.sub prec (expected, actual))
      val tol = RB.fromRational prec (R.make (z 1, IntInf.<< (z 1, Word.fromInt tolExp)))
    in
      RB.isFinite actual andalso RB.provablyLt (diff, tol)
    end

  fun cbClose (prec : int, tolExp : int) (expected : CB.t, actual : CB.t) : bool =
    let
      val diff = CB.abs prec (CB.sub prec (expected, actual))
      val tol = RB.fromRational prec (R.make (z 1, IntInf.<< (z 1, Word.fromInt tolExp)))
    in
      CB.isFinite actual andalso RB.provablyLt (diff, tol)
    end

  fun rbFromDec (prec : int, s : string) : RB.t =
    case RB.fromString prec s of
      SOME b => b
    | NONE => Expect.fail ("invalid decimal ball literal: " ^ s)

  fun cbFromDec (prec : int, sr : string, si : string) : CB.t =
    CB.rect (rbFromDec (prec, sr), rbFromDec (prec, si))

  fun sameListUnordered (eq : 'a * 'a -> bool) (xs : 'a list, ys : 'a list) : bool =
    List.length xs = List.length ys andalso
    List.all (fn x => List.exists (fn y => eq (x, y)) ys) xs

  fun matMulModCyc (a : IntMat.t, b : IntMat.t, cyc : IntInf.int list) : IntMat.t =
    let
      val p = IntMat.mul (a, b)
      val r = IntMat.rows p
      val c = IntMat.cols p
    in
      IntMat.tabulate (r, c, fn (i, j) =>
        IntInf.mod (IntMat.sub (p, i, j), List.nth (cyc, i)))
    end

  fun vecMatMulModCyc (m : IntMat.t, v : IntInf.int list, cyc : IntInf.int list) : IntInf.int list =
    let
      val rows = IntMat.rows m
      val cols = IntMat.cols m
    in
      List.tabulate (rows, fn i =>
        let
          fun dot (j, acc) =
            if j >= cols then IntInf.mod (acc, List.nth (cyc, i))
            else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (m, i, j), List.nth (v, j))))
        in
          dot (0, z 0)
        end)
    end

  fun verifyClassFieldPolys (label : string, baseBnf : Bnf.t, r : Bnr.t,
                             subOpt : AbelianGroup.subgroup option,
                             polys : Nf.elt PolyCtx.poly list) : unit =
    let
      val k = Bnf.nf baseBnf
      val expectedCond = Bnr.conductor (r, subOpt)
      val grp = Bnr.group r
      val expectedDeg =
        case subOpt of
          NONE => AbelianGroup.order grp
        | SOME s => Option.valOf (#index s)
      val degProd = List.foldl (fn (p, acc) =>
        IntInf.* (acc, IntInf.fromInt (PolyCtx.degree p))) (z 1) polys
    in
      Expect.eq IntInf.toString (label ^ "-degProd", expectedDeg, fn () => degProd);
      List.app (fn p =>
        let
          val isAb = Rnf.isAbelian (k, p)
          val condOpt = Rnf.conductor (baseBnf, p)
        in
          Expect.that (label ^ "-abelian", isAb);
          case condOpt of
            NONE => Expect.that (label ^ "-has-conductor", false)
          | SOME {modulus = mP, ...} =>
              let
                val (fP, aP) = mP
                val (fE, aE) = expectedCond
                val (_, denDiv) = Ideal.toMatrix (Ideal.divI (k, fE, fP))
                val archDiv =
                  Vector.length aP = Vector.length aE andalso
                  let
                    fun chk i =
                      if i >= Vector.length aP then true
                      else (not (Vector.sub (aP, i)) orelse Vector.sub (aE, i)) andalso chk (i + 1)
                  in
                    chk 0
                  end
              in
                Expect.that (label ^ "-cond-divides", denDiv = z 1 andalso archDiv);
                if List.length polys = 1 then
                  (expectModulus (label ^ "-exact-cond", k, expectedCond, mP);
                   case subOpt of
                     NONE =>
                       let
                         val ng = Rnf.normGroup (baseBnf, expectedCond, p)
                       in
                         Expect.eq IntInf.toString (label ^ "-norm-idx", expectedDeg, fn () => Option.valOf (#index ng))
                       end
                   | SOME sub =>
                       let
                         val mR = Bnr.modulus r
                         val ng = Rnf.normGroup (baseBnf, mR, p)
                       in
                         Expect.that (label ^ "-norm-group-eq", #hnfRows ng = #hnfRows sub)
                       end)
                else ()
              end
        end) polys
    end

  fun verifyConductorDiscFormula (label : string, r : Bnr.t, sub : AbelianGroup.subgroup) : unit =
    let
      val k = Bnf.nf (Bnr.bnf r)
      val dK = IntInf.abs (Nf.fieldDisc k)
      val chars = Bnr.charList (r, sub, NONE)
      val degRel = Option.valOf (#index sub)
      val {degree, r1, absDisc} = Bnr.disc (r, SOME sub)
      val r2 = (IntInf.toInt degree - r1) div 2
      val charCondProd = List.foldl (fn (chi, acc) =>
        let
          val (fChi, _) = Bnr.conductorOfChar (r, chi)
          val nChi = R.num (Ideal.norm (k, fChi))
        in
          IntInf.* (acc, nChi)
        end) (z 1) chars
      val magFormula = IntInf.* (powInf (dK, IntInf.toInt degRel), charCondProd)
      val signedFormula = if r2 mod 2 = 1 then IntInf.~ magFormula else magFormula
    in
      Expect.eq IntInf.toString (label ^ "-charCount", degRel, fn () => IntInf.fromInt (List.length chars));
      Expect.eq IntInf.toString (label ^ "-cond-disc", signedFormula, fn () => absDisc)
    end

  (* ---- 1. Ray class groups, conductors, discriminants, characters ---- *)
  fun testRayGroupsConductorsDiscs () =
    let
      (* 1A. Rational field Q *)
      val bnfQ = Bnf.certify (Bnf.init {poly = intPoly [0, 1], prec = 128, tech = NONE})
      val kQ = Bnf.nf bnfQ
      val rQ5t = Bnr.init (bnfQ, modInt (kQ, 5, [true]), true)
      val rQ5f = Bnr.init (bnfQ, modInt (kQ, 5, [false]), false)
      val rQ8t = Bnr.init (bnfQ, modInt (kQ, 8, [true]), true)
      val rQ8f = Bnr.init (bnfQ, modInt (kQ, 8, [false]), false)
      val rQ10t = Bnr.init (bnfQ, modInt (kQ, 10, [true]), false)

      val _ = Expect.that ("bnf-same-pol", Nf.pol (Bnf.nf (Bnr.bnf rQ5t)) = Nf.pol kQ)
      val _ = expectModulus ("modulus-Q5t", kQ, modInt (kQ, 5, [true]), Bnr.modulus rQ5t)
      val _ = Expect.eq intListStr ("Q5t-cyc", zList [4], fn () => AbelianGroup.invariants (Bnr.group rQ5t))
      val _ = Expect.eq intListStr ("Q5f-cyc", zList [2], fn () => AbelianGroup.invariants (Bnr.group rQ5f))
      val _ = Expect.eq intListStr ("Q8t-cyc", zList [2, 2], fn () => AbelianGroup.invariants (Bnr.group rQ8t))
      val _ = Expect.eq intListStr ("Q8f-cyc", zList [2], fn () => AbelianGroup.invariants (Bnr.group rQ8f))
      val _ = Expect.eq intListStr ("Q10t-cyc", zList [4], fn () => AbelianGroup.invariants (Bnr.group rQ10t))

      (* classNo with NONE and SOME subgroup *)
      val subQ8idx2 = List.hd (AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} (Bnr.group rQ8t))
      val _ = Expect.eq IntInf.toString ("classNo-Q5t", z 4,
        fn () => Bnr.classNo (bnfQ, modInt (kQ, 5, [true]), NONE))
      val _ = Expect.eq IntInf.toString ("classNo-Q8t-sub", z 2,
        fn () => Bnr.classNo (bnfQ, modInt (kQ, 8, [true]), SOME subQ8idx2))

      (* classNoList vs classNo *)
      val idlBuckets = Ideal.list (kQ, 12)
      val bidBuckets = Ideal.listArch (kQ, idlBuckets, boolVec [true])
      val cnoVec = Bnr.classNoList (bnfQ, bidBuckets)
      val _ = Vector.appi (fn (normIdx, cList) =>
        let
          val pairs = Vector.sub (bidBuckets, normIdx)
        in
          Expect.eq Int.toString ("classNoList-len-" ^ Int.toString normIdx,
            List.length pairs, fn () => List.length cList);
          ListPair.app (fn ((idl, _), cVal) =>
            Expect.eq IntInf.toString ("classNoList-match-" ^ Int.toString normIdx,
              Bnr.classNo (bnfQ, (idl, boolVec [true]), NONE), fn () => cVal)) (pairs, cList)
        end) cnoVec

      (* isPrincipal over Q *)
      val p11 = Bnr.isPrincipal (rQ5t, idealInt (kQ, 11))
      val _ = Expect.eq intListStr ("isPrincipal-11-Q5t", zList [0], fn () => #coords p11)
      val _ = case #generator p11 of
          NONE => Expect.that ("isPrincipal-11-gen", false)
        | SOME g =>
            let
              val gInt = R.num (Vector.sub (Nf.toCoords g, 0))
            in
              Expect.that ("isPrincipal-11-gen-pos-mod5",
                isIntegralElt g andalso gInt > z 0 andalso IntInf.mod (gInt, z 5) = z 1 andalso
                IntInf.abs gInt = z 11)
            end
      val p4t = Bnr.isPrincipal (rQ5t, idealInt (kQ, 4))
      val _ = Expect.that ("isPrincipal-4-Q5t-nontrivial",
        List.exists (fn c => c <> z 0) (#coords p4t) andalso not (Option.isSome (#generator p4t)))
      val p4f = Bnr.isPrincipal (rQ5f, idealInt (kQ, 4))
      val _ = Expect.eq intListStr ("isPrincipal-4-Q5f", zList [0], fn () => #coords p4f)
      val _ = Expect.that ("isPrincipal-4-Q5f-hasGen", Option.isSome (#generator p4f))

      (* conductors & discriminants over Q *)
      val _ = Expect.that ("isCond-Q5t", Bnr.isConductor (rQ5t, NONE))
      val _ = Expect.that ("isCond-Q10t-false", not (Bnr.isConductor (rQ10t, NONE)))
      val _ = expectModulus ("cond-Q10t", kQ, modInt (kQ, 5, [true]), Bnr.conductor (rQ10t, NONE))
      val dQ5t = Bnr.disc (rQ5t, NONE)
      val _ = Expect.eq IntInf.toString ("disc-Q5t-deg", z 4, fn () => #degree dQ5t)
      val _ = Expect.eq Int.toString ("disc-Q5t-r1", 0, fn () => #r1 dQ5t)
      val _ = Expect.eq IntInf.toString ("disc-Q5t-abs", z 125, fn () => #absDisc dQ5t)
      val dQ8t = Bnr.disc (rQ8t, NONE)
      val _ = Expect.eq IntInf.toString ("disc-Q8t-abs", z 256, fn () => #absDisc dQ8t)

      (* charList + conductorOfChar + conductor-discriminant formula over Q(8, [true]) *)
      val trivSubQ8 = {index = SOME (z 4), hnfRows = Vector.fromList [zVec [2, 0], zVec [0, 2]]}
      val _ = verifyConductorDiscFormula ("Q8t", rQ8t, trivSubQ8)

      (* discList over Q with bound 12 *)
      val dListAll = Bnr.discList (bnfQ, 12, NONE)
      val _ = Expect.that ("discList-Q12-nonempty", not (List.null dListAll))
      val _ = List.app (fn item =>
        let
          val rIt = Bnr.init (bnfQ, #modulus item, false)
          val dIt = Bnr.disc (rIt, NONE)
        in
          Expect.that ("discList-isCond", Bnr.isConductor (rIt, NONE));
          Expect.eq IntInf.toString ("discList-deg", #degree dIt, fn () => #degree item);
          Expect.eq IntInf.toString ("discList-disc", #absDisc dIt, fn () => #absDisc item)
        end) dListAll
      val _ = Expect.that ("discList-has-Q-sqrt5",
        List.exists (fn it => #degree it = z 2 andalso #absDisc it = z 5) dListAll)
      val _ = Expect.that ("discList-has-Q-sqrt-3",
        List.exists (fn it => #degree it = z 2 andalso #absDisc it = z ~3) dListAll)
      val _ = Expect.that ("discList-has-Q-zeta5",
        List.exists (fn it => #degree it = z 4 andalso #absDisc it = z 125) dListAll)

      (* 1B. Imaginary quadratic Q(sqrt(-23)): y^2 + y + 6, h = 3 *)
      val bnf23 = Bnf.certify (Bnf.init {poly = intPoly [6, 1, 1], prec = 128, tech = NONE})
      val k23 = Bnf.nf bnf23
      val r23_1 = Bnr.init (bnf23, modInt (k23, 1, []), true)
      val r23_2 = Bnr.init (bnf23, modInt (k23, 2, []), false)
      val r23_3 = Bnr.init (bnf23, modInt (k23, 3, []), true)
      val r23_5 = Bnr.init (bnf23, modInt (k23, 5, []), false)
      val _ = Expect.eq intListStr ("Qsqrt-23-f1-cyc", zList [3], fn () => AbelianGroup.invariants (Bnr.group r23_1))
      val _ = Expect.eq intListStr ("Qsqrt-23-f2-cyc", zList [3], fn () => AbelianGroup.invariants (Bnr.group r23_2))
      val _ = Expect.that ("Qsqrt-23-f2-notCond", not (Bnr.isConductor (r23_2, NONE)))
      val _ = expectModulus ("Qsqrt-23-f2-cond", k23, modInt (k23, 1, []), Bnr.conductor (r23_2, NONE))
      val _ = Expect.eq intListStr ("Qsqrt-23-f3-cyc", zList [6], fn () => AbelianGroup.invariants (Bnr.group r23_3))
      val _ = Expect.that ("Qsqrt-23-f3-isCond", Bnr.isConductor (r23_3, NONE))
      val _ = Expect.eq IntInf.toString ("Qsqrt-23-f5-ord", z 36,
        fn () => AbelianGroup.order (Bnr.group r23_5))
      val _ = Expect.eq IntInf.toString ("Qsqrt-23-f1-disc", z ~12167,
        fn () => #absDisc (Bnr.disc (r23_1, NONE)))
      val _ = verifyConductorDiscFormula ("Qsqrt-23-f3", r23_3,
        {index = SOME (z 6), hnfRows = Vector.fromList [zVec [6]]})

      (* 1C. Imaginary quadratic Q(sqrt(-5)): y^2 + 5, h = 2 *)
      val bnf5m = Bnf.certify (Bnf.init {poly = intPoly [5, 0, 1], prec = 128, tech = NONE})
      val k5m = Bnf.nf bnf5m
      val r5m_3 = Bnr.init (bnf5m, modInt (k5m, 3, []), true)
      val r5m_4 = Bnr.init (bnf5m, modInt (k5m, 4, []), false)
      val _ = Expect.eq intListStr ("Qsqrt-5-f3-cyc", zList [2, 2], fn () => AbelianGroup.invariants (Bnr.group r5m_3))
      val _ = Expect.eq intListStr ("Qsqrt-5-f4-cyc", zList [2, 4], fn () => AbelianGroup.invariants (Bnr.group r5m_4))
      val trivSub5m3 = {index = SOME (z 4), hnfRows = Vector.fromList [zVec [2, 0], zVec [0, 2]]}
      val _ = verifyConductorDiscFormula ("Qsqrt-5-f3", r5m_3, trivSub5m3)

      (* charList with valsOpt constraint: check chi(sqrt(-5)) = 1/2 (i.e., -1) *)
      val sqrtM5 = Nf.algToBasis (k5m, ratPolyInt [0, 1])
      val charsHalf = Bnr.charList (r5m_3, trivSub5m3, SOME [(sqrtM5, R.make (z 1, z 2))])
      val _ = Expect.that ("charList-valsOpt-nonempty", not (List.null charsHalf))
      val _ = List.app (fn chi =>
        let
          val cElt = #coords (Bnr.isPrincipal (r5m_3, Ideal.hnf (k5m, [sqrtM5])))
          val ev = AbelianGroup.charEvalRational (Bnr.group r5m_3, chi, cElt)
        in
          Expect.eq R.toString ("charList-valsOpt-check", R.make (z 1, z 2), fn () => ev)
        end) charsHalf

      (* 1D. Real quadratic Q(sqrt(3)): y^2 - 3, N(eps) = +1 *)
      val bnf3 = Bnf.certify (Bnf.init {poly = intPoly [~3, 0, 1], prec = 128, tech = NONE})
      val k3 = Bnf.nf bnf3
      val r3_narrow = Bnr.init (bnf3, modInt (k3, 1, [true, true]), false)
      val r3_5f = Bnr.init (bnf3, modInt (k3, 5, [false, false]), false)
      val r3_5t = Bnr.init (bnf3, modInt (k3, 5, [true, true]), false)
      val _ = Expect.eq intListStr ("Qsqrt3-narrow-cyc", zList [2], fn () => AbelianGroup.invariants (Bnr.group r3_narrow))
      val _ = Expect.eq IntInf.toString ("Qsqrt3-narrow-disc", z 144,
        fn () => #absDisc (Bnr.disc (r3_narrow, NONE)))
      val _ = Expect.eq intListStr ("Qsqrt3-5f-cyc", zList [4], fn () => AbelianGroup.invariants (Bnr.group r3_5f))
      val _ = Expect.eq IntInf.toString ("Qsqrt3-5f-disc", z 324000000,
        fn () => #absDisc (Bnr.disc (r3_5f, NONE)))
      val _ = Expect.eq intListStr ("Qsqrt3-5t-cyc", zList [2, 8], fn () => AbelianGroup.invariants (Bnr.group r3_5t))

      (* 1E. Real quadratic Q(sqrt(5)): y^2 - y - 1, N(eps) = -1 *)
      val bnf5 = Bnf.certify (Bnf.init {poly = intPoly [~1, ~1, 1], prec = 128, tech = NONE})
      val k5 = Bnf.nf bnf5
      val r5_narrow = Bnr.init (bnf5, modInt (k5, 1, [true, true]), false)
      val r5_7f = Bnr.init (bnf5, modInt (k5, 7, [false, false]), true)
      val r5_8f = Bnr.init (bnf5, modInt (k5, 8, [false, false]), false)
      val _ = Expect.eq intListStr ("Qsqrt5-narrow-cyc", [], fn () => AbelianGroup.invariants (Bnr.group r5_narrow))
      val _ = Expect.eq intListStr ("Qsqrt5-7f-cyc", zList [3], fn () => AbelianGroup.invariants (Bnr.group r5_7f))
      val _ = Expect.that ("Qsqrt5-7f-isCond", Bnr.isConductor (r5_7f, NONE))
      val _ = Expect.eq IntInf.toString ("Qsqrt5-7f-disc", z 300125,
        fn () => #absDisc (Bnr.disc (r5_7f, NONE)))
      val _ = Expect.eq intListStr ("Qsqrt5-8f-cyc", zList [2], fn () => AbelianGroup.invariants (Bnr.group r5_8f))
      val _ = Expect.eq IntInf.toString ("Qsqrt5-8f-disc", z 1600,
        fn () => #absDisc (Bnr.disc (r5_8f, NONE)))

      (* 1F. Cubic fields: totally real y^3 - y^2 - 2y + 1 and mixed y^3 - y - 1 *)
      val bnfC3 = Bnf.certify (Bnf.init {poly = intPoly [1, ~2, ~1, 1], prec = 128, tech = NONE})
      val kC3 = Bnf.nf bnfC3
      val rC3_narrow = Bnr.init (bnfC3, modInt (kC3, 1, [true, true, true]), false)
      val rC3_5 = Bnr.init (bnfC3, modInt (kC3, 5, [false, false, false]), false)
      val rC3_13 = Bnr.init (bnfC3, modInt (kC3, 13, [false, false, false]), false)
      val _ = Expect.eq intListStr ("cubic-real-narrow", [], fn () => AbelianGroup.invariants (Bnr.group rC3_narrow))
      val _ = Expect.eq intListStr ("cubic-real-5-cyc", zList [2], fn () => AbelianGroup.invariants (Bnr.group rC3_5))
      val _ = Expect.eq intListStr ("cubic-real-13-cyc", zList [6], fn () => AbelianGroup.invariants (Bnr.group rC3_13))

      val bnfMix = Bnf.certify (Bnf.init {poly = intPoly [~1, ~1, 0, 1], prec = 128, tech = NONE})
      val kMix = Bnf.nf bnfMix
      val rMix_4 = Bnr.init (bnfMix, modInt (kMix, 4, [false]), false)
      val rMix_7 = Bnr.init (bnfMix, modInt (kMix, 7, [false]), false)
      val rMix_8 = Bnr.init (bnfMix, modInt (kMix, 8, [false]), false)
      val _ = Expect.eq intListStr ("cubic-mix-4-cyc", zList [2], fn () => AbelianGroup.invariants (Bnr.group rMix_4))
      val _ = Expect.eq intListStr ("cubic-mix-7-cyc", zList [3], fn () => AbelianGroup.invariants (Bnr.group rMix_7))
      val _ = Expect.eq intListStr ("cubic-mix-8-cyc", zList [2, 4], fn () => AbelianGroup.invariants (Bnr.group rMix_8))
    in
      ()
    end

  (* ---- 2. Galois action, maps & compositum ---- *)
  fun testGaloisMapCompositum () =
    let
      (* 2A. Galois action on Q(sqrt(-5)) at m = (3, []) where Cl_3 = C_2 x C_2 *)
      val bnf5m = Bnf.certify (Bnf.init {poly = intPoly [5, 0, 1], prec = 128, tech = NONE})
      val k5m = Bnf.nf bnf5m
      val r3 = Bnr.init (bnf5m, modInt (k5m, 3, []), true)
      val grp3 = Bnr.group r3
      val cyc3 = AbelianGroup.invariants grp3
      val autos = Nf.galoisConj k5m
      val conjAuto =
        case List.find (fn a => a <> RatPoly.x) autos of
          SOME a => a
        | NONE => Expect.fail "Q(sqrt(-5)) missing nontrivial automorphism"
      val mGal = Bnr.galoisMatrix (r3, conjAuto)
      val mGalSq = matMulModCyc (mGal, mGal, cyc3)
      val idMat2 = IntMat.identity 2
      val _ = Expect.that ("galoisMatrix-order2", mGalSq = idMat2)

      (* Verify galoisApply agrees with galoisMatrix on an ideal class *)
      val prs7 = Ideal.primeDec (k5m, z 7, NONE)
      val pr7a = Ideal.fromPrime (k5m, List.hd prs7)
      val coords7 = #coords (Bnr.isPrincipal (r3, pr7a))
      val galApply7 = Bnr.galoisApply (r3, conjAuto, pr7a)
      val matAction7 = vecMatMulModCyc (mGal, coords7, cyc3)
      val _ = Expect.eq intListStr ("galoisApply-matches-matrix", matAction7, fn () => galApply7)

      (* All 3 index-2 subgroups of Cl_3(Q(sqrt(-5))) are abelian/Galois over Q *)
      val subsIdx2 = AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} grp3
      val _ = Expect.eq Int.toString ("Qsqrt-5-f3-idx2-count", 3, fn () => List.length subsIdx2)
      val _ = Expect.that ("Qsqrt-5-f3-idx2-allGalois",
        List.all (fn s => Bnr.isGalois (r3, s)) subsIdx2)

      (* Over Q(i) at m = (13, []), Cl_13 = C_12 x C_3 has 4 index-3 subgroups:
         2 with conductor 13 (Galois) and 2 with split-prime conductor p_i (non-Galois) *)
      val bnfi = Bnf.certify (Bnf.init {poly = intPoly [1, 0, 1], prec = 128, tech = NONE})
      val ki = Bnf.nf bnfi
      val ri13 = Bnr.init (bnfi, modInt (ki, 13, []), true)
      val subsIdx3 = AbelianGroup.subgroupList {bound = SOME (z 3), exactIndex = true} (Bnr.group ri13)
      val _ = Expect.eq Int.toString ("Qi-f13-idx3-count", 4, fn () => List.length subsIdx3)
      val galFlags13 = List.map (fn s => Bnr.isGalois (ri13, s)) subsIdx3
      val nGal = List.length (List.filter (fn b => b) galFlags13)
      val nNonGal = List.length (List.filter (fn b => not b) galFlags13)
      val _ = Expect.eq Int.toString ("isGalois-true-count", 2, fn () => nGal)
      val _ = Expect.eq Int.toString ("isGalois-false-count", 2, fn () => nNonGal)

      (* Also verify isGalois false for asymmetric archimedean signature over Q(sqrt(3)) *)
      val bnf3 = Bnf.certify (Bnf.init {poly = intPoly [~3, 0, 1], prec = 128, tech = NONE})
      val k3 = Bnf.nf bnf3
      val r3_asym = Bnr.init (bnf3, modInt (k3, 5, [true, false]), true)
      val trivAsym = {index = SOME (AbelianGroup.order (Bnr.group r3_asym)),
        hnfRows = Vector.fromList (List.tabulate (List.length (AbelianGroup.invariants (Bnr.group r3_asym)), fn i =>
          Vector.tabulate (List.length (AbelianGroup.invariants (Bnr.group r3_asym)), fn j =>
            if i = j then List.nth (AbelianGroup.invariants (Bnr.group r3_asym), i) else z 0)))}
      val _ = Expect.that ("isGalois-asym-arch-false", not (Bnr.isGalois (r3_asym, trivAsym)))

      (* Non-Galois cubic y^3 - y - 1: whole subgroup (K itself) is not Galois over Q *)
      val bnfMix = Bnf.certify (Bnf.init {poly = intPoly [~1, ~1, 0, 1], prec = 128, tech = NONE})
      val kMix = Bnf.nf bnfMix
      val rMix4 = Bnr.init (bnfMix, modInt (kMix, 4, [false]), true)
      val wholeMix4 : AbelianGroup.subgroup = {index = SOME (z 1), hnfRows = Vector.fromList [zVec [1]]}
      val _ = Expect.that ("isGalois-nonGalois-base-false", not (Bnr.isGalois (rMix4, wholeMix4)))

      (* 2B. map: Cl_{(15, [true])}(Q) -> Cl_{(5, [false])}(Q) *)
      val bnfQ = Bnf.certify (Bnf.init {poly = intPoly [0, 1], prec = 128, tech = NONE})
      val kQ = Bnf.nf bnfQ
      val rQ15t = Bnr.init (bnfQ, modInt (kQ, 15, [true]), true)
      val rQ5f = Bnr.init (bnfQ, modInt (kQ, 5, [false]), true)
      val mProj = Bnr.map (rQ15t, rQ5f)
      val _ = Expect.eq Int.toString ("map-rows", 1, fn () => IntMat.rows mProj)
      val _ = Expect.eq Int.toString ("map-cols", 2, fn () => IntMat.cols mProj)
      val _ = List.app (fn pInt =>
        let
          val idl = idealInt (kQ, pInt)
          val c1 = #coords (Bnr.isPrincipal (rQ15t, idl))
          val c2 = #coords (Bnr.isPrincipal (rQ5f, idl))
          val mapped = vecMatMulModCyc (mProj, c1, AbelianGroup.invariants (Bnr.group rQ5f))
        in
          Expect.eq intListStr ("map-commutes-" ^ Int.toString pInt, c2, fn () => mapped)
        end) [2, 7, 11, 13]
      val _ = Expect.that ("map-self-identity", Bnr.map (rQ5f, rQ5f) = IntMat.identity 1)

      (* 2C. compositum: Q(sqrt(5)) from (5, [false]) and Q(sqrt(2)) from (8, [false]) *)
      val rQ8f = Bnr.init (bnfQ, modInt (kQ, 8, [false]), true)
      val triv5 : AbelianGroup.subgroup = {index = SOME (z 2), hnfRows = Vector.fromList [zVec [2]]}
      val triv8 : AbelianGroup.subgroup = {index = SOME (z 2), hnfRows = Vector.fromList [zVec [2]]}
      val (rComp, subComp) = Bnr.compositum (rQ5f, triv5, rQ8f, triv8)
      val _ = expectModulus ("compositum-lcm-mod", kQ, modInt (kQ, 40, [false]), Bnr.modulus rComp)
      val _ = Expect.eq IntInf.toString ("compositum-deg", z 4, fn () => Option.valOf (#index subComp))
      val dComp = Bnr.disc (rComp, SOME subComp)
      val _ = Expect.eq IntInf.toString ("compositum-disc", z 1600, fn () => #absDisc dComp)
    in
      ()
    end

  (* ---- 3. Class field construction, L(1, chi), root numbers, Stark ---- *)
  fun testClassFieldL1RootStark () =
    let
      val prec = 128

      (* 3A. classField over Q: C_4 and C_2 x C_2 *)
      val bnfQ = Bnf.certify (Bnf.init {poly = intPoly [0, 1], prec = prec, tech = NONE})
      val kQ = Bnf.nf bnfQ
      val rQ5t = Bnr.init (bnfQ, modInt (kQ, 5, [true]), true)
      val cfQ5t = Bnr.classField (rQ5t, NONE)
      val _ = Expect.eq Int.toString ("cf-Q5t-count", 1, fn () => List.length cfQ5t)
      val _ = verifyClassFieldPolys ("cf-Q5t", bnfQ, rQ5t, NONE, cfQ5t)

      val rQ8t = Bnr.init (bnfQ, modInt (kQ, 8, [true]), true)
      val cfQ8t = Bnr.classField (rQ8t, NONE)
      val _ = Expect.eq Int.toString ("cf-Q8t-count", 2, fn () => List.length cfQ8t)
      val _ = verifyClassFieldPolys ("cf-Q8t", bnfQ, rQ8t, NONE, cfQ8t)

      (* 3B. classField (Kummer) over imaginary quadratic Q(sqrt(-23)) & Q(sqrt(-5)) *)
      val bnf23 = Bnf.certify (Bnf.init {poly = intPoly [6, 1, 1], prec = prec, tech = NONE})
      val r23_1 = Bnr.init (bnf23, modInt (Bnf.nf bnf23, 1, []), true)
      val cf23 = Bnr.classField (r23_1, NONE)
      val _ = Expect.eq Int.toString ("cf-Qsqrt-23-count", 1, fn () => List.length cf23)
      val _ = verifyClassFieldPolys ("cf-Qsqrt-23", bnf23, r23_1, NONE, cf23)

      val bnf5m = Bnf.certify (Bnf.init {poly = intPoly [5, 0, 1], prec = prec, tech = NONE})
      val r5m_3 = Bnr.init (bnf5m, modInt (Bnf.nf bnf5m, 3, []), true)
      val cf5m_3 = Bnr.classField (r5m_3, NONE)
      val _ = Expect.eq Int.toString ("cf-Qsqrt-5-f3-count", 2, fn () => List.length cf5m_3)
      val _ = verifyClassFieldPolys ("cf-Qsqrt-5-f3", bnf5m, r5m_3, NONE, cf5m_3)

      (* 3C. classField (Kummer) over mixed non-Galois cubic y^3 - y - 1 *)
      val bnfMix = Bnf.certify (Bnf.init {poly = intPoly [~1, ~1, 0, 1], prec = prec, tech = NONE})
      val rMix5 = Bnr.init (bnfMix, modInt (Bnf.nf bnfMix, 5, [false]), true)
      val cfMix5 = Bnr.classField (rMix5, NONE)
      val _ = Expect.eq Int.toString ("cf-mix5-count", 1, fn () => List.length cfMix5)
      val _ = verifyClassFieldPolys ("cf-mix5", bnfMix, rMix5, NONE, cfMix5)

      (* 3D. classField (Stark) over totally real Q(sqrt(5)) at (7, [false, false]) *)
      val bnf5 = Bnf.certify (Bnf.init {poly = intPoly [~1, ~1, 1], prec = prec, tech = NONE})
      val k5 = Bnf.nf bnf5
      val r5_7 = Bnr.init (bnf5, modInt (k5, 7, [false, false]), true)
      val cf5_7 = Bnr.classField (r5_7, NONE)
      val _ = Expect.eq Int.toString ("cf-Qsqrt5-7f-count", 1, fn () => List.length cf5_7)
      val _ = verifyClassFieldPolys ("cf-Qsqrt5-7f", bnf5, r5_7, NONE, cf5_7)

      (* 3E. l1: L(1, chi) over Q (5, [true]) vs exact closed form & analytic class number *)
      val l1Q5t = Bnr.l1 96 (rQ5t, NONE)
      val _ = Expect.eq Int.toString ("l1-Q5t-count", 3, fn () => List.length l1Q5t)
      val quadVal =
        case List.find (fn (chi, _) => AbelianGroup.charOrder (Bnr.group rQ5t, chi) = z 2) l1Q5t of
          SOME (_, v) => v
        | NONE => Expect.fail "missing quadratic character in Q5t"
      (* Exact L(1, chi_5) = 2 * ln((1+sqrt(5))/2) / sqrt(5) *)
      val sqrt5 = RB.sqrt 96 (RB.fromInt 5)
      val phi = RB.mul2Exp (RB.add 96 (RB.one, sqrt5), z ~1)
      val exactL1Quad = RB.divide 96 (RB.mul2Exp (RealElem.ln 96 phi, z 1), sqrt5)
      val _ = Expect.that ("l1-Q5t-quad-exact",
        cbClose (96, 48) (CB.fromRealBall exactL1Quad, quadVal))
      (* Analytic class number formula for Q(zeta_5): Res zeta = (2*pi)^2 * R / (10 * sqrt(125)) *)
      val prodL1Q5t = List.foldl (fn ((_, v), acc) => CB.mul 96 (acc, v)) CB.one l1Q5t
      val tau = RB.mul2Exp (RealConst.pi 96, z 1)
      val regZ5 = RB.mul2Exp (RealElem.ln 96 phi, z 1)
      val zetaResZ5 = RB.divide 96 (RB.mul 96 (RB.sqr 96 tau, regZ5),
        RB.mul 96 (RB.fromInt 10, RB.sqrt 96 (RB.fromInt 125)))
      val _ = Expect.that ("l1-Q5t-analytic-classno",
        cbClose (96, 40) (CB.fromRealBall zetaResZ5, prodL1Q5t))

      (* l1 over Q(sqrt(-23)) at (1, []): match PARI and analytic class number of Hilbert class field *)
      val l1_23 = Bnr.l1 96 (r23_1, NONE)
      val _ = Expect.eq Int.toString ("l1-Qsqrt-23-count", 2, fn () => List.length l1_23)
      val expected23 = cbFromDec (96, "0.36840932071582682111", "0.0")
      val _ = List.app (fn (_, v) =>
        Expect.that ("l1-Qsqrt-23-val", cbClose (96, 40) (expected23, v))) l1_23
      (* Also check prod L(1, chi) = Res(zeta_H) / Res(zeta_K) *)
      val {absPoly = hcfPoly, ...} = Rnf.equation (Bnf.nf bnf23, List.hd cf23)
      val bnfH = Bnf.certify (Bnf.init {poly = hcfPoly, prec = 128, tech = NONE})
      val regH = Bnf.regulator bnfH
      val hH = AbelianGroup.order (#group (Bnf.classGroup bnfH))
      val wH = #1 (Bnf.torsionUnit bnfH)
      val dHAbs = IntInf.abs (Nf.fieldDisc (Bnf.nf bnfH))
      val (_, r2H) = Nf.sign (Bnf.nf bnfH)
      val resZetaH = RB.divide 96
        (RB.mul 96 (RB.powInt 96 (tau, z r2H), RB.mul 96 (RB.fromIntInf hH, regH)),
         RB.mul 96 (RB.fromInt wH, RB.sqrt 96 (RB.fromIntInf dHAbs)))
      val resZeta23 = RB.divide 96 (RB.mul 96 (RB.fromInt 3, RealConst.pi 96),
        RB.sqrt 96 (RB.fromInt 23))
      val prodL1_23 = List.foldl (fn ((_, v), acc) => CB.mul 96 (acc, v)) CB.one l1_23
      val _ = Expect.that ("l1-Qsqrt-23-classno-ratio",
        cbClose (96, 36) (CB.fromRealBall (RB.divide 96 (resZetaH, resZeta23)), prodL1_23))

      (* l1 over Q(sqrt(5)) at (7, [false, false]) *)
      val l1_5_7 = Bnr.l1 96 (r5_7, NONE)
      val _ = Expect.eq Int.toString ("l1-Qsqrt5-7f-count", 2, fn () => List.length l1_5_7)
      val exp5_7a = cbFromDec (96, "0.66624411544048114524", "0.03037591797241467168")
      val exp5_7b = CB.conj exp5_7a
      val _ = Expect.that ("l1-Qsqrt5-7f-match",
        sameListUnordered (cbClose (96, 36)) ([exp5_7a, exp5_7b], List.map #2 l1_5_7))

      (* 3F. rootNumber: |W(chi)| = 1, W(chi_bar) = conj(W(chi)), real quad chars = 1 *)
      val grpQ5t = Bnr.group rQ5t
      val allCharsQ5t = Bnr.charList (rQ5t, {index = SOME (z 4), hnfRows = Vector.fromList [zVec [4]]}, NONE)
      val _ = List.app (fn chi =>
        let
          val w = Bnr.rootNumber 96 (rQ5t, chi)
          val wBar = Bnr.rootNumber 96 (rQ5t, AbelianGroup.charConj (grpQ5t, chi))
          val absW = CB.abs 96 w
          val ord = AbelianGroup.charOrder (grpQ5t, chi)
        in
          Expect.that ("rootNumber-unit-modulus", RB.containsInt (absW, z 1));
          Expect.that ("rootNumber-conj-symmetry", cbClose (96, 56) (CB.conj w, wBar));
          if ord = z 1 orelse ord = z 2 then
            Expect.that ("rootNumber-quad-Q5t-one", cbClose (96, 56) (CB.one, w))
          else
            let
              val expRe = rbFromDec (96, "0.85065080835203993218")
              val expImAbs = rbFromDec (96, "0.52573111211913360603")
            in
              Expect.that ("rootNumber-ord4-re", rbClose (96, 48) (expRe, CB.re w));
              Expect.that ("rootNumber-ord4-im", rbClose (96, 48) (expImAbs, RB.abs (CB.im w)))
            end
        end) allCharsQ5t

      val _ = List.app (fn (chi, _) =>
        let
          val w = Bnr.rootNumber 96 (r23_1, chi)
        in
          Expect.that ("rootNumber-Qsqrt-23-unit", RB.containsInt (CB.abs 96 w, z 1));
          Expect.that ("rootNumber-Qsqrt-23-one", cbClose (96, 48) (CB.one, w))
        end) l1_23

      val _ = List.app (fn (chi, _) =>
        let
          val w = Bnr.rootNumber 96 (r5_7, chi)
        in
          Expect.that ("rootNumber-Qsqrt5-7f-unit", RB.containsInt (CB.abs 96 w, z 1))
        end) l1_5_7

      (* 3G. stark & starkUnit *)
      (* Over Q at (5, [false]) *)
      val rQ5f = Bnr.init (bnfQ, modInt (kQ, 5, [false]), false)
      val starkQ5f = Bnr.stark 96 (rQ5f, NONE)
      val unitsQ5f = Bnr.starkUnit 96 (rQ5f, NONE)
      val _ = Expect.eq Int.toString ("stark-Q5f-len", 1, fn () => List.length starkQ5f)
      val pQ5f = List.hd starkQ5f
      val _ = Expect.eq Int.toString ("stark-Q5f-deg", 2, fn () => IntPoly.degree pQ5f)
      val _ = Expect.eq IntInf.toString ("stark-Q5f-disc", z 5, fn () => IntPoly.disc pQ5f)
      val _ = Expect.eq Int.toString ("starkUnit-Q5f-len", 2, fn () => List.length unitsQ5f)
      val _ = List.app (fn u =>
        Expect.that ("starkUnit-Q5f-root",
          rbClose (96, 48) (RB.zero, evalIntPolyAtReal (96, pQ5f, u)))) unitsQ5f

      (* Over Q(sqrt(5)) at (8, [false, false]) -> degree 2 over K, degree 4 over Q *)
      val r5_8 = Bnr.init (bnf5, modInt (k5, 8, [false, false]), true)
      val stark5_8 = Bnr.stark 96 (r5_8, NONE)
      val units5_8 = Bnr.starkUnit 96 (r5_8, NONE)
      val _ = Expect.eq Int.toString ("stark-Qsqrt5-8f-len", 1, fn () => List.length stark5_8)
      val pStark5_8 = List.hd stark5_8
      val _ = Expect.eq Int.toString ("stark-Qsqrt5-8f-absDeg", 4, fn () => IntPoly.degree pStark5_8)
      (* Verify defining polynomial generates a relative abelian extension of conductor (8, [false, false]) *)
      val pStark5_8_rel = Vector.map (fn c =>
        Nf.algToBasis (k5, ratPoly [R.fromIntInf c])) (IntPoly.toCoeffs pStark5_8)
      val (_, facs5_8) = Nf.factorPoly (k5, pStark5_8_rel)
      val _ = Expect.that ("stark-Qsqrt5-8f-factors-over-K", not (List.null facs5_8))
      val relFac5_8 = #1 (List.hd facs5_8)
      val _ = verifyClassFieldPolys ("stark-Qsqrt5-8f-rel", bnf5, r5_8, NONE, [relFac5_8])

      (* Verify starkUnit returns positive algebraic units whose minimal poly has lead=1 and const=+-1 *)
      val _ = Expect.eq Int.toString ("starkUnit-Qsqrt5-8f-len", 2, fn () => List.length units5_8)
      val _ = List.app (fn u =>
        let
          val minP = Lattice.algDep 96 {degree = 8, bitDrop = SOME 16} (CB.fromRealBall u)
          val dMin = IntPoly.degree minP
          val ld = IntPoly.lead minP
          val c0 = IntPoly.coeff (minP, 0)
          val res = evalIntPolyAtReal (96, minP, u)
        in
          Expect.that ("starkUnit-pos", RB.isPositive u);
          Expect.that ("starkUnit-deg-pos", dMin >= 1 andalso dMin <= 8);
          Expect.eq IntInf.toString ("starkUnit-monic", z 1, fn () => ld);
          Expect.that ("starkUnit-const-unit", c0 = z 1 orelse c0 = z ~1);
          Expect.that ("starkUnit-vanishes", rbClose (96, 40) (RB.zero, res))
        end) units5_8
    in
      ()
    end

  (* ---- 4. Grunwald-Wang ---- *)
  fun testGrunwaldWang () =
    let
      val bnfQ = Bnf.certify (Bnf.init {poly = intPoly [0, 1], prec = 128, tech = NONE})
      val kQ = Bnf.nf bnfQ
      val prQ2 = List.hd (Ideal.primeDec (kQ, z 2, NONE))
      val prQ3 = List.hd (Ideal.primeDec (kQ, z 3, NONE))
      val prQ5 = List.hd (Ideal.primeDec (kQ, z 5, NONE))

      fun checkLocalDegree (label : string, rExt : Rnf.t, pr : Nf.prime_ideal, reqDeg : int) : unit =
        let
          val dec = Rnf.idealPrimeDec (rExt, pr)
          val ok = List.all (fn (_, e, f) => (e * f) mod reqDeg = 0) dec
        in
          Expect.that (label ^ "-local-deg-" ^ IntInf.toString (#p pr), ok)
        end

      (* 4A. Wang's degree-8 special case: (Q, [(2, 8)], 8) *)
      val gwWang = Bnr.grunwaldWang {baseNf = kQ, localExps = [(prQ2, 8)], degree = 8}
      val _ = Expect.eq Int.toString ("gw-wang-deg", 8, fn () => PolyCtx.degree gwWang)
      val _ = Expect.that ("gw-wang-abelian", Rnf.isAbelian (kQ, gwWang))
      val rWang = Rnf.init (kQ, gwWang)
      val _ = checkLocalDegree ("gw-wang", rWang, prQ2, 8)

      (* 4B. Mixed prime-power degrees over Q: [(3, 2), (5, 3)], degree 6 *)
      val gwQ6 = Bnr.grunwaldWang {baseNf = kQ, localExps = [(prQ3, 2), (prQ5, 3)], degree = 6}
      val _ = Expect.eq Int.toString ("gw-Q6-deg", 6, fn () => PolyCtx.degree gwQ6)
      val _ = Expect.that ("gw-Q6-abelian", Rnf.isAbelian (kQ, gwQ6))
      val rQ6 = Rnf.init (kQ, gwQ6)
      val _ = checkLocalDegree ("gw-Q6", rQ6, prQ3, 2)
      val _ = checkLocalDegree ("gw-Q6", rQ6, prQ5, 3)

      (* 4C. Over real quadratic Q(sqrt(5)): local degree 2 at inert 2 and split 11 *)
      val bnf5 = Bnf.certify (Bnf.init {poly = intPoly [~1, ~1, 1], prec = 128, tech = NONE})
      val k5 = Bnf.nf bnf5
      val pr5_2 = List.hd (Ideal.primeDec (k5, z 2, NONE))
      val pr5_11 = List.hd (Ideal.primeDec (k5, z 11, NONE))
      val gwK5 = Bnr.grunwaldWang {baseNf = k5, localExps = [(pr5_2, 2), (pr5_11, 2)], degree = 2}
      val _ = Expect.eq Int.toString ("gw-Qsqrt5-deg", 2, fn () => PolyCtx.degree gwK5)
      val _ = Expect.that ("gw-Qsqrt5-abelian", Rnf.isAbelian (k5, gwK5))
      val rK5 = Rnf.init (k5, gwK5)
      val _ = checkLocalDegree ("gw-Qsqrt5", rK5, pr5_2, 2)
      val _ = checkLocalDegree ("gw-Qsqrt5", rK5, pr5_11, 2)
    in
      ()
    end

  (* ---- 5. Domain and boundary error tests ---- *)
  fun testErrors () =
    let
      val bnfQ = Bnf.certify (Bnf.init {poly = intPoly [0, 1], prec = 128, tech = NONE})
      val kQ = Bnf.nf bnfQ
      val bnf5m = Bnf.certify (Bnf.init {poly = intPoly [5, 0, 1], prec = 128, tech = NONE})
      val k5m = Bnf.nf bnf5m
      val rQ5t = Bnr.init (bnfQ, modInt (kQ, 5, [true]), true)
      val r5m_3 = Bnr.init (bnf5m, modInt (k5m, 3, []), true)

      val badSubgRank : AbelianGroup.subgroup = {
        index = SOME (z 1),
        hnfRows = Vector.fromList [zVec [1, 0], zVec [0, 1]]
      }
      val badSubgRagged : AbelianGroup.subgroup = {
        index = SOME (z 1),
        hnfRows = Vector.fromList [zVec [1, 2]]
      }
      val badChar : Bnr.ray_char = zList [0, 0]
      val fracIdl = Ideal.inv (kQ, idealInt (kQ, 2))
      val badConj5m =
        case List.find (fn a => a <> RatPoly.x) (Nf.galoisConj k5m) of
          SOME a => a
        | NONE => Expect.fail "missing automorphism"
      val pr5m_3a = Ideal.fromPrime (k5m, List.hd (Ideal.primeDec (k5m, z 3, NONE)))
      val r5m_p3 = Bnr.init (bnf5m, (pr5m_3a, boolVec []), false)
      val prQ2 = List.hd (Ideal.primeDec (kQ, z 2, NONE))
    in
      expectMathError ("err-init-zero-ideal", MathError.Domain,
        fn () => Bnr.init (bnfQ, modInt (kQ, 0, [false]), false));
      expectMathError ("err-init-frac-ideal", MathError.Domain,
        fn () => Bnr.init (bnfQ, (fracIdl, boolVec [false]), false));
      expectMathError ("err-init-bad-arch-len", MathError.DimensionMismatch,
        fn () => Bnr.init (bnfQ, modInt (kQ, 5, [false, false]), false));
      expectMathError ("err-init-wrong-field-ideal", MathError.DimensionMismatch,
        fn () => Bnr.init (bnfQ, (idealInt (k5m, 3), boolVec [false]), false));

      expectMathError ("err-isPrincipal-zero", MathError.Domain,
        fn () => Bnr.isPrincipal (rQ5t, idealInt (kQ, 0)));
      expectMathError ("err-isPrincipal-not-coprime", MathError.Domain,
        fn () => Bnr.isPrincipal (rQ5t, idealInt (kQ, 10)));

      expectMathError ("err-classNo-bad-sub", MathError.DimensionMismatch,
        fn () => Bnr.classNo (bnfQ, modInt (kQ, 5, [true]), SOME badSubgRank));
      expectMathError ("err-conductor-bad-sub", MathError.DimensionMismatch,
        fn () => Bnr.conductor (rQ5t, SOME badSubgRank));
      expectMathError ("err-conductor-ragged-sub", MathError.DimensionMismatch,
        fn () => Bnr.conductor (rQ5t, SOME badSubgRagged));
      expectMathError ("err-isConductor-bad-sub", MathError.DimensionMismatch,
        fn () => Bnr.isConductor (rQ5t, SOME badSubgRank));
      expectMathError ("err-disc-bad-sub", MathError.DimensionMismatch,
        fn () => Bnr.disc (rQ5t, SOME badSubgRank));
      expectMathError ("err-charList-bad-sub", MathError.DimensionMismatch,
        fn () => Bnr.charList (rQ5t, badSubgRank, NONE));
      expectMathError ("err-isGalois-bad-sub", MathError.DimensionMismatch,
        fn () => Bnr.isGalois (rQ5t, badSubgRank));
      expectMathError ("err-classField-bad-sub", MathError.DimensionMismatch,
        fn () => Bnr.classField (rQ5t, SOME badSubgRank));

      expectMathError ("err-conductorOfChar-dim", MathError.DimensionMismatch,
        fn () => Bnr.conductorOfChar (rQ5t, badChar));
      expectMathError ("err-rootNumber-dim", MathError.DimensionMismatch,
        fn () => Bnr.rootNumber 64 (rQ5t, badChar));

      expectMathError ("err-galoisMatrix-noninv", MathError.Domain,
        fn () => Bnr.galoisMatrix (r5m_p3, badConj5m));
      expectMathError ("err-map-field-mismatch", MathError.Domain,
        fn () => Bnr.map (rQ5t, r5m_3));
      expectMathError ("err-map-nondividing", MathError.Domain,
        fn () => Bnr.map (Bnr.init (bnfQ, modInt (kQ, 5, [false]), false), rQ5t));
      expectMathError ("err-compositum-field-mismatch", MathError.Domain,
        fn () => Bnr.compositum (rQ5t, {index = SOME (z 4), hnfRows = Vector.fromList [zVec [4]]},
          r5m_3, {index = SOME (z 4), hnfRows = Vector.fromList [zVec [2, 0], zVec [0, 2]]}));

      expectMathError ("err-discList-neg-bound", MathError.Domain,
        fn () => Bnr.discList (bnfQ, ~1, NONE));
      expectMathError ("err-discList-bad-arch", MathError.DimensionMismatch,
        fn () => Bnr.discList (bnfQ, 5, SOME (boolVec [false, false])));

      expectMathError ("err-l1-bad-prec", MathError.Precision,
        fn () => Bnr.l1 0 (rQ5t, NONE));
      expectMathError ("err-rootNumber-bad-prec", MathError.Precision,
        fn () => Bnr.rootNumber 0 (rQ5t, zList [1]));
      expectMathError ("err-stark-bad-prec", MathError.Precision,
        fn () => Bnr.stark 0 (rQ5t, NONE));
      expectMathError ("err-starkUnit-bad-prec", MathError.Precision,
        fn () => Bnr.starkUnit 0 (rQ5t, NONE));
      expectMathError ("err-stark-complex-base", MathError.Domain,
        fn () => Bnr.stark 64 (r5m_3, NONE));
      expectMathError ("err-starkUnit-ramified-inf", MathError.Domain,
        fn () => Bnr.starkUnit 64 (rQ5t, NONE));

      expectAnyMathError ("err-gw-bad-deg", [MathError.Domain],
        fn () => Bnr.grunwaldWang {baseNf = kQ, localExps = [], degree = 0});
      expectAnyMathError ("err-gw-nondiv-local", [MathError.Domain],
        fn () => Bnr.grunwaldWang {baseNf = kQ, localExps = [(prQ2, 3)], degree = 4})
    end

  (* ---- 6. Audit regression tests (Gauss sum, subgroup normalization, CFT sync, GW) ---- *)
  fun testAuditRegressions () =
    let
      val bnf5m = Bnf.certify (Bnf.init {poly = intPoly [5, 0, 1], prec = 128, tech = NONE})
      val k5m = Bnf.nf bnf5m
      val bnfQ = Bnf.certify (Bnf.init {poly = intPoly [0, 1], prec = 128, tech = NONE})
      val kQ = Bnf.nf bnfQ

      (* 6A. rootNumber on Q(sqrt(-5)) mod non-principal prime pr7 (Gauss sum aInB fix) *)
      val pr7 = List.hd (Ideal.primeDec (k5m, z 7, NONE))
      val r5m_pr7 = Bnr.init (bnf5m, (Ideal.fromPrime (k5m, pr7), boolVec []), true)
      val _ = Expect.eq intListStr ("audit-Q-5-pr7-cyc", zList [6],
        fn () => AbelianGroup.invariants (Bnr.group r5m_pr7))
      val w7 = Bnr.rootNumber 96 (r5m_pr7, zList [1])
      val w7Bar = Bnr.rootNumber 96 (r5m_pr7, zList [5])
      val expRe7 = rbFromDec (96, "0.06333278610434467656")
      val expImAbs7 = rbFromDec (96, "0.99799246400173850503")
      val _ = Expect.that ("audit-rootNumber-pr7-unit", RB.containsInt (CB.abs 96 w7, z 1))
      val _ = Expect.that ("audit-rootNumber-pr7-conj", cbClose (96, 48) (CB.conj w7, w7Bar))
      val _ = Expect.that ("audit-rootNumber-pr7-re", rbClose (96, 48) (expRe7, CB.re w7))
      val _ = Expect.that ("audit-rootNumber-pr7-im", rbClose (96, 48) (expImAbs7, RB.abs (CB.im w7)))

      (* 6B. Non-HNF / unreduced subgroup normalization in classNo, conductor, disc *)
      val mod5m_3 = modInt (k5m, 3, [])
      val r5m_3 = Bnr.init (bnf5m, mod5m_3, true)
      val unredSub : AbelianGroup.subgroup = {
        index = SOME (z 999),
        hnfRows = Vector.fromList [zVec [1, 1], zVec [3, 1]]
      }
      val normSub : AbelianGroup.subgroup = {
        index = SOME (z 2),
        hnfRows = Vector.fromList [zVec [1, 1], zVec [0, 2]]
      }
      val _ = Expect.eq IntInf.toString ("audit-unred-classNo", z 2,
        fn () => Bnr.classNo (bnf5m, mod5m_3, SOME unredSub))
      val condUnred = Bnr.conductor (r5m_3, SOME unredSub)
      val condNorm = Bnr.conductor (r5m_3, SOME normSub)
      val _ = expectModulus ("audit-unred-conductor-mod", k5m, condNorm, condUnred)
      val _ = Expect.that ("audit-unred-isConductor-match",
        Bnr.isConductor (r5m_3, SOME unredSub) = Bnr.isConductor (r5m_3, SOME normSub))
      val _ = Expect.eq IntInf.toString ("audit-unred-disc", #absDisc (Bnr.disc (r5m_3, SOME normSub)),
        fn () => #absDisc (Bnr.disc (r5m_3, SOME unredSub)))

      (* 6C. Non-cyclic C2 x C2 classField <-> Rnf.normGroup exact subgroup match *)
      val subs5m_2 = AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} (Bnr.group r5m_3)
      val _ = List.app (fn sub =>
        let
          val cfs = Bnr.classField (r5m_3, SOME sub)
          val _ = Expect.eq Int.toString ("audit-cf-C2xC2-len", 1, fn () => List.length cfs)
          val ng = Rnf.normGroup (bnf5m, mod5m_3, List.hd cfs)
        in
          Expect.that ("audit-cf-C2xC2-normGroup-matches-sub",
            #index ng = #index sub andalso #hnfRows ng = #hnfRows sub)
        end) subs5m_2

      (* 6D. Grunwald-Wang with two split primes above 2 over Q(sqrt(17)) *)
      val bnf17 = Bnf.certify (Bnf.init {poly = intPoly [~4, ~1, 1], prec = 128, tech = NONE})
      val k17 = Bnf.nf bnf17
      val prs17_2 = Ideal.primeDec (k17, z 2, NONE)
      val _ = Expect.eq Int.toString ("audit-Q17-two-primes-above-2", 2, fn () => List.length prs17_2)
      val p17a = List.nth (prs17_2, 0)
      val p17b = List.nth (prs17_2, 1)
      val gw17 = Bnr.grunwaldWang {baseNf = k17, localExps = [(p17a, 2), (p17b, 2)], degree = 2}
      val rGw17 = Rnf.init (k17, gw17)
      val _ = Expect.eq Int.toString ("audit-gw-Q17-deg", 2, fn () => PolyCtx.degree gw17)
      val _ = Expect.that ("audit-gw-Q17-abelian", Rnf.isAbelian (k17, gw17))
      val _ = Expect.that ("audit-gw-Q17-local-p17a",
        List.all (fn (_, e, f) => (e * f) mod 2 = 0) (Rnf.idealPrimeDec (rGw17, p17a)))
      val _ = Expect.that ("audit-gw-Q17-local-p17b",
        List.all (fn (_, e, f) => (e * f) mod 2 = 0) (Rnf.idealPrimeDec (rGw17, p17b)))

      (* 6E. Hardened validation errors *)
      val wholeSub5m : AbelianGroup.subgroup = {
        index = SOME (z 1),
        hnfRows = Vector.fromList [zVec [1, 0], zVec [0, 1]]
      }
      val _ = expectMathError ("audit-err-galoisMatrix-not-auto", MathError.Domain,
        fn () => Bnr.galoisMatrix (r5m_3, ratPolyInt [1, 2]))
      val _ = expectMathError ("audit-err-charList-zero-val", MathError.Domain,
        fn () => Bnr.charList (r5m_3, wholeSub5m, SOME [(Nf.zero k5m, R.zero)]))
      val _ = expectMathError ("audit-err-isPrincipal-wrong-field", MathError.DimensionMismatch,
        fn () => Bnr.isPrincipal (r5m_3, idealInt (kQ, 7)))
    in
      ()
    end

  val tests =
    Test.describe "math/nf/bnr_cft"
      [Test.it "ray-groups-conductors-discriminants" testRayGroupsConductorsDiscs,
       Test.it "galois-action-map-compositum" testGaloisMapCompositum,
       Test.it "class-fields-l1-root-stark" testClassFieldL1RootStark,
       Test.it "grunwald-wang" testGrunwaldWang,
       Test.it "errors-and-boundaries" testErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure BnrCftTestMain =
  Main (struct val name = "math/nf/bnr_cft" val tests = BnrCftTest.tests end)
val () = BnrCftTestMain.main ()
