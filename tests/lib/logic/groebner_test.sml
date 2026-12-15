(* libraries: test/unit unicode digest rational logic *)
(* Milestone M12 unit test suite: COEFF_FIELD (RatField, Gf2Field, PrimeFieldFn),
   GroebnerFn, RatGroebner, Gf2Groebner, monomial orders, Gebauer-Moeller + Sugar
   Buchberger, reduced bases, cofactor certificates, ideal operations, F2 SAT,
   and Term <-> Poly bridge (docs/plans/lib/logic.md, M12). *)

structure GF2Prime = PrimeFieldFn (val modulus = IntInf.fromInt 2)
structure GF5 = PrimeFieldFn (val modulus = IntInf.fromInt 5)
structure GF17 = PrimeFieldFn (val modulus = IntInf.fromInt 17)
structure GF101 = PrimeFieldFn (val modulus = IntInf.fromInt 101)
structure GF1000003 = PrimeFieldFn (val modulus = IntInf.fromInt 1000003)
structure GFMersenne61 = PrimeFieldFn (val modulus = IntInf.- (IntInf.pow (IntInf.fromInt 2, 61), IntInf.fromInt 1))

structure GF15Bad = PrimeFieldFn (val modulus = IntInf.fromInt 15)
structure GF1Bad = PrimeFieldFn (val modulus = IntInf.fromInt 1)
structure GF0Bad = PrimeFieldFn (val modulus = IntInf.fromInt 0)
structure GFNeg7Bad = PrimeFieldFn (val modulus = IntInf.fromInt (~7))
structure GF561Bad = PrimeFieldFn (val modulus = IntInf.fromInt 561)
structure GF10201Bad = PrimeFieldFn (val modulus = IntInf.fromInt 10201)
structure GF1000005Bad = PrimeFieldFn (val modulus = IntInf.fromInt 1000005)
(* Strong pseudoprime to prime bases 2..17: 341550071728321 = 10670053 * 32010157. *)
structure GFStrongPseudoBad =
  PrimeFieldFn (val modulus = IntInf.* (IntInf.fromInt 10670053, IntInf.fromInt 32010157))

structure G5 = GroebnerFn (structure F = GF5)
structure G17 = GroebnerFn (structure F = GF17)
structure G101 = GroebnerFn (structure F = GF101)
structure G15Bad = GroebnerFn (structure F = GF15Bad)

