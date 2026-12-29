(* libraries: test/unit rational math/algebra math/nt math/poly math/padic math/linalg math/realinf math/nf math/curve math/modform *)
(* M28 black-box acceptance tests for lib/math/modform Part 3: ModSym & Pollack-Stevens p-adic L-functions. *)

structure ModSymPadicTest =
struct
  structure R = Rational
  structure Z = IntInf
  structure IP = IntPoly
  structure RP = RatPoly
  structure IM = IntMat
  structure RM = RatMat
  structure CB = ComplexBall
  structure PS = PowerSeries
  structure RC = RingCtx
  structure MS = ModSym

  fun z (n : int) : Z.int = Z.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intPoly (cs : int list) : IP.t =
    IP.fromCoeffs (Vector.fromList (List.map z cs))

  fun mkCurveQ (a1 : int, a2 : int, a3 : int, a4 : int, a6 : int) : Ell.curve_q =
    Ell.initQ
      {model = {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3,
                a4 = R.fromInt a4, a6 = R.fromInt a6},
       prec = 64}

  fun ratPolyAsRat (p : RP.t) : R.t option =
    if RP.isZero p then SOME R.zero
    else if RP.degree p = 0 then SOME (RP.coeff (p, 0))
    else NONE

  fun expectRatPolyConst (label : string, expected : R.t, p : RP.t) : unit =
    case ratPolyAsRat p of
      SOME r => Expect.eq R.toString (label, expected, fn () => r)
    | NONE => Expect.that (label ^ ": expected constant RatPoly, got " ^ RP.toString ("x", p), false)

  fun rpToString (p : RP.t) : string = RP.toString ("x", p)

  fun ratMatTrace (m : RM.t) : R.t =
    let
      val n = RM.rows m
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, R.+ (acc, RM.sub (m, i, i)))
    in
      loop (0, R.zero)
    end

  fun ratMatEq (a : RM.t, b : RM.t) : bool =
    if RM.rows a <> RM.rows b orelse RM.cols a <> RM.cols b then false
    else
      let
        val diff = RM.subMat (a, b)
        val r = RM.rows diff
        val c = RM.cols diff
        fun checkRow i =
          if i >= r then true
          else
            let
              fun checkCol j =
                if j >= c then true
                else RM.sub (diff, i, j) = R.zero andalso checkCol (j + 1)
            in
              checkCol 0 andalso checkRow (i + 1)
            end
      in
        checkRow 0
      end

  fun sl2Det (g : Qfb.sl2) : Z.int =
    Z.- (Z.* (#u00 g, #u11 g), Z.* (#u01 g, #u10 g))

  fun sl2Mul (a : Qfb.sl2, b : Qfb.sl2) : Qfb.sl2 =
    {u00 = Z.+ (Z.* (#u00 a, #u00 b), Z.* (#u01 a, #u10 b)),
     u01 = Z.+ (Z.* (#u00 a, #u01 b), Z.* (#u01 a, #u11 b)),
     u10 = Z.+ (Z.* (#u10 a, #u00 b), Z.* (#u11 a, #u10 b)),
     u11 = Z.+ (Z.* (#u10 a, #u01 b), Z.* (#u11 a, #u11 b))}

  fun sl2Inv (g : Qfb.sl2) : Qfb.sl2 =
    {u00 = #u11 g, u01 = Z.~ (#u01 g), u10 = Z.~ (#u10 g), u11 = #u00 g}

  val sl2Id : Qfb.sl2 = {u00 = z 1, u01 = z 0, u10 = z 0, u11 = z 1}

  fun sl2InGamma0 (n : int, g : Qfb.sl2) : bool =
    sl2Det g = z 1 andalso Z.rem (#u10 g, z n) = z 0

  fun sl2PslEq (a : Qfb.sl2, b : Qfb.sl2) : bool =
    (#u00 a = #u00 b andalso #u01 a = #u01 b andalso #u10 a = #u10 b andalso #u11 a = #u11 b)
    orelse
    (#u00 a = Z.~ (#u00 b) andalso #u01 a = Z.~ (#u01 b) andalso
     #u10 a = Z.~ (#u10 b) andalso #u11 a = Z.~ (#u11 b))

  fun evalPathWord (gens : Qfb.sl2 vector, word : int list) : Qfb.sl2 =
    let
      val zeroBased = List.exists (fn k => k = 0) word
      fun step (k, acc) =
        if zeroBased then
          sl2Mul (acc, Vector.sub (gens, k))
        else if k > 0 then
          sl2Mul (acc, Vector.sub (gens, k - 1))
        else
          sl2Mul (acc, sl2Inv (Vector.sub (gens, ~k - 1)))
    in
      List.foldl step sl2Id word
    end

  fun padicEqMod (f : Padic.field, actual : Padic.t, expected : R.t, modExp : int) : bool =
    let
      val prec = Int.max (16, modExp + 10)
      val diff = Padic.sub (f, actual, Padic.fromRat (f, expected, prec))
    in
      Padic.valuation diff >= modExp
    end

  fun expectPadicMod (label : string, f : Padic.field, actual : Padic.t, expected : R.t, modExp : int) : unit =
    if padicEqMod (f, actual, expected, modExp) then
      Expect.that (label, true)
    else
      Expect.that
        (label ^ ": got " ^ Padic.toString (f, actual) ^
         ", expected " ^ R.toString expected ^ " mod p^" ^ Int.toString modExp,
         false)

  fun expectPadicVecZeroMod (label : string, f : Padic.field, v : Padic.t vector, modExp : int) : unit =
    let
      val ok =
        List.tabulate (Vector.length v, fn i => Padic.valuation (Vector.sub (v, i)) >= modExp)
    in
      Expect.that (label, List.all (fn b => b) ok)
    end

  fun subDim (m : MS.space, sub : MS.subspace) : int =
    RM.rows (MS.hecke (m, 2, SOME sub))

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected MathError kind", false)

  fun expectAnyError (label : string, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error _ => Expect.that (label, true)

  fun tryBlock (label : string, f : unit -> unit) : unit =
    f ()
    handle MathError.Error e => Expect.that (label ^ ": " ^ MathError.format e, false)
         | ex => Expect.that (label ^ ": raised " ^ exnMessage ex, false)

  (* ======================================================================== *)
  (* 1. Spaces, dimensions, cuspidal/eisenstein/newSpace, Farey & pathLog     *)
  (* ======================================================================== *)

  fun testSpacesAndFarey () =
    let
      val dimCases = [
        (1, 2, 0, 0, 0, 0, 0),
        (1, 4, 1, 1, 0, 1, 0),
        (1, 6, 0, 1, 0, 1, 0),
        (1, 12, 0, 3, 2, 1, 2),
        (1, 12, 1, 2, 1, 1, 1),
        (1, 12, ~1, 1, 1, 0, 1),
        (2, 4, 1, 2, 0, 2, 0),
        (2, 8, 1, 3, 1, 2, 1),
        (3, 6, 1, 3, 1, 2, 1),
        (4, 2, 1, 2, 0, 2, 0),
        (4, 3, 1, 0, 0, 0, 0),
        (5, 4, 1, 3, 1, 2, 1),
        (5, 4, ~1, 1, 1, 0, 1),
        (6, 2, 1, 3, 0, 3, 0),
        (6, 4, 1, 5, 1, 4, 1),
        (8, 2, 1, 3, 0, 3, 0),
        (9, 2, 1, 2, 0, 2, 0),
        (9, 4, 1, 4, 1, 3, 1),
        (11, 2, 0, 3, 2, 1, 2),
        (11, 2, 1, 2, 1, 1, 1),
        (11, 2, ~1, 1, 1, 0, 1),
        (11, 3, 0, 0, 0, 0, 0),
        (12, 4, 1, 9, 3, 6, 1),
        (14, 2, 0, 5, 2, 3, 2),
        (14, 2, 1, 4, 1, 3, 1),
        (14, 2, ~1, 1, 1, 0, 1),
        (15, 2, 1, 4, 1, 3, 1),
        (16, 2, 1, 4, 0, 4, 0),
        (22, 2, 0, 7, 4, 3, 0),
        (22, 2, 1, 5, 2, 3, 0),
        (23, 2, 1, 3, 2, 1, 2),
        (25, 2, 1, 3, 0, 3, 0),
        (25, 2, ~1, 2, 0, 2, 0),
        (25, 4, ~1, 7, 5, 2, 3),
        (26, 2, 1, 5, 2, 3, 2),
        (27, 2, 1, 4, 1, 3, 1),
        (32, 2, 1, 6, 1, 5, 1),
        (37, 2, 1, 3, 2, 1, 2)
      ]

      val cosetLens = [
        (1, 1), (2, 3), (6, 12), (11, 12), (14, 24), (22, 36)
      ]

      val fareyLevels = [1, 2, 3, 6, 11, 14, 23]
    in
      tryBlock ("spaces-dims", fn () =>
        List.app (fn (n, k, s, expDim, expCusp, expEis, expNew) =>
          let
            val tag = "M_" ^ Int.toString k ^ "(" ^ Int.toString n ^ "," ^ Int.toString s ^ ")"
            val m = MS.init {level = n, weight = k, sign = s}
            val cusp = MS.cuspidal m
            val eis = MS.eisenstein m
            val nw = MS.newSpace m
          in
            Expect.eq Int.toString (tag ^ " getLevel", n, fn () => MS.getLevel m);
            Expect.eq Int.toString (tag ^ " getWeight", k, fn () => MS.getWeight m);
            Expect.eq Int.toString (tag ^ " getSign", s, fn () => MS.getSign m);
            Expect.eq Int.toString (tag ^ " dim", expDim, fn () => MS.dim m);
            Expect.eq Int.toString (tag ^ " cuspidal dim", expCusp, fn () => subDim (m, cusp));
            Expect.eq Int.toString (tag ^ " eisenstein dim", expEis, fn () => subDim (m, eis));
            Expect.eq Int.toString (tag ^ " newSpace dim", expNew, fn () => subDim (m, nw));
            Expect.eq Int.toString (tag ^ " cusp + eis = dim", expDim,
              fn () => subDim (m, cusp) + subDim (m, eis))
          end) dimCases);

      tryBlock ("cosets", fn () =>
        List.app (fn (n, expLen) =>
          let
            val m = MS.init {level = n, weight = 2, sign = 0}
            val cs = MS.cosets m
            val len = Vector.length cs
            fun pairwiseDistinct i =
              if i >= len then true
              else
                let
                  val gi = Vector.sub (cs, i)
                  fun loopJ j =
                    if j >= len then true
                    else
                      let
                        val gj = Vector.sub (cs, j)
                        val diff = sl2Mul (gi, sl2Inv gj)
                      in
                        not (sl2InGamma0 (n, diff)) andalso loopJ (j + 1)
                      end
                in
                  loopJ (i + 1) andalso pairwiseDistinct (i + 1)
                end
          in
            Expect.eq Int.toString ("cosets(" ^ Int.toString n ^ ") len", expLen, fn () => len);
            Expect.that ("cosets(" ^ Int.toString n ^ ") all det=1",
              List.all (fn g => sl2Det g = z 1) (vecToList cs));
            Expect.that ("cosets(" ^ Int.toString n ^ ") pairwise inequivalent",
              pairwiseDistinct 0)
          end) cosetLens);

      tryBlock ("farey-and-polygon", fn () =>
        List.app (fn n =>
          let
            val fp = MS.farey n
            val poly = MS.polygon n
            fun checkFp (kind, x : MS.farey_poly) =
              (Expect.that (kind ^ "(" ^ Int.toString n ^ ") non-empty cusps",
                 Vector.length (#cusps x) >= 1);
               Expect.eq Int.toString (kind ^ "(" ^ Int.toString n ^ ") pairing/gens len",
                 Vector.length (#gens x), fn () => Vector.length (#pairing x));
               Expect.that (kind ^ "(" ^ Int.toString n ^ ") gens in Gamma_0(N)",
                 List.all (fn g => sl2InGamma0 (n, g)) (vecToList (#gens x))))
          in
            checkFp ("farey", fp);
            checkFp ("polygon", poly)
          end) fareyLevels);

      tryBlock ("pathGens-and-pathLog", fn () =>
        List.app (fn (n, k) =>
          let
            val m = MS.init {level = n, weight = k, sign = 0}
            val (gens, rels) = MS.pathGens m
            val numGens = Vector.length gens
            val tMat : Qfb.sl2 = {u00 = z 1, u01 = z 1, u10 = z 0, u11 = z 1}
            val bMat : Qfb.sl2 = {u00 = z 1, u01 = z 0, u10 = z n, u11 = z 1}
            val cMat : Qfb.sl2 = {u00 = z (1 + n), u01 = z 1, u10 = z n, u11 = z 1}
          in
            Expect.that ("pathGens(" ^ Int.toString n ^ ") non-empty", numGens >= 1);
            Expect.that ("pathGens(" ^ Int.toString n ^ ") rels non-neg",
              IM.rows rels >= 0 andalso IM.cols rels >= 0);
            Expect.that ("pathGens(" ^ Int.toString n ^ ") in Gamma_0(N)",
              List.all (fn g => sl2InGamma0 (n, g)) (vecToList gens));
            Expect.that ("pathLog(I) = I",
              sl2PslEq (sl2Id, evalPathWord (gens, MS.pathLog (m, sl2Id))));
            List.app (fn g =>
              Expect.that ("pathLog(gen)",
                sl2PslEq (g, evalPathWord (gens, MS.pathLog (m, g))))) (vecToList gens);
            if numGens >= 2 then
              let
                val g0 = Vector.sub (gens, 0)
                val g1 = Vector.sub (gens, 1)
                val combo = sl2Mul (g0, sl2Inv g1)
                val deep = sl2Mul (sl2Mul (combo, sl2Mul (g0, g0)), g1)
              in
                Expect.that ("pathLog(g0 * g1^-1)",
                  sl2PslEq (combo, evalPathWord (gens, MS.pathLog (m, combo))));
                Expect.that ("pathLog(g0 * g1^-1 * g0^2 * g1)",
                  sl2PslEq (deep, evalPathWord (gens, MS.pathLog (m, deep))))
              end
            else ();
            List.app (fn mat =>
              Expect.that ("pathLog(Gamma0 mat)",
                sl2PslEq (mat, evalPathWord (gens, MS.pathLog (m, mat))))) [tMat, bMat, cMat]
          end) [(1, 12), (3, 2), (5, 2), (6, 2), (7, 2), (9, 2), (11, 2), (13, 2), (14, 2)])
    end

  (* ======================================================================== *)
  (* 2. Hecke, Atkin-Lehner, star, split, lattice, qExpansion, fromHecke      *)
  (* ======================================================================== *)

  fun testOperatorsAndSplitting () =
    let
      fun expectIntQExp (label : string, expected : int list, got : RP.t vector) : unit =
        (Expect.eq Int.toString (label ^ " len", List.length expected, fn () => Vector.length got);
         List.tabulate (List.length expected, fn i =>
           expectRatPolyConst (label ^ "[" ^ Int.toString (i + 1) ^ "]",
             R.fromInt (List.nth (expected, i)),
             Vector.sub (got, i)));
         ())
    in
      tryBlock ("hecke-atkin-star-M11", fn () =>
        let
          val m11_0 = MS.init {level = 11, weight = 2, sign = 0}
          val m11_p = MS.init {level = 11, weight = 2, sign = 1}
          val m11_m = MS.init {level = 11, weight = 2, sign = ~1}
          val s11_0 = MS.cuspidal m11_0
          val e11_0 = MS.eisenstein m11_0
          val s11_p = MS.cuspidal m11_p
          val t2_full = MS.hecke (m11_0, 2, NONE)
          val t3_full = MS.hecke (m11_0, 3, NONE)
          val t2_cusp = MS.hecke (m11_0, 2, SOME s11_0)
          val t5_cusp = MS.hecke (m11_0, 5, SOME s11_0)
          val t2_eis = MS.hecke (m11_0, 2, SOME e11_0)
          val t11_eis = MS.hecke (m11_0, 11, SOME e11_0)
          val w11_cusp = MS.atkinLehner (m11_0, 11, SOME s11_0)
          val star_0 = MS.star (m11_0, NONE)
          val star_p = MS.star (m11_p, NONE)
          val star_m = MS.star (m11_m, NONE)
          val lat11 = MS.lattice (m11_0, s11_0)
          val sp11 = MS.split (m11_p, NONE, NONE)
          val q11 = MS.qExpansion (m11_p, List.hd sp11, 12)
          val h11 = MS.fromHecke (m11_p, [(2, intPoly [2, 1])])
          val h11Eis = MS.fromHecke (m11_p, [(2, intPoly [~3, 1])])
          val h11Bad = MS.fromHecke (m11_p, [(2, intPoly [2, 1]), (3, intPoly [~5, 1])])
        in
          Expect.that ("M11 T2*T3 = T3*T2",
            ratMatEq (RM.mul (t2_full, t3_full), RM.mul (t3_full, t2_full)));
          Expect.that ("M11 T2*star = star*T2",
            ratMatEq (RM.mul (t2_full, star_0), RM.mul (star_0, t2_full)));
          Expect.that ("M11 star^2 = I",
            ratMatEq (RM.mul (star_0, star_0), RM.identity 3));
          Expect.eq R.toString ("M11 tr(star_0) = dim(+) - dim(-) = 1",
            R.one, fn () => ratMatTrace star_0);
          Expect.that ("M11+ star = I", ratMatEq (star_p, RM.identity 2));
          Expect.that ("M11- star = -I", ratMatEq (star_m, RM.scale (R.fromInt ~1, RM.identity 1)));
          Expect.that ("S11 T2 = -2*I", ratMatEq (t2_cusp, RM.scale (R.fromInt ~2, RM.identity 2)));
          Expect.that ("S11 T5 = I", ratMatEq (t5_cusp, RM.identity 2));
          Expect.eq R.toString ("E11 T2 = 3", R.fromInt 3, fn () => RM.sub (t2_eis, 0, 0));
          Expect.eq R.toString ("E11 T11 = 1", R.one, fn () => RM.sub (t11_eis, 0, 0));
          Expect.that ("S11 W11 = -I", ratMatEq (w11_cusp, RM.scale (R.fromInt ~1, RM.identity 2)));
          Expect.eq Int.toString ("S11 lattice rank = 2", 2, fn () => IM.rank lat11);
          Expect.eq Int.toString ("M11+ split len = 1", 1, fn () => List.length sp11);
          Expect.eq Int.toString ("S11+ lattice rank = 1", 1, fn () => IM.rank (MS.lattice (m11_p, s11_p)));
          expectIntQExp ("M11+ qExpansion(1..12)",
            [1, ~2, ~1, 2, 1, 2, ~2, 0, ~2, ~2, 1, ~2], q11);
          Expect.eq Int.toString ("fromHecke(T2+2=0) dim = 1", 1, fn () => subDim (m11_p, h11));
          expectIntQExp ("fromHecke(T2+2=0) qExp(1..8)", [1, ~2, ~1, 2, 1, 2, ~2, 0],
            MS.qExpansion (m11_p, h11, 8));
          Expect.eq Int.toString ("fromHecke(T2-3=0) dim = 1", 1, fn () => subDim (m11_p, h11Eis));
          Expect.eq R.toString ("fromHecke(T2-3=0) T3 = 4", R.fromInt 4,
            fn () => RM.sub (MS.hecke (m11_p, 3, SOME h11Eis), 0, 0));
          Expect.eq Int.toString ("fromHecke incompatible dim = 0", 0, fn () => subDim (m11_p, h11Bad))
        end);

      tryBlock ("hecke-atkin-M14-and-M22", fn () =>
        let
          val m14 = MS.init {level = 14, weight = 2, sign = 1}
          val w2 = MS.atkinLehner (m14, 2, NONE)
          val w7 = MS.atkinLehner (m14, 7, NONE)
          val w14 = MS.atkinLehner (m14, 14, NONE)
          val t3 = MS.hecke (m14, 3, NONE)
          val sp14 = MS.split (m14, NONE, NONE)
          val m22 = MS.init {level = 22, weight = 2, sign = 1}
        in
          Expect.that ("M14 W2^2 = I", ratMatEq (RM.mul (w2, w2), RM.identity 4));
          Expect.that ("M14 W7^2 = I", ratMatEq (RM.mul (w7, w7), RM.identity 4));
          Expect.that ("M14 W14^2 = I", ratMatEq (RM.mul (w14, w14), RM.identity 4));
          Expect.that ("M14 W2*W7 = W14", ratMatEq (RM.mul (w2, w7), w14));
          Expect.that ("M14 W2*T3 = T3*W2", ratMatEq (RM.mul (w2, t3), RM.mul (t3, w2)));
          Expect.eq Int.toString ("M14+ split len = 1", 1, fn () => List.length sp14);
          expectIntQExp ("M14+ qExp(1..10)", [1, ~1, ~2, 1, 0, 2, 1, ~1, 1, 0],
            MS.qExpansion (m14, List.hd sp14, 10));
          Expect.eq Int.toString ("M22+ split(new) len = 0", 0,
            fn () => List.length (MS.split (m22, NONE, NONE)))
        end);

      tryBlock ("split-and-qExp-M23-M37-M5_4-M1_12", fn () =>
        let
          (* S_2(23): irreducible 2-dim eigenform over Q(sqrt(5)) *)
          val m23 = MS.init {level = 23, weight = 2, sign = 1}
          val s23 = MS.cuspidal m23
          val t2_23 = MS.hecke (m23, 2, SOME s23)
          val t3_23 = MS.hecke (m23, 3, SOME s23)
          val sp23 = MS.split (m23, NONE, NONE)
          val sp23Lim1 = MS.split (m23, NONE, SOME 1)
          val q23 = MS.qExpansion (m23, List.hd sp23, 10)
          val a = fn i => Vector.sub (q23, i - 1)
          val h23 = MS.fromHecke (m23, [(2, intPoly [~1, 1, 1])])

          (* S_2(37): two 1-dim rational eigenforms *)
          val m37 = MS.init {level = 37, weight = 2, sign = 1}
          val s37 = MS.cuspidal m37
          val sp37 = MS.split (m37, NONE, NONE)
          val h37a = MS.fromHecke (m37, [(2, intPoly [0, 1])])
          val h37b = MS.fromHecke (m37, [(2, intPoly [2, 1])])

          (* S_4(5): weight 4 *)
          val m5_4 = MS.init {level = 5, weight = 4, sign = 1}
          val w5_4 = MS.atkinLehner (m5_4, 5, NONE)
          val sp5_4 = MS.split (m5_4, NONE, NONE)

          (* S_12(1): Ramanujan Delta *)
          val m12 = MS.init {level = 1, weight = 12, sign = 1}
          val sp12 = MS.split (m12, NONE, NONE)
        in
          (* M23 *)
          Expect.eq rpToString ("S23 T2 charPoly = x^2 + x - 1",
            RP.fromIntPoly (intPoly [~1, 1, 1]), fn () => RM.charPoly t2_23);
          Expect.that ("S23 T2*T3 = T3*T2",
            ratMatEq (RM.mul (t2_23, t3_23), RM.mul (t3_23, t2_23)));
          Expect.eq Int.toString ("M23+ split len = 1", 1, fn () => List.length sp23);
          Expect.eq Int.toString ("M23+ split(lim=1) len = 0", 0, fn () => List.length sp23Lim1);
          Expect.eq Int.toString ("M23+ lattice rank = 2", 2, fn () => IM.rank (MS.lattice (m23, List.hd sp23)));
          Expect.eq Int.toString ("M23+ fromHecke(T2^2+T2-1) dim = 2", 2, fn () => subDim (m23, h23));
          Expect.eq Int.toString ("M23+ qExp len = 10", 10, fn () => Vector.length q23);
          expectRatPolyConst ("M23+ a_1 = 1", R.one, a 1);
          Expect.that ("M23+ a_2 non-rational", RP.degree (a 2) >= 1);
          Expect.that ("M23+ a_3 + 2*a_2 + 1 = 0",
            RP.isZero (RP.add (a 3, RP.add (RP.scale (R.fromInt 2, a 2), RP.one))));
          Expect.that ("M23+ a_4 + a_2 + 1 = 0",
            RP.isZero (RP.add (a 4, RP.add (a 2, RP.one))));
          Expect.that ("M23+ a_5 - 2*a_2 = 0",
            RP.isZero (RP.sub (a 5, RP.scale (R.fromInt 2, a 2))));
          Expect.that ("M23+ a_6 - a_2 + 2 = 0",
            RP.isZero (RP.sub (RP.add (a 6, RP.const (R.fromInt 2)), a 2)));
          Expect.that ("M23+ a_7 - 2*a_2 - 2 = 0",
            RP.isZero (RP.sub (a 7, RP.add (RP.scale (R.fromInt 2, a 2), RP.const (R.fromInt 2)))));
          Expect.that ("M23+ a_8 = a_3", RP.isZero (RP.sub (a 8, a 3)));
          expectRatPolyConst ("M23+ a_9 = 2", R.fromInt 2, a 9);
          Expect.that ("M23+ a_10 + 2*a_2 - 2 = 0",
            RP.isZero (RP.sub (RP.add (a 10, RP.scale (R.fromInt 2, a 2)), RP.const (R.fromInt 2))));

          (* M37 *)
          Expect.eq rpToString ("S37 T2 charPoly = x^2 + 2x",
            RP.fromIntPoly (intPoly [0, 2, 1]), fn () => RM.charPoly (MS.hecke (m37, 2, SOME s37)));
          Expect.eq rpToString ("S37 T3 charPoly = x^2 + 2x - 3",
            RP.fromIntPoly (intPoly [~3, 2, 1]), fn () => RM.charPoly (MS.hecke (m37, 3, SOME s37)));
          Expect.eq Int.toString ("M37+ split len = 2", 2, fn () => List.length sp37);
          Expect.eq Int.toString ("M37+ fromHecke(37a) dim = 1", 1, fn () => subDim (m37, h37a));
          Expect.eq Int.toString ("M37+ fromHecke(37b) dim = 1", 1, fn () => subDim (m37, h37b));
          expectIntQExp ("M37+ 37a qExp(1..10)", [1, 0, 1, ~2, 0, 0, ~1, 0, ~2, 0],
            MS.qExpansion (m37, h37a, 10));
          expectIntQExp ("M37+ 37b qExp(1..10)", [1, ~2, ~3, 2, ~2, 6, ~1, 0, 6, 4],
            MS.qExpansion (m37, h37b, 10));

          (* M5_4 *)
          Expect.that ("M5_4+ W5^2 = I", ratMatEq (RM.mul (w5_4, w5_4), RM.identity 3));
          Expect.eq Int.toString ("M5_4+ split len = 1", 1, fn () => List.length sp5_4);
          expectIntQExp ("M5_4+ qExp(1..8)", [1, ~4, 2, 8, ~5, ~8, 6, 0],
            MS.qExpansion (m5_4, List.hd sp5_4, 8));

          (* M1_12 *)
          Expect.eq Int.toString ("M12+ split len = 1", 1, fn () => List.length sp12);
          expectIntQExp ("M12+ Delta qExp(1..10)",
            [1, ~24, 252, ~1472, 4830, ~6048, ~16744, 84480, ~113643, ~115920],
            MS.qExpansion (m12, List.hd sp12, 10));

          (* Non-squarefree higher weight: M_4(9) Atkin-Lehner & Hecke *)
          let
            val m9_4 = MS.init {level = 9, weight = 4, sign = 1}
            val w9 = MS.atkinLehner (m9_4, 9, NONE)
            val t2_9 = MS.hecke (m9_4, 2, NONE)
            val sp9_4 = MS.split (m9_4, NONE, NONE)
          in
            Expect.that ("M9_4+ W9^2 = I", ratMatEq (RM.mul (w9, w9), RM.identity 4));
            Expect.that ("M9_4+ W9*T2 = T2*W9", ratMatEq (RM.mul (w9, t2_9), RM.mul (t2_9, w9)));
            Expect.eq Int.toString ("M9_4+ split len = 1", 1, fn () => List.length sp9_4)
          end
        end)
    end

  (* ======================================================================== *)
  (* 3. fromEll, fromCusp, eval, isSymbol, petersson, ellWeilCurve            *)
  (* ======================================================================== *)

  fun testSymbolsEvaluationAndWeil () =
    let
      val e11a1 = mkCurveQ (0, ~1, 1, ~10, ~20)
      val e11a3 = mkCurveQ (0, ~1, 1, 0, 0)
      val e14a1 = mkCurveQ (1, 0, 1, 4, ~6)
      val e14a4 = mkCurveQ (1, 0, 1, ~36, ~70)
      val e15a1 = mkCurveQ (1, 1, 1, ~10, ~10)
      val e32a1 = mkCurveQ (0, 0, 0, 4, 0)
      val e37a1 = mkCurveQ (0, 0, 1, ~1, 0)
      val e37b1 = mkCurveQ (0, 1, 1, ~23, ~50)
    in
      tryBlock ("fromEll-eval-petersson", fn () =>
        let
          val (m11p, s11p) = MS.fromEll (e11a1, 1)
          val (m11m, s11m) = MS.fromEll (e11a1, ~1)
          val (m11_0, s11_0) = MS.fromEll (e11a1, 0)
          val (m11a3, s11a3) = MS.fromEll (e11a3, 1)
          val (m14, s14) = MS.fromEll (e14a1, 1)
          val (m15, s15) = MS.fromEll (e15a1, 1)
          val (m32p, s32p) = MS.fromEll (e32a1, 1)
          val (m32m, s32m) = MS.fromEll (e32a1, ~1)
          val (m37ap, s37ap) = MS.fromEll (e37a1, 1)
          val (m37am, s37am) = MS.fromEll (e37a1, ~1)
          val (m37bp, s37bp) = MS.fromEll (e37b1, 1)
          val (m37bm, s37bm) = MS.fromEll (e37b1, ~1)
          val p0oo = SOME (SOME R.zero, NONE)
          val p12oo = SOME (SOME (q (1, 2)), NONE)
          val p012 = SOME (SOME R.zero, SOME (q (1, 2)))
          val poo0 = SOME (NONE, SOME R.zero)
          val p13oo = SOME (SOME (q (1, 3)), NONE)
          val p15oo = SOME (SOME (q (1, 5)), NONE)
          val v0oo = MS.eval (m11p, s11p, NONE)
          val v12oo = MS.eval (m11p, s11p, p12oo)
          val v012 = MS.eval (m11p, s11p, p012)
          val voo0 = MS.eval (m11p, s11p, poo0)
        in
          Expect.eq Int.toString ("fromEll(11a1) level", 11, fn () => MS.getLevel m11p);
          Expect.eq Int.toString ("fromEll(11a1) weight", 2, fn () => MS.getWeight m11p);
          Expect.that ("isSymbol(11a1+)", MS.isSymbol (m11p, s11p));
          Expect.that ("isSymbol(11a1-)", MS.isSymbol (m11m, s11m));
          Expect.that ("isSymbol(11a1,0)", MS.isSymbol (m11_0, s11_0));
          expectRatPolyConst ("eval(11a1+, [0,oo]) = -1/5", q (~1, 5), v0oo);
          expectRatPolyConst ("eval(11a1+, explicit [0,oo]) = -1/5", q (~1, 5), MS.eval (m11p, s11p, p0oo));
          expectRatPolyConst ("eval(11a1+, [1/2,oo]) = 4/5", q (4, 5), v12oo);
          expectRatPolyConst ("eval(11a1+, [0,1/2]) = -1", R.fromInt ~1, v012);
          Expect.that ("eval additivity [0,1/2]+[1/2,oo]=[0,oo]",
            RP.isZero (RP.sub (RP.add (v012, v12oo), v0oo)));
          Expect.that ("eval antisymmetry [0,oo]+[oo,0]=0",
            RP.isZero (RP.add (v0oo, voo0)));
          Expect.that ("eval self [0,0]=0",
            RP.isZero (MS.eval (m11p, s11p, SOME (SOME R.zero, SOME R.zero))));
          Expect.that ("eval self [oo,oo]=0",
            RP.isZero (MS.eval (m11p, s11p, SOME (NONE, NONE))));
          expectRatPolyConst ("eval(11a1-, [0,oo]) = 0", R.zero, MS.eval (m11m, s11m, NONE));
          expectRatPolyConst ("eval(11a1-, [1/3,oo]) = -1/2", q (~1, 2), MS.eval (m11m, s11m, p13oo));
          expectRatPolyConst ("eval(11a1-, [1/5,oo]) = 0", R.zero, MS.eval (m11m, s11m, p15oo));
          expectRatPolyConst ("eval(11a3+, [0,oo]) = -1/25", q (~1, 25), MS.eval (m11a3, s11a3, NONE));
          expectRatPolyConst ("eval(14a1+, [0,oo]) = -1/6", q (~1, 6), MS.eval (m14, s14, NONE));
          expectRatPolyConst ("eval(15a1+, [0,oo]) = -1/4", q (~1, 4), MS.eval (m15, s15, NONE));
          expectRatPolyConst ("eval(32a1+, [0,oo]) = -1/4", q (~1, 4), MS.eval (m32p, s32p, NONE));
          expectRatPolyConst ("eval(32a1-, [1/3,oo]) = -1/2", q (~1, 2), MS.eval (m32m, s32m, p13oo));
          expectRatPolyConst ("eval(32a1-, [1/4,oo]) = -1/4", q (~1, 4),
            MS.eval (m32m, s32m, SOME (SOME (q (1, 4)), NONE)));
          expectRatPolyConst ("eval(37a1+, [0,oo]) = 0", R.zero, MS.eval (m37ap, s37ap, NONE));
          expectRatPolyConst ("eval(37b1+, [0,oo]) = -2/3", q (~2, 3), MS.eval (m37bp, s37bp, NONE));

          (* Petersson intersection pairing *)
          Expect.eq R.toString ("petersson(11a1+, 11a1-) = -1/2",
            q (~1, 2), fn () => MS.petersson (m11_0, s11p, s11m));
          Expect.eq R.toString ("petersson(11a1-, 11a1+) = 1/2",
            q (1, 2), fn () => MS.petersson (m11_0, s11m, s11p));
          Expect.eq R.toString ("petersson(11a1+, 11a1+) = 0",
            R.zero, fn () => MS.petersson (m11_0, s11p, s11p));
          Expect.eq R.toString ("petersson(37a1+, 37a1-) = -2",
            R.fromInt ~2, fn () => MS.petersson (m37ap, s37ap, s37am));
          Expect.eq R.toString ("petersson(37b1+, 37b1-) = -2",
            R.fromInt ~2, fn () => MS.petersson (m37bp, s37bp, s37bm));
          Expect.eq R.toString ("petersson(37a1+, 37b1-) = 0 (orthogonal)",
            R.zero, fn () => MS.petersson (m37ap, s37ap, s37bm))
        end);

      tryBlock ("fromCusp", fn () =>
        let
          val m11 = MS.init {level = 11, weight = 2, sign = 0}
          val c_oo = MS.fromCusp (m11, NONE)
          val c_1_11 = MS.fromCusp (m11, SOME (q (1, 11)))
          val c_0 = MS.fromCusp (m11, SOME R.zero)
          val c_1_2 = MS.fromCusp (m11, SOME (q (1, 2)))
          val m5_4 = MS.init {level = 5, weight = 4, sign = 0}
          val c5_oo = MS.fromCusp (m5_4, NONE)
          val c5_0 = MS.fromCusp (m5_4, SOME R.zero)
          val m12 = MS.init {level = 1, weight = 12, sign = 0}
          val c12_oo = MS.fromCusp (m12, NONE)
          val e12Poly = MS.eval (m12, c12_oo, NONE)
        in
          Expect.that ("isSymbol(fromCusp(11, oo))", MS.isSymbol (m11, c_oo));
          Expect.that ("isSymbol(fromCusp(11, 0))", MS.isSymbol (m11, c_0));
          expectRatPolyConst ("M11 eval(fromCusp(oo)) = -1", R.fromInt ~1, MS.eval (m11, c_oo, NONE));
          expectRatPolyConst ("M11 eval(fromCusp(1/11)) = -1", R.fromInt ~1, MS.eval (m11, c_1_11, NONE));
          expectRatPolyConst ("M11 eval(fromCusp(0)) = 1", R.one, MS.eval (m11, c_0, NONE));
          expectRatPolyConst ("M11 eval(fromCusp(1/2)) = 1", R.one, MS.eval (m11, c_1_2, NONE));
          Expect.that ("isSymbol(fromCusp(5, k=4, oo))", MS.isSymbol (m5_4, c5_oo));
          expectRatPolyConst ("M5_4 eval(fromCusp(oo)) = -1", R.fromInt ~1, MS.eval (m5_4, c5_oo, NONE));
          Expect.eq rpToString ("M5_4 eval(fromCusp(0)) = x^2",
            RP.fromIntPoly (intPoly [0, 0, 1]), fn () => MS.eval (m5_4, c5_0, NONE));
          Expect.that ("isSymbol(fromCusp(1, k=12, oo))", MS.isSymbol (m12, c12_oo));
          Expect.eq rpToString ("M12 eval(fromCusp(oo)) = x^10 - 1",
            RP.fromIntPoly (intPoly [~1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]), fn () => e12Poly);

          (* Odd weight: M_3(11) = 0, fromCusp must return a valid zero symbol *)
          let
            val m11_3 = MS.init {level = 11, weight = 3, sign = 0}
            val c11_3 = MS.fromCusp (m11_3, NONE)
          in
            Expect.that ("isSymbol(fromCusp(11, k=3, oo))", MS.isSymbol (m11_3, c11_3));
            Expect.that ("M11_3 eval(fromCusp(oo)) = 0", RP.isZero (MS.eval (m11_3, c11_3, NONE)))
          end
        end);

      tryBlock ("ellWeilCurve", fn () =>
        let
          val w11a1 = MS.ellWeilCurve e11a1
          val w11a3 = MS.ellWeilCurve e11a3
          val w14a1 = MS.ellWeilCurve e14a1
          val w14a4 = MS.ellWeilCurve e14a4
          val w15a1 = MS.ellWeilCurve e15a1
          val w32a1 = MS.ellWeilCurve e32a1
          val w37a1 = MS.ellWeilCurve e37a1
        in
          Expect.eq Int.toString ("ellWeilCurve(11a1) #class", 3, fn () => List.length (#classCurves w11a1));
          Expect.that ("ellWeilCurve(11a1) strongWeil ~= 11a1",
            Option.isSome (Ell.isIsomQ (#strongWeil w11a1, e11a1)));
          Expect.eq Int.toString ("ellWeilCurve(11a3) #class", 3, fn () => List.length (#classCurves w11a3));
          Expect.that ("ellWeilCurve(11a3) strongWeil ~= 11a1",
            Option.isSome (Ell.isIsomQ (#strongWeil w11a3, e11a1)));
          Expect.that ("ellWeilCurve(11a1) periods finite & non-empty",
            not (List.null (#periods w11a1)) andalso List.all CB.isFinite (#periods w11a1));
          Expect.eq Int.toString ("ellWeilCurve(14a1) #class", 6, fn () => List.length (#classCurves w14a1));
          Expect.that ("ellWeilCurve(14a1) strongWeil ~= 14a1",
            Option.isSome (Ell.isIsomQ (#strongWeil w14a1, e14a1)));
          Expect.that ("ellWeilCurve(14a4) strongWeil ~= 14a1",
            Option.isSome (Ell.isIsomQ (#strongWeil w14a4, e14a1)));
          Expect.eq Int.toString ("ellWeilCurve(15a1) #class", 8, fn () => List.length (#classCurves w15a1));
          Expect.that ("ellWeilCurve(15a1) strongWeil ~= 15a1",
            Option.isSome (Ell.isIsomQ (#strongWeil w15a1, e15a1)));
          Expect.eq Int.toString ("ellWeilCurve(32a1) #class", 4, fn () => List.length (#classCurves w32a1));
          Expect.that ("ellWeilCurve(32a1) strongWeil ~= 32a1",
            Option.isSome (Ell.isIsomQ (#strongWeil w32a1, e32a1)));
          Expect.eq Int.toString ("ellWeilCurve(37a1) #class", 1, fn () => List.length (#classCurves w37a1));
          Expect.that ("ellWeilCurve(37a1) strongWeil ~= 37a1",
            Option.isSome (Ell.isIsomQ (#strongWeil w37a1, e37a1)))
        end)
    end

  (* ======================================================================== *)
  (* 4. Pollack-Stevens overconvergent symbols & p-adic L-functions           *)
  (* ======================================================================== *)

  fun testPollackStevensAndPadicL () =
    let
      val e11a1 = mkCurveQ (0, ~1, 1, ~10, ~20)
      val e11a3 = mkCurveQ (0, ~1, 1, 0, 0)
      val e14a1 = mkCurveQ (1, 0, 1, 4, ~6)
      val e15a1 = mkCurveQ (1, 1, 1, ~10, ~10)
      val e37a1 = mkCurveQ (0, 0, 1, ~1, 0)
      val e43a1 = mkCurveQ (0, 1, 1, 0, 0)
      val e389a1 = mkCurveQ (0, 1, 1, ~2, 0)
    in
      tryBlock ("oms-and-msPadic-11a1-p5", fn () =>
        let
          val f5 = Padic.makeField (z 5)
          val qp5 = #ring (#field (Padic.valuedFieldCtx (f5, 8)))
          val (m11, s11p) = MS.fromEll (e11a1, 1)
          val (_, s11m) = MS.fromEll (e11a1, ~1)
          val ctx5 = MS.padicInit (m11, z 5, 5, NONE)
          val ctx5_ord = MS.padicInit (m11, z 5, 2, SOME 0)
          val ctx5_s1 = MS.padicInit (m11, z 5, 2, SOME 1)
          val oms5p = MS.toOms (ctx5, s11p)
          val ev_0_oo = MS.omsEval (ctx5, oms5p, (SOME R.zero, NONE))
          val ev_12_oo = MS.omsEval (ctx5, oms5p, (SOME (q (1, 2)), NONE))
          val ev_0_12 = MS.omsEval (ctx5, oms5p, (SOME R.zero, SOME (q (1, 2))))
          val ev_oo_0 = MS.omsEval (ctx5, oms5p, (NONE, SOME R.zero))
          fun vecAdd (u, v) =
            Vector.tabulate (Vector.length u, fn i =>
              Padic.add (f5, Vector.sub (u, i), Vector.sub (v, i)))
          fun vecSub (u, v) =
            Vector.tabulate (Vector.length u, fn i =>
              Padic.sub (f5, Vector.sub (u, i), Vector.sub (v, i)))
          val mu5p = MS.padicMoments (ctx5, s11p, NONE)
          val mu5p_ord = MS.padicMoments (ctx5_ord, s11p, NONE)
          val mu5p_s1 = MS.padicMoments (ctx5_s1, s11p, NONE)
          val mu5m = MS.padicMoments (ctx5, s11m, NONE)
          val ser5 = MS.padicSeries (mu5p, 0)
          val c0 = PS.coeff qp5 (ser5, 0)
          val c1 = PS.coeff qp5 (ser5, 1)
          val c2 = PS.coeff qp5 (ser5, 2)
          val log1p = Padic.log (f5, Padic.fromInt (f5, z 6, 12))
          val lp00 = MS.padicL (mu5p, NONE, 0)
          val lp00_s0 = MS.padicL (mu5p, SOME 0, 0)
          val lp01 = MS.padicL (mu5p, NONE, 1)
          val lp02 = MS.padicL (mu5p, NONE, 2)
          val lp10_plus = MS.padicL (mu5p, SOME 1, 0)
          val lp10_minus = MS.padicL (mu5m, SOME 1, 0)
          val lp20 = MS.padicL (mu5p, SOME 2, 0)

          (* Twisted moments *)
          val mu_tw_m3 = MS.padicMoments (ctx5, s11m, SOME (z ~3))
          val mu_tw_m7 = MS.padicMoments (ctx5, s11m, SOME (z ~7))
        in
          Expect.that ("omsEval non-empty", Vector.length ev_0_oo >= 1);
          expectPadicVecZeroMod ("omsEval additivity [0,1/2]+[1/2,oo]=[0,oo]",
            f5, vecSub (vecAdd (ev_0_12, ev_12_oo), ev_0_oo), 5);
          expectPadicVecZeroMod ("omsEval antisymmetry [0,oo]+[oo,0]=0",
            f5, vecAdd (ev_0_oo, ev_oo_0), 5);
          (* 11a1: phi+([0,oo]) = -1/5, phi+([1/2,oo]) = 4/5 => 4*mu0([0,oo]) + mu0([1/2,oo]) = 0 *)
          expectPadicMod ("omsEval 0th moment ratio", f5,
            Padic.add (f5,
              Padic.mul (f5, Padic.fromInt (f5, z 4, 12), Vector.sub (ev_0_oo, 0)),
              Vector.sub (ev_12_oo, 0)),
            R.zero, 5);

          expectPadicMod ("11a1 p=5 padicSeries c0", f5, c0, R.fromInt 605, 5);
          expectPadicMod ("11a1 p=5 padicSeries c1", f5, c1, R.fromInt 345, 5);
          expectPadicMod ("11a1 p=5 padicSeries c2", f5, c2, R.fromInt 180, 4);
          expectPadicMod ("11a1 p=5 padicL(NONE, 0)", f5, lp00, R.fromInt 605, 5);
          expectPadicMod ("11a1 p=5 padicL(SOME 0, 0)", f5, lp00_s0, R.fromInt 605, 5);
          expectPadicMod ("11a1 p=5 padicInit(ord) matches",
            f5, MS.padicL (mu5p_ord, NONE, 0), R.fromInt 605, 2);
          expectPadicMod ("11a1 p=5 padicInit(slope=1) matches",
            f5, MS.padicL (mu5p_s1, NONE, 0), R.fromInt 605, 2);
          expectPadicMod ("11a1 p=5 padicL(NONE, 1)", f5, lp01, R.fromInt 850, 5);
          expectPadicMod ("11a1 p=5 padicL(NONE, 2)", f5, lp02, R.fromInt 1375, 5);
          expectPadicMod ("11a1 p=5 c1*log(1+5) = L'(1)",
            f5, Padic.sub (f5, Padic.mul (f5, c1, log1p), lp01), R.zero, 5);
          expectPadicMod ("11a1 p=5 (2*c2+c1)*log(1+5)^2 = L''(1)",
            f5,
            Padic.sub (f5,
              Padic.mul (f5,
                Padic.add (f5, Padic.mul (f5, Padic.fromInt (f5, z 2, 12), c2), c1),
                Padic.pow (f5, log1p, z 2)),
              lp02),
            R.zero, 5);
          expectPadicMod ("11a1 p=5 padicL(phi+, SOME 1, 0) = 0", f5, lp10_plus, R.zero, 5);
          expectPadicMod ("11a1 p=5 padicL(phi-, SOME 1, 0)", f5, lp10_minus, R.fromInt 9887, 5);
          expectPadicMod ("11a1 p=5 padicL(phi+, SOME 2, 0)", f5, lp20, R.fromInt 9230, 5);

          (* Twisted padicMoments -> padicL *)
          expectPadicMod ("11a1 p=5 twist D=-3 L(0)",
            f5, MS.padicL (mu_tw_m3, NONE, 0), R.fromInt 3249, 5);
          expectPadicMod ("11a1 p=5 twist D=-7 L(0) = 0",
            f5, MS.padicL (mu_tw_m7, NONE, 0), R.zero, 5);
          expectPadicMod ("11a1 p=5 twist D=-7 L(1)",
            f5, MS.padicL (mu_tw_m7, NONE, 1), R.fromInt 2705, 5)
        end);

      tryBlock ("oms-and-msPadic-11a1-p11", fn () =>
        let
          val f11 = Padic.makeField (z 11)
          val qp11 = #ring (#field (Padic.valuedFieldCtx (f11, 8)))
          val (m11, s11p) = MS.fromEll (e11a1, 1)
          val ctx11 = MS.padicInit (m11, z 11, 5, NONE)
          val mu11 = MS.padicMoments (ctx11, s11p, NONE)
          val ser11 = MS.padicSeries (mu11, 0)
        in
          expectPadicMod ("11a1 p=11 series c0 = 0", f11, PS.coeff qp11 (ser11, 0), R.zero, 5);
          expectPadicMod ("11a1 p=11 padicL(0,0) = 0", f11, MS.padicL (mu11, NONE, 0), R.zero, 5);
          expectPadicMod ("11a1 p=11 padicL(0,1)", f11, MS.padicL (mu11, NONE, 1), R.fromInt 1310903, 5)
        end);

      tryBlock ("ellPadic-suite", fn () =>
        let
          val f3 = Padic.makeField (z 3)
          val f5 = Padic.makeField (z 5)
          val f7 = Padic.makeField (z 7)
          val f11 = Padic.makeField (z 11)

          val lCases = [
            ("11a1 p=3 L(0)", e11a1, f3, 5, 0, NONE, R.fromInt 554, 5),
            ("11a1 p=11 L(1)", e11a1, f11, 5, 1, NONE, R.fromInt 1310903, 5),
            ("14a1 p=7 L(0)=0", e14a1, f7, 5, 0, NONE, R.zero, 5),
            ("15a1 p=5 L(0)=0", e15a1, f5, 5, 0, NONE, R.zero, 5),
            ("37a1 p=5 L(1)", e37a1, f5, 4, 1, NONE, R.fromInt 60, 4),
            ("43a1 p=3 L(1)", e43a1, f3, 4, 1, NONE, R.fromInt 78, 4),
            ("389a1 p=3 L(2)", e389a1, f3, 4, 2, NONE, R.fromInt 18, 3),
            ("389a1 p=5 L(2)", e389a1, f5, 4, 2, NONE, R.fromInt 400, 4)
          ]

          val lmAndBsdCases = [
            ("11a1 p=5", e11a1, f5, 5, NONE, (0, 1), 0, R.one, 5),
            ("11a1 p=11", e11a1, f11, 5, NONE, (1, 0), 1, R.one, 5),
            ("11a3 p=5", e11a3, f5, 5, NONE, (0, 0), 0, R.one, 5),
            (* True Reg_5(E11^8) = 4*5^2 + 2*5^3 + 0*5^4 + 3*5^5 + O(5^6) = 350 mod 5^5 (omegaRatio = 2) *)
            ("11a1 p=5 D=8", e11a1, f5, 5, SOME (z 8), (1, 1), 1, R.fromInt 350, 5),
            ("14a1 p=3", e14a1, f3, 5, NONE, (0, 1), 0, R.one, 4),
            ("43a1 p=3", e43a1, f3, 4, NONE, (1, 0), 1, q (20, 3), 2),
            ("389a1 p=3", e389a1, f3, 4, NONE, (2, 0), 2, R.fromInt 8, 2)
          ]
        in
          List.app (fn (lbl, e, f, relPrec, r, discOpt, expRat, modExp) =>
            let
              val p = Padic.prime f
              val got = MS.ellPadicL (e, p, relPrec, r, discOpt)
            in
              expectPadicMod (lbl, f, got, expRat, modExp)
            end) lCases;

          List.app (fn (lbl, e, f, relPrec, discOpt, (expLam, expMu), expRank, expLead, modExp) =>
            let
              val p = Padic.prime f
              val (lam, mu) = MS.ellPadicLambdaMu (e, p, discOpt)
              val {rank, leadingTerm} = MS.ellPadicBsd (e, p, relPrec, discOpt)
            in
              Expect.eq Int.toString (lbl ^ " lambda", expLam, fn () => lam);
              Expect.eq Int.toString (lbl ^ " mu", expMu, fn () => mu);
              Expect.eq Int.toString (lbl ^ " bsd rank", expRank, fn () => rank);
              expectPadicMod (lbl ^ " bsd leadingTerm", f, leadingTerm, expLead, modExp)
            end) lmAndBsdCases
        end);

      tryBlock ("oms-padic-audit-regressions", fn () =>
        let
          val f2 = Padic.makeField (z 2)
          val f3 = Padic.makeField (z 3)
          val f5 = Padic.makeField (z 5)
          val f7 = Padic.makeField (z 7)
          val f11 = Padic.makeField (z 11)
          val e26b1 = mkCurveQ (1, ~1, 1, ~3, 3)
          val e32a1 = mkCurveQ (0, 0, 0, 4, 0)
          val e37b1 = mkCurveQ (0, 1, 1, ~23, ~50)

          (* 1. p = 2 ordinary + twisted D=5, D=-3, D=13 (chi_D(2) = -1 twist sign fix) + D=17 (v_2 = 6 rank-0 fix) *)
          val bsd15_2 = MS.ellPadicBsd (e15a1, z 2, 4, NONE)
          val lm15_2 = MS.ellPadicLambdaMu (e15a1, z 2, NONE)
          val bsd15_5 = MS.ellPadicBsd (e15a1, z 2, 4, SOME (z 5))
          val bsd15_m3 = MS.ellPadicBsd (e15a1, z 2, 4, SOME (z ~3))
          val bsd15_13 = MS.ellPadicBsd (e15a1, z 2, 4, SOME (z 13))
          val bsd15_17 = MS.ellPadicBsd (e15a1, z 2, 4, SOME (z 17))

          (* 2. p = 2 multiplicative (non-split 14a1, split 26b1) *)
          val bsd14_2 = MS.ellPadicBsd (e14a1, z 2, 4, NONE)
          val lm14_2 = MS.ellPadicLambdaMu (e14a1, z 2, NONE)
          val bsd26_2 = MS.ellPadicBsd (e26b1, z 2, 4, NONE)
          val lm26_2 = MS.ellPadicLambdaMu (e26b1, z 2, NONE)

          (* 3. Supersingular primes (11a1 p=2, 32a1 p=3) *)
          val bsd11_2 = MS.ellPadicBsd (e11a1, z 2, 4, NONE)
          val bsd32_3 = MS.ellPadicBsd (e32a1, z 3, 4, NONE)

          (* 4. Twisted omegaRatio > 1 & split-multiplicative rank-2 twist *)
          val bsd11_56 = MS.ellPadicBsd (e11a1, z 5, 4, SOME (z 56))
          val bsd37b_m8 = MS.ellPadicBsd (e37b1, z 3, 4, SOME (z ~8))
          val bsd11_11_m7 = MS.ellPadicBsd (e11a1, z 11, 4, SOME (z ~7))

          (* 5. Higher-weight OMS over elliptic-only & levelNp=2,3,5,7 + w >= old mLim (E_4, E_6, E_10) *)
          val m1_4 = MS.init {level = 1, weight = 4, sign = 1}
          val c4 = MS.fromCusp (m1_4, NONE)
          val ctx4_2 = MS.padicInit (m1_4, z 2, 4, NONE)
          val ev4_2 = MS.omsEval (ctx4_2, MS.toOms (ctx4_2, c4), (SOME (q (1, 3)), NONE))
          val ctx4_3 = MS.padicInit (m1_4, z 3, 4, NONE)
          val ev4_3 = MS.omsEval (ctx4_3, MS.toOms (ctx4_3, c4), (SOME (q (1, 2)), NONE))
          val ctx4_5 = MS.padicInit (m1_4, z 5, 4, NONE)
          val ev4_5 = MS.omsEval (ctx4_5, MS.toOms (ctx4_5, c4), (SOME (q (1, 2)), NONE))
          val ctx4_7 = MS.padicInit (m1_4, z 7, 4, NONE)
          val ev4_7 = MS.omsEval (ctx4_7, MS.toOms (ctx4_7, c4), (SOME (q (1, 2)), NONE))

          val m1_10 = MS.init {level = 1, weight = 10, sign = 1}
          val c10 = MS.fromCusp (m1_10, NONE)
          val ctx10_2 = MS.padicInit (m1_10, z 2, 3, NONE)
          val ev10_2 = MS.omsEval (ctx10_2, MS.toOms (ctx10_2, c10), (SOME (q (1, 3)), NONE))
        in
          (* 15a1 p=2 *)
          expectPadicMod ("15a1 p=2 L(0)", f2, MS.ellPadicL (e15a1, z 2, 5, 0, NONE), R.fromInt 36, 6);
          Expect.eq Int.toString ("15a1 p=2 bsd rank", 0, fn () => #rank bsd15_2);
          expectPadicMod ("15a1 p=2 bsd lead=1", f2, #leadingTerm bsd15_2, R.one, 4);
          Expect.eq Int.toString ("15a1 p=2 lambda", 0, fn () => #1 lm15_2);
          Expect.eq Int.toString ("15a1 p=2 mu", 2, fn () => #2 lm15_2);

          expectPadicMod ("15a1 p=2 D=5 L(0)=136", f2, MS.ellPadicL (e15a1, z 2, 5, 0, SOME (z 5)), R.fromInt 136, 8);
          Expect.eq Int.toString ("15a1 p=2 D=5 bsd rank", 0, fn () => #rank bsd15_5);
          expectPadicMod ("15a1 p=2 D=5 bsd lead=1", f2, #leadingTerm bsd15_5, R.one, 4);

          expectPadicMod ("15a1 p=2 D=-3 L(0)=68", f2, MS.ellPadicL (e15a1, z 2, 5, 0, SOME (z ~3)), R.fromInt 68, 7);
          Expect.eq Int.toString ("15a1 p=2 D=-3 bsd rank", 0, fn () => #rank bsd15_m3);
          expectPadicMod ("15a1 p=2 D=-3 bsd lead=1", f2, #leadingTerm bsd15_m3, R.one, 4);

          expectPadicMod ("15a1 p=2 D=13 L(0)=0", f2, MS.ellPadicL (e15a1, z 2, 5, 0, SOME (z 13)), R.zero, 5);
          expectPadicMod ("15a1 p=2 D=13 L(1)=32", f2, MS.ellPadicL (e15a1, z 2, 5, 1, SOME (z 13)), R.fromInt 32, 10);
          Expect.eq Int.toString ("15a1 p=2 D=13 bsd rank", 1, fn () => #rank bsd15_13);
          expectPadicMod ("15a1 p=2 D=13 bsd lead=4", f2, #leadingTerm bsd15_13, R.fromInt 4, 6);

          expectPadicMod ("15a1 p=2 D=17 L(0)=576", f2, MS.ellPadicL (e15a1, z 2, 5, 0, SOME (z 17)), R.fromInt 576, 10);
          Expect.eq Int.toString ("15a1 p=2 D=17 bsd rank", 0, fn () => #rank bsd15_17);
          expectPadicMod ("15a1 p=2 D=17 bsd lead=1", f2, #leadingTerm bsd15_17, R.one, 4);

          (* 14a1 & 26b1 p=2 *)
          expectPadicMod ("14a1 p=2 L(0)=1/3", f2, MS.ellPadicL (e14a1, z 2, 5, 0, NONE), q (1, 3), 5);
          Expect.eq Int.toString ("14a1 p=2 bsd rank", 0, fn () => #rank bsd14_2);
          expectPadicMod ("14a1 p=2 bsd lead=1", f2, #leadingTerm bsd14_2, R.one, 4);
          Expect.eq Int.toString ("14a1 p=2 lambda", 0, fn () => #1 lm14_2);
          Expect.eq Int.toString ("14a1 p=2 mu", 0, fn () => #2 lm14_2);

          Expect.eq Int.toString ("26b1 p=2 lambda", 1, fn () => #1 lm26_2);
          Expect.eq Int.toString ("26b1 p=2 mu", 0, fn () => #2 lm26_2);
          Expect.eq Int.toString ("26b1 p=2 bsd rank", 1, fn () => #rank bsd26_2);
          expectPadicMod ("26b1 p=2 bsd lead=1", f2, #leadingTerm bsd26_2, R.one, 4);

          (* Supersingular *)
          expectPadicMod ("11a1 p=2 L(0)=7/10", f2, MS.ellPadicL (e11a1, z 2, 5, 0, NONE), q (7, 10), 4);
          Expect.eq Int.toString ("11a1 p=2 bsd rank", 0, fn () => #rank bsd11_2);
          expectPadicMod ("11a1 p=2 bsd lead=1", f2, #leadingTerm bsd11_2, R.one, 4);

          expectPadicMod ("32a1 p=3 L(0)=1/6", f3, MS.ellPadicL (e32a1, z 3, 5, 0, NONE), q (1, 6), 4);
          Expect.eq Int.toString ("32a1 p=3 bsd rank", 0, fn () => #rank bsd32_3);
          expectPadicMod ("32a1 p=3 bsd lead=1", f3, #leadingTerm bsd32_3, R.one, 4);

          (* Twisted omegaRatio > 1 & split-mult rank-2 *)
          Expect.eq Int.toString ("11a1 p=5 D=56 bsd rank", 0, fn () => #rank bsd11_56);
          expectPadicMod ("11a1 p=5 D=56 bsd lead=1", f5, #leadingTerm bsd11_56, R.one, 4);
          Expect.eq Int.toString ("37b1 p=3 D=-8 bsd rank", 0, fn () => #rank bsd37b_m8);
          expectPadicMod ("37b1 p=3 D=-8 bsd lead=1", f3, #leadingTerm bsd37b_m8, R.one, 4);
          Expect.eq Int.toString ("11a1 p=11 D=-7 bsd rank", 2, fn () => #rank bsd11_11_m7);
          expectPadicMod ("11a1 p=11 D=-7 bsd lead=Reg_11", f11, #leadingTerm bsd11_11_m7, R.fromInt 3685, 4);

          (* Higher-weight OMS overconvergent moments (r > w!) *)
          expectPadicMod ("E4 p=2 omsEval[1/3,oo] m_3=-1", f2, Vector.sub (ev4_2, 3), R.fromInt ~1, 4);
          expectPadicMod ("E4 p=2 omsEval[1/3,oo] m_4=-1/3", f2, Vector.sub (ev4_2, 4), q (~1, 3), 4);
          expectPadicMod ("E4 p=3 omsEval[1/2,oo] m_3=-4", f3, Vector.sub (ev4_3, 3), R.fromInt ~4, 4);
          expectPadicMod ("E4 p=5 omsEval[1/2,oo] m_3=-12", f5, Vector.sub (ev4_5, 3), R.fromInt ~12, 4);
          expectPadicMod ("E4 p=7 omsEval[1/2,oo] m_3=-24", f7, Vector.sub (ev4_7, 3), R.fromInt ~24, 4);
          Expect.that ("E10 p=2 mMoments > w=8", Vector.length ev10_2 >= 11);
          expectPadicMod ("E10 p=2 omsEval[1/3,oo] m_8=-255", f2, Vector.sub (ev10_2, 8), R.fromInt ~255, 3);
          expectPadicMod ("E10 p=2 omsEval[1/3,oo] m_9=-85", f2, Vector.sub (ev10_2, 9), R.fromInt ~85, 3);
          expectPadicMod ("E10 p=2 omsEval[1/3,oo] m_10=-85/3", f2, Vector.sub (ev10_2, 10), q (~85, 3), 3)
        end)
    end

  (* ======================================================================== *)
  (* 5. Domain / error checks                                                 *)
  (* ======================================================================== *)

  fun testErrors () =
    let
      val m11 = MS.init {level = 11, weight = 2, sign = 0}
      val m4 = MS.init {level = 4, weight = 2, sign = 0}
      val e11a1 = mkCurveQ (0, ~1, 1, ~10, ~20)
      val (m11p, s11p) = MS.fromEll (e11a1, 1)
    in
      tryBlock ("errors", fn () =>
        (expectMathError ("err-init-level-0", MathError.Domain,
           fn () => MS.init {level = 0, weight = 2, sign = 0});
         expectMathError ("err-init-level-neg", MathError.Domain,
           fn () => MS.init {level = ~3, weight = 2, sign = 0});
         expectMathError ("err-init-weight-1", MathError.Domain,
           fn () => MS.init {level = 11, weight = 1, sign = 0});
         expectMathError ("err-init-sign-2", MathError.Domain,
           fn () => MS.init {level = 11, weight = 2, sign = 2});
         expectMathError ("err-farey-0", MathError.Domain, fn () => MS.farey 0);
         expectMathError ("err-polygon-neg", MathError.Domain, fn () => MS.polygon ~5);
         expectMathError ("err-atkin-not-exact-div", MathError.Domain,
           fn () => MS.atkinLehner (m4, 2, NONE));
         expectAnyError ("err-pathLog-not-gamma0",
           fn () => MS.pathLog (m11, {u00 = z 0, u01 = z ~1, u10 = z 1, u11 = z 0}));
         expectAnyError ("err-pathLog-not-sl2",
           fn () => MS.pathLog (m11, {u00 = z 2, u01 = z 0, u10 = z 0, u11 = z 1}));
         expectAnyError ("err-padicInit-not-prime",
           fn () => MS.padicInit (m11, z 6, 4, NONE));
         expectAnyError ("err-padicInit-prec-0",
           fn () => MS.padicInit (m11, z 5, 0, NONE));
         expectMathError ("err-padicInit-neg-slope", MathError.Domain,
           fn () => MS.padicInit (m11, z 5, 4, SOME ~1));
         expectMathError ("err-toOms-supersingular-ord", MathError.Domain,
           fn () => MS.toOms (MS.padicInit (m11p, z 2, 2, SOME 0), s11p));
         ignore (MS.toOms (MS.padicInit (m11p, z 2, 2, SOME 1), s11p));
         expectAnyError ("err-ellPadicL-not-prime",
           fn () => MS.ellPadicL (e11a1, z 4, 4, 0, NONE));
         expectAnyError ("err-ellPadicL-prec-0",
           fn () => MS.ellPadicL (e11a1, z 5, 0, 0, NONE));
         expectMathError ("err-ellPadicL-neg-deriv", MathError.Domain,
           fn () => MS.ellPadicL (e11a1, z 5, 4, ~1, NONE));
         expectMathError ("err-ellPadicLambdaMu-supersingular", MathError.Domain,
           fn () => MS.ellPadicLambdaMu (e11a1, z 2, NONE));
         expectMathError ("err-fromHecke-bad-index", MathError.Domain,
           fn () => MS.fromHecke (m11, [(0, intPoly [0, 1])]));
         expectMathError ("err-init-budget", MathError.Budget,
           fn () => MS.init {level = 1000000, weight = 2, sign = 0});
         expectMathError ("err-padicInit-prime-budget", MathError.Budget,
           fn () => MS.padicInit (m11, z 1000003, 4, NONE));
         expectMathError ("err-pathLog-shear-budget", MathError.Budget,
           fn () => MS.pathLog (m11, {u00 = z 1, u01 = Z.* (z 1000000, z 1000000),
                                      u10 = z 0, u11 = z 1}))))
    end

  val tests =
    Test.describe "math/modform/modsym_padic"
      [Test.it "spaces-and-farey" testSpacesAndFarey,
       Test.it "operators-and-splitting" testOperatorsAndSplitting,
       Test.it "symbols-evaluation-and-weil" testSymbolsEvaluationAndWeil,
       Test.it "pollack-stevens-and-padicL" testPollackStevensAndPadicL,
       Test.it "errors" testErrors]
end

structure ModSymPadicTestMain =
  Main (struct val name = "math/modform/modsym_padic" val tests = ModSymPadicTest.tests end)
val () = ModSymPadicTestMain.main ()
