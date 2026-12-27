(* libraries: test/unit rational math/algebra math/nt math/realinf math/poly *)
(* Unit test suite for MathAlg fields (RatField, Gf2Field, MathPrimeFieldFn),
   GroebnerFn, RatGroebner, Gf2Groebner, monomial orders, Gebauer-Moeller + Sugar
   Buchberger, reduced bases, cofactor certificates, elimination ideals, F2 SAT,
   and MPoly <-> Groebner bridge. *)

structure GF2Prime = MathPrimeFieldFn (val modulus = IntInf.fromInt 2)
structure GF5 = MathPrimeFieldFn (val modulus = IntInf.fromInt 5)
structure GF17 = MathPrimeFieldFn (val modulus = IntInf.fromInt 17)
structure GF101 = MathPrimeFieldFn (val modulus = IntInf.fromInt 101)
structure GF1000003 = MathPrimeFieldFn (val modulus = IntInf.fromInt 1000003)
structure GFMersenne61 = MathPrimeFieldFn (val modulus = IntInf.- (IntInf.pow (IntInf.fromInt 2, 61), IntInf.fromInt 1))

structure GF15Bad = MathPrimeFieldFn (val modulus = IntInf.fromInt 15)
structure GF1Bad = MathPrimeFieldFn (val modulus = IntInf.fromInt 1)
structure GF0Bad = MathPrimeFieldFn (val modulus = IntInf.fromInt 0)
structure GFNeg7Bad = MathPrimeFieldFn (val modulus = IntInf.fromInt (~7))
structure GF561Bad = MathPrimeFieldFn (val modulus = IntInf.fromInt 561)
structure GF10201Bad = MathPrimeFieldFn (val modulus = IntInf.fromInt 10201)
structure GF1000005Bad = MathPrimeFieldFn (val modulus = IntInf.fromInt 1000005)
(* Strong pseudoprime to prime bases 2..17: 341550071728321 = 10670053 * 32010157. *)
structure GFStrongPseudoBad =
  MathPrimeFieldFn (val modulus = IntInf.* (IntInf.fromInt 10670053, IntInf.fromInt 32010157))

structure G5 = GroebnerFn (structure F = GF5)
structure G17 = GroebnerFn (structure F = GF17)
structure G101 = GroebnerFn (structure F = GF101)
structure G15Bad = GroebnerFn (structure F = GF15Bad)