structure LogicGroebnerTests =
struct
  val check = Expect.that

  fun raisesLogicError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Signature.LogicError _ => true

  fun rat (n : int, d : int) : RatField.t =
    RatField.divF (RatField.fromInt (IntInf.fromInt n), RatField.fromInt (IntInf.fromInt d))

  fun ratI (n : int) : RatField.t =
    RatField.fromInt (IntInf.fromInt n)

  fun mkMono (exps : int list) : int vector =
    Vector.fromList exps

  fun mkRing (vs : string list, ord : RatGroebner.mono_order) : RatGroebner.ring =
    {vars = Vector.fromList vs, order = ord}

  fun eqRatPolyList ([], []) = true
    | eqRatPolyList (p :: ps, q :: qs) =
        RatGroebner.equalPoly (p, q) andalso eqRatPolyList (ps, qs)
    | eqRatPolyList _ = false

  fun eqG5PolyList ([], []) = true
    | eqG5PolyList (p :: ps, q :: qs) =
        G5.equalPoly (p, q) andalso eqG5PolyList (ps, qs)
    | eqG5PolyList _ = false

  fun eqG17PolyList ([], []) = true
    | eqG17PolyList (p :: ps, q :: qs) =
        G17.equalPoly (p, q) andalso eqG17PolyList (ps, qs)
    | eqG17PolyList _ = false

  fun eqG101PolyList ([], []) = true
    | eqG101PolyList (p :: ps, q :: qs) =
        G101.equalPoly (p, q) andalso eqG101PolyList (ps, qs)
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

  (* Independently verify all canonical reduced Groebner basis invariants:
     1. Every g in G is nonzero and monic.
     2. No term of g_i is divisible by LM(g_j) for j <> i (inter-reduced & minimal).
     3. Every S(g_i, g_j) reduces to 0 modulo G (Buchberger's criterion). *)
  fun verifyReducedRatBasis (basis : RatGroebner.poly list) : bool =
    let
      val allMonic =
        List.all
          (fn g =>
             case RatGroebner.leadingTerm g of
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
                      case RatGroebner.leadingTerm gj of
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
                      val sp = RatGroebner.sPolynomial (gi, gj)
                      val cert = RatGroebner.divmodWithCofactors (sp, basis)
                    in
                      RatGroebner.verifyCofactorCert cert
                      andalso RatGroebner.isZeroPoly (#remainder cert)
                    end)
               indexed)
          indexed
    in
      allMonic andalso interReduced andalso buchbergerCriterion
    end

  (* ---- 1. Exact Coefficient Fields: RatField, Gf2Field, PrimeFieldFn ---- *)

  fun testRatField () =
    let
      val () = check ("RatField.isZero zero", RatField.isZero RatField.zero)
      val () = check ("RatField.isZero one false", not (RatField.isZero RatField.one))
      val () = check ("RatField.fromInt 0 = zero", RatField.fromInt (IntInf.fromInt 0) = RatField.zero)
      val () = check ("RatField.fromInt 1 = one", RatField.fromInt (IntInf.fromInt 1) = RatField.one)

      (* Canonical fraction reduction and structural eqtype equality *)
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

      (* Formatting: ASCII minus, integer when den=1, n/d when den>1 *)
      val () = check ("toString 0", RatField.toString RatField.zero = "0")
      val () = check ("toString 1", RatField.toString RatField.one = "1")
      val () = check ("toString -1", RatField.toString (ratI (~1)) = "-1")
      val () = check ("toString 3", RatField.toString (ratI 3) = "3")
      val () = check ("toString -7", RatField.toString (ratI (~7)) = "-7")
      val () = check ("toString 2/3", RatField.toString r1 = "2/3")
      val () = check ("toString -2/3", RatField.toString r3 = "-2/3")

      (* Field arithmetic & axioms *)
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
      val () = check ("inv zero raises", raisesLogicError (fn () => RatField.inv RatField.zero))
      val () = check ("divF by zero raises",
                      raisesLogicError (fn () => RatField.divF (RatField.one, RatField.zero)))

      (* Arbitrary-precision IntInf rationals *)
      val big = IntInf.pow (IntInf.fromInt 10, 40)
      val bigA = RatField.divF (RatField.fromInt (IntInf.+ (big, IntInf.fromInt 1)),
                                RatField.fromInt (IntInf.+ (big, IntInf.fromInt 3)))
      val () = check ("big IntInf rat inv round-trip",
                      RatField.mul (bigA, RatField.inv bigA) = RatField.one)
      val () = check ("big IntInf rat sub self = 0",
                      RatField.isZero (RatField.sub (bigA, bigA)))

      (* Total order *)
      val () = check ("compare -2/3 < 0", RatField.compare (r3, RatField.zero) = LESS)
      val () = check ("compare 0 < 3/5", RatField.compare (RatField.zero, a) = LESS)
      val () = check ("compare 3/5 < 2/3", RatField.compare (a, r2) = LESS)
      val () = check ("compare 2/3 = 6/9", RatField.compare (r2, r1) = EQUAL)
      val () = check ("compare 2/3 > 3/5", RatField.compare (r2, a) = GREATER)

      (* Direct interoperability with lib/rational (RatField.t = Rational.t) *)
      val qHalf : Rational.t = Rational.make (IntInf.fromInt 1, IntInf.fromInt 2)
      val qThird : Rational.t = Rational.make (IntInf.fromInt 1, IntInf.fromInt 3)
      val () = check ("RatField.t = Rational.t add",
                      RatField.add (qHalf, qThird) = Rational.make (IntInf.fromInt 5, IntInf.fromInt 6))
      val () = check ("RatField.t = Rational.t poly const",
                      RatGroebner.leadingTerm (RatGroebner.constPoly (mkRing (["x"], RatGroebner.Lex), r2))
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
      val () = check ("GF2 inv 0 raises", raisesLogicError (fn () => Gf2Field.inv z))
      val () = check ("GF2 divF by 0 raises", raisesLogicError (fn () => Gf2Field.divF (o1, z)))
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
      (* GF(2) via PrimeFieldFn *)
      val () = check ("PrimeFieldFn(2) 1+1=0",
                      GF2Prime.isZero (GF2Prime.add (GF2Prime.one, GF2Prime.one)))
      val () = check ("PrimeFieldFn(2) inv 1=1",
                      GF2Prime.inv GF2Prime.one = GF2Prime.one)
      val () = check ("PrimeFieldFn(2) fromInt -1=1",
                      GF2Prime.fromInt (IntInf.fromInt (~1)) = GF2Prime.one)

      (* GF(5) exhaustive inverse and arithmetic checks *)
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
      val () = check ("GF(5) inv 0 raises", raisesLogicError (fn () => GF5.inv GF5.zero))

      (* GF(17) exhaustive inverse checks *)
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

      (* GF(101) spot checks *)
      val x101 = GF101.fromInt (IntInf.fromInt 37)
      val () = check ("GF(101) 37 * inv(37) = 1", GF101.mul (x101, GF101.inv x101) = GF101.one)
      val () = check ("GF(101) fromInt -37 = 64",
                      GF101.toString (GF101.fromInt (IntInf.fromInt (~37))) = "64")
      val () = check ("GF(101) compare 10 < 90",
                      GF101.compare (GF101.fromInt (IntInf.fromInt 10),
                                     GF101.fromInt (IntInf.fromInt 90)) = LESS)

      (* Large primes > 10^6 and Mersenne 2^61 - 1 via Miller-Rabin *)
      val xBig = GF1000003.fromInt (IntInf.fromInt 123456)
      val () = check ("GF(1000003) inverse ok",
                      GF1000003.mul (xBig, GF1000003.inv xBig) = GF1000003.one)
      val xM61 = GFMersenne61.fromInt (IntInf.fromInt 987654321)
      val () = check ("GF(2^61-1) inverse ok",
                      GFMersenne61.mul (xM61, GFMersenne61.inv xM61) = GFMersenne61.one)

      (* Composite and < 2 moduli rejected cleanly with Signature.LogicError *)
      val () = check ("composite p=15 fromInt rejected",
                      raisesLogicError (fn () => GF15Bad.fromInt (IntInf.fromInt 3)))
      val () = check ("composite p=15 add rejected",
                      raisesLogicError (fn () => GF15Bad.add (GF15Bad.one, GF15Bad.one)))
      val () = check ("composite p=15 inv rejected",
                      raisesLogicError (fn () => GF15Bad.inv GF15Bad.one))
      val () = check ("composite p=15 isZero rejected",
                      raisesLogicError (fn () => GF15Bad.isZero GF15Bad.zero))
      val () = check ("composite p=15 toString rejected",
                      raisesLogicError (fn () => GF15Bad.toString GF15Bad.one))
      val () = check ("composite p=15 GroebnerFn rejected",
                      raisesLogicError (fn () => G15Bad.zeroPoly {vars = Vector.fromList ["x"], order = G15Bad.GrevLex}))
      val () = check ("p=1 rejected",
                      raisesLogicError (fn () => GF1Bad.fromInt (IntInf.fromInt 0)))
      val () = check ("p=0 rejected",
                      raisesLogicError (fn () => GF0Bad.fromInt (IntInf.fromInt 0)))
      val () = check ("p=-7 rejected",
                      raisesLogicError (fn () => GFNeg7Bad.fromInt (IntInf.fromInt 1)))
      val () = check ("Carmichael p=561 rejected",
                      raisesLogicError (fn () => GF561Bad.fromInt (IntInf.fromInt 2)))
      val () = check ("square boundary p=10201 (101^2) rejected",
                      raisesLogicError (fn () => GF10201Bad.fromInt (IntInf.fromInt 2)))
      val () = check ("large composite p=1000005 rejected",
                      raisesLogicError (fn () => GF1000005Bad.fromInt (IntInf.fromInt 2)))
      val () = check ("strong pseudoprime 341550071728321 rejected",
                      raisesLogicError (fn () => GFStrongPseudoBad.fromInt (IntInf.fromInt 2)))
    in
      ()
    end

  (* ---- 2. Monomial Orders, Ring Validation & Sparse Polynomial Arithmetic ---- *)

  fun testMonomialOrdersAndPolyArithmetic () =
    let
      (* Validation errors *)
      val () = check ("empty var name raises",
                      raisesLogicError (fn () => RatGroebner.zeroPoly (mkRing ([""], RatGroebner.Lex))))
      val () = check ("duplicate var names raises",
                      raisesLogicError (fn () => RatGroebner.zeroPoly (mkRing (["x", "y", "x"], RatGroebner.Lex))))
      val () = check ("Block negative k raises",
                      raisesLogicError (fn () =>
                        RatGroebner.zeroPoly (mkRing (["x", "y"], RatGroebner.Block (~1, RatGroebner.Lex, RatGroebner.Lex)))))
      val () = check ("Block k > n raises",
                      raisesLogicError (fn () =>
                        RatGroebner.zeroPoly (mkRing (["x", "y"], RatGroebner.Block (3, RatGroebner.Lex, RatGroebner.Lex)))))
      val () = check ("Weighted length mismatch raises",
                      raisesLogicError (fn () =>
                        RatGroebner.zeroPoly (mkRing (["x", "y"], RatGroebner.Weighted (mkMono [1, 2, 3], RatGroebner.Lex)))))
      val () = check ("Weighted zero weight raises",
                      raisesLogicError (fn () =>
                        RatGroebner.zeroPoly (mkRing (["x", "y"], RatGroebner.Weighted (mkMono [1, 0], RatGroebner.Lex)))))
      val () = check ("Weighted negative weight raises",
                      raisesLogicError (fn () =>
                        RatGroebner.zeroPoly (mkRing (["x", "y"], RatGroebner.Weighted (mkMono [1, ~2], RatGroebner.Lex)))))

      val rLex = mkRing (["x", "y", "z"], RatGroebner.Lex)
      val rGrLex = mkRing (["x", "y", "z"], RatGroebner.GrLex)
      val rGrevLex = mkRing (["x", "y", "z"], RatGroebner.GrevLex)
      val rBlock = mkRing (["x", "y", "z"], RatGroebner.Block (1, RatGroebner.Lex, RatGroebner.GrevLex))
      val rWeighted = mkRing (["x", "y", "z"], RatGroebner.Weighted (mkMono [3, 2, 1], RatGroebner.Lex))

      val () = check ("varPoly negative idx raises",
                      raisesLogicError (fn () => RatGroebner.varPoly (rLex, ~1)))
      val () = check ("varPoly idx >= n raises",
                      raisesLogicError (fn () => RatGroebner.varPoly (rLex, 3)))
      val () = check ("fromTerms negative exponent raises",
                      raisesLogicError (fn () => RatGroebner.fromTerms (rLex, [(RatField.one, mkMono [1, ~1, 0])])))
      val () = check ("fromTerms wrong mono length raises",
                      raisesLogicError (fn () => RatGroebner.fromTerms (rLex, [(RatField.one, mkMono [1, 0])])))

      (* Compare all 5 monomial orders on canonical term sorting! *)
      val sampleTerms = [
        (ratI 1, mkMono [0, 0, 2]),   (* z^2 *)
        (ratI 1, mkMono [1, 2, 0]),   (* x*y^2 *)
        (ratI 1, mkMono [2, 0, 1]),   (* x^2*z *)
        (ratI 1, mkMono [0, 3, 0]),   (* y^3 *)
        (ratI 1, mkMono [3, 0, 0])    (* x^3 *)
      ]
      val pLex = RatGroebner.fromTerms (rLex, sampleTerms)
      val pGrLex = RatGroebner.fromTerms (rGrLex, sampleTerms)
      val pGrevLex = RatGroebner.fromTerms (rGrevLex, sampleTerms)

      val () = check ("Lex order: x^3 + x^2*z + x*y^2 + y^3 + z^2",
                      RatGroebner.formatPoly pLex = "x^3 + x^2*z + x*y^2 + y^3 + z^2")
      val () = check ("GrLex order: x^3 + x^2*z + x*y^2 + y^3 + z^2",
                      RatGroebner.formatPoly pGrLex = "x^3 + x^2*z + x*y^2 + y^3 + z^2")
      (* Crucial GrevLex check: x*y^2 > y^3 > x^2*z because rightmost z exponent is 0 vs 1! *)
      val () = check ("GrevLex order: x^3 + x*y^2 + y^3 + x^2*z + z^2",
                      RatGroebner.formatPoly pGrevLex = "x^3 + x*y^2 + y^3 + x^2*z + z^2")

      (* Block (1, Lex, GrevLex): any term with x > any term with only y, z *)
      val pBlock = RatGroebner.fromTerms (rBlock, [
        (ratI 1, mkMono [0, 5, 5]),
        (ratI 1, mkMono [1, 0, 0]),
        (ratI 1, mkMono [0, 2, 0]),
        (ratI 1, mkMono [0, 0, 2])
      ])
      val () = check ("Block order puts x before y^5*z^5",
                      RatGroebner.formatPoly pBlock = "x + y^5*z^5 + y^2 + z^2")

      (* Weighted [3, 2, 1] with Lex tie-break:
         y^2 (w=4) > x (w=3) > z^3 (w=3, Lex: x > z^3) > y (w=2) > z^2 (w=2, Lex: y > z^2) > z (w=1) *)
      val pWeighted = RatGroebner.fromTerms (rWeighted, [
        (ratI 1, mkMono [0, 0, 1]),
        (ratI 1, mkMono [0, 0, 2]),
        (ratI 1, mkMono [0, 1, 0]),
        (ratI 1, mkMono [0, 0, 3]),
        (ratI 1, mkMono [1, 0, 0]),
        (ratI 1, mkMono [0, 2, 0])
      ])
      val () = check ("Weighted [3,2,1] + Lex tie-break order",
                      RatGroebner.formatPoly pWeighted = "y^2 + x + z^3 + y + z^2 + z")

      (* Polynomial arithmetic, normalization, totalDegree, makeMonic, sPolynomial *)
      val z0 = RatGroebner.zeroPoly rLex
      val () = check ("isZeroPoly zero", RatGroebner.isZeroPoly z0)
      val () = check ("totalDegree zero = ~1", RatGroebner.totalDegree z0 = ~1)
      val () = check ("leadingTerm zero = NONE", not (Option.isSome (RatGroebner.leadingTerm z0)))
      val () = check ("makeMonic zero = zero", RatGroebner.isZeroPoly (RatGroebner.makeMonic z0))
      val () = check ("formatPoly zero = \"0\"", RatGroebner.formatPoly z0 = "0")

      (* totalDegree must scan all terms, not only LT: in Lex, x + y^5 has LT x but totalDegree 5 *)
      val pDegTest = RatGroebner.fromTerms (rLex, [(ratI 1, mkMono [1, 0, 0]), (ratI 1, mkMono [0, 5, 0])])
      val () = check ("totalDegree scans all terms in Lex (x + y^5 -> 5)",
                      RatGroebner.totalDegree pDegTest = 5)

      (* Term combining & cancellation in fromTerms *)
      val pComb = RatGroebner.fromTerms (rLex, [
        (ratI 2, mkMono [1, 0, 0]),
        (ratI (~2), mkMono [1, 0, 0]),
        (ratI 3, mkMono [0, 1, 0]),
        (ratI 0, mkMono [0, 0, 4]),
        (ratI (~1), mkMono [0, 1, 0])
      ])
      val () = check ("fromTerms combines and cancels terms",
                      RatGroebner.formatPoly pComb = "2*y")
      val () = check ("makeMonic 2*y = y",
                      RatGroebner.formatPoly (RatGroebner.makeMonic pComb) = "y")

      (* Ring mismatch detection *)
      val () = check ("equalPoly different rings = false",
                      not (RatGroebner.equalPoly (pLex, pGrevLex)))
      val () = check ("addPoly different rings raises",
                      raisesLogicError (fn () => RatGroebner.addPoly (pLex, pGrevLex)))
      val () = check ("mulPoly different rings raises",
                      raisesLogicError (fn () => RatGroebner.mulPoly (pLex, pGrevLex)))
      val () = check ("sPolynomial different rings raises",
                      raisesLogicError (fn () => RatGroebner.sPolynomial (pLex, pGrevLex)))

      (* Formatting doc example: x^2*y - 3*z + 1 *)
      val pFmt = RatGroebner.fromTerms (rLex, [
        (ratI 1, mkMono [2, 1, 0]),
        (ratI (~3), mkMono [0, 0, 1]),
        (ratI 1, mkMono [0, 0, 0])
      ])
      val () = check ("formatPoly matches doc example",
                      RatGroebner.formatPoly pFmt = "x^2*y - 3*z + 1")

      (* Distributive and associative polynomial ring identities *)
      val x = RatGroebner.varPoly (rGrevLex, 0)
      val y = RatGroebner.varPoly (rGrevLex, 1)
      val z = RatGroebner.varPoly (rGrevLex, 2)
      val oneP = RatGroebner.constPoly (rGrevLex, RatField.one)
      val f1 = RatGroebner.addPoly (RatGroebner.mulPoly (x, y), RatGroebner.scalePoly (rat (~1, 2), z))
      val f2 = RatGroebner.subPoly (RatGroebner.mulPoly (x, x), oneP)
      val f3 = RatGroebner.addPoly (y, RatGroebner.scalePoly (ratI 3, z))
      val () = check ("poly distributivity",
                      RatGroebner.equalPoly
                        (RatGroebner.mulPoly (f1, RatGroebner.addPoly (f2, f3)),
                         RatGroebner.addPoly (RatGroebner.mulPoly (f1, f2),
                                              RatGroebner.mulPoly (f1, f3))))
      val () = check ("poly associativity",
                      RatGroebner.equalPoly
                        (RatGroebner.mulPoly (RatGroebner.mulPoly (f1, f2), f3),
                         RatGroebner.mulPoly (f1, RatGroebner.mulPoly (f2, f3))))
      val () = check ("poly sub + add round-trip",
                      RatGroebner.equalPoly
                        (RatGroebner.addPoly (RatGroebner.subPoly (f1, f2), f2), f1))

      (* S-polynomial check: S(2*x^2*y - y^3, 3*x*y^2 - x) = -1/2*y^4 + 1/3*x^2 *)
      val rXY = mkRing (["x", "y"], RatGroebner.GrevLex)
      val spF = RatGroebner.fromTerms (rXY, [(ratI 2, mkMono [2, 1]), (ratI (~1), mkMono [0, 3])])
      val spG = RatGroebner.fromTerms (rXY, [(ratI 3, mkMono [1, 2]), (ratI (~1), mkMono [1, 0])])
      val spExp = RatGroebner.fromTerms (rXY, [(rat (~1, 2), mkMono [0, 4]), (rat (1, 3), mkMono [2, 0])])
      val () = check ("S-polynomial exact value",
                      RatGroebner.equalPoly (RatGroebner.sPolynomial (spF, spG), spExp))
      val () = check ("sPolynomial zero raises",
                      raisesLogicError (fn () => RatGroebner.sPolynomial (spF, RatGroebner.zeroPoly rXY)))
    in
      ()
    end

  (* ---- 3. Multivariate Division & Cofactor Certificates ---- *)

  fun testDivmodAndCofactorCerts () =
    let
      val r = mkRing (["x", "y"], RatGroebner.Lex)
      (* Cox-Little-O'Shea Ch. 2 sec 3 Ex 1 & 2:
         f = x^2*y + x*y^2 + y^2, g1 = x*y - 1, g2 = y^2 - 1 *)
      val f = RatGroebner.fromTerms (r, [(ratI 1, mkMono [2, 1]), (ratI 1, mkMono [1, 2]), (ratI 1, mkMono [0, 2])])
      val g1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1]), (ratI (~1), mkMono [0, 0])])
      val g2 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])])

      val cert1 = RatGroebner.divmodWithCofactors (f, [g1, g2])
      val expRem1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 0]), (ratI 1, mkMono [0, 1]), (ratI 1, mkMono [0, 0])])
      val () = check ("divmod [g1, g2] cert valid", RatGroebner.verifyCofactorCert cert1)
      val () = check ("divmod [g1, g2] remainder = x + y + 1",
                      RatGroebner.equalPoly (#remainder cert1, expRem1))

      val cert2 = RatGroebner.divmodWithCofactors (f, [g2, g1])
      val expRem2 = RatGroebner.fromTerms (r, [(ratI 2, mkMono [1, 0]), (ratI 1, mkMono [0, 0])])
      val () = check ("divmod [g2, g1] cert valid", RatGroebner.verifyCofactorCert cert2)
      val () = check ("divmod [g2, g1] remainder = 2*x + 1",
                      RatGroebner.equalPoly (#remainder cert2, expRem2))

      (* Edge cases: empty divisors, zero divisor in list, zero dividend *)
      val certEmpty = RatGroebner.divmodWithCofactors (f, [])
      val () = check ("divmod [] cert valid", RatGroebner.verifyCofactorCert certEmpty)
      val () = check ("divmod [] rem = f", RatGroebner.equalPoly (#remainder certEmpty, f))

      val certWithZero = RatGroebner.divmodWithCofactors (f, [RatGroebner.zeroPoly r, g1, RatGroebner.zeroPoly r, g2])
      val () = check ("divmod with zero divisors cert valid", RatGroebner.verifyCofactorCert certWithZero)
      val () = check ("divmod with zero divisors preserves rem",
                      RatGroebner.equalPoly (#remainder certWithZero, expRem1))

      val certZeroF = RatGroebner.divmodWithCofactors (RatGroebner.zeroPoly r, [g1, g2])
      val () = check ("divmod zero dividend cert valid", RatGroebner.verifyCofactorCert certZeroF)
      val () = check ("divmod zero dividend rem = 0", RatGroebner.isZeroPoly (#remainder certZeroF))

      (* Negative verifyCofactorCert checks *)
      val badRemCert = {
        dividend = #dividend cert1,
        divisors = #divisors cert1,
        quotients = #quotients cert1,
        remainder = RatGroebner.zeroPoly r
      }
      val () = check ("verifyCofactorCert rejects wrong remainder",
                      not (RatGroebner.verifyCofactorCert badRemCert))

      val badLenCert = {
        dividend = #dividend cert1,
        divisors = #divisors cert1,
        quotients = [RatGroebner.zeroPoly r],
        remainder = #remainder cert1
      }
      val () = check ("verifyCofactorCert rejects length mismatch",
                      not (RatGroebner.verifyCofactorCert badLenCert))

      val rOther = mkRing (["x", "y"], RatGroebner.GrevLex)
      val badRingCert = {
        dividend = #dividend cert1,
        divisors = #divisors cert1,
        quotients = #quotients cert1,
        remainder = RatGroebner.zeroPoly rOther
      }
      val () = check ("verifyCofactorCert rejects ring mismatch",
                      not (RatGroebner.verifyCofactorCert badRingCert))
    in
      ()
    end

  (* ---- 4. Classic Buchberger Benchmarks Cross-Verified Against SymPy 1.12 ---- *)

  fun testClassicGroebnerBenchmarks () =
    let
      val bdg = RatGroebner.defaultBudget

      (* 4a. Twisted cubic <y - x^2, z - x^3> in Lex, GrLex, GrevLex *)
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
        case RatGroebner.groebnerBasis bdg (rTcLex, tcLexGens) of
          RatGroebner.BasisBudgetExhausted _ => check ("twisted cubic Lex completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              (* SymPy 1.12: [x**2 - y, x*y - z, x*z - y**2, y**3 - z**2] *)
              val expected = [
                RatGroebner.fromTerms (rTcLex, [(ratI 1, mkMono [2, 0, 0]), (ratI (~1), mkMono [0, 1, 0])]),
                RatGroebner.fromTerms (rTcLex, [(ratI 1, mkMono [1, 1, 0]), (ratI (~1), mkMono [0, 0, 1])]),
                RatGroebner.fromTerms (rTcLex, [(ratI 1, mkMono [1, 0, 1]), (ratI (~1), mkMono [0, 2, 0])]),
                RatGroebner.fromTerms (rTcLex, [(ratI 1, mkMono [0, 3, 0]), (ratI (~1), mkMono [0, 0, 2])])
              ]
            in
              check ("twisted cubic Lex exact SymPy match", eqRatPolyList (basis, expected));
              check ("twisted cubic Lex reduced GB invariants", verifyReducedRatBasis basis)
            end

      val (rTcGrLex, tcGrLexGens) = makeTwistedCubic RatGroebner.GrLex
      val () =
        case RatGroebner.groebnerBasis bdg (rTcGrLex, tcGrLexGens) of
          RatGroebner.BasisBudgetExhausted _ => check ("twisted cubic GrLex completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              (* SymPy 1.12: [y**3 - z**2, x**2 - y, x*y - z, x*z - y**2] *)
              val expected = [
                RatGroebner.fromTerms (rTcGrLex, [(ratI 1, mkMono [0, 3, 0]), (ratI (~1), mkMono [0, 0, 2])]),
                RatGroebner.fromTerms (rTcGrLex, [(ratI 1, mkMono [2, 0, 0]), (ratI (~1), mkMono [0, 1, 0])]),
                RatGroebner.fromTerms (rTcGrLex, [(ratI 1, mkMono [1, 1, 0]), (ratI (~1), mkMono [0, 0, 1])]),
                RatGroebner.fromTerms (rTcGrLex, [(ratI 1, mkMono [1, 0, 1]), (ratI (~1), mkMono [0, 2, 0])])
              ]
            in
              check ("twisted cubic GrLex exact SymPy match", eqRatPolyList (basis, expected));
              check ("twisted cubic GrLex reduced GB invariants", verifyReducedRatBasis basis)
            end

      val (rTcGrev, tcGrevGens) = makeTwistedCubic RatGroebner.GrevLex
      val () =
        case RatGroebner.groebnerBasis bdg (rTcGrev, tcGrevGens) of
          RatGroebner.BasisBudgetExhausted _ => check ("twisted cubic GrevLex completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              (* SymPy 1.12: [x**2 - y, x*y - z, y**2 - x*z] *)
              val expected = [
                RatGroebner.fromTerms (rTcGrev, [(ratI 1, mkMono [2, 0, 0]), (ratI (~1), mkMono [0, 1, 0])]),
                RatGroebner.fromTerms (rTcGrev, [(ratI 1, mkMono [1, 1, 0]), (ratI (~1), mkMono [0, 0, 1])]),
                RatGroebner.fromTerms (rTcGrev, [(ratI 1, mkMono [0, 2, 0]), (ratI (~1), mkMono [1, 0, 1])])
              ]
            in
              check ("twisted cubic GrevLex exact SymPy match", eqRatPolyList (basis, expected));
              check ("twisted cubic GrevLex reduced GB invariants", verifyReducedRatBasis basis)
            end

      (* 4b. Circle-hyperbola <x^2 + y^2 - 1, x*y - 1/2> in Lex & GrevLex *)
      val rChLex = mkRing (["x", "y"], RatGroebner.Lex)
      val chLexGens = [
        RatGroebner.fromTerms (rChLex, [(ratI 1, mkMono [2, 0]), (ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])]),
        RatGroebner.fromTerms (rChLex, [(ratI 1, mkMono [1, 1]), (rat (~1, 2), mkMono [0, 0])])
      ]
      val () =
        case RatGroebner.groebnerBasis bdg (rChLex, chLexGens) of
          RatGroebner.BasisBudgetExhausted _ => check ("circle-hyperbola Lex completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              (* SymPy 1.12: [x + 2*y**3 - 2*y, y**4 - y**2 + 1/4] *)
              val expected = [
                RatGroebner.fromTerms (rChLex, [(ratI 1, mkMono [1, 0]), (ratI 2, mkMono [0, 3]), (ratI (~2), mkMono [0, 1])]),
                RatGroebner.fromTerms (rChLex, [(ratI 1, mkMono [0, 4]), (ratI (~1), mkMono [0, 2]), (rat (1, 4), mkMono [0, 0])])
              ]
            in
              check ("circle-hyperbola Lex exact SymPy match", eqRatPolyList (basis, expected));
              check ("circle-hyperbola Lex reduced GB invariants", verifyReducedRatBasis basis)
            end

      val rChGrev = mkRing (["x", "y"], RatGroebner.GrevLex)
      val chGrevGens = [
        RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [2, 0]), (ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])]),
        RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [1, 1]), (rat (~1, 2), mkMono [0, 0])])
      ]
      val () =
        case RatGroebner.groebnerBasis bdg (rChGrev, chGrevGens) of
          RatGroebner.BasisBudgetExhausted _ => check ("circle-hyperbola GrevLex completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            let
              (* SymPy 1.12: [y**3 + x/2 - y, x**2 + y**2 - 1, x*y - 1/2] *)
              val expected = [
                RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [0, 3]), (rat (1, 2), mkMono [1, 0]), (ratI (~1), mkMono [0, 1])]),
                RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [2, 0]), (ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])]),
                RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [1, 1]), (rat (~1, 2), mkMono [0, 0])])
              ]
            in
              check ("circle-hyperbola GrevLex exact SymPy match", eqRatPolyList (basis, expected));
              check ("circle-hyperbola GrevLex reduced GB invariants", verifyReducedRatBasis basis)
            end

      (* 4c. Katsura-3 over Q in GrevLex *)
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
        case RatGroebner.groebnerBasis bdg (rK3, k3Gens) of
          RatGroebner.BasisBudgetExhausted _ => check ("Katsura-3 GrevLex completed", false)
        | RatGroebner.ReducedBasis {basis, criteriaSkipped, ...} =>
            let
              (* SymPy 1.12 exact fractions:
                 [z^3 - 79/210*z^2 + 1/30*y + 1/70*z,
                  y^2 - 3/5*z^2 - 1/5*y + 1/5*z,
                  y*z + 6/5*z^2 - 1/10*y - 2/5*z,
                  x + 2*y + 2*z - 1] *)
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
              check ("Katsura-3 GrevLex reduced GB invariants", verifyReducedRatBasis basis);
              check ("Katsura-3 Gebauer-Moeller skipped > 0", criteriaSkipped > 0)
            end

      (* 4d. Cyclic-3 over Q, GF(5), GF(17) *)
      val rC3G = mkRing (["x", "y", "z"], RatGroebner.GrevLex)
      val c3GensQ = [
        RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [1, 0, 0]), (ratI 1, mkMono [0, 1, 0]), (ratI 1, mkMono [0, 0, 1])]),
        RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [1, 1, 0]), (ratI 1, mkMono [0, 1, 1]), (ratI 1, mkMono [1, 0, 1])]),
        RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [1, 1, 1]), (ratI (~1), mkMono [0, 0, 0])])
      ]
      val () =
        case RatGroebner.groebnerBasis bdg (rC3G, c3GensQ) of
          RatGroebner.BasisBudgetExhausted _ => check ("Cyclic-3 Q GrevLex completed", false)
        | RatGroebner.ReducedBasis {basis, criteriaSkipped, ...} =>
            let
              val expected = [
                RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [0, 0, 3]), (ratI (~1), mkMono [0, 0, 0])]),
                RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [0, 2, 0]), (ratI 1, mkMono [0, 1, 1]), (ratI 1, mkMono [0, 0, 2])]),
                RatGroebner.fromTerms (rC3G, [(ratI 1, mkMono [1, 0, 0]), (ratI 1, mkMono [0, 1, 0]), (ratI 1, mkMono [0, 0, 1])])
              ]
            in
              check ("Cyclic-3 Q GrevLex exact SymPy match", eqRatPolyList (basis, expected));
              check ("Cyclic-3 Q GrevLex reduced GB invariants", verifyReducedRatBasis basis);
              check ("Cyclic-3 Q criteriaSkipped > 0", criteriaSkipped > 0)
            end

      val rC3G5 : G5.ring = {vars = Vector.fromList ["x", "y", "z"], order = G5.GrevLex}
      val f5 = fn k => GF5.fromInt (IntInf.fromInt k)
      val c3Gens5 = [
        G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 0, 0]), (f5 1, mkMono [0, 1, 0]), (f5 1, mkMono [0, 0, 1])]),
        G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 1, 0]), (f5 1, mkMono [0, 1, 1]), (f5 1, mkMono [1, 0, 1])]),
        G5.fromTerms (rC3G5, [(f5 1, mkMono [1, 1, 1]), (f5 (~1), mkMono [0, 0, 0])])
      ]
      val () =
        case G5.groebnerBasis G5.defaultBudget (rC3G5, c3Gens5) of
          G5.BasisBudgetExhausted _ => check ("Cyclic-3 GF(5) completed", false)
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

      val rC3L17 : G17.ring = {vars = Vector.fromList ["x", "y", "z"], order = G17.Lex}
      val f17 = fn k => GF17.fromInt (IntInf.fromInt k)
      val c3Gens17 = [
        G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 0, 0]), (f17 1, mkMono [0, 1, 0]), (f17 1, mkMono [0, 0, 1])]),
        G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 1, 0]), (f17 1, mkMono [0, 1, 1]), (f17 1, mkMono [1, 0, 1])]),
        G17.fromTerms (rC3L17, [(f17 1, mkMono [1, 1, 1]), (f17 (~1), mkMono [0, 0, 0])])
      ]
      val () =
        case G17.groebnerBasis G17.defaultBudget (rC3L17, c3Gens17) of
          G17.BasisBudgetExhausted _ => check ("Cyclic-3 GF(17) Lex completed", false)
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

      (* 4e. Cyclic-4 over Q and GF(101) in GrevLex (7-polynomial SymPy 1.12 ground truth!) *)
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
        case RatGroebner.groebnerBasis bdg (rC4Q, c4GensQ) of
          RatGroebner.BasisBudgetExhausted _ => check ("Cyclic-4 Q GrevLex completed", false)
        | RatGroebner.ReducedBasis {basis, criteriaSkipped, ...} =>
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
              check ("Cyclic-4 Q GrevLex reduced GB invariants", verifyReducedRatBasis basis);
              check ("Cyclic-4 Q Gebauer-Moeller criteriaSkipped > 0", criteriaSkipped > 0)
            end

      val rC4G101 : G101.ring = {vars = Vector.fromList ["x", "y", "z", "w"], order = G101.GrevLex}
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
        case G101.groebnerBasis G101.defaultBudget (rC4G101, c4Gens101) of
          G101.BasisBudgetExhausted _ => check ("Cyclic-4 GF(101) completed", false)
        | G101.ReducedBasis {basis, criteriaSkipped, ...} =>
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
              check ("Cyclic-4 GF(101) criteriaSkipped > 0", criteriaSkipped > 0)
            end

      (* 4f. Weighted & Block order reduced GBs *)
      val rW = mkRing (["x", "y", "z"], RatGroebner.Weighted (mkMono [1, 2, 3], RatGroebner.Lex))
      val wGens = [
        RatGroebner.fromTerms (rW, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])]),
        RatGroebner.fromTerms (rW, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [3, 0, 0])])
      ]
      val () =
        case RatGroebner.groebnerBasis bdg (rW, wGens) of
          RatGroebner.BasisBudgetExhausted _ => check ("Weighted [1,2,3] twisted cubic completed", false)
        | RatGroebner.ReducedBasis {basis, ...} =>
            (* With weights w(x)=1, w(y)=2, w(z)=3, y - x^2 has both terms weight 2 (Lex: x^2 > y),
               and z - x^3 has both terms weight 3 (Lex: x^3 > z). *)
            check ("Weighted [1,2,3] reduced GB invariants", verifyReducedRatBasis basis)

      (* Weighted [1, 3, 5] + Lex on twisted cubic: LM(y - x^2)=y, LM(z - x^3)=z (coprime!),
         so Product Criterion skips the pair and reduced GB has just 2 elements [z - x^3, y - x^2]. *)
      val rW2 = mkRing (["x", "y", "z"], RatGroebner.Weighted (mkMono [1, 3, 5], RatGroebner.Lex))
      val w2G1 = RatGroebner.fromTerms (rW2, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])])
      val w2G2 = RatGroebner.fromTerms (rW2, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [3, 0, 0])])
      val () =
        case RatGroebner.groebnerBasis bdg (rW2, [w2G1, w2G2]) of
          RatGroebner.BasisBudgetExhausted _ => check ("Weighted [1,3,5] twisted cubic completed", false)
        | RatGroebner.ReducedBasis {basis, sPolysReduced, criteriaSkipped} =>
            (check ("Weighted [1,3,5] exact 2-poly reduced GB [z-x^3, y-x^2]",
                    eqRatPolyList (basis, [w2G2, w2G1]));
             check ("Weighted [1,3,5] Product criterion skips pair",
                    sPolysReduced = 0 andalso criteriaSkipped = 1);
             check ("Weighted [1,3,5] reduced GB invariants", verifyReducedRatBasis basis))

      (* 4g. Zero ideal and unit ideal *)
      val () =
        case RatGroebner.groebnerBasis bdg (rTcGrev, []) of
          RatGroebner.ReducedBasis {basis = [], ...} => check ("zero ideal [] -> []", true)
        | _ => check ("zero ideal [] -> []", false)
      val () =
        case RatGroebner.groebnerBasis bdg (rTcGrev, [RatGroebner.zeroPoly rTcGrev]) of
          RatGroebner.ReducedBasis {basis = [], ...} => check ("zero ideal [0] -> []", true)
        | _ => check ("zero ideal [0] -> []", false)
      val xP = RatGroebner.varPoly (rTcGrev, 0)
      val oneP = RatGroebner.constPoly (rTcGrev, RatField.one)
      val () =
        case RatGroebner.groebnerBasis bdg (rTcGrev, [xP, RatGroebner.addPoly (xP, oneP)]) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            check ("unit ideal <x, x+1> -> [1]", RatGroebner.equalPoly (b, oneP))
        | _ => check ("unit ideal <x, x+1> -> [1]", false)
    in
      ()
    end

  (* ---- 5. Certified Ideal Operations ---- *)

  fun testCertifiedIdealOperations () =
    let
      val bdg = RatGroebner.defaultBudget

      (* 5a. idealMembership with cofactor certificates over ORIGINAL generators *)
      val r = mkRing (["x", "y", "z"], RatGroebner.GrevLex)
      val g1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])])
      val g2 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [3, 0, 0])])
      val origGens = [g1, g2]

      (* y^3 - z^2 in <y - x^2, z - x^3> *)
      val fIn1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 3, 0]), (ratI (~1), mkMono [0, 0, 2])])
      val () =
        case RatGroebner.idealMembership bdg (r, origGens, fIn1) of
          (true, SOME cert) =>
            (check ("y^3 - z^2 cert verified over original gens", RatGroebner.verifyCofactorCert cert);
             check ("y^3 - z^2 cert divisors = origGens", eqRatPolyList (#divisors cert, origGens));
             check ("y^3 - z^2 cert remainder = 0", RatGroebner.isZeroPoly (#remainder cert)))
        | _ => check ("y^3 - z^2 membership expected (true, SOME cert)", false)

      (* x*z - y^2 in <y - x^2, z - x^3> *)
      val fIn2 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 0, 1]), (ratI (~1), mkMono [0, 2, 0])])
      val () =
        case RatGroebner.idealMembership bdg (r, origGens, fIn2) of
          (true, SOME cert) =>
            (check ("x*z - y^2 cert verified over original gens", RatGroebner.verifyCofactorCert cert);
             check ("x*z - y^2 cert remainder = 0", RatGroebner.isZeroPoly (#remainder cert)))
        | _ => check ("x*z - y^2 membership expected (true, SOME cert)", false)

      (* x*y + z NOT in <y - x^2, z - x^3> *)
      val fOut = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1, 0]), (ratI 1, mkMono [0, 0, 1])])
      val () =
        case RatGroebner.idealMembership bdg (r, origGens, fOut) of
          (false, SOME cert) =>
            (check ("x*y + z non-member cert verified over original gens", RatGroebner.verifyCofactorCert cert);
             check ("x*y + z non-member divisors = origGens", eqRatPolyList (#divisors cert, origGens));
             check ("x*y + z non-member remainder <> 0", not (RatGroebner.isZeroPoly (#remainder cert))))
        | _ => check ("x*y + z non-membership expected (false, SOME cert)", false)

      (* Cyclic-3 membership certificate over 3 original generators *)
      val c3Gens = [
        RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 0, 0]), (ratI 1, mkMono [0, 1, 0]), (ratI 1, mkMono [0, 0, 1])]),
        RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1, 0]), (ratI 1, mkMono [0, 1, 1]), (ratI 1, mkMono [1, 0, 1])]),
        RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1, 1]), (ratI (~1), mkMono [0, 0, 0])])
      ]
      val z3m1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 0, 3]), (ratI (~1), mkMono [0, 0, 0])])
      val () =
        case RatGroebner.idealMembership bdg (r, c3Gens, z3m1) of
          (true, SOME cert) =>
            (check ("Cyclic-3 z^3 - 1 cert valid", RatGroebner.verifyCofactorCert cert);
             check ("Cyclic-3 z^3 - 1 rem = 0", RatGroebner.isZeroPoly (#remainder cert));
             check ("Cyclic-3 z^3 - 1 3 quotients", List.length (#quotients cert) = 3))
        | _ => check ("Cyclic-3 z^3 - 1 membership expected", false)

      (* Generators containing zeros and unit ideal membership *)
      val gensWithZero = [RatGroebner.zeroPoly r, g1, RatGroebner.zeroPoly r, g2]
      val () =
        case RatGroebner.idealMembership bdg (r, gensWithZero, fIn1) of
          (true, SOME cert) =>
            (check ("membership with zero gens cert valid", RatGroebner.verifyCofactorCert cert);
             check ("membership with zero gens 4 quotients", List.length (#quotients cert) = 4))
        | _ => check ("membership with zero gens expected", false)

      val unitGens = [RatGroebner.varPoly (r, 0),
                      RatGroebner.addPoly (RatGroebner.varPoly (r, 0), RatGroebner.constPoly (r, RatField.one))]
      val () =
        case RatGroebner.idealMembership bdg (r, unitGens, fOut) of
          (true, SOME cert) =>
            (check ("unit ideal membership cert valid", RatGroebner.verifyCofactorCert cert);
             check ("unit ideal membership rem = 0", RatGroebner.isZeroPoly (#remainder cert)))
        | _ => check ("unit ideal membership expected", false)

      (* Zero poly & empty gens *)
      val () =
        case RatGroebner.idealMembership bdg (r, [], RatGroebner.zeroPoly r) of
          (true, SOME cert) => check ("0 in <> cert valid", RatGroebner.verifyCofactorCert cert)
        | _ => check ("0 in <> expected", false)
      val () =
        case RatGroebner.idealMembership bdg (r, [], fOut) of
          (false, SOME cert) =>
            check ("nonzero not in <> cert valid",
                   RatGroebner.verifyCofactorCert cert andalso not (RatGroebner.isZeroPoly (#remainder cert)))
        | _ => check ("nonzero not in <> expected", false)

      (* 5b. idealEqual *)
      val altTwisted = [
        RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [1, 1, 0])]),
        RatGroebner.fromTerms (r, [(ratI 1, mkMono [2, 0, 0]), (ratI (~1), mkMono [0, 1, 0])])
      ]
      val diffIdeal = [
        RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])]),
        RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [2, 0, 0])])
      ]
      val () = check ("idealEqual twisted cubic alt gens = SOME true",
                      RatGroebner.idealEqual bdg (r, origGens, altTwisted) = SOME true)
      val () = check ("idealEqual distinct ideals = SOME false",
                      RatGroebner.idealEqual bdg (r, origGens, diffIdeal) = SOME false)
      val () = check ("idealEqual [] vs [0] = SOME true",
                      RatGroebner.idealEqual bdg (r, [], [RatGroebner.zeroPoly r]) = SOME true)

      (* 5c. eliminationIdeal: implicitization of twisted cubic (t, t^2, t^3) *)
      val rTxyz = mkRing (["t", "x", "y", "z"], RatGroebner.GrevLex)
      val tcParam = [
        RatGroebner.fromTerms (rTxyz, [(ratI 1, mkMono [0, 1, 0, 0]), (ratI (~1), mkMono [1, 0, 0, 0])]),
        RatGroebner.fromTerms (rTxyz, [(ratI 1, mkMono [0, 0, 1, 0]), (ratI (~1), mkMono [2, 0, 0, 0])]),
        RatGroebner.fromTerms (rTxyz, [(ratI 1, mkMono [0, 0, 0, 1]), (ratI (~1), mkMono [3, 0, 0, 0])])
      ]
      val () =
        case RatGroebner.eliminationIdeal bdg (rTxyz, 1, tcParam) of
          RatGroebner.BasisBudgetExhausted _ => check ("twisted cubic implicitization completed", false)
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

      (* Twisted cubic implicitization with Lex target ring produces the 4-poly Lex reduced GB *)
      val rTxyzLex = mkRing (["t", "x", "y", "z"], RatGroebner.Lex)
      val tcParamLex = [
        RatGroebner.fromTerms (rTxyzLex, [(ratI 1, mkMono [0, 1, 0, 0]), (ratI (~1), mkMono [1, 0, 0, 0])]),
        RatGroebner.fromTerms (rTxyzLex, [(ratI 1, mkMono [0, 0, 1, 0]), (ratI (~1), mkMono [2, 0, 0, 0])]),
        RatGroebner.fromTerms (rTxyzLex, [(ratI 1, mkMono [0, 0, 0, 1]), (ratI (~1), mkMono [3, 0, 0, 0])])
      ]
      val () =
        case RatGroebner.eliminationIdeal bdg (rTxyzLex, 1, tcParamLex) of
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

      (* eliminationIdeal boundary k=0 and k=n *)
      val () =
        case RatGroebner.eliminationIdeal bdg (r, 0, origGens) of
          RatGroebner.ReducedBasis {basis = b0, ...} =>
            (case RatGroebner.groebnerBasis bdg (r, origGens) of
               RatGroebner.ReducedBasis {basis = bFull, ...} =>
                 check ("eliminationIdeal k=0 equals groebnerBasis", eqRatPolyList (b0, bFull))
             | _ => check ("groebnerBasis for k=0 compare", false))
        | _ => check ("eliminationIdeal k=0 completed", false)
      val () =
        case RatGroebner.eliminationIdeal bdg (r, 3, origGens) of
          RatGroebner.ReducedBasis {basis = [], ...} =>
            check ("eliminationIdeal k=n proper ideal -> []", true)
        | _ => check ("eliminationIdeal k=n proper ideal -> []", false)
      val () =
        case RatGroebner.eliminationIdeal bdg (r, 3, unitGens) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            check ("eliminationIdeal k=n unit ideal -> [1]",
                   RatGroebner.equalPoly (b, RatGroebner.constPoly (r, RatField.one)))
        | _ => check ("eliminationIdeal k=n unit ideal -> [1]", false)

      (* Rational parameterization of circle: x*(1+t^2) - (1-t^2), y*(1+t^2) - 2*t -> x^2 + y^2 - 1 *)
      val rTxy = mkRing (["t", "x", "y"], RatGroebner.Lex)
      val circleParam = [
        RatGroebner.fromTerms (rTxy, [(ratI 1, mkMono [2, 1, 0]), (ratI 1, mkMono [0, 1, 0]),
                                      (ratI 1, mkMono [2, 0, 0]), (ratI (~1), mkMono [0, 0, 0])]),
        RatGroebner.fromTerms (rTxy, [(ratI 1, mkMono [2, 0, 1]), (ratI 1, mkMono [0, 0, 1]),
                                      (ratI (~2), mkMono [1, 0, 0])])
      ]
      val () =
        case RatGroebner.eliminationIdeal bdg (rTxy, 1, circleParam) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            let
              val circleEq = RatGroebner.fromTerms (rTxy, [(ratI 1, mkMono [0, 2, 0]), (ratI 1, mkMono [0, 0, 2]),
                                                           (ratI (~1), mkMono [0, 0, 0])])
            in
              check ("circle implicitization -> x^2 + y^2 - 1", RatGroebner.equalPoly (b, circleEq))
            end
        | _ => check ("circle implicitization -> single poly", false)

      (* Whitney umbrella: (x - u*v, y - u, z - v^2) eliminate u, v (k=2) -> x^2 - y^2*z *)
      val rUvw = mkRing (["u", "v", "x", "y", "z"], RatGroebner.GrevLex)
      val whitney = [
        RatGroebner.fromTerms (rUvw, [(ratI 1, mkMono [0, 0, 1, 0, 0]), (ratI (~1), mkMono [1, 1, 0, 0, 0])]),
        RatGroebner.fromTerms (rUvw, [(ratI 1, mkMono [0, 0, 0, 1, 0]), (ratI (~1), mkMono [1, 0, 0, 0, 0])]),
        RatGroebner.fromTerms (rUvw, [(ratI 1, mkMono [0, 0, 0, 0, 1]), (ratI (~1), mkMono [0, 2, 0, 0, 0])])
      ]
      val () =
        case RatGroebner.eliminationIdeal bdg (rUvw, 2, whitney) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            let
              (* Under GrevLex: y^2*z (deg 3) > x^2 (deg 2), so monic is y^2*z - x^2 *)
              val expW = RatGroebner.fromTerms (rUvw, [(ratI 1, mkMono [0, 0, 0, 2, 1]), (ratI (~1), mkMono [0, 0, 2, 0, 0])])
            in
              check ("Whitney umbrella elim k=2 -> y^2*z - x^2", RatGroebner.equalPoly (b, expW))
            end
        | _ => check ("Whitney umbrella elim k=2 expected 1 poly", false)

      val () = check ("eliminationIdeal k < 0 raises",
                      raisesLogicError (fn () => RatGroebner.eliminationIdeal bdg (rTxy, ~1, circleParam)))
      val () = check ("eliminationIdeal k > n raises",
                      raisesLogicError (fn () => RatGroebner.eliminationIdeal bdg (rTxy, 4, circleParam)))

      (* 5d. idealIntersection *)
      val rXY = mkRing (["x", "y"], RatGroebner.GrevLex)
      val xP = RatGroebner.varPoly (rXY, 0)
      val yP = RatGroebner.varPoly (rXY, 1)
      val x2 = RatGroebner.mulPoly (xP, xP)
      val y2 = RatGroebner.mulPoly (yP, yP)
      val xy = RatGroebner.mulPoly (xP, yP)

      val () =
        case RatGroebner.idealIntersection bdg (rXY, [x2, yP], [xP, y2]) of
          RatGroebner.ReducedBasis {basis, ...} =>
            check ("<x^2, y> cap <x, y^2> = [x^2, x*y, y^2]", eqRatPolyList (basis, [x2, xy, y2]))
        | _ => check ("<x^2, y> cap <x, y^2> completed", false)

      (* Intersection of two point ideals <x-1, y-2> cap <x-3, y-4> *)
      val pt1 = [
        RatGroebner.fromTerms (rXY, [(ratI 1, mkMono [1, 0]), (ratI (~1), mkMono [0, 0])]),
        RatGroebner.fromTerms (rXY, [(ratI 1, mkMono [0, 1]), (ratI (~2), mkMono [0, 0])])
      ]
      val pt2 = [
        RatGroebner.fromTerms (rXY, [(ratI 1, mkMono [1, 0]), (ratI (~3), mkMono [0, 0])]),
        RatGroebner.fromTerms (rXY, [(ratI 1, mkMono [0, 1]), (ratI (~4), mkMono [0, 0])])
      ]
      val () =
        case RatGroebner.idealIntersection bdg (rXY, pt1, pt2) of
          RatGroebner.ReducedBasis {basis, ...} =>
            let
              (* SymPy 1.12 GrevLex: [y^2 - 6*y + 8, x - y + 1] *)
              val exp = [
                RatGroebner.fromTerms (rXY, [(ratI 1, mkMono [0, 2]), (ratI (~6), mkMono [0, 1]), (ratI 8, mkMono [0, 0])]),
                RatGroebner.fromTerms (rXY, [(ratI 1, mkMono [1, 0]), (ratI (~1), mkMono [0, 1]), (ratI 1, mkMono [0, 0])])
              ]
            in
              check ("two-point intersection GrevLex exact SymPy match", eqRatPolyList (basis, exp))
            end
        | _ => check ("two-point intersection completed", false)

      (* Two-point intersection in Lex target ring *)
      val rXYLex = mkRing (["x", "y"], RatGroebner.Lex)
      val pt1Lex = [
        RatGroebner.fromTerms (rXYLex, [(ratI 1, mkMono [1, 0]), (ratI (~1), mkMono [0, 0])]),
        RatGroebner.fromTerms (rXYLex, [(ratI 1, mkMono [0, 1]), (ratI (~2), mkMono [0, 0])])
      ]
      val pt2Lex = [
        RatGroebner.fromTerms (rXYLex, [(ratI 1, mkMono [1, 0]), (ratI (~3), mkMono [0, 0])]),
        RatGroebner.fromTerms (rXYLex, [(ratI 1, mkMono [0, 1]), (ratI (~4), mkMono [0, 0])])
      ]
      val () =
        case RatGroebner.idealIntersection bdg (rXYLex, pt1Lex, pt2Lex) of
          RatGroebner.ReducedBasis {basis, ...} =>
            let
              (* SymPy 1.12 Lex: [x - y + 1, y^2 - 6*y + 8] *)
              val expLex = [
                RatGroebner.fromTerms (rXYLex, [(ratI 1, mkMono [1, 0]), (ratI (~1), mkMono [0, 1]), (ratI 1, mkMono [0, 0])]),
                RatGroebner.fromTerms (rXYLex, [(ratI 1, mkMono [0, 2]), (ratI (~6), mkMono [0, 1]), (ratI 8, mkMono [0, 0])])
              ]
            in
              check ("two-point intersection Lex exact SymPy match", eqRatPolyList (basis, expLex))
            end
        | _ => check ("two-point intersection Lex completed", false)

      (* Fresh auxiliary variable collision check when ring already uses "_t" and "_rab" *)
      val rCollide = mkRing (["_t", "_rab"], RatGroebner.GrevLex)
      val cT = RatGroebner.varPoly (rCollide, 0)
      val cR = RatGroebner.varPoly (rCollide, 1)
      val () =
        case RatGroebner.idealIntersection bdg (rCollide, [cT], [cR]) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            check ("idealIntersection avoids _t collision",
                   RatGroebner.equalPoly (b, RatGroebner.mulPoly (cT, cR)))
        | _ => check ("idealIntersection avoids _t collision", false)
      val () = check ("radicalMembership avoids _rab collision",
                      RatGroebner.radicalMembership bdg
                        (rCollide, [RatGroebner.mulPoly (cR, cR)], cR) = SOME true)

      val () =
        case RatGroebner.idealIntersection bdg (rXY, [], pt1) of
          RatGroebner.ReducedBasis {basis = [], ...} => check ("zero cap I = []", true)
        | _ => check ("zero cap I = []", false)

      (* 5e. radicalMembership (Rabinowitsch's trick) *)
      val x3 = RatGroebner.fromTerms (rXY, [(ratI 1, mkMono [3, 0])])
      val () = check ("x in sqrt(<x^3>) = SOME true",
                      RatGroebner.radicalMembership bdg (rXY, [x3], xP) = SOME true)
      val () = check ("x not in <x^3>",
                      not (#1 (RatGroebner.idealMembership bdg (rXY, [x3], xP))))
      val () = check ("x + y in sqrt(<x^2, x*y, y^2>) = SOME true",
                      RatGroebner.radicalMembership bdg (rXY, [x2, xy, y2], RatGroebner.addPoly (xP, yP)) = SOME true)
      val () = check ("x + y not in <x^2, x*y, y^2>",
                      not (#1 (RatGroebner.idealMembership bdg (rXY, [x2, xy, y2], RatGroebner.addPoly (xP, yP)))))
      val () = check ("x*y in sqrt(<x^2*y^3, x^3*y^2>) = SOME true",
                      RatGroebner.radicalMembership bdg
                        (rXY,
                         [RatGroebner.fromTerms (rXY, [(ratI 1, mkMono [2, 3])]),
                          RatGroebner.fromTerms (rXY, [(ratI 1, mkMono [3, 2])])],
                         xy) = SOME true)
      val () = check ("x not in sqrt(<x*y, y^2>) = SOME false",
                      RatGroebner.radicalMembership bdg (rXY, [xy, y2], xP) = SOME false)
      val () = check ("0 in sqrt(I) = SOME true",
                      RatGroebner.radicalMembership bdg (rXY, [x3], RatGroebner.zeroPoly rXY) = SOME true)
      val () = check ("1 not in sqrt(<x, y>) = SOME false",
                      RatGroebner.radicalMembership bdg (rXY, [xP, yP], RatGroebner.constPoly (rXY, RatField.one)) = SOME false)
    in
      ()
    end

  (* ---- 6. Graph 3-Coloring & F2 Boolean-Ring SAT / Tautology Proving ---- *)

  fun testGraph3ColoringAndGf2Sat () =
    let
      (* 6a. Graph 3-coloring over Q: v_i^3 - 1 = 0, edge (i,j): v_i^2 + v_i*v_j + v_j^2 = 0 *)
      fun edgePoly (r : RatGroebner.ring, i : int, j : int) : RatGroebner.poly =
        let
          val vi = RatGroebner.varPoly (r, i)
          val vj = RatGroebner.varPoly (r, j)
        in
          RatGroebner.addPoly
            (RatGroebner.addPoly (RatGroebner.mulPoly (vi, vi), RatGroebner.mulPoly (vi, vj)),
             RatGroebner.mulPoly (vj, vj))
        end

      fun vertexPoly (r : RatGroebner.ring, i : int) : RatGroebner.poly =
        let
          val vi = RatGroebner.varPoly (r, i)
          val v3 = RatGroebner.mulPoly (vi, RatGroebner.mulPoly (vi, vi))
        in
          RatGroebner.subPoly (v3, RatGroebner.constPoly (r, RatField.one))
        end

      (* K3 (triangle) is 3-colorable -> reduced GB <> [1] *)
      val rK3 = mkRing (["x", "y", "z"], RatGroebner.GrevLex)
      val k3Ideal = [
        vertexPoly (rK3, 0), vertexPoly (rK3, 1), vertexPoly (rK3, 2),
        edgePoly (rK3, 0, 1), edgePoly (rK3, 1, 2), edgePoly (rK3, 0, 2)
      ]
      val () =
        case RatGroebner.groebnerBasis RatGroebner.defaultBudget (rK3, k3Ideal) of
          RatGroebner.ReducedBasis {basis, ...} =>
            check ("K3 is 3-colorable (GB has 3 polys, <> [1])", List.length basis = 3)
        | _ => check ("K3 3-coloring completed", false)

      (* K4 (complete graph on 4 vertices) is NOT 3-colorable -> reduced GB = [1] + cert! *)
      val rK4 = mkRing (["x", "y", "z", "w"], RatGroebner.GrevLex)
      val k4Ideal = [
        vertexPoly (rK4, 0), vertexPoly (rK4, 1), vertexPoly (rK4, 2), vertexPoly (rK4, 3),
        edgePoly (rK4, 0, 1), edgePoly (rK4, 0, 2), edgePoly (rK4, 0, 3),
        edgePoly (rK4, 1, 2), edgePoly (rK4, 1, 3), edgePoly (rK4, 2, 3)
      ]
      val oneK4 = RatGroebner.constPoly (rK4, RatField.one)
      val () =
        case RatGroebner.groebnerBasis RatGroebner.defaultBudget (rK4, k4Ideal) of
          RatGroebner.ReducedBasis {basis = [b], ...} =>
            check ("K4 is NOT 3-colorable (GB = [1])", RatGroebner.equalPoly (b, oneK4))
        | _ => check ("K4 3-coloring expected [1]", false)
      val () =
        case RatGroebner.idealMembership RatGroebner.defaultBudget (rK4, k4Ideal, oneK4) of
          (true, SOME cert) =>
            check ("K4 non-3-colorability cofactor cert verified",
                   RatGroebner.verifyCofactorCert cert andalso RatGroebner.isZeroPoly (#remainder cert))
        | _ => check ("K4 non-3-colorability cofactor cert expected", false)

      (* 6b. F2 Boolean-ring SAT & tautology checking via Gf2Groebner *)
      fun bOne (r : Gf2Groebner.ring) = Gf2Groebner.constPoly (r, Gf2Field.one)
      fun bNot (r : Gf2Groebner.ring, p : Gf2Groebner.poly) = Gf2Groebner.addPoly (p, bOne r)
      fun bAnd (p, q) = Gf2Groebner.mulPoly (p, q)
      fun bOr (p, q) = Gf2Groebner.addPoly (Gf2Groebner.addPoly (p, q), Gf2Groebner.mulPoly (p, q))
      fun bImp (r, p, q) = Gf2Groebner.addPoly (Gf2Groebner.addPoly (Gf2Groebner.mulPoly (p, q), p), bOne r)
      fun fieldPolys (r : Gf2Groebner.ring, n : int) =
        List.tabulate (n, fn i =>
          let val xi = Gf2Groebner.varPoly (r, i)
          in Gf2Groebner.addPoly (Gf2Groebner.mulPoly (xi, xi), xi) end)

      (* Peirce's Law: ((p -> q) -> p) -> p is a tautology (negation is UNSAT -> GB = [1]) *)
      val rBool2 : Gf2Groebner.ring = {vars = Vector.fromList ["p", "q"], order = Gf2Groebner.GrevLex}
      val bp = Gf2Groebner.varPoly (rBool2, 0)
      val bq = Gf2Groebner.varPoly (rBool2, 1)
      val peirce = bImp (rBool2, bImp (rBool2, bImp (rBool2, bp, bq), bp), bp)
      val fPolys2 = fieldPolys (rBool2, 2)
      (* peirce = 1 in Boolean ring iff peirce + 1 = 0, i.e., peirce + 1 in <p^2+p, q^2+q> *)
      val () =
        case Gf2Groebner.idealMembership Gf2Groebner.defaultBudget (rBool2, fPolys2, bNot (rBool2, peirce)) of
          (true, SOME cert) =>
            check ("Peirce's law tautology via F2 cofactor cert",
                   Gf2Groebner.verifyCofactorCert cert andalso Gf2Groebner.isZeroPoly (#remainder cert))
        | _ => check ("Peirce's law tautology expected", false)

      (* Non-tautology: (p -> q) -> (q -> p) *)
      val nonTaut = bImp (rBool2, bImp (rBool2, bp, bq), bImp (rBool2, bq, bp))
      val () = check ("(p->q)->(q->p) is NOT a tautology",
                      not (#1 (Gf2Groebner.idealMembership Gf2Groebner.defaultBudget
                                 (rBool2, fPolys2, bNot (rBool2, nonTaut)))))

      (* Satisfiable 4-var CNF in F2: clause C holds iff C + 1 = 0 *)
      val rSat4 : Gf2Groebner.ring = {vars = Vector.fromList ["x0", "x1", "x2", "x3"], order = Gf2Groebner.GrevLex}
      val x0 = Gf2Groebner.varPoly (rSat4, 0)
      val x1 = Gf2Groebner.varPoly (rSat4, 1)
      val x2 = Gf2Groebner.varPoly (rSat4, 2)
      val x3 = Gf2Groebner.varPoly (rSat4, 3)
      fun assertTrue (r, p) = bNot (r, p)
      val satIdeal =
        fieldPolys (rSat4, 4)
        @ [assertTrue (rSat4, bOr (x0, x1)),
           assertTrue (rSat4, bOr (bNot (rSat4, x0), x2)),
           assertTrue (rSat4, bOr (bOr (bNot (rSat4, x1), bNot (rSat4, x2)), x3)),
           assertTrue (rSat4, bOr (x0, bNot (rSat4, x3)))]
      val () =
        case Gf2Groebner.groebnerBasis Gf2Groebner.defaultBudget (rSat4, satIdeal) of
          Gf2Groebner.ReducedBasis {basis, ...} =>
            check ("SAT 4-var CNF in F2 has GB <> [1]",
                   not (List.length basis = 1 andalso Gf2Groebner.equalPoly (hd basis, bOne rSat4)))
        | _ => check ("SAT 4-var CNF in F2 completed", false)

      (* Unsatisfiable Pigeonhole PHP(3, 2): 3 pigeons into 2 holes -> 6 vars p_{i,h} *)
      val rPhp : Gf2Groebner.ring =
        {vars = Vector.fromList ["p00", "p01", "p10", "p11", "p20", "p21"], order = Gf2Groebner.GrevLex}
      val p00 = Gf2Groebner.varPoly (rPhp, 0)
      val p01 = Gf2Groebner.varPoly (rPhp, 1)
      val p10 = Gf2Groebner.varPoly (rPhp, 2)
      val p11 = Gf2Groebner.varPoly (rPhp, 3)
      val p20 = Gf2Groebner.varPoly (rPhp, 4)
      val p21 = Gf2Groebner.varPoly (rPhp, 5)
      val phpIdeal =
        fieldPolys (rPhp, 6)
        @ [assertTrue (rPhp, bOr (p00, p01)),
           assertTrue (rPhp, bOr (p10, p11)),
           assertTrue (rPhp, bOr (p20, p21)),
           (* No two pigeons in same hole: p_{i,h} * p_{j,h} = 0 *)
           bAnd (p00, p10), bAnd (p00, p20), bAnd (p10, p20),
           bAnd (p01, p11), bAnd (p01, p21), bAnd (p11, p21)]
      val () =
        case Gf2Groebner.groebnerBasis Gf2Groebner.defaultBudget (rPhp, phpIdeal) of
          Gf2Groebner.ReducedBasis {basis = [b], ...} =>
            check ("PHP(3,2) UNSAT in F2 gives GB = [1]", Gf2Groebner.equalPoly (b, bOne rPhp))
        | _ => check ("PHP(3,2) UNSAT expected [1]", false)
      val () =
        case Gf2Groebner.idealMembership Gf2Groebner.defaultBudget (rPhp, phpIdeal, bOne rPhp) of
          (true, SOME cert) =>
            check ("PHP(3,2) UNSAT cofactor cert verified",
                   Gf2Groebner.verifyCofactorCert cert andalso Gf2Groebner.isZeroPoly (#remainder cert))
        | _ => check ("PHP(3,2) UNSAT cofactor cert expected", false)
    in
      ()
    end

  (* ---- 7. Bidirectional Term <-> Poly Bridge ---- *)

  fun testTermPolyBridge () =
    let
      (* Build a commutative ring signature *)
      val (s0, rSort) = Signature.addSort (Signature.empty, "R")
      val (s1, otherSort) = Signature.addSort (s0, "Other")
      val (s2, zeroSym) = Signature.addSymbol (s1, {name = "0", argSorts = [], resultSort = rSort, props = [], syntax = NONE})
      val (s3, oneSym) = Signature.addSymbol (s2, {name = "1", argSorts = [], resultSort = rSort, props = [], syntax = NONE})
      val (s4, addSym) = Signature.addSymbol (s3, {name = "+", argSorts = [rSort, rSort], resultSort = rSort, props = [], syntax = NONE})
      val (s5, negSym) = Signature.addSymbol (s4, {name = "neg", argSorts = [rSort], resultSort = rSort, props = [], syntax = NONE})
      val (s6, subSym) = Signature.addSymbol (s5, {name = "-", argSorts = [rSort, rSort], resultSort = rSort, props = [], syntax = NONE})
      val (s7, mulSym) = Signature.addSymbol (s6, {name = "*", argSorts = [rSort, rSort], resultSort = rSort, props = [], syntax = NONE})
      val (s8, extraSym) = Signature.addSymbol (s7, {name = "f", argSorts = [rSort], resultSort = rSort, props = [], syntax = NONE})

      val fullEnc : RatGroebner.ring_encoding = {
        sign = s8, ringSort = rSort,
        zeroSym = zeroSym, oneSym = oneSym,
        addSym = addSym, negSym = SOME negSym, subSym = SOME subSym, mulSym = mulSym
      }
      val noNegEnc : RatGroebner.ring_encoding = {
        sign = s8, ringSort = rSort,
        zeroSym = zeroSym, oneSym = oneSym,
        addSym = addSym, negSym = NONE, subSym = NONE, mulSym = mulSym
      }
      val subOnlyEnc : RatGroebner.ring_encoding = {
        sign = s8, ringSort = rSort,
        zeroSym = zeroSym, oneSym = oneSym,
        addSym = addSym, negSym = NONE, subSym = SOME subSym, mulSym = mulSym
      }
      val negOnlyEnc : RatGroebner.ring_encoding = {
        sign = s8, ringSort = rSort,
        zeroSym = zeroSym, oneSym = oneSym,
        addSym = addSym, negSym = SOME negSym, subSym = NONE, mulSym = mulSym
      }
      val gf2Enc : Gf2Groebner.ring_encoding = {
        sign = s8, ringSort = rSort,
        zeroSym = zeroSym, oneSym = oneSym,
        addSym = addSym, negSym = NONE, subSym = NONE, mulSym = mulSym
      }
      val gf17Enc : G17.ring_encoding = {
        sign = s8, ringSort = rSort,
        zeroSym = zeroSym, oneSym = oneSym,
        addSym = addSym, negSym = NONE, subSym = NONE, mulSym = mulSym
      }

      (* RatGroebner Term <-> Poly round-trips *)
      val rQ = mkRing (["x", "y", "z"], RatGroebner.GrevLex)
      val ratSamples = [
        RatGroebner.zeroPoly rQ,
        RatGroebner.constPoly (rQ, RatField.one),
        RatGroebner.constPoly (rQ, ratI (~1)),
        RatGroebner.constPoly (rQ, ratI 42),
        RatGroebner.constPoly (rQ, ratI (~17)),
        RatGroebner.fromTerms (rQ, [(ratI 1, mkMono [2, 1, 0]), (ratI (~3), mkMono [0, 0, 1]), (ratI 1, mkMono [0, 0, 0])]),
        RatGroebner.fromTerms (rQ, [(ratI (~1), mkMono [5, 0, 0]), (ratI 12, mkMono [1, 3, 0]),
                                    (ratI (~7), mkMono [0, 0, 2]), (ratI 100, mkMono [0, 0, 0])])
      ]
      val () = check ("RatGroebner toTerm -> fromTerm round-trip on all samples",
                      List.all
                        (fn p =>
                           let
                             val tm = RatGroebner.toTerm (fullEnc, p)
                             val p' = RatGroebner.fromTerm (rQ, fullEnc, tm)
                           in
                             Term.sortOf (s8, tm) = rSort andalso RatGroebner.equalPoly (p, p')
                           end)
                        ratSamples)
      val () = check ("RatGroebner toTerm -> fromTerm with subSym only (negSym=NONE)",
                      List.all
                        (fn p => RatGroebner.equalPoly (p, RatGroebner.fromTerm (rQ, subOnlyEnc, RatGroebner.toTerm (subOnlyEnc, p))))
                        ratSamples)
      val () = check ("RatGroebner toTerm -> fromTerm with negSym only (subSym=NONE)",
                      List.all
                        (fn p => RatGroebner.equalPoly (p, RatGroebner.fromTerm (rQ, negOnlyEnc, RatGroebner.toTerm (negOnlyEnc, p))))
                        ratSamples)

      (* Direct hand-built Term -> Poly -> Groebner -> Term -> Poly *)
      val tx = Term.Var (Term.mkVar ("x", rSort))
      val ty = Term.Var (Term.mkVar ("y", rSort))
      val tz = Term.Var (Term.mkVar ("z", rSort))
      val tYminusX2 = Term.App (subSym, [ty, Term.App (mulSym, [tx, tx])])
      val tZminusX3 = Term.App (subSym, [tz, Term.App (mulSym, [tx, Term.App (mulSym, [tx, tx])])])
      val pG1 = RatGroebner.fromTerm (rQ, fullEnc, tYminusX2)
      val pG2 = RatGroebner.fromTerm (rQ, fullEnc, tZminusX3)
      val () =
        case RatGroebner.groebnerBasis RatGroebner.defaultBudget (rQ, [pG1, pG2]) of
          RatGroebner.ReducedBasis {basis, ...} =>
            check ("Term -> Groebner -> Term -> Poly round-trip on twisted cubic",
                   List.length basis = 3
                   andalso List.all
                             (fn b =>
                                RatGroebner.equalPoly
                                  (b, RatGroebner.fromTerm (rQ, fullEnc, RatGroebner.toTerm (fullEnc, b))))
                             basis)
        | _ => check ("Term -> Groebner round-trip completed", false)

      (* Gf2Groebner Term <-> Poly round-trip without negSym/subSym *)
      val rF2 : Gf2Groebner.ring = {vars = Vector.fromList ["x", "y", "z"], order = Gf2Groebner.GrevLex}
      val f2Samples = [
        Gf2Groebner.zeroPoly rF2,
        Gf2Groebner.constPoly (rF2, Gf2Field.one),
        Gf2Groebner.fromTerms (rF2, [(Gf2Field.one, mkMono [1, 1, 0]), (Gf2Field.one, mkMono [1, 0, 0]), (Gf2Field.one, mkMono [0, 0, 0])]),
        Gf2Groebner.fromTerms (rF2, [(Gf2Field.one, mkMono [3, 2, 0]), (Gf2Field.one, mkMono [0, 0, 1]), (Gf2Field.one, mkMono [0, 0, 0])])
      ]
      val () = check ("Gf2Groebner toTerm -> fromTerm round-trip",
                      List.all
                        (fn p => Gf2Groebner.equalPoly (p, Gf2Groebner.fromTerm (rF2, gf2Enc, Gf2Groebner.toTerm (gf2Enc, p))))
                        f2Samples)

      (* GF(17) Term <-> Poly round-trip without negSym/subSym *)
      val rF17 : G17.ring = {vars = Vector.fromList ["x", "y", "z"], order = G17.GrevLex}
      val f17P = G17.fromTerms (rF17, [(GF17.fromInt (IntInf.fromInt 16), mkMono [2, 0, 0]),
                                       (GF17.fromInt (IntInf.fromInt 5), mkMono [0, 1, 0]),
                                       (GF17.fromInt (IntInf.fromInt 11), mkMono [0, 0, 0])])
      val () = check ("GF(17) toTerm -> fromTerm round-trip",
                      G17.equalPoly (f17P, G17.fromTerm (rF17, gf17Enc, G17.toTerm (gf17Enc, f17P))))

      (* Negative tests for fromTerm / toTerm *)
      val fracPoly = RatGroebner.fromTerms (rQ, [(rat (1, 2), mkMono [1, 0, 0])])
      val () = check ("toTerm rejects non-integer rational 1/2*x",
                      raisesLogicError (fn () => RatGroebner.toTerm (fullEnc, fracPoly)))
      val negX = RatGroebner.fromTerms (rQ, [(ratI (~1), mkMono [1, 0, 0])])
      val () = check ("toTerm rejects negative coeff without negSym/subSym",
                      raisesLogicError (fn () => RatGroebner.toTerm (noNegEnc, negX)))
      val () = check ("fromTerm rejects unknown variable",
                      raisesLogicError (fn () => RatGroebner.fromTerm (rQ, fullEnc, Term.Var (Term.mkVar ("w", rSort)))))
      val () = check ("fromTerm rejects unknown symbol",
                      raisesLogicError (fn () => RatGroebner.fromTerm (rQ, fullEnc, Term.App (extraSym, [tx]))))
      val () = check ("fromTerm rejects wrong sort",
                      raisesLogicError (fn () => RatGroebner.fromTerm (rQ, fullEnc, Term.Var (Term.mkVar ("x", otherSort)))))
      val () = check ("fromTerm rejects non-zero variable index",
                      raisesLogicError (fn () => RatGroebner.fromTerm (rQ, fullEnc, Term.Var {name = "x", index = 1, sort = rSort})))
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

      (* Negative budget rejected *)
      val () = check ("negative budget raises",
                      raisesLogicError (fn () =>
                        RatGroebner.groebnerBasis
                          {maxSPolys = ~1, maxBasisSize = 10, maxDegree = 10, maxTerms = 100}
                          (rC4, c4Gens)))

      (* maxSPolys exhaustion *)
      val tightSPolys = {maxSPolys = 2, maxBasisSize = 256, maxDegree = 64, maxTerms = 20000}
      val () =
        case RatGroebner.groebnerBasis tightSPolys (rC4, c4Gens) of
          RatGroebner.BasisBudgetExhausted {sPolysReduced, ...} =>
            check ("maxSPolys=2 stops cleanly at 2", sPolysReduced = 2)
        | RatGroebner.ReducedBasis _ => check ("maxSPolys=2 should exhaust on Cyclic-4", false)

      val () = check ("idealEqual returns NONE on budget exhaustion",
                      RatGroebner.idealEqual tightSPolys (rC4, c4Gens, c4Gens) = NONE)
      val () = check ("radicalMembership returns NONE on budget exhaustion",
                      RatGroebner.radicalMembership tightSPolys (rC4, c4Gens, RatGroebner.varPoly (rC4, 0)) = NONE)
      val () = check ("idealMembership returns (false, NONE) on unresolved exhaustion",
                      case RatGroebner.idealMembership tightSPolys (rC4, c4Gens, RatGroebner.varPoly (rC4, 0)) of
                        (false, NONE) => true
                      | _ => false)

      (* maxBasisSize exhaustion *)
      val tightBasis = {maxSPolys = 5000, maxBasisSize = 4, maxDegree = 64, maxTerms = 20000}
      val () =
        case RatGroebner.groebnerBasis tightBasis (rC4, c4Gens) of
          RatGroebner.BasisBudgetExhausted _ => check ("maxBasisSize=4 exhausts cleanly on Cyclic-4", true)
        | RatGroebner.ReducedBasis _ => check ("maxBasisSize=4 should exhaust on Cyclic-4", false)

      (* maxDegree exhaustion *)
      val tightDeg = {maxSPolys = 5000, maxBasisSize = 256, maxDegree = 4, maxTerms = 20000}
      val () =
        case RatGroebner.groebnerBasis tightDeg (rC4, c4Gens) of
          RatGroebner.BasisBudgetExhausted _ => check ("maxDegree=4 exhausts cleanly on Cyclic-4", true)
        | RatGroebner.ReducedBasis _ => check ("maxDegree=4 should exhaust on Cyclic-4", false)

      (* maxTerms exhaustion *)
      val tightTerms = {maxSPolys = 5000, maxBasisSize = 256, maxDegree = 64, maxTerms = 12}
      val () =
        case RatGroebner.groebnerBasis tightTerms (rC4, c4Gens) of
          RatGroebner.BasisBudgetExhausted _ => check ("maxTerms=12 exhausts cleanly on Cyclic-4", true)
        | RatGroebner.ReducedBasis _ => check ("maxTerms=12 should exhaust on Cyclic-4", false)

      (* Adversarial Cyclic-5 Lex bomb bounded under 16 MiB fixed heap *)
      val rBomb = mkRing (["a", "b", "c", "d", "e"], RatGroebner.Lex)
      val a = RatGroebner.varPoly (rBomb, 0)
      val b = RatGroebner.varPoly (rBomb, 1)
      val c = RatGroebner.varPoly (rBomb, 2)
      val d = RatGroebner.varPoly (rBomb, 3)
      val e = RatGroebner.varPoly (rBomb, 4)
      fun sumPs [] = RatGroebner.zeroPoly rBomb
        | sumPs (p :: ps) = List.foldl RatGroebner.addPoly p ps
      fun prodPs [] = RatGroebner.constPoly (rBomb, RatField.one)
        | prodPs (p :: ps) = List.foldl RatGroebner.mulPoly p ps
      val cyc5Gens = [
        sumPs [a, b, c, d, e],
        sumPs [prodPs [a, b], prodPs [b, c], prodPs [c, d], prodPs [d, e], prodPs [e, a]],
        sumPs [prodPs [a, b, c], prodPs [b, c, d], prodPs [c, d, e], prodPs [d, e, a], prodPs [e, a, b]],
        sumPs [prodPs [a, b, c, d], prodPs [b, c, d, e], prodPs [c, d, e, a], prodPs [d, e, a, b], prodPs [e, a, b, c]],
        RatGroebner.subPoly (prodPs [a, b, c, d, e], RatGroebner.constPoly (rBomb, RatField.one))
      ]
      val bombBudget = {maxSPolys = 120, maxBasisSize = 32, maxDegree = 14, maxTerms = 1500}
      val () =
        case RatGroebner.groebnerBasis bombBudget (rBomb, cyc5Gens) of
          RatGroebner.BasisBudgetExhausted _ =>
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
       Test.it "term-poly-bridge" testTermPolyBridge,
       Test.it "budget-exhaustion-and-heap-safety" testBudgetExhaustionAndHeapSafety]
end

structure LogicGroebnerTestsMain =
  Main (struct val name = "logic/groebner" val tests = LogicGroebnerTests.tests end)
val () = LogicGroebnerTestsMain.main ()
