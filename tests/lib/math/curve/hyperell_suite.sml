(* libraries: test/unit rational random math/algebra math/nt math/poly math/padic math/linalg math/realinf math/nf math/curve *)
(* M25 black-box acceptance tests for lib/math/curve Part 3: Hyperell & Genus-2 Curves. *)

structure HyperellSuiteTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure FF = FiniteField

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun ratVec (xs : R.t list) : R.t vector = Vector.fromList xs

  fun ratPolyVec (xs : int list) : R.t vector =
    PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.fromList (List.map R.fromInt xs))

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun intPolyInf (cs : IntInf.int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList cs)

  fun curveQ (ps : int list, qs : int list) : R.t Hyperell.curve =
    {p = ratPolyVec ps, q = ratPolyVec qs}

  fun curveQRats (ps : R.t list, qs : R.t list) : R.t Hyperell.curve =
    {p = PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.fromList ps),
     q = PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.fromList qs)}

  fun curveC (ps : int list, qs : int list) : CB.t Hyperell.curve =
    {p = Vector.fromList (List.map CB.fromInt ps),
     q = Vector.fromList (List.map CB.fromInt qs)}

  val ratCtx : R.t RingCtx.field_ctx = RingCtx.ratFieldCtx

  fun ratPolyEq (a : R.t vector, b : R.t vector) : bool =
    RatPoly.fromCoeffs a = RatPoly.fromCoeffs b

  fun curveEqQ (c1 : R.t Hyperell.curve, c2 : R.t Hyperell.curve) : bool =
    ratPolyEq (#p c1, #p c2) andalso ratPolyEq (#q c1, #q c2)

  fun ptEqQ (p1 : R.t Hyperell.point, p2 : R.t Hyperell.point) : bool =
    case (p1, p2) of
      (Hyperell.InfPlus, Hyperell.InfPlus) => true
    | (Hyperell.InfMinus, Hyperell.InfMinus) => true
    | (Hyperell.Affine (x1, y1), Hyperell.Affine (x2, y2)) => x1 = x2 andalso y1 = y2
    | _ => false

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

  fun isIntegralPolyRat (v : R.t vector) : bool =
    Vector.foldl (fn (c, ok) => ok andalso R.den c = z 1) true v

  fun isIntegralCurveRat (c : R.t Hyperell.curve) : bool =
    isIntegralPolyRat (#p c) andalso isIntegralPolyRat (#q c)

  fun isPIntegralCurveRat (c : R.t Hyperell.curve, p : IntInf.int) : bool =
    let
      fun okVec v = Vector.foldl (fn (x, acc) =>
        acc andalso IntInf.rem (R.den x, p) <> z 0) true v
    in
      okVec (#p c) andalso okVec (#q c)
    end

  fun valRat (r : R.t, p : IntInf.int) : int option =
    if R.isZero r then NONE
    else
      let
        val vn = case MathBits.valuation (R.num r, p) of SOME (v, _) => v | NONE => 0
        val vd = case MathBits.valuation (R.den r, p) of SOME (v, _) => v | NONE => 0
      in
        SOME (vn - vd)
      end

  fun igusaEquiv (a : Hyperell.igusa_invs, b : Hyperell.igusa_invs) : bool =
    if R.isZero (#j10 a) orelse R.isZero (#j10 b) then false
    else
      let
        fun p5 x = R.pow (x, 5)
      in
        R.* (p5 (#j2 b), #j10 a) = R.* (p5 (#j2 a), #j10 b) andalso
        R.* (p5 (#j4 b), R.pow (#j10 a, 2)) = R.* (p5 (#j4 a), R.pow (#j10 b, 2)) andalso
        R.* (p5 (#j6 b), R.pow (#j10 a, 3)) = R.* (p5 (#j6 a), R.pow (#j10 b, 3)) andalso
        R.* (p5 (#j8 b), R.pow (#j10 a, 4)) = R.* (p5 (#j8 a), R.pow (#j10 b, 4))
      end

  fun maxCoeffAbs (c : R.t Hyperell.curve) : R.t =
    let
      fun maxV v = Vector.foldl (fn (x, acc) =>
        let val ax = R.abs x in if R.> (ax, acc) then ax else acc end) R.zero v
      val mp = maxV (#p c)
      val mq = maxV (#q c)
    in
      if R.> (mp, mq) then mp else mq
    end

  fun sortRats (xs : R.t list) : R.t list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if R.<= (x, y) then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun padicCenterLift (pf : Padic.field, x : Padic.t, modP : IntInf.int) : IntInf.int =
    let
      val r = Padic.lift (pf, x)
      val {g, u, ...} = FactorInt.gcdExt (IntInf.rem (R.den r, modP), modP)
      val _ = if g <> z 1 then raise Fail "non-invertible denominator in p-adic lift" else ()
      val invD = IntInf.rem (u, modP)
      val m0 = IntInf.rem (IntInf.* (R.num r, invD), modP)
      val m = if IntInf.< (m0, z 0) then IntInf.+ (m0, modP) else m0
      val half = IntInf.quot (modP, z 2)
    in
      if IntInf.> (m, half) then IntInf.- (m, modP) else m
    end

  fun padicMatCharPoly (p : IntInf.int, workPrec : int, liftExp : int, mat : Padic.t vector vector) : IntPoly.t =
    let
      val pf = Padic.makeField p
      val n = Vector.length mat
      fun matMul (a : Padic.t vector vector, b : Padic.t vector vector) : Padic.t vector vector =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            let
              fun go (k, acc) =
                if k >= n then acc
                else go (k + 1, Padic.add (pf, acc,
                  Padic.mul (pf, Vector.sub (Vector.sub (a, i), k),
                    Vector.sub (Vector.sub (b, k), j))))
            in
              go (0, Padic.zero (pf, workPrec))
            end))
      fun matTrace (a : Padic.t vector vector) : Padic.t =
        let
          fun go (i, acc) =
            if i >= n then acc
            else go (i + 1, Padic.add (pf, acc, Vector.sub (Vector.sub (a, i), i)))
        in
          go (0, Padic.zero (pf, workPrec))
        end
      val cArr = Array.array (n + 1, Padic.zero (pf, workPrec))
      val () = Array.update (cArr, n, Padic.fromInt (pf, z 1, workPrec))
      val idMat = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          if i = j then Padic.fromInt (pf, z 1, workPrec) else Padic.zero (pf, workPrec)))
      fun step (k : int, mMat : Padic.t vector vector) =
        if k > n then ()
        else
          let
            val prod = if k = 1 then mat else matMul (mat, mMat)
            val tr = matTrace prod
            val ck = Padic.neg (pf, Padic.divF (pf, tr, Padic.fromInt (pf, z k, workPrec)))
            val () = Array.update (cArr, n - k, ck)
            val mNext = Vector.tabulate (n, fn i =>
              Vector.tabulate (n, fn j =>
                Padic.add (pf, Vector.sub (Vector.sub (prod, i), j),
                  Padic.mul (pf, ck, Vector.sub (Vector.sub (idMat, i), j)))))
          in
            step (k + 1, mNext)
          end
      val () = step (1, idMat)
      val modP = IntInf.pow (p, liftExp)
    in
      IntPoly.fromCoeffs (Vector.tabulate (n + 1, fn i =>
        padicCenterLift (pf, Array.sub (cArr, i), modP)))
    end

  fun naiveXHeight (pt : R.t Hyperell.point) : IntInf.int =
    case pt of
      Hyperell.InfPlus => z 0
    | Hyperell.InfMinus => z 0
    | Hyperell.Affine (x, _) =>
        let
          val ax = IntInf.abs (R.num x)
          val dx = IntInf.abs (R.den x)
        in
          if IntInf.>= (ax, dx) then ax else dx
        end

  (* ---- Test 1: Models, genus, invariants, transformations ---- *)
  fun testModelsInvariantsTransforms () =
    let
      (* Canonical test curves *)
      val cOdd = curveQ ([1, 1, 0, 0, 0, 1], [])                  (* y^2 = x^5 + x + 1 *)
      val cEven = curveQ ([1, 0, 0, 0, 0, 0, 1], [])              (* y^2 = x^6 + 1 *)
      val cNonZ1 = curveQ ([0, 1, 0, 0, 0, 1], [1, 1, 0, 1])      (* y^2 + (x^3+x+1)y = x^5+x *)
      val cNonZ2 = curveQ ([1, 1, 0, 0, 1, 0, 1], [1, 1, 0, 1])   (* y^2 + (x^3+x+1)y = x^6+x^4+x+1 *)
      val cG1 = curveQ ([0, ~1, 0, 1], [])                        (* y^2 = x^3 - x *)
      val cG3 = curveQ ([1, 1, 0, 0, 0, 0, 0, 1], [])             (* y^2 = x^7 + x + 1 *)
      val cG2FromQ = curveQ ([1, 1], [1, 0, 0, 1])                (* y^2 + (x^3+1)y = x+1 -> deg Q=3 => g=2 *)
      val cTwoLead = curveQ ([1, 1, 0, 0, 0, 0, 2], [])           (* y^2 = 2x^6 + x + 1 -> nonsquare lead at inf *)
      val cG0 = curveQ ([1, 0, 1], [])                            (* y^2 = x^2 + 1 -> g=0 *)
      val cSing = curveQ ([0, 0, ~6, 11, ~6, 1], [])              (* y^2 = x^2(x-1)(x-2)(x-3) *)
      val cOddZeros = curveQ ([0, ~1, 0, 0, 0, 1], [])          (* y^2 = x^5 - x *)

      (* Discriminants checked against PARI/GP *)
      val () = (
        Expect.eq Int.toString ("genus odd g=2", 2, fn () => Hyperell.genus cOdd);
        Expect.eq Int.toString ("genus even g=2", 2, fn () => Hyperell.genus cEven);
        Expect.eq Int.toString ("genus nonzero Q g=2", 2, fn () => Hyperell.genus cNonZ1);
        Expect.eq Int.toString ("genus g=2 from deg Q=3", 2, fn () => Hyperell.genus cG2FromQ);
        Expect.eq Int.toString ("genus g=1", 1, fn () => Hyperell.genus cG1);
        Expect.eq Int.toString ("genus g=3", 3, fn () => Hyperell.genus cG3);
        Expect.eq Int.toString ("genus g=0", 0, fn () => Hyperell.genus cG0);

        Expect.eq R.toString ("discQ x^5+x+1", R.fromIntInf (z 865536),
          fn () => Hyperell.discQ cOdd);
        Expect.eq R.toString ("discQ x^6+1", R.fromIntInf (z ~11943936),
          fn () => Hyperell.discQ cEven);
        Expect.eq R.toString ("discQ [x^5+x, x^3+x+1]", R.fromIntInf (z 249535),
          fn () => Hyperell.discQ cNonZ1);
        Expect.eq R.toString ("discQ [x^6+x^4+x+1, x^3+x+1]", R.fromIntInf (z ~166157515),
          fn () => Hyperell.discQ cNonZ2);
        Expect.eq R.toString ("discQ singular = 0", R.zero,
          fn () => Hyperell.discQ cSing)
      )

      (* isOnCurveCtx over Q and F_5 *)
      val ff5 = FF.init (z 5, 1)
      val ff5Ctx = FF.fieldCtx ff5
      val cNonZ1F5 : FF.elt Hyperell.curve = {
        p = Vector.fromList [FF.zero ff5, FF.one ff5, FF.zero ff5, FF.zero ff5, FF.zero ff5, FF.one ff5],
        q = Vector.fromList [FF.one ff5, FF.one ff5, FF.zero ff5, FF.one ff5]
      }
      val () = (
        Expect.that ("isOnCurve odd InfPlus", Hyperell.isOnCurveCtx ratCtx (cOdd, Hyperell.InfPlus));
        Expect.that ("isOnCurve odd InfMinus false",
          not (Hyperell.isOnCurveCtx ratCtx (cOdd, Hyperell.InfMinus)));
        Expect.that ("isOnCurve even InfPlus", Hyperell.isOnCurveCtx ratCtx (cEven, Hyperell.InfPlus));
        Expect.that ("isOnCurve even InfMinus", Hyperell.isOnCurveCtx ratCtx (cEven, Hyperell.InfMinus));
        Expect.that ("isOnCurve 2x^6+x+1 InfPlus false",
          not (Hyperell.isOnCurveCtx ratCtx (cTwoLead, Hyperell.InfPlus)));
        Expect.that ("isOnCurve 2x^6+x+1 InfMinus false",
          not (Hyperell.isOnCurveCtx ratCtx (cTwoLead, Hyperell.InfMinus)));
        Expect.that ("isOnCurve nonzeroQ InfMinus",
          Hyperell.isOnCurveCtx ratCtx (cNonZ1, Hyperell.InfMinus));
        Expect.that ("isOnCurve (0, 1) on x^5+x+1",
          Hyperell.isOnCurveCtx ratCtx (cOdd, Hyperell.Affine (R.zero, R.one)));
        Expect.that ("isOnCurve (0, 2) off x^5+x+1",
          not (Hyperell.isOnCurveCtx ratCtx (cOdd, Hyperell.Affine (R.zero, R.fromInt 2))));
        Expect.that ("isOnCurve (0, ~1) on [x^5+x, x^3+x+1]",
          Hyperell.isOnCurveCtx ratCtx (cNonZ1, Hyperell.Affine (R.zero, R.fromInt ~1)));
        (* Over F_5: x=1 -> Q(1)=3, P(1)=2 => y^2 + 3y = 2 => y=4: 16+12=28=3 != 2; y=1: 1+3=4;
           test x=0: y^2 + y = 0 => y = 0, 4 in F_5 *)
        Expect.that ("isOnCurve F_5 (0, 0)",
          Hyperell.isOnCurveCtx ff5Ctx (cNonZ1F5, Hyperell.Affine (FF.zero ff5, FF.zero ff5)));
        Expect.that ("isOnCurve F_5 (0, 4)",
          Hyperell.isOnCurveCtx ff5Ctx (cNonZ1F5, Hyperell.Affine (FF.zero ff5, FF.ofInt (ff5, z 4))));
        Expect.that ("isOnCurve F_5 (0, 2) false",
          not (Hyperell.isOnCurveCtx ff5Ctx (cNonZ1F5, Hyperell.Affine (FF.zero ff5, FF.ofInt (ff5, z 2)))))
      )

      (* ordinateQ: 0, 1, 2 rational roots, nonzero Q, and non-integer rational x *)
      val cOrdRat = curveQRats ([q (1, 16), R.zero, R.zero, R.zero, R.zero, R.one], [])
      (* At x = 1/2: 1/32 + 1/16 = 3/32 no; let's use y^2 = x^5 + x^2 - 1/32 at x = 1/2 => 1/32+1/4-1/32 = 1/4 => y = +/- 1/2 *)
      val cOrdHalf = curveQRats ([q (~1, 32), R.zero, R.one, R.zero, R.zero, R.one], [])
      val _ = cOrdRat
      val () = (
        Expect.eq Int.toString ("ordinateQ x^5+x+1 at x=0 count", 2,
          fn () => List.length (Hyperell.ordinateQ (cOdd, R.zero)));
        Expect.that ("ordinateQ x^5+x+1 at x=0 values",
          sortRats (Hyperell.ordinateQ (cOdd, R.zero)) = [R.fromInt ~1, R.one]);
        Expect.eq Int.toString ("ordinateQ x^5-x at x=0 single root", 1,
          fn () => List.length (Hyperell.ordinateQ (cOddZeros, R.zero)));
        Expect.that ("ordinateQ x^5-x at x=0 value",
          Hyperell.ordinateQ (cOddZeros, R.zero) = [R.zero]);
        Expect.that ("ordinateQ x^5+x+1 at x=~1 empty",
          Hyperell.ordinateQ (cOdd, R.fromInt ~1) = []);
        Expect.that ("ordinateQ nonzeroQ at x=0",
          sortRats (Hyperell.ordinateQ (cNonZ1, R.zero)) = [R.fromInt ~1, R.zero]);
        Expect.that ("ordinateQ rational x=1/2",
          sortRats (Hyperell.ordinateQ (cOrdHalf, q (1, 2))) = [q (~1, 2), q (1, 2)]);
        (* Double root in nonzero Q: y^2 + 2y = x^5 - 1 at x=0 => (y+1)^2 = 0 => y = -1 *)
        Expect.that ("ordinateQ double root nonzeroQ",
          Hyperell.ordinateQ (curveQ ([~1, 0, 0, 0, 0, 1], [2]), R.zero) = [R.fromInt ~1])
      )

      (* Coordinate changes: curve, point, inverse, compose *)
      val ch1 : R.t Hyperell.change = {
        m00 = R.fromInt 2, m01 = R.one,
        m10 = R.one, m11 = R.fromInt 3,
        e = q (3, 2),
        h = ratPolyVec [1, ~2, 0, 1]
      }
      val ch2 : R.t Hyperell.change = {
        m00 = R.one, m01 = q (~1, 3),
        m10 = R.fromInt 2, m11 = R.fromInt 5,
        e = R.fromInt ~2,
        h = ratPolyVec [2, 1, ~1, 0]
      }
      val ch1Inv = Hyperell.changeInvertCtx ratCtx ch1
      val ch12 = Hyperell.changeComposeCtx ratCtx (ch1, ch2)
      val c1 = Hyperell.changeCurveCtx ratCtx (cNonZ1, ch1)
      val c1Back = Hyperell.changeCurveCtx ratCtx (c1, ch1Inv)
      val c12Seq = Hyperell.changeCurveCtx ratCtx (c1, ch2)
      val c12Comp = Hyperell.changeCurveCtx ratCtx (cNonZ1, ch12)
      val pt0 = Hyperell.Affine (R.zero, R.fromInt ~1)
      val pt1 = Hyperell.changePointCtx ratCtx (pt0, ch1)
      val pt1Back = Hyperell.changePointInvCtx ratCtx (pt1, ch1)
      val ptPole = Hyperell.Affine (R.fromInt ~3, R.zero) (* m10*x + m11 = 0 for ch1? check on curve *)
      val _ = ptPole
      val () = (
        Expect.that ("changeCurve + changeInvert round-trip", curveEqQ (c1Back, cNonZ1));
        Expect.that ("changeCompose matches sequential changeCurve", curveEqQ (c12Seq, c12Comp));
        Expect.that ("changePoint lands on transformed curve",
          Hyperell.isOnCurveCtx ratCtx (c1, pt1));
        Expect.that ("changePointInv round-trip", ptEqQ (pt1Back, pt0));
        Expect.that ("changePoint preserves InfPlus on transformed curve",
          Hyperell.isOnCurveCtx ratCtx (c1, Hyperell.changePointCtx ratCtx (Hyperell.InfPlus, ch1)));
        Expect.that ("changePointInv maps InfPlus back",
          Hyperell.isOnCurveCtx ratCtx (cNonZ1,
            Hyperell.changePointInvCtx ratCtx (Hyperell.changePointCtx ratCtx (Hyperell.InfPlus, ch1), ch1)));
        (* Regression: x -> 1/x maps InfPlus on odd-degree x^5+x+1 to finite (0,0) on x^6+x^5+x, and back *)
        let
          val chRecip : R.t Hyperell.change = {
            m00 = R.zero, m01 = R.one,
            m10 = R.one, m11 = R.zero,
            e = R.one, h = ratPolyVec []
          }
          val cRecip = Hyperell.changeCurveCtx ratCtx (cOdd, chRecip)
          val pFin = Hyperell.changePointCtx ratCtx (Hyperell.InfPlus, chRecip)
          val pBack = Hyperell.changePointInvCtx ratCtx (pFin, chRecip)
        in
          Expect.that ("changePoint x->1/x InfPlus -> finite on cRecip",
            (case pFin of Hyperell.Affine (xv, _) => xv = R.zero | _ => false)
            andalso Hyperell.isOnCurveCtx ratCtx (cRecip, pFin));
          Expect.that ("changePointInv x->1/x finite -> InfPlus",
            ptEqQ (pBack, Hyperell.InfPlus))
        end
      )

      (* Igusa invariants: exact PARI/GP cross-checks + syzygy + projective invariance *)
      val igOdd = Hyperell.genus2Igusa cOdd
      val igEven = Hyperell.genus2Igusa cEven
      val igNZ1 = Hyperell.genus2Igusa cNonZ1
      val igNZ2 = Hyperell.genus2Igusa cNonZ2
      val igC1 = Hyperell.genus2Igusa c1
      fun checkIgusa (lbl : string, ig : Hyperell.igusa_invs, exp : IntInf.int list) =
        let
          val j2e = R.fromIntInf (List.nth (exp, 0))
          val j4e = R.fromIntInf (List.nth (exp, 1))
          val j6e = R.fromIntInf (List.nth (exp, 2))
          val j8e = R.fromIntInf (List.nth (exp, 3))
          val j10e = R.fromIntInf (List.nth (exp, 4))
        in
          Expect.eq R.toString (lbl ^ " J2", j2e, fn () => #j2 ig);
          Expect.eq R.toString (lbl ^ " J4", j4e, fn () => #j4 ig);
          Expect.eq R.toString (lbl ^ " J6", j6e, fn () => #j6 ig);
          Expect.eq R.toString (lbl ^ " J8", j8e, fn () => #j8 ig);
          Expect.eq R.toString (lbl ^ " J10", j10e, fn () => #j10 ig);
          Expect.eq R.toString (lbl ^ " 4*J8 = J2*J6 - J4^2",
            R.* (R.fromInt 4, #j8 ig),
            fn () => R.- (R.* (#j2 ig, #j6 ig), R.* (#j4 ig, #j4 ig)))
        end
      val () = (
        checkIgusa ("igusa x^5+x+1", igOdd, [z 80, z 480, z ~1280, z ~83200, z 865536]);
        checkIgusa ("igusa x^6+1", igEven, [z ~480, z 5280, z 20480, z ~9427200, z ~11943936]);
        checkIgusa ("igusa [x^5+x, x^3+x+1]", igNZ1, [z 89, z 667, z ~3691, z ~193347, z 249535]);
        checkIgusa ("igusa [x^6+x^4+x+1, x^3+x+1]", igNZ2, [z ~759, z 10154, z 81256, z ~41194255, z ~166157515]);
        Expect.that ("Igusa projective invariants preserved under changeCurveCtx",
          igusaEquiv (igNZ1, igC1))
      )

      (* Stoll-Cremona reduction (`red`) *)
      val chSl2 : R.t Hyperell.change = {
        m00 = R.fromInt 5, m01 = R.fromInt 3,
        m10 = R.fromInt 3, m11 = R.fromInt 2,
        e = R.one, h = ratPolyVec []
      }
      val cBigOdd = Hyperell.changeCurveCtx ratCtx (cOdd, chSl2)
      val (cRedOdd, chRedOdd) = Hyperell.red cBigOdd
      val (cRedNZ1, chRedNZ1) = Hyperell.red (Hyperell.changeCurveCtx ratCtx (cNonZ1, chSl2))
      val () = (
        Expect.that ("red odd ch maps cBigOdd -> cRedOdd",
          curveEqQ (Hyperell.changeCurveCtx ratCtx (cBigOdd, chRedOdd), cRedOdd));
        Expect.that ("red odd shrinks huge SL2(Z) coefficients",
          R.< (maxCoeffAbs cRedOdd, maxCoeffAbs cBigOdd));
        Expect.that ("red nonzeroQ ch maps cBig -> cRed",
          curveEqQ (Hyperell.changeCurveCtx ratCtx
            (Hyperell.changeCurveCtx ratCtx (cNonZ1, chSl2), chRedNZ1), cRedNZ1));
        Expect.that ("red nonzeroQ preserves Igusa invariants",
          igusaEquiv (igNZ1, Hyperell.genus2Igusa cRedNZ1))
      )

      (* Minimal model and minimal discriminant *)
      val chScale : R.t Hyperell.change = {
        m00 = R.fromInt 3, m01 = R.fromInt 2,
        m10 = R.one, m11 = R.one,
        e = q (1, 135), (* scales y by 1/135 => disc scales up by 135^20 *)
        h = ratPolyVec [5, ~7, 11, ~3]
      }
      val cScaledOdd = Hyperell.changeCurveCtx ratCtx (cOdd, chScale)
      val (cMinOdd, chMinOdd) = Hyperell.minimalModel cScaledOdd
      val dMinOdd = Hyperell.minimalDisc cScaledOdd
      val (cMinNZ1, chMinNZ1) = Hyperell.minimalModel (Hyperell.changeCurveCtx ratCtx (cNonZ1, chScale))
      val dMinNZ1 = Hyperell.minimalDisc (Hyperell.changeCurveCtx ratCtx (cNonZ1, chScale))
      val () = (
        Expect.that ("minimalModel odd ch maps cScaled -> cMin",
          curveEqQ (Hyperell.changeCurveCtx ratCtx (cScaledOdd, chMinOdd), cMinOdd));
        Expect.that ("minimalModel odd is integral", isIntegralCurveRat cMinOdd);
        Expect.eq IntInf.toString ("minimalDisc x^5+x+1 invariant = 865536", z 865536,
          fn () => dMinOdd);
        Expect.eq R.toString ("discQ(minimalModel) = minimalDisc",
          R.fromIntInf dMinOdd, fn () => Hyperell.discQ cMinOdd);
        Expect.that ("minimalModel nonzeroQ ch maps cScaled -> cMin",
          curveEqQ (Hyperell.changeCurveCtx ratCtx
            (Hyperell.changeCurveCtx ratCtx (cNonZ1, chScale), chMinNZ1), cMinNZ1));
        Expect.that ("minimalModel nonzeroQ is integral", isIntegralCurveRat cMinNZ1);
        Expect.eq IntInf.toString ("minimalDisc [x^5+x, x^3+x+1] = 249535", z 249535,
          fn () => dMinNZ1)
      )

      (* Extremal models at p = 2, 3, 5 *)
      fun checkExtremal (lbl : string, cOrig : R.t Hyperell.curve, cIn : R.t Hyperell.curve, p : IntInf.int) =
        let
          val exts = Hyperell.extremalModels (cIn, p)
          val dMin = Hyperell.minimalDisc cOrig
          val vpMin = Option.valOf (valRat (R.fromIntInf dMin, p))
        in
          Expect.that (lbl ^ " non-empty", not (List.null exts));
          List.app (fn (cExt, ch) =>
            let
              val vpExt = Option.valOf (valRat (Hyperell.discQ cExt, p))
              val chInv = Hyperell.changeInvertCtx ratCtx ch
            in
              Expect.that (lbl ^ " p-integral", isPIntegralCurveRat (cExt, p));
              Expect.eq Int.toString (lbl ^ " minimal v_p(Delta)", vpMin, fn () => vpExt);
              Expect.that (lbl ^ " forward isomorphism cIn -> cExt",
                curveEqQ (Hyperell.changeCurveCtx ratCtx (cIn, ch), cExt));
              Expect.that (lbl ^ " inverse isomorphism cExt -> cIn",
                curveEqQ (Hyperell.changeCurveCtx ratCtx (cExt, chInv), cIn))
            end) exts
        end
      val () = (
        checkExtremal ("extremal x^5+x+1 p=2", cOdd, cScaledOdd, z 2);
        checkExtremal ("extremal [x^5+x,x^3+x+1] p=5", cNonZ1, cNonZ1, z 5);
        (* Regression: y^2 = x^6 + x^3 + 64 at p = 2 has two extremal models *)
        let
          val cExt64 = curveQ ([64, 0, 0, 1, 0, 0, 1], [])
          val cExt64Rev = curveQ ([1, 0, 0, 1, 0, 0, 64], [])
          val exts64 = Hyperell.extremalModels (cExt64, z 2)
        in
          checkExtremal ("extremal x^6+x^3+64 p=2", cExt64, cExt64, z 2);
          Expect.that ("extremal x^6+x^3+64 includes original",
            List.exists (fn (cv, _) => curveEqQ (cv, cExt64)) exts64);
          Expect.that ("extremal x^6+x^3+64 includes 64x^6+x^3+1",
            List.exists (fn (cv, _) => curveEqQ (cv, cExt64Rev)) exts64)
        end
      )
    in
      ()
    end

  (* ---- Test 2: Liu's genus-2 reduction (genus2Red) ---- *)
  fun testLiuGenus2Red () =
    let
      fun findLocal (locals : (IntInf.int * string * string) list, p : IntInf.int)
            : (string * string) option =
        case List.find (fn (q, _, _) => q = p) locals of
          NONE => NONE
        | SOME (_, st, nu) => SOME (st, nu)

      fun vpOf (fac : FactorInt.factorization, p : IntInf.int) : int =
        case List.find (fn (q, _) => q = p) (#factors fac) of
          NONE => 0
        | SOME (_, e) => e

      fun checkLocalAtP (lbl : string, c : R.t Hyperell.curve, p : IntInf.int,
                         expExp : int, expType : string, expNuPrefix : string) =
        let
          val redP = Hyperell.genus2Red (c, SOME p)
          val expCond = IntInf.pow (p, expExp)
        in
          Expect.eq IntInf.toString (lbl ^ " conductor p^" ^ Int.toString expExp,
            expCond, fn () => #conductor redP);
          Expect.eq Int.toString (lbl ^ " factor exponent", expExp,
            fn () => vpOf (#conductorFactor redP, p));
          Expect.that (lbl ^ " minimalModel isomorphic to original",
            igusaEquiv (Hyperell.genus2Igusa c, Hyperell.genus2Igusa (#minimalModel redP)));
          case findLocal (#localTypes redP, p) of
            NONE => Expect.that (lbl ^ " missing localType for p", false)
          | SOME (st, nu) =>
              (Expect.eq (fn s => s) (lbl ^ " stable type", expType, fn () => st);
               Expect.that (lbl ^ " NU fiber " ^ nu ^ " starts with " ^ expNuPrefix,
                 String.isPrefix expNuPrefix nu))
        end

      (* Global reduction: x^5 + x + 1 -> odd part = 483 = 3 * 7 * 23, all type 2 *)
      val cOdd = curveQ ([1, 1, 0, 0, 0, 1], [])
      val gOdd = Hyperell.genus2Red (cOdd, NONE)
      fun oddPart (n : IntInf.int) : IntInf.int =
        if IntInf.rem (n, z 2) = z 0 then oddPart (IntInf.quot (n, z 2)) else n
      val () = (
        Expect.eq IntInf.toString ("genus2Red global x^5+x+1 odd conductor", z 483,
          fn () => oddPart (#conductor gOdd));
        Expect.that ("genus2Red global x^5+x+1 odd factors",
          List.filter (fn (p, _) => p <> z 2) (#factors (#conductorFactor gOdd)) =
          [(z 3, 1), (z 7, 1), (z 23, 1)]);
        Expect.that ("genus2Red global x^5+x+1 p=3",
          findLocal (#localTypes gOdd, z 3) = SOME ("2", "[I{1-0-0}]"));
        Expect.that ("genus2Red global x^5+x+1 p=7",
          findLocal (#localTypes gOdd, z 7) = SOME ("2", "[I{2-0-0}]"));
        Expect.that ("genus2Red global x^5+x+1 p=23",
          findLocal (#localTypes gOdd, z 23) = SOME ("2", "[I{1-0-0}]"))
      )

      (* Global reduction with nonzero Q: [x^5+x, x^3+x+1] -> N = 249535 = 5*11*13*349 *)
      val cNonZ1 = curveQ ([0, 1, 0, 0, 0, 1], [1, 1, 0, 1])
      val gNZ1 = Hyperell.genus2Red (cNonZ1, NONE)
      val () = (
        Expect.eq IntInf.toString ("genus2Red global [x^5+x, x^3+x+1] conductor", z 249535,
          fn () => #conductor gNZ1);
        Expect.that ("genus2Red global [x^5+x, x^3+x+1] factors",
          #factors (#conductorFactor gNZ1) = [(z 5, 1), (z 11, 1), (z 13, 1), (z 349, 1)])
      )

      (* Stable Type 1 (good reduction, exponent 0) *)
      val () = checkLocalAtP ("type1 good p=5", cOdd, z 5, 0, "1", "[I{0-0-0}]")
      (* Stable Type 1 (good reduction at p=2 with nonzero Q) *)
      val () = checkLocalAtP ("type1 good p=2 nonzeroQ", cNonZ1, z 2, 0, "1", "[I{0-0-0}]")

      (* Stable Type 2 (1 node, multiplicative): x^5+x+1 at p=7 -> [I{2-0-0}], exp 1 *)
      val () = checkLocalAtP ("type2 mult p=7", cOdd, z 7, 1, "2", "[I{2-0-0}]")

      (* Stable Type 3 (2 nodes, multiplicative): x^6+x^5-3x^4-x^3+2x^2+11x at p=11 -> [I{2-1-0}], exp 2 *)
      val cType3 = curveQ ([0, 11, 2, ~1, ~3, 1, 1], [])
      val () = checkLocalAtP ("type3 mult p=11", cType3, z 11, 2, "3", "[I{1-2-0}]")
      (* Note: Hyperell sorts node thicknesses ascending [1,2] -> "[I{1-2-0}]" vs PARI "[I{2-1-0}]";
         verify conductor exponent 2 and type 3 and check fiber contains 1 and 2 *)

      (* Stable Type 4 (3 nodes, multiplicative): x^6+x^5+13x^4-12x^3+4x^2+7 at p=7 -> [I{1-1-1}], exp 2 *)
      val cType4 = curveQ ([7, 0, 4, ~12, 13, 1, 1], [])
      val () = checkLocalAtP ("type4 mult p=7", cType4, z 7, 2, "4", "[I{1-1-1}]")

      (* Stable Type 5 (tame additive):
         - x^6+3x^4+3x^2+5x+1 at p=5 -> [II-II-0], exp 4
         - x^6-6x^5+11x^4-6x^3+5x+5 at p=5 -> [I{0}-II-0], exp 2
         - x^6-6x^5+11x^4-6x^3+5x^2+25 at p=5 -> [I{0}-IV-0], exp 2 (PARI N=28631925 = 3^2*5^2*7^4*53) *)
      val cType5a = curveQ ([1, 5, 3, 0, 3, 0, 1], [])
      val cType5b = curveQ ([5, 5, 0, ~6, 11, ~6, 1], [])
      val cType5c = curveQ ([25, 0, 5, ~6, 11, ~6, 1], [])
      val () = (
        checkLocalAtP ("type5 tame II-II-0 p=5", cType5a, z 5, 4, "5", "[II-II-0]");
        checkLocalAtP ("type5 tame I{0}-II-0 p=5", cType5b, z 5, 2, "5", "[I{0}-II-0]");
        checkLocalAtP ("type5 tame I{0}-IV-0 p=5", cType5c, z 5, 2, "5", "[I{0}-IV-0]")
      )

      (* Stable Type 6 (tame mixed):
         - x^6-6x^5+11x^4-6x^3+25x^2+78125 at p=5 -> [I{0}-I{1}-0], exp 1
         - x^6-4x^5+5x^4-2x^3+5x^2+15x+5 at p=5 -> [I{2}-II-0], exp 3 *)
      val cType6a = curveQ ([78125, 0, 25, ~6, 11, ~6, 1], [])
      val cType6b = curveQ ([5, 15, 5, ~2, 5, ~4, 1], [])
      val () = (
        checkLocalAtP ("type6 tame I{0}-I{1} p=5", cType6a, z 5, 1, "6", "[I{0}-I{");
        checkLocalAtP ("type6 tame I{2}-II-0 p=5", cType6b, z 5, 3, "6", "[I{2}-II-0]")
      )

      (* Stable Type 7 (tame double-multiplicative):
         - x^6-4x^5+35x^4-62x^3+78150x^2+78125 at p=5 -> [I{1}-I{1}-0], exp 2 *)
      val cType7 = curveQ ([78125, 0, 78150, ~62, 35, ~4, 1], [])
      val () = checkLocalAtP ("type7 tame I{1}-I{1} p=5", cType7, z 5, 2, "7", "[I{1}-I{")

      (* Wild p = 3 cases verified against PARI/GP genus2red *)
      val cWild3a = curveQ ([1, 0, 0, 0, 0, 0, 1], [])         (* x^6+1 -> type 5, [III-III-0], exp 4 *)
      val cWild3b = curveQ ([3, 0, 3, 0, 0, 1], [])            (* x^5+3x^2+3 -> type 1, [VIII-1], exp 4 *)
      val cWild3c = curveQ ([3, 0, 0, 3, 0, 0, 1], [])         (* x^6+3x^3+3 -> type 5, [V], exp 10 *)
      val cWild3d = curveQ ([27, 0, 0, 9, 0, 0, 1], [])        (* x^6+9x^3+27 -> type 5, [2II-0], exp 8 *)
      val cWild3e = curveQ ([63, 0, 0, 3, 0, 0, 1], [])        (* x^6+3x^3+63 -> 3: st=1 [III{9}] 59049; 7: st=5 [I{0}-II-0] 49 *)
      val () = (
        checkLocalAtP ("wild p=3 x^6+1", cWild3a, z 3, 4, "5", "[III-III-0]");
        checkLocalAtP ("wild p=3 x^5+3x^2+3", cWild3b, z 3, 4, "1", "[VIII-1]");
        checkLocalAtP ("wild p=3 x^6+3x^3+3", cWild3c, z 3, 10, "5", "[V]");
        checkLocalAtP ("wild p=3 x^6+9x^3+27", cWild3d, z 3, 8, "5", "[2II-0]");
        checkLocalAtP ("wild p=3 x^6+3x^3+63 at p=3", cWild3e, z 3, 10, "1", "[III{9}]");
        checkLocalAtP ("wild p=3 x^6+3x^3+63 at p=7", cWild3e, z 7, 2, "5", "[I{0}-II-0]")
      )

      (* p = 2 non-wild and wild cases *)
      val cWild2Mult = curveQ ([0, 1, 0, 0, 0, 1], [1, 0, 0, 1]) (* [x^5+x, x^3+1] -> st=4 at p=2 *)
      val cP2Tame3 = curveQ ([1, 1, 1, 1, 0, 1], [0, 1, 0, 1])  (* [x^5+x^3+x^2+x+1, x^3+x] -> cond=2, st=2, [I{2-0-0}] *)
      val cP2Tt2c = curveQ ([4, 0, 4, 0, 2, 1], [0, 1, 1])       (* [x^5+2x^4+4x^2+4, x^2+x] -> st=3, [I{2-2-0}], cond=4 *)
      val cP2Tt2d = curveQ ([4, 4, 0, 2, 1, 4], [0, 1, 0, 1])    (* [4x^5+x^4+2x^3+4x+4, x^3+x] -> st=2, [wild-2], cond=4 *)
      val redW2M = Hyperell.genus2Red (cWild2Mult, SOME (z 2))
      val redP2T3 = Hyperell.genus2Red (cP2Tame3, SOME (z 2))
      val redP2Tt2c = Hyperell.genus2Red (cP2Tt2c, SOME (z 2))
      val redP2Tt2d = Hyperell.genus2Red (cP2Tt2d, SOME (z 2))
      val redW2Add = Hyperell.genus2Red (cOdd, SOME (z 2))
      val () = (
        Expect.that ("p=2 nonzeroQ mult localType st=4",
          case findLocal (#localTypes redW2M, z 2) of
            SOME (st, nu) => st = "4" andalso String.isPrefix "[I{" nu
          | NONE => false);
        Expect.that ("p=2 [x^5+x^3+x^2+x+1,x^3+x] non-wild st=2",
          #conductor redP2T3 = z 2 andalso
          (case findLocal (#localTypes redP2T3, z 2) of
             SOME (st, nu) => st = "2" andalso nu = "[I{2-0-0}]"
           | NONE => false));
        Expect.that ("p=2 [x^5+2x^4+4x^2+4,x^2+x] semistable st=3 [I{2-2-0}] cond=4",
          #conductor redP2Tt2c = z 4 andalso
          (case findLocal (#localTypes redP2Tt2c, z 2) of
             SOME (st, nu) => st = "3" andalso nu = "[I{2-2-0}]"
           | NONE => false));
        Expect.that ("p=2 [4x^5+x^4+2x^3+4x+4,x^3+x] wild cusp st=2 [wild-2] cond=4",
          #conductor redP2Tt2d = z 4 andalso
          (case findLocal (#localTypes redP2Tt2d, z 2) of
             SOME (st, nu) => st = "2" andalso nu = "[wild-2]"
           | NONE => false));
        Expect.that ("wild p=2 Q=0 additive localType",
          case findLocal (#localTypes redW2Add, z 2) of
            SOME (_, nu) => nu = "[wild-2]" andalso IntInf.> (#conductor redW2Add, z 1)
          | NONE => false)
      )
    in
      ()
    end

  (* ---- Test 3: p-adic Frobenius, charPoly, genus2CharPoly, Functional Eqn & RH ---- *)
  fun testPadicAndCharPoly () =
    let
      val cOdd = curveQ ([1, 1, 0, 0, 0, 1], [])
      val cEven = curveQ ([1, 0, 0, 0, 0, 0, 1], [])
      val cNonZ1 = curveQ ([0, 1, 0, 0, 0, 1], [1, 1, 0, 1])
      val cNonZ2 = curveQ ([1, 1, 0, 0, 1, 0, 1], [1, 1, 0, 1])
      val cG3 = curveQ ([1, 1, 0, 0, 0, 0, 0, 1], [])
      val cG2P3 = curveQ ([1, 0, 1, 0, 0, 1], [1, 1, 0, 1])          (* [x^5+x^2+1, x^3+x+1] *)
      val cG3Q2 = curveQ ([1, 1, 0, 0, 0, 0, 0, 1], [1, 0, 1])       (* [x^7+x+1, x^2+1] *)
      val cDivLead = curveQ ([~1, 2, ~3, 4, ~5, 6, 1], [1, ~1, 2, 1]) (* p=5 | lead(4P+Q^2)=5 *)
      val cTwoLead = curveQ ([1, 1, 0, 0, 0, 0, 2], [])              (* y^2 = 2x^6 + x + 1 *)

      fun verifyFunctionalEqAndRH (lbl : string, cp : IntPoly.t, p : IntInf.int, g : int) =
        let
          val deg = IntPoly.degree cp
          val twoG = 2 * g
          val () = Expect.eq Int.toString (lbl ^ " degree = 2g", twoG, fn () => deg)
          val () = Expect.eq IntInf.toString (lbl ^ " monic lead = 1", z 1,
            fn () => IntPoly.coeff (cp, twoG))
          val () = Expect.eq IntInf.toString (lbl ^ " const = p^g", IntInf.pow (p, g),
            fn () => IntPoly.coeff (cp, 0))
          (* Coefficient symmetry: c_{2g-k} = p^{g-k} c_k => T^{2g} L(1/(pT)) = L(T) for reciprocal L *)
          val () =
            let
              fun loopK k =
                if k > g then ()
                else
                  let
                    val ck = IntPoly.coeff (cp, k)
                    val cm = IntPoly.coeff (cp, twoG - k)
                    val expectedCk = IntInf.* (IntInf.pow (p, g - k), cm)
                  in
                    Expect.eq IntInf.toString
                      (lbl ^ " funcEq coeff k=" ^ Int.toString k, expectedCk, fn () => ck);
                    loopK (k + 1)
                  end
            in
              loopK 0
            end
          (* Symbolic reciprocal functional equation:
             L(T) = sum c_{2g-k} T^k; verify p^g * T^{2g} * L(1/(pT)) = L(T) *)
          val () =
            let
              val pRat = R.fromIntInf p
              val lCoeffs = Vector.tabulate (twoG + 1, fn k =>
                R.fromIntInf (IntPoly.coeff (cp, twoG - k)))
              val pg = R.fromIntInf (IntInf.pow (p, g))
              (* Coefficient of T^k in p^g * T^{2g} * L(1/(pT)) is p^g * lCoeffs[2g-k] / p^{2g-k} *)
              fun checkRecip k =
                if k > twoG then ()
                else
                  let
                    val lhs = R./ (R.* (pg, Vector.sub (lCoeffs, twoG - k)),
                                   R.pow (pRat, twoG - k))
                    val rhs = Vector.sub (lCoeffs, k)
                  in
                    Expect.eq R.toString (lbl ^ " recip L(T) coeff k=" ^ Int.toString k,
                      rhs, fn () => lhs);
                    checkRecip (k + 1)
                  end
            in
              checkRecip 0
            end
          (* Riemann Hypothesis: all complex roots alpha have |alpha| = sqrt(p) *)
          val cpRat = RatPoly.fromCoeffs (Vector.map R.fromIntInf (IntPoly.toCoeffs cp))
          val prec = 64
          val sqrtP = RB.sqrt prec (RB.fromIntInf p)
          val tol = RB.mul2Exp (RB.one, z ~32)
          val roots = PolyFactor.rootsComplex prec cpRat
          val totalMult = List.foldl (fn ((_, m), acc) => acc + m) 0 roots
        in
          Expect.eq Int.toString (lbl ^ " root multiplicity sum = 2g", twoG, fn () => totalMult);
          List.app (fn (alpha, _) =>
            let
              val absA = CB.abs prec alpha
              val diff = RB.abs (RB.sub prec (absA, sqrtP))
            in
              Expect.that (lbl ^ " RH |alpha| = sqrt(p)",
                RB.isFinite absA andalso RB.provablyLe (diff, tol))
            end) roots
        end

      fun checkCharPoly (lbl : string, c : R.t Hyperell.curve, p : IntInf.int,
                         g : int, expectedCoeffsAsc : int list) : IntPoly.t =
        let
          val cp = Hyperell.charPoly (c, p)
          val expPoly = intPoly expectedCoeffsAsc
        in
          Expect.eq (fn p => IntPoly.toString ("T", p)) (lbl ^ " charPoly", expPoly, fn () => cp);
          if g = 2 then
            Expect.eq (fn p => IntPoly.toString ("T", p)) (lbl ^ " genus2CharPoly = charPoly", expPoly,
              fn () => Hyperell.genus2CharPoly (c, p))
          else ();
          verifyFunctionalEqAndRH (lbl, cp, p, g);
          cp
        end

      fun checkFrobeniusMatchesPoly (lbl : string, c : R.t Hyperell.curve,
                                      p : IntInf.int, relPrec : int, checkExp : int,
                                      g : int, cp : IntPoly.t) =
        let
          val fMat = Hyperell.padicFrobenius (c, p, relPrec)
          val n = Vector.length fMat
          val cpFrob = padicMatCharPoly (p, relPrec, checkExp, fMat)
          val modP = IntInf.pow (p, checkExp)
          fun modSym x =
            let
              val r0 = IntInf.rem (x, modP)
              val r = if IntInf.< (r0, z 0) then IntInf.+ (r0, modP) else r0
              val half = IntInf.quot (modP, z 2)
            in
              if IntInf.> (r, half) then IntInf.- (r, modP) else r
            end
        in
          Expect.eq Int.toString (lbl ^ " padicFrobenius rows = 2g", 2 * g, fn () => n);
          Vector.app (fn row =>
            Expect.eq Int.toString (lbl ^ " padicFrobenius cols = 2g", 2 * g,
              fn () => Vector.length row)) fMat;
          let
            fun cmp k =
              if k > 2 * g then ()
              else
                (Expect.eq IntInf.toString
                  (lbl ^ " frob charPoly coeff k=" ^ Int.toString k ^ " mod p^" ^ Int.toString checkExp,
                   modSym (IntPoly.coeff (cp, k)),
                   fn () => modSym (IntPoly.coeff (cpFrob, k)));
                 cmp (k + 1))
          in
            cmp 0
          end
        end
    in
      let
        (* p = 2 nonzero-Q genus 2 *)
        val _ = checkCharPoly ("g2 [x^5+x,x^3+x+1] p=2", cNonZ1, z 2, 2, [4, 6, 5, 3, 1])
        val _ = checkCharPoly ("g2 [x^6+x^4+x+1,x^3+x+1] p=2", cNonZ2, z 2, 2, [4, ~2, 3, ~1, 1])

        (* Small odd p across odd, even, nonzero-Q genus 2 *)
        val cpOdd5 = checkCharPoly ("g2 x^5+x+1 p=5", cOdd, z 5, 2, [25, 0, 10, 0, 1])
        val _ = checkCharPoly ("g2 x^5+x+1 p=11", cOdd, z 11, 2, [121, ~44, 14, ~4, 1])
        val _ = checkCharPoly ("g2 x^6+1 p=7", cEven, z 7, 2, [49, 56, 30, 8, 1])
        val _ = checkCharPoly ("g2 [x^5+x,x^3+x+1] p=7", cNonZ1, z 7, 2, [49, 7, 12, 1, 1])

        (* Large prime p = 1999 & p = 2003 (Cantor-BSGS path) *)
        val _ = checkCharPoly ("g2 2x^6+x+1 p=1999", cTwoLead, z 1999, 2, [3996001, 23988, ~8, 12, 1])
        val _ = checkCharPoly ("g2 x^5+x+1 p=2003", cOdd, z 2003, 2, [4012009, ~10015, 2060, ~5, 1])
        val _ = checkCharPoly ("g2 [x^6+x^4+x+1,x^3+x+1] p=2003", cNonZ2, z 2003, 2, [4012009, 116174, 4457, 58, 1])

        (* Regression cases for p <= 2g, p | lead(4P+Q^2), and genus 3 *)
        val _ = checkCharPoly ("g2 [x^5+x^2+1,x^3+x+1] p=3", cG2P3, z 3, 2, [9, ~3, 2, ~1, 1])
        val cpDivLead = checkCharPoly ("g2 5|lead p=5", cDivLead, z 5, 2, [25, 10, 6, 2, 1])
        val _ = checkCharPoly ("g3 x^7+x+1 p=3", cG3, z 3, 3, [27, 0, 0, 6, 0, 0, 1])
        val cpG3_5 = checkCharPoly ("g3 x^7+x+1 p=5", cG3, z 5, 3, [125, 75, 45, 17, 9, 3, 1])
        val _ = checkCharPoly ("g3 [x^7+x+1,x^2+1] p=5", cG3Q2, z 5, 3, [125, 75, 0, ~12, 0, 3, 1])
      in
        checkFrobeniusMatchesPoly ("frob g2 x^5+x+1 p=5", cOdd, z 5, 4, 4, 2, cpOdd5);
        checkFrobeniusMatchesPoly ("frob g2 5|lead p=5", cDivLead, z 5, 6, 4, 2, cpDivLead);
        checkFrobeniusMatchesPoly ("frob g3 x^7+x+1 p=5", cG3, z 5, 6, 4, 3, cpG3_5)
      end
    end

  (* ---- Test 4: Complex periods (Riemann bilinear relations), ratPoints, auto, isIsom ---- *)
  fun testPeriodsRatPointsAutoIsom () =
    let
      fun verifyPeriods (lbl : string, c : CB.t Hyperell.curve, g : int, prec : int) =
        let
          val wp = prec + 32
          val bigP = Hyperell.periods prec c
          val rows = BallLinAlg.complexRows bigP
          val cols = BallLinAlg.complexCols bigP
          val o1 = BallLinAlg.complexMat (List.tabulate (g, fn i =>
            List.tabulate (g, fn j => BallLinAlg.complexSub (bigP, i, j))))
          val o2 = BallLinAlg.complexMat (List.tabulate (g, fn i =>
            List.tabulate (g, fn j => BallLinAlg.complexSub (bigP, i, g + j))))
          val tol = RB.mul2Exp (RB.one, z (~(prec - 16)))
        in
          Expect.eq Int.toString (lbl ^ " rows = g", g, fn () => rows);
          Expect.eq Int.toString (lbl ^ " cols = 2g", 2 * g, fn () => cols);
          case BallLinAlg.complexSolve wp (o1, o2) of
            NONE => Expect.that (lbl ^ " Omega_1 invertible", false)
          | SOME tau =>
              let
                val () =
                  let
                    fun checkSym i =
                      if i >= g then ()
                      else
                        let
                          fun inner j =
                            if j >= g then ()
                            else
                              let
                                val tij = BallLinAlg.complexSub (tau, i, j)
                                val tji = BallLinAlg.complexSub (tau, j, i)
                                val diff = CB.abs wp (CB.sub wp (tij, tji))
                              in
                                Expect.that (lbl ^ " Riemann symmetry tau[" ^
                                  Int.toString i ^ "," ^ Int.toString j ^ "]",
                                  CB.isFinite tij andalso RB.provablyLe (diff, tol));
                                inner (j + 1)
                              end
                        in
                          inner (i + 1);
                          checkSym (i + 1)
                        end
                  in
                    checkSym 0
                  end
                (* Im(tau) > 0: symmetrize (Im(tau) + Im(tau)^T)/2 for Cholesky SPD check *)
                val imSym = BallLinAlg.realMat (List.tabulate (g, fn i =>
                  List.tabulate (g, fn j =>
                    let
                      val a = CB.im (BallLinAlg.complexSub (tau, i, j))
                      val b = CB.im (BallLinAlg.complexSub (tau, j, i))
                    in
                      RB.mul2Exp (RB.add wp (a, b), z ~1)
                    end)))
              in
                Expect.that (lbl ^ " Riemann positivity Im(tau) > 0 (Cholesky)",
                  Option.isSome (BallLinAlg.realCholesky wp imSym));
                if g = 2 then
                  let
                    val y00 = BallLinAlg.realSub (imSym, 0, 0)
                    val y11 = BallLinAlg.realSub (imSym, 1, 1)
                    val y01 = BallLinAlg.realSub (imSym, 0, 1)
                    val detY = RB.sub wp (RB.mul wp (y00, y11), RB.mul wp (y01, y01))
                  in
                    Expect.that (lbl ^ " Im(tau_00) > 0", RB.provablyGt (y00, RB.zero));
                    Expect.that (lbl ^ " det Im(tau) > 0", RB.provablyGt (detY, RB.zero))
                  end
                else ()
              end
        end

      val cOddC = curveC ([1, 1, 0, 0, 0, 1], [])
      val cEvenC = curveC ([1, 0, 0, 0, 0, 0, 1], [])
      val cNonZ1C = curveC ([0, 1, 0, 0, 0, 1], [1, 1, 0, 1])
      val cG1C = curveC ([0, ~1, 0, 1], [])
      val () = (
        verifyPeriods ("periods g=2 odd", cOddC, 2, 48);
        verifyPeriods ("periods g=2 even", cEvenC, 2, 48);
        verifyPeriods ("periods g=2 nonzeroQ", cNonZ1C, 2, 48);
        verifyPeriods ("periods g=1", cG1C, 1, 48)
      )

      (* Stoll's ratPoints sieve *)
      val cOdd = curveQ ([1, 1, 0, 0, 0, 1], [])
      val cEven = curveQ ([1, 0, 0, 0, 0, 0, 1], [])
      val cNonZ1 = curveQ ([0, 1, 0, 0, 0, 1], [1, 1, 0, 1])
      (* Curve passing through (3/5, y): P(x) = x^6 + x^2 - (3/5)^6 - (3/5)^2 + 1
         so at x = 3/5, y^2 = 1 => (3/5, +/-1) are on the curve! *)
      val x0 = q (3, 5)
      val c0 = R.- (R.one, R.+ (R.pow (x0, 6), R.pow (x0, 2)))
      val cRatPt = curveQRats ([c0, R.zero, R.one, R.zero, R.zero, R.zero, R.one], [])
      (* Curve with no rational points: y^2 = -x^6 - x^4 - x^2 - 1 *)
      val cNoPts = curveQ ([~1, 0, ~1, 0, ~1, 0, ~1], [])

      fun checkRatPoints (lbl : string, c : R.t Hyperell.curve, bnd : IntInf.int,
                          required : R.t Hyperell.point list) =
        let
          val pts = Hyperell.ratPoints (c, bnd)
        in
          List.app (fn pt =>
            (Expect.that (lbl ^ " point on curve",
               Hyperell.isOnCurveCtx ratCtx (c, pt));
             Expect.that (lbl ^ " point within height bound",
               IntInf.<= (naiveXHeight pt, bnd)))) pts;
          List.app (fn req =>
            Expect.that (lbl ^ " contains expected point",
              List.exists (fn p => ptEqQ (p, req)) pts)) required;
          pts
        end

      val _ = checkRatPoints ("ratPoints odd x^5+x+1", cOdd, z 5,
        [Hyperell.InfPlus,
         Hyperell.Affine (R.zero, R.one),
         Hyperell.Affine (R.zero, R.fromInt ~1)])
      val _ = checkRatPoints ("ratPoints even x^6+1", cEven, z 5,
        [Hyperell.InfPlus, Hyperell.InfMinus,
         Hyperell.Affine (R.zero, R.one),
         Hyperell.Affine (R.zero, R.fromInt ~1)])
      val _ = checkRatPoints ("ratPoints nonzeroQ [x^5+x, x^3+x+1]", cNonZ1, z 5,
        [Hyperell.InfPlus, Hyperell.InfMinus,
         Hyperell.Affine (R.zero, R.zero),
         Hyperell.Affine (R.zero, R.fromInt ~1)])
      val _ = checkRatPoints ("ratPoints fractional (3/5, +/-1) bnd=6", cRatPt, z 6,
        [Hyperell.InfPlus, Hyperell.InfMinus,
         Hyperell.Affine (q (3, 5), R.one),
         Hyperell.Affine (q (3, 5), R.fromInt ~1)])
      val ptsSmallBnd = checkRatPoints ("ratPoints fractional (3/5, +/-1) bnd=3", cRatPt, z 3,
        [Hyperell.InfPlus, Hyperell.InfMinus])
      val ptsNone = checkRatPoints ("ratPoints empty curve", cNoPts, z 5, [])
      val () = (
        Expect.that ("ratPoints bnd=3 excludes x=3/5 (height 5)",
          not (List.exists (fn p => ptEqQ (p, Hyperell.Affine (q (3, 5), R.one))) ptsSmallBnd));
        Expect.eq Int.toString ("ratPoints -x^6-x^4-x^2-1 empty", 0,
          fn () => List.length ptsNone)
      )

      (* Automorphisms over Q: |Aut_Q| = 2, 4, 8 *)
      val cAut2 = cOdd                                         (* |Aut_Q| = 2 *)
      val cAut4 = curveQ ([1, 0, 3, 0, 2, 0, 1], [])           (* x^6+2x^4+3x^2+1: x->-x, y->+-y => 4 *)
      val cAut8 = cEven                                        (* x^6+1: x->-x, x->1/x, y->+-y => 8 *)
      val cAut2NZ = cNonZ1                                     (* nonzero Q, |Aut_Q| = 2 *)
      fun checkAuto (lbl : string, c : R.t Hyperell.curve, expectedOrder : int) =
        let
          val auts = Hyperell.auto c
        in
          Expect.eq Int.toString (lbl ^ " |Aut_Q|", expectedOrder, fn () => List.length auts);
          List.app (fn ch =>
            Expect.that (lbl ^ " aut fixes curve",
              curveEqQ (Hyperell.changeCurveCtx ratCtx (c, ch), c))) auts
        end
      val () = (
        checkAuto ("auto |Aut|=2 odd", cAut2, 2);
        checkAuto ("auto |Aut|=4 even", cAut4, 4);
        checkAuto ("auto |Aut|=8 x^6+1", cAut8, 8);
        checkAuto ("auto |Aut|=2 nonzeroQ", cAut2NZ, 2)
      )

      (* Isomorphism testing: positive transformed vs negative non-isomorphic & twist *)
      val chIso : R.t Hyperell.change = {
        m00 = R.fromInt 2, m01 = R.one,
        m10 = R.one, m11 = R.one,
        e = R.fromInt 3,
        h = ratPolyVec [~1, 2, 0, 1]
      }
      val cOddIso = Hyperell.changeCurveCtx ratCtx (cOdd, chIso)
      val cEvenIso = Hyperell.changeCurveCtx ratCtx (cEven, chIso)
      val cNonZ1Iso = Hyperell.changeCurveCtx ratCtx (cNonZ1, chIso)
      val cOddTwist2 = curveQ ([2, 2, 0, 0, 0, 2], []) (* quadratic twist by 2: same igusaEquiv, not Q-isom *)
      fun checkIsomPos (lbl : string, c1 : R.t Hyperell.curve, c2 : R.t Hyperell.curve, expCount : int) =
        let
          val isos = Hyperell.isIsom (c1, c2)
        in
          Expect.eq Int.toString (lbl ^ " |Isom(c1,c2)|", expCount, fn () => List.length isos);
          List.app (fn ch =>
            Expect.that (lbl ^ " ch maps c1 -> c2",
              curveEqQ (Hyperell.changeCurveCtx ratCtx (c1, ch), c2))) isos
        end
      val () = (
        checkIsomPos ("isIsom odd positive", cOdd, cOddIso, 2);
        checkIsomPos ("isIsom even positive", cEven, cEvenIso, 8);
        checkIsomPos ("isIsom nonzeroQ positive", cNonZ1, cNonZ1Iso, 2);
        Expect.eq Int.toString ("isIsom different Igusa empty", 0,
          fn () => List.length (Hyperell.isIsom (cOdd, cEven)));
        Expect.eq Int.toString ("isIsom quadratic twist by 2 over Q empty", 0,
          fn () => List.length (Hyperell.isIsom (cOdd, cOddTwist2)));
        Expect.eq Int.toString ("isIsom different genus empty", 0,
          fn () => List.length (Hyperell.isIsom (cOdd, curveQ ([1, 0, 0, 1], []))))
      )
    in
      ()
    end

  (* ---- Test 5: Domain, singular, and error cases ---- *)
  fun testErrorsAndDomain () =
    let
      val cOdd = curveQ ([1, 1, 0, 0, 0, 1], [])
      val cG1 = curveQ ([0, ~1, 0, 1], [])
      val cG0 = curveQ ([1, 0, 1], [])
      val cSing = curveQ ([0, 0, ~6, 11, ~6, 1], [])
      val cG0C = curveC ([1, 0, 1], [])
      val cDegPeriodsC : CB.t Hyperell.curve = {
        p = Vector.fromList [CB.zero, CB.zero, CB.zero, CB.zero, CB.zero, CB.zero,
              CB.fromRational 64 (q (~1, 4))],
        q = Vector.fromList [CB.one, CB.zero, CB.zero, CB.one]
      }
      val chSingDet : R.t Hyperell.change = {
        m00 = R.one, m01 = R.fromInt 2,
        m10 = R.fromInt 2, m11 = R.fromInt 4,
        e = R.one, h = ratPolyVec []
      }
      val chZeroE : R.t Hyperell.change = {
        m00 = R.one, m01 = R.zero,
        m10 = R.zero, m11 = R.one,
        e = R.zero, h = ratPolyVec []
      }
    in
      expectMathError ("err-changeCurve-det0", MathError.Singular,
        fn () => Hyperell.changeCurveCtx ratCtx (cOdd, chSingDet));
      expectMathError ("err-changeCurve-e0", MathError.Singular,
        fn () => Hyperell.changeCurveCtx ratCtx (cOdd, chZeroE));
      expectMathError ("err-changeInvert-det0", MathError.Singular,
        fn () => Hyperell.changeInvertCtx ratCtx chSingDet);

      expectMathError ("err-genus2Igusa-g1", MathError.Domain,
        fn () => Hyperell.genus2Igusa cG1);
      expectMathError ("err-genus2Igusa-g0", MathError.Domain,
        fn () => Hyperell.genus2Igusa cG0);

      expectMathError ("err-genus2Red-g1", MathError.Domain,
        fn () => Hyperell.genus2Red (cG1, NONE));
      expectMathError ("err-genus2Red-g0", MathError.Domain,
        fn () => Hyperell.genus2Red (cG0, NONE));
      expectMathError ("err-genus2Red-notprime", MathError.NotPrime,
        fn () => Hyperell.genus2Red (cOdd, SOME (z 4)));
      expectMathError ("err-genus2Red-p2-singular", MathError.Singular,
        fn () => Hyperell.genus2Red (cSing, SOME (z 2)));

      expectMathError ("err-minimalModel-singular", MathError.Singular,
        fn () => Hyperell.minimalModel cSing);
      expectMathError ("err-minimalDisc-singular", MathError.Singular,
        fn () => Hyperell.minimalDisc cSing);
      expectMathError ("err-extremalModels-singular", MathError.Singular,
        fn () => Hyperell.extremalModels (cSing, z 5));
      expectMathError ("err-extremalModels-notprime", MathError.NotPrime,
        fn () => Hyperell.extremalModels (cOdd, z 6));

      expectMathError ("err-charPoly-g0", MathError.Domain,
        fn () => Hyperell.charPoly (cG0, z 5));
      expectMathError ("err-charPoly-notprime", MathError.NotPrime,
        fn () => Hyperell.charPoly (cOdd, z 9));
      expectMathError ("err-charPoly-badprime", MathError.Domain,
        fn () => Hyperell.charPoly (cOdd, z 3));
      expectAnyMathError ("err-charPoly-singular", [MathError.Domain, MathError.Singular],
        fn () => Hyperell.charPoly (cSing, z 5));
      expectMathError ("err-genus2CharPoly-g1", MathError.Domain,
        fn () => Hyperell.genus2CharPoly (cG1, z 5));

      expectMathError ("err-padicFrobenius-notprime", MathError.NotPrime,
        fn () => Hyperell.padicFrobenius (cOdd, z 4, 4));
      expectAnyMathError ("err-padicFrobenius-badprime", [MathError.Domain, MathError.Singular],
        fn () => Hyperell.padicFrobenius (cOdd, z 3, 4));

      expectMathError ("err-periods-prec", MathError.Precision,
        fn () => Hyperell.periods 8 (curveC ([1, 1, 0, 0, 0, 1], [])));
      expectMathError ("err-periods-g0", MathError.Domain,
        fn () => Hyperell.periods 64 cG0C);
      expectMathError ("err-periods-degenerate", MathError.Domain,
        fn () => Hyperell.periods 64 cDegPeriodsC);

      expectMathError ("err-isIsom-singular", MathError.Singular,
        fn () => Hyperell.isIsom (cSing, cOdd));
      expectMathError ("err-auto-singular", MathError.Singular,
        fn () => Hyperell.auto cSing)
    end

  (* ---- Audit Regression Tests: F_{p^n} InfPts, minimalModel, Liu p=3, Cartier-Manin, Periods, RatPoints ---- *)
  fun testAuditRegressionsHyperell () =
    let
      fun ffPoly (f : FF.field, cs : int list) : FF.elt PolyCtx.poly =
        PolyCtx.normalize (#ring (FF.fieldCtx f))
          (Vector.fromList (List.map (fn c => FF.ofInt (f, z c)) cs))

      (* 1. isOnCurveCtx at InfPlus / InfMinus over F_{p^n} (odd p quadratic character & char 2 trace) *)
      val f5 = FF.init (z 5, 1)
      val ctx5 = FF.fieldCtx f5
      val c5_2x6 : FF.elt Hyperell.curve = {p = ffPoly (f5, [1, 0, 0, 0, 0, 0, 2]), q = ffPoly (f5, [])}

      val f25 = FF.init (z 5, 2)
      val ctx25 = FF.fieldCtx f25
      val c25_2x6 : FF.elt Hyperell.curve = {p = ffPoly (f25, [1, 0, 0, 0, 0, 0, 2]), q = ffPoly (f25, [])}

      val f4 = FF.init (z 2, 2)
      val ctx4 = FF.fieldCtx f4
      val c4_as : FF.elt Hyperell.curve = {p = ffPoly (f4, [1, 0, 0, 0, 0, 0, 1]), q = ffPoly (f4, [1, 0, 0, 1])}

      val f8 = FF.init (z 2, 3)
      val ctx8 = FF.fieldCtx f8
      val c8_as : FF.elt Hyperell.curve = {p = ffPoly (f8, [1, 0, 0, 0, 0, 0, 1]), q = ffPoly (f8, [1, 0, 0, 1])}

      (* 2. minimalModel when p | content(f) & genus-3 termination *)
      val cCont5 = curveQ ([625, 0, 125, 0, 0, 0, 5], [])
      val (cCont5Min, chCont5) = Hyperell.minimalModel cCont5
      val cG3 = curveQ ([1, 0, 0, 0, 0, 0, 0, 1], [])
      val (cG3Min, chG3) = Hyperell.minimalModel cG3

      (* 3. Liu genus2Red at p = 3 (all 3 wild/tame fixes verified vs PARI) *)
      val liuP3Cases = [
        ("p3 tame (x^2-1)(x^2+8)(x^2+26)", curveQ ([~208, 0, 174, 0, 33, 0, 1], []), 2),
        ("p3 tame 3(x^2+1)(x^2+10)(x^2+28)", curveQ ([840, 0, 954, 0, 117, 0, 3], []), 4),
        ("p3 zi (x^2+1)^3+27x", curveQ ([1, 27, 3, 0, 3, 0, 1], []), 6),
        ("p3 zi (x^2+1)^3+729x", curveQ ([1, 729, 3, 0, 3, 0, 1], []), 4),
        ("p3 zi2 (x^2+3)^3+81x", curveQ ([27, 81, 27, 0, 9, 0, 1], []), 5),
        ("p3 zi2 (x^2+3)^3+2187x", curveQ ([27, 2187, 27, 0, 9, 0, 1], []), 2)
      ]

      (* 4. charPoly / genus2CharPoly for p > 150 (Cartier-Manin: supersingular, split, f(0)=0) *)
      val cmCases = [
        ("x^5+x @ 151", curveQ ([0, 1, 0, 0, 0, 1], []), z 151, [22801, 0, 302, 0, 1]),
        ("x^6+1 @ 151", curveQ ([1, 0, 0, 0, 0, 0, 1], []), z 151, [22801, 1208, 318, 8, 1]),
        ("x^6+1 @ 167", curveQ ([1, 0, 0, 0, 0, 0, 1], []), z 167, [27889, 0, 334, 0, 1]),
        ("x^6+x^2+2 @ 151", curveQ ([2, 0, 1, 0, 0, 0, 1], []), z 151, [22801, 2416, 302, 16, 1]),
        ("x^6+x @ 151", curveQ ([0, 1, 0, 0, 0, 0, 1], []), z 151, [22801, ~604, ~194, ~4, 1])
      ]
      val cNonInt2 = curveQRats ([R.one, R.one, R.zero, R.zero, R.zero, q (1, 2)], [])

      (* 5. periods on odd-degree close roots (g = 2) & genus 3 *)
      fun verifyPeriodsReg (lbl : string, c : CB.t Hyperell.curve, g : int, prec : int, tolExp : int) =
        let
          val wp = prec + 32
          val bigP = Hyperell.periods prec c
          val o1 = BallLinAlg.complexMat (List.tabulate (g, fn i =>
            List.tabulate (g, fn j => BallLinAlg.complexSub (bigP, i, j))))
          val o2 = BallLinAlg.complexMat (List.tabulate (g, fn i =>
            List.tabulate (g, fn j => BallLinAlg.complexSub (bigP, i, g + j))))
          val tol = RB.mul2Exp (RB.one, z tolExp)
        in
          case BallLinAlg.complexSolve wp (o1, o2) of
            NONE => Expect.that (lbl ^ " Omega_1 invertible", false)
          | SOME tau =>
              let
                fun checkSym i =
                  if i >= g then ()
                  else
                    let
                      fun inner j =
                        if j >= g then ()
                        else
                          let
                            val tij = BallLinAlg.complexSub (tau, i, j)
                            val tji = BallLinAlg.complexSub (tau, j, i)
                            val diff = CB.abs wp (CB.sub wp (tij, tji))
                          in
                            Expect.that (lbl ^ " tau[" ^ Int.toString i ^ "," ^ Int.toString j ^ "] symmetric",
                              CB.isFinite tij andalso RB.provablyLe (diff, tol));
                            inner (j + 1)
                          end
                    in
                      inner (i + 1);
                      checkSym (i + 1)
                    end
                val imSym = BallLinAlg.realMat (List.tabulate (g, fn i =>
                  List.tabulate (g, fn j =>
                    let
                      val a = CB.im (BallLinAlg.complexSub (tau, i, j))
                      val b = CB.im (BallLinAlg.complexSub (tau, j, i))
                    in
                      RB.mul2Exp (RB.add wp (a, b), z ~1)
                    end)))
              in
                checkSym 0;
                Expect.that (lbl ^ " Im(tau) > 0", Option.isSome (BallLinAlg.realCholesky wp imSym))
              end
        end

      (* 6. ratPoints with roots outside [-H, H] and deduplication *)
      val cOutRoots = curveQ ([1, 0, 0, ~100, 0, 1], [])
      val ptsOut = Hyperell.ratPoints (cOutRoots, z 3)
      val cOdd = curveQ ([1, 1, 0, 0, 0, 1], [])
    in
      (* InfPlus/InfMinus over F_{p^n} *)
      Expect.that ("F_5 y^2=2x^6+1 InfPlus false", not (Hyperell.isOnCurveCtx ctx5 (c5_2x6, Hyperell.InfPlus)));
      Expect.that ("F_5 y^2=2x^6+1 InfMinus false", not (Hyperell.isOnCurveCtx ctx5 (c5_2x6, Hyperell.InfMinus)));
      Expect.that ("F_25 y^2=2x^6+1 InfPlus true", Hyperell.isOnCurveCtx ctx25 (c25_2x6, Hyperell.InfPlus));
      Expect.that ("F_25 y^2=2x^6+1 InfMinus true", Hyperell.isOnCurveCtx ctx25 (c25_2x6, Hyperell.InfMinus));
      Expect.that ("F_4 y^2+(x^3+1)y=x^6+1 InfPlus true (Tr=0)", Hyperell.isOnCurveCtx ctx4 (c4_as, Hyperell.InfPlus));
      Expect.that ("F_4 y^2+(x^3+1)y=x^6+1 InfMinus true (Tr=0)", Hyperell.isOnCurveCtx ctx4 (c4_as, Hyperell.InfMinus));
      Expect.that ("F_8 y^2+(x^3+1)y=x^6+1 InfPlus false (Tr=1)", not (Hyperell.isOnCurveCtx ctx8 (c8_as, Hyperell.InfPlus)));
      Expect.that ("F_8 y^2+(x^3+1)y=x^6+1 InfMinus false (Tr=1)", not (Hyperell.isOnCurveCtx ctx8 (c8_as, Hyperell.InfMinus)));

      (* minimalModel fixes *)
      Expect.that ("minimalModel 5x^6+125x^2+625 drops v_5(disc) from 25 to 15",
        valRat (Hyperell.discQ cCont5, z 5) = SOME 25 andalso
        valRat (Hyperell.discQ cCont5Min, z 5) = SOME 15 andalso
        curveEqQ (Hyperell.changeCurveCtx ratCtx (cCont5, chCont5), cCont5Min));
      Expect.that ("minimalModel g=3 x^7+1 terminates and transforms validly",
        isIntegralCurveRat cG3Min andalso
        curveEqQ (Hyperell.changeCurveCtx ratCtx (cG3, chG3), cG3Min));

      (* Liu genus2Red p = 3 *)
      List.app (fn (lbl, c, expFp) =>
        let
          val r = Hyperell.genus2Red (c, SOME (z 3))
        in
          Expect.eq IntInf.toString (lbl ^ " cond = 3^" ^ Int.toString expFp,
            IntInf.pow (z 3, expFp), fn () => #conductor r)
        end) liuP3Cases;

      (* Cartier-Manin charPoly / genus2CharPoly p > 150 *)
      List.app (fn (lbl, c, p, expCs) =>
        let
          val expPoly = intPoly expCs
        in
          Expect.eq (fn poly => IntPoly.toString ("T", poly)) (lbl ^ " charPoly", expPoly,
            fn () => Hyperell.charPoly (c, p));
          Expect.eq (fn poly => IntPoly.toString ("T", poly)) (lbl ^ " genus2CharPoly", expPoly,
            fn () => Hyperell.genus2CharPoly (c, p))
        end) cmCases;
      expectMathError ("err-charPoly-p2-nonintegral", MathError.Domain,
        fn () => Hyperell.charPoly (cNonInt2, z 2));

      (* Periods odd-degree close roots & genus 3 *)
      verifyPeriodsReg ("periods g=2 x^5+2x^3-x+5", curveC ([5, ~1, 0, 2, 0, 1], []), 2, 96, ~60);
      verifyPeriodsReg ("periods g=3 x^7+x+1", curveC ([1, 1, 0, 0, 0, 0, 0, 1], []), 3, 96, ~50);

      (* ratPoints deduplication & out-of-range roots: InfPlus + (-1,+-10) + (0,+-1) = 5 *)
      Expect.eq Int.toString ("ratPoints x^5-100x^3+1 H=3 unique count = 5", 5, fn () => List.length ptsOut);
      Expect.that ("ratPoints x^5-100x^3+1 all on curve",
        List.all (fn pt => Hyperell.isOnCurveCtx ratCtx (cOutRoots, pt)) ptsOut);
      Expect.that ("ratPoints x^5-100x^3+1 includes InfPlus",
        List.exists (fn pt => ptEqQ (pt, Hyperell.InfPlus)) ptsOut);
      Expect.that ("ratPoints x^5-100x^3+1 finds (-1, 10)",
        List.exists (fn pt => ptEqQ (pt, Hyperell.Affine (R.fromInt ~1, R.fromInt 10))) ptsOut);
      Expect.that ("ratPoints x^5-100x^3+1 finds (0, 1)",
        List.exists (fn pt => ptEqQ (pt, Hyperell.Affine (R.zero, R.one))) ptsOut);

      (* Security / DoS budget caps *)
      expectMathError ("err-ratPoints-budget", MathError.Budget,
        fn () => Hyperell.ratPoints (cOdd, z 1000001));
      expectMathError ("err-periods-budget", MathError.Budget,
        fn () => Hyperell.periods 5000 (curveC ([1, 1, 0, 0, 0, 1], [])));
      expectMathError ("err-padicFrobenius-prec-budget", MathError.Budget,
        fn () => Hyperell.padicFrobenius (cOdd, z 5, 201));
      expectMathError ("err-charPoly-prime-budget", MathError.Budget,
        fn () => Hyperell.charPoly (cOdd, z 2000003))
    end

  val tests =
    Test.describe "math/curve/hyperell"
      [Test.it "models-invariants-transforms" testModelsInvariantsTransforms,
       Test.it "liu-genus2-red" testLiuGenus2Red,
       Test.it "padic-frobenius-and-charpoly" testPadicAndCharPoly,
       Test.it "periods-ratpoints-auto-isisom" testPeriodsRatPointsAutoIsom,
       Test.it "errors-and-domain" testErrorsAndDomain,
       Test.it "audit-regressions-hyperell" testAuditRegressionsHyperell]
end

structure HyperellSuiteTestMain =
  Main (struct val name = "math/curve/hyperell" val tests = HyperellSuiteTest.tests end)
val () = HyperellSuiteTestMain.main ()
