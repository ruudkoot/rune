(* libraries: test/unit rational math/algebra math/nt math/poly math/linalg math/realinf math/nf math/curve math/modform *)
(* M26 black-box acceptance tests for lib/math/modform Part 1: ModForm Core. *)

structure ModFormCoreTest =
struct
  structure R = Rational
  structure Z = IntInf
  structure IP = IntPoly
  structure RP = RatPoly
  structure RM = RatMat
  structure IM = IntMat
  structure RB = RealBall
  structure CB = ComplexBall
  structure ZS = ZnStar
  structure MF = ModForm

  fun z (n : int) : Z.int = Z.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun ratVec (xs : R.t list) : R.t vector = Vector.fromList xs

  fun trivGroup (n : int) : ZS.group * ZS.dchar =
    let
      val g = ZS.init (z n)
    in
      (g, ZS.conreyChar (g, z 1))
    end

  fun conrey (n : int, m : int) : ZS.group * ZS.dchar =
    let
      val g = ZS.init (z n)
    in
      (g, ZS.conreyChar (g, z m))
    end

  fun mkParams (n : int, w : R.t, neb : ZS.group * ZS.dchar) : MF.params =
    {level = n, weight = w, nebentypus = neb}

  fun mkTrivParams (n : int, k : int) : MF.params =
    mkParams (n, R.fromInt k, trivGroup n)

  fun mkHalfParams (n : int, num : int) : MF.params =
    mkParams (n, q (num, 2), trivGroup n)

  fun ratPolyAsRat (p : RP.t) : R.t option =
    if RP.isZero p then SOME R.zero
    else if RP.degree p = 0 then SOME (RP.coeff (p, 0))
    else NONE

  fun expectRatCoef (label : string, expected : R.t, p : RP.t) : unit =
    case ratPolyAsRat p of
      SOME r => Expect.eq R.toString (label, expected, fn () => r)
    | NONE => Expect.that (label ^ ": expected degree <= 0 RatPoly, got " ^ RP.toString ("y", p), false)

  fun expectIntCoefs (label : string, expected : int list, f : MF.form) : unit =
    let
      val n = List.length expected - 1
      val got = MF.coefs (f, n, NONE)
      fun checkIdx i =
        expectRatCoef (label ^ "[" ^ Int.toString i ^ "]",
          R.fromInt (List.nth (expected, i)),
          Vector.sub (got, i))
    in
      Expect.eq Int.toString (label ^ " len", List.length expected, fn () => Vector.length got);
      List.tabulate (List.length expected, checkIdx);
      ()
    end

  fun expectRatCoefs (label : string, expected : R.t list, f : MF.form) : unit =
    let
      val n = List.length expected - 1
      val got = MF.coefs (f, n, NONE)
      fun checkIdx i =
        expectRatCoef (label ^ "[" ^ Int.toString i ^ "]",
          List.nth (expected, i),
          Vector.sub (got, i))
    in
      Expect.eq Int.toString (label ^ " len", List.length expected, fn () => Vector.length got);
      List.tabulate (List.length expected, checkIdx);
      ()
    end

  fun evalIntPolyC (prec : int, p : IP.t, zVal : CB.t) : CB.t =
    let
      val d = IP.degree p
      fun loop (k, acc) =
        if k < 0 then acc
        else
          let
            val ck = CB.fromIntInf (IP.coeff (p, k))
          in
            loop (k - 1, CB.add prec (CB.mul prec (acc, zVal), ck))
          end
    in
      if d < 0 then CB.zero else loop (d, CB.zero)
    end

  fun complexBallClose (prec : int, tolExp : int, actual : CB.t, expected : CB.t) : bool =
    let
      val diff = CB.abs prec (CB.sub prec (actual, expected))
      val tol = RB.mul2Exp (RB.one, z tolExp)
    in
      CB.isFinite actual andalso RB.provablyLe (diff, tol)
    end

  fun expectComplexClose (label : string, prec : int, tolExp : int, actual : CB.t, expected : CB.t) : unit =
    if complexBallClose (prec, tolExp, actual, expected) then Expect.that (label, true)
    else Expect.that (label ^ ": actual=" ^ CB.toString {digits = 20, mode = RB.FmtBall} actual ^
      ", expected=" ^ CB.toString {digits = 20, mode = RB.FmtBall} expected, false)

  fun polyModEqZero (p : RP.t, modPoly : RP.t) : bool =
    let
      val (_, rem) = RP.divRem (p, modPoly)
    in
      RP.isZero rem
    end

  fun evalRatPolyAtPoly (polyCoeffs : R.t list, arg : RP.t) : RP.t =
    let
      fun loop ([], acc) = acc
        | loop (c :: cs, acc) = loop (cs, RP.add (RP.mul (acc, arg), RP.const c))
    in
      loop (polyCoeffs, RP.zero)
    end

  fun tryBlock (label : string, f : unit -> unit) : unit =
    f ()
    handle MathError.Error e => Expect.that (label ^ ": " ^ MathError.format e, false)
         | ex => Expect.that (label ^ ": raised " ^ exnMessage ex, false)

  fun testDimensionsAndSturm () =
    let
      val p0_1 = mkTrivParams (1, 0)
      val p1_23 = mkParams (23, R.fromInt 1, conrey (23, 22))
      val p2_1 = mkTrivParams (1, 2)
      val p2_11 = mkTrivParams (11, 2)
      val p2_22 = mkTrivParams (22, 2)
      val p2_23 = mkTrivParams (23, 2)
      val p2_37 = mkTrivParams (37, 2)
      val p4_1 = mkTrivParams (1, 4)
      val p12_1 = mkTrivParams (1, 12)
      val p24_1 = mkTrivParams (1, 24)
      val p2_13_chi4 = mkParams (13, R.fromInt 2, conrey (13, 4))
      val p2_13_chi3 = mkParams (13, R.fromInt 2, conrey (13, 3))
      val p3_7_chi6 = mkParams (7, R.fromInt 3, conrey (7, 6))
      val p4_5_chi4 = mkParams (5, R.fromInt 4, conrey (5, 4))
      val ph_12_4 = mkHalfParams (4, 1)
      val ph_12_12 = mkHalfParams (12, 1)
      val ph_12_36 = mkHalfParams (36, 1)
      val ph_32_12 = mkHalfParams (12, 3)
      val ph_52_4 = mkHalfParams (4, 5)
      val ph_52_12 = mkHalfParams (12, 5)
      val p1_46 = mkParams (46, R.fromInt 1, conrey (46, 45))
      val p1_124 = mkParams (124, R.fromInt 1, conrey (124, 67))
      val p2_65 = mkParams (65, R.fromInt 2, conrey (65, 2))
      val p3_23 = mkParams (23, R.fromInt 3, conrey (23, 22))
      val p3_4 = mkParams (4, R.fromInt 3, conrey (4, 3))

      val dimCases = [
        ("dim M_0(1) full", p0_1, MF.FullSpace, 1),
        ("dim S_0(1) cusp", p0_1, MF.Cuspidal, 0),
        ("dim S_0(1) new", p0_1, MF.NewCuspidal, 0),
        ("dim E_0(1) eis", p0_1, MF.Eisenstein, 1),
        ("dim M_1(23,-23) full", p1_23, MF.FullSpace, 2),
        ("dim S_1(23,-23) cusp", p1_23, MF.Cuspidal, 1),
        ("dim S_1(23,-23) new", p1_23, MF.NewCuspidal, 1),
        ("dim S_1(23,-23) old", p1_23, MF.OldCuspidal, 0),
        ("dim E_1(23,-23) eis", p1_23, MF.Eisenstein, 1),
        ("dim S_1(23,-23) dihedral", p1_23, MF.DihedralWeight1, 1),
        ("dim M_2(1) full", p2_1, MF.FullSpace, 0),
        ("dim M_2(11) full", p2_11, MF.FullSpace, 2),
        ("dim S_2(11) cusp", p2_11, MF.Cuspidal, 1),
        ("dim S_2(11) new", p2_11, MF.NewCuspidal, 1),
        ("dim E_2(11) eis", p2_11, MF.Eisenstein, 1),
        ("dim S_2(22) new", p2_22, MF.NewCuspidal, 0),
        ("dim S_2(22) cusp", p2_22, MF.Cuspidal, 2),
        ("dim S_2(22) old", p2_22, MF.OldCuspidal, 2),
        ("dim E_2(22) eis", p2_22, MF.Eisenstein, 3),
        ("dim M_2(22) full", p2_22, MF.FullSpace, 5),
        ("dim S_2(23) new", p2_23, MF.NewCuspidal, 2),
        ("dim S_2(37) new", p2_37, MF.NewCuspidal, 2),
        ("dim M_4(1) full", p4_1, MF.FullSpace, 1),
        ("dim S_4(1) cusp", p4_1, MF.Cuspidal, 0),
        ("dim E_4(1) eis", p4_1, MF.Eisenstein, 1),
        ("dim M_12(1) full", p12_1, MF.FullSpace, 2),
        ("dim S_12(1) cusp", p12_1, MF.Cuspidal, 1),
        ("dim S_12(1) new", p12_1, MF.NewCuspidal, 1),
        ("dim M_24(1) full", p24_1, MF.FullSpace, 3),
        ("dim S_24(1) cusp", p24_1, MF.Cuspidal, 2),
        ("dim S_24(1) new", p24_1, MF.NewCuspidal, 2),
        ("dim M_2(13,chi4) new", p2_13_chi4, MF.NewCuspidal, 1),
        ("dim M_2(13,chi4) eis", p2_13_chi4, MF.Eisenstein, 2),
        ("dim M_2(13,chi4) full", p2_13_chi4, MF.FullSpace, 3),
        ("dim M_2(13,chi3) cusp", p2_13_chi3, MF.Cuspidal, 0),
        ("dim M_2(13,chi3) eis", p2_13_chi3, MF.Eisenstein, 2),
        ("dim M_2(13,chi3) full", p2_13_chi3, MF.FullSpace, 2),
        ("dim M_3(7,-7) new", p3_7_chi6, MF.NewCuspidal, 1),
        ("dim M_3(7,-7) eis", p3_7_chi6, MF.Eisenstein, 2),
        ("dim M_3(7,-7) full", p3_7_chi6, MF.FullSpace, 3),
        ("dim M_4(5,5) cusp", p4_5_chi4, MF.Cuspidal, 0),
        ("dim M_4(5,5) eis", p4_5_chi4, MF.Eisenstein, 2),
        ("dim M_4(5,5) full", p4_5_chi4, MF.FullSpace, 2),
        ("dim S_1/2(4)", ph_12_4, MF.Cuspidal, 0),
        ("dim E_1/2(4)", ph_12_4, MF.Eisenstein, 1),
        ("dim M_1/2(4)", ph_12_4, MF.FullSpace, 1),
        ("dim S_1/2(12)", ph_12_12, MF.Cuspidal, 0),
        ("dim E_1/2(12)", ph_12_12, MF.Eisenstein, 1),
        ("dim M_1/2(12)", ph_12_12, MF.FullSpace, 1),
        ("dim S_1/2(36)", ph_12_36, MF.Cuspidal, 0),
        ("dim E_1/2(36)", ph_12_36, MF.Eisenstein, 2),
        ("dim M_1/2(36)", ph_12_36, MF.FullSpace, 2),
        ("dim S_3/2(12)", ph_32_12, MF.Cuspidal, 0),
        ("dim E_3/2(12)", ph_32_12, MF.Eisenstein, 3),
        ("dim M_3/2(12)", ph_32_12, MF.FullSpace, 3),
        ("dim S_5/2(4)", ph_52_4, MF.Cuspidal, 0),
        ("dim E_5/2(4)", ph_52_4, MF.Eisenstein, 2),
        ("dim M_5/2(4)", ph_52_4, MF.FullSpace, 2),
        ("dim S_5/2(12)", ph_52_12, MF.Cuspidal, 1),
        ("dim E_5/2(12)", ph_52_12, MF.Eisenstein, 4),
        ("dim M_5/2(12)", ph_52_12, MF.FullSpace, 5),
        ("dim S_1(46,-23) new", p1_46, MF.NewCuspidal, 0),
        ("dim S_1(46,-23) cusp", p1_46, MF.Cuspidal, 2),
        ("dim S_1(46,-23) old", p1_46, MF.OldCuspidal, 2),
        ("dim E_1(46,-23) eis", p1_46, MF.Eisenstein, 2),
        ("dim M_1(46,-23) full", p1_46, MF.FullSpace, 4),
        ("dim S_1(124,67) new", p1_124, MF.NewCuspidal, 2),
        ("dim S_1(124,67) cusp", p1_124, MF.Cuspidal, 2),
        ("dim S_1(124,67) old", p1_124, MF.OldCuspidal, 0),
        ("dim E_1(124,67) eis", p1_124, MF.Eisenstein, 2),
        ("dim M_1(124,67) full", p1_124, MF.FullSpace, 4),
        ("dim S_2(65,2) new", p2_65, MF.NewCuspidal, 5),
        ("dim S_2(65,2) cusp", p2_65, MF.Cuspidal, 5),
        ("dim S_2(65,2) old", p2_65, MF.OldCuspidal, 0),
        ("dim E_2(65,2) eis", p2_65, MF.Eisenstein, 4),
        ("dim M_2(65,2) full", p2_65, MF.FullSpace, 9),
        ("dim S_3(23,-23) new", p3_23, MF.NewCuspidal, 3),
        ("dim M_3(4,-4) full", p3_4, MF.FullSpace, 2)
      ]

      val sturmCases = [
        ("sturm M_0(1)", p0_1, MF.FullSpace, 0),
        ("sturm M_4(1)", p4_1, MF.FullSpace, 0),
        ("sturm M_12(1)", p12_1, MF.FullSpace, 1),
        ("sturm S_12(1)", p12_1, MF.Cuspidal, 1),
        ("sturm M_24(1)", p24_1, MF.FullSpace, 2),
        ("sturm S_24(1)", p24_1, MF.Cuspidal, 2),
        ("sturm M_2(11)", p2_11, MF.FullSpace, 2),
        ("sturm M_2(23)", p2_23, MF.FullSpace, 4),
        ("sturm M_5/2(12)", ph_52_12, MF.FullSpace, 5)
      ]
    in
      List.app (fn (lbl, p, kind, expDim) =>
        Expect.eq Int.toString (lbl, expDim, fn () => MF.dim (p, kind))) dimCases;
      List.app (fn (lbl, p, kind, expSturm) =>
        Expect.that (lbl ^ " >= " ^ Int.toString expSturm,
          MF.sturm (p, kind) >= expSturm)) sturmCases;
      Expect.eq Int.toString ("sturm M_0(1) exact", 0, fn () => MF.sturm (p0_1, MF.FullSpace));
      Expect.eq Int.toString ("sturm S_12(1) exact", 1, fn () => MF.sturm (p12_1, MF.Cuspidal));
      Expect.eq Int.toString ("sturm S_24(1) exact", 2, fn () => MF.sturm (p24_1, MF.Cuspidal));
      Expect.eq Int.toString ("sturm M_5/2(12) exact", 6, fn () => MF.sturm (ph_52_12, MF.FullSpace))
    end

  fun testSpacesTraceBasisSplit () =
    let
      (* S_2(11) *)
      val p11 = mkTrivParams (11, 2)
      val s11 = MF.init (p11, MF.NewCuspidal)
      val s11Desc = MF.spaceOf (p11, MF.NewCuspidal)
      val b11 = MF.basis s11
      val e11 = MF.eigenBasis s11
      val flds11 = MF.fields s11
      val spl11 = MF.split (s11, NONE)
      val tr11 = MF.traceForm p11
      val f11 = List.hd e11
      val (f11Params, f11Poly) = MF.params f11

      (* S_2(23): degree 2 eigenform over Q(sqrt(5)) *)
      val p23 = mkTrivParams (23, 2)
      val s23 = MF.init (p23, MF.NewCuspidal)
      val b23 = MF.basis s23
      val e23 = MF.eigenBasis s23
      val flds23 = MF.fields s23
      val spl23 = MF.split (s23, NONE)
      val spl23RatOnly = MF.split (s23, SOME 1)
      val tr23 = MF.traceForm p23
      val f23 = List.hd e23
      val (f23Params, f23Poly) = MF.params f23
      val f23Mod = RP.fromIntPoly f23Poly
      val emb23 = MF.embed 64 (f23, NONE)

      (* S_2(37): two rational newforms *)
      val p37 = mkTrivParams (37, 2)
      val s37 = MF.init (p37, MF.NewCuspidal)
      val b37 = MF.basis s37
      val e37 = MF.eigenBasis s37
      val flds37 = MF.fields s37
      val spl37 = MF.split (s37, NONE)
      val spl37Bound1 = MF.split (s37, SOME 1)

      (* S_24(1): degree 2 eigenform over Q(sqrt(144169)) *)
      val p24 = mkTrivParams (1, 24)
      val s24 = MF.init (p24, MF.NewCuspidal)
      val e24 = MF.eigenBasis s24
      val flds24 = MF.fields s24
      val spl24 = MF.split (s24, NONE)
      val tr24 = MF.traceForm p24
      val f24 = List.hd e24
      val (_, f24Poly) = MF.params f24
      val f24Mod = RP.fromIntPoly f24Poly
      val emb24 = MF.embed 64 (f24, NONE)

      (* S_1(23, -23): dihedral weight 1 *)
      val p1_23 = mkParams (23, R.fromInt 1, conrey (23, 22))
      val s1_23 = MF.init (p1_23, MF.DihedralWeight1)
      val e1_23 = MF.eigenBasis s1_23
      val f1_23 = List.hd e1_23

      (* S_1(46, -23): old dihedral weight 1 *)
      val p1_46 = mkParams (46, R.fromInt 1, conrey (46, 45))
      val s1_46 = MF.init (p1_46, MF.Cuspidal)
      val b1_46 = MF.basis s1_46

      (* M_5/2(12) and S_5/2(12) *)
      val ph52 = mkHalfParams (12, 5)
      val s52Cusp = MF.init (ph52, MF.Cuspidal)
      val s52Full = MF.init (ph52, MF.FullSpace)
      val b52Cusp = MF.basis s52Cusp
      val b52Full = MF.basis s52Full
      val f52Cusp = List.hd b52Cusp
    in
      (* S_2(11) *)
      Expect.eq Int.toString ("S_2(11) basis len", 1, fn () => List.length b11);
      Expect.eq Int.toString ("S_2(11) spaceOf basis len", 1, fn () => List.length (MF.basis s11Desc));
      Expect.eq Int.toString ("S_2(11) eigenBasis len", 1, fn () => List.length e11);
      Expect.eq Int.toString ("S_2(11) fields len", 1, fn () => List.length flds11);
      Expect.eq Int.toString ("S_2(11) field deg", 1, fn () => IP.degree (List.hd flds11));
      Expect.eq Int.toString ("S_2(11) split forms len", 1, fn () => List.length (#forms spl11));
      Expect.eq Int.toString ("S_2(11) params level", 11, fn () => #level f11Params);
      Expect.that ("S_2(11) params weight = 2", #weight f11Params = R.fromInt 2);
      Expect.eq Int.toString ("S_2(11) params poly deg", 1, fn () => IP.degree f11Poly);
      Expect.that ("S_2(11) describe non-empty", String.size (MF.describe f11) > 0);
      expectIntCoefs ("S_2(11) f11", [0, 1, ~2, ~1, 2, 1, 2, ~2, 0, ~2, ~2, 1, ~2], f11);
      expectIntCoefs ("S_2(11) traceForm", [0, 1, ~2, ~1, 2, 1, 2, ~2, 0, ~2, ~2], tr11);
      Expect.that ("S_2(11) traceForm = f11", MF.isEqual (tr11, f11));
      (case MF.toBasis (s11, f11) of
         SOME v =>
           let
             val recon = MF.linear (b11, vecToList v)
           in
             Expect.that ("S_2(11) toBasis reconstructs f11", MF.isEqual (recon, f11))
           end
       | NONE => Expect.that ("S_2(11) toBasis SOME", false));
      Expect.that ("S_2(11) toBasis(E_4) = NONE",
        not (Option.isSome (MF.toBasis (s11, MF.ek 4))));

      (* S_2(23) *)
      Expect.eq Int.toString ("S_2(23) basis len", 2, fn () => List.length b23);
      Expect.eq Int.toString ("S_2(23) eigenBasis len", 1, fn () => List.length e23);
      Expect.eq Int.toString ("S_2(23) fields len", 1, fn () => List.length flds23);
      Expect.eq Int.toString ("S_2(23) field deg", 2, fn () => IP.degree (List.hd flds23));
      Expect.eq Int.toString ("S_2(23) params poly deg", 2, fn () => IP.degree f23Poly);
      Expect.that ("S_2(23) field poly disc divisible by 5",
        Z.rem (IP.disc f23Poly, z 5) = z 0);
      Expect.eq Int.toString ("S_2(23) split len", 1, fn () => List.length (#forms spl23));
      Expect.eq Int.toString ("S_2(23) split(bound=1) len", 0, fn () => List.length (#forms spl23RatOnly));
      Expect.eq Int.toString ("S_2(23) params level", 23, fn () => #level f23Params);
      Expect.eq Int.toString ("S_2(23) embed len", 2, fn () => Vector.length emb23);
      (* Check both embeddings satisfy f23Poly *)
      Expect.that ("S_2(23) embed[0] root of fieldPoly",
        complexBallClose (64, ~45, evalIntPolyC (64, f23Poly, Vector.sub (emb23, 0)), CB.zero));
      Expect.that ("S_2(23) embed[1] root of fieldPoly",
        complexBallClose (64, ~45, evalIntPolyC (64, f23Poly, Vector.sub (emb23, 1)), CB.zero));
      Expect.that ("S_2(23) embed roots distinct",
        CB.provablyNe (Vector.sub (emb23, 0), Vector.sub (emb23, 1)));
      Expect.that ("S_2(23) embed(SOME 0) len = 1",
        Vector.length (MF.embed 64 (f23, SOME 0)) = 1);
      (* Check eigenform coefficients satisfy characteristic polynomials over Q *)
      expectRatCoef ("S_2(23) a_0", R.zero, MF.coef (f23, 0));
      expectRatCoef ("S_2(23) a_1", R.one, MF.coef (f23, 1));
      Expect.that ("S_2(23) a_2^2 + a_2 - 1 = 0",
        polyModEqZero (evalRatPolyAtPoly ([R.one, R.one, R.fromInt ~1], MF.coef (f23, 2)), f23Mod));
      Expect.that ("S_2(23) a_3^2 - 5 = 0",
        polyModEqZero (evalRatPolyAtPoly ([R.one, R.zero, R.fromInt ~5], MF.coef (f23, 3)), f23Mod));
      Expect.that ("S_2(23) a_5^2 + 2*a_5 - 4 = 0",
        polyModEqZero (evalRatPolyAtPoly ([R.one, R.fromInt 2, R.fromInt ~4], MF.coef (f23, 5)), f23Mod));
      expectIntCoefs ("S_2(23) traceForm", [0, 2, ~1, 0, ~1, ~2, ~5, 2, 0, 4, 6], tr23);
      (* toBasis roundtrip on linear combination of S_2(23) basis *)
      let
        val lin23 = MF.linear (b23, [q (3, 2), q (~5, 3)])
      in
        case MF.toBasis (s23, lin23) of
          SOME coords =>
            (Expect.eq R.toString ("S_2(23) toBasis[0]", q (3, 2), fn () => Vector.sub (coords, 0));
             Expect.eq R.toString ("S_2(23) toBasis[1]", q (~5, 3), fn () => Vector.sub (coords, 1));
             Expect.that ("S_2(23) toBasis reconstructs lin23",
               MF.isEqual (MF.linear (b23, vecToList coords), lin23)))
        | NONE => Expect.that ("S_2(23) toBasis(lin23) SOME", false)
      end;

      (* S_2(37) *)
      Expect.eq Int.toString ("S_2(37) basis len", 2, fn () => List.length b37);
      Expect.eq Int.toString ("S_2(37) eigenBasis len", 2, fn () => List.length e37);
      Expect.eq Int.toString ("S_2(37) fields len", 2, fn () => List.length flds37);
      Expect.eq Int.toString ("S_2(37) split len", 2, fn () => List.length (#forms spl37));
      Expect.eq Int.toString ("S_2(37) split(bound=1) len", 2, fn () => List.length (#forms spl37Bound1));
      let
        val a2s = List.map (fn f => ratPolyAsRat (MF.coef (f, 2))) e37
        val has37a = List.exists (fn r => r = SOME (R.fromInt ~2)) a2s
        val has37b = List.exists (fn r => r = SOME R.zero) a2s
      in
        Expect.that ("S_2(37) has 37a (a_2 = -2)", has37a);
        Expect.that ("S_2(37) has 37b (a_2 = 0)", has37b)
      end;

      (* S_24(1) *)
      Expect.eq Int.toString ("S_24(1) eigenBasis len", 1, fn () => List.length e24);
      Expect.eq Int.toString ("S_24(1) fields len", 1, fn () => List.length flds24);
      Expect.eq Int.toString ("S_24(1) field deg", 2, fn () => IP.degree f24Poly);
      Expect.that ("S_24(1) field disc divisible by 144169",
        Z.rem (IP.disc f24Poly, z 144169) = z 0);
      Expect.eq Int.toString ("S_24(1) split len", 1, fn () => List.length (#forms spl24));
      Expect.eq Int.toString ("S_24(1) embed len", 2, fn () => Vector.length emb24);
      Expect.that ("S_24(1) embed[0] root",
        complexBallClose (64, ~45, evalIntPolyC (64, f24Poly, Vector.sub (emb24, 0)), CB.zero));
      (* On S_24(1): a_2 = 24*y + 528 for y^2 - y - 36042 = 0 => (a_2 - 540)^2 = 144 * 144169 *)
      Expect.that ("S_24(1) a_2^2 - 1080*a_2 - 20468736 = 0",
        polyModEqZero (
          evalRatPolyAtPoly ([R.one, R.fromInt ~1080, R.fromInt ~20468736], MF.coef (f24, 2)),
          f24Mod));
      expectIntCoefs ("S_24(1) traceForm", [0, 2, 1080, 339480], tr24);

      (* S_1(23, -23) *)
      Expect.eq Int.toString ("S_1(23,-23) eigenBasis len", 1, fn () => List.length e1_23);
      expectIntCoefs ("S_1(23,-23) coefs",
        [0, 1, ~1, ~1, 0, 0, 1, 0, 1, 0, 0, 0, 0, ~1, 0, 0], f1_23);

      (* S_1(46, -23) *)
      Expect.eq Int.toString ("S_1(46,-23) basis len", 2, fn () => List.length b1_46);
      Expect.eq Int.toString ("S_1(46,-23) newforms len", 0,
        fn () => List.length (MF.eigenBasis (MF.init (p1_46, MF.NewCuspidal))));

      (* M_5/2(12) / S_5/2(12) *)
      Expect.eq Int.toString ("S_5/2(12) basis len", 1, fn () => List.length b52Cusp);
      Expect.eq Int.toString ("M_5/2(12) basis len", 5, fn () => List.length b52Full);
      expectIntCoefs ("S_5/2(12) cusp basis[0]",
        [0, 1, 0, ~3, ~2, 0, 6, 6, 0, ~3, ~12], f52Cusp);
      (case MF.toBasis (s52Full, f52Cusp) of
         SOME coords =>
           (Expect.eq Int.toString ("M_5/2(12) toBasis(f52Cusp) len", 5, fn () => Vector.length coords);
            Expect.that ("M_5/2(12) toBasis reconstructs f52Cusp",
              MF.isEqual (MF.linear (b52Full, vecToList coords), f52Cusp)))
       | NONE => Expect.that ("M_5/2(12) toBasis(f52Cusp) SOME", false))
    end

  fun testStandardFormsAndHeckeAtkin () =
    let
      val d = MF.delta ()
      val e4 = MF.ek 4
      val e6 = MF.ek 6
      val e8 = MF.ek 8
      val e10 = MF.ek 10
      val e12 = MF.ek 12

      fun curveQ (a1, a2, a3, a4, a6) =
        Ell.initQ {
          model = {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3,
                   a4 = R.fromInt a4, a6 = R.fromInt a6},
          prec = 64
        }
      val ell11a1 = curveQ (0, ~1, 1, ~10, ~20)
      val ell37a1 = curveQ (0, 0, 1, ~1, 0)
      val ell32a1 = curveQ (0, 0, 0, 4, 0)
      val s12_1 = MF.init (mkTrivParams (1, 12), MF.NewCuspidal)
      val s11_2 = MF.init (mkTrivParams (11, 2), MF.NewCuspidal)
      val s23_2 = MF.init (mkTrivParams (23, 2), MF.NewCuspidal)
      val s37_2 = MF.init (mkTrivParams (37, 2), MF.NewCuspidal)
      val s14_2 = MF.init (mkTrivParams (14, 2), MF.NewCuspidal)
      val s15_2 = MF.init (mkTrivParams (15, 2), MF.NewCuspidal)
      val s7_3_chi = MF.init (mkParams (7, R.fromInt 3, conrey (7, 6)), MF.Cuspidal)
      val s13_2_chi = MF.init (mkParams (13, R.fromInt 2, conrey (13, 4)), MF.Cuspidal)
      val s52_12 = MF.init (mkHalfParams (12, 5), MF.FullSpace)
    in
      (* Ramanujan Delta and Eisenstein *)
      tryBlock ("delta-and-ek", fn () =>
        let
          val step2 = MF.coefs (d, 10, SOME 2)
        in
          expectIntCoefs ("Delta(0..12)",
            [0, 1, ~24, 252, ~1472, 4830, ~6048, ~16744, 84480, ~113643, ~115920, 534612, ~370944], d);
          expectRatCoef ("Delta coef(11)", R.fromInt 534612, MF.coef (d, 11));
          Expect.eq Int.toString ("Delta coefs step 2 len", 6, fn () => Vector.length step2);
          expectRatCoef ("Delta step2[0]", R.fromInt 0, Vector.sub (step2, 0));
          expectRatCoef ("Delta step2[1]", R.fromInt ~24, Vector.sub (step2, 1));
          expectRatCoef ("Delta step2[2]", R.fromInt ~1472, Vector.sub (step2, 2));
          expectRatCoef ("Delta step2[5]", R.fromInt ~115920, Vector.sub (step2, 5));
          expectIntCoefs ("E_4(0..6)", [1, 240, 2160, 6720, 17520, 30240, 60480], e4);
          expectIntCoefs ("E_6(0..6)", [1, ~504, ~16632, ~122976, ~532728, ~1575504, ~4058208], e6);
          Expect.that ("E_4^3 - E_6^2 = 1728 Delta",
            MF.isEqual (MF.linear ([MF.pow (e4, 3), MF.pow (e6, 2)], [R.one, R.fromInt ~1]),
                        MF.linear ([d], [R.fromInt 1728])));
          Expect.that ("E_4^2 = E_8", MF.isEqual (MF.pow (e4, 2), e8));
          Expect.that ("E_4 * E_6 = E_10", MF.isEqual (MF.mul (e4, e6), e10));
          Expect.that ("E_12 - E_4^3 proportional to Delta",
            let
              val diff = MF.linear ([e12, MF.pow (e4, 3)], [R.one, R.fromInt ~1])
            in
              MF.isEqual (diff, MF.linear ([d], [q (432000, 691)]))
              orelse MF.isEqual (diff, MF.linear ([d], [q (~432000, 691)]))
              orelse Option.isSome (MF.toBasis (s12_1, diff))
            end)
        end);

      (* Cohen-Eisenstein eh, Jacobi theta, eisenstein *)
      tryBlock ("eh-3-2", fn () =>
        expectRatCoefs ("EH(3/2)(0..10)",
          [q (~1, 12), R.zero, R.zero, q (1, 3), q (1, 2), R.zero, R.zero, R.one, R.one, R.zero, R.zero],
          MF.eh (q (3, 2))));
      tryBlock ("eh-5-2", fn () =>
        expectRatCoefs ("EH(5/2)(0..10)",
          [q (1, 120), q (~1, 12), R.zero, R.zero, q (~7, 12), q (~2, 5), R.zero, R.zero, R.fromInt ~1, q (~25, 12), R.zero],
          MF.eh (q (5, 2))));
      tryBlock ("theta-none", fn () =>
        expectIntCoefs ("Theta()(0..12)", [1, 2, 0, 0, 2, 0, 0, 0, 0, 2, 0, 0, 0], MF.theta NONE));
      tryBlock ("theta-odd", fn () =>
        expectIntCoefs ("Theta(-4)(0..12)", [0, 2, 0, 0, 0, 0, 0, 0, 0, ~6, 0, 0, 0], MF.theta (SOME (conrey (4, 3)))));
      tryBlock ("eisenstein-3", fn () =>
        expectIntCoefs ("Eis(3, 1, -3)(0..8)", [0, 1, 3, 9, 13, 24, 27, 50, 51],
          MF.eisenstein (3, trivGroup 1, conrey (3, 2))));

      (* fromEll *)
      tryBlock ("fromEll", fn () =>
        let
          val fEll11 = MF.fromEll ell11a1
          val fEll37 = MF.fromEll ell37a1
          val fEll32 = MF.fromEll ell32a1
        in
          Expect.that ("fromEll(11a1) = S_2(11)", MF.isEqual (fEll11, List.hd (MF.eigenBasis s11_2)));
          expectIntCoefs ("fromEll(37a1)", [0, 1, ~2, ~3, 2, ~2, 6, ~1, 0, 6, 4], fEll37);
          Expect.eq (fn x => case x of SOME v => Z.toString v | NONE => "NONE")
            ("fromEll(32a1) isCm = SOME(~4)", SOME (z ~4), fn () => MF.isCm fEll32)
        end);

      (* fromEtaQuo & fromQf *)
      tryBlock ("fromEtaQuo", fn () =>
        let
          val fEll11 = MF.fromEll ell11a1
          val th0 = MF.theta NONE
          val etaDelta = MF.fromEtaQuo [(1, 24)]
          val eta11 = MF.fromEtaQuo [(1, 2), (11, 2)]
          val etaTheta = MF.fromEtaQuo [(1, ~2), (2, 5), (4, ~2)]
        in
          Expect.that ("fromEtaQuo [(1,24)] = Delta", MF.isEqual (etaDelta, d));
          Expect.that ("fromEtaQuo [(1,2),(11,2)] = f11", MF.isEqual (eta11, fEll11));
          Expect.that ("fromEtaQuo theta_3 = theta()", MF.isEqual (etaTheta, th0))
        end);

      tryBlock ("fromQf-2I4", fn () =>
        let
          val gram2I4 =
            IM.fromRows (Vector.fromList [
              Vector.fromList [z 2, z 0, z 0, z 0],
              Vector.fromList [z 0, z 2, z 0, z 0],
              Vector.fromList [z 0, z 0, z 2, z 0],
              Vector.fromList [z 0, z 0, z 0, z 2]
            ])
        in
          expectIntCoefs ("fromQf(2*I_4)(0..8)", [1, 8, 24, 32, 24, 48, 96, 64, 24],
            MF.fromQf (gram2I4, NONE))
        end);

      tryBlock ("fromQf-E8", fn () =>
        let
          val gramE8 =
            IM.fromRows (Vector.fromList [
              Vector.fromList [z 2, z ~1, z 0, z 0, z 0, z 0, z 0, z 0],
              Vector.fromList [z ~1, z 2, z ~1, z 0, z 0, z 0, z 0, z 0],
              Vector.fromList [z 0, z ~1, z 2, z ~1, z 0, z 0, z 0, z ~1],
              Vector.fromList [z 0, z 0, z ~1, z 2, z ~1, z 0, z 0, z 0],
              Vector.fromList [z 0, z 0, z 0, z ~1, z 2, z ~1, z 0, z 0],
              Vector.fromList [z 0, z 0, z 0, z 0, z ~1, z 2, z ~1, z 0],
              Vector.fromList [z 0, z 0, z 0, z 0, z 0, z ~1, z 2, z 0],
              Vector.fromList [z 0, z 0, z ~1, z 0, z 0, z 0, z 0, z 2]
            ])
        in
          Expect.that ("fromQf(E8) = E_4", MF.isEqual (MF.fromQf (gramE8, NONE), e4))
        end);

      (* Hecke operators and matrices *)
      tryBlock ("hecke-int", fn () =>
        let
          val t2 = MF.heckeMat (s23_2, 2)
          val t3 = MF.heckeMat (s23_2, 3)
          val t4 = MF.heckeMat (s23_2, 4)
          val t6 = MF.heckeMat (s23_2, 6)
          val t9 = MF.heckeMat (s23_2, 9)
          val id2 = RM.identity 2
          val t2_7 = MF.heckeMat (s7_3_chi, 2)
          val t3_7 = MF.heckeMat (s7_3_chi, 3)
          val t4_7 = MF.heckeMat (s7_3_chi, 4)
          val t6_7 = MF.heckeMat (s7_3_chi, 6)
          val t9_7 = MF.heckeMat (s7_3_chi, 9)
          val id1 = RM.identity 1
          val f13 = List.hd (MF.basis s13_2_chi)
        in
          Expect.that ("hecke(S_12(1), Delta, 2) = -24 * Delta",
            MF.isEqual (MF.hecke (s12_1, d, 2), MF.linear ([d], [R.fromInt ~24])));
          Expect.that ("S_2(23) T_2 T_3 = T_6", RM.mul (t2, t3) = t6);
          Expect.that ("S_2(23) T_3 T_2 = T_6", RM.mul (t3, t2) = t6);
          Expect.that ("S_2(23) T_2^2 = T_4 + 2*I",
            RM.mul (t2, t2) = RM.add (t4, RM.scale (R.fromInt 2, id2)));
          Expect.that ("S_2(23) T_3^2 = T_9 + 3*I",
            RM.mul (t3, t3) = RM.add (t9, RM.scale (R.fromInt 3, id2)));
          Expect.that ("S_3(7,-7) T_2 T_3 = T_6", RM.mul (t2_7, t3_7) = t6_7);
          Expect.that ("S_3(7,-7) T_2^2 = T_4 + 4*I",
            RM.mul (t2_7, t2_7) = RM.add (t4_7, RM.scale (R.fromInt 4, id1)));
          Expect.that ("S_3(7,-7) T_3^2 = T_9 - 9*I",
            RM.mul (t3_7, t3_7) = RM.add (t9_7, RM.scale (R.fromInt ~9, id1)));
          Expect.that ("S_2(13,chi4) hecke T_2 T_3 = T_6",
            MF.isEqual (MF.hecke (s13_2_chi, MF.hecke (s13_2_chi, f13, 3), 2),
                        MF.hecke (s13_2_chi, f13, 6)));
          Expect.that ("S_2(13,chi4) hecke T_3 T_2 = T_6",
            MF.isEqual (MF.hecke (s13_2_chi, MF.hecke (s13_2_chi, f13, 2), 3),
                        MF.hecke (s13_2_chi, f13, 6)))
        end);

      tryBlock ("hecke-half-int", fn () =>
        let
          val t4_h = MF.heckeMat (s52_12, 4)
          val t9_h = MF.heckeMat (s52_12, 9)
          val t36_h = MF.heckeMat (s52_12, 36)
        in
          Expect.eq Int.toString ("M_5/2(12) T_4 rows", 5, fn () => RM.rows t4_h);
          Expect.that ("M_5/2(12) T_4 T_9 = T_36", RM.mul (t4_h, t9_h) = t36_h);
          Expect.that ("M_5/2(12) T_9 T_4 = T_36", RM.mul (t9_h, t4_h) = t36_h)
        end);

      tryBlock ("atkin-lehner", fn () =>
        let
          val fEll11 = MF.fromEll ell11a1
          val w11 = MF.atkinInit (s11_2, 11)
          val w11f = MF.atkin (w11, fEll11)
          val w11w11f = MF.atkin (w11, w11f)
          val w23 = MF.atkinInit (s23_2, 23)
          val b23_0 = List.hd (MF.basis s23_2)
          val w23b = MF.atkin (w23, b23_0)
          val w23sq = MF.atkin (w23, w23b)
          val ev23 = MF.atkinEigenvalues (s23_2, 23)
          val ev37 = MF.atkinEigenvalues (s37_2, 37)

          val w2_14 = MF.atkinInit (s14_2, 2)
          val w7_14 = MF.atkinInit (s14_2, 7)
          val w14_14 = MF.atkinInit (s14_2, 14)
          val f14 = List.hd (MF.eigenBasis s14_2)
          val w2w7f14 = MF.atkin (w2_14, MF.atkin (w7_14, f14))
          val w14f14 = MF.atkin (w14_14, f14)
          val ev14_2 = MF.atkinEigenvalues (s14_2, 2)
          val ev14_7 = MF.atkinEigenvalues (s14_2, 7)
          val ev14_14 = MF.atkinEigenvalues (s14_2, 14)

          val w3_15 = MF.atkinInit (s15_2, 3)
          val w5_15 = MF.atkinInit (s15_2, 5)
          val w15_15 = MF.atkinInit (s15_2, 15)
          val f15 = List.hd (MF.eigenBasis s15_2)
          val v0 = Vector.sub (List.nth (ev37, 0), 0)
          val v1 = Vector.sub (List.nth (ev37, 1), 0)
          val hasMinus1 = complexBallClose (64, ~45, v0, CB.fromInt ~1) orelse complexBallClose (64, ~45, v1, CB.fromInt ~1)
          val hasPlus1 = complexBallClose (64, ~45, v0, CB.one) orelse complexBallClose (64, ~45, v1, CB.one)
        in
          Expect.that ("S_2(11) W_11(f11) = -f11", MF.isEqual (w11f, MF.linear ([fEll11], [R.fromInt ~1])));
          Expect.that ("S_2(11) W_11^2(f11) = f11", MF.isEqual (w11w11f, fEll11));
          Expect.that ("S_2(23) W_23^2 = I", MF.isEqual (w23sq, b23_0));
          Expect.eq Int.toString ("S_2(23) atkinEigenvalues orbits", 1, fn () => List.length ev23);
          Expect.eq Int.toString ("S_2(23) atkinEigenvalues[0] len", 2, fn () => Vector.length (List.hd ev23));
          expectComplexClose ("S_2(23) W_23 eval[0] = -1", 64, ~45, Vector.sub (List.hd ev23, 0), CB.fromInt ~1);
          expectComplexClose ("S_2(23) W_23 eval[1] = -1", 64, ~45, Vector.sub (List.hd ev23, 1), CB.fromInt ~1);
          Expect.eq Int.toString ("S_2(37) atkinEigenvalues orbits", 2, fn () => List.length ev37);
          Expect.that ("S_2(37) W_37 has -1 and +1", hasMinus1 andalso hasPlus1);
          Expect.that ("S_2(14) W_2 W_7 = W_14", MF.isEqual (w2w7f14, w14f14));
          expectComplexClose ("S_2(14) W_2 = +1", 64, ~45, Vector.sub (List.hd ev14_2, 0), CB.one);
          expectComplexClose ("S_2(14) W_7 = -1", 64, ~45, Vector.sub (List.hd ev14_7, 0), CB.fromInt ~1);
          expectComplexClose ("S_2(14) W_14 = -1", 64, ~45, Vector.sub (List.hd ev14_14, 0), CB.fromInt ~1);
          Expect.that ("S_2(15) W_3 W_5 = W_15",
            MF.isEqual (MF.atkin (w3_15, MF.atkin (w5_15, f15)), MF.atkin (w15_15, f15)));
          Expect.that ("S_2(15) W_3^2 = I",
            MF.isEqual (MF.atkin (w3_15, MF.atkin (w3_15, f15)), f15))
        end);

      (* Regression: Atkin-Lehner on S_3(23,-23), M_{3/2}(4), and S_2(13, chi_6) *)
      tryBlock ("atkin-lehner-regressions", fn () =>
        let
          val s3_23 = MF.init (mkParams (23, R.fromInt 3, conrey (23, 22)), MF.NewCuspidal)
          val w3_23 = MF.atkinInit (s3_23, 23)
          val f3_23 = List.hd (MF.eigenBasis s3_23)
          val w3_23_f = MF.atkin (w3_23, f3_23)
          val w3_23_sq = MF.atkin (w3_23, w3_23_f)
          val ev3_23 = MF.atkinEigenvalues (s3_23, 23)

          val s32_4 = MF.init (mkHalfParams (4, 3), MF.FullSpace)
          val w4_32 = MF.atkinInit (s32_4, 4)
          val h32 = MF.eh (q (3, 2))
          val w4h32 = MF.atkin (w4_32, h32)

          val s13_new = MF.init (mkParams (13, R.fromInt 2, conrey (13, 4)), MF.NewCuspidal)
          val w13 = MF.atkinInit (s13_new, 13)
          val f13 = List.hd (MF.eigenBasis s13_new)
          val w13f = MF.atkin (w13, f13)
          val (w13p, _) = MF.params w13f
          val ev13 = MF.atkinEigenvalues (s13_new, 13)
          val expRe13 = case RB.fromString 64 "-0.9642464765553397707" of SOME b => b | NONE => raise Fail "bad rb"
          val expIm13 = case RB.fromString 64 "0.2650070422660737329" of SOME b => b | NONE => raise Fail "bad rb"
          val expEv13 = CB.rect (expRe13, expIm13)
        in
          Expect.eq Int.toString ("S_3(23,-23) atkinEigenvalues orbits", 1, fn () => List.length ev3_23);
          Expect.eq Int.toString ("S_3(23,-23) atkinEigenvalues[0] len", 3, fn () => Vector.length (List.hd ev3_23));
          expectComplexClose ("S_3(23,-23) W_23 eval[0] = i", 64, ~45, Vector.sub (List.hd ev3_23, 0), CB.i);
          expectComplexClose ("S_3(23,-23) W_23 eval[1] = i", 64, ~45, Vector.sub (List.hd ev3_23, 1), CB.i);
          expectComplexClose ("S_3(23,-23) W_23 eval[2] = i", 64, ~45, Vector.sub (List.hd ev3_23, 2), CB.i);
          Expect.that ("S_3(23,-23) W_23^2(f) = f", MF.isEqual (w3_23_sq, f3_23));

          expectRatCoefs ("M_3/2(4) W_4(H_3/2)(0..8)",
            [q (1, 6), R.one, R.fromInt 2, q (4, 3), R.one, R.fromInt 4, R.fromInt 4, R.zero, R.fromInt 2],
            w4h32);

          Expect.eq Int.toString ("S_2(13,chi6) atkin W_13 level", 13, fn () => #level w13p);
          Expect.that ("S_2(13,chi6) atkin W_13(f13) nonzero", not (RP.isZero (MF.coef (w13f, 1))));
          Expect.eq Int.toString ("S_2(13,chi6) atkinEigenvalues orbits", 1, fn () => List.length ev13);
          Expect.eq Int.toString ("S_2(13,chi6) atkinEigenvalues[0] len", 1, fn () => Vector.length (List.hd ev13));
          expectComplexClose ("S_2(13,chi6) W_13 complex eval", 64, ~45, Vector.sub (List.hd ev13, 0), expEv13)
        end)
    end

  fun sl2Mul (a : Qfb.sl2, b : Qfb.sl2) : Qfb.sl2 =
    {
      u00 = Z.+ (Z.* (#u00 a, #u00 b), Z.* (#u01 a, #u10 b)),
      u01 = Z.+ (Z.* (#u00 a, #u01 b), Z.* (#u01 a, #u11 b)),
      u10 = Z.+ (Z.* (#u10 a, #u00 b), Z.* (#u11 a, #u10 b)),
      u11 = Z.+ (Z.* (#u10 a, #u01 b), Z.* (#u11 a, #u11 b))
    }

  fun sl2Det (a : Qfb.sl2) : Z.int =
    Z.- (Z.* (#u00 a, #u11 a), Z.* (#u01 a, #u10 a))

  fun sl2Eq (a : Qfb.sl2, b : Qfb.sl2) : bool =
    #u00 a = #u00 b andalso #u01 a = #u01 b andalso
    #u10 a = #u10 b andalso #u11 a = #u11 b

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, ...} =>
      Expect.that (label, kind = expected)

  fun expectAnyError (label : string, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error _ => Expect.that (label, true)
         | R.DivByZero => Expect.that (label, true)

  fun testCuspsCosetsAlgebraAndErrors () =
    let
      val c1 = MF.cusps 1
      val c4 = MF.cusps 4
      val c12 = MF.cusps 12
      val c24 = MF.cusps 24

      val p12_52 = mkHalfParams (12, 5)
      val p4_12 = mkHalfParams (4, 1)
      val p1_23 = mkParams (23, R.fromInt 1, conrey (23, 22))

      val s12_1 = MF.init (mkTrivParams (1, 12), MF.Cuspidal)
      val s4_1 = MF.init (mkTrivParams (1, 4), MF.FullSpace)
      val s11_2 = MF.init (mkTrivParams (11, 2), MF.Cuspidal)
      val s4_12 = MF.init (p4_12, MF.FullSpace)
      val s22_2_full = MF.init (mkTrivParams (22, 2), MF.FullSpace)
      val s22_2_cusp = MF.init (mkTrivParams (22, 2), MF.Cuspidal)
      val p13_6 = mkParams (13, R.fromInt 2, conrey (13, 4))
      val s13_cusp = MF.init (p13_6, MF.Cuspidal)

      val d = MF.delta ()
      val e4 = MF.ek 4
      val e6 = MF.ek 6
      val f11 = List.hd (MF.eigenBasis (MF.init (mkTrivParams (11, 2), MF.NewCuspidal)))
      val b2f11 = MF.bd (f11, 2)
      val f32 = MF.fromEll (Ell.initQ {
        model = {a1 = R.zero, a2 = R.zero, a3 = R.zero, a4 = R.fromInt 4, a6 = R.zero},
        prec = 64
      })
      val f1_23 = List.hd (MF.eigenBasis (MF.init (p1_23, MF.NewCuspidal)))
      val cs6 = MF.cosets 6
      val testMats : Qfb.sl2 list = [
        {u00 = z 1, u01 = z 0, u10 = z 0, u11 = z 1},
        {u00 = z 0, u01 = z ~1, u10 = z 1, u11 = z 0},
        {u00 = z 1, u01 = z 2, u10 = z 3, u11 = z 7},
        {u00 = z 5, u01 = z 7, u10 = z 2, u11 = z 3}
      ]
    in
      (* cusps, numCusps, cuspWidth *)
      tryBlock ("cusps-widths", fn () =>
        (Expect.eq Int.toString ("numCusps 1", 1, fn () => MF.numCusps 1);
         Expect.eq Int.toString ("cusps 1 len", 1, fn () => List.length c1);
         Expect.eq Int.toString ("cuspWidth(1, oo)", 1, fn () => MF.cuspWidth (1, NONE));
         Expect.eq Int.toString ("numCusps 4", 3, fn () => MF.numCusps 4);
         Expect.eq Int.toString ("cusps 4 len", 3, fn () => List.length c4);
         Expect.eq Int.toString ("cuspWidth(4, 0)", 4, fn () => MF.cuspWidth (4, SOME R.zero));
         Expect.eq Int.toString ("cuspWidth(4, 1/2)", 1, fn () => MF.cuspWidth (4, SOME (q (1, 2))));
         Expect.eq Int.toString ("cuspWidth(4, oo)", 1, fn () => MF.cuspWidth (4, NONE));
         Expect.eq Int.toString ("numCusps 12", 6, fn () => MF.numCusps 12);
         Expect.eq Int.toString ("cusps 12 len", 6, fn () => List.length c12);
         Expect.eq Int.toString ("sum cuspWidth(12) = 24", 24,
           fn () => List.foldl (fn (c, acc) => acc + MF.cuspWidth (12, c)) 0 c12);
         Expect.eq Int.toString ("numCusps 24", 8, fn () => MF.numCusps 24);
         Expect.eq Int.toString ("sum cuspWidth(24) = 48", 48,
           fn () => List.foldl (fn (c, acc) => acc + MF.cuspWidth (24, c)) 0 c24)));

      (* cuspIsRegular *)
      tryBlock ("cusp-is-regular", fn () =>
        (Expect.that ("M_1/2(4) cusp 0 regular", MF.cuspIsRegular (p4_12, SOME R.zero));
         Expect.that ("M_1/2(4) cusp 1/2 irregular", not (MF.cuspIsRegular (p4_12, SOME (q (1, 2)))));
         Expect.that ("M_1/2(4) cusp oo regular", MF.cuspIsRegular (p4_12, NONE));
         Expect.eq Int.toString ("M_5/2(12) regular count = 4", 4,
           fn () => List.length (List.filter (fn c => MF.cuspIsRegular (p12_52, c)) c12));
         Expect.that ("M_1(23,-23) all cusps regular",
           List.all (fn c => MF.cuspIsRegular (p1_23, c)) (MF.cusps 23))));

      (* cuspVal *)
      tryBlock ("cusp-val", fn () =>
        let
          val s32_4 = MF.init (mkHalfParams (4, 3), MF.FullSpace)
          val h32 = MF.eh (q (3, 2))
          val b32 = List.hd (MF.basis s32_4)
          val s3_4 = MF.init (mkParams (4, R.fromInt 3, conrey (4, 3)), MF.FullSpace)
          val b3_4 = MF.basis s3_4
        in
          Expect.eq R.toString ("cuspVal(Delta, oo)", R.one, fn () => MF.cuspVal (s12_1, d, NONE));
          Expect.eq R.toString ("cuspVal(E4, oo)", R.zero, fn () => MF.cuspVal (s4_1, e4, NONE));
          Expect.eq R.toString ("cuspVal(f11, oo)", R.one, fn () => MF.cuspVal (s11_2, f11, NONE));
          Expect.eq R.toString ("cuspVal(f11, 0)", q (1, 11), fn () => MF.cuspVal (s11_2, f11, SOME R.zero));
          Expect.eq R.toString ("cuspVal(Theta, 0)", R.zero, fn () => MF.cuspVal (s4_12, MF.theta NONE, SOME R.zero));
          Expect.eq R.toString ("cuspVal(Theta, 1/2)", q (1, 4), fn () => MF.cuspVal (s4_12, MF.theta NONE, SOME (q (1, 2))));
          Expect.eq R.toString ("cuspVal(Theta, oo)", R.zero, fn () => MF.cuspVal (s4_12, MF.theta NONE, NONE));
          Expect.eq R.toString ("cuspVal(M_3/2(4), H_3/2, 0)", R.zero, fn () => MF.cuspVal (s32_4, h32, SOME R.zero));
          Expect.eq R.toString ("cuspVal(M_3/2(4), H_3/2, 1/2)", q (~1, 4), fn () => MF.cuspVal (s32_4, h32, SOME (q (1, 2))));
          Expect.eq R.toString ("cuspVal(M_3/2(4), H_3/2, oo)", R.zero, fn () => MF.cuspVal (s32_4, h32, NONE));
          Expect.eq R.toString ("cuspVal(M_3/2(4), basis[0], 1/2)", q (3, 4), fn () => MF.cuspVal (s32_4, b32, SOME (q (1, 2))));
          Expect.eq Int.toString ("M_3(4,-4) basis len", 2, fn () => List.length b3_4);
          List.app (fn bf =>
            Expect.eq R.toString ("cuspVal(M_3(4,-4), basis, 1/2)", q (1, 2),
              fn () => MF.cuspVal (s3_4, bf, SOME (q (1, 2))))) b3_4
        end);

      (* cosets and toCoset *)
      tryBlock ("cosets-and-toCoset", fn () =>
        (Expect.eq Int.toString ("cosets 6 len", 12, fn () => Vector.length cs6);
         Vector.app (fn r => Expect.that ("coset det = 1", sl2Det r = z 1)) cs6;
         List.app (fn m =>
           let
             val (gamma, idx) = MF.toCoset (6, m)
             val rep = Vector.sub (cs6, idx)
           in
             Expect.that ("toCoset(6) idx in range", idx >= 0 andalso idx < Vector.length cs6);
             Expect.that ("toCoset(6) gamma in Gamma_0(6)",
               sl2Det gamma = z 1 andalso Z.rem (#u10 gamma, z 6) = z 0);
             Expect.that ("toCoset(6) m = gamma * rep", sl2Eq (m, sl2Mul (gamma, rep)))
           end) testMats));

      (* conductor and toNew *)
      tryBlock ("conductor-and-toNew", fn () =>
        let
          val mix22 = MF.linear ([f11, b2f11], [R.one, R.fromInt 3])
          val decomp = MF.toNew (s22_2_cusp, mix22)
          val terms = List.map (fn (dVal, g) => MF.bd (g, dVal)) decomp
          val ones = List.map (fn _ => R.one) decomp
          val recon = MF.linear (terms, ones)
          val f13 = List.hd (MF.eigenBasis (MF.init (p13_6, MF.NewCuspidal)))
          val decomp13 = MF.toNew (s13_cusp, f13)
        in
          Expect.eq Int.toString ("conductor(f11 in M_2(22))", 11, fn () => MF.conductor (s22_2_full, f11));
          Expect.eq Int.toString ("conductor(B_2(f11) in M_2(22))", 22, fn () => MF.conductor (s22_2_full, b2f11));
          Expect.that ("toNew reconstructs f11 + 3*B_2(f11)", MF.isEqual (recon, mix22));
          Expect.that ("toNew has d=1 and d=2 components",
            List.exists (fn (dVal, _) => dVal = 1) decomp andalso
            List.exists (fn (dVal, _) => dVal = 2) decomp);
          Expect.eq Int.toString ("toNew S_2(13,chi6) len", 1, fn () => List.length decomp13);
          Expect.eq Int.toString ("toNew S_2(13,chi6) d=1", 1, fn () => #1 (List.hd decomp13));
          Expect.that ("toNew S_2(13,chi6) form = f13", MF.isEqual (#2 (List.hd decomp13), f13))
        end);

      (* divF, shift, bd, deriv *)
      tryBlock ("divF-shift-bd-deriv", fn () =>
        let
          val qDiv = MF.divF (e4, MF.theta NONE)
          val s72_4 = MF.init (mkHalfParams (4, 7), MF.FullSpace)
        in
          Expect.that ("divF(E4 * Delta, E4) = Delta", MF.isEqual (MF.divF (MF.mul (e4, d), e4), d));
          Expect.that ("divF(E4 * E6, E4) = E6", MF.isEqual (MF.divF (MF.mul (e4, e6), e4), e6));
          Expect.that ("divF(E4, Theta) * Theta = E4", MF.isEqual (MF.mul (qDiv, MF.theta NONE), e4));
          expectIntCoefs ("divF(E4, Theta)(0..8)",
            [1, 238, 1684, 3352, 10814, 8136, 40840, ~5824, 130420], qDiv);
          Expect.eq Int.toString ("conductor(divF(E4, Theta)) = 1", 1, fn () => MF.conductor (s72_4, qDiv));
          expectIntCoefs ("shift(Delta, 1)(0..5)", [1, ~24, 252, ~1472, 4830, ~6048], MF.shift (d, 1));
          expectIntCoefs ("shift(Delta, 2)(0..4)", [~24, 252, ~1472, 4830, ~6048], MF.shift (d, 2));
          expectIntCoefs ("shift(Delta, -1)(0..5)", [0, 0, 1, ~24, 252, ~1472], MF.shift (d, ~1));
          expectIntCoefs ("bd(f11, 2)(0..10)", [0, 0, 1, 0, ~2, 0, ~1, 0, 2, 0, 1], b2f11);
          Expect.that ("deriv(Delta, 0) = Delta", MF.isEqual (MF.deriv (d, 0), d));
          expectIntCoefs ("deriv(Delta, 1)(0..6)", [0, 1, ~48, 756, ~5888, 24150, ~36288], MF.deriv (d, 1));
          expectIntCoefs ("deriv(Delta, 2)(0..5)", [0, 1, ~96, 2268, ~23552, 120750], MF.deriv (d, 2))
        end);

      (* twist *)
      tryBlock ("twist", fn () =>
        let
          val tw11 = MF.twist (f11, z ~3)
          val (twParams, _) = MF.params tw11
        in
          Expect.eq Int.toString ("twist(f11, -3) level", 99, fn () => #level twParams);
          expectIntCoefs ("twist(f11, -3)(0..10)", [0, 1, 2, 0, 2, ~1, 0, ~2, 0, 0, ~2], tw11)
        end);

      (* Predicates: isCm, isEqual, isEtaQuo *)
      tryBlock ("predicates", fn () =>
        (Expect.eq (fn x => case x of SOME v => Z.toString v | NONE => "NONE")
           ("isCm(S_1(23,-23))", SOME (z ~23), fn () => MF.isCm f1_23);
         Expect.eq (fn x => case x of SOME v => Z.toString v | NONE => "NONE")
           ("isCm(S_2(32))", SOME (z ~4), fn () => MF.isCm f32);
         Expect.eq (fn x => case x of SOME v => Z.toString v | NONE => "NONE")
           ("isCm(f11)", NONE, fn () => MF.isCm f11);
         Expect.eq (fn x => case x of SOME v => Z.toString v | NONE => "NONE")
           ("isCm(Delta)", NONE, fn () => MF.isCm d);
         Expect.that ("isEqual(Delta, E4) = false", not (MF.isEqual (d, e4)));
         Expect.that ("isEqual(Delta, e12) = false", not (MF.isEqual (d, MF.ek 12)));
         Expect.that ("isEtaQuo(Delta) = SOME [(1,24)]", MF.isEtaQuo d = SOME [(1, 24)]);
         Expect.that ("isEtaQuo(E4) = NONE", MF.isEtaQuo e4 = NONE);
         Expect.that ("isEtaQuo(eta11) = SOME [(1,2),(11,2)]",
           MF.isEtaQuo (MF.fromEtaQuo [(1, 2), (11, 2)]) = SOME [(1, 2), (11, 2)])));

      (* Parity mismatch & negative weight yield dim 0 / empty space (PARI convention) *)
      tryBlock ("parity-and-neg-weight-empty", fn () =>
        (Expect.eq Int.toString ("dim M_2(7,-7) = 0", 0,
           fn () => MF.dim (mkParams (7, R.fromInt 2, conrey (7, 6)), MF.FullSpace));
         Expect.eq Int.toString ("dim M_1(23,1) = 0", 0,
           fn () => MF.dim (mkParams (23, R.fromInt 1, trivGroup 23), MF.FullSpace));
         Expect.eq Int.toString ("dim M_-2(1) = 0", 0,
           fn () => MF.dim (mkTrivParams (1, ~2), MF.FullSpace));
         Expect.eq Int.toString ("init M_2(7,-7) basis empty", 0,
           fn () => List.length (MF.basis (MF.init (mkParams (7, R.fromInt 2, conrey (7, 6)), MF.FullSpace))));
         Expect.eq Int.toString ("init M_-2(1) basis empty", 0,
           fn () => List.length (MF.basis (MF.init (mkTrivParams (1, ~2), MF.FullSpace))))));

      (* Domain / error checks *)
      tryBlock ("errors", fn () =>
        (expectAnyError ("err-divF-pole-at-oo", fn () => MF.divF (e4, d));
         expectMathError ("err-invalid-level-0", MathError.Domain,
           fn () => MF.dim (mkTrivParams (0, 2), MF.FullSpace));
         expectMathError ("err-invalid-level-neg", MathError.Domain,
           fn () => MF.cusps ~5);
         expectMathError ("err-invalid-weight-third", MathError.Domain,
           fn () => MF.dim (mkParams (4, q (1, 3), trivGroup 4), MF.FullSpace));
         expectMathError ("err-ek-odd", MathError.Domain, fn () => MF.ek 3);
         expectMathError ("err-ek-zero", MathError.Domain, fn () => MF.ek 0);
         expectMathError ("err-eh-integer", MathError.Domain, fn () => MF.eh (R.fromInt 2));
         expectMathError ("err-hecke-n0", MathError.Domain, fn () => MF.hecke (s11_2, f11, 0));
         expectMathError ("err-heckeMat-cyclotomic", MathError.Unsupported,
           fn () => MF.heckeMat (s13_cusp, 2));
         expectMathError ("err-atkin-not-exact-divisor", MathError.Domain,
           fn () => MF.atkinInit (MF.init (mkTrivParams (4, 2), MF.FullSpace), 2));
         expectAnyError ("err-linear-mismatch", fn () => MF.linear ([d, e4], [R.one]));
         expectMathError ("err-toCoset-not-sl2", MathError.Domain,
           fn () => MF.toCoset (6, {u00 = z 2, u01 = z 0, u10 = z 0, u11 = z 1}));
         expectMathError ("err-fromEtaQuo-empty", MathError.Domain,
           fn () => MF.fromEtaQuo []);
         expectMathError ("err-fromEtaQuo-bad-d", MathError.Domain,
           fn () => MF.fromEtaQuo [(0, 24)])))
    end

  fun testAuditRegressionsCore () =
    let
      val ell11a1 = Ell.initQ {
        model = {a1 = R.zero, a2 = R.fromInt ~1, a3 = R.one,
                 a4 = R.fromInt ~10, a6 = R.fromInt ~20},
        prec = 64
      }
      val f11 = MF.fromEll ell11a1
    in
      (* cuspIsRegular half-integral r2=3, s2=3 and huge denominator overflow safety *)
      tryBlock ("audit-cuspIsRegular-half-r2-3", fn () =>
        let
          val p8_32_5 = mkParams (8, q (3, 2), conrey (8, 5))
          val bigDen = Z.<< (z 1, 0w80)
        in
          Expect.that ("M_{3/2}(8,chi5) cusp oo regular", MF.cuspIsRegular (p8_32_5, NONE));
          Expect.that ("M_{3/2}(8,chi5) cusp 0 regular", MF.cuspIsRegular (p8_32_5, SOME R.zero));
          Expect.that ("M_{3/2}(8,chi5) cusp 1/2 regular", MF.cuspIsRegular (p8_32_5, SOME (q (1, 2))));
          Expect.that ("M_{3/2}(8,chi5) cusp 1/4 irregular", not (MF.cuspIsRegular (p8_32_5, SOME (q (1, 4)))));
          Expect.that ("cuspIsRegular huge den no overflow",
            MF.cuspIsRegular (mkTrivParams (12, 2), SOME (R.make (z 1, bigDen))))
        end);

      (* theta with odd order-6 psi whose nebentypus has odd order 3 *)
      tryBlock ("audit-theta-odd-order6", fn () =>
        let
          val (g28, c11) = conrey (28, 11)
          val th = MF.theta (SOME (g28, c11))
          val (tp, fp) = MF.params th
          val cs = MF.coefs (th, 9, NONE)
          val a1 = Vector.sub (cs, 1)
          val a9 = Vector.sub (cs, 9)
          val modP = RP.fromIntPoly fp
          val r3 = ZS.charEvalRat (g28, c11, z 3)
          val expA9 =
            if r3 = q (1, 6) then
              RP.fromCoeffs (Vector.fromList [R.fromInt 6, R.fromInt 6])
            else
              RP.fromCoeffs (Vector.fromList [R.zero, R.fromInt ~6])
        in
          Expect.eq Int.toString ("theta(28,11) level", 3136, fn () => #level tp);
          Expect.eq R.toString ("theta(28,11) weight", q (3, 2), fn () => #weight tp);
          Expect.eq Int.toString ("theta(28,11) field deg", 2, fn () => IP.degree fp);
          expectRatCoef ("theta(28,11) a_1", R.fromInt 2, a1);
          Expect.that ("theta(28,11) a_9 = 6*psi(3) in Q(zeta_3)",
            polyModEqZero (RP.sub (a9, expA9), modP))
        end);

      (* Non-squarefree Eisenstein spaces + cyclotomic projection + toBasis *)
      tryBlock ("audit-nonsquarefree-eisenstein-and-toBasis", fn () =>
        let
          val e2_9 = MF.init (mkTrivParams (9, 2), MF.Eisenstein)
          val e2_16 = MF.init (mkTrivParams (16, 2), MF.Eisenstein)
          val e2_25 = MF.init (mkTrivParams (25, 2), MF.Eisenstein)
          val (g7, c6) = conrey (7, 6)
          val e1_49 = MF.init (mkParams (49, R.one, ZS.charInduce (g7, c6, z 49)), MF.Eisenstein)
          val s13_cusp = MF.init (mkParams (13, R.fromInt 2, conrey (13, 4)), MF.Cuspidal)
          val b13 = List.hd (MF.basis s13_cusp)
          val tb13 = MF.toBasis (s13_cusp, b13)
        in
          Expect.eq Int.toString ("dim E_2(9)", 3, fn () => List.length (MF.basis e2_9));
          Expect.eq Int.toString ("dim E_2(16)", 5, fn () => List.length (MF.basis e2_16));
          Expect.eq Int.toString ("dim E_2(25)", 5, fn () => List.length (MF.basis e2_25));
          Expect.eq Int.toString ("dim E_1(49,-7)", 4, fn () => List.length (MF.basis e1_49));
          Expect.that ("toBasis E_2(25) basis[0]",
            case MF.toBasis (e2_25, List.hd (MF.basis e2_25)) of SOME _ => true | NONE => false);
          Expect.that ("toBasis cyclotomic S_2(13,chi4) basis[0] = #[1]",
            case tb13 of
              SOME v => Vector.length v = 1 andalso Vector.sub (v, 0) = R.one
            | NONE => false)
        end);

      (* Half-integral cuspidality at N = 8 mod 16 with 8 | cond(chi) *)
      tryBlock ("audit-half-int-cuspidal-r2-3", fn () =>
        let
          val p8_52_5 = mkParams (8, q (5, 2), conrey (8, 5))
          val sC = MF.init (p8_52_5, MF.Cuspidal)
          val sE = MF.init (p8_52_5, MF.Eisenstein)
          val p24_32_11 = mkParams (24, q (3, 2), conrey (24, 11))
          val sC24 = MF.init (p24_32_11, MF.Cuspidal)
        in
          Expect.eq Int.toString ("S_{5/2}(8,chi5) basis len", 0, fn () => List.length (MF.basis sC));
          Expect.eq Int.toString ("E_{5/2}(8,chi5) basis len", 3, fn () => List.length (MF.basis sE));
          Expect.eq Int.toString ("S_{3/2}(24,chi11) basis len", 0, fn () => List.length (MF.basis sC24))
        end);

      (* Half-integral Hecke T_{p^2} and T_{p^4} at weight k = 1/2 *)
      tryBlock ("audit-hecke-weight-1-2", fn () =>
        let
          val s12_4 = MF.init (mkHalfParams (4, 1), MF.FullSpace)
          val th = MF.theta NONE
          val t9 = MF.hecke (s12_4, th, 9)
          val t25 = MF.hecke (s12_4, th, 25)
          val t81 = MF.hecke (s12_4, th, 81)
        in
          expectRatCoefs ("T_9(Theta)(0..9)",
            [q (4, 3), q (8, 3), R.zero, R.zero, q (8, 3), R.zero, R.zero, R.zero, R.zero, q (8, 3)], t9);
          expectRatCoefs ("T_25(Theta)(0..9)",
            [q (6, 5), q (12, 5), R.zero, R.zero, q (12, 5), R.zero, R.zero, R.zero, R.zero, q (12, 5)], t25);
          expectRatCoefs ("T_81(Theta)(0..4)",
            [q (13, 9), q (26, 9), R.zero, R.zero, q (26, 9)], t81)
        end);

      (* Weight-1 traceForm *)
      tryBlock ("audit-traceForm-weight-1", fn () =>
        let
          val tr23 = MF.traceForm (mkParams (23, R.one, conrey (23, 22)))
          val tr124 = MF.traceForm (mkParams (124, R.one, conrey (124, 67)))
          val (_, fp124) = MF.params tr124
          val mod124 = RP.fromIntPoly fp124
          val cs124 = MF.coefs (tr124, 10, NONE)
          val a5 = Vector.sub (cs124, 5)
          val a6 = Vector.sub (cs124, 6)
        in
          expectIntCoefs ("traceForm S_1(23,-23)(0..15)",
            [0, 1, ~1, ~1, 0, 0, 1, 0, 1, 0, 0, 0, 0, ~1, 0, 0], tr23);
          expectRatCoef ("traceForm S_1(124,chi67) a_0", R.zero, Vector.sub (cs124, 0));
          expectRatCoef ("traceForm S_1(124,chi67) a_1", R.fromInt 2, Vector.sub (cs124, 1));
          expectRatCoef ("traceForm S_1(124,chi67) a_2", R.zero, Vector.sub (cs124, 2));
          expectRatCoef ("traceForm S_1(124,chi67) a_4", R.fromInt ~2, Vector.sub (cs124, 4));
          Expect.that ("traceForm S_1(124,chi67) a_5^2 + 2*a_5 + 4 = 0",
            polyModEqZero (evalRatPolyAtPoly ([R.one, R.fromInt 2, R.fromInt 4], a5), mod124));
          expectRatCoef ("traceForm S_1(124,chi67) a_5 + a_6 = -2", R.fromInt ~2, RP.add (a5, a6))
        end);

      (* Atkin-Lehner on non-squarefree Eisenstein and weight 0 *)
      tryBlock ("audit-atkin-nonsquarefree-and-w0", fn () =>
        let
          val e2_9 = MF.init (mkTrivParams (9, 2), MF.Eisenstein)
          val e4_9 = MF.init (mkTrivParams (9, 4), MF.Eisenstein)
          val ad2 = MF.atkinInit (e2_9, 9)
          val ad4 = MF.atkinInit (e4_9, 9)
          val m0_3 = MF.init (mkTrivParams (3, 0), MF.FullSpace)
          val ad0 = MF.atkinInit (m0_3, 3)
          val b0 = List.hd (MF.basis m0_3)
        in
          Expect.that ("W_9^2 = I on E_2(9)",
            List.all (fn b => MF.isEqual (MF.atkin (ad2, MF.atkin (ad2, b)), b)) (MF.basis e2_9));
          Expect.that ("W_9^2 = I on E_4(9)",
            List.all (fn b => MF.isEqual (MF.atkin (ad4, MF.atkin (ad4, b)), b)) (MF.basis e4_9));
          Expect.that ("W_3(1) = 1 on M_0(3)", MF.isEqual (MF.atkin (ad0, b0), b0))
        end);

      (* isEtaQuo on non-cached forms, conductor on degree-2 eigenform, twist, large-exp fromEtaQuo *)
      tryBlock ("audit-isEtaQuo-conductor-twist-eta", fn () =>
        let
          val dLin = MF.linear ([MF.delta ()], [R.one])
          val s23_new = MF.init (mkTrivParams (23, 2), MF.NewCuspidal)
          val f23 = List.hd (MF.eigenBasis s23_new)
          val s46_full = MF.init (mkTrivParams (46, 2), MF.FullSpace)
          val tw4 = MF.twist (f11, z 4)
          val (pTw4, _) = MF.params tw4
          val bigEta = MF.fromEtaQuo [(1, 240)]
          val (pBig, _) = MF.params bigEta
        in
          Expect.that ("isEtaQuo(fromEll 11a1) = SOME [(1,2),(11,2)]",
            MF.isEtaQuo f11 = SOME [(1, 2), (11, 2)]);
          Expect.that ("isEtaQuo(linear Delta) = SOME [(1,24)]",
            MF.isEtaQuo dLin = SOME [(1, 24)]);
          Expect.eq Int.toString ("conductor(f23 in M_2(46))", 23, fn () => MF.conductor (s46_full, f23));
          Expect.eq Int.toString ("twist(f11, 4) level", 44, fn () => #level pTw4);
          expectIntCoefs ("twist(f11, 4)(0..10)", [0, 1, 0, ~1, 0, 1, 0, ~2, 0, ~2, 0], tw4);
          expectMathError ("err-twist-zero", MathError.Domain, fn () => MF.twist (f11, z 0));
          Expect.eq Int.toString ("fromEtaQuo [(1,240)] level", 1, fn () => #level pBig);
          Expect.eq R.toString ("fromEtaQuo [(1,240)] weight", R.fromInt 120, fn () => #weight pBig);
          expectRatCoef ("fromEtaQuo [(1,240)] a_10", R.one, MF.coef (bigEta, 10));
          expectRatCoef ("fromEtaQuo [(1,240)] a_11", R.fromInt ~240, MF.coef (bigEta, 11))
        end)
    end

  val tests =
    Test.describe "math/modform/modform_core"
      [Test.it "dimensions-and-sturm" testDimensionsAndSturm,
       Test.it "spaces-trace-basis-split" testSpacesTraceBasisSplit,
       Test.it "standard-forms-hecke-atkin" testStandardFormsAndHeckeAtkin,
       Test.it "cusps-cosets-algebra-errors" testCuspsCosetsAlgebraAndErrors,
       Test.it "audit-regressions-core" testAuditRegressionsCore]
end

structure ModFormCoreTestMain =
  Main (struct val name = "math/modform/modform_core" val tests = ModFormCoreTest.tests end)
val () = ModFormCoreTestMain.main ()