structure LogicGroebnerTests =
struct
  structure RatField = MathAlg.RatField
  structure Gf2Field = MathAlg.Gf2Field

  val check = Expect.that

  fun raisesMathError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle MathError.Error _ => true

  fun rat (n : int, d : int) : RatField.t =
    RatField.divF (RatField.fromInt (IntInf.fromInt n), RatField.fromInt (IntInf.fromInt d))

  fun ratI (n : int) : RatField.t =
    RatField.fromInt (IntInf.fromInt n)

  fun mkMono (exps : int list) : MPoly.mono =
    Vector.fromList exps

  fun mkSpec (vs : string list) : MPoly.ring_spec =
    {vars = Vector.fromList vs}

  fun mkRing (vs : string list, ord : RatGroebner.mono_order) : RatGroebner.ring =
    {spec = mkSpec vs, order = ord}

  fun ratConstPoly (r : RatGroebner.ring, c : RatField.t) : RatGroebner.poly =
    RatGroebner.fromTerms (r, [(c, Vector.tabulate (Vector.length (#vars (#spec r)), fn _ => 0))])

  fun ratVarPoly (r : RatGroebner.ring, i : int) : RatGroebner.poly =
    RatGroebner.fromMPoly (r, MPoly.var (#ring RingCtx.ratFieldCtx) (#spec r, i))

  fun ratScalePoly (r : RatGroebner.ring, c : RatField.t, p : RatGroebner.poly) : RatGroebner.poly =
    RatGroebner.mul (ratConstPoly (r, c), p)

  fun ratLeadingTerm (p : RatGroebner.poly) : (RatField.t * MPoly.mono) option =
    case RatGroebner.toTerms p of
      [] => NONE
    | t :: _ => SOME t

  fun ratTotalDegree (p : RatGroebner.poly) : int =
    case RatGroebner.toTerms p of
      [] => ~1
    | ts =>
        List.foldl
          (fn ((_, m), acc) => Int.max (acc, Vector.foldl (fn (e, s) => e + s) 0 m))
          0 ts

  fun ratMakeMonic (r : RatGroebner.ring, p : RatGroebner.poly) : RatGroebner.poly =
    case RatGroebner.toTerms p of
      [] => RatGroebner.zero r
    | (lc, _) :: _ =>
        let val invLc = RatField.inv lc
        in RatGroebner.fromTerms (r, List.map (fn (c, m) => (RatField.mul (c, invLc), m)) (RatGroebner.toTerms p))
        end

  fun eqTerms (eqC : 'a * 'a -> bool) (xs : ('a * MPoly.mono) list, ys : ('a * MPoly.mono) list) : bool =
    case (xs, ys) of
      ([], []) => true
    | ((c1, m1) :: r1, (c2, m2) :: r2) =>
        eqC (c1, c2) andalso m1 = m2 andalso eqTerms eqC (r1, r2)
    | _ => false

  fun eqRatPoly (p : RatGroebner.poly, q : RatGroebner.poly) : bool =
    eqTerms RatField.equal (RatGroebner.toTerms p, RatGroebner.toTerms q)

  fun eqGf2Poly (p : Gf2Groebner.poly, q : Gf2Groebner.poly) : bool =
    eqTerms Gf2Field.equal (Gf2Groebner.toTerms p, Gf2Groebner.toTerms q)

  fun eqRatPolyList ([], []) = true
    | eqRatPolyList (p :: ps, q :: qs) =
        eqRatPoly (p, q) andalso eqRatPolyList (ps, qs)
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

  fun monoDividesVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1)
    in
      n = Vector.length b andalso go 0
    end

  fun ratSPolynomial (r : RatGroebner.ring, f : RatGroebner.poly, g : RatGroebner.poly) : RatGroebner.poly =
    case (ratLeadingTerm f, ratLeadingTerm g) of
      (SOME (lcF, lmF), SOME (lcG, lmG)) =>
        let
          val lcmM = Vector.tabulate (Vector.length lmF, fn k =>
            Int.max (Vector.sub (lmF, k), Vector.sub (lmG, k)))
          val mF = Vector.tabulate (Vector.length lmF, fn k =>
            Vector.sub (lcmM, k) - Vector.sub (lmF, k))
          val mG = Vector.tabulate (Vector.length lmG, fn k =>
            Vector.sub (lcmM, k) - Vector.sub (lmG, k))
          val tF = RatGroebner.fromTerms (r, [(RatField.inv lcF, mF)])
          val tG = RatGroebner.fromTerms (r, [(RatField.inv lcG, mG)])
        in
          RatGroebner.sub (RatGroebner.mul (tF, f), RatGroebner.mul (tG, g))
        end
    | _ => MathError.raiseError (MathError.Domain, "ratSPolynomial", "zero polynomial argument")

  (* Independently verify all canonical reduced Groebner basis invariants:
     1. Every g in G is nonzero and monic.
     2. No term of g_i is divisible by LM(g_j) for j <> i (inter-reduced & minimal).
     3. Every S(g_i, g_j) reduces to 0 modulo G (Buchberger's criterion). *)
  fun verifyReducedRatBasis (r : RatGroebner.ring, basis : RatGroebner.poly list) : bool =
    let
      val allMonic =
        List.all
          (fn g =>
             case ratLeadingTerm g of
               NONE => false
             | SOME (lc, _) => lc = RatField.one)
          basis
      val indexed =
        let
          fun go (_, []) = []
            | go (i, x :: xs) = (i, x) :: go (i + 1, xs)
        in
          go (0, basis)
        end
      val interReduced =
        List.all
          (fn (i, gi) =>
             let
               val termsI = RatGroebner.toTerms gi
             in
               List.all
                 (fn (j, gj) =>
                    if i = j then true
                    else
                      case ratLeadingTerm gj of
                        NONE => false
                      | SOME (_, lmJ) =>
                          List.all (fn (_, m) => not (monoDividesVec (lmJ, m))) termsI)
                 indexed
             end)
          indexed
      val buchbergerCriterion =
        List.all
          (fn (i, gi) =>
             List.all
               (fn (j, gj) =>
                  if j <= i then true
                  else
                    let
                      val sp = ratSPolynomial (r, gi, gj)
                      val cert = RatGroebner.divMod (sp, basis)
                    in
                      RatGroebner.verifyCofactor cert
                      andalso RatGroebner.isZero (#remainder cert)
                    end)
               indexed)
          indexed
    in
      allMonic andalso interReduced andalso buchbergerCriterion
    end

  (* ---- 1. Exact Coefficient Fields: RatField, Gf2Field, MathPrimeFieldFn ---- *)

  fun testRatField () =
    let
      val () = check ("RatField.isZero zero", RatField.isZero RatField.zero)
      val () = check ("RatField.isZero one false", not (RatField.isZero RatField.one))
      val () = check ("RatField.fromInt 0 = zero", RatField.fromInt (IntInf.fromInt 0) = RatField.zero)
      val () = check ("RatField.fromInt 1 = one", RatField.fromInt (IntInf.fromInt 1) = RatField.one)

      val r1 = rat (6, 9)
      val r2 = rat (2, 3)
      val r3 = rat (~6, 9)
      val r4 = rat (6, ~9)
      val r5 = rat (~6, ~9)
      val () = check ("6/9 = 2/3", r1 = r2)
      val () = check ("-6/9 = 6/-9", r3 = r4)
      val () = check ("-6/-9 = 2/3", r5 = r2)
      val () = check ("0/5 = zero", rat (0, 5) = RatField.zero)
      val () = check ("0/-7 = zero", rat (0, ~7) = RatField.zero)

      val () = check ("toString 0", RatField.toString RatField.zero = "0")
      val () = check ("toString 1", RatField.toString RatField.one = "1")
      val () = check ("toString -1", RatField.toString (ratI (~1)) = "-1")
      val () = check ("toString 3", RatField.toString (ratI 3) = "3")
      val () = check ("toString -7", RatField.toString (ratI (~7)) = "-7")
      val () = check ("toString 2/3", RatField.toString r1 = "2/3")
      val () = check ("toString -2/3", RatField.toString r3 = "-2/3")

      val a = rat (3, 5)
      val b = rat (~7, 10)
      val c = rat (4, 9)
      val () = check ("3/5 + (-7/10) = -1/10", RatField.add (a, b) = rat (~1, 10))
      val () = check ("3/5 - (-7/10) = 13/10", RatField.sub (a, b) = rat (13, 10))
      val () = check ("3/5 * (-7/10) = -21/50", RatField.mul (a, b) = rat (~21, 50))
      val () = check ("inv (3/5) = 5/3", RatField.inv a = rat (5, 3))
      val () = check ("inv (-7/10) = -10/7", RatField.inv b = rat (~10, 7))
      val () = check ("a * inv a = 1", RatField.mul (a, RatField.inv a) = RatField.one)
      val () = check ("b * inv b = 1", RatField.mul (b, RatField.inv b) = RatField.one)
      val () = check ("a + neg a = 0", RatField.isZero (RatField.add (a, RatField.neg a)))
      val () = check ("distributive",
                      RatField.mul (a, RatField.add (b, c))
                      = RatField.add (RatField.mul (a, b), RatField.mul (a, c)))
      val () = check ("inv zero raises", raisesMathError (fn () => RatField.inv RatField.zero))
      val () = check ("divF by zero raises",
                      raisesMathError (fn () => RatField.divF (RatField.one, RatField.zero)))

      val big = IntInf.pow (IntInf.fromInt 10, 40)
      val bigA = RatField.divF (RatField.fromInt (IntInf.+ (big, IntInf.fromInt 1)),
                                RatField.fromInt (IntInf.+ (big, IntInf.fromInt 3)))
      val () = check ("big IntInf rat inv round-trip",
                      RatField.mul (bigA, RatField.inv bigA) = RatField.one)
      val () = check ("big IntInf rat sub self = 0",
                      RatField.isZero (RatField.sub (bigA, bigA)))

      val () = check ("compare -2/3 < 0", RatField.compare (r3, RatField.zero) = LESS)
      val () = check ("compare 0 < 3/5", RatField.compare (RatField.zero, a) = LESS)
      val () = check ("compare 3/5 < 2/3", RatField.compare (a, r2) = LESS)
      val () = check ("compare 2/3 = 6/9", RatField.compare (r2, r1) = EQUAL)
      val () = check ("compare 2/3 > 3/5", RatField.compare (r2, a) = GREATER)

      val qHalf : Rational.t = Rational.make (IntInf.fromInt 1, IntInf.fromInt 2)
      val qThird : Rational.t = Rational.make (IntInf.fromInt 1, IntInf.fromInt 3)
      val () = check ("RatField.t = Rational.t add",
                      RatField.add (qHalf, qThird) = Rational.make (IntInf.fromInt 5, IntInf.fromInt 6))
      val () = check ("RatField.t = Rational.t poly const",
                      ratLeadingTerm (ratConstPoly (mkRing (["x"], RatGroebner.Lex), r2))
                      = SOME (Rational.make (IntInf.fromInt 2, IntInf.fromInt 3), mkMono [0]))
    in
      ()
    end

  fun testGf2Field () =
    let
      val z = Gf2Field.zero
      val o1 = Gf2Field.one
      val () = check ("GF2 isZero 0", Gf2Field.isZero z)
      val () = check ("GF2 isZero 1 false", not (Gf2Field.isZero o1))
      val () = check ("GF2 fromInt 0", Gf2Field.fromInt (IntInf.fromInt 0) = z)
      val () = check ("GF2 fromInt 1", Gf2Field.fromInt (IntInf.fromInt 1) = o1)
      val () = check ("GF2 fromInt 2", Gf2Field.fromInt (IntInf.fromInt 2) = z)
      val () = check ("GF2 fromInt -1", Gf2Field.fromInt (IntInf.fromInt (~1)) = o1)
      val () = check ("GF2 fromInt -4", Gf2Field.fromInt (IntInf.fromInt (~4)) = z)
      val () = check ("GF2 0+0=0", Gf2Field.add (z, z) = z)
      val () = check ("GF2 0+1=1", Gf2Field.add (z, o1) = o1)
      val () = check ("GF2 1+0=1", Gf2Field.add (o1, z) = o1)
      val () = check ("GF2 1+1=0", Gf2Field.add (o1, o1) = z)
      val () = check ("GF2 1-1=0", Gf2Field.sub (o1, o1) = z)
      val () = check ("GF2 0-1=1", Gf2Field.sub (z, o1) = o1)
      val () = check ("GF2 neg 1=1", Gf2Field.neg o1 = o1)
      val () = check ("GF2 neg 0=0", Gf2Field.neg z = z)
      val () = check ("GF2 1*1=1", Gf2Field.mul (o1, o1) = o1)
      val () = check ("GF2 1*0=0", Gf2Field.mul (o1, z) = z)
      val () = check ("GF2 inv 1=1", Gf2Field.inv o1 = o1)
      val () = check ("GF2 divF 1/1=1", Gf2Field.divF (o1, o1) = o1)
      val () = check ("GF2 divF 0/1=0", Gf2Field.divF (z, o1) = z)
      val () = check ("GF2 inv 0 raises", raisesMathError (fn () => Gf2Field.inv z))
      val () = check ("GF2 divF by 0 raises", raisesMathError (fn () => Gf2Field.divF (o1, z)))
      val () = check ("GF2 toString 0", Gf2Field.toString z = "0")
      val () = check ("GF2 toString 1", Gf2Field.toString o1 = "1")
      val () = check ("GF2 compare 0 < 1", Gf2Field.compare (z, o1) = LESS)
      val () = check ("GF2 compare 1 > 0", Gf2Field.compare (o1, z) = GREATER)
      val () = check ("GF2 compare 1 = 1", Gf2Field.compare (o1, o1) = EQUAL)
    in
      ()
    end

  fun testPrimeFieldFn () =
    let
      val () = check ("MathPrimeFieldFn(2) 1+1=0",
                      GF2Prime.isZero (GF2Prime.add (GF2Prime.one, GF2Prime.one)))
      val () = check ("MathPrimeFieldFn(2) inv 1=1",
                      GF2Prime.inv GF2Prime.one = GF2Prime.one)
      val () = check ("MathPrimeFieldFn(2) fromInt -1=1",
                      GF2Prime.fromInt (IntInf.fromInt (~1)) = GF2Prime.one)

      fun checkAllInverses5 k =
        if k >= 5 then true
        else
          let
            val a = GF5.fromInt (IntInf.fromInt k)
            val invA = GF5.inv a
          in
            GF5.mul (a, invA) = GF5.one
            andalso GF5.isZero (GF5.add (a, GF5.neg a))
            andalso checkAllInverses5 (k + 1)
          end
      val () = check ("GF(5) all nonzero elements invertible", checkAllInverses5 1)
      val () = check ("GF(5) fromInt -1 = 4", GF5.toString (GF5.fromInt (IntInf.fromInt (~1))) = "4")
      val () = check ("GF(5) 3 + 4 = 2",
                      GF5.add (GF5.fromInt (IntInf.fromInt 3), GF5.fromInt (IntInf.fromInt 4))
                      = GF5.fromInt (IntInf.fromInt 2))
      val () = check ("GF(5) 1 - 4 = 2",
                      GF5.sub (GF5.fromInt (IntInf.fromInt 1), GF5.fromInt (IntInf.fromInt 4))
                      = GF5.fromInt (IntInf.fromInt 2))
      val () = check ("GF(5) inv 0 raises", raisesMathError (fn () => GF5.inv GF5.zero))

      fun checkAllInverses17 k =
        if k >= 17 then true
        else
          let
            val a = GF17.fromInt (IntInf.fromInt k)
            val invA = GF17.inv a
          in
            GF17.mul (a, invA) = GF17.one
            andalso GF17.divF (GF17.one, a) = invA
            andalso checkAllInverses17 (k + 1)
          end
      val () = check ("GF(17) all 16 nonzero elements invertible", checkAllInverses17 1)

      val x101 = GF101.fromInt (IntInf.fromInt 37)
      val () = check ("GF(101) 37 * inv(37) = 1", GF101.mul (x101, GF101.inv x101) = GF101.one)
      val () = check ("GF(101) fromInt -37 = 64",
                      GF101.toString (GF101.fromInt (IntInf.fromInt (~37))) = "64")
      val () = check ("GF(101) compare 10 < 90",
                      GF101.compare (GF101.fromInt (IntInf.fromInt 10),
                                     GF101.fromInt (IntInf.fromInt 90)) = LESS)

      val xBig = GF1000003.fromInt (IntInf.fromInt 123456)
      val () = check ("GF(1000003) inverse ok",
                      GF1000003.mul (xBig, GF1000003.inv xBig) = GF1000003.one)
      val xM61 = GFMersenne61.fromInt (IntInf.fromInt 987654321)
      val () = check ("GF(2^61-1) inverse ok",
                      GFMersenne61.mul (xM61, GFMersenne61.inv xM61) = GFMersenne61.one)

      val () = check ("composite p=15 fromInt rejected",
                      raisesMathError (fn () => GF15Bad.fromInt (IntInf.fromInt 3)))
      val () = check ("composite p=15 add rejected",
                      raisesMathError (fn () => GF15Bad.add (GF15Bad.one, GF15Bad.one)))
      val () = check ("composite p=15 inv rejected",
                      raisesMathError (fn () => GF15Bad.inv GF15Bad.one))
      val () = check ("composite p=15 isZero rejected",
                      raisesMathError (fn () => GF15Bad.isZero GF15Bad.zero))
      val () = check ("composite p=15 toString rejected",
                      raisesMathError (fn () => GF15Bad.toString GF15Bad.one))
      val () = check ("composite p=15 GroebnerFn rejected",
                      raisesMathError (fn () => G15Bad.zero {spec = mkSpec ["x"], order = G15Bad.GrevLex}))
      val () = check ("p=1 rejected",
                      raisesMathError (fn () => GF1Bad.fromInt (IntInf.fromInt 0)))
      val () = check ("p=0 rejected",
                      raisesMathError (fn () => GF0Bad.fromInt (IntInf.fromInt 0)))
      val () = check ("p=-7 rejected",
                      raisesMathError (fn () => GFNeg7Bad.fromInt (IntInf.fromInt 1)))
      val () = check ("Carmichael p=561 rejected",
                      raisesMathError (fn () => GF561Bad.fromInt (IntInf.fromInt 2)))
      val () = check ("square boundary p=10201 (101^2) rejected",
                      raisesMathError (fn () => GF10201Bad.fromInt (IntInf.fromInt 2)))
      val () = check ("large composite p=1000005 rejected",
                      raisesMathError (fn () => GF1000005Bad.fromInt (IntInf.fromInt 2)))
      val () = check ("strong pseudoprime 341550071728321 rejected",
                      raisesMathError (fn () => GFStrongPseudoBad.fromInt (IntInf.fromInt 2)))
    in
      ()
    end

  (* ---- 2. Monomial Orders, Ring Validation & Sparse Polynomial Arithmetic ---- *)

  fun testMonomialOrdersAndPolyArithmetic () =
    let
      val () = check ("empty var name raises",
                      raisesMathError (fn () => RatGroebner.zero (mkRing ([""], RatGroebner.Lex))))
      val () = check ("duplicate var names raises",
                      raisesMathError (fn () => RatGroebner.zero (mkRing (["x", "y", "x"], RatGroebner.Lex))))
      val () = check ("Block negative k raises",
                      raisesMathError (fn () =>
                        RatGroebner.zero (mkRing (["x", "y"], RatGroebner.Block (~1, RatGroebner.Lex, RatGroebner.Lex)))))
      val () = check ("Block k > n raises",
                      raisesMathError (fn () =>
                        RatGroebner.zero (mkRing (["x", "y"], RatGroebner.Block (3, RatGroebner.Lex, RatGroebner.Lex)))))
      val () = check ("Weighted length mismatch raises",
                      raisesMathError (fn () =>
                        RatGroebner.zero (mkRing (["x", "y"], RatGroebner.Weighted (mkMono [1, 2, 3], RatGroebner.Lex)))))
      val () = check ("Weighted zero weight raises",
                      raisesMathError (fn () =>
                        RatGroebner.zero (mkRing (["x", "y"], RatGroebner.Weighted (mkMono [1, 0], RatGroebner.Lex)))))
      val () = check ("Weighted negative weight raises",
                      raisesMathError (fn () =>
                        RatGroebner.zero (mkRing (["x", "y"], RatGroebner.Weighted (mkMono [1, ~2], RatGroebner.Lex)))))

      val rLex = mkRing (["x", "y", "z"], RatGroebner.Lex)
      val rGrLex = mkRing (["x", "y", "z"], RatGroebner.GrLex)
      val rGrevLex = mkRing (["x", "y", "z"], RatGroebner.GrevLex)
      val rBlock = mkRing (["x", "y", "z"], RatGroebner.Block (1, RatGroebner.Lex, RatGroebner.GrevLex))
      val rWeighted = mkRing (["x", "y", "z"], RatGroebner.Weighted (mkMono [3, 2, 1], RatGroebner.Lex))

      val () = check ("ratVarPoly negative idx raises",
                      raisesMathError (fn () => ratVarPoly (rLex, ~1)))
      val () = check ("ratVarPoly idx >= n raises",
                      raisesMathError (fn () => ratVarPoly (rLex, 3)))
      val () = check ("fromTerms negative exponent raises",
                      raisesMathError (fn () => RatGroebner.fromTerms (rLex, [(RatField.one, mkMono [1, ~1, 0])])))
      val () = check ("fromTerms wrong mono length raises",
                      raisesMathError (fn () => RatGroebner.fromTerms (rLex, [(RatField.one, mkMono [1, 0])])))

      val sampleTerms = [
        (ratI 1, mkMono [0, 0, 2]),
        (ratI 1, mkMono [1, 2, 0]),
        (ratI 1, mkMono [2, 0, 1]),
        (ratI 1, mkMono [0, 3, 0]),
        (ratI 1, mkMono [3, 0, 0])
      ]
      val pLex = RatGroebner.fromTerms (rLex, sampleTerms)
      val pGrLex = RatGroebner.fromTerms (rGrLex, sampleTerms)
      val pGrevLex = RatGroebner.fromTerms (rGrevLex, sampleTerms)

      val () = check ("Lex order: x^3 + x^2*z + x*y^2 + y^3 + z^2",
                      RatGroebner.toString pLex = "x^3 + x^2*z + x*y^2 + y^3 + z^2")
      val () = check ("GrLex order: x^3 + x^2*z + x*y^2 + y^3 + z^2",
                      RatGroebner.toString pGrLex = "x^3 + x^2*z + x*y^2 + y^3 + z^2")
      val () = check ("GrevLex order: x^3 + x*y^2 + y^3 + x^2*z + z^2",
                      RatGroebner.toString pGrevLex = "x^3 + x*y^2 + y^3 + x^2*z + z^2")

      val pBlock = RatGroebner.fromTerms (rBlock, [
        (ratI 1, mkMono [0, 5, 5]),
        (ratI 1, mkMono [1, 0, 0]),
        (ratI 1, mkMono [0, 2, 0]),
        (ratI 1, mkMono [0, 0, 2])
      ])
      val () = check ("Block order puts x before y^5*z^5",
                      RatGroebner.toString pBlock = "x + y^5*z^5 + y^2 + z^2")

      val pWeighted = RatGroebner.fromTerms (rWeighted, [
        (ratI 1, mkMono [0, 0, 1]),
        (ratI 1, mkMono [0, 0, 2]),
        (ratI 1, mkMono [0, 1, 0]),
        (ratI 1, mkMono [0, 0, 3]),
        (ratI 1, mkMono [1, 0, 0]),
        (ratI 1, mkMono [0, 2, 0])
      ])
      val () = check ("Weighted [3,2,1] + Lex tie-break order",
                      RatGroebner.toString pWeighted = "y^2 + x + z^3 + y + z^2 + z")

      val z0 = RatGroebner.zero rLex
      val () = check ("isZero zero", RatGroebner.isZero z0)
      val () = check ("totalDegree zero = ~1", ratTotalDegree z0 = ~1)
      val () = check ("leadingTerm zero = NONE", not (Option.isSome (ratLeadingTerm z0)))
      val () = check ("makeMonic zero = zero", RatGroebner.isZero (ratMakeMonic (rLex, z0)))
      val () = check ("toString zero = \"0\"", RatGroebner.toString z0 = "0")

      val pDegTest = RatGroebner.fromTerms (rLex, [(ratI 1, mkMono [1, 0, 0]), (ratI 1, mkMono [0, 5, 0])])
      val () = check ("totalDegree scans all terms in Lex (x + y^5 -> 5)",
                      ratTotalDegree pDegTest = 5)

      val pComb = RatGroebner.fromTerms (rLex, [
        (ratI 2, mkMono [1, 0, 0]),
        (ratI (~2), mkMono [1, 0, 0]),
        (ratI 3, mkMono [0, 1, 0]),
        (ratI 0, mkMono [0, 0, 4]),
        (ratI (~1), mkMono [0, 1, 0])
      ])
      val () = check ("fromTerms combines and cancels terms",
                      RatGroebner.toString pComb = "2*y")
      val () = check ("makeMonic 2*y = y",
                      RatGroebner.toString (ratMakeMonic (rLex, pComb)) = "y")

      val () = check ("add different rings raises",
                      raisesMathError (fn () => RatGroebner.add (pLex, pGrevLex)))
      val () = check ("mul different rings raises",
                      raisesMathError (fn () => RatGroebner.mul (pLex, pGrevLex)))

      val pFmt = RatGroebner.fromTerms (rLex, [
        (ratI 1, mkMono [2, 1, 0]),
        (ratI (~3), mkMono [0, 0, 1]),
        (ratI 1, mkMono [0, 0, 0])
      ])
      val () = check ("toString x^2*y - 3*z + 1",
                      RatGroebner.toString pFmt = "x^2*y - 3*z + 1")

      val x = ratVarPoly (rGrevLex, 0)
      val y = ratVarPoly (rGrevLex, 1)
      val z = ratVarPoly (rGrevLex, 2)
      val oneP = RatGroebner.one rGrevLex
      val f1 = RatGroebner.add (RatGroebner.mul (x, y), ratScalePoly (rGrevLex, rat (~1, 2), z))
      val f2 = RatGroebner.sub (RatGroebner.mul (x, x), oneP)
      val f3 = RatGroebner.add (y, ratScalePoly (rGrevLex, ratI 3, z))
      val () = check ("poly distributivity",
                      eqRatPoly
                        (RatGroebner.mul (f1, RatGroebner.add (f2, f3)),
                         RatGroebner.add (RatGroebner.mul (f1, f2),
                                          RatGroebner.mul (f1, f3))))
      val () = check ("poly associativity",
                      eqRatPoly
                        (RatGroebner.mul (RatGroebner.mul (f1, f2), f3),
                         RatGroebner.mul (f1, RatGroebner.mul (f2, f3))))
      val () = check ("poly sub + add round-trip",
                      eqRatPoly
                        (RatGroebner.add (RatGroebner.sub (f1, f2), f2), f1))

      val rXY = mkRing (["x", "y"], RatGroebner.GrevLex)
      val spF = RatGroebner.fromTerms (rXY, [(ratI 2, mkMono [2, 1]), (ratI (~1), mkMono [0, 3])])
      val spG = RatGroebner.fromTerms (rXY, [(ratI 3, mkMono [1, 2]), (ratI (~1), mkMono [1, 0])])
      val spExp = RatGroebner.fromTerms (rXY, [(rat (~1, 2), mkMono [0, 4]), (rat (1, 3), mkMono [2, 0])])
      val () = check ("S-polynomial exact value",
                      eqRatPoly (ratSPolynomial (rXY, spF, spG), spExp))
    in
      ()
    end

  (* ---- 3. Multivariate Division & Cofactor Certificates ---- *)

  fun testDivmodAndCofactorCerts () =
    let
      val r = mkRing (["x", "y"], RatGroebner.Lex)
      val f = RatGroebner.fromTerms (r, [(ratI 1, mkMono [2, 1]), (ratI 1, mkMono [1, 2]), (ratI 1, mkMono [0, 2])])
      val g1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1]), (ratI (~1), mkMono [0, 0])])
      val g2 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])])

      val cert1 = RatGroebner.divMod (f, [g1, g2])
      val expRem1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 0]), (ratI 1, mkMono [0, 1]), (ratI 1, mkMono [0, 0])])
      val () = check ("divMod [g1, g2] cert valid", RatGroebner.verifyCofactor cert1)
      val () = check ("divMod [g1, g2] remainder = x + y + 1",
                      eqRatPoly (#remainder cert1, expRem1))

      val cert2 = RatGroebner.divMod (f, [g2, g1])
      val expRem2 = RatGroebner.fromTerms (r, [(ratI 2, mkMono [1, 0]), (ratI 1, mkMono [0, 0])])
      val () = check ("divMod [g2, g1] cert valid", RatGroebner.verifyCofactor cert2)
      val () = check ("divMod [g2, g1] remainder = 2*x + 1",
                      eqRatPoly (#remainder cert2, expRem2))

      val certEmpty = RatGroebner.divMod (f, [])
      val () = check ("divMod [] cert valid", RatGroebner.verifyCofactor certEmpty)
      val () = check ("divMod [] rem = f", eqRatPoly (#remainder certEmpty, f))

      val certWithZero = RatGroebner.divMod (f, [RatGroebner.zero r, g1, RatGroebner.zero r, g2])
      val () = check ("divMod with zero divisors cert valid", RatGroebner.verifyCofactor certWithZero)
      val () = check ("divMod with zero divisors preserves rem",
                      eqRatPoly (#remainder certWithZero, expRem1))

      val certZeroF = RatGroebner.divMod (RatGroebner.zero r, [g1, g2])
      val () = check ("divMod zero dividend cert valid", RatGroebner.verifyCofactor certZeroF)
      val () = check ("divMod zero dividend rem = 0", RatGroebner.isZero (#remainder certZeroF))

      val badRemCert = {
        dividend = #dividend cert1,
        divisors = #divisors cert1,
        quotients = #quotients cert1,
        remainder = RatGroebner.zero r
      }
      val () = check ("verifyCofactor rejects wrong remainder",
                      not (RatGroebner.verifyCofactor badRemCert))

      val badLenCert = {
        dividend = #dividend cert1,
        divisors = #divisors cert1,
        quotients = [RatGroebner.zero r],
        remainder = #remainder cert1
      }
      val () = check ("verifyCofactor rejects length mismatch",
                      not (RatGroebner.verifyCofactor badLenCert))

      val rOther = mkRing (["x", "y"], RatGroebner.GrevLex)
      val badRingCert = {
        dividend = #dividend cert1,
        divisors = #divisors cert1,
        quotients = #quotients cert1,
        remainder = RatGroebner.zero rOther
      }
      val () = check ("verifyCofactor rejects ring mismatch",
                      not (RatGroebner.verifyCofactor badRingCert))
    in
      ()
    end

  (* ---- 4. Classic Buchberger Benchmarks Cross-Verified Against SymPy 1.12 ---- *)

  fun testClassicGroebnerBenchmarks () =
    let
      val bdg = RatGroebner.defaultBudget

      fun makeTwistedCubic (ord : RatGroebner.mono_order) =
        let
          val r = mkRing (["x", "y", "z"], ord)
          val g1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])])
          val g2 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [3, 0, 0])])
        in
          (r, [g1, g2])
        end

      val (rTcLex, tcLexGens) = makeTwistedCubic RatGroebner.Lex
      val () =
        case RatGroebner.groebnerWith bdg (rTcLex, tcLexGens) of
          RatGroebner.BudgetExhausted _ => check ("twisted cubic Lex completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              val expected = [
                RatGroebner.fromTerms (rTcLex, [(ratI 1, mkMono [2, 0, 0]), (ratI (~1), mkMono [0, 1, 0])]),
                RatGroebner.fromTerms (rTcLex, [(ratI 1, mkMono [1, 1, 0]), (ratI (~1), mkMono [0, 0, 1])]),
                RatGroebner.fromTerms (rTcLex, [(ratI 1, mkMono [1, 0, 1]), (ratI (~1), mkMono [0, 2, 0])]),
                RatGroebner.fromTerms (rTcLex, [(ratI 1, mkMono [0, 3, 0]), (ratI (~1), mkMono [0, 0, 2])])
              ]
            in
              check ("twisted cubic Lex exact SymPy match", eqRatPolyList (basis, expected));
              check ("twisted cubic Lex reduced GB invariants", verifyReducedRatBasis (rTcLex, basis))
            end

      val (rTcGrLex, tcGrLexGens) = makeTwistedCubic RatGroebner.GrLex
      val () =
        case RatGroebner.groebnerWith bdg (rTcGrLex, tcGrLexGens) of
          RatGroebner.BudgetExhausted _ => check ("twisted cubic GrLex completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              val expected = [
                RatGroebner.fromTerms (rTcGrLex, [(ratI 1, mkMono [0, 3, 0]), (ratI (~1), mkMono [0, 0, 2])]),
                RatGroebner.fromTerms (rTcGrLex, [(ratI 1, mkMono [2, 0, 0]), (ratI (~1), mkMono [0, 1, 0])]),
                RatGroebner.fromTerms (rTcGrLex, [(ratI 1, mkMono [1, 1, 0]), (ratI (~1), mkMono [0, 0, 1])]),
                RatGroebner.fromTerms (rTcGrLex, [(ratI 1, mkMono [1, 0, 1]), (ratI (~1), mkMono [0, 2, 0])])
              ]
            in
              check ("twisted cubic GrLex exact SymPy match", eqRatPolyList (basis, expected));
              check ("twisted cubic GrLex reduced GB invariants", verifyReducedRatBasis (rTcGrLex, basis))
            end

      val (rTcGrev, tcGrevGens) = makeTwistedCubic RatGroebner.GrevLex
      val () =
        case RatGroebner.groebnerWith bdg (rTcGrev, tcGrevGens) of
          RatGroebner.BudgetExhausted _ => check ("twisted cubic GrevLex completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              val expected = [
                RatGroebner.fromTerms (rTcGrev, [(ratI 1, mkMono [2, 0, 0]), (ratI (~1), mkMono [0, 1, 0])]),
                RatGroebner.fromTerms (rTcGrev, [(ratI 1, mkMono [1, 1, 0]), (ratI (~1), mkMono [0, 0, 1])]),
                RatGroebner.fromTerms (rTcGrev, [(ratI 1, mkMono [0, 2, 0]), (ratI (~1), mkMono [1, 0, 1])])
              ]
            in
              check ("twisted cubic GrevLex exact SymPy match", eqRatPolyList (basis, expected));
              check ("twisted cubic GrevLex reduced GB invariants", verifyReducedRatBasis (rTcGrev, basis))
            end

      val rChLex = mkRing (["x", "y"], RatGroebner.Lex)
      val chLexGens = [
        RatGroebner.fromTerms (rChLex, [(ratI 1, mkMono [2, 0]), (ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])]),
        RatGroebner.fromTerms (rChLex, [(ratI 1, mkMono [1, 1]), (rat (~1, 2), mkMono [0, 0])])
      ]
      val () =
        case RatGroebner.groebnerWith bdg (rChLex, chLexGens) of
          RatGroebner.BudgetExhausted _ => check ("circle-hyperbola Lex completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              val expected = [
                RatGroebner.fromTerms (rChLex, [(ratI 1, mkMono [1, 0]), (ratI 2, mkMono [0, 3]), (ratI (~2), mkMono [0, 1])]),
                RatGroebner.fromTerms (rChLex, [(ratI 1, mkMono [0, 4]), (ratI (~1), mkMono [0, 2]), (rat (1, 4), mkMono [0, 0])])
              ]
            in
              check ("circle-hyperbola Lex exact SymPy match", eqRatPolyList (basis, expected));
              check ("circle-hyperbola Lex reduced GB invariants", verifyReducedRatBasis (rChLex, basis))
            end

      val rChGrev = mkRing (["x", "y"], RatGroebner.GrevLex)
      val chGrevGens = [
        RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [2, 0]), (ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])]),
        RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [1, 1]), (rat (~1, 2), mkMono [0, 0])])
      ]
      val () =
        case RatGroebner.groebnerWith bdg (rChGrev, chGrevGens) of
          RatGroebner.BudgetExhausted _ => check ("circle-hyperbola GrevLex completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              val expected = [
                RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [0, 3]), (rat (1, 2), mkMono [1, 0]), (ratI (~1), mkMono [0, 1])]),
                RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [2, 0]), (ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])]),
                RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [1, 1]), (rat (~1, 2), mkMono [0, 0])])
              ]
            in
              check ("circle-hyperbola GrevLex exact SymPy match", eqRatPolyList (basis, expected));
              check ("circle-hyperbola GrevLex reduced GB invariants", verifyReducedRatBasis (rChGrev, basis))
            end

      val rK3 = mkRing (["x", "y", "z"], RatGroebner.GrevLex)
      val k3Gens = [
        RatGroebner.fromTerms (rK3, [(ratI 1, mkMono [1, 0, 0]), (ratI 2, mkMono [0, 1, 0]),
                                     (ratI 2, mkMono [0, 0, 1]), (ratI (~1), mkMono [0, 0, 0])]),
        RatGroebner.fromTerms (rK3, [(ratI 1, mkMono [2, 0, 0]), (ratI 2, mkMono [0, 2, 0]),
                                     (ratI 2, mkMono [0, 0, 2]), (ratI (~1), mkMono [1, 0, 0])]),
        RatGroebner.fromTerms (rK3, [(ratI 2, mkMono [1, 1, 0]), (ratI 2, mkMono [0, 1, 1]),
                                     (ratI (~1), mkMono [0, 1, 0])])
      ]
      val () =
        case RatGroebner.groebnerWith bdg (rK3, k3Gens) of
          RatGroebner.BudgetExhausted _ => check ("Katsura-3 GrevLex completed", false)
        | RatGroebner.ReducedBasis {basis, pairsSkipped, ...} =>
            let
              val expected = [
                RatGroebner.fromTerms (rK3, [(ratI 1, mkMono [0, 0, 3]), (rat (~79, 210), mkMono [0, 0, 2]),
                                             (rat (1, 30), mkMono [0, 1, 0]), (rat (1, 70), mkMono [0, 0, 1])]),
                RatGroebner.fromTerms (rK3, [(ratI 1, mkMono [0, 2, 0]), (rat (~3, 5), mkMono [0, 0, 2]),
                                             (rat (~1, 5), mkMono [0, 1, 0]), (rat (1, 5), mkMono [0, 0, 1])]),
                RatGroebner.fromTerms (rK3, [(ratI 1, mkMono [0, 1, 1]), (rat (6, 5), mkMono [0, 0, 2]),
                                             (rat (~1, 10), mkMono [0, 1, 0]), (rat (~2, 5), mkMono [0, 0, 1])]),
                RatGroebner.fromTerms (rK3, [(ratI 1, mkMono [1, 0, 0]), (ratI 2, mkMono [0, 1, 0]),
                                             (ratI 2, mkMono [0, 0, 1]), (ratI (~1), mkMono [0, 0, 0])])
              ]
            in
              check ("Katsura-3 GrevLex exact SymPy match", eqRatPolyList (basis, expected));
              check ("Katsura-3 GrevLex reduced GB invariants", verifyReducedRatBasis (rK3, basis));
              check ("Katsura-3 Gebauer-Moeller skipped > 0", pairsSkipped > 0)
            end

      val rC3G = mkRing (["x", "y", "z"], RatGroebner.GrevLex)
      val c3GensQ = [
        RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [1, 0, 0]), (ratI 1, mkMono [0, 1, 0]), (ratI 1, mkMono [0, 0, 1])]),
        RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [1, 1, 0]), (ratI 1, mkMono [0, 1, 1]), (ratI 1, mkMono [1, 0, 1])]),
        RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [1, 1, 1]), (ratI (~1), mkMono [0, 0, 0])])
      ]
      val () =
        case RatGroebner.groebnerWith bdg (rC3G, c3GensQ) of
          RatGroebner.BudgetExhausted _ => check ("Cyclic-3 Q GrevLex completed", false)
        | RatGroebner.ReducedBasis {basis, pairsSkipped, ...} =>
            let
              val expected = [
                RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [0, 0, 3]), (ratI (~1), mkMono [0, 0, 0])]),
                RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [0, 2, 0]), (ratI 1, mkMono [0, 1, 1]), (ratI 1, mkMono [0, 0, 2])]),
                RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [1, 0, 0]), (ratI 1, mkMono [0, 1, 0]), (ratI 1, mkMono [0, 0, 1])])
              ]
            in
              check ("Cyclic-3 Q GrevLex exact SymPy match", eqRatPolyList (basis, expected));
              check ("Cyclic-3 Q GrevLex reduced GB invariants", verifyReducedRatBasis (rC3G, basis));
              check ("Cyclic-3 Q pairsSkipped > 0", pairsSkipped > 0)
            end

      val rC3G5 : G5.ring = {spec = mkSpec ["x", "y", "z"], order = G5.GrevLex}
      val f5 = fn k => GF5.fromInt (IntInf.fromInt k)
      val c3Gens5 = [
        G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 0, 0]), (f5 1, mkMono [0, 1, 0]), (f5 1, mkMono [0, 0, 1])]),
        G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 1, 0]), (f5 1, mkMono [0, 1, 1]), (f5 1, mkMono [1, 0, 1])]),
        G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 1, 1]), (f5 (~1), mkMono [0, 0, 0])])
      ]
      val () =
        case G5.groebnerWith G5.defaultBudget (rC3G5, c3Gens5) of
          G5.BudgetExhausted _ => check ("Cyclic-3 GF(5) completed", false)
        | G5.ReducedBasis {basis, ...} =>
            let
              val expected = [
                G5.fromTerms (rC3G5, [(f5 1, mkMono [0, 0, 3]), (f5 4, mkMono [0, 0, 0])]),
                G5.fromTerms (rC3G5, [(f5 1, mkMono [0, 2, 0]), (f5 1, mkMono [0, 1, 1]), (f5 1, mkMono [0, 0, 2])]),
                G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 0, 0]), (f5 1, mkMono [0, 1, 0]), (f5 1, mkMono [0, 0, 1])])
              ]
            in
              check ("Cyclic-3 GF(5) GrevLex exact SymPy match", eqG5PolyList (basis, expected))
            end

      val rC3L17 : G17.ring = {spec = mkSpec ["x", "y", "z"], order = G17.Lex}
      val f17 = fn k => GF17.fromInt (IntInf.fromInt k)
      val c3Gens17 = [
        G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 0, 0]), (f17 1, mkMono [0, 1, 0]), (f17 1, mkMono [0, 0, 1])]),
        G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 1, 0]), (f17 1, mkMono [0, 1, 1]), (f17 1, mkMono [1, 0, 1])]),
        G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 1, 1]), (f17 (~1), mkMono [0, 0, 0])])
      ]
      val () =
        case G17.groebnerWith G17.defaultBudget (rC3L17, c3Gens17) of
          G17.BudgetExhausted _ => check ("Cyclic-3 GF(17) Lex completed", false)
        | G17.ReducedBasis {basis, ...} =>
            let
              val expected = [
                G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 0, 0]), (f17 1, mkMono [0, 1, 0]), (f17 1, mkMono [0, 0, 1])]),
                G17.fromTerms (rC3L17, [(f17 1, mkMono [0, 2, 0]), (f17 1, mkMono [0, 1, 1]), (f17 1, mkMono [0, 0, 2])]),
                G17.fromTerms (rC3L17, [(f17 1, mkMono [0, 0, 3]), (f17 16, mkMono [0, 0, 0])])
              ]
            in
              check ("Cyclic-3 GF(17) Lex exact SymPy match", eqG17PolyList (basis, expected))
            end

      val rC4Q = mkRing (["x", "y", "z", "w"], RatGroebner.GrevLex)
      val c4GensQ = [
        RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [1, 0, 0, 0]), (ratI 1, mkMono [0, 1, 0, 0]),
                                      (ratI 1, mkMono [0, 0, 1, 0]), (ratI 1, mkMono [0, 0, 0, 1])]),
        RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [1, 1, 0, 0]), (ratI 1, mkMono [0, 1, 1, 0]),
                                      (ratI 1, mkMono [0, 0, 1, 1]), (ratI 1, mkMono [1, 0, 0, 1])]),
        RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [1, 1, 1, 0]), (ratI 1, mkMono [0, 1, 1, 1]),
                                      (ratI 1, mkMono [1, 0, 1, 1]), (ratI 1, mkMono [1, 1, 0, 1])]),
        RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [1, 1, 1, 1]), (ratI (~1), mkMono [0, 0, 0, 0])])
      ]
      val () =
        case RatGroebner.groebnerWith bdg (rC4Q, c4GensQ) of
          RatGroebner.BudgetExhausted _ => check ("Cyclic-4 Q GrevLex completed", false)
        | RatGroebner.ReducedBasis {basis, pairsSkipped, ...} =>
            let
              val expected = [
                RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [0, 0, 2, 4]), (ratI 1, mkMono [0, 1, 1, 0]),
                                              (ratI (~1), mkMono [0, 1, 0, 1]), (ratI 1, mkMono [0, 0, 1, 1]),
                                              (ratI (~2), mkMono [0, 0, 0, 2])]),
                RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [0, 0, 3, 2]), (ratI 1, mkMono [0, 0, 2, 3]),
                                              (ratI (~1), mkMono [0, 0, 1, 0]), (ratI (~1), mkMono [0, 0, 0, 1])]),
                RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [0, 1, 0, 4]), (ratI 1, mkMono [0, 0, 0, 5]),
                                              (ratI (~1), mkMono [0, 1, 0, 0]), (ratI (~1), mkMono [0, 0, 0, 1])]),
                RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [0, 1, 1, 2]), (ratI 1, mkMono [0, 0, 2, 2]),
                                              (ratI (~1), mkMono [0, 1, 0, 3]), (ratI 1, mkMono [0, 0, 1, 3]),
                                              (ratI (~1), mkMono [0, 0, 0, 4]), (ratI (~1), mkMono [0, 0, 0, 0])]),
                RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [0, 1, 2, 0]), (ratI 1, mkMono [0, 0, 2, 1]),
                                              (ratI (~1), mkMono [0, 1, 0, 2]), (ratI (~1), mkMono [0, 0, 0, 3])]),
                RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [0, 2, 0, 0]), (ratI 2, mkMono [0, 1, 0, 1]),
                                              (ratI 1, mkMono [0, 0, 0, 2])]),
                RatGroebner.fromTerms (rC4Q, [(ratI 1, mkMono [1, 0, 0, 0]), (ratI 1, mkMono [0, 1, 0, 0]),
                                              (ratI 1, mkMono [0, 0, 1, 0]), (ratI 1, mkMono [0, 0, 0, 1])])
              ]
            in
              check ("Cyclic-4 Q GrevLex exact 7-poly SymPy match", eqRatPolyList (basis, expected));
              check ("Cyclic-4 Q GrevLex reduced GB invariants", verifyReducedRatBasis (rC4Q, basis));
              check ("Cyclic-4 Q Gebauer-Moeller pairsSkipped > 0", pairsSkipped > 0)
            end

      val rC4G101 : G101.ring = {spec = mkSpec ["x", "y", "z", "w"], order = G101.GrevLex}
      val f101 = fn k => GF101.fromInt (IntInf.fromInt k)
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
        case G101.groebnerWith G101.defaultBudget (rC4G101, c4Gens101) of
          G101.BudgetExhausted _ => check ("Cyclic-4 GF(101) completed", false)
        | G101.ReducedBasis {basis, pairsSkipped, ...} =>
            let
              val expected = [
                G101.fromTerms (rC4G101, [(f101 1, mkMono [0, 0, 2, 4]), (f101 1, mkMono [0, 1, 1, 0]),
                                          (f101 (~1), mkMono [0, 1, 0, 1]), (f101 1, mkMono [0, 0, 1, 1]),
                                          (f101 (~2), mkMono [0, 0, 0, 2])]),
                G101.fromTerms (rC4G101, [(f101 1, mkMono [0, 0, 3, 2]), (f101 1, mkMono [0, 0, 2, 3]),
                                          (f101 (~1), mkMono [0, 0, 1, 0]), (f101 (~1), mkMono [0, 0, 0, 1])]),
                G101.fromTerms (rC4G101, [(f101 1, mkMono [0, 1, 0, 4]), (f101 1, mkMono [0, 0, 0, 5]),
                                          (f101 (~1), mkMono [0, 1, 0, 0]), (f101 (~1), mkMono [0, 0, 0, 1])]),
                G101.fromTerms (rC4G101, [(f101 1, mkMono [0, 1, 1, 2]), (f101 1, mkMono [0, 0, 2, 2]),
                                          (f101 (~1), mkMono [0, 1, 0, 3]), (f101 1, mkMono [0, 0, 1, 3]),
                                          (f101 (~1), mkMono [0, 0, 0, 4]), (f101 (~1), mkMono [0, 0, 0, 0])]),
                G101.fromTerms (rC4G101, [(f101 1, mkMono [0, 1, 2, 0]), (f101 1, mkMono [0, 0, 2, 1]),
                                          (f101 (~1), mkMono [0, 1, 0, 2]), (f101 (~1), mkMono [0, 0, 0, 3])]),
                G101.fromTerms (rC4G101, [(f101 1, mkMono [0, 2, 0, 0]), (f101 2, mkMono [0, 1, 0, 1]),
                                          (f101 1, mkMono [0, 0, 0, 2])]),
                G101.fromTerms (rC4G101, [(f101 1, mkMono [1, 0, 0, 0]), (f101 1, mkMono [0, 1, 0, 0]),
                                          (f101 1, mkMono [0, 0, 1, 0]), (f101 1, mkMono [0, 0, 0, 1])])
              ]
            in
              check ("Cyclic-4 GF(101) GrevLex exact 7-poly SymPy match", eqG101PolyList (basis, expected));
              check ("Cyclic-4 GF(101) pairsSkipped > 0", pairsSkipped > 0)
            end

      val rW = mkRing (["x", "y", "z"], RatGroebner.Weighted (mkMono [1, 2, 3], RatGroebner.Lex))
      val wGens = [
        RatGroebner.fromTerms (rW, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])]),
        RatGroebner.fromTerms (rW, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [3, 0, 0])])
      ]
      val () =
        case RatGroebner.groebnerWith bdg (rW, wGens) of
          RatGroebner.BudgetExhausted _ => check ("Weighted [1,2,3] twisted cubic completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            check ("Weighted [1,2,3] reduced GB invariants", verifyReducedRatBasis (rW, basis))

      val rW2 = mkRing (["x", "y", "z"], RatGroebner.Weighted (mkMono [1, 3, 5], RatGroebner.Lex))
      val w2G1 = RatGroebner.fromTerms (rW2, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])])
      val w2G2 = RatGroebner.fromTerms (rW2, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [3, 0, 0])])
      val () =
        case RatGroebner.groebnerWith bdg (rW2, [w2G1, w2G2]) of
          RatGroebner.BudgetExhausted _ => check ("Weighted [1,3,5] twisted cubic completed", false)
        | RatGroebner.ReducedBasis {basis, sPolysReduced, pairsSkipped} =>
            (check ("Weighted [1,3,5] exact 2-poly reduced GB [z-x^3, y-x^2]",
                    eqRatPolyList (basis, [w2G2, w2G1]));
             check ("Weighted [1,3,5] Product criterion skips pair",
                    sPolysReduced = 0 andalso pairsSkipped = 1);
             check ("Weighted [1,3,5] reduced GB invariants", verifyReducedRatBasis (rW2, basis)))

      val () =
        case RatGroebner.groebnerWith bdg (rTcGrev, []) of
          RatGroebner.ReducedBasis {basis = [], ...} => check ("zero ideal [] -> []", true)
        | _ => check ("zero ideal [] -> []", false)
      val () =
        case RatGroebner.groebnerWith bdg (rTcGrev, [RatGroebner.zero rTcGrev]) of
          RatGroebner.ReducedBasis {basis = [], ...} => check ("zero ideal [0] -> []", true)
        | _ => check ("zero ideal [0] -> []", false)
      val xP = ratVarPoly (rTcGrev, 0)
      val oneP = RatGroebner.one rTcGrev
      val () =
        case RatGroebner.groebnerWith bdg (rTcGrev, [xP, RatGroebner.add (xP, oneP)]) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            check ("unit ideal <x, x+1> -> [1]", eqRatPoly (b, oneP))
        | _ => check ("unit ideal <x, x+1> -> [1]", false)
    in
      ()
    end

  (* ---- 5. Certified Ideal Operations & Elimination ---- *)

  fun testCertifiedIdealOperations () =
    let
      val bdg = RatGroebner.defaultBudget

      val r = mkRing (["x", "y", "z"], RatGroebner.GrevLex)
      val g1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])])
      val g2 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [3, 0, 0])])
      val origGens = [g1, g2]
      val tcBasis =
        case RatGroebner.groebnerWith bdg (r, origGens) of
          RatGroebner.ReducedBasis {basis, ...} => basis
        | RatGroebner.BudgetExhausted _ => []

      val fIn1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 3, 0]), (ratI (~1), mkMono [0, 0, 2])])
      val cert1 = RatGroebner.divMod (fIn1, tcBasis)
      val () = check ("y^3 - z^2 isMember true", RatGroebner.isMember (tcBasis, fIn1))
      val () = check ("y^3 - z^2 cert verified over GB", RatGroebner.verifyCofactor cert1)
      val () = check ("y^3 - z^2 cert remainder = 0", RatGroebner.isZero (#remainder cert1))

      val fIn2 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 0, 1]), (ratI (~1), mkMono [0, 2, 0])])
      val cert2 = RatGroebner.divMod (fIn2, tcBasis)
      val () = check ("x*z - y^2 isMember true", RatGroebner.isMember (tcBasis, fIn2))
      val () = check ("x*z - y^2 cert verified", RatGroebner.verifyCofactor cert2)
      val () = check ("x*z - y^2 cert remainder = 0", RatGroebner.isZero (#remainder cert2))

      val fOut = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1, 0]), (ratI 1, mkMono [0, 0, 1])])
      val certOut = RatGroebner.divMod (fOut, tcBasis)
      val () = check ("x*y + z isMember false", not (RatGroebner.isMember (tcBasis, fOut)))
      val () = check ("x*y + z non-member cert verified", RatGroebner.verifyCofactor certOut)
      val () = check ("x*y + z non-member remainder <> 0", not (RatGroebner.isZero (#remainder certOut)))

      val c3Gens = [
        RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 0, 0]), (ratI 1, mkMono [0, 1, 0]), (ratI 1, mkMono [0, 0, 1])]),
        RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1, 0]), (ratI 1, mkMono [0, 1, 1]), (ratI 1, mkMono [1, 0, 1])]),
        RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1, 1]), (ratI (~1), mkMono [0, 0, 0])])
      ]
      val c3Basis =
        case RatGroebner.groebnerWith bdg (r, c3Gens) of
          RatGroebner.ReducedBasis {basis, ...} => basis
        | RatGroebner.BudgetExhausted _ => []
      val z3m1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 0, 3]), (ratI (~1), mkMono [0, 0, 0])])
      val certC3 = RatGroebner.divMod (z3m1, c3Basis)
      val () = check ("Cyclic-3 z^3 - 1 isMember true", RatGroebner.isMember (c3Basis, z3m1))
      val () = check ("Cyclic-3 z^3 - 1 cert valid", RatGroebner.verifyCofactor certC3)
      val () = check ("Cyclic-3 z^3 - 1 rem = 0", RatGroebner.isZero (#remainder certC3))

      val () = check ("0 in [] = true", RatGroebner.isMember ([], RatGroebner.zero r))
      val () = check ("nonzero not in [] = false", not (RatGroebner.isMember ([], fOut)))

      (* eliminationIdeal: implicitization of twisted cubic (t, t^2, t^3) *)
      val rTxyz = mkRing (["t", "x", "y", "z"], RatGroebner.GrevLex)
      val tcParam = [
        RatGroebner.fromTerms (rTxyz, [(ratI 1, mkMono [0, 1, 0, 0]), (ratI (~1), mkMono [1, 0, 0, 0])]),
        RatGroebner.fromTerms (rTxyz, [(ratI 1, mkMono [0, 0, 1, 0]), (ratI (~1), mkMono [2, 0, 0, 0])]),
        RatGroebner.fromTerms (rTxyz, [(ratI 1, mkMono [0, 0, 0, 1]), (ratI (~1), mkMono [3, 0, 0, 0])])
      ]
      val () =
        case RatGroebner.eliminateWith bdg (rTxyz, tcParam, 1) of
          RatGroebner.BudgetExhausted _ => check ("twisted cubic implicitization completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              val expected = [
                RatGroebner.fromTerms (rTxyz, [(ratI 1, mkMono [0, 2, 0, 0]), (ratI (~1), mkMono [0, 0, 1, 0])]),
                RatGroebner.fromTerms (rTxyz, [(ratI 1, mkMono [0, 1, 1, 0]), (ratI (~1), mkMono [0, 0, 0, 1])]),
                RatGroebner.fromTerms (rTxyz, [(ratI 1, mkMono [0, 0, 2, 0]), (ratI (~1), mkMono [0, 1, 0, 1])])
              ]
            in
              check ("implicitization of (t, t^2, t^3) exact GrevLex match", eqRatPolyList (basis, expected))
            end

      val rTxyzLex = mkRing (["t", "x", "y", "z"], RatGroebner.Lex)
      val tcParamLex = [
        RatGroebner.fromTerms (rTxyzLex, [(ratI 1, mkMono [0, 1, 0, 0]), (ratI (~1), mkMono [1, 0, 0, 0])]),
        RatGroebner.fromTerms (rTxyzLex, [(ratI 1, mkMono [0, 0, 1, 0]), (ratI (~1), mkMono [2, 0, 0, 0])]),
        RatGroebner.fromTerms (rTxyzLex, [(ratI 1, mkMono [0, 0, 0, 1]), (ratI (~1), mkMono [3, 0, 0, 0])])
      ]
      val () =
        case RatGroebner.eliminateWith bdg (rTxyzLex, tcParamLex, 1) of
          RatGroebner.ReducedBasis {basis, ...} =>
            let
              val expLex = [
                RatGroebner.fromTerms (rTxyzLex, [(ratI 1, mkMono [0, 2, 0, 0]), (ratI (~1), mkMono [0, 0, 1, 0])]),
                RatGroebner.fromTerms (rTxyzLex, [(ratI 1, mkMono [0, 1, 1, 0]), (ratI (~1), mkMono [0, 0, 0, 1])]),
                RatGroebner.fromTerms (rTxyzLex, [(ratI 1, mkMono [0, 1, 0, 1]), (ratI (~1), mkMono [0, 0, 2, 0])]),
                RatGroebner.fromTerms (rTxyzLex, [(ratI 1, mkMono [0, 0, 3, 0]), (ratI (~1), mkMono [0, 0, 0, 2])])
              ]
            in
              check ("implicitization of (t, t^2, t^3) in Lex target ring exact 4-poly match",
                     eqRatPolyList (basis, expLex))
            end
        | _ => check ("implicitization in Lex completed", false)

      val unitGens = [ratVarPoly (r, 0), RatGroebner.add (ratVarPoly (r, 0), RatGroebner.one r)]
      val () =
        case RatGroebner.eliminateWith bdg (r, origGens, 0) of
          RatGroebner.ReducedBasis {basis = b0, ...} =>
            check ("eliminateWith k=0 equals groebner", eqRatPolyList (b0, tcBasis))
        | _ => check ("eliminateWith k=0 completed", false)
      val () =
        case RatGroebner.eliminateWith bdg (r, origGens, 3) of
          RatGroebner.ReducedBasis {basis = [], ...} =>
            check ("eliminateWith k=n proper ideal -> []", true)
        | _ => check ("eliminateWith k=n proper ideal -> []", false)
      val () =
        case RatGroebner.eliminateWith bdg (r, unitGens, 3) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            check ("eliminateWith k=n unit ideal -> [1]", eqRatPoly (b, RatGroebner.one r))
        | _ => check ("eliminateWith k=n unit ideal -> [1]", false)

      val rTxy = mkRing (["t", "x", "y"], RatGroebner.Lex)
      val circleParam = [
        RatGroebner.fromTerms (rTxy, [(ratI 1, mkMono [2, 1, 0]), (ratI 1, mkMono [0, 1, 0]),
                                      (ratI 1, mkMono [2, 0, 0]), (ratI (~1), mkMono [0, 0, 0])]),
        RatGroebner.fromTerms (rTxy, [(ratI 1, mkMono [2, 0, 1]), (ratI 1, mkMono [0, 0, 1]),
                                      (ratI (~2), mkMono [1, 0, 0])])
      ]
      val () =
        case RatGroebner.eliminateWith bdg (rTxy, circleParam, 1) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            let
              val circleEq = RatGroebner.fromTerms (rTxy, [(ratI 1, mkMono [0, 2, 0]), (ratI 1, mkMono [0, 0, 2]),
                                                           (ratI (~1), mkMono [0, 0, 0])])
            in
              check ("circle implicitization -> x^2 + y^2 - 1", eqRatPoly (b, circleEq))
            end
        | _ => check ("circle implicitization -> single poly", false)

      val rUvw = mkRing (["u", "v", "x", "y", "z"], RatGroebner.GrevLex)
      val whitney = [
        RatGroebner.fromTerms (rUvw, [(ratI 1, mkMono [0, 0, 1, 0, 0]), (ratI (~1), mkMono [1, 1, 0, 0, 0])]),
        RatGroebner.fromTerms (rUvw, [(ratI 1, mkMono [0, 0, 0, 1, 0]), (ratI (~1), mkMono [1, 0, 0, 0, 0])]),
        RatGroebner.fromTerms (rUvw, [(ratI 1, mkMono [0, 0, 0, 0, 1]), (ratI (~1), mkMono [0, 2, 0, 0, 0])])
      ]
      val () =
        case RatGroebner.eliminateWith bdg (rUvw, whitney, 2) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            let
              val expW = RatGroebner.fromTerms (rUvw, [(ratI 1, mkMono [0, 0, 0, 2, 1]), (ratI (~1), mkMono [0, 0, 2, 0, 0])])
            in
              check ("Whitney umbrella elim k=2 -> y^2*z - x^2", eqRatPoly (b, expW))
            end
        | _ => check ("Whitney umbrella elim k=2 expected 1 poly", false)

      val () = check ("eliminateWith k < 0 raises",
                      raisesMathError (fn () => RatGroebner.eliminateWith bdg (rTxy, circleParam, ~1)))
      val () = check ("eliminateWith k > n raises",
                      raisesMathError (fn () => RatGroebner.eliminateWith bdg (rTxy, circleParam, 4)))
    in
      ()
    end

  (* ---- 6. Graph 3-Coloring & F2 Boolean-Ring SAT / Tautology Proving ---- *)

  fun testGraph3ColoringAndGf2Sat () =
    let
      fun edgePoly (r : RatGroebner.ring, i : int, j : int) : RatGroebner.poly =
        let
          val vi = ratVarPoly (r, i)
          val vj = ratVarPoly (r, j)
        in
          RatGroebner.add
            (RatGroebner.add (RatGroebner.mul (vi, vi), RatGroebner.mul (vi, vj)),
             RatGroebner.mul (vj, vj))
        end

      fun vertexPoly (r : RatGroebner.ring, i : int) : RatGroebner.poly =
        let
          val vi = ratVarPoly (r, i)
          val v3 = RatGroebner.mul (vi, RatGroebner.mul (vi, vi))
        in
          RatGroebner.sub (v3, RatGroebner.one r)
        end

      val rK3 = mkRing (["x", "y", "z"], RatGroebner.GrevLex)
      val k3Ideal = [
        vertexPoly (rK3, 0), vertexPoly (rK3, 1), vertexPoly (rK3, 2),
        edgePoly (rK3, 0, 1), edgePoly (rK3, 1, 2), edgePoly (rK3, 0, 2)
      ]
      val () =
        case RatGroebner.groebner (rK3, k3Ideal) of
          RatGroebner.ReducedBasis {basis, ...} =>
            check ("K3 is 3-colorable (GB has 3 polys, <> [1])", List.length basis = 3)
        | _ => check ("K3 3-coloring completed", false)

      val rK4 = mkRing (["x", "y", "z", "w"], RatGroebner.GrevLex)
      val k4Ideal = [
        vertexPoly (rK4, 0), vertexPoly (rK4, 1), vertexPoly (rK4, 2), vertexPoly (rK4, 3),
        edgePoly (rK4, 0, 1), edgePoly (rK4, 0, 2), edgePoly (rK4, 0, 3),
        edgePoly (rK4, 1, 2), edgePoly (rK4, 1, 3), edgePoly (rK4, 2, 3)
      ]
      val oneK4 = RatGroebner.one rK4
      val () =
        case RatGroebner.groebner (rK4, k4Ideal) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            (check ("K4 is NOT 3-colorable (GB = [1])", eqRatPoly (b, oneK4));
             let val cert = RatGroebner.divMod (oneK4, [b])
             in
               check ("K4 non-3-colorability cofactor cert verified",
                      RatGroebner.verifyCofactor cert andalso RatGroebner.isZero (#remainder cert))
             end)
        | _ => check ("K4 3-coloring expected [1]", false)

      fun bOne (r : Gf2Groebner.ring) = Gf2Groebner.one r
      fun gf2Var (r : Gf2Groebner.ring, i : int) =
        let
          val n = Vector.length (#vars (#spec r))
          val m = Vector.tabulate (n, fn k => if k = i then 1 else 0)
        in
          Gf2Groebner.fromTerms (r, [(Gf2Field.one, m)])
        end
      fun bNot (r : Gf2Groebner.ring, p : Gf2Groebner.poly) = Gf2Groebner.add (p, bOne r)
      fun bAnd (p, q) = Gf2Groebner.mul (p, q)
      fun bOr (p, q) = Gf2Groebner.add (Gf2Groebner.add (p, q), Gf2Groebner.mul (p, q))
      fun bImp (r, p, q) = Gf2Groebner.add (Gf2Groebner.add (Gf2Groebner.mul (p, q), p), bOne r)
      fun fieldPolys (r : Gf2Groebner.ring, n : int) =
        List.tabulate (n, fn i =>
          let val xi = gf2Var (r, i)
          in Gf2Groebner.add (Gf2Groebner.mul (xi, xi), xi) end)

      val rBool2 : Gf2Groebner.ring = {spec = mkSpec ["p", "q"], order = Gf2Groebner.GrevLex}
      val bp = gf2Var (rBool2, 0)
      val bq = gf2Var (rBool2, 1)
      val peirce = bImp (rBool2, bImp (rBool2, bImp (rBool2, bp, bq), bp), bp)
      val fPolys2 = fieldPolys (rBool2, 2)
      val () =
        case Gf2Groebner.groebner (rBool2, fPolys2) of
          Gf2Groebner.ReducedBasis {basis, ...} =>
            let
              val peirceNeg = bNot (rBool2, peirce)
              val cert = Gf2Groebner.divMod (peirceNeg, basis)
            in
              check ("Peirce's law tautology via F2 cofactor cert",
                     Gf2Groebner.isMember (basis, peirceNeg)
                     andalso Gf2Groebner.verifyCofactor cert
                     andalso Gf2Groebner.isZero (#remainder cert))
            end
        | _ => check ("Peirce's law tautology expected", false)

      val nonTaut = bImp (rBool2, bImp (rBool2, bp, bq), bImp (rBool2, bq, bp))
      val () =
        case Gf2Groebner.groebner (rBool2, fPolys2) of
          Gf2Groebner.ReducedBasis {basis, ...} =>
            check ("(p->q)->(q->p) is NOT a tautology",
                   not (Gf2Groebner.isMember (basis, bNot (rBool2, nonTaut))))
        | _ => check ("non-tautology check failed", false)

      val rSat4 : Gf2Groebner.ring = {spec = mkSpec ["x0", "x1", "x2", "x3"], order = Gf2Groebner.GrevLex}
      val x0 = gf2Var (rSat4, 0)
      val x1 = gf2Var (rSat4, 1)
      val x2 = gf2Var (rSat4, 2)
      val x3 = gf2Var (rSat4, 3)
      fun assertTrue (r, p) = bNot (r, p)
      val satIdeal =
        fieldPolys (rSat4, 4)
        @ [assertTrue (rSat4, bOr (x0, x1)),
           assertTrue (rSat4, bOr (bNot (rSat4, x0), x2)),
           assertTrue (rSat4, bOr (bOr (bNot (rSat4, x1), bNot (rSat4, x2)), x3)),
           assertTrue (rSat4, bOr (x0, bNot (rSat4, x3)))]
      val () =
        case Gf2Groebner.groebner (rSat4, satIdeal) of
          Gf2Groebner.ReducedBasis {basis, ...} =>
            check ("SAT 4-var CNF in F2 has GB <> [1]",
                   not (List.length basis = 1 andalso eqGf2Poly (hd basis, bOne rSat4)))
        | _ => check ("SAT 4-var CNF in F2 completed", false)

      val rPhp : Gf2Groebner.ring =
        {spec = mkSpec ["p00", "p01", "p10", "p11", "p20", "p21"], order = Gf2Groebner.GrevLex}
      val p00 = gf2Var (rPhp, 0)
      val p01 = gf2Var (rPhp, 1)
      val p10 = gf2Var (rPhp, 2)
      val p11 = gf2Var (rPhp, 3)
      val p20 = gf2Var (rPhp, 4)
      val p21 = gf2Var (rPhp, 5)
      val phpIdeal =
        fieldPolys (rPhp, 6)
        @ [assertTrue (rPhp, bOr (p00, p01)),
           assertTrue (rPhp, bOr (p10, p11)),
           assertTrue (rPhp, bOr (p20, p21)),
           bAnd (p00, p10), bAnd (p00, p20), bAnd (p10, p20),
           bAnd (p01, p11), bAnd (p01, p21), bAnd (p11, p21)]
      val () =
        case Gf2Groebner.groebner (rPhp, phpIdeal) of
          Gf2Groebner.ReducedBasis {basis = [b], ...} =>
            let val cert = Gf2Groebner.divMod (bOne rPhp, [b])
            in
              check ("PHP(3,2) UNSAT in F2 gives GB = [1]", eqGf2Poly (b, bOne rPhp));
              check ("PHP(3,2) UNSAT cofactor cert verified",
                     Gf2Groebner.verifyCofactor cert andalso Gf2Groebner.isZero (#remainder cert))
            end
        | _ => check ("PHP(3,2) UNSAT expected [1]", false)
    in
      ()
    end

  (* ---- 7. Bidirectional MPoly <-> Groebner Bridge ---- *)

  fun testMPolyBridge () =
    let
      val qRingCtx = #ring RingCtx.ratFieldCtx
      val spec3 = mkSpec ["x", "y", "z"]
      val rQ = {spec = spec3, order = RatGroebner.GrevLex}
      val rQLex = {spec = spec3, order = RatGroebner.Lex}
      val ratSamples = [
        RatGroebner.zero rQ,
        RatGroebner.one rQ,
        ratConstPoly (rQ, ratI (~1)),
        ratConstPoly (rQ, ratI 42),
        ratConstPoly (rQ, ratI (~17)),
        RatGroebner.fromTerms (rQ, [(ratI 1, mkMono [2, 1, 0]), (ratI (~3), mkMono [0, 0, 1]), (ratI 1, mkMono [0, 0, 0])]),
        RatGroebner.fromTerms (rQ, [(ratI (~1), mkMono [5, 0, 0]), (rat (12, 5), mkMono [1, 3, 0]),
                                    (ratI (~7), mkMono [0, 0, 2]), (ratI 100, mkMono [0, 0, 0])])
      ]
      val () = check ("RatGroebner toMPoly -> fromMPoly round-trip on all samples (GrevLex)",
                      List.all
                        (fn p =>
                           let
                             val mp = RatGroebner.toMPoly (qRingCtx, p)
                             val p' = RatGroebner.fromMPoly (rQ, mp)
                           in
                             eqRatPoly (p, p')
                           end)
                        ratSamples)
      val () = check ("RatGroebner toMPoly -> fromMPoly round-trip across Lex",
                      List.all
                        (fn p =>
                           let
                             val mp = RatGroebner.toMPoly (qRingCtx, p)
                             val pLex = RatGroebner.fromMPoly (rQLex, mp)
                             val pBack = RatGroebner.fromMPoly (rQ, RatGroebner.toMPoly (qRingCtx, pLex))
                           in
                             eqRatPoly (p, pBack)
                           end)
                        ratSamples)

      val otherSpec = mkSpec ["x", "y", "w"]
      val () = check ("fromMPoly rejects ring_spec mismatch",
                      raisesMathError (fn () => RatGroebner.fromMPoly (rQ, MPoly.var qRingCtx (otherSpec, 2))))
    in
      ()
    end

  (* ---- 8. Budget Exhaustion & 16 MiB Fixed-Heap Bomb Resistance ---- *)

  fun testBudgetExhaustionAndHeapSafety () =
    let
      val rC4 = mkRing (["x", "y", "z", "w"], RatGroebner.GrevLex)
      val c4Gens = [
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 0, 0, 0]), (ratI 1, mkMono [0, 1, 0, 0]),
                                     (ratI 1, mkMono [0, 0, 1, 0]), (ratI 1, mkMono [0, 0, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 0, 0]), (ratI 1, mkMono [0, 1, 1, 0]),
                                     (ratI 1, mkMono [0, 0, 1, 1]), (ratI 1, mkMono [1, 0, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 1, 0]), (ratI 1, mkMono [0, 1, 1, 1]),
                                     (ratI 1, mkMono [1, 0, 1, 1]), (ratI 1, mkMono [1, 1, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 1, 1]), (ratI (~1), mkMono [0, 0, 0, 0])])
      ]

      val () = check ("negative budget raises",
                      raisesMathError (fn () =>
                        RatGroebner.groebnerWith
                          {maxSPolys = ~1, maxBasisSize = 10, maxDegree = 10, maxTerms = 100}
                          (rC4, c4Gens)))

      val tightSPolys = {maxSPolys = 2, maxBasisSize = 256, maxDegree = 64, maxTerms = 20000}
      val () =
        case RatGroebner.groebnerWith tightSPolys (rC4, c4Gens) of
          RatGroebner.BudgetExhausted {sPolysReduced, ...} =>
            check ("maxSPolys=2 stops cleanly at 2", sPolysReduced = 2)
        | RatGroebner.ReducedBasis _ => check ("maxSPolys=2 should exhaust on Cyclic-4", false)

      val tightBasis = {maxSPolys = 5000, maxBasisSize = 4, maxDegree = 64, maxTerms = 20000}
      val () =
        case RatGroebner.groebnerWith tightBasis (rC4, c4Gens) of
          RatGroebner.BudgetExhausted _ => check ("maxBasisSize=4 exhausts cleanly on Cyclic-4", true)
        | RatGroebner.ReducedBasis _ => check ("maxBasisSize=4 should exhaust on Cyclic-4", false)

      val tightDeg = {maxSPolys = 5000, maxBasisSize = 256, maxDegree = 4, maxTerms = 20000}
      val () =
        case RatGroebner.groebnerWith tightDeg (rC4, c4Gens) of
          RatGroebner.BudgetExhausted _ => check ("maxDegree=4 exhausts cleanly on Cyclic-4", true)
        | RatGroebner.ReducedBasis _ => check ("maxDegree=4 should exhaust on Cyclic-4", false)

      val tightTerms = {maxSPolys = 5000, maxBasisSize = 256, maxDegree = 64, maxTerms = 12}
      val () =
        case RatGroebner.groebnerWith tightTerms (rC4, c4Gens) of
          RatGroebner.BudgetExhausted _ => check ("maxTerms=12 exhausts cleanly on Cyclic-4", true)
        | RatGroebner.ReducedBasis _ => check ("maxTerms=12 should exhaust on Cyclic-4", false)

      val rBomb = mkRing (["a", "b", "c", "d", "e"], RatGroebner.Lex)
      val a = ratVarPoly (rBomb, 0)
      val b = ratVarPoly (rBomb, 1)
      val c = ratVarPoly (rBomb, 2)
      val d = ratVarPoly (rBomb, 3)
      val e = ratVarPoly (rBomb, 4)
      fun sumPs [] = RatGroebner.zero rBomb
        | sumPs (p :: ps) = List.foldl RatGroebner.add p ps
      fun prodPs [] = RatGroebner.one rBomb
        | prodPs (p :: ps) = List.foldl RatGroebner.mul p ps
      val cyc5Gens = [
        sumPs [a, b, c, d, e],
        sumPs [prodPs [a, b], prodPs [b, c], prodPs [c, d], prodPs [d, e], prodPs [e, a]],
        sumPs [prodPs [a, b, c], prodPs [b, c, d], prodPs [c, d, e], prodPs [d, e, a], prodPs [e, a, b]],
        sumPs [prodPs [a, b, c, d], prodPs [b, c, d, e], prodPs [c, d, e, a], prodPs [d, e, a, b], prodPs [e, a, b, c]],
        RatGroebner.sub (prodPs [a, b, c, d, e], RatGroebner.one rBomb)
      ]
      val bombBudget = {maxSPolys = 120, maxBasisSize = 32, maxDegree = 14, maxTerms = 1500}
      val () =
        case RatGroebner.groebnerWith bombBudget (rBomb, cyc5Gens) of
          RatGroebner.BudgetExhausted _ =>
            check ("Cyclic-5 Lex bomb halted cleanly within budget & 16 MiB heap", true)
        | RatGroebner.ReducedBasis _ =>
            check ("Cyclic-5 Lex bomb should halt within tight bombBudget", false)
    in
      ()
    end

  val tests =
    Test.describe "logic/groebner"
      [Test.it "rat-field" testRatField,
       Test.it "gf2-field" testGf2Field,
       Test.it "prime-field-fn" testPrimeFieldFn,
       Test.it "monomial-orders-and-poly-arithmetic" testMonomialOrdersAndPolyArithmetic,
       Test.it "divmod-and-cofactor-certs" testDivmodAndCofactorCerts,
       Test.it "classic-groebner-benchmarks-vs-sympy" testClassicGroebnerBenchmarks,
       Test.it "certified-ideal-operations" testCertifiedIdealOperations,
       Test.it "graph-3coloring-and-gf2-sat" testGraph3ColoringAndGf2Sat,
       Test.it "mpoly-bridge" testMPolyBridge,
       Test.it "budget-exhaustion-and-heap-safety" testBudgetExhaustionAndHeapSafety]
end

structure LogicGroebnerTestsMain =
  Main (struct val name = "logic/groebner" val tests = LogicGroebnerTests.tests end)
val () = LogicGroebnerTestsMain.main ()
