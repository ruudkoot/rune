(* libraries: test/unit rational random math/algebra math/data math/nt math/poly math/padic math/linalg math/realinf math/nf math/curve *)
(* M23 black-box acceptance tests for lib/math/curve Part 1: Ell. *)

structure EllAlgFfTest =
struct
  structure R = Rational
  structure FF = FiniteField

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun qi (n : IntInf.int, d : IntInf.int) : R.t = R.make (n, d)

  fun intVec (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map z xs)

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (intVec cs)

  fun ratVec (xs : R.t list) : R.t vector = Vector.fromList xs

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  val ratCtx : R.t RingCtx.field_ctx = RingCtx.ratFieldCtx

  fun modelQInts (a1 : int, a2 : int, a3 : int, a4 : int, a6 : int) : R.t Ell.weierstrass =
    {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3, a4 = R.fromInt a4, a6 = R.fromInt a6}

  fun modelQRats (a1 : R.t, a2 : R.t, a3 : R.t, a4 : R.t, a6 : R.t) : R.t Ell.weierstrass =
    {a1 = a1, a2 = a2, a3 = a3, a4 = a4, a6 = a6}

  fun modelFfInts (f : FF.field, a1 : int, a2 : int, a3 : int, a4 : int, a6 : int) : FF.elt Ell.weierstrass =
    {a1 = FF.ofInt (f, z a1), a2 = FF.ofInt (f, z a2), a3 = FF.ofInt (f, z a3),
     a4 = FF.ofInt (f, z a4), a6 = FF.ofInt (f, z a6)}

  fun ptQ (x : int, y : int) : R.t Ell.point =
    Ell.Affine (R.fromInt x, R.fromInt y)

  fun ptFf (f : FF.field, x : int, y : int) : FF.elt Ell.point =
    Ell.Affine (FF.ofInt (f, z x), FF.ofInt (f, z y))

  fun ptEq (ctx : 'a RingCtx.field_ctx) (p : 'a Ell.point, p2 : 'a Ell.point) : bool =
    let
      val eq = #equal (#ring ctx)
    in
      case (p, p2) of
        (Ell.Inf, Ell.Inf) => true
      | (Ell.Affine (x1, y1), Ell.Affine (x2, y2)) => eq (x1, x2) andalso eq (y1, y2)
      | _ => false
    end

  fun weierEq (ctx : 'a RingCtx.field_ctx) (w1 : 'a Ell.weierstrass, w2 : 'a Ell.weierstrass) : bool =
    let
      val eq = #equal (#ring ctx)
    in
      eq (#a1 w1, #a1 w2) andalso eq (#a2 w1, #a2 w2) andalso
      eq (#a3 w1, #a3 w2) andalso eq (#a4 w1, #a4 w2) andalso eq (#a6 w1, #a6 w2)
    end

  fun changeEq (ctx : 'a RingCtx.field_ctx) (c1 : 'a Ell.change, c2 : 'a Ell.change) : bool =
    let
      val eq = #equal (#ring ctx)
    in
      eq (#u c1, #u c2) andalso eq (#r c1, #r c2) andalso
      eq (#s c1, #s c2) andalso eq (#t c1, #t c2)
    end

  fun polyFromRingList (ctx : 'a RingCtx.field_ctx, cs : 'a list) : 'a PolyCtx.poly =
    PolyCtx.normalize (#ring ctx) (Vector.fromList cs)

  fun polyEq (ctx : 'a RingCtx.field_ctx) (p1 : 'a PolyCtx.poly, p2 : 'a PolyCtx.poly) : bool =
    let
      val q1 = PolyCtx.normalize (#ring ctx) p1
      val q2 = PolyCtx.normalize (#ring ctx) p2
      val eq = #equal (#ring ctx)
    in
      Vector.length q1 = Vector.length q2 andalso
      ListPair.allEq eq (vecToList q1, vecToList q2)
    end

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
      else Expect.that (label ^ ": expected " ^ mathErrorKindStr expected ^ ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun expectAnyMathError (label : string, kinds : MathError.kind list, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if List.exists (fn k => k = kind) kinds then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun isqrtFloor (n : IntInf.int) : IntInf.int =
    if n <= z 0 then z 0
    else
      let
        fun go x =
          let
            val y = IntInf.quot (x + IntInf.quot (n, x), z 2)
          in
            if y >= x then x else go y
          end
      in
        go n
      end

  fun intPolyToStr (p : IntPoly.t) : string =
    let
      val cs = vecToList (IntPoly.toCoeffs p)
    in
      "[" ^ String.concatWith ", " (List.map IntInf.toString cs) ^ "]"
    end

  fun powIntInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then z 1
    else b * powIntInf (b, e - 1)

  (* Find an affine point on e / F_q by testing x = base + k * gen *)
  fun findAffinePointFf (f : FF.field, w : FF.elt Ell.weierstrass) : FF.elt Ell.point =
    let
      val ctx = FF.fieldCtx f
      val g = FF.gen f
      fun solveY (x : FF.elt) : FF.elt option =
        let
          (* y^2 + (a1*x + a3)*y - (x^3 + a2*x^2 + a4*x + a6) = 0 *)
          val a1 = #a1 w
          val a2 = #a2 w
          val a3 = #a3 w
          val a4 = #a4 w
          val a6 = #a6 w
          val x2 = FF.mul (f, x, x)
          val x3 = FF.mul (f, x2, x)
          val rhs = FF.add (f, FF.add (f, x3, FF.mul (f, a2, x2)),
                               FF.add (f, FF.mul (f, a4, x), a6))
          val b = FF.add (f, FF.mul (f, a1, x), a3)
        in
          if FF.prime f = z 2 then
            (* In char 2, solve y^2 + b*y + rhs = 0 via trace or brute/Frobenius *)
            let
              val deg = FF.degree f
              fun tryCand (k : int, cur : FF.elt) =
                if Ell.isOnCurveCtx ctx (w, Ell.Affine (x, cur)) then SOME cur
                else if k >= 64 then NONE
                else tryCand (k + 1, FF.add (f, FF.mul (f, cur, g), FF.one f))
            in
              if FF.isZero b then
                (* Every element in F_{2^r} has unique square root x^(2^{r-1}) *)
                let
                  fun fpow (v, 0) = v
                    | fpow (v, m) = fpow (FF.mul (f, v, v), m - 1)
                  val y0 = fpow (rhs, deg - 1)
                in
                  if Ell.isOnCurveCtx ctx (w, Ell.Affine (x, y0)) then SOME y0 else NONE
                end
              else
                (* Substitute y = b * z => z^2 + z = rhs / b^2; trace(rhs/b^2) = 0 => solve by half-trace if deg odd *)
                let
                  val b2 = FF.mul (f, b, b)
                  val c = FF.divF (f, rhs, b2)
                in
                  if deg mod 2 = 1 then
                    let
                      fun halfTrace (i, acc, cur) =
                        if i >= deg then acc
                        else
                          let
                            val nextAcc = if i mod 2 = 0 then FF.add (f, acc, cur) else acc
                            val sq = FF.mul (f, cur, cur)
                          in
                            halfTrace (i + 1, nextAcc, sq)
                          end
                      val z0 = halfTrace (0, FF.zero f, c)
                      val y0 = FF.mul (f, b, z0)
                    in
                      if Ell.isOnCurveCtx ctx (w, Ell.Affine (x, y0)) then SOME y0 else NONE
                    end
                  else tryCand (0, FF.zero f)
                end
            end
          else
            let
              val two = FF.ofInt (f, z 2)
              val four = FF.ofInt (f, z 4)
              val disc = FF.add (f, FF.mul (f, b, b), FF.mul (f, four, rhs))
            in
              case FF.sqrtOpt (f, disc) of
                NONE => NONE
              | SOME s => SOME (FF.divF (f, FF.sub (f, s, b), two))
            end
        end
      fun search (k : int, curX : FF.elt) =
        if k > 200 then Ell.Inf
        else
          case solveY curX of
            SOME y => Ell.Affine (curX, y)
          | NONE => search (k + 1, FF.add (f, curX, FF.add (f, g, FF.one f)))
    in
      search (0, FF.zero f)
    end

  (* Resolve seadata config if /usr/share/pari/seadata exists *)
  val pariDataDir : string = "/usr/share/pari"
  val seaCfgWithData : MathData.config = {dataDir = SOME pariDataDir, budget = MathBudget.default}
  val seaHookWithData : Ell.sea_hook option = SOME (MathTables.seaHook seaCfgWithData)
  val seaHookFallback : Ell.sea_hook option = NONE

  (* ======================================================================== *)
  (* 1. Generic FieldCtx arithmetic, isogenies, and Weil pairing              *)
  (* ======================================================================== *)

  fun testGenericFieldCtx () =
    let
      (* 11a1 over Q: [0, -1, 1, -10, -20] *)
      val w11 = modelQInts (0, ~1, 1, ~10, ~20)
      val inv11 = Ell.invariantsCtx ratCtx w11
      val p5 = ptQ (5, 5)
      val p16 = ptQ (16, ~61)
      val idCh : R.t Ell.change = {u = R.one, r = R.zero, s = R.zero, t = R.zero}
      val ch1 : R.t Ell.change = {u = R.fromInt 2, r = R.fromInt 1, s = R.fromInt ~1, t = R.fromInt 3}
      val ch2 : R.t Ell.change = {u = q (3, 2), r = q (~1, 4), s = q (1, 2), t = q (5, 3)}
      val ch1Inv = Ell.changeInvertCtx ratCtx ch1
      val chComp = Ell.changeComposeCtx ratCtx (ch1, ch2)
      val w11Ch1 = Ell.changeCurveCtx ratCtx (w11, ch1)
      val w11ChComp = Ell.changeCurveCtx ratCtx (w11, chComp)
      val w11ChSeq = Ell.changeCurveCtx ratCtx (w11Ch1, ch2)
      val p5Ch1 = Ell.changePointCtx ratCtx (p5, ch1)
      val p16Ch1 = Ell.changePointCtx ratCtx (p16, ch1)

      (* 11a1 division polynomials (PARI verified) *)
      val dp1 = Ell.divPolCtx ratCtx (w11, 1)
      val dp2 = Ell.divPolCtx ratCtx (w11, 2)
      val dp3 = Ell.divPolCtx ratCtx (w11, 3)
      val dp5 = Ell.divPolCtx ratCtx (w11, 5)
      val expDp2 = polyFromRingList (ratCtx, List.map R.fromInt [~79, ~40, ~4, 4])
      val expDp3 = polyFromRingList (ratCtx, List.map R.fromInt [~21, ~237, ~60, ~4, 3])
      val expDp5 = polyFromRingList (ratCtx,
        List.map R.fromInt [~36319600, ~45811705, ~20139775, 7328555, 6603415, 1460614, 59145, 54960, 12015, ~6705, ~604, ~20, 5])
      val (phi3, psi3Sq) = Ell.xnCtx ratCtx (w11, 3)
      val x5 = R.fromInt 5
      val mul3P5 = Ell.mulCtx ratCtx (w11, p5, z 3)
      val evalPhi3 = PolyCtx.eval (#ring ratCtx) (phi3, x5)
      val evalPsi3Sq = PolyCtx.eval (#ring ratCtx) (psi3Sq, x5)

      (* fromJCtx checks over Q and F_17 *)
      val wJ0 = Ell.fromJCtx ratCtx R.zero
      val wJ1728 = Ell.fromJCtx ratCtx (R.fromInt 1728)
      val wJ3375 = Ell.fromJCtx ratCtx (R.fromInt ~3375)
      val f17 = FF.init (z 17, 1)
      val ctx17 = FF.fieldCtx f17
      val w17J0 = Ell.fromJCtx ctx17 (FF.zero f17)
      val w17J1728 = Ell.fromJCtx ctx17 (FF.ofInt (f17, z 1728))
      val w17J5 = Ell.fromJCtx ctx17 (FF.ofInt (f17, z 5))

      (* 11a1 5-isogeny via Velu: kernel (x - 5)(x - 16) = x^2 - 21x + 80 *)
      val ker5 = polyFromRingList (ratCtx, List.map R.fromInt [80, ~21, 1])
      val iso5 = Ell.isogenyCtx ratCtx (w11, ker5)
      val iso5Target = #target iso5
      val invTarget5 = Ell.invariantsCtx ratCtx iso5Target

      (* 14a1: [1, 0, 1, 4, -6], 6-torsion gen (9, 23), 2-torsion [3]P, 3-torsion [2]P *)
      val w14 = modelQInts (1, 0, 1, 4, ~6)
      val p14 = ptQ (9, 23)
      val p14Order2 = Ell.mulCtx ratCtx (w14, p14, z 3)
      val p14Order3 = Ell.mulCtx ratCtx (w14, p14, z 2)
      val (x2T, x3T) =
        case (p14Order2, p14Order3) of
          (Ell.Affine (x2, _), Ell.Affine (x3, _)) => (x2, x3)
        | _ => (R.zero, R.zero)
      val ker2 = polyFromRingList (ratCtx, [R.~ x2T, R.one])
      val ker3 = polyFromRingList (ratCtx, [R.~ x3T, R.one])
      val iso2 = Ell.isogenyCtx ratCtx (w14, ker2)
      val iso3 = Ell.isogenyCtx ratCtx (w14, ker3)

      (* F_8 2-isogeny and mixed 6-isogeny regressions *)
      val f8 = FF.fromPoly (z 2, intVec [1, 1, 0, 1]) (* t^3 + t + 1 *)
      val ctx8 = FF.fieldCtx f8
      val t8 = FF.gen f8
      val t8Sq = FF.mul (f8, t8, t8)
      val w8a : FF.elt Ell.weierstrass = {
        a1 = FF.one f8, a2 = t8, a3 = FF.zero f8, a4 = FF.zero f8, a6 = t8
      }
      val expW8aTarget : FF.elt Ell.weierstrass = {
        a1 = FF.one f8, a2 = t8, a3 = FF.zero f8,
        a4 = FF.add (f8, t8Sq, t8), a6 = t8Sq
      }
      val w8b : FF.elt Ell.weierstrass = {
        a1 = FF.one f8, a2 = t8, a3 = FF.zero f8, a4 = FF.one f8, a6 = FF.zero f8
      }
      val expW8bTarget : FF.elt Ell.weierstrass = {
        a1 = FF.one f8, a2 = t8, a3 = FF.zero f8, a4 = FF.zero f8, a6 = FF.one f8
      }
      val kerX8 = polyFromRingList (ctx8, [FF.zero f8, FF.one f8])
      val iso8a2 = Ell.isogenyCtx ctx8 (w8a, kerX8)
      val iso8b2 = Ell.isogenyCtx ctx8 (w8b, kerX8)
      val p8Ker = Ell.Affine (FF.zero f8, FF.add (f8, t8Sq, t8))
      val p8a = Ell.Affine (t8Sq, FF.zero f8)
      val p8a2 = Ell.Affine (FF.add (f8, t8Sq, FF.one f8), FF.add (f8, t8, FF.one f8))
      val p8bKer = Ell.Affine (FF.zero f8, FF.zero f8)
      val p8b = Ell.Affine (FF.one f8, t8Sq)

      (* Mixed 6-isogeny over F_8' = F_2[t]/(t^3 + t^2 + 1) and extension F_64 *)
      val f8p = FF.fromPoly (z 2, intVec [1, 0, 1, 1]) (* t^3 + t^2 + 1 *)
      val ctx8p = FF.fieldCtx f8p
      val t8p = FF.gen f8p
      val t8pSq = FF.mul (f8p, t8p, t8p)
      val w8p : FF.elt Ell.weierstrass = {
        a1 = FF.one f8p, a2 = t8p, a3 = FF.zero f8p, a4 = FF.zero f8p, a6 = t8p
      }
      val x0_8p = FF.zero f8p
      val x1_8p = t8p
      val x2_8p = FF.add (f8p, t8pSq, FF.one f8p)
      val ker6_8p = PolyCtx.mul (#ring ctx8p) (
        polyFromRingList (ctx8p, [x0_8p, FF.one f8p]),
        PolyCtx.mul (#ring ctx8p) (
          polyFromRingList (ctx8p, [FF.neg (f8p, x1_8p), FF.one f8p]),
          polyFromRingList (ctx8p, [FF.neg (f8p, x2_8p), FF.one f8p])))
      val iso6_8p = Ell.isogenyCtx ctx8p (w8p, ker6_8p)
      val (f64, emb8to64) = FF.extend (f8p, Vector.fromList [FF.one f8p, FF.one f8p, FF.one f8p])
      val ctx64 = FF.fieldCtx f64
      val t64 = FF.applyMap (emb8to64, t8p)
      val t64Sq = FF.mul (f64, t64, t64)
      val w64 : FF.elt Ell.weierstrass = {
        a1 = FF.one f64, a2 = t64, a3 = FF.zero f64, a4 = FF.zero f64, a6 = t64
      }
      val ker6_64 = PolyCtx.mul (#ring ctx64) (
        polyFromRingList (ctx64, [FF.zero f64, FF.one f64]),
        PolyCtx.mul (#ring ctx64) (
          polyFromRingList (ctx64, [FF.neg (f64, t64), FF.one f64]),
          polyFromRingList (ctx64, [FF.neg (f64, FF.add (f64, t64Sq, FF.one f64)), FF.one f64])))
      val iso6_64 = Ell.isogenyCtx ctx64 (w64, ker6_64)
      val p64a = findAffinePointFf (f64, w64)
      val p64b = Ell.mulCtx ctx64 (w64, p64a, z 5)

      (* Weil pairing over F_31 on y^2 = x^3 + x + 11, E[3] = (Z/3Z)^2 *)
      val f31 = FF.init (z 31, 1)
      val ctx31 = FF.fieldCtx f31
      val w31 = modelFfInts (f31, 0, 0, 0, 1, 11)
      val wpP = ptFf (f31, 13, 19)
      val wpQ = ptFf (f31, 24, 8)
      val wp2P = Ell.mulCtx ctx31 (w31, wpP, z 2)
      val wp2Q = Ell.mulCtx ctx31 (w31, wpQ, z 2)
      val wpPQ = Ell.addCtx ctx31 (w31, wpP, wpQ)
      val ePQ = Ell.weilPairingCtx ctx31 (w31, wpP, wpQ, z 3)
      val eQP = Ell.weilPairingCtx ctx31 (w31, wpQ, wpP, z 3)
      val ePP = Ell.weilPairingCtx ctx31 (w31, wpP, wpP, z 3)
      val e2PQ = Ell.weilPairingCtx ctx31 (w31, wp2P, wpQ, z 3)
      val eP2Q = Ell.weilPairingCtx ctx31 (w31, wpP, wp2Q, z 3)
      val ePQQ = Ell.weilPairingCtx ctx31 (w31, wpPQ, wpQ, z 3)
    in
      (* invariantsCtx *)
      Expect.eq R.toString ("11a1.b2", R.fromInt ~4, fn () => #b2 inv11);
      Expect.eq R.toString ("11a1.b4", R.fromInt ~20, fn () => #b4 inv11);
      Expect.eq R.toString ("11a1.b6", R.fromInt ~79, fn () => #b6 inv11);
      Expect.eq R.toString ("11a1.b8", R.fromInt ~21, fn () => #b8 inv11);
      Expect.eq R.toString ("11a1.c4", R.fromInt 496, fn () => #c4 inv11);
      Expect.eq R.toString ("11a1.c6", R.fromInt 20008, fn () => #c6 inv11);
      Expect.eq R.toString ("11a1.disc", R.fromInt ~161051, fn () => #disc inv11);
      Expect.eq R.toString ("11a1.j", q (~122023936, 161051), fn () => #j inv11);

      (* fromJCtx *)
      Expect.eq R.toString ("fromJ(0).j", R.zero, fn () => #j (Ell.invariantsCtx ratCtx wJ0));
      Expect.eq R.toString ("fromJ(1728).j", R.fromInt 1728, fn () => #j (Ell.invariantsCtx ratCtx wJ1728));
      Expect.eq R.toString ("fromJ(-3375).j", R.fromInt ~3375, fn () => #j (Ell.invariantsCtx ratCtx wJ3375));
      Expect.that ("fromJ(0)/F17", FF.isZero (#j (Ell.invariantsCtx ctx17 w17J0)));
      Expect.that ("fromJ(1728)/F17", #j (Ell.invariantsCtx ctx17 w17J1728) = FF.ofInt (f17, z 1728));
      Expect.that ("fromJ(5)/F17", #j (Ell.invariantsCtx ctx17 w17J5) = FF.ofInt (f17, z 5));

      (* Group law over Q *)
      Expect.that ("onCurve Inf", Ell.isOnCurveCtx ratCtx (w11, Ell.Inf));
      Expect.that ("onCurve (5,5)", Ell.isOnCurveCtx ratCtx (w11, p5));
      Expect.that ("onCurve (16,-61)", Ell.isOnCurveCtx ratCtx (w11, p16));
      Expect.that ("offCurve (5,6)", not (Ell.isOnCurveCtx ratCtx (w11, ptQ (5, 6))));
      Expect.that ("P + Inf = P", ptEq ratCtx (Ell.addCtx ratCtx (w11, p5, Ell.Inf), p5));
      Expect.that ("Inf + P = P", ptEq ratCtx (Ell.addCtx ratCtx (w11, Ell.Inf, p5), p5));
      Expect.that ("P + (-P) = Inf", ptEq ratCtx (Ell.addCtx ratCtx (w11, p5, Ell.negCtx ratCtx (w11, p5)), Ell.Inf));
      Expect.that ("P - P = Inf", ptEq ratCtx (Ell.subCtx ratCtx (w11, p5, p5), Ell.Inf));
      Expect.that ("[2](5,5) = (16,-61)", ptEq ratCtx (Ell.addCtx ratCtx (w11, p5, p5), p16));
      Expect.that ("[3](5,5) = (16,60)", ptEq ratCtx (Ell.mulCtx ratCtx (w11, p5, z 3), ptQ (16, 60)));
      Expect.that ("[4](5,5) = (5,-6)", ptEq ratCtx (Ell.mulCtx ratCtx (w11, p5, z 4), ptQ (5, ~6)));
      Expect.that ("[5](5,5) = Inf", ptEq ratCtx (Ell.mulCtx ratCtx (w11, p5, z 5), Ell.Inf));
      Expect.that ("[-1](5,5) = (5,-6)", ptEq ratCtx (Ell.mulCtx ratCtx (w11, p5, z ~1), ptQ (5, ~6)));
      Expect.that ("[-3](5,5) = [2](5,5)", ptEq ratCtx (Ell.mulCtx ratCtx (w11, p5, z ~3), p16));
      Expect.that ("[0](5,5) = Inf", ptEq ratCtx (Ell.mulCtx ratCtx (w11, p5, z 0), Ell.Inf));

      (* Change of coordinates *)
      Expect.that ("changeCompose(c, inv(c)) = id",
        changeEq ratCtx (Ell.changeComposeCtx ratCtx (ch1, ch1Inv), idCh));
      Expect.that ("changeCompose(inv(c), c) = id",
        changeEq ratCtx (Ell.changeComposeCtx ratCtx (ch1Inv, ch1), idCh));
      Expect.that ("changeCurve compose",
        weierEq ratCtx (w11ChComp, w11ChSeq));
      Expect.that ("changePoint on changed curve",
        Ell.isOnCurveCtx ratCtx (w11Ch1, p5Ch1));
      Expect.that ("changePointInv roundtrip",
        ptEq ratCtx (Ell.changePointInvCtx ratCtx (p5Ch1, ch1), p5));
      Expect.that ("changePoint commutes with add",
        ptEq ratCtx (Ell.addCtx ratCtx (w11Ch1, p5Ch1, p16Ch1),
                     Ell.changePointCtx ratCtx (Ell.addCtx ratCtx (w11, p5, p16), ch1)));
      Expect.eq R.toString ("changed j preserved", #j inv11, fn () => #j (Ell.invariantsCtx ratCtx w11Ch1));

      (* Division polynomials and ellxn *)
      Expect.that ("divPol 1", polyEq ratCtx (dp1, polyFromRingList (ratCtx, [R.one])));
      Expect.that ("divPol 2", polyEq ratCtx (dp2, expDp2));
      Expect.that ("divPol 3", polyEq ratCtx (dp3, expDp3));
      Expect.that ("divPol 5", polyEq ratCtx (dp5, expDp5));
      Expect.eq R.toString ("psi_5(5) = 0", R.zero, fn () => PolyCtx.eval (#ring ratCtx) (dp5, x5));
      Expect.that ("xn(3) matches x([3](5,5))",
        case mul3P5 of
          Ell.Affine (x3m, _) => R./ (evalPhi3, evalPsi3Sq) = x3m
        | Ell.Inf => false);

      (* Velu isogenies *)
      Expect.eq Int.toString ("11a1 5-iso degree", 5, fn () => #degree iso5);
      Expect.eq R.toString ("11a1 5-iso target j", qi (z ~52893159101157376, z 11), fn () => #j invTarget5);
      Expect.that ("11a1 5-iso kernel p5 -> Inf",
        ptEq ratCtx (Ell.isogenyApplyCtx ratCtx (iso5, p5), Ell.Inf));
      Expect.that ("11a1 5-iso kernel p16 -> Inf",
        ptEq ratCtx (Ell.isogenyApplyCtx ratCtx (iso5, p16), Ell.Inf));
      Expect.eq Int.toString ("14a1 2-iso degree", 2, fn () => #degree iso2);
      Expect.eq Int.toString ("14a1 3-iso degree", 3, fn () => #degree iso3);
      Expect.that ("14a1 2-iso ker -> Inf",
        ptEq ratCtx (Ell.isogenyApplyCtx ratCtx (iso2, p14Order2), Ell.Inf));
      Expect.that ("14a1 2-iso(P) on target",
        Ell.isOnCurveCtx ratCtx (#target iso2, Ell.isogenyApplyCtx ratCtx (iso2, p14)));
      Expect.that ("14a1 2-iso homomorphism",
        ptEq ratCtx (
          Ell.isogenyApplyCtx ratCtx (iso2, Ell.addCtx ratCtx (w14, p14, p14Order3)),
          Ell.addCtx ratCtx (#target iso2,
            Ell.isogenyApplyCtx ratCtx (iso2, p14),
            Ell.isogenyApplyCtx ratCtx (iso2, p14Order3))));
      Expect.that ("14a1 3-iso(P) has order 2 on target",
        let
          val img = Ell.isogenyApplyCtx ratCtx (iso3, p14)
        in
          not (ptEq ratCtx (img, Ell.Inf)) andalso
          ptEq ratCtx (Ell.mulCtx ratCtx (#target iso3, img, z 2), Ell.Inf)
        end);
      (* Check mapX consistency with isogenyApplyCtx *)
      Expect.that ("14a1 2-iso mapX eval matches apply",
        case (Ell.isogenyApplyCtx ratCtx (iso2, p14), p14) of
          (Ell.Affine (xImg, _), Ell.Affine (xIn, _)) =>
            RatFunc.eval ratCtx (#mapX iso2, xIn) = xImg
        | _ => false);

      (* F_8 2-isogenies and mixed 6-isogeny regressions *)
      Expect.eq Int.toString ("F_8 w8a 2-iso degree", 2, fn () => #degree iso8a2);
      Expect.that ("F_8 w8a 2-iso target", weierEq ctx8 (#target iso8a2, expW8aTarget));
      Expect.that ("F_8 w8a 2-iso ker -> Inf",
        ptEq ctx8 (Ell.isogenyApplyCtx ctx8 (iso8a2, p8Ker), Ell.Inf));
      Expect.that ("F_8 w8a p8a on curve", Ell.isOnCurveCtx ctx8 (w8a, p8a));
      Expect.that ("F_8 w8a p8a2 on curve", Ell.isOnCurveCtx ctx8 (w8a, p8a2));
      Expect.that ("F_8 w8a 2-iso(P) on target",
        Ell.isOnCurveCtx ctx8 (#target iso8a2, Ell.isogenyApplyCtx ctx8 (iso8a2, p8a)));
      Expect.that ("F_8 w8a 2-iso homomorphism",
        ptEq ctx8 (
          Ell.isogenyApplyCtx ctx8 (iso8a2, Ell.addCtx ctx8 (w8a, p8a, p8a2)),
          Ell.addCtx ctx8 (#target iso8a2,
            Ell.isogenyApplyCtx ctx8 (iso8a2, p8a),
            Ell.isogenyApplyCtx ctx8 (iso8a2, p8a2))));
      Expect.eq Int.toString ("F_8 w8b 2-iso degree", 2, fn () => #degree iso8b2);
      Expect.that ("F_8 w8b 2-iso target", weierEq ctx8 (#target iso8b2, expW8bTarget));
      Expect.that ("F_8 w8b 2-iso ker -> Inf",
        ptEq ctx8 (Ell.isogenyApplyCtx ctx8 (iso8b2, p8bKer), Ell.Inf));
      Expect.that ("F_8 w8b p8b on curve", Ell.isOnCurveCtx ctx8 (w8b, p8b));
      Expect.that ("F_8 w8b 2-iso(P) on target",
        Ell.isOnCurveCtx ctx8 (#target iso8b2, Ell.isogenyApplyCtx ctx8 (iso8b2, p8b)));
      Expect.eq Int.toString ("F_8' mixed 6-iso degree", 6, fn () => #degree iso6_8p);
      Expect.that ("F_8' mixed 6-iso target", weierEq ctx8p (#target iso6_8p, w8p));
      Expect.that ("F_8' mixed 6-iso ker2 -> Inf",
        ptEq ctx8p (Ell.isogenyApplyCtx ctx8p (iso6_8p, Ell.Affine (FF.zero f8p, FF.add (f8p, FF.add (f8p, t8pSq, t8p), FF.one f8p))), Ell.Inf));
      Expect.that ("F_8' mixed 6-iso ker3 -> Inf",
        ptEq ctx8p (Ell.isogenyApplyCtx ctx8p (iso6_8p, Ell.Affine (t8p, t8pSq)), Ell.Inf));
      Expect.that ("F_8' mixed 6-iso ker6 -> Inf",
        ptEq ctx8p (Ell.isogenyApplyCtx ctx8p (iso6_8p, Ell.Affine (x2_8p, FF.add (f8p, t8p, FF.one f8p))), Ell.Inf));
      Expect.that ("F_64 mixed 6-iso p64a on target",
        Ell.isOnCurveCtx ctx64 (#target iso6_64, Ell.isogenyApplyCtx ctx64 (iso6_64, p64a)));
      Expect.that ("F_64 mixed 6-iso homomorphism",
        ptEq ctx64 (
          Ell.isogenyApplyCtx ctx64 (iso6_64, Ell.addCtx ctx64 (w64, p64a, p64b)),
          Ell.addCtx ctx64 (#target iso6_64,
            Ell.isogenyApplyCtx ctx64 (iso6_64, p64a),
            Ell.isogenyApplyCtx ctx64 (iso6_64, p64b))));

      (* Weil pairing laws over F_31 *)
      Expect.that ("weil order(P)=3", ptEq ctx31 (Ell.mulCtx ctx31 (w31, wpP, z 3), Ell.Inf));
      Expect.that ("weil order(Q)=3", ptEq ctx31 (Ell.mulCtx ctx31 (w31, wpQ, z 3), Ell.Inf));
      Expect.that ("weil alternation e(P,P)=1", ePP = FF.one f31);
      Expect.that ("weil antisymmetry e(P,Q)*e(Q,P)=1", FF.mul (f31, ePQ, eQP) = FF.one f31);
      Expect.that ("weil 3rd root of unity", FF.pow (f31, ePQ, z 3) = FF.one f31);
      Expect.that ("weil non-degenerate", not (ePQ = FF.one f31));
      Expect.that ("weil bilinear left: e(2P,Q)=e(P,Q)^2", e2PQ = FF.mul (f31, ePQ, ePQ));
      Expect.that ("weil bilinear right: e(P,2Q)=e(P,Q)^2", eP2Q = FF.mul (f31, ePQ, ePQ));
      Expect.that ("weil bilinear add: e(P+Q,Q)=e(P,Q)*e(Q,Q)", ePQQ = ePQ);
      Expect.that ("weil PARI value (25 or 25^-1=5)",
        ePQ = FF.ofInt (f31, z 25) orelse ePQ = FF.ofInt (f31, z 5))
    end

  (* ======================================================================== *)
  (* 2. Elliptic curves over Q: reduction, models, twists, rootNo, tors, ap   *)
  (* ======================================================================== *)

  fun testCurvesOverQReduction () =
    let
      (* All Kodaira fiber types verified against GP elllocalred *)
      val kodairaCases : (string * (int * int * int * int * int) * int * int * string * int) list = [
        ("I0_11a1_p2",     (0, ~1, 1, ~10, ~20),     2,  0, "I0",   1),
        ("I1_11a3_p11",    (0, ~1, 1, ~7820, ~263580), 11, 1, "I1",  1),
        ("I5_11a1_p11",    (0, ~1, 1, ~10, ~20),     11, 1, "I5",   5),
        ("I6_14a1_p2",     (1, 0, 1, 4, ~6),         2,  1, "I6",   2),
        ("II_p5",          (0, 0, 0, 5, 5),          5,  2, "II",   1),
        ("II_p2",          (0, 0, 0, 2, 2),          2,  6, "II",   1),
        ("III_p5",         (0, 0, 0, 5, 25),         5,  2, "III",  2),
        ("III_p2",         (0, 0, 0, 2, 4),          2,  7, "III",  2),
        ("IV_p5",          (0, 0, 0, 25, 25),        5,  2, "IV",   3),
        ("IV_p3",          (0, 0, 0, 9, 9),          3,  4, "IV",   3),
        ("I*0_p5",         (0, 0, 0, 25, 0),         5,  2, "I*0",  4),
        ("I*0_p3",         (0, 0, 0, 9, 0),          3,  2, "I*0",  2),
        ("I*1_p5",         (0, 5, 0, 0, 625),        5,  2, "I*1",  4),
        ("I*1_24a1_p2",    (0, ~1, 0, ~4, 4),        2,  3, "I*1",  4),
        ("I*2_p5",         (0, 5, 0, 0, 3125),       5,  2, "I*2",  4),
        ("I*3_32a1_p2",    (0, 0, 0, 4, 0),          2,  5, "I*3",  4),
        ("IV*_p5",         (0, 0, 0, 625, 625),      5,  2, "IV*",  3),
        ("IV*_p3",         (0, 0, 0, 0, 81),         3,  5, "IV*",  3),
        ("III*_p5",        (0, 0, 0, 125, 625),      5,  2, "IV*",  3),
        ("III*_p2",        (0, 0, 0, 8, 16),         2,  5, "III*", 2),
        ("II*_p5",         (0, 0, 0, 625, 3125),     5,  2, "II*",  1),
        ("II*_p2",         (0, 0, 0, 16, 32),        2,  6, "II*",  1)
      ]
      (* Note: for (0,0,0,125,625) at p=5, v(c4)=3, v(c6)=4? Wait: a4=125 (v=3), a6=625 (v=4), delta=-16(4*125^3+27*625^2) => v(delta)=8! So III* at p=5 needs v(a4)=3, v(a6)>=5: e.g. (0,0,0,125,0)! *)
      val eIIIstar5 = Ell.initQ {model = modelQInts (0, 0, 0, 125, 0), prec = 128}
      val lrIIIstar5 = Ell.localRed (eIIIstar5, z 5)

      (* Global reduction, minimal model, integral model, minimal twist, rootNo across landmark curves *)
      (* (label, coeffs, conductor, tamagawaProd, minDiscAbs, minTwist, globalRootNo, [(p, wp)]) *)
      val globalCases : (string * (int * int * int * int * int) * int * int * int * int * int * (int * int) list) list = [
        ("11a1",  (0, ~1, 1, ~10, ~20), 11,  5, 161051,  1,  1, [(11, ~1)]),
        ("14a1",  (1, 0, 1, 4, ~6),     14,  6,  21952,  1,  1, [(2, 1), (7, ~1)]),
        ("15a1",  (1, 1, 1, ~10, ~10),  15,  8,  50625,  1,  1, [(3, 1), (5, ~1)]),
        ("17a1",  (1, ~1, 1, ~1, ~14),  17,  4,  83521,  1,  1, [(17, ~1)]),
        ("20a1",  (0, 1, 0, 4, 4),      20,  6,   6400,  1,  1, [(2, ~1), (5, 1)]),
        ("24a1",  (0, ~1, 0, ~4, 4),    24,  8,   2304,  1,  1, [(2, ~1), (3, 1)]),
        ("27a1",  (0, 0, 1, 0, ~7),     27,  3,  19683,  1,  1, [(3, ~1)]),
        ("32a1",  (0, 0, 0, 4, 0),      32,  4,   4096,  1,  1, [(2, ~1)]),
        ("36a1",  (0, 0, 0, 0, 1),      36,  6,    432,  1,  1, [(2, ~1), (3, 1)]),
        ("37a1",  (0, 0, 1, ~1, 0),     37,  1,     37,  1, ~1, [(37, 1)]),
        ("50a1",  (1, 0, 1, ~1, ~2),    50,  3,   1250,  1,  1, [(2, 1), (5, ~1)]),
        ("389a1", (0, 1, 1, ~2, 0),    389,  1,    389,  1,  1, [(389, ~1)])
      ]

      (* Non-minimal / non-integral model of 11a1 via u=1/6, r=1/2, s=1/3, t=1/5 *)
      val w11 = modelQInts (0, ~1, 1, ~10, ~20)
      val nonMinCh : R.t Ell.change = {u = q (1, 6), r = q (1, 2), s = q (1, 3), t = q (1, 5)}
      val w11NonMin = Ell.changeCurveCtx ratCtx (w11, nonMinCh)
      val e11NonMin = Ell.initQ {model = w11NonMin, prec = 128}
      val (e11Int, _) = Ell.integralModel e11NonMin
      val m11Int = Ell.modelQ e11Int
      val (e11Min, minCh) = Ell.minimalModel e11NonMin
      val inv11Min = Ell.invariantsCtx ratCtx (Ell.modelQ e11Min)

      (* Quadratic twist of 11a1 by D = -3 (or 5): disc scales by D^6 for odd D *)
      val e11 = Ell.initQ {model = w11, prec = 128}
      val e11Tw5 = Ell.twist (e11, z 5)
      val inv11Tw5 = Ell.invariantsCtx ratCtx (Ell.modelQ e11Tw5)
      val e11TwM3 = Ell.twist (e11, z ~3)
      val grTwM3 = Ell.globalRed e11TwM3

      (* fromEqn: quartic and cubic *)
      (* y^2 = x^4 + 2x^2 + 3x + 1 -> j = 1048576/117 *)
      val wQuartic = Ell.fromEqn (Vector.fromList (List.map R.fromInt [1, 3, 2, 0, 1]), NONE)
      val invQuartic = Ell.invariantsCtx ratCtx wQuartic
      (* Quartic with base point (0, 1) on y^2 = x^4 + 2x^2 + 3x + 1 *)
      val wQuarticPt = Ell.fromEqn (Vector.fromList (List.map R.fromInt [1, 3, 2, 0, 1]), SOME (R.zero, R.one))
      val invQuarticPt = Ell.invariantsCtx ratCtx wQuarticPt
      (* Cubic x^3 + y^3 - 9 = 0 with base point (1, 2): c00=-9, c30=1, c03=1 -> j = 0 *)
      val wCubic1 = Ell.fromEqn (
        Vector.fromList (List.map R.fromInt [~9, 0, 0, 0, 0, 0, 1, 0, 0, 1]),
        SOME (R.fromInt 1, R.fromInt 2))
      val invCubic1 = Ell.invariantsCtx ratCtx wCubic1
      (* General cubic x^3 + 2 y^3 + 3 x y + 5 x - 7 y + 1 = 0 -> j = 2134788885/1519366 *)
      val wCubic2 = Ell.fromEqn (
        Vector.fromList (List.map R.fromInt [1, 5, ~7, 0, 3, 0, 1, 0, 0, 2]),
        NONE)
      val invCubic2 = Ell.invariantsCtx ratCtx wCubic2
    in
      List.app (fn (lbl, (a1, a2, a3, a4, a6), p, expCond, expKod, expTam) =>
        let
          val e = Ell.initQ {model = modelQInts (a1, a2, a3, a4, a6), prec = 128}
          val lr = Ell.localRed (e, z p)
        in
          Expect.eq Int.toString (lbl ^ ".condExp", expCond, fn () => #condExp lr);
          Expect.eq (fn s => s) (lbl ^ ".kodaira", expKod, fn () => #kodairaCode lr);
          Expect.eq Int.toString (lbl ^ ".tamagawa", expTam, fn () => #tamagawa lr)
        end) kodairaCases;

      Expect.eq Int.toString ("III*_p5.condExp", 2, fn () => #condExp lrIIIstar5);
      Expect.eq (fn s => s) ("III*_p5.kodaira", "III*", fn () => #kodairaCode lrIIIstar5);
      Expect.eq Int.toString ("III*_p5.tamagawa", 2, fn () => #tamagawa lrIIIstar5);

      List.app (fn (lbl, (a1, a2, a3, a4, a6), expN, expTam, expMinDisc, expMinTwist, expW, localWs) =>
        let
          val e = Ell.initQ {model = modelQInts (a1, a2, a3, a4, a6), prec = 128}
          val gr = Ell.globalRed e
          val md = Ell.minimalDisc e
          val mt = Ell.minimalTwist e
          val prodWp = List.foldl (fn ((_, wp), acc) => wp * acc) 1 localWs
        in
          Expect.eq IntInf.toString (lbl ^ ".conductor", z expN, fn () => #conductor gr);
          Expect.eq IntInf.toString (lbl ^ ".tamagawaProd", z expTam, fn () => #tamagawaProd gr);
          Expect.eq IntInf.toString (lbl ^ ".tamagawa(NONE)", z expTam, fn () => Ell.tamagawa (e, NONE));
          Expect.eq IntInf.toString (lbl ^ ".abs(minDisc)", z expMinDisc, fn () => IntInf.abs md);
          Expect.eq IntInf.toString (lbl ^ ".minTwist", z expMinTwist, fn () => mt);
          Expect.eq Int.toString (lbl ^ ".rootNo(NONE)", expW, fn () => Ell.rootNo (e, NONE));
          Expect.eq Int.toString (lbl ^ ".rootNo(-prod W_p)", ~prodWp, fn () => Ell.rootNo (e, NONE));
          List.app (fn (p, wp) =>
            Expect.eq Int.toString (lbl ^ ".rootNo(" ^ Int.toString p ^ ")", wp,
              fn () => Ell.rootNo (e, SOME (z p)))) localWs;
          (* Good prime rootNo is always 1 *)
          if expN mod 101 <> 0 then
            Expect.eq Int.toString (lbl ^ ".rootNo(101)=1", 1, fn () => Ell.rootNo (e, SOME (z 101)))
          else ()
        end) globalCases;

      (* rootNo regressions at p=2 and p=3 *)
      let
        val e27_27 = Ell.initQ {model = modelQInts (0, 0, 0, 27, 27), prec = 128}
        val e576a1 = Ell.initQ {model = modelQInts (0, 0, 0, ~3, 6), prec = 128}
      in
        Expect.eq Int.toString ("[0,0,0,27,27].rootNo(3)", 1, fn () => Ell.rootNo (e27_27, SOME (z 3)));
        Expect.eq Int.toString ("[0,0,0,27,27].rootNo(NONE)", 1, fn () => Ell.rootNo (e27_27, NONE));
        Expect.eq Int.toString ("576a1.rootNo(2)", 1, fn () => Ell.rootNo (e576a1, SOME (z 2)));
        Expect.eq Int.toString ("576a1.rootNo(3)", 1, fn () => Ell.rootNo (e576a1, SOME (z 3)));
        Expect.eq Int.toString ("576a1.rootNo(NONE)", ~1, fn () => Ell.rootNo (e576a1, NONE))
      end;

      (* Integral & minimal model checks *)
      Expect.that ("integralModel coeffs are integers",
        R.isInt (#a1 m11Int) andalso R.isInt (#a2 m11Int) andalso R.isInt (#a3 m11Int) andalso
        R.isInt (#a4 m11Int) andalso R.isInt (#a6 m11Int));
      Expect.eq R.toString ("integralModel preserves j", q (~122023936, 161051),
        fn () => #j (Ell.invariantsCtx ratCtx m11Int));
      Expect.eq R.toString ("minimalModel disc = -161051", R.fromInt ~161051, fn () => #disc inv11Min);
      Expect.eq IntInf.toString ("minimalDisc agrees with minimalModel",
        IntInf.abs (R.num (#disc inv11Min)), fn () => IntInf.abs (Ell.minimalDisc e11NonMin));
      Expect.that ("changeCurveCtx(w11NonMin, minCh) = modelQ(e11Min)",
        weierEq ratCtx (Ell.changeCurveCtx ratCtx (w11NonMin, minCh), Ell.modelQ e11Min));

      (* Twist checks *)
      Expect.eq R.toString ("twist(11a1, 5) preserves j", q (~122023936, 161051), fn () => #j inv11Tw5);
      Expect.eq R.toString ("twist(11a1, 5) c4 = 5^2 * c4",
        R.* (R.fromInt 25, R.fromInt 496), fn () => #c4 inv11Tw5);
      Expect.eq IntInf.toString ("twist(11a1, -3) conductor = 99", z 99, fn () => #conductor grTwM3);
      Expect.eq IntInf.toString ("minimalTwist(twist(11a1, 5)) = 5", z 5, fn () => Ell.minimalTwist e11Tw5);
      Expect.eq IntInf.toString ("minimalTwist(twist(11a1, -3)) = -3", z ~3, fn () => Ell.minimalTwist e11TwM3);
      Expect.eq IntInf.toString ("minimalTwist(twist(11a1, -4)) = -4", z ~4,
        fn () => Ell.minimalTwist (Ell.twist (e11, z ~4)));

      (* fromEqn checks *)
      Expect.eq R.toString ("fromEqn quartic j", q (1048576, 117), fn () => #j invQuartic);
      Expect.eq R.toString ("fromEqn quartic+pt j", q (1048576, 117), fn () => #j invQuarticPt);
      Expect.eq R.toString ("fromEqn cubic1 j", R.zero, fn () => #j invCubic1);
      Expect.eq R.toString ("fromEqn cubic2 j", qi (z 2134788885, z 1519366), fn () => #j invCubic2)
    end

  fun testCurvesOverQTorsionIsogenyAp () =
    let
      (* Torsion groups across Mazur's theorem *)
      val torsCases : (string * (int * int * int * int * int) * int * IntInf.int list) list = [
        ("37a1_triv",   (0, 0, 1, ~1, 0),       1,  []),
        ("Z2_[0,0,0,2,0]", (0, 0, 0, 2, 0),      2,  [z 2]),
        ("27a1_Z3",     (0, 0, 1, 0, ~7),       3,  [z 3]),
        ("17a1_Z4",     (1, ~1, 1, ~1, ~14),    4,  [z 4]),
        ("11a1_Z5",     (0, ~1, 1, ~10, ~20),   5,  [z 5]),
        ("14a1_Z6",     (1, 0, 1, 4, ~6),       6,  [z 6]),
        ("26b1_Z7",     (1, ~1, 1, ~3, 3),      7,  [z 7]),
        ("Z9",          (~3, ~12, ~12, 0, 0),   9,  [z 9]),
        ("66c1_Z10",    (1, 0, 0, ~45, 81),     10, [z 10]),
        ("90c3_Z12",    (1, ~1, 1, ~122, 1721), 12, [z 12]),
        ("Z2xZ2",       (0, ~17, 0, 16, 0),     4,  [z 2, z 2]),
        ("15a1_Z2xZ4",  (1, 1, 1, ~10, ~10),    8,  [z 2, z 4]),
        ("30a2_Z2xZ6",  (1, 0, 1, ~19, 26),     12, [z 2, z 6]),
        ("Z2xZ8",       (1, 0, 0, ~1070, 7812), 16, [z 2, z 8])
      ]
      (* Z8 with rational coeff: [-1/2, -3, -3, 0, 0] *)
      val eZ8 = Ell.initQ {model = modelQRats (q (~1, 2), R.fromInt ~3, R.fromInt ~3, R.zero, R.zero), prec = 128}
      val trZ8 = Ell.torsQ eZ8

      (* Rank 1 curve 37a1: P = (0, 0) has infinite order *)
      val e37 = Ell.initQ {model = modelQInts (0, 0, 1, ~1, 0), prec = 128}
      val p37 = ptQ (0, 0)
      val p37x2 = Ell.mulCtx ratCtx (Ell.modelQ e37, p37, z 2)
      val p37x3 = Ell.mulCtx ratCtx (Ell.modelQ e37, p37, z 3)

      (* nonSingularMultiple check: 14a1 at p=2 and p=7; check 20a1 at p=2 *)
      val e14 = Ell.initQ {model = modelQInts (1, 0, 1, 4, ~6), prec = 128}
      val p14 = ptQ (9, 23)
      val m14p2 = Ell.nonSingularMultiple (e14, p14, z 2)
      val m14p7 = Ell.nonSingularMultiple (e14, p14, z 7)
      val e11 = Ell.initQ {model = modelQInts (0, ~1, 1, ~10, ~20), prec = 128}
      val m11p11 = Ell.nonSingularMultiple (e11, ptQ (5, 5), z 11)
      (* Point reducing to singular node (0,0) on 20a1 mod 2: [0,1,0,4,4] has (0,2)? No, let's check (2, 4) mod 2 -> (0,0) *)
      val e20 = Ell.initQ {model = modelQInts (0, 1, 0, 4, 4), prec = 128}
      val tr20 = Ell.torsQ e20

      (* isIsomQ checks *)
      val chIso : R.t Ell.change = {u = R.fromInt 2, r = R.fromInt 1, s = R.fromInt ~1, t = R.fromInt 3}
      val e11Iso = Ell.initQ {model = Ell.changeCurveCtx ratCtx (Ell.modelQ e11, chIso), prec = 128}
      val e11Tw = Ell.twist (e11, z ~1)

      (* CM checks: all 13 rational CM discriminants *)
      val cmCases : (string * IntInf.int * (R.t * R.t * R.t * R.t * R.t)) list = [
        ("CM_-3",   z ~3,   (R.zero, R.zero, R.one, R.zero, R.zero)),
        ("CM_-4",   z ~4,   (R.zero, R.zero, R.zero, R.fromInt 1, R.zero)),
        ("CM_-7",   z ~7,   (R.fromInt 1, R.fromInt ~1, R.zero, R.fromInt ~2, R.fromInt ~1)),
        ("CM_-8",   z ~8,   (R.zero, R.fromInt 1, R.zero, R.fromInt ~4, R.zero)),
        ("CM_-11",  z ~11,  (R.zero, R.fromInt ~1, R.one, R.fromInt ~7, R.fromInt 10)),
        ("CM_-12",  z ~12,  (R.zero, R.zero, R.zero, R.fromInt ~15, R.fromInt 22)),
        ("CM_-16",  z ~16,  (R.zero, R.fromInt ~1, R.zero, R.fromInt ~4, R.fromInt ~1)),
        ("CM_-19",  z ~19,  (R.zero, R.zero, R.one, R.fromInt ~38, R.fromInt 90)),
        ("CM_-27",  z ~27,  (R.zero, R.zero, R.one, R.fromInt ~30, R.fromInt 63)),
        ("CM_-28",  z ~28,  (R.zero, R.fromInt ~1, R.zero, R.fromInt ~8, R.fromInt ~16)),
        ("CM_-43",  z ~43,  (R.zero, R.zero, R.one, R.fromInt ~860, R.fromInt 9707)),
        ("CM_-67",  z ~67,  (R.zero, R.zero, R.one, R.fromInt ~7370, R.fromInt 243528)),
        ("CM_-163", z ~163, (R.zero, R.zero, R.one, R.fromInt ~2174420, R.fromInt 1234136692))
      ]
      (* Note: check CM_-8 and CM_-16 via j = 8000 and j = 287496 *)
      val eCm8 = Ell.initQ {model = Ell.fromJCtx ratCtx (R.fromInt 8000), prec = 128}
      val eCm16 = Ell.initQ {model = Ell.fromJCtx ratCtx (R.fromInt 287496), prec = 128}
      val eCm12 = Ell.initQ {model = Ell.fromJCtx ratCtx (R.fromInt 54000), prec = 128}
      val eCm27 = Ell.initQ {model = Ell.fromJCtx ratCtx (R.fromInt ~12288000), prec = 128}
      val eCm28 = Ell.initQ {model = Ell.fromJCtx ratCtx (R.fromInt 16581375), prec = 128}

      (* isomatQ and isotreeQ *)
      val iso11 = Ell.isomatQ e11
      val tree11 = Ell.isotreeQ e11
      val iso14 = Ell.isomatQ e14
      val tree14 = Ell.isotreeQ e14
      val e15 = Ell.initQ {model = modelQInts (1, 1, 1, ~10, ~10), prec = 128}
      val iso15 = Ell.isomatQ e15
      val e17 = Ell.initQ {model = modelQInts (1, ~1, 1, ~1, ~14), prec = 128}
      val iso17 = Ell.isomatQ e17

      (* ap, ak, an for 11a1 *)
      val an11 = Ell.an (e11, 20)
      val expAn11 = List.map z [1, ~2, ~1, 2, 1, 2, ~2, 0, ~2, ~2, 1, ~2, 4, 4, ~1, ~4, ~2, 4, 0, 2]
    in
      List.app (fn (lbl, (a1, a2, a3, a4, a6), expOrd, expCyc) =>
        let
          val e = Ell.initQ {model = modelQInts (a1, a2, a3, a4, a6), prec = 128}
          val w = Ell.modelQ e
          val tr = Ell.torsQ e
          val grp = #group tr
          val gens = #gens tr
        in
          Expect.eq IntInf.toString (lbl ^ ".order", z expOrd, fn () => AbelianGroup.order grp);
          Expect.that (lbl ^ ".invariants", AbelianGroup.invariants grp = expCyc);
          Expect.eq Int.toString (lbl ^ ".gens.len", List.length expCyc, fn () => List.length gens);
          ListPair.app (fn (g, d) =>
            (Expect.that (lbl ^ ".gen on curve", Ell.isOnCurveCtx ratCtx (w, g));
             Expect.eq (fn opt => case opt of NONE => "NONE" | SOME k => Int.toString k)
               (lbl ^ ".orderQ(gen)", SOME (IntInf.toInt d), fn () => Ell.orderQ (e, g))))
            (gens, expCyc)
        end) torsCases;

      Expect.eq IntInf.toString ("Z8.order", z 8, fn () => AbelianGroup.order (#group trZ8));
      Expect.that ("Z8.invariants", AbelianGroup.invariants (#group trZ8) = [z 8]);

      (* ordinateQ and orderQ on infinite order point *)
      Expect.that ("ordinateQ(11a1, 5) has {5, -6}",
        let
          val ys = Ell.ordinateQ (e11, R.fromInt 5)
        in
          List.length ys = 2 andalso
          List.exists (fn y => y = R.fromInt 5) ys andalso
          List.exists (fn y => y = R.fromInt ~6) ys
        end);
      Expect.that ("ordinateQ(11a1, 0) empty", null (Ell.ordinateQ (e11, R.zero)));
      Expect.that ("orderQ(37a1, (0,0)) = NONE", Ell.orderQ (e37, p37) = NONE);
      Expect.that ("orderQ(37a1, Inf) = SOME 1", Ell.orderQ (e37, Ell.Inf) = SOME 1);

      (* isDivisible *)
      Expect.that ("isDivisible(37a1, [2]P, 2) = SOME",
        case Ell.isDivisible (e37, p37x2, 2) of
          SOME r => ptEq ratCtx (Ell.mulCtx ratCtx (Ell.modelQ e37, r, z 2), p37x2)
        | NONE => false);
      Expect.that ("isDivisible(37a1, [3]P, 3) = SOME",
        case Ell.isDivisible (e37, p37x3, 3) of
          SOME r => ptEq ratCtx (Ell.mulCtx ratCtx (Ell.modelQ e37, r, z 3), p37x3)
        | NONE => false);
      Expect.that ("isDivisible(37a1, P, 2) = NONE",
        Ell.isDivisible (e37, p37, 2) = NONE);
      Expect.that ("isDivisible(11a1, (5,5), 2) = SOME [3](5,5)",
        case Ell.isDivisible (e11, ptQ (5, 5), 2) of
          SOME r => ptEq ratCtx (Ell.mulCtx ratCtx (Ell.modelQ e11, r, z 2), ptQ (5, 5))
        | NONE => false);

      (* nonSingularMultiple *)
      Expect.that ("nonSingularMultiple(14a1, (9,23), 2) >= 1", m14p2 >= 1);
      Expect.that ("nonSingularMultiple(14a1, (9,23), 7) >= 1", m14p7 >= 1);
      Expect.eq Int.toString ("nonSingularMultiple(11a1, (5,5), 11)", 5, fn () => m11p11);
      List.app (fn g =>
        let
          val m = Ell.nonSingularMultiple (e20, g, z 2)
        in
          Expect.that ("nonSingularMultiple(20a1, gen, 2) >= 1", m >= 1)
        end) (#gens tr20);

      (* isIsomQ *)
      Expect.that ("isIsomQ(11a1, changed 11a1) = SOME",
        case Ell.isIsomQ (e11, e11Iso) of
          SOME ch => weierEq ratCtx (Ell.changeCurveCtx ratCtx (Ell.modelQ e11, ch), Ell.modelQ e11Iso)
        | NONE => false);
      let
        val chU2 : R.t Ell.change = {u = R.fromInt 2, r = R.zero, s = R.zero, t = R.zero}
        val e11U2 = Ell.initQ {model = Ell.changeCurveCtx ratCtx (Ell.modelQ e11, chU2), prec = 128}
      in
        Expect.that ("isIsomQ(11a1, u=2 scale) = SOME",
          case Ell.isIsomQ (e11, e11U2) of
            SOME ch => weierEq ratCtx (Ell.changeCurveCtx ratCtx (Ell.modelQ e11, ch), Ell.modelQ e11U2)
          | NONE => false)
      end;
      Expect.that ("isIsomQ(11a1, twist(11a1,-1)) = NONE", Ell.isIsomQ (e11, e11Tw) = NONE);
      Expect.that ("isIsomQ(11a1, 14a1) = NONE", Ell.isIsomQ (e11, e14) = NONE);

      (* isCmQ *)
      Expect.that ("isCmQ(11a1) = NONE", Ell.isCmQ e11 = NONE);
      Expect.that ("isCmQ(37a1) = NONE", Ell.isCmQ e37 = NONE);
      Expect.that ("isCmQ(j=8000) = SOME -8", Ell.isCmQ eCm8 = SOME (z ~8));
      Expect.that ("isCmQ(j=287496) = SOME -16", Ell.isCmQ eCm16 = SOME (z ~16));
      Expect.that ("isCmQ(j=54000) = SOME -12", Ell.isCmQ eCm12 = SOME (z ~12));
      Expect.that ("isCmQ(j=-12288000) = SOME -27", Ell.isCmQ eCm27 = SOME (z ~27));
      Expect.that ("isCmQ(j=16581375) = SOME -28", Ell.isCmQ eCm28 = SOME (z ~28));
      List.app (fn (lbl, expD, (a1, a2, a3, a4, a6)) =>
        if lbl = "CM_-8" orelse lbl = "CM_-12" orelse lbl = "CM_-16" orelse lbl = "CM_-27" orelse lbl = "CM_-28" then ()
        else
          let
            val e = Ell.initQ {model = modelQRats (a1, a2, a3, a4, a6), prec = 128}
          in
            Expect.that (lbl, Ell.isCmQ e = SOME expD)
          end) cmCases;

      (* isomatQ & isotreeQ *)
      Expect.eq Int.toString ("isomatQ(11a1) count", 3, fn () => List.length (#curves iso11));
      Expect.eq Int.toString ("isotreeQ(11a1) count", 3, fn () => List.length (#curves tree11));
      Expect.eq Int.toString ("isotreeQ(11a1) edges", 2, fn () => List.length (#edges tree11));
      Expect.eq IntInf.toString ("isomatQ(11a1) deg(0,1)=5", z 5, fn () => IntMat.sub (#degrees iso11, 0, 1));
      Expect.eq Int.toString ("isomatQ(14a1) count", 6, fn () => List.length (#curves iso14));
      Expect.eq Int.toString ("isotreeQ(14a1) edges", 7, fn () => List.length (#edges tree14));
      Expect.eq Int.toString ("isomatQ(15a1) count", 8, fn () => List.length (#curves iso15));
      Expect.eq Int.toString ("isomatQ(17a1) count", 4, fn () => List.length (#curves iso17));
      (* Every curve in 14a1 isogeny class has conductor 14 and same a_5 *)
      List.app (fn c =>
        (Expect.eq IntInf.toString ("isomat(14a1) conductor=14", z 14, fn () => #conductor (Ell.globalRed c));
         Expect.eq IntInf.toString ("isomat(14a1) ap(5)", Ell.ap (e14, z 5), fn () => Ell.ap (c, z 5))))
        (#curves iso14);

      (* ap, ak, an *)
      Expect.eq IntInf.toString ("ap(11a1, 2)", z ~2, fn () => Ell.ap (e11, z 2));
      Expect.eq IntInf.toString ("ap(11a1, 3)", z ~1, fn () => Ell.ap (e11, z 3));
      Expect.eq IntInf.toString ("ap(11a1, 5)", z 1, fn () => Ell.ap (e11, z 5));
      Expect.eq IntInf.toString ("ap(11a1, 7)", z ~2, fn () => Ell.ap (e11, z 7));
      Expect.eq IntInf.toString ("ap(11a1, 11) bad split", z 1, fn () => Ell.ap (e11, z 11));
      Expect.eq IntInf.toString ("ap(11a1, 13)", z 4, fn () => Ell.ap (e11, z 13));
      Expect.eq IntInf.toString ("ap(11a1, 101)", z 2, fn () => Ell.ap (e11, z 101));
      Expect.eq IntInf.toString ("ap(14a1, 2) non-split", z ~1, fn () => Ell.ap (e14, z 2));
      Expect.eq IntInf.toString ("ap(14a1, 7) split", z 1, fn () => Ell.ap (e14, z 7));
      Expect.eq IntInf.toString ("ap(27a1, 3) additive", z 0, fn () => Ell.ap (Ell.initQ {model = modelQInts (0, 0, 1, 0, ~7), prec = 128}, z 3));
      Expect.that ("an(11a1, 20)", vecToList an11 = expAn11);
      Expect.eq IntInf.toString ("ak(11a1, 121)", z 1, fn () => Ell.ak (e11, z 121));
      Expect.eq IntInf.toString ("ak(11a1, 100)", z ~8, fn () => Ell.ak (e11, z 100));
      Expect.eq IntInf.toString ("ak(11a1, 105)", z 2, fn () => Ell.ak (e11, z 105));
      (* Multiplicativity of a_n: a_{6*35} = a_6 * a_35 = a_2 * a_3 * a_5 * a_7 *)
      Expect.eq IntInf.toString ("ak multiplicative a_210 = a_6 * a_35",
        Ell.ak (e11, z 6) * Ell.ak (e11, z 35), fn () => Ell.ak (e11, z 210));
      Expect.eq IntInf.toString ("ak Hecke rec a_9 = a_3^2 - 3",
        Ell.ap (e11, z 3) * Ell.ap (e11, z 3) - z 3, fn () => Ell.ak (e11, z 9));
      Expect.eq IntInf.toString ("ak Hecke rec a_27 = a_3*a_9 - 3*a_3",
        Ell.ap (e11, z 3) * Ell.ak (e11, z 9) - z 3 * Ell.ap (e11, z 3), fn () => Ell.ak (e11, z 27))
    end

  (* ======================================================================== *)
  (* 3. Finite fields F_q, pairings, supersingular j, modularEqn, SEA >40 bit *)
  (* ======================================================================== *)

  fun testFiniteFieldsAndSea () =
    let
      (* F_1009 prime field *)
      val f1009 = FF.init (z 1009, 1)
      val ctx1009 = FF.fieldCtx f1009
      val w1009 = modelFfInts (f1009, 0, ~1, 1, ~10, ~20)
      val e1009 = Ell.initFf (f1009, w1009)
      val card1009 = Ell.cardFf (seaHookFallback, e1009)
      val tr1009 = Ell.traceFf (seaHookFallback, e1009)
      val cp1009 = Ell.charPolyFf (seaHookFallback, e1009)
      val grp1009 = Ell.groupFf (seaHookFallback, e1009)

      (* F_{3^4} with exact GP polynomial a^4 + a^3 + a^2 + a + 1 *)
      val f34 = FF.fromPoly (z 3, intVec [1, 1, 1, 1, 1])
      val ctx34 = FF.fieldCtx f34
      val g34 = FF.gen f34
      val w34 = {
        a1 = FF.one f34, a2 = FF.zero f34, a3 = FF.zero f34,
        a4 = g34, a6 = FF.add (f34, FF.mul (f34, g34, g34), FF.one f34)
      }
      val e34 = Ell.initFf (f34, w34)
      val card34 = Ell.cardFf (seaHookFallback, e34)
      val grp34 = Ell.groupFf (seaHookFallback, e34)
      val gens34 = #gens grp34
      val pt34 = findAffinePointFf (f34, w34)

      (* F_{2^5} with exact GP polynomial a^5 + a^4 + a^2 + a + 1 *)
      val f25 = FF.fromPoly (z 2, intVec [1, 1, 1, 0, 1, 1])
      val ctx25 = FF.fieldCtx f25
      val g25 = FF.gen f25
      val g25Cube = FF.mul (f25, FF.mul (f25, g25, g25), g25)
      val w25 = {
        a1 = FF.one f25, a2 = g25, a3 = FF.zero f25,
        a4 = FF.zero f25, a6 = FF.add (f25, g25Cube, FF.one f25)
      }
      val e25 = Ell.initFf (f25, w25)
      val card25 = Ell.cardFf (seaHookFallback, e25)
      val grp25 = Ell.groupFf (seaHookFallback, e25)

      (* F_{2^8} with exact GP polynomial a^8 + a^6 + a^5 + a^4 + a^3 + a + 1 *)
      val f28 = FF.fromPoly (z 2, intVec [1, 1, 0, 1, 1, 1, 1, 0, 1])
      val ctx28 = FF.fieldCtx f28
      val g28 = FF.gen f28
      val w28 = {
        a1 = FF.one f28, a2 = FF.zero f28, a3 = g28,
        a4 = FF.mul (f28, g28, g28), a6 = FF.one f28
      }
      val e28 = Ell.initFf (f28, w28)
      val card28 = Ell.cardFf (seaHookFallback, e28)
      val grp28 = Ell.groupFf (seaHookFallback, e28)

      (* F_31 for logFf (non-cyclic Z/12 x Z/3) & Tate pairing *)
      val f31 = FF.init (z 31, 1)
      val ctx31 = FF.fieldCtx f31
      val w31 = modelFfInts (f31, 0, 0, 0, 1, 11)
      val e31 = Ell.initFf (f31, w31)
      val grp31 = Ell.groupFf (seaHookFallback, e31)
      val wpP = ptFf (f31, 13, 19)
      val wpQ = ptFf (f31, 24, 8)
      val tPQ = Ell.tatePairingFf (e31, wpP, wpQ, z 3)
      val t2PQ = Ell.tatePairingFf (e31, Ell.mulCtx ctx31 (w31, wpP, z 2), wpQ, z 3)
      val tP2Q = Ell.tatePairingFf (e31, wpP, Ell.mulCtx ctx31 (w31, wpQ, z 2), z 3)
      val tPQQ = Ell.tatePairingFf (e31, Ell.addCtx ctx31 (w31, wpP, wpQ), wpQ, z 3)
      val tQQ = Ell.tatePairingFf (e31, wpQ, wpQ, z 3)

      (* logFf test over F_p, F_{3^4}, F_{2^5} *)
      val logBase34 = List.nth (gens34, 1)
      val logTarget34 = Ell.mulCtx ctx34 (w34, logBase34, z 17)
      val logRes34 = Ell.logFf (seaHookFallback, e34, logTarget34, logBase34, NONE)
      val logBase25 = hd (#gens grp25)
      val logTarget25 = Ell.mulCtx ctx25 (w25, logBase25, z 19)
      val logRes25 = Ell.logFf (seaHookFallback, e25, logTarget25, logBase25, SOME card25)
      val logBase31 = List.nth (#gens grp31, 1)
      val logNonMember31 = List.nth (#gens grp31, 0)

      (* Supersingular tests *)
      val f7 = FF.init (z 7, 1)
      val f13 = FF.init (z 13, 1)
      val e7j1728 = Ell.initFf (f7, Ell.fromJCtx (FF.fieldCtx f7) (FF.ofInt (f7, z 1728)))
      val e13j1728 = Ell.initFf (f13, Ell.fromJCtx (FF.fieldCtx f13) (FF.ofInt (f13, z 1728)))
      val e7j0 = Ell.initFf (f7, Ell.fromJCtx (FF.fieldCtx f7) (FF.zero f7))
      val e11j0 = Ell.initFf (FF.init (z 11, 1), Ell.fromJCtx (FF.fieldCtx (FF.init (z 11, 1))) (FF.zero (FF.init (z 11, 1))))

      (* Modular polynomials Phi_2, Phi_3, Phi_5 *)
      val phi2Fb = Ell.modularEqn (seaHookFallback, 2)
      val phi3Fb = Ell.modularEqn (seaHookFallback, 3)
      val hasSeaData = MathData.hasPackage (seaCfgWithData, MathData.SeaData)

      (* 14a1 and 2-isogenous / 3-isogenous j-invariants *)
      val e14 = Ell.initQ {model = modelQInts (1, 0, 1, 4, ~6), prec = 128}
      val iso14 = Ell.isomatQ e14
      val j14_0 = #j (Ell.invariantsCtx ratCtx (Ell.modelQ (List.nth (#curves iso14, 0))))

      fun evalBivariate (phi : IntPoly.t vector, x : R.t, y : R.t) : R.t =
        let
          fun evalIntPolyR (p : IntPoly.t, v : R.t) : R.t =
            let
              val cs = IntPoly.toCoeffs p
              fun go (i, acc) =
                if i < 0 then acc
                else go (i - 1, R.+ (R.* (acc, v), R.fromIntInf (Vector.sub (cs, i))))
            in
              go (Vector.length cs - 1, R.zero)
            end
          fun goY (i, acc) =
            if i < 0 then acc
            else goY (i - 1, R.+ (R.* (acc, y), evalIntPolyR (Vector.sub (phi, i), x)))
        in
          goY (Vector.length phi - 1, R.zero)
        end

      (* SEA on >40-bit prime: p41 = 1099511627891 = nextprime(2^40 + 100) *)
      val p41 = valOf (IntInf.fromString "1099511627891")
      val expCard41 = valOf (IntInf.fromString "1099512963537")
      val f41 = FF.init (p41, 1)
      val ctx41 = FF.fieldCtx f41
      val w41 = modelFfInts (f41, 1, 2, 3, 4, 5)
      val e41 = Ell.initFf (f41, w41)
      val card41Fb = Ell.cardFf (seaHookFallback, e41)
      val pt41 = findAffinePointFf (f41, w41)
    in
      (* F_1009: ap(11a1, 1009) = -10 => card = 1009 + 1 - (-10) = 1020 *)
      Expect.eq IntInf.toString ("card(11a1/F_1009)", z 1020, fn () => card1009);
      Expect.eq IntInf.toString ("trace(11a1/F_1009)", z ~10, fn () => tr1009);
      Expect.eq intPolyToStr ("charPoly(11a1/F_1009)", intPoly [1009, 10, 1], fn () => cp1009);
      Expect.eq IntInf.toString ("group(11a1/F_1009).order", card1009, fn () => AbelianGroup.order (#group grp1009));

      (* F_{3^4} *)
      Expect.eq IntInf.toString ("card(E/F_3^4)", z 72, fn () => card34);
      Expect.that ("group(E/F_3^4).invariants = [2, 36]", AbelianGroup.invariants (#group grp34) = [z 2, z 36]);
      Expect.that ("onCurve pt34", Ell.isOnCurveCtx ctx34 (w34, pt34));
      Expect.that ("(#E)*pt34 = Inf", ptEq ctx34 (Ell.mulCtx ctx34 (w34, pt34, card34), Ell.Inf));

      (* F_{2^5} *)
      Expect.eq IntInf.toString ("card(E/F_2^5)", z 30, fn () => card25);
      Expect.that ("group(E/F_2^5).invariants = [30]", AbelianGroup.invariants (#group grp25) = [z 30]);
      Expect.that ("ss(E/F_2^5) = false", not (Ell.isSupersingularFf e25));

      (* F_{2^8} *)
      Expect.eq IntInf.toString ("card(E/F_2^8)", z 288, fn () => card28);
      Expect.that ("group(E/F_2^8).invariants = [3, 96]", AbelianGroup.invariants (#group grp28) = [z 3, z 96]);
      let
        val pt28 = findAffinePointFf (f28, w28)
      in
        Expect.that ("pt28 not Inf", not (ptEq ctx28 (pt28, Ell.Inf)));
        Expect.that ("(#E)*pt28 = Inf", ptEq ctx28 (Ell.mulCtx ctx28 (w28, pt28, card28), Ell.Inf))
      end;

      (* F_31 group & Tate pairing *)
      Expect.that ("group(E/F_31).invariants = [3, 12]", AbelianGroup.invariants (#group grp31) = [z 3, z 12]);
      Expect.that ("tate^3 = 1", FF.pow (f31, tPQ, z 3) = FF.one f31);
      Expect.that ("tate non-degenerate", not (tPQ = FF.one f31));
      Expect.that ("tate bilinear left", t2PQ = FF.mul (f31, tPQ, tPQ));
      Expect.that ("tate bilinear right", tP2Q = FF.mul (f31, tPQ, tPQ));
      Expect.that ("tate bilinear add", tPQQ = FF.mul (f31, tPQ, tQQ));

      (* logFf *)
      Expect.that ("logFf(F_3^4, 17*G) = SOME 17", logRes34 = SOME (z 17));
      Expect.that ("logFf(F_2^5, 19*G) = SOME 19", logRes25 = SOME (z 19));
      Expect.that ("logFf(F_31, non-member) = NONE",
        Ell.logFf (seaHookFallback, e31, logNonMember31, logBase31, SOME (z 12)) = NONE);
      let
        val g1009 = hd (#gens grp1009)
        val p1009 = Ell.mulCtx ctx1009 (w1009, g1009, z 123)
      in
        Expect.that ("logFf(F_1009, 123*G) = SOME 123",
          Ell.logFf (seaHookFallback, e1009, p1009, g1009, NONE) = SOME (z 123))
      end;

      (* Supersingular tests *)
      Expect.that ("j=1728/F_7 supersingular (7=3 mod 4)", Ell.isSupersingularFf e7j1728);
      Expect.that ("j=1728/F_13 ordinary (13=1 mod 4)", not (Ell.isSupersingularFf e13j1728));
      Expect.that ("j=0/F_7 ordinary (7=1 mod 3)", not (Ell.isSupersingularFf e7j0));
      Expect.that ("j=0/F_11 supersingular (11=2 mod 3)", Ell.isSupersingularFf e11j0);
      List.app (fn pInt =>
        let
          val p = z pInt
          val (fP2, jSS) = Ell.supersingularJ p
          val wSS = Ell.fromJCtx (FF.fieldCtx fP2) jSS
          val eSS = Ell.initFf (fP2, wSS)
        in
          Expect.eq IntInf.toString ("supersingularJ(" ^ Int.toString pInt ^ ").deg=2", z 2, fn () => z (FF.degree fP2));
          Expect.that ("supersingularJ(" ^ Int.toString pInt ^ ") isSupersingularFf", Ell.isSupersingularFf eSS)
        end) [5, 7, 11, 13, 37, 101];

      (* modularEqn *)
      Expect.eq Int.toString ("Phi_2 length = 4", 4, fn () => Vector.length phi2Fb);
      Expect.eq Int.toString ("Phi_3 length = 5", 5, fn () => Vector.length phi3Fb);
      Expect.that ("Phi_2 symmetric",
        IntPoly.coeff (Vector.sub (phi2Fb, 1), 2) = IntPoly.coeff (Vector.sub (phi2Fb, 2), 1));
      Expect.that ("Phi_2(j(14a1), j(2-isog)) = 0",
        let
          val degRow = #degrees iso14
          fun findDeg2 i =
            if i >= List.length (#curves iso14) then ~1
            else if IntMat.sub (degRow, 0, i) = z 2 then i
            else findDeg2 (i + 1)
          val idx2 = findDeg2 0
          val j2 = #j (Ell.invariantsCtx ratCtx (Ell.modelQ (List.nth (#curves iso14, idx2))))
        in
          evalBivariate (phi2Fb, j14_0, j2) = R.zero
        end);
      Expect.that ("Phi_3(j(14a1), j(3-isog)) = 0",
        let
          val degRow = #degrees iso14
          fun findDeg3 i =
            if i >= List.length (#curves iso14) then ~1
            else if IntMat.sub (degRow, 0, i) = z 3 then i
            else findDeg3 (i + 1)
          val idx3 = findDeg3 0
          val j3 = #j (Ell.invariantsCtx ratCtx (Ell.modelQ (List.nth (#curves iso14, idx3))))
        in
          evalBivariate (phi3Fb, j14_0, j3) = R.zero
        end);

      (* SEA >40-bit prime (on-the-fly fallback + seadata if present) *)
      Expect.eq IntInf.toString ("SEA p41 fallback card", expCard41, fn () => card41Fb);
      Expect.that ("SEA p41 Hasse bound",
        let
          val tr = p41 + z 1 - card41Fb
          val bound = z 2 * isqrtFloor p41 + z 2
        in
          IntInf.abs tr <= bound
        end);
      Expect.that ("SEA p41 pt41 non-Inf", not (ptEq ctx41 (pt41, Ell.Inf)));
      Expect.that ("SEA p41 (#E)*pt41 = Inf", ptEq ctx41 (Ell.mulCtx ctx41 (w41, pt41, card41Fb), Ell.Inf));
      if hasSeaData then
        let
          val card41Sea = Ell.cardFf (seaHookWithData, e41)
          val phi2Sea = Ell.modularEqn (seaHookWithData, 2)
        in
          Expect.eq IntInf.toString ("SEA p41 seadata matches fallback", card41Fb, fn () => card41Sea);
          Expect.eq Int.toString ("Phi_2 seadata len", Vector.length phi2Fb, fn () => Vector.length phi2Sea)
        end
      else ()
    end

  (* ======================================================================== *)
  (* 4. Elliptic curves over number fields Nf/Bnf and domain/error cases      *)
  (* ======================================================================== *)

  fun testNumberFieldAndErrors () =
    let
      (* K1 = Q(i) *)
      val pI = intPoly [1, 0, 1]
      val bI = Bnf.init {poly = pI, prec = 128, tech = NONE}
      val kI = Bnf.nf bI
      val zeroI = Nf.zero kI
      val oneI = Nf.one kI
      val wI : Nf.elt Ell.weierstrass = {
        a1 = zeroI, a2 = zeroI, a3 = zeroI, a4 = Nf.eltSub (kI, zeroI, oneI), a6 = zeroI
      }
      val eI = Ell.initNf (kI, wI)
      val trI = Ell.torsNf eI
      val prI2 = hd (Ideal.primeDec (kI, z 2, NONE))
      val prI5 = hd (Ideal.primeDec (kI, z 5, NONE))

      (* K5 = Q(sqrt(5)): 11a1 over Q(sqrt(5)) *)
      val p5 = intPoly [~5, 0, 1]
      val b5 = Bnf.init {poly = p5, prec = 128, tech = NONE}
      val k5 = Bnf.nf b5
      val ofInt5 = fn n => Nf.algToBasis (k5, RatPoly.fromCoeffs (Vector.fromList [R.fromInt n]))
      val wK5 : Nf.elt Ell.weierstrass = {
        a1 = Nf.zero k5, a2 = ofInt5 ~1, a3 = ofInt5 1, a4 = ofInt5 ~10, a6 = ofInt5 ~20
      }
      val eK5 = Ell.initNf (k5, wK5)
      val trK5 = Ell.torsNf eK5
      val grK5 = Ell.globalRedNf (b5, eK5)
      val prs11 = Ideal.primeDec (k5, z 11, NONE)

      (* K2 = Q(sqrt(2)): y^2 = x^3 + t*x^2 + 2x *)
      val p2 = intPoly [~2, 0, 1]
      val b2 = Bnf.init {poly = p2, prec = 128, tech = NONE}
      val k2 = Bnf.nf b2
      val t2 = Nf.algToBasis (k2, RatPoly.fromCoeffs (Vector.fromList [R.zero, R.one]))
      val two2 = Nf.algToBasis (k2, RatPoly.fromCoeffs (Vector.fromList [R.fromInt 2]))
      val wK2 : Nf.elt Ell.weierstrass = {
        a1 = Nf.zero k2, a2 = t2, a3 = Nf.zero k2, a4 = two2, a6 = Nf.zero k2
      }
      val eK2 = Ell.initNf (k2, wK2)
      val trK2 = Ell.torsNf eK2
      val grK2 = Ell.globalRedNf (b2, eK2)
      val prK2_2 = hd (Ideal.primeDec (k2, z 2, NONE))
      val prK2_3 = hd (Ideal.primeDec (k2, z 3, NONE))
      val lrK2_2 = Ell.localRedNf (eK2, prK2_2)
      val lrK2_3 = Ell.localRedNf (eK2, prK2_3)

      (* K3 = Q[x]/(x^3 - 2): y^2 = x^3 + t*x + 1 *)
      val p3 = intPoly [~2, 0, 0, 1]
      val b3 = Bnf.init {poly = p3, prec = 128, tech = NONE}
      val k3 = Bnf.nf b3
      val t3 = Nf.algToBasis (k3, RatPoly.fromCoeffs (Vector.fromList [R.zero, R.one]))
      val wK3 : Nf.elt Ell.weierstrass = {
        a1 = Nf.zero k3, a2 = Nf.zero k3, a3 = Nf.zero k3, a4 = t3, a6 = Nf.one k3
      }
      val eK3 = Ell.initNf (k3, wK3)
      val trK3 = Ell.torsNf eK3
      val grK3 = Ell.globalRedNf (b3, eK3)
      val prK3_2 = hd (Ideal.primeDec (k3, z 2, NONE))
      val lrK3_2 = Ell.localRedNf (eK3, prK3_2)

      (* Km5 = Q(sqrt(-5)): y^2 = x^3 + 16x + 64*sqrt(-5) *)
      val pM5 = intPoly [5, 0, 1]
      val bM5 = Bnf.init {poly = pM5, prec = 128, tech = NONE}
      val kM5 = Bnf.nf bM5
      val sM5 = Nf.algToBasis (kM5, RatPoly.fromCoeffs (Vector.fromList [R.zero, R.one]))
      val ofIntM5 = fn n => Nf.algToBasis (kM5, RatPoly.fromCoeffs (Vector.fromList [R.fromInt n]))
      val wKM5 : Nf.elt Ell.weierstrass = {
        a1 = Nf.zero kM5, a2 = Nf.zero kM5, a3 = Nf.zero kM5,
        a4 = ofIntM5 16, a6 = Nf.eltMul (kM5, ofIntM5 64, sM5)
      }
      val eKM5 = Ell.initNf (kM5, wKM5)
      val grKM5 = Ell.globalRedNf (bM5, eKM5)
      val prKM5_2 = hd (Ideal.primeDec (kM5, z 2, NONE))
      val lrKM5_2 = Ell.localRedNf (eKM5, prKM5_2)

      (* 15a1 over K5 = Q(sqrt(5)): [1, 1, 1, -10, -10] *)
      val w15_K5 : Nf.elt Ell.weierstrass = {
        a1 = ofInt5 1, a2 = ofInt5 1, a3 = ofInt5 1, a4 = ofInt5 ~10, a6 = ofInt5 ~10
      }
      val e15_K5 = Ell.initNf (k5, w15_K5)
      val tr15_K5 = Ell.torsNf e15_K5
      val gr15_K5 = Ell.globalRedNf (b5, e15_K5)
      val prK5_3 = hd (Ideal.primeDec (k5, z 3, NONE))
      val lr15_K5_3 = Ell.localRedNf (e15_K5, prK5_3)
      val ctxI = Nf.fieldCtx kI
      val ctx5 = Nf.fieldCtx k5

      (* Error test fixtures *)
      val w11 = modelQInts (0, ~1, 1, ~10, ~20)
      val e11 = Ell.initQ {model = w11, prec = 128}
      val offPt = ptQ (5, 6)
      val badCh : R.t Ell.change = {u = R.zero, r = R.zero, s = R.zero, t = R.zero}
      val singQ = modelQInts (0, 0, 0, 0, 0)
      val singQ2 = modelQInts (0, 0, 0, ~3, 2)
      val f17 = FF.init (z 17, 1)
      val singFf = modelFfInts (f17, 0, 0, 0, 0, 0)
      val singNf : Nf.elt Ell.weierstrass = {
        a1 = zeroI, a2 = zeroI, a3 = zeroI, a4 = zeroI, a6 = zeroI
      }
    in
      (* E / Q(i) *)
      Expect.eq IntInf.toString ("E/Q(i) tors order", z 8, fn () => AbelianGroup.order (#group trI));
      Expect.that ("E/Q(i) tors invariants = [2, 4]", AbelianGroup.invariants (#group trI) = [z 2, z 4]);
      Expect.that ("E/Q(i) tors gens non-Inf and on curve",
        List.length (#gens trI) = 2 andalso
        List.all (fn g => not (ptEq ctxI (g, Ell.Inf)) andalso Ell.isOnCurveCtx ctxI (wI, g)) (#gens trI));
      Expect.eq R.toString ("E/Q(i) conductor norm", R.fromInt 64,
        fn () => Ideal.norm (kI, #conductor (Ell.globalRedNf (bI, eI))));
      Expect.eq IntInf.toString ("E/Q(i) tamagawaProd", z 4,
        fn () => #tamagawaProd (Ell.globalRedNf (bI, eI)));
      Expect.eq Int.toString ("E/Q(i) red@2 condExp", 6,
        fn () => #condExp (Ell.localRedNf (eI, prI2)));
      Expect.eq (fn s => s) ("E/Q(i) red@2 kodaira", "I*2",
        fn () => #kodairaCode (Ell.localRedNf (eI, prI2)));
      Expect.eq Int.toString ("E/Q(i) red@2 tamagawa", 4,
        fn () => #tamagawa (Ell.localRedNf (eI, prI2)));
      Expect.eq Int.toString ("E/Q(i) red@5 condExp", 0,
        fn () => #condExp (Ell.localRedNf (eI, prI5)));
      Expect.eq (fn s => s) ("E/Q(i) red@5 kodaira", "I0",
        fn () => #kodairaCode (Ell.localRedNf (eI, prI5)));

      (* E / Q(sqrt(-5)) *)
      Expect.eq R.toString ("E/Q(sqrt(-5)) conductor norm", R.fromInt 4393216,
        fn () => Ideal.norm (kM5, #conductor grKM5));
      Expect.eq IntInf.toString ("E/Q(sqrt(-5)) tamagawaProd", z 1, fn () => #tamagawaProd grKM5);
      Expect.eq Int.toString ("E/Q(sqrt(-5)) red@2 condExp", 8, fn () => #condExp lrKM5_2);
      Expect.eq (fn s => s) ("E/Q(sqrt(-5)) red@2 kodaira", "II", fn () => #kodairaCode lrKM5_2);
      Expect.eq Int.toString ("E/Q(sqrt(-5)) red@2 tamagawa", 1, fn () => #tamagawa lrKM5_2);

      (* 15a1 / Q(sqrt(5)) *)
      Expect.eq IntInf.toString ("15a1/Q(sqrt(5)) tors order", z 16, fn () => AbelianGroup.order (#group tr15_K5));
      Expect.that ("15a1/Q(sqrt(5)) tors invariants = [2, 8]", AbelianGroup.invariants (#group tr15_K5) = [z 2, z 8]);
      Expect.that ("15a1/Q(sqrt(5)) tors gens non-Inf and on curve",
        List.length (#gens tr15_K5) = 2 andalso
        List.all (fn g => not (ptEq ctx5 (g, Ell.Inf)) andalso Ell.isOnCurveCtx ctx5 (w15_K5, g)) (#gens tr15_K5));
      Expect.eq R.toString ("15a1/Q(sqrt(5)) conductor norm", R.fromInt 45,
        fn () => Ideal.norm (k5, #conductor gr15_K5));
      Expect.eq IntInf.toString ("15a1/Q(sqrt(5)) tamagawaProd", z 32, fn () => #tamagawaProd gr15_K5);
      Expect.eq Int.toString ("15a1/Q(sqrt(5)) red@3 f=2", 2, fn () => #f prK5_3);
      Expect.eq Int.toString ("15a1/Q(sqrt(5)) red@3 condExp", 1, fn () => #condExp lr15_K5_3);
      Expect.eq (fn s => s) ("15a1/Q(sqrt(5)) red@3 kodaira", "I4", fn () => #kodairaCode lr15_K5_3);
      Expect.eq Int.toString ("15a1/Q(sqrt(5)) red@3 tamagawa", 4, fn () => #tamagawa lr15_K5_3);

      (* 11a1 / Q(sqrt(5)) *)
      Expect.eq IntInf.toString ("11a1/Q(sqrt(5)) tors order", z 5, fn () => AbelianGroup.order (#group trK5));
      Expect.that ("11a1/Q(sqrt(5)) tors invariants = [5]", AbelianGroup.invariants (#group trK5) = [z 5]);
      Expect.eq R.toString ("11a1/Q(sqrt(5)) conductor norm", R.fromInt 121, fn () => Ideal.norm (k5, #conductor grK5));
      Expect.eq IntInf.toString ("11a1/Q(sqrt(5)) tamagawaProd", z 25, fn () => #tamagawaProd grK5);
      Expect.eq Int.toString ("11a1/Q(sqrt(5)) two primes above 11", 2, fn () => List.length prs11);
      List.app (fn pr =>
        let
          val lr = Ell.localRedNf (eK5, pr)
        in
          Expect.eq Int.toString ("11a1/Q(sqrt(5)) red@11 condExp", 1, fn () => #condExp lr);
          Expect.eq (fn s => s) ("11a1/Q(sqrt(5)) red@11 kodaira", "I5", fn () => #kodairaCode lr);
          Expect.eq Int.toString ("11a1/Q(sqrt(5)) red@11 tamagawa", 5, fn () => #tamagawa lr)
        end) prs11;

      (* E / Q(sqrt(2)) *)
      Expect.eq IntInf.toString ("E/Q(sqrt(2)) tors order", z 2, fn () => AbelianGroup.order (#group trK2));
      Expect.eq R.toString ("E/Q(sqrt(2)) conductor norm", R.fromInt 9216, fn () => Ideal.norm (k2, #conductor grK2));
      Expect.eq IntInf.toString ("E/Q(sqrt(2)) tamagawaProd", z 2, fn () => #tamagawaProd grK2);
      Expect.eq Int.toString ("E/Q(sqrt(2)) red@2 condExp", 10, fn () => #condExp lrK2_2);
      Expect.eq (fn s => s) ("E/Q(sqrt(2)) red@2 kodaira", "I*0", fn () => #kodairaCode lrK2_2);
      Expect.eq Int.toString ("E/Q(sqrt(2)) red@2 tamagawa", 2, fn () => #tamagawa lrK2_2);
      Expect.eq Int.toString ("E/Q(sqrt(2)) red@3 condExp", 1, fn () => #condExp lrK2_3);
      Expect.eq (fn s => s) ("E/Q(sqrt(2)) red@3 kodaira", "I1", fn () => #kodairaCode lrK2_3);

      (* E / Q(2^(1/3)) *)
      Expect.eq IntInf.toString ("E/Q(2^(1/3)) tors order", z 1, fn () => AbelianGroup.order (#group trK3));
      Expect.eq R.toString ("E/Q(2^(1/3)) conductor norm", R.fromInt 87808000, fn () => Ideal.norm (k3, #conductor grK3));
      Expect.eq IntInf.toString ("E/Q(2^(1/3)) tamagawaProd", z 2, fn () => #tamagawaProd grK3);
      Expect.eq Int.toString ("E/Q(2^(1/3)) red@2 condExp", 11, fn () => #condExp lrK3_2);
      Expect.eq (fn s => s) ("E/Q(2^(1/3)) red@2 kodaira", "III", fn () => #kodairaCode lrK3_2);
      Expect.eq Int.toString ("E/Q(2^(1/3)) red@2 tamagawa", 2, fn () => #tamagawa lrK3_2);

      (* Domain / singular / invalid input error checks *)
      expectMathError ("err-initQ-singular-0", MathError.Singular,
        fn () => Ell.initQ {model = singQ, prec = 128});
      expectMathError ("err-initQ-singular-nodal", MathError.Singular,
        fn () => Ell.initQ {model = singQ2, prec = 128});
      expectAnyMathError ("err-initFf-singular", [MathError.Singular, MathError.Domain],
        fn () => Ell.initFf (f17, singFf));
      expectAnyMathError ("err-initNf-singular", [MathError.Singular, MathError.Domain],
        fn () => Ell.initNf (kI, singNf));
      expectAnyMathError ("err-changeCurve-u0", [MathError.Domain, MathError.DivByZero, MathError.Singular],
        fn () => Ell.changeCurveCtx ratCtx (w11, badCh));
      expectAnyMathError ("err-changePoint-u0", [MathError.Domain, MathError.DivByZero],
        fn () => Ell.changePointCtx ratCtx (ptQ (5, 5), badCh));
      expectAnyMathError ("err-changeInvert-u0", [MathError.Domain, MathError.DivByZero],
        fn () => Ell.changeInvertCtx ratCtx badCh);
      expectMathError ("err-orderQ-offcurve", MathError.Domain,
        fn () => Ell.orderQ (e11, offPt));
      expectMathError ("err-isDivisible-offcurve", MathError.Domain,
        fn () => Ell.isDivisible (e11, offPt, 2));
      expectAnyMathError ("err-nonSingularMultiple-offcurve", [MathError.Domain],
        fn () => Ell.nonSingularMultiple (e11, offPt, z 11));
      expectAnyMathError ("err-fromEqn-badlen", [MathError.Domain, MathError.DimensionMismatch],
        fn () => Ell.fromEqn (Vector.fromList [R.one, R.one], NONE));
      expectMathError ("err-fromEqn-badpt", MathError.Domain,
        fn () => Ell.fromEqn (Vector.fromList (List.map R.fromInt [1, 3, 2, 0, 1]), SOME (R.zero, R.fromInt 5)))
    end

  (* ---- Audit Regression Tests: Division Poly, Pairings, RootNo, MinimalTwist, Tors, Isogeny, FF ---- *)
  fun testAuditRegressionsAlgFf () =
    let
      fun zi (s : string) : IntInf.int = Option.valOf (IntInf.fromString s)

      (* 1. Division polynomials & xnCtx for n = 6, 7, 8 (inv2 recurrence fix) *)
      val w11 = modelQInts (0, ~1, 1, ~10, ~20)
      val e11 = Ell.initQ {model = w11, prec = 128}
      val dp6 = Ell.divPolCtx ratCtx (w11, 6)
      val dp7 = Ell.divPolCtx ratCtx (w11, 7)
      val dp8 = Ell.divPolCtx ratCtx (w11, 8)

      val w37 = modelQInts (0, 0, 1, ~1, 0)
      val p37 = ptQ (0, 0)
      fun checkXn (n : int) =
        let
          val (phiN, psiSq) = Ell.xnCtx ratCtx (w37, n)
          val num = PolyCtx.eval (#ring ratCtx) (phiN, R.zero)
          val den = PolyCtx.eval (#ring ratCtx) (psiSq, R.zero)
          val expectedX =
            case Ell.mulCtx ratCtx (w37, p37, z n) of
              Ell.Affine (x, _) => x
            | Ell.Inf => raise Fail "unexpected Inf"
        in
          Expect.eq R.toString ("37a1 xnCtx n=" ^ Int.toString n, expectedX, fn () => R./ (num, den))
        end

      (* Characteristic 2 division polynomials: y^2 + x*y = x^3 + x^2 + 1 / F_2 *)
      val f2 = FF.init (z 2, 1)
      val ctx2 = FF.fieldCtx f2
      val w2 = modelFfInts (f2, 1, 1, 0, 0, 1)
      fun ff2Poly (cs : int list) : FF.elt PolyCtx.poly =
        polyFromRingList (ctx2, List.map (fn c => FF.ofInt (f2, z c)) cs)

      (* 2. Tate & Weil pairings: cyclic E(F_q) = <P>, P = Q, strict ord(P) | m *)
      val f5 = FF.init (z 5, 1)
      val w5 = modelFfInts (f5, 0, 0, 0, 1, 2)
      val e5 = Ell.initFf (f5, w5)
      val p5 = ptFf (f5, 1, 2)
      val tateP5P5 = Ell.tatePairingFf (e5, p5, p5, z 4)

      val f31 = FF.init (z 31, 1)
      val ctx31 = FF.fieldCtx f31
      val w31 = modelFfInts (f31, 0, 0, 0, 1, 11)
      val p31 = ptFf (f31, 13, 19)
      val q31 = ptFf (f31, 24, 8)
      val p31x2 = Ell.mulCtx ctx31 (w31, p31, z 2)
      val w31_3 = Ell.weilPairingCtx ctx31 (w31, p31, q31, z 3)
      val w31_6 = Ell.weilPairingCtx ctx31 (w31, p31, q31, z 6)
      val w31_dep6 = Ell.weilPairingCtx ctx31 (w31, p31, p31x2, z 6)
      val w31_self6 = Ell.weilPairingCtx ctx31 (w31, p31, p31, z 6)

      (* 3. Finite field point counting over F_{3^2}, F_{3^4}, F_{2^4}, F_{2^5}, and j=0, 1728 over F_{p^2} *)
      val f9 = FF.init (z 3, 2)
      val e9 = Ell.initFf (f9, modelFfInts (f9, 0, 0, 0, 1, 2))
      val f81 = FF.init (z 3, 4)
      val e81 = Ell.initFf (f81, modelFfInts (f81, 0, 0, 0, 1, 2))
      val f16 = FF.init (z 2, 4)
      val e16 = Ell.initFf (f16, modelFfInts (f16, 1, 1, 0, 0, 1))
      val f32 = FF.init (z 2, 5)
      val e32 = Ell.initFf (f32, modelFfInts (f32, 1, 1, 0, 0, 1))
      val f49 = FF.init (z 7, 2)
      val e49_j0 = Ell.initFf (f49, modelFfInts (f49, 0, 0, 0, 0, 1))
      val e49_j1728 = Ell.initFf (f49, modelFfInts (f49, 0, 0, 0, 1, 0))
      val f121 = FF.init (z 11, 2)
      val e121_j0 = Ell.initFf (f121, modelFfInts (f121, 0, 0, 0, 0, 1))

      (* 4. Wild p = 2, 3 rootNoLocal & rootNo fixes (all 5 PARI-verified cases) *)
      val wildRootCases = [
        ("243b2 p=3 fp=5 II*", (0, 0, 1, 0, ~61), z 3, ~1, 1),
        ("y^2=x^3+243 p=3 fp=5 II*", (0, 0, 0, 0, 243), z 3, 1, 1),
        ("112c3 p=2 fp=4 I*10", (0, ~1, 0, 72, 368), z 2, ~1, 1),
        ("112c4 p=2 fp=4 I*7", (0, ~1, 0, ~568, 4464), z 2, ~1, 1),
        ("192c5 p=2 fp=6 I*7", (0, 1, 0, ~1537, ~23713), z 2, 1, 1),
        ("192c6 p=2 fp=6 I*7", (0, 1, 0, 63, ~1377), z 2, 1, 1),
        ("128b1 p=2 fp=7 III*", (0, 1, 0, 3, ~5), z 2, ~1, 1),
        ("128d1 p=2 fp=7 III*", (0, ~1, 0, 3, 5), z 2, ~1, 1),
        ("256a2 p=2 fp=8 III*", (0, 1, 0, ~13, ~21), z 2, 1, ~1),
        ("256b2 p=2 fp=8 III*", (0, 0, 0, 8, 0), z 2, 1, ~1),
        ("y^2=x^3-8x p=2 fp=8 III*", (0, 0, 0, ~8, 0), z 2, ~1, 1)
      ]

      (* 5. minimalTwist fundamental discriminants *)
      val e11_12 = Ell.twist (e11, z 12)
      val e11_m3 = Ell.twist (e11, z ~3)
      val e11_5 = Ell.twist (e11, z 5)
      val e11_m4 = Ell.twist (e11, z ~4)
      val e11_m20 = Ell.twist (e11, z ~20)
      val e11_20nonMin = Ell.initQ {model = modelQInts (0, ~5, 0, ~250, ~2500), prec = 128}

      (* 6. Z/2 x Z/8 torsion (210e2) & isDivisible at Inf / negative n *)
      val e210e2 = Ell.initQ {model = modelQInts (1, 0, 0, ~1070, 7812), prec = 128}
      val tr210e2 = Ell.torsQ e210e2

      (* 7. Isogeny graph on non-minimal twists (121a1*5, 11a1*5) & CM d=-28 (49a2) *)
      val e121tw5 = Ell.initQ {model = modelQInts (~1, 6, ~5, ~740, ~9475), prec = 128}
      val iso121tw5 = Ell.isomatQ e121tw5
      val e11tw5 = Ell.initQ {model = modelQInts (0, ~5, ~5, ~250, ~2475), prec = 128}
      val iso11tw5 = Ell.isomatQ e11tw5
      val e49a2 = Ell.initQ {model = modelQInts (1, ~1, 0, ~37, ~78), prec = 128}
      val iso49a2 = Ell.isomatQ e49a2
    in
      (* Check divPolCtx n = 6, 7, 8 on 11a1 against PARI *)
      Expect.eq Int.toString ("11a1 divPol 6 deg", 19, fn () => Vector.length dp6 - 1);
      Expect.eq R.toString ("11a1 divPol 6 c0", R.fromIntInf (zi "~116467840419"), fn () => Vector.sub (dp6, 0));
      Expect.eq R.toString ("11a1 divPol 6 c1", R.fromIntInf (zi "~1478289308166"), fn () => Vector.sub (dp6, 1));
      Expect.eq R.toString ("11a1 divPol 6 lead", R.fromInt 12, fn () => Vector.sub (dp6, 19));

      Expect.eq Int.toString ("11a1 divPol 7 deg", 24, fn () => Vector.length dp7 - 1);
      Expect.eq R.toString ("11a1 divPol 7 c0", R.fromIntInf (zi "1231304971422901"), fn () => Vector.sub (dp7, 0));
      Expect.eq R.toString ("11a1 divPol 7 c1", R.fromIntInf (zi "2207441511783053"), fn () => Vector.sub (dp7, 1));
      Expect.eq R.toString ("11a1 divPol 7 lead", R.fromInt 7, fn () => Vector.sub (dp7, 24));

      Expect.eq Int.toString ("11a1 divPol 8 deg", 33, fn () => Vector.length dp8 - 1);
      Expect.eq R.toString ("11a1 divPol 8 c0", R.fromIntInf (zi "~606307163281179601441"), fn () => Vector.sub (dp8, 0));
      Expect.eq R.toString ("11a1 divPol 8 c1", R.fromIntInf (zi "~1982704906335212018444"), fn () => Vector.sub (dp8, 1));
      Expect.eq R.toString ("11a1 divPol 8 lead", R.fromInt 16, fn () => Vector.sub (dp8, 33));

      checkXn 6;
      checkXn 7;
      checkXn 8;

      (* Check char 2 divPolCtx n = 2..7 against PARI *)
      Expect.that ("char2 divPol 2", polyEq ctx2 (Ell.divPolCtx ctx2 (w2, 2), ff2Poly [0, 0, 1]));
      Expect.that ("char2 divPol 3", polyEq ctx2 (Ell.divPolCtx ctx2 (w2, 3), ff2Poly [1, 0, 0, 1, 1]));
      Expect.that ("char2 divPol 4", polyEq ctx2 (Ell.divPolCtx ctx2 (w2, 4), ff2Poly [0, 0, 0, 1, 0, 0, 0, 1]));
      Expect.that ("char2 divPol 5", polyEq ctx2 (Ell.divPolCtx ctx2 (w2, 5),
        ff2Poly [1, 0, 0, 1, 1, 1, 1, 0, 1, 0, 1, 1, 1]));
      Expect.that ("char2 divPol 6", polyEq ctx2 (Ell.divPolCtx ctx2 (w2, 6),
        ff2Poly [0, 0, 1, 0, 1, 0, 0, 0, 1, 0, 1, 0, 1, 0, 0, 0, 1, 0, 1]));
      Expect.that ("char2 divPol 7", polyEq ctx2 (Ell.divPolCtx ctx2 (w2, 7),
        ff2Poly [1, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0, 1]));
      expectMathError ("err-divPolCtx-budget", MathError.Budget,
        fn () => Ell.divPolCtx ratCtx (w11, 501));

      (* Check pairings *)
      Expect.eq IntInf.toString ("F_5 cyclic card = 4", z 4, fn () => Ell.cardFf (NONE, e5));
      Expect.that ("F_5 cyclic tatePairing(P, P, 4) = 2", tateP5P5 = FF.ofInt (f5, z 2));
      Expect.that ("F_31 weilPairing(p0, q0, 3) = 25", w31_3 = FF.ofInt (f31, z 25));
      Expect.that ("F_31 weilPairing(p0, q0, 6) = 5 = 25^2", w31_6 = FF.ofInt (f31, z 5));
      Expect.that ("F_31 weilPairing(p0, 2*p0, 6) = 1", w31_dep6 = FF.one f31);
      Expect.that ("F_31 weilPairing(p0, p0, 6) = 1", w31_self6 = FF.one f31);

      (* Check FF point counting over F_{3^2}, F_{3^4}, F_{2^4}, F_{2^5}, and j=0, 1728 over F_{p^2} *)
      Expect.eq IntInf.toString ("cardFf F_9 = 16", z 16, fn () => Ell.cardFf (NONE, e9));
      Expect.eq IntInf.toString ("cardFf F_81 = 64", z 64, fn () => Ell.cardFf (NONE, e81));
      Expect.eq IntInf.toString ("cardFf F_16 = 16", z 16, fn () => Ell.cardFf (NONE, e16));
      Expect.eq IntInf.toString ("cardFf F_32 = 22", z 22, fn () => Ell.cardFf (NONE, e32));
      Expect.eq IntInf.toString ("cardFf j=0 F_49 = 48", z 48, fn () => Ell.cardFf (NONE, e49_j0));
      Expect.eq IntInf.toString ("cardFf j=1728 F_49 = 64", z 64, fn () => Ell.cardFf (NONE, e49_j1728));
      Expect.eq IntInf.toString ("cardFf j=0 F_121 = 144", z 144, fn () => Ell.cardFf (NONE, e121_j0));

      (* Check wild p = 2, 3 rootNoLocal & global rootNo *)
      List.app (fn (lbl, (a1, a2, a3, a4, a6), p, expWp, expW) =>
        let
          val e = Ell.initQ {model = modelQInts (a1, a2, a3, a4, a6), prec = 64}
        in
          Expect.eq Int.toString (lbl ^ " local rootNo", expWp, fn () => Ell.rootNo (e, SOME p));
          Expect.eq Int.toString (lbl ^ " global rootNo", expW, fn () => Ell.rootNo (e, NONE))
        end) wildRootCases;

      (* Check minimalTwist returns fundamental discriminants *)
      Expect.eq IntInf.toString ("minimalTwist(11a1*12) = 12", z 12, fn () => Ell.minimalTwist e11_12);
      Expect.eq IntInf.toString ("minimalTwist(11a1*-3) = -3", z ~3, fn () => Ell.minimalTwist e11_m3);
      Expect.eq IntInf.toString ("minimalTwist(11a1*5) = 5", z 5, fn () => Ell.minimalTwist e11_5);
      Expect.eq IntInf.toString ("minimalTwist(11a1*-4) = -4", z ~4, fn () => Ell.minimalTwist e11_m4);
      Expect.eq IntInf.toString ("minimalTwist(11a1*-20) = -20", z ~20, fn () => Ell.minimalTwist e11_m20);
      Expect.eq IntInf.toString ("minimalTwist([0,-5,0,-250,-2500]) = 5", z 5, fn () => Ell.minimalTwist e11_20nonMin);

      (* Check Z/2 x Z/8 torsion & isDivisible *)
      Expect.eq IntInf.toString ("210e2 tors order = 16", z 16, fn () => AbelianGroup.order (#group tr210e2));
      Expect.that ("210e2 tors invariants = [2, 8]", AbelianGroup.invariants (#group tr210e2) = [z 2, z 8]);
      Expect.that ("isDivisible(11a1, Inf, 2) = SOME Inf",
        case Ell.isDivisible (e11, Ell.Inf, 2) of SOME Ell.Inf => true | _ => false);
      Expect.that ("isDivisible(11a1, Inf, -2) = SOME Inf",
        case Ell.isDivisible (e11, Ell.Inf, ~2) of SOME Ell.Inf => true | _ => false);
      Expect.that ("isDivisible(11a1, (5,5), -1) = SOME (5,-6)",
        case Ell.isDivisible (e11, ptQ (5, 5), ~1) of SOME pt => ptEq ratCtx (pt, ptQ (5, ~6)) | NONE => false);

      (* Check isogeny graph on non-minimal twists & CM d=-28 *)
      Expect.eq Int.toString ("isomatQ(121a1*5) count = 2", 2, fn () => List.length (#curves iso121tw5));
      Expect.eq IntInf.toString ("isomatQ(121a1*5) deg(0,1) = 11", z 11, fn () => IntMat.sub (#degrees iso121tw5, 0, 1));
      Expect.eq Int.toString ("isomatQ(11a1*5) count = 3", 3, fn () => List.length (#curves iso11tw5));
      Expect.eq IntInf.toString ("isomatQ(11a1*5) deg(0,1) = 5", z 5, fn () => IntMat.sub (#degrees iso11tw5, 0, 1));
      Expect.eq Int.toString ("isomatQ(49a2) count = 4", 4, fn () => List.length (#curves iso49a2));
      Expect.that ("isomatQ(49a2) has 2- and 7-isogenies",
        let
          val d = #degrees iso49a2
          val has2 = List.exists (fn j => IntMat.sub (d, 0, j) = z 2) [1, 2, 3]
          val has7 = List.exists (fn j => IntMat.sub (d, 0, j) = z 7) [1, 2, 3]
        in
          has2 andalso has7
        end)
    end

  val tests =
    Test.describe "math/curve/ell_alg_ff"
      [Test.it "generic-fieldctx" testGenericFieldCtx,
       Test.it "curves-over-q-reduction" testCurvesOverQReduction,
       Test.it "curves-over-q-tors-isom-ap" testCurvesOverQTorsionIsogenyAp,
       Test.it "finite-fields-and-sea" testFiniteFieldsAndSea,
       Test.it "number-field-and-errors" testNumberFieldAndErrors,
       Test.it "audit-regressions-alg-ff" testAuditRegressionsAlgFf]
end

structure EllAlgFfTestMain =
  Main (struct val name = "math/curve/ell_alg_ff" val tests = EllAlgFfTest.tests end)
val () = EllAlgFfTestMain.main ()
