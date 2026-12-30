(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/padic math/linalg math/realinf sparse/exact math/group math/nf *)
(* Pillar 5 acceptance suite for `GaloisFk` (H40) and `ArtinRep` (H48),
   cross-checked against live PARI/GP 2.15.4 and GAP 4.12.1. *)
structure GaloisArtinTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure PG = PermGroup
  structure GF = GaloisFk
  structure AR = ArtinRep

  val bdg = GF.defaultBudget
  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun descPoly (cs : int list) : IntPoly.t =
    IntPoly.fromDescCoeffs (List.map z cs)

  fun ascPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.eq Int.toString (label, expected, fn () => actual)

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.eq IntInf.toString (label, expected, fn () => actual)

  fun expectPairOpt (label : string, actual : (int * int) option, expected : (int * int) option) : unit =
    let
      fun fmt NONE = "NONE"
        | fmt (SOME (a, b)) = "SOME(" ^ Int.toString a ^ "T" ^ Int.toString b ^ ")"
    in
      Expect.eq fmt (label, expected, fn () => actual)
    end

  fun ballNearInt (label : string, b : CB.t, expected : int) : unit =
    let
      val diff = CB.abs 64 (CB.sub 64 (b, CB.fromInt expected))
      val up = BigFloat.toReal (BigFloat.ToPosInf, RB.mid diff) + Mag.toReal (RB.rad diff)
    in
      Expect.that (label ^ " (expected " ^ Int.toString expected ^ ", err=" ^ Real.toString up ^ ")",
        up < 1.0e~4)
    end

  fun sortIntInfs (xs : IntInf.int list) : IntInf.int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if IntInf.> (x, y) then y :: ins (x, ys) else x :: y :: ys
    in
      List.foldl ins [] xs
    end

  fun intInfListToStr (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  (* ---- 1. GaloisFk degrees 1..7 (ALL transitive groups deg 1..5 + key deg 6..7) ---- *)

  fun testGaloisLowDegrees () =
    let
      fun check (label, poly, expOrd, expTid, expEven) =
        let
          val g = GF.galoisGroupQ bdg poly
          val grp = GF.group g
          val frob = GF.frobenius g
        in
          expectIntInf (label ^ ": order", GF.order g, z expOrd);
          expectPairOpt (label ^ ": transitiveId", GF.transitiveId g, SOME expTid);
          Expect.eq Bool.toString (label ^ ": isEven", expEven, fn () => GF.isEven g);
          Expect.that (label ^ ": transitive", PG.isTransitive grp);
          Expect.that (label ^ ": frobenius in G", PG.member (grp, frob))
        end

      (* Degrees 1, 2, 3 *)
      val () = check ("deg1", descPoly [1, ~5], 1, (1, 1), true)
      val () = check ("deg2-C2", descPoly [1, 0, 1], 2, (2, 1), false)
      val () = check ("deg3-C3", descPoly [1, 0, ~3, 1], 3, (3, 1), true)
      val () = check ("deg3-S3", descPoly [1, 0, 0, ~2], 6, (3, 2), false)

      (* Degree 4: ALL 5 transitive groups (C4, V4, D4, A4, S4) *)
      val () = check ("deg4-C4", descPoly [1, 1, 1, 1, 1], 4, (4, 1), false)
      val () = check ("deg4-V4", descPoly [1, 0, 0, 0, 1], 4, (4, 2), true)
      val () = check ("deg4-D4", descPoly [1, 0, 0, 0, ~2], 8, (4, 3), false)
      val () = check ("deg4-A4", descPoly [1, 0, 0, 8, 12], 12, (4, 4), true)
      val () = check ("deg4-S4", descPoly [1, 0, 0, 1, 1], 24, (4, 5), false)

      (* Degree 5: ALL 5 transitive groups (C5, D5, F20, A5, S5) *)
      val () = check ("deg5-C5", descPoly [1, 1, ~4, ~3, 3, 1], 5, (5, 1), true)
      val () = check ("deg5-D5", descPoly [1, 0, 0, 0, ~5, 12], 10, (5, 2), true)
      val () = check ("deg5-F20", descPoly [1, 0, 0, 0, 0, ~2], 20, (5, 3), false)
      val () = check ("deg5-A5", descPoly [1, 0, 0, 0, 20, 16], 60, (5, 4), true)
      val () = check ("deg5-S5", descPoly [1, 0, 0, 0, ~1, ~1], 120, (5, 5), false)

      (* Degree 6: C6, S3, D6, A4(6), S3 wr C2, PGL(2,5), A6, S6 *)
      val () = check ("deg6-C6", descPoly [1, 0, 0, 1, 0, 0, 1], 6, (6, 1), false)
      val () = check ("deg6-S3", descPoly [1, 0, 0, 0, 0, 0, 108], 6, (6, 2), false)
      val () = check ("deg6-D6", descPoly [1, 0, 0, 0, 0, 0, ~2], 12, (6, 3), false)
      val () = check ("deg6-A4", descPoly [1, 0, 0, 0, ~3, 0, ~1], 12, (6, 4), true)
      val () = check ("deg6-S3wrC2", descPoly [1, 0, ~2, ~2, 1, 2, ~1], 72, (6, 13), false)
      val () = check ("deg6-PGL25", descPoly [1, 2, 3, 4, 5, 6, 7], 120, (6, 14), false)
      val () = check ("deg6-A6", descPoly [1, 0, 0, 0, 0, 24, ~20], 360, (6, 15), true)
      val () = check ("deg6-S6", descPoly [1, 0, 0, 0, 0, ~1, ~1], 720, (6, 16), false)

      (* Degree 7: PSL(2,7) order 168 + S7 order 5040 *)
      val () = check ("deg7-PSL27", descPoly [1, 0, 0, 0, 0, 0, ~7, 3], 168, (7, 5), true)
      val () = check ("deg7-S7", descPoly [1, 0, 0, 0, 0, 0, ~1, ~1], 5040, (7, 7), false)
    in
      ()
    end

  (* ---- 2. GaloisFk Degree 8..12 (C8, C2xC4, Q8, QD16, C2 wr C4, PSL(2,7), S8, S9..S12, Phi36, x^12-2) ---- *)

  fun testGaloisHigherDegrees () =
    let
      fun check (label, poly, expOrd, expTidOpt, expEven) =
        let
          val g = GF.galoisGroupQ bdg poly
          val grp = GF.group g
        in
          expectIntInf (label ^ ": order", GF.order g, expOrd);
          (case expTidOpt of
             SOME tid => expectPairOpt (label ^ ": transitiveId", GF.transitiveId g, SOME tid)
           | NONE => ());
          Expect.eq Bool.toString (label ^ ": isEven", expEven, fn () => GF.isEven g);
          Expect.that (label ^ ": transitive", PG.isTransitive grp);
          Expect.that (label ^ ": frobenius in G", PG.member (grp, GF.frobenius g))
        end

      (* Degree 8: C8, C2xC4, Q8, QD16, D4xC2, [4^2]2, C2 wr C4, PSL(2,7), S8 *)
      val () = check ("deg8-C8", descPoly [1, 1, ~7, ~6, 15, 10, ~10, ~4, 1], z 8, SOME (8, 1), false)
      val () = check ("deg8-C2xC4", descPoly [1, 0, 0, 0, 0, 0, 0, 0, 1], z 8, SOME (8, 2), true)
      val () = check ("deg8-Q8", descPoly [1, 0, ~12, 0, 36, 0, ~36, 0, 9], z 8, SOME (8, 5), true)
      val () = check ("deg8-QD16", descPoly [1, 0, 0, 0, 0, 0, 0, 0, ~2], z 16, SOME (8, 8), false)
      val () = check ("deg8-D4xC2", descPoly [1, 0, 0, 0, ~2, 0, 0, 0, 9], z 16, SOME (8, 9), true)
      val () = check ("deg8-32", descPoly [1, 0, 0, 0, ~2, 0, 0, 0, 2], z 32, SOME (8, 17), false)
      val () = check ("deg8-C2wrC4", descPoly [1, 0, ~4, 0, 2, 0, 4, 0, ~1], z 64, SOME (8, 27), false)
      val () = check ("deg8-PSL27", descPoly [1, ~4, 7, ~7, 7, ~7, 7, 5, 1], z 168, SOME (8, 37), true)
      val () = check ("deg8-S8", descPoly [1, 0, 0, 0, 0, 0, 0, ~1, ~1], z 40320, SOME (8, 50), false)

      (* Degrees 9, 10, 11, 12 *)
      val () = check ("deg9-S9", descPoly [1, 0, 0, 0, 0, 0, 0, 0, ~1, ~1], z 362880, SOME (9, 34), false)
      val () = check ("deg10-C10", SpecialPoly.cyclo 11, z 10, SOME (10, 1), false)
      val () = check ("deg10-S10", descPoly [1, 0, 0, 0, 0, 0, 0, 0, 0, ~1, ~1], z 3628800, SOME (10, 45), false)
      val () = check ("deg11-S11", descPoly [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, ~1, ~1], z 39916800, SOME (11, 8), false)
      val () = check ("deg12-Phi36", descPoly [1, 0, 0, 0, 0, 0, ~1, 0, 0, 0, 0, 0, 1], z 12, NONE, true)
      val () = check ("deg12-x12-2", descPoly [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ~2], z 48, NONE, false)
      val () = check ("deg12-S12", descPoly [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ~1, ~1],
                      IntInf.fromInt 479001600, SOME (12, 301), false)
    in
      ()
    end

  (* ---- 3. Galois Subfields, Number-Field Galois, and Function-Field Galois ---- *)

  fun testGaloisSubfieldsAndExtensions () =
    let
      (* Subfields of x^4 - 2 (D4): Q, Q(sqrt(2)), Q(2^(1/4)) *)
      val g4 = GF.galoisGroupQ bdg (descPoly [1, 0, 0, 0, ~2])
      val sfs4 = GF.galoisSubfields bdg g4
      val () = expectInt ("x4-2 subfields count", List.length sfs4, 3)
      val f4Rat = RatPoly.fromIntPoly (GF.poly g4)
      fun verifySubfield (fRat : RatPoly.t) (sf : GF.subfield_entry) : bool =
        let
          val gRat = RatPoly.fromIntPoly (#poly sf)
          val emb = #embedding sf
          fun evalMod (p, arg) =
            let
              val d = RatPoly.degree p
              fun go (i, acc) =
                if i < 0 then acc
                else go (i - 1, #2 (RatPoly.divRem (RatPoly.add (RatPoly.mul (acc, arg),
                       RatPoly.const (RatPoly.coeff (p, i))), fRat)))
            in
              if d < 0 then RatPoly.zero else go (d, RatPoly.zero)
            end
        in
          RatPoly.isZero (evalMod (gRat, emb))
        end
      val () = Expect.that ("x4-2 all subfields satisfy g(emb) = 0 mod f",
        List.all (verifySubfield f4Rat) sfs4)

      (* Subfields of x^8 + 1 (C2 x C4): 1 + 3 + 3 + 1 = 8 subfields! *)
      val g8 = GF.galoisGroupQ bdg (descPoly [1, 0, 0, 0, 0, 0, 0, 0, 1])
      val sfs8 = GF.galoisSubfields bdg g8
      val () = expectInt ("x8+1 subfields count", List.length sfs8, 8)
      val f8Rat = RatPoly.fromIntPoly (GF.poly g8)
      val () = Expect.that ("x8+1 all 8 subfields verified",
        List.all (verifySubfield f8Rat) sfs8)

      (* Relative Galois group over number fields K *)
      val kSqrtNeg3 = Nf.init {poly = descPoly [1, 0, 3], prec = 64, partialMaxOrder = false}
      val kI = Nf.init {poly = descPoly [1, 0, 1], prec = 64, partialMaxOrder = false}
      val kSqrt2 = Nf.init {poly = descPoly [1, 0, ~2], prec = 64, partialMaxOrder = false}
      fun constPolyNf (k, cs) =
        Vector.fromList (List.map (fn c => Nf.algToBasis (k, RatPoly.const (R.fromInt c))) cs)
      (* y^3 - 2 over Q(sqrt(-3)) -> C3 (order 3, since zeta_3 in K!) *)
      val rNf1 = GF.galoisGroupNf bdg (kSqrtNeg3, constPolyNf (kSqrtNeg3, [~2, 0, 0, 1]))
      val () = expectIntInf ("Gal(y^3-2 / Q(sqrt(-3))) = C3", #order rNf1, z 3)
      (* y^3 - 2 over Q(sqrt(2)) -> S3 (order 6) *)
      val rNf2 = GF.galoisGroupNf bdg (kSqrt2, constPolyNf (kSqrt2, [~2, 0, 0, 1]))
      val () = expectIntInf ("Gal(y^3-2 / Q(sqrt(2))) = S3", #order rNf2, z 6)
      (* y^4 - 3 over Q(i) -> C4 (order 4, since i in Q(i)!) *)
      val rNf3 = GF.galoisGroupNf bdg (kI, constPolyNf (kI, [~3, 0, 0, 0, 1]))
      val () = expectIntInf ("Gal(y^4-3 / Q(i)) = C4", #order rNf3, z 4)
      (* y^4 - 3 over Q(sqrt(2)) -> D4 (order 8) *)
      val rNf4 = GF.galoisGroupNf bdg (kSqrt2, constPolyNf (kSqrt2, [~3, 0, 0, 0, 1]))
      val () = expectIntInf ("Gal(y^4-3 / Q(sqrt(2))) = D4", #order rNf4, z 8)

      (* Function-field Galois groups over Q(t) *)
      val qCtx = RingCtx.ratFieldCtx
      fun rfConst c = RatFunc.make qCtx (Vector.fromList [R.fromInt c], Vector.fromList [R.one])
      val rfT = RatFunc.make qCtx (Vector.fromList [R.zero, R.one], Vector.fromList [R.one])
      val rfNegT = RatFunc.neg qCtx rfT
      (* y^3 - t over Q(t) -> S3 (order 6) *)
      val rFF1 = GF.galoisGroupFunField bdg (Vector.fromList [rfNegT, rfConst 0, rfConst 0, rfConst 1])
      val () = expectIntInf ("Gal(y^3-t / Q(t)) = S3", #order rFF1, z 6)
      (* y^4 - t over Q(t) -> D4 (order 8) *)
      val rFF2 = GF.galoisGroupFunField bdg (Vector.fromList [rfNegT, rfConst 0, rfConst 0, rfConst 0, rfConst 1])
      val () = expectIntInf ("Gal(y^4-t / Q(t)) = D4", #order rFF2, z 8)
      (* y^4 + t*y + 1 over Q(t) -> S4 (order 24) *)
      val rFF3 = GF.galoisGroupFunField bdg (Vector.fromList [rfConst 1, rfT, rfConst 0, rfConst 0, rfConst 1])
      val () = expectIntInf ("Gal(y^4+t*y+1 / Q(t)) = S4", #order rFF3, z 24)

      (* Function-field Galois over F_5(t): y^3 - t -> S3 (order 6, 3 does not divide 5-1) *)
      val ff5 = FiniteField.init (z 5, 1)
      val ff5Ctx = FiniteField.finiteFieldCtx ff5
      val f5 = #field ff5Ctx
      fun f5Const c = RatFunc.make f5 (Vector.fromList [FiniteField.ofInt (ff5, z c)], Vector.fromList [FiniteField.one ff5])
      val f5NegT = RatFunc.make f5 (Vector.fromList [FiniteField.zero ff5, FiniteField.ofInt (ff5, z 4)], Vector.fromList [FiniteField.one ff5])
      val rFF5 = GF.galoisGroupFunFieldFF bdg (ff5Ctx, Vector.fromList [f5NegT, f5Const 0, f5Const 0, f5Const 1])
      val () = expectIntInf ("Gal(y^3-t / F_5(t)) = S3", #order rFF5, z 6)
    in
      ()
    end

  (* ---- 4. ArtinRep: S3 (x^3-2), D4 (x^4-2), S4 (x^4+x+1), and Q8 (W=+1 and W=-1) ---- *)

  fun testArtinS3 () =
    let
      (* x^3 - 2: S3, splitting disc = -34992 = -2^4 * 3^7, field disc = -108 *)
      val ctx = AR.initField bdg 128 (descPoly [1, 0, 0, ~2])
      val reps = AR.irredReps ctx
      val () = expectInt ("S3: 3 irred reps", List.length reps, 3)

      val conds = sortIntInfs (List.map AR.conductor reps)
      val () = Expect.eq intInfListToStr ("S3: conductors [1, 3, 108]",
                 [z 1, z 3, z 108], fn () => conds)

      (* Conductor-Discriminant Formula: prod N(chi)^chi(1) = 34992 *)
      val cdProd = List.foldl (fn (r, acc) =>
        IntInf.* (acc, IntInf.pow (AR.conductor r, AR.degree r))) (z 1) reps
      val () = expectIntInf ("S3: Conductor-Discriminant = 34992", cdProd, z 34992)

      (* Regular rep conductor = 34992; Permutation rep conductor = 108 *)
      val () = expectIntInf ("S3: regRep conductor = 34992", AR.conductor (AR.regularRep ctx), z 34992)
      val () = expectIntInf ("S3: permRep conductor = 108", AR.conductor (AR.permRep ctx), z 108)

      (* 2D irreducible representation *)
      val rho2 = Option.valOf (List.find (fn r => AR.degree r = 2) reps)
      val sgn = Option.valOf (List.find (fn r => AR.degree r = 1 andalso AR.conductor r = z 3) reps)
      val triv = AR.trivial ctx
      val () = expectIntInf ("S3 rho2 conductor = 108", AR.conductor rho2, z 108)
      val () = expectInt ("S3 rho2 condExp at 2", AR.conductorExponent (rho2, z 2), 2)
      val () = expectInt ("S3 rho2 condExp at 3", AR.conductorExponent (rho2, z 3), 3)
      val () = expectInt ("S3 rho2 swan at 2 (tame)", AR.swanConductor (rho2, z 2), 0)
      val () = expectInt ("S3 rho2 swan at 3 (wild)", AR.swanConductor (rho2, z 3), 1)
      val {dimPlus, dimMinus} = AR.complexConjEigenvalues rho2
      val () = expectInt ("S3 rho2 dimPlus = 1", dimPlus, 1)
      val () = expectInt ("S3 rho2 dimMinus = 1", dimMinus, 1)
      val () = expectInt ("S3 rho2 FS indicator = 1", AR.frobeniusSchurIndicator rho2, 1)
      val () = ballNearInt ("S3 rho2 rootNumber = +1", AR.rootNumber 64 rho2, 1)

      (* Exact Euler factors at ramified p=2,3 and unramified p=5,7,11,13 matching PARI lfunartin!
         PARI: a2=0, a3=0, a5=0, a7=-1, a11=0, a13=-1; at p=2,3 V^I = 0 so P_p(T) = 1;
         at p=5,11 Frob = transposition so P_p(T) = 1 - T^2;
         at p=7,13 Frob = 3-cycle so P_p(T) = 1 + T + T^2! *)
      val ef2 = Option.valOf (AR.eulerFactorRatOpt (rho2, z 2))
      val ef3 = Option.valOf (AR.eulerFactorRatOpt (rho2, z 3))
      val ef5 = Option.valOf (AR.eulerFactorRatOpt (rho2, z 5))
      val ef7 = Option.valOf (AR.eulerFactorRatOpt (rho2, z 7))
      val ef13 = Option.valOf (AR.eulerFactorRatOpt (rho2, z 13))
      val () = Expect.that ("S3 rho2 P_2(T) = 1", ef2 = RatPoly.one)
      val () = Expect.that ("S3 rho2 P_3(T) = 1", ef3 = RatPoly.one)
      val () = Expect.that ("S3 rho2 P_5(T) = 1 - T^2",
        ef5 = RatPoly.fromCoeffs (Vector.fromList [R.one, R.zero, R.fromInt (~1)]))
      val () = Expect.that ("S3 rho2 P_7(T) = 1 + T + T^2",
        ef7 = RatPoly.fromCoeffs (Vector.fromList [R.one, R.one, R.one]))
      val () = Expect.that ("S3 rho2 P_13(T) = 1 + T + T^2",
        ef13 = RatPoly.fromCoeffs (Vector.fromList [R.one, R.one, R.one]))

      (* Dirichlet coefficients a_1..a_20 matching PARI lfunan! *)
      val an = AR.dirichletCoeffs 64 (rho2, 20)
      val expectedAn = [1, 0, 0, 0, 0, 0, ~1, 0, 0, 0, 0, 0, ~1, 0, 0, 0, 0, 0, ~1, 0]
      val () = List.app (fn i =>
        ballNearInt ("S3 rho2 a_" ^ Int.toString (i + 1), Vector.sub (an, i), List.nth (expectedAn, i)))
        (List.tabulate (20, fn i => i))

      (* Representation algebra: rho2 (x) rho2 = 1 (+) sgn (+) rho2, det(rho2) = sgn *)
      val tens = AR.tensorProduct (rho2, rho2)
      val decomp = AR.decompose tens
      val () = expectInt ("S3 rho2 (x) rho2 has 3 constituents", List.length decomp, 3)
      val () = Expect.that ("S3 rho2 (x) rho2 all mult 1", List.all (fn (_, m) => m = 1) decomp)
      val detRho2 = AR.determinant 64 rho2
      val () = ballNearInt ("S3 <det(rho2), sgn> = 1", AR.innerProduct 64 (detRho2, sgn), 1)
      val () = ballNearInt ("S3 <permRep, 1 + rho2> = 2",
        AR.innerProduct 64 (AR.permRep ctx, AR.directSum (triv, rho2)), 2)

      (* LSeries bridge + functional equation check! *)
      val lspec = AR.toLSeriesSpec 64 rho2
      val ldata = LSeries.init 64 (lspec, {center = RB.fromRational 64 (R.make (z 1, z 2)),
                                           halfWidth = RB.fromRational 64 (R.make (z 1, z 2)),
                                           tMax = RB.one, derivOrder = 0})
      val feqErr = LSeries.checkFeq 64 (ldata, NONE)
      val () = Expect.that ("S3 rho2 LSeries functional equation check (< -20 bits, got " ^ Int.toString feqErr ^ ")",
        feqErr < ~20)
    in
      ()
    end

  fun testArtinD4 () =
    let
      (* x^4 - 2: D4, splitting disc = 2^24 = 16777216, field disc = -2048 *)
      val ctx = AR.initField bdg 128 (descPoly [1, 0, 0, 0, ~2])
      val reps = AR.irredReps ctx
      val () = expectInt ("D4: 5 irred reps", List.length reps, 5)
      val conds = sortIntInfs (List.map AR.conductor reps)
      val () = Expect.eq intInfListToStr ("D4: conductors [1, 4, 8, 8, 256]",
                 [z 1, z 4, z 8, z 8, z 256], fn () => conds)
      val cdProd = List.foldl (fn (r, acc) =>
        IntInf.* (acc, IntInf.pow (AR.conductor r, AR.degree r))) (z 1) reps
      val () = expectIntInf ("D4: Conductor-Discriminant = 2^24", cdProd, z 16777216)
      val () = expectIntInf ("D4: permRep conductor = 2048", AR.conductor (AR.permRep ctx), z 2048)

      val rho2 = Option.valOf (List.find (fn r => AR.degree r = 2) reps)
      val () = expectIntInf ("D4 rho2 conductor = 256", AR.conductor rho2, z 256)
      val {dimPlus, dimMinus} = AR.complexConjEigenvalues rho2
      val () = expectInt ("D4 rho2 dimPlus = 1", dimPlus, 1)
      val () = expectInt ("D4 rho2 dimMinus = 1", dimMinus, 1)
      val () = ballNearInt ("D4 rho2 rootNumber = +1", AR.rootNumber 64 rho2, 1)

      (* PARI: a_1..a_20 = [1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, -2, 0, 0, 0] *)
      val an = AR.dirichletCoeffs 64 (rho2, 20)
      val expectedAn = [1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, ~2, 0, 0, 0]
      val () = List.app (fn i =>
        ballNearInt ("D4 rho2 a_" ^ Int.toString (i + 1), Vector.sub (an, i), List.nth (expectedAn, i)))
        (List.tabulate (20, fn i => i))
    in
      ()
    end

  fun testArtinS4 () =
    let
      (* x^4 + x + 1: S4, disc = 229 (prime!), splitting disc = 229^12 *)
      val ctx = AR.initField bdg 128 (descPoly [1, 0, 0, 1, 1])
      val reps = AR.irredReps ctx
      val () = expectInt ("S4: 5 irred reps", List.length reps, 5)
      val conds = sortIntInfs (List.map AR.conductor reps)
      val () = Expect.eq intInfListToStr ("S4: conductors [1, 229, 229, 229, 52441]",
                 [z 1, z 229, z 229, z 229, z 52441], fn () => conds)
      val cdProd = List.foldl (fn (r, acc) =>
        IntInf.* (acc, IntInf.pow (AR.conductor r, AR.degree r))) (z 1) reps
      val () = expectIntInf ("S4: Conductor-Discriminant = 229^12", cdProd, IntInf.pow (z 229, 12))
      val () = expectIntInf ("S4: permRep conductor = 229", AR.conductor (AR.permRep ctx), z 229)

      (* Check 3D standard rep (conductor 229) and its sign twist (conductor 52441 = 229^2) *)
      val std3 = Option.valOf (List.find (fn r => AR.degree r = 3 andalso AR.conductor r = z 229) reps)
      val tw3 = Option.valOf (List.find (fn r => AR.degree r = 3 andalso AR.conductor r = z 52441) reps)
      val sgn = Option.valOf (List.find (fn r => AR.degree r = 1 andalso AR.conductor r = z 229) reps)
      val () = ballNearInt ("S4 <twist(std3, sgn), tw3> = 1",
        AR.innerProduct 64 (AR.twist (std3, sgn), tw3), 1)
      val {dimPlus, dimMinus} = AR.complexConjEigenvalues std3
      val () = expectInt ("S4 std3 dimPlus = 1", dimPlus, 1)
      val () = expectInt ("S4 std3 dimMinus = 2", dimMinus, 2)
      (* PARI: std3 a_2 = -1, a_3 = 0, a_5 = 0, a_7 = -1, a_11 = 0, a_13 = -1 *)
      val an = AR.dirichletCoeffs 64 (std3, 15)
      val () = ballNearInt ("S4 std3 a_2 = -1", Vector.sub (an, 1), ~1)
      val () = ballNearInt ("S4 std3 a_3 = 0", Vector.sub (an, 2), 0)
      val () = ballNearInt ("S4 std3 a_5 = 0", Vector.sub (an, 4), 0)
      val () = ballNearInt ("S4 std3 a_7 = -1", Vector.sub (an, 6), ~1)
      val () = ballNearInt ("S4 std3 a_13 = -1", Vector.sub (an, 12), ~1)
      (* Ramified prime p = 229: Euler factor has degree dim(V^{I_229}) = 2! *)
      val ef229 = Option.valOf (AR.eulerFactorRatOpt (std3, z 229))
      val () = expectInt ("S4 std3 deg P_229(T) = 2", RatPoly.degree ef229, 2)
    in
      ()
    end

  fun testArtinQ8SymplecticAndConstructors () =
    let
      (* 1. Totally real Q8: x^8 - 12x^6 + 36x^4 - 36x^2 + 9 -> cond 2304, FS = -1, W = +1 *)
      val ctxReal = AR.initField bdg 128 (descPoly [1, 0, ~12, 0, 36, 0, ~36, 0, 9])
      val repsR = AR.irredReps ctxReal
      val () = expectInt ("Q8(real): 5 irred reps", List.length repsR, 5)
      val condsR = sortIntInfs (List.map AR.conductor repsR)
      val () = Expect.eq intInfListToStr ("Q8(real): conductors [1, 8, 12, 24, 2304]",
                 [z 1, z 8, z 12, z 24, z 2304], fn () => condsR)
      val sympR = Option.valOf (List.find (fn r => AR.degree r = 2) repsR)
      val () = expectInt ("Q8(real) 2D FS indicator = -1 (symplectic)", AR.frobeniusSchurIndicator sympR, ~1)
      val {dimPlus = dpR, dimMinus = dmR} = AR.complexConjEigenvalues sympR
      val () = expectInt ("Q8(real) 2D dimPlus = 2", dpR, 2)
      val () = expectInt ("Q8(real) 2D dimMinus = 0", dmR, 0)
      val () = ballNearInt ("Q8(real) 2D rootNumber = +1", AR.rootNumber 64 sympR, 1)

      (* 2. Totally complex Frohlich Q8: x^8 + 72x^6 + 180x^4 + 144x^2 + 36 -> cond 2304, FS = -1, W = -1! *)
      val ctxCplx = AR.initField bdg 128 (descPoly [1, 0, 72, 0, 180, 0, 144, 0, 36])
      val repsC = AR.irredReps ctxCplx
      val condsC = sortIntInfs (List.map AR.conductor repsC)
      val () = Expect.eq intInfListToStr ("Q8(cplx): conductors [1, 8, 12, 24, 2304]",
                 [z 1, z 8, z 12, z 24, z 2304], fn () => condsC)
      val sympC = Option.valOf (List.find (fn r => AR.degree r = 2) repsC)
      val () = expectInt ("Q8(cplx) 2D FS indicator = -1 (symplectic)", AR.frobeniusSchurIndicator sympC, ~1)
      val {dimPlus = dpC, dimMinus = dmC} = AR.complexConjEigenvalues sympC
      val () = expectInt ("Q8(cplx) 2D dimPlus = 0", dpC, 0)
      val () = expectInt ("Q8(cplx) 2D dimMinus = 2", dmC, 2)
      val () = ballNearInt ("Q8(cplx) 2D Frohlich rootNumber = -1", AR.rootNumber 64 sympC, ~1)

      (* 3. fromQuadraticField *)
      val qNeg3 = AR.fromQuadraticField bdg 128 (z ~3)
      val () = expectIntInf ("Quad(-3) conductor = 3", AR.conductor qNeg3, z 3)
      val {dimPlus = qdp, dimMinus = qdm} = AR.complexConjEigenvalues qNeg3
      val () = expectInt ("Quad(-3) dimPlus = 0", qdp, 0)
      val () = expectInt ("Quad(-3) dimMinus = 1", qdm, 1)
      val () = ballNearInt ("Quad(-3) rootNumber = +1", AR.rootNumber 64 qNeg3, 1)
      val q5 = AR.fromQuadraticField bdg 128 (z 5)
      val () = expectIntInf ("Quad(5) conductor = 5", AR.conductor q5, z 5)
      val () = Expect.that ("Quad(5) P_2(T) = 1 + T",
        Option.valOf (AR.eulerFactorRatOpt (q5, z 2)) =
        RatPoly.fromCoeffs (Vector.fromList [R.one, R.one]))

      (* 4. fromDirichletChar: order 4 character mod 5 (non-self-dual!) *)
      val g5 = ZnStar.init (z 5)
      val chi5 = ZnStar.conreyChar (g5, z 2)
      val repDir = AR.fromDirichletChar bdg 128 (g5, chi5)
      val () = expectIntInf ("Dirichlet mod 5 cond = 5", AR.conductor repDir, z 5)
      val () = Expect.that ("Dirichlet mod 5 not self-dual", not (AR.isSelfDual repDir))
      val wDir = AR.rootNumber 64 repDir
      val tau5 = ZnStar.charGauss 64 (g5, chi5, z 1)
      val wExp = CB.divide 64 (tau5, CB.mulI (CB.fromRealBall (RB.sqrt 64 (RB.fromInt 5))))
      val wDiff = CB.abs 64 (CB.sub 64 (wDir, wExp))
      val () = Expect.that ("Dirichlet mod 5 rootNumber matches Gauss sum",
        BigFloat.toReal (BigFloat.ToPosInf, RB.mid wDiff) + Mag.toReal (RB.rad wDiff) < 1.0e~6)

      (* 5. Induction & Restriction Frobenius Reciprocity on S3 *)
      val ctxS3 = AR.initField bdg 128 (descPoly [1, 0, 0, ~2])
      val grpS3 = AR.galoisGroup ctxS3
      val stab1 = PG.stabilizer bdg (grpS3, 1)
      val indTriv = AR.induction bdg (ctxS3, stab1, fn _ => CB.one)
      val () = ballNearInt ("S3 <Ind_{C2}^{S3}(1), permRep> = 2",
        AR.innerProduct 64 (indTriv, AR.permRep ctxS3), 2)
      val rho2 = Option.valOf (List.find (fn r => AR.degree r = 2) (AR.irredReps ctxS3))
      val res = AR.restriction bdg (rho2, stab1)
      val () = expectInt ("S3 Res_{C2}(rho2) has 2 classes", List.length (#classes res), 2)
      (* lSeriesData record *)
      val ldat = AR.lSeriesData rho2
      val () = expectIntInf ("lSeriesData conductor = 108", #conductor ldat, z 108)
      val () = Expect.that ("lSeriesData gammaShifts = [0, 1]", #gammaShifts ldat = [0, 1])
      val () = expectInt ("lSeriesData degree = 2", #degree ldat, 2)
      val () = Expect.that ("lSeriesData isSelfDual", #isSelfDual ldat)
    in
      ()
    end

  val tests =
    Test.describe "math/nf/galois_artin"
      [Test.it "galois-fk-low-degrees" testGaloisLowDegrees,
       Test.it "galois-fk-higher-degrees" testGaloisHigherDegrees,
       Test.it "galois-fk-subfields-nf-funfield" testGaloisSubfieldsAndExtensions,
       Test.it "artin-rep-s3" testArtinS3,
       Test.it "artin-rep-d4" testArtinD4,
       Test.it "artin-rep-s4" testArtinS4,
       Test.it "artin-rep-q8-symplectic-and-constructors" testArtinQ8SymplecticAndConstructors]
end

structure GaloisArtinTestMain =
  Main (struct val name = "math/nf/galois_artin" val tests = GaloisArtinTest.tests end)
val () = GaloisArtinTestMain.main ()
