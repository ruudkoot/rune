(* libraries: test/unit rational math/algebra math/nt math/poly math/padic math/linalg math/realinf math/nf math/csa math/curve math/modform *)
(* Pillar 7 Milestone P7.M5 acceptance tests:
   HilbertMF (H149), BianchiMF (H150), AlgMF (H151), and AdmissibleGL2 (H152). *)

structure ModFormP7Part2Test =
struct
  structure Z = IntInf
  structure R = Rational
  structure IP = IntPoly
  structure RP = RatPoly
  structure IM = IntMat
  structure RM = RatMat
  structure FF = FiniteField
  structure HM = HilbertMF
  structure BM = BianchiMF
  structure AM = AlgMF
  structure AG = AdmissibleGL2

  fun z (n : int) : Z.int = Z.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun intMat (rows : int list list) : IM.t =
    IM.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  fun ratPolyConst (p : RP.t) : R.t =
    if RP.isZero p then R.zero else RP.coeff (p, 0)

  fun sortInfList (xs : Z.int list) : Z.int list =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) = if Z.<= (x, y) then x :: y :: ys else y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  fun primeIdealNorm (k : Nf.t, idl : Ideal.t) : Z.int =
    R.num (Ideal.norm (k, idl))

  fun firstPrimeAbove (k : Nf.t, p : int) : Ideal.t =
    Ideal.fromPrime (k, hd (Ideal.primeDec (k, z p, NONE)))

  fun primesAbove (k : Nf.t, p : int) : Ideal.t list =
    List.map (fn pr => Ideal.fromPrime (k, pr)) (Ideal.primeDec (k, z p, NONE))

  fun expectErr (label : string, expectedKind : MathError.kind, thunk : unit -> 'a) : unit =
    let
      val ok =
        (ignore (thunk ()); false)
        handle MathError.Error {kind, ...} => kind = expectedKind
    in
      Expect.that (label, ok)
    end

  (* Direct exact point counting #E(F_pr) for Weierstrass curve y^2 + a1*x*y + a3*y = x^3 + a2*x^2 + a4*x + a6
     over residue field O_K / pr via brute-force enumeration over F_q! *)
  fun countCurvePointsModPr (k : Nf.t, pr : Nf.prime_ideal,
                             a1 : Nf.elt, a2 : Nf.elt, a3 : Nf.elt, a4 : Nf.elt, a6 : Nf.elt) : Z.int =
    let
      val mp = Nf.modPrInit (k, pr)
      val p = #p pr
      val f = #f pr
      val ff =
        if f = 1 then FF.init (p, 1)
        else
          let
            val ffTmp = FF.init (p, f)
            val tElt = FF.fromCoeffs (ffTmp, Vector.fromList [z 0, z 1])
            val genK = Nf.modPrLift (k, tElt, mp)
            val genFPow = Nf.eltPowModPr (k, genK, z f, mp)
            val remFF = Nf.modPr (k, genFPow, mp)
            val remCs = FF.toCoeffs (ffTmp, remFF)
            val modCs = Vector.tabulate (f + 1, fn i =>
              if i = f then z 1
              else
                let
                  val ci = if i < Vector.length remCs then Vector.sub (remCs, i) else z 0
                  val r = Z.rem (Z.~ ci, p)
                in
                  if Z.< (r, z 0) then Z.+ (r, p) else r
                end)
          in
            FF.fromPoly (p, modCs)
          end
      fun red x =
        let val cs = FF.toCoeffs (FF.init (p, f), Nf.modPr (k, x, mp)) in
          FF.fromCoeffs (ff, cs)
        end
      val c1 = red a1
      val c2 = red a2
      val c3 = red a3
      val c4 = red a4
      val c6 = red a6
      val pInt = Z.toInt p
      fun genElems 0 = [[]]
        | genElems d =
            let val rest = genElems (d - 1) in
              List.concat (List.tabulate (pInt, fn c =>
                List.map (fn xs => z c :: xs) rest))
            end
      val allElts = List.map (fn cs => FF.fromCoeffs (ff, Vector.fromList cs)) (genElems f)
      val add = fn (u, v) => FF.add (ff, u, v)
      val mul = fn (u, v) => FF.mul (ff, u, v)
      val affineCount = List.foldl (fn (x, accX) =>
        let
          val x2 = mul (x, x)
          val x3 = mul (x2, x)
          val rhs = add (add (x3, mul (c2, x2)), add (mul (c4, x), c6))
        in
          List.foldl (fn (y, accY) =>
            let
              val lhs = add (add (mul (y, y), mul (mul (c1, x), y)), mul (c3, y))
            in
              if lhs = rhs then accY + 1 else accY
            end) accX allElts
        end) 0 allElts
    in
      z (affineCount + 1)
    end

  fun curveApModPr (k : Nf.t, pr : Nf.prime_ideal,
                    a1 : Nf.elt, a2 : Nf.elt, a3 : Nf.elt, a4 : Nf.elt, a6 : Nf.elt) : R.t =
    let
      val qNorm =
        let fun pw (b, e) = if e <= 0 then z 1 else Z.* (b, pw (b, e - 1)) in
          pw (#p pr, #f pr)
        end
      val pts = countCurvePointsModPr (k, pr, a1, a2, a3, a4, a6)
    in
      R.fromIntInf (Z.- (Z.+ (qNorm, z 1), pts))
    end

  (* ---- 1. HilbertMF (H149) tests ---- *)

  fun testHilbertSqrt5 () : unit =
    let
      val f5 = Nf.init {poly = QuadField.poly (z 5), prec = 64, partialMaxOrder = false}
      val oneIdl = Ideal.fromInt (f5, z 1)
      val bud = MathBudget.default

      (* Level (1), parallel weight [2, 2]: cuspidalDim = 0, mass = 1/60, h = 1 *)
      val sp1 = HM.hilbertSpace {field = f5, level = oneIdl, weight = [2, 2], budget = bud}
      val () =
        (Expect.eq Int.toString ("Q(sqrt(5)) level (1) class count", 1, fn () => HM.leftIdealClassCount sp1);
         Expect.eq Int.toString ("Q(sqrt(5)) level (1) cuspidalDim", 0, fn () => HM.cuspidalDimension sp1);
         Expect.eq R.toString ("Q(sqrt(5)) level (1) Eichler mass", q (1, 60), fn () => HM.mass sp1);
         Expect.eq Int.toString ("Q(sqrt(5)) level (1) unitIndex = 60", 60, fn () => Vector.sub (HM.unitIndices sp1, 0)))

      (* Level p_31 = (9 + 16*w) (LMFDB 2.2.5.1-31.1-a):
         Elliptic curve E : y^2 + x*y + w*y = x^3 - (1+w)*x^2 has Delta = 9 + 16*w of norm -31!
         Use Nf.algToBasis so w is the exact root of x^2 - x - 1 regardless of Round-2 basis sign! *)
      val zeroK = Nf.zero f5
      val oneK = Nf.one f5
      val wK = Nf.algToBasis (f5, RP.x)
      val delta31 = Nf.algToBasis (f5, RP.fromCoeffs (Vector.fromList [R.fromInt 9, R.fromInt 16]))
      val p31 = Ideal.hnf (f5, [delta31])
      val sp31 = HM.hilbertSpace {field = f5, level = p31, weight = [2, 2], budget = bud}
      val uIdx31 = HM.unitIndices sp31
      val sumInvW31 = Vector.foldl (fn (w, acc) => R.+ (acc, R.make (z 1, z w))) R.zero uIdx31

      val p4 = firstPrimeAbove (f5, 2)
      val p5 = firstPrimeAbove (f5, 5)
      val p9 = firstPrimeAbove (f5, 3)
      val p11List = primesAbove (f5, 11)
      val p11a = List.nth (p11List, 0)
      val p11b = List.nth (p11List, 1)

      val t4 = HM.heckeOperator (sp31, p4)
      val t5 = HM.heckeOperator (sp31, p5)
      val t9 = HM.heckeOperator (sp31, p9)
      val t11a = HM.heckeOperator (sp31, p11a)
      val w31 = HM.atkinLehner (sp31, p31)
      val id31 = RM.identity (HM.dimension sp31)

      val nfs31 = HM.newformDecomposition (sp31, [p4, p5])
      val nf31 = hd nfs31

      (* Cross-check EVERY Hecke eigenvalue directly against point counting on E(F_pr)! *)
      val a2Curve = Nf.eltSub (f5, zeroK, Nf.eltAdd (f5, oneK, wK)) (* -(1 + w) *)
      fun checkCurveAp (tag : string, prIdl : Ideal.t) =
        let
          val pr = valOf (Ideal.isMaximal (f5, prIdl))
          val expAp = curveApModPr (f5, pr, oneK, a2Curve, wK, zeroK, zeroK)
          val gotAp = valOf (#eigenvalue nf31 prIdl)
        in
          Expect.eq R.toString ("2.2.5.1-31.1-a a_" ^ tag ^ " matches #E(F_p)", expAp, fn () => gotAp)
        end
      val () =
        (Expect.eq Z.toString ("p_31 norm = 31", z 31, fn () => primeIdealNorm (f5, p31));
         Expect.eq Int.toString ("Q(sqrt(5)) p_31 class count = 2", 2, fn () => HM.leftIdealClassCount sp31);
         Expect.eq Int.toString ("Q(sqrt(5)) p_31 cuspidalDim = 1", 1, fn () => HM.cuspidalDimension sp31);
         Expect.eq R.toString ("Q(sqrt(5)) p_31 Eichler mass = 8/15", q (8, 15), fn () => HM.mass sp31);
         Expect.eq R.toString ("Q(sqrt(5)) p_31 sum 1/w_i = mass", HM.mass sp31, fn () => sumInvW31);
         Expect.that ("Q(sqrt(5)) p_31 T_p4 * T_p5 = T_p5 * T_p4", RM.mul (t4, t5) = RM.mul (t5, t4));
         Expect.that ("Q(sqrt(5)) p_31 T_p5 * T_p9 = T_p9 * T_p5", RM.mul (t5, t9) = RM.mul (t9, t5));
         Expect.that ("Q(sqrt(5)) p_31 T_p4 * T_p11a = T_p11a * T_p4", RM.mul (t4, t11a) = RM.mul (t11a, t4));
         Expect.that ("Q(sqrt(5)) p_31 W_31^2 = I", RM.mul (w31, w31) = id31);
         Expect.that ("Q(sqrt(5)) p_31 W_31 commutes with T_p4", RM.mul (w31, t4) = RM.mul (t4, w31));
         Expect.eq Int.toString ("Q(sqrt(5)) p_31 1 newform", 1, fn () => List.length nfs31);
         Expect.eq Int.toString ("Q(sqrt(5)) p_31 newform dim = 1", 1, fn () => #dimension nf31);
         checkCurveAp ("p4", p4);
         checkCurveAp ("p5", p5);
         checkCurveAp ("p9", p9);
         checkCurveAp ("p11a", p11a);
         checkCurveAp ("p11b", p11b))

      (* Level p_41 (norm 41, LMFDB 2.2.5.1-41.1-a): cuspidalDim = 1, mass = 7/10 *)
      val p41 = firstPrimeAbove (f5, 41)
      val sp41 = HM.hilbertSpace {field = f5, level = p41, weight = [2, 2], budget = bud}
      val w41 = HM.atkinLehner (sp41, p41)

      (* Level (6) = p_4 * p_9 (norm 36, LMFDB 2.2.5.1-36.1-a): cuspidalDim = 1, mass = 5/6 *)
      val p36 = Ideal.fromInt (f5, z 6)
      val sp36 = HM.hilbertSpace {field = f5, level = p36, weight = [2, 2], budget = bud}
      val w36a = HM.atkinLehner (sp36, p4)
      val w36b = HM.atkinLehner (sp36, p9)

      (* Level (3*sqrt(5)) = p_9 * p_5 (norm 45, LMFDB 2.2.5.1-45.1-a): cuspidalDim = 1, mass = 1 *)
      val p45 = Ideal.mul (f5, p9, p5)
      val sp45 = HM.hilbertSpace {field = f5, level = p45, weight = [2, 2], budget = bud}

      (* Higher parallel weights [4, 4] and [6, 6] at level (1) over Q(sqrt(5)) *)
      val spW44 = HM.hilbertSpace {field = f5, level = oneIdl, weight = [4, 4], budget = bud}
      val spW66 = HM.hilbertSpace {field = f5, level = oneIdl, weight = [6, 6], budget = bud}
      val t4W66 = HM.heckeOperator (spW66, p4)
      val t5W66 = HM.heckeOperator (spW66, p5)
    in
      Expect.eq Int.toString ("Q(sqrt(5)) p_41 cuspidalDim = 1", 1, fn () => HM.cuspidalDimension sp41);
      Expect.eq R.toString ("Q(sqrt(5)) p_41 mass = 7/10", q (7, 10), fn () => HM.mass sp41);
      Expect.that ("Q(sqrt(5)) p_41 W_41^2 = I", RM.mul (w41, w41) = RM.identity (HM.dimension sp41));
      Expect.eq Int.toString ("Q(sqrt(5)) (6) cuspidalDim = 1", 1, fn () => HM.cuspidalDimension sp36);
      Expect.eq R.toString ("Q(sqrt(5)) (6) mass = 5/6", q (5, 6), fn () => HM.mass sp36);
      Expect.that ("Q(sqrt(5)) (6) W_p4^2 = I", RM.mul (w36a, w36a) = RM.identity (HM.dimension sp36));
      Expect.that ("Q(sqrt(5)) (6) W_p9^2 = I", RM.mul (w36b, w36b) = RM.identity (HM.dimension sp36));
      Expect.that ("Q(sqrt(5)) (6) W_p4 * W_p9 = W_p9 * W_p4", RM.mul (w36a, w36b) = RM.mul (w36b, w36a));
      Expect.eq Int.toString ("Q(sqrt(5)) norm 45 cuspidalDim = 1", 1, fn () => HM.cuspidalDimension sp45);
      Expect.eq R.toString ("Q(sqrt(5)) norm 45 mass = 1", R.one, fn () => HM.mass sp45);
      Expect.eq Int.toString ("Q(sqrt(5)) level (1) weight [4, 4] cuspidalDim = 0", 0, fn () => HM.cuspidalDimension spW44);
      Expect.eq Int.toString ("Q(sqrt(5)) level (1) weight [6, 6] cuspidalDim = 1", 1, fn () => HM.cuspidalDimension spW66);
      Expect.that ("Q(sqrt(5)) weight [6, 6] T_p4 * T_p5 = T_p5 * T_p4", RM.mul (t4W66, t5W66) = RM.mul (t5W66, t4W66))
    end

  fun testHilbertSqrt2And3AndOdd () : unit =
    let
      val bud = MathBudget.default
      (* Q(sqrt(2)): d_F = 8, h = h^+ = 1, zeta_F(-1) = 1/12, mass((1)) = 1/24 *)
      val f2 = Nf.init {poly = QuadField.poly (z 8), prec = 64, partialMaxOrder = false}
      val sp2One = HM.hilbertSpace {field = f2, level = Ideal.fromInt (f2, z 1), weight = [2, 2], budget = bud}
      val p17 = firstPrimeAbove (f2, 17)
      val sp2_17 = HM.hilbertSpace {field = f2, level = p17, weight = [2, 2], budget = bud}
      val p2_2 = firstPrimeAbove (f2, 2)
      val p2_7 = firstPrimeAbove (f2, 7)
      val t2 = HM.heckeOperator (sp2_17, p2_2)
      val t7 = HM.heckeOperator (sp2_17, p2_7)
      val w17 = HM.atkinLehner (sp2_17, p17)
      val sumInv2 = Vector.foldl (fn (w, acc) => R.+ (acc, R.make (z 1, z w))) R.zero (HM.unitIndices sp2_17)

      (* Q(sqrt(3)): d_F = 12, h = 1, h^+ = 2 -> 2 narrow Eisenstein fibers, level (1) has cuspidalDim = 0! *)
      val f3 = Nf.init {poly = QuadField.poly (z 12), prec = 64, partialMaxOrder = false}
      val sp3One = HM.hilbertSpace {field = f3, level = Ideal.fromInt (f3, z 1), weight = [2, 2], budget = bud}

      (* Odd-degree parity selection over Q (d = 1): level (11) ramifies at 11 and oo -> matches 11a1! *)
      val fQ = Nf.init {poly = IP.fromCoeffs (Vector.fromList [z 0, z 1]), prec = 64, partialMaxOrder = false}
      val pQ11 = firstPrimeAbove (fQ, 11)
      val spQ11 = HM.hilbertSpace {field = fQ, level = pQ11, weight = [2], budget = bud}
      val pQ2 = firstPrimeAbove (fQ, 2)
      val pQ3 = firstPrimeAbove (fQ, 3)
      val pQ5 = firstPrimeAbove (fQ, 5)
      val nfQ11 = hd (HM.newformDecomposition (spQ11, [pQ2]))
      val wQ11 = HM.atkinLehner (spQ11, pQ11)
    in
      Expect.eq Int.toString ("Q(sqrt(2)) level (1) cuspidalDim = 0", 0, fn () => HM.cuspidalDimension sp2One);
      Expect.eq R.toString ("Q(sqrt(2)) level (1) mass = 1/24", q (1, 24), fn () => HM.mass sp2One);
      Expect.eq R.toString ("Q(sqrt(2)) p_17 mass = 3/4", q (3, 4), fn () => HM.mass sp2_17);
      Expect.eq R.toString ("Q(sqrt(2)) p_17 sum 1/w_i = mass", HM.mass sp2_17, fn () => sumInv2);
      Expect.that ("Q(sqrt(2)) p_17 T_p2 * T_p7 = T_p7 * T_p2", RM.mul (t2, t7) = RM.mul (t7, t2));
      Expect.that ("Q(sqrt(2)) p_17 W_17^2 = I", RM.mul (w17, w17) = RM.identity (HM.dimension sp2_17));
      Expect.eq Int.toString ("Q(sqrt(3)) level (1) class count = 2", 2, fn () => HM.leftIdealClassCount sp3One);
      Expect.eq Int.toString ("Q(sqrt(3)) level (1) cuspidalDim = 0 (2 narrow fibers)", 0, fn () => HM.cuspidalDimension sp3One);
      Expect.eq R.toString ("Q(sqrt(3)) level (1) mass = 1/12", q (1, 12), fn () => HM.mass sp3One);
      Expect.eq Int.toString ("Q level (11) odd-degree parity cuspidalDim = 1", 1, fn () => HM.cuspidalDimension spQ11);
      Expect.eq R.toString ("Q level (11) a_2 = -2", R.fromInt ~2, fn () => valOf (#eigenvalue nfQ11 pQ2));
      Expect.eq R.toString ("Q level (11) a_3 = -1", R.fromInt ~1, fn () => valOf (#eigenvalue nfQ11 pQ3));
      Expect.eq R.toString ("Q level (11) a_5 = 1", R.fromInt 1, fn () => valOf (#eigenvalue nfQ11 pQ5));
      Expect.that ("Q level (11) W_11^2 = I", RM.mul (wQ11, wQ11) = RM.identity (HM.dimension spQ11))
    end

  (* ---- 2. BianchiMF (H150) tests ---- *)

  fun testBianchiFiveEuclideanFields () : unit =
    let
      val bud = MathBudget.default

      (* 1. All 5 Euclidean fields: level (1) has cuspidalDim = 0 *)
      val () = List.app (fn dInt =>
        let
          val d = z dInt
          val k = Nf.init {poly = QuadField.poly d, prec = 64, partialMaxOrder = false}
          val sp = BM.bianchiSpace {disc = d, level = Ideal.fromInt (k, z 1), weight = 2, budget = bud}
        in
          Expect.eq Int.toString ("Bianchi D=" ^ Int.toString dInt ^ " level (1) cuspidalDim = 0",
            0, fn () => BM.cuspidalDimension sp);
          Expect.eq Int.toString ("Bianchi D=" ^ Int.toString dInt ^ " level (1) cuspCount = 1",
            1, fn () => BM.cuspCount sp)
        end) [~3, ~4, ~7, ~8, ~11]

      (* 2. D = -11, level p_11 (norm 11, base change of 11a1!):
         11 ramifies in Q(sqrt(-11)), so 11a1 base-changes to level p_11 of norm 11!
         a_p4 (2 inert) = (-2)^2 - 2*2 = 0, a_p3 = -1, a_p5 = +1! *)
      val k11 = Nf.init {poly = QuadField.poly (z ~11), prec = 64, partialMaxOrder = false}
      val p11_11 = firstPrimeAbove (k11, 11)
      val sp11 = BM.fromField {field = k11, level = p11_11, weight = 2, budget = bud}
      val p11_2 = firstPrimeAbove (k11, 2) (* inert, norm 4 *)
      val p11_3s = primesAbove (k11, 3)    (* splits, norm 3 *)
      val p11_5s = primesAbove (k11, 5)    (* splits, norm 5 *)
      val t11_3 = BM.heckeOperator (sp11, List.nth (p11_3s, 0))
      val t11_5 = BM.heckeOperator (sp11, List.nth (p11_5s, 0))
      val w11 = BM.atkinLehner (sp11, p11_11)
      val nf11 = hd (BM.newformDecomposition (sp11, [p11_2, List.nth (p11_3s, 0)]))
      val () =
        (Expect.eq Int.toString ("Bianchi D=-11 p_11 cuspidalDim = 1", 1, fn () => BM.cuspidalDimension sp11);
         Expect.eq Int.toString ("Bianchi D=-11 p_11 cuspCount = 2", 2, fn () => BM.cuspCount sp11);
         Expect.that ("Bianchi D=-11 p_11 T_p3 * T_p5 = T_p5 * T_p3", RM.mul (t11_3, t11_5) = RM.mul (t11_5, t11_3));
         Expect.that ("Bianchi D=-11 p_11 W_11^2 = I", RM.mul (w11, w11) = RM.identity 1);
         Expect.eq R.toString ("Bianchi D=-11 p_11 a_p4 (base-change 11a1) = 0", R.zero,
           fn () => valOf (#eigenvalue nf11 p11_2));
         Expect.eq R.toString ("Bianchi D=-11 p_11 a_p3 = -1", R.fromInt ~1,
           fn () => valOf (#eigenvalue nf11 (List.nth (p11_3s, 0))));
         Expect.eq R.toString ("Bianchi D=-11 p_11 a_p3' = -1", R.fromInt ~1,
           fn () => valOf (#eigenvalue nf11 (List.nth (p11_3s, 1))));
         Expect.eq R.toString ("Bianchi D=-11 p_11 a_p5 = 1", R.fromInt 1,
           fn () => valOf (#eigenvalue nf11 (List.nth (p11_5s, 0)))))

      (* 3. D = -3: level p_7 (dim 0), level p_73 (LMFDB 2.0.3.1-73.1-a, dim 1),
            and level (5)*p_3 (norm 75, exact 15a1 base change: a_p4 = -3, a_p7 = 0!) *)
      val k3 = Nf.init {poly = QuadField.poly (z ~3), prec = 64, partialMaxOrder = false}
      val p3_7 = firstPrimeAbove (k3, 7)
      val sp3_7 = BM.fromField {field = k3, level = p3_7, weight = 2, budget = bud}
      val p3_73 = firstPrimeAbove (k3, 73)
      val sp3_73 = BM.fromField {field = k3, level = p3_73, weight = 2, budget = bud}
      val p3_2 = firstPrimeAbove (k3, 2) (* inert, norm 4 *)
      val p3_3 = firstPrimeAbove (k3, 3) (* ramified, norm 3 *)
      val p3_5 = firstPrimeAbove (k3, 5) (* inert, norm 25 *)
      val t3_2 = BM.heckeOperator (sp3_73, p3_2)
      val t3_3 = BM.heckeOperator (sp3_73, p3_3)
      val t3_7 = BM.heckeOperator (sp3_73, p3_7)
      val w3_73 = BM.atkinLehner (sp3_73, p3_73)
      val nf3_73 = hd (BM.newformDecomposition (sp3_73, [p3_2, p3_3]))
      val a3_p4 = valOf (#eigenvalue nf3_73 p3_2)
      val a3_p3 = valOf (#eigenvalue nf3_73 p3_3)
      (* Norm 75 = (5)*p_3: base change of 15a1 (a_2 = -1 -> a_p4 = (-1)^2 - 4 = -3, a_7 = 0)! *)
      val sp3_75 = BM.fromField {field = k3, level = Ideal.mul (k3, p3_5, p3_3), weight = 2, budget = bud}
      val nf3_75 = hd (BM.newformDecomposition (sp3_75, [p3_2]))
      val () =
        (Expect.eq Int.toString ("Bianchi D=-3 p_7 cuspidalDim = 0", 0, fn () => BM.cuspidalDimension sp3_7);
         Expect.eq Int.toString ("Bianchi D=-3 p_73 cuspidalDim = 1", 1, fn () => BM.cuspidalDimension sp3_73);
         Expect.that ("Bianchi D=-3 p_73 T_p4 * T_p3 = T_p3 * T_p4", RM.mul (t3_2, t3_3) = RM.mul (t3_3, t3_2));
         Expect.that ("Bianchi D=-3 p_73 T_p4 * T_p7 = T_p7 * T_p4", RM.mul (t3_2, t3_7) = RM.mul (t3_7, t3_2));
         Expect.that ("Bianchi D=-3 p_73 W_73^2 = I", RM.mul (w3_73, w3_73) = RM.identity 1);
         Expect.that ("Bianchi D=-3 p_73 a_p4 Hasse bound |a_p4| <= 4", R.<= (R.abs a3_p4, R.fromInt 4));
         Expect.that ("Bianchi D=-3 p_73 a_p3 Hasse bound |a_p3| <= 3", R.<= (R.abs a3_p3, R.fromInt 3));
         Expect.eq Int.toString ("Bianchi D=-3 norm 75 (15a1 BC) cuspidalDim = 1", 1,
           fn () => BM.cuspidalDimension sp3_75);
         Expect.eq R.toString ("Bianchi D=-3 norm 75 a_p4 = -3 (15a1 BC)", R.fromInt ~3,
           fn () => valOf (#eigenvalue nf3_75 p3_2));
         Expect.eq R.toString ("Bianchi D=-3 norm 75 a_p7 = 0 (15a1 BC)", R.zero,
           fn () => valOf (#eigenvalue nf3_75 p3_7)))

      (* 4. D = -4: level p_5 (dim 0), level norm 65 (2.0.4.1-65.1-a, dim 1 non-base-change!),
            level norm 98 ((1+i)(7), 14a1 BC), and level (11) (norm 121, 11a1 BC!) *)
      val k4 = Nf.init {poly = QuadField.poly (z ~4), prec = 64, partialMaxOrder = false}
      val p4_5s = primesAbove (k4, 5)
      val p4_5 = List.nth (p4_5s, 0)
      val p4_3 = firstPrimeAbove (k4, 3) (* inert, norm 9 *)
      val p4_2 = firstPrimeAbove (k4, 2) (* ramified, norm 2 *)
      val p4_7 = firstPrimeAbove (k4, 7) (* inert, norm 49 *)
      val sp4_5 = BM.fromField {field = k4, level = p4_5, weight = 2, budget = bud}
      (* Among the 4 ideals of norm 65, two conjugate ideals have cuspidalDim = 1 (2.0.4.1-65.1-a)! *)
      val idls65 = Vector.sub (Ideal.list (k4, 65), 64)
      val dims65 = List.map (fn idl =>
        BM.cuspidalDimension (BM.fromField {field = k4, level = idl, weight = 2, budget = bud})) idls65
      val nonZero65Count = List.length (List.filter (fn d => d = 1) dims65)
      (* Level norm 98 = p_2 * (7): exact base change of 14a1 (a_5 = 0, a_3 = -2 -> a_p9 = -2)! *)
      val sp4_98 = BM.fromField {field = k4, level = Ideal.mul (k4, p4_2, p4_7), weight = 2, budget = bud}
      val nf4_98 = hd (BM.newformDecomposition (sp4_98, [p4_5]))
      (* Level (11) (norm 121): base change of 11a1 (a_p2 = -2, a_p5 = 1, a_(3) = -5)! *)
      val p4_11 = Ideal.fromInt (k4, z 11)
      val sp4_11 = BM.fromField {field = k4, level = p4_11, weight = 2, budget = bud}
      val t4_11_2 = BM.heckeOperator (sp4_11, p4_2)
      val t4_11_5 = BM.heckeOperator (sp4_11, p4_5)
      val t4_11_3 = BM.heckeOperator (sp4_11, p4_3)
      val w4_11 = BM.atkinLehner (sp4_11, p4_11)
      val nfs4_11 = BM.newformDecomposition (sp4_11, [p4_2, p4_5])
      val has11a1BC = List.exists (fn nf =>
        #dimension nf = 1 andalso
        #eigenvalue nf p4_2 = SOME (R.fromInt ~2) andalso
        #eigenvalue nf p4_5 = SOME (R.fromInt 1) andalso
        #eigenvalue nf p4_3 = SOME (R.fromInt ~5)) nfs4_11
      val () =
        (Expect.eq Int.toString ("Bianchi D=-4 p_5 cuspidalDim = 0", 0, fn () => BM.cuspidalDimension sp4_5);
         Expect.eq Int.toString ("Bianchi D=-4 norm 65 has 2 conjugate dim-1 ideals (2.0.4.1-65.1-a)",
           2, fn () => nonZero65Count);
         Expect.eq Int.toString ("Bianchi D=-4 norm 98 (14a1 BC) cuspidalDim = 1", 1,
           fn () => BM.cuspidalDimension sp4_98);
         Expect.eq R.toString ("Bianchi D=-4 norm 98 a_p5 = 0 (14a1 BC)", R.zero,
           fn () => valOf (#eigenvalue nf4_98 p4_5));
         Expect.eq R.toString ("Bianchi D=-4 norm 98 a_p9 = -2 (14a1 BC)", R.fromInt ~2,
           fn () => valOf (#eigenvalue nf4_98 p4_3));
         Expect.that ("Bianchi D=-4 (11) cuspidalDim >= 1", BM.cuspidalDimension sp4_11 >= 1);
         Expect.that ("Bianchi D=-4 (11) T_p2 * T_p5 = T_p5 * T_p2",
           RM.mul (t4_11_2, t4_11_5) = RM.mul (t4_11_5, t4_11_2));
         Expect.that ("Bianchi D=-4 (11) T_p2 * T_p9 = T_p9 * T_p2",
           RM.mul (t4_11_2, t4_11_3) = RM.mul (t4_11_3, t4_11_2));
         Expect.that ("Bianchi D=-4 (11) W_11^2 = I",
           RM.mul (w4_11, w4_11) = RM.identity (BM.cuspidalDimension sp4_11));
         Expect.that ("Bianchi D=-4 (11) contains exact 11a1 base-change newform", has11a1BC))

      (* 5. D = -7: level p_2 (dim 0), level (2)*p_7 (norm 28, exact 14a1 BC!), and norm 44 (2.0.7.1-44.1-a) *)
      val k7 = Nf.init {poly = QuadField.poly (z ~7), prec = 64, partialMaxOrder = false}
      val p7_2s = primesAbove (k7, 2)
      val p7_2 = List.nth (p7_2s, 0)
      val p7_7 = firstPrimeAbove (k7, 7) (* ramified, norm 7 *)
      val p7_3 = firstPrimeAbove (k7, 3) (* inert, norm 9 *)
      val p7_11 = firstPrimeAbove (k7, 11) (* splits, norm 11 *)
      val sp7_2 = BM.fromField {field = k7, level = p7_2, weight = 2, budget = bud}
      val p7_28 = Ideal.mul (k7, Ideal.fromInt (k7, z 2), p7_7)
      val sp7_28 = BM.fromField {field = k7, level = p7_28, weight = 2, budget = bud}
      val t7_3 = BM.heckeOperator (sp7_28, p7_3)
      val t7_11 = BM.heckeOperator (sp7_28, p7_11)
      val w7_7 = BM.atkinLehner (sp7_28, p7_7)
      val nf7_28 = hd (BM.newformDecomposition (sp7_28, [p7_3]))
      (* Non-base-change norm 44 (2.0.7.1-44.1-a): 2 conjugate ideals of dim 1! *)
      val idls44 = Vector.sub (Ideal.list (k7, 44), 43)
      val nonZero44Count = List.length (List.filter (fn idl =>
        BM.cuspidalDimension (BM.fromField {field = k7, level = idl, weight = 2, budget = bud}) = 1) idls44)

      (* 6. D = -8: level p_3 (dim 0), level p_2^5 (norm 32, 2.0.8.1-32.1-a), and level p_3*p_17 (norm 51) *)
      val k8 = Nf.init {poly = QuadField.poly (z ~8), prec = 64, partialMaxOrder = false}
      val p8_2 = firstPrimeAbove (k8, 2)
      val p8_3 = firstPrimeAbove (k8, 3)
      val p8_11 = firstPrimeAbove (k8, 11)
      val sp8_3 = BM.fromField {field = k8, level = p8_3, weight = 2, budget = bud}
      val p8_32 = Ideal.pow (k8, p8_2, z 5)
      val sp8_32 = BM.fromField {field = k8, level = p8_32, weight = 2, budget = bud}
      val t8_3 = BM.heckeOperator (sp8_32, p8_3)
      val t8_11 = BM.heckeOperator (sp8_32, p8_11)
      val w8_32 = BM.atkinLehner (sp8_32, p8_2)
      val nf8_32 = hd (BM.newformDecomposition (sp8_32, [p8_3]))
      (* Norm 51 (p_3 * p_17, 2.0.8.1-51.1-a): 2 conjugate ideals of dim 1! *)
      val idls51 = Vector.sub (Ideal.list (k8, 51), 50)
      val nonZero51Count = List.length (List.filter (fn idl =>
        BM.cuspidalDimension (BM.fromField {field = k8, level = idl, weight = 2, budget = bud}) = 1) idls51)
    in
      Expect.eq Int.toString ("Bianchi D=-7 p_2 cuspidalDim = 0", 0, fn () => BM.cuspidalDimension sp7_2);
      Expect.eq Int.toString ("Bianchi D=-7 norm 28 (14a1 BC) cuspidalDim = 1", 1,
        fn () => BM.cuspidalDimension sp7_28);
      Expect.that ("Bianchi D=-7 norm 28 T_p9 * T_p11 = T_p11 * T_p9",
        RM.mul (t7_3, t7_11) = RM.mul (t7_11, t7_3));
      Expect.that ("Bianchi D=-7 norm 28 W_p7^2 = I", RM.mul (w7_7, w7_7) = RM.identity 1);
      Expect.eq R.toString ("Bianchi D=-7 norm 28 a_p9 = -2 (14a1 BC)", R.fromInt ~2,
        fn () => valOf (#eigenvalue nf7_28 p7_3));
      Expect.eq R.toString ("Bianchi D=-7 norm 28 a_p11 = 0 (14a1 BC)", R.zero,
        fn () => valOf (#eigenvalue nf7_28 p7_11));
      Expect.eq Int.toString ("Bianchi D=-7 norm 44 has 2 conjugate dim-1 ideals (2.0.7.1-44.1-a)",
        2, fn () => nonZero44Count);
      Expect.eq Int.toString ("Bianchi D=-8 p_3 cuspidalDim = 0", 0, fn () => BM.cuspidalDimension sp8_3);
      Expect.eq Int.toString ("Bianchi D=-8 norm 32 (2.0.8.1-32.1-a) cuspidalDim = 1", 1,
        fn () => BM.cuspidalDimension sp8_32);
      Expect.that ("Bianchi D=-8 norm 32 T_p3 * T_p11 = T_p11 * T_p3",
        RM.mul (t8_3, t8_11) = RM.mul (t8_11, t8_3));
      Expect.that ("Bianchi D=-8 norm 32 W_32^2 = I", RM.mul (w8_32, w8_32) = RM.identity 1);
      Expect.eq R.toString ("Bianchi D=-8 norm 32 a_p3 = 0 (CM y^2=x^3+x)", R.zero,
        fn () => valOf (#eigenvalue nf8_32 p8_3));
      Expect.eq R.toString ("Bianchi D=-8 norm 32 a_p11 = 0 (CM y^2=x^3+x)", R.zero,
        fn () => valOf (#eigenvalue nf8_32 p8_11));
      Expect.eq Int.toString ("Bianchi D=-8 norm 51 has 2 conjugate dim-1 ideals (2.0.8.1-51.1-a)",
        2, fn () => nonZero51Count)
    end

  (* ---- 3. AlgMF (H151) tests ---- *)

  fun testAlgMF () : unit =
    let
      val bud = MathBudget.default

      (* 1. Binary lattice of disc 23: [[2, 1], [1, 12]] -> 2 classes, |Aut| = 4, 2; a_2 = -1, a_3 = -1 *)
      val g23 = intMat [[2, 1], [1, 12]]
      val sp23 =
        case AM.orthogonalSpace {gram = g23, weight = 0, character = NONE, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => raise Fail "disc 23 binary genus should be decided"
      val t23_2 = AM.heckeOperator (sp23, z 2)
      val t23_3 = AM.heckeOperator (sp23, z 3)
      val eigs23 = AM.eigenformDecomposition (sp23, [z 2])
      val () =
        (Expect.eq Int.toString ("AlgMF rk=2 disc=23 genusSize = 2", 2, fn () => AM.genusSize sp23);
         Expect.eq R.toString ("AlgMF rk=2 disc=23 mass = 3/4", q (3, 4), fn () => AM.mass sp23);
         Expect.that ("AlgMF rk=2 disc=23 T_2 self-adjoint", AM.isSelfAdjoint (sp23, t23_2));
         Expect.that ("AlgMF rk=2 disc=23 T_3 self-adjoint", AM.isSelfAdjoint (sp23, t23_3));
         Expect.that ("AlgMF rk=2 disc=23 T_2 * T_3 = T_3 * T_2", RM.mul (t23_2, t23_3) = RM.mul (t23_3, t23_2));
         Expect.eq Int.toString ("AlgMF rk=2 disc=23 1 cuspidal eigenform", 1, fn () => List.length eigs23);
         Expect.eq R.toString ("AlgMF rk=2 disc=23 a_2 = -1 (eta(q)*eta(q^23))", R.fromInt ~1,
           fn () => valOf (#eigenvalue (hd eigs23) (z 2)));
         Expect.eq R.toString ("AlgMF rk=2 disc=23 a_3 = -1", R.fromInt ~1,
           fn () => valOf (#eigenvalue (hd eigs23) (z 3))))

      (* 2. Ternary lattice diag(1, 1, 11) (disc 11) + Gross even ternary lattice of half-disc 11 (Jacquet-Langlands <-> BrandtMod/ModForm 11a1) *)
      val g3_11 = intMat [[1, 0, 0], [0, 1, 0], [0, 0, 11]]
      val sp3_11 =
        case AM.orthogonalSpace {gram = g3_11, weight = 0, character = NONE, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => raise Fail "diag(1,1,11) genus should be decided"
      val t3_11_3 = AM.heckeOperator (sp3_11, z 3)
      val t3_11_5 = AM.heckeOperator (sp3_11, z 5)
      val gGross11 = intMat [[2, 0, 0], [0, 2, 1], [0, 1, 6]]
      val spGross11 =
        case AM.orthogonalSpace {gram = gGross11, weight = 0, character = NONE, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => raise Fail "Gross ternary disc 11 genus should be decided"
      val tg3 = AM.heckeOperator (spGross11, z 3)
      val tg5 = AM.heckeOperator (spGross11, z 5)
      val tg7 = AM.heckeOperator (spGross11, z 7)
      val eigsGross11 = AM.eigenformDecomposition (spGross11, [z 3])
      fun matTrace (m : RM.t) : R.t =
        let
          val n = RM.rows m
          fun loop (i, acc) = if i >= n then acc else loop (i + 1, R.+ (acc, RM.sub (m, i, i)))
        in
          loop (0, R.zero)
        end
      val bm11 = BrandtMod.init {disc = z 11, level = z 1, weight = 2}
      val bmTr3 = matTrace (BrandtMod.heckeOperator (bm11, 3))
      val bmTr5 = matTrace (BrandtMod.heckeOperator (bm11, 5))
      val bmTr7 = matTrace (BrandtMod.heckeOperator (bm11, 7))
      val () =
        (Expect.that ("AlgMF rk=3 diag(1,1,11) genusSize >= 2", AM.genusSize sp3_11 >= 2);
         Expect.that ("AlgMF rk=3 diag(1,1,11) T_3 self-adjoint", AM.isSelfAdjoint (sp3_11, t3_11_3));
         Expect.that ("AlgMF rk=3 diag(1,1,11) T_5 self-adjoint", AM.isSelfAdjoint (sp3_11, t3_11_5));
         Expect.that ("AlgMF rk=3 diag(1,1,11) T_3 * T_5 = T_5 * T_3",
           RM.mul (t3_11_3, t3_11_5) = RM.mul (t3_11_5, t3_11_3));
         Expect.eq Int.toString ("AlgMF Gross rk=3 half-disc=11 genusSize = 2 (= BrandtMod h)",
           BrandtMod.classNumber bm11, fn () => AM.genusSize spGross11);
         Expect.that ("AlgMF Gross rk=3 T_3 self-adjoint", AM.isSelfAdjoint (spGross11, tg3));
         Expect.that ("AlgMF Gross rk=3 T_5 self-adjoint", AM.isSelfAdjoint (spGross11, tg5));
         Expect.that ("AlgMF Gross rk=3 T_3 * T_5 = T_5 * T_3", RM.mul (tg3, tg5) = RM.mul (tg5, tg3));
         Expect.eq R.toString ("AlgMF Gross rk=3 tr(T_3) = tr(BrandtMod B(3))", bmTr3, fn () => matTrace tg3);
         Expect.eq R.toString ("AlgMF Gross rk=3 tr(T_5) = tr(BrandtMod B(5))", bmTr5, fn () => matTrace tg5);
         Expect.eq R.toString ("AlgMF Gross rk=3 tr(T_7) = tr(BrandtMod B(7))", bmTr7, fn () => matTrace tg7);
         Expect.eq Int.toString ("AlgMF Gross rk=3 1 cuspidal eigenform (11a1)", 1, fn () => List.length eigsGross11);
         Expect.eq R.toString ("AlgMF Gross rk=3 a_3 = -1 (11a1)", R.fromInt ~1,
           fn () => valOf (#eigenvalue (hd eigsGross11) (z 3)));
         Expect.eq R.toString ("AlgMF Gross rk=3 a_5 = 1 (11a1)", R.fromInt 1,
           fn () => valOf (#eigenvalue (hd eigsGross11) (z 5)));
         Expect.eq R.toString ("AlgMF Gross rk=3 a_7 = -2 (11a1)", R.fromInt ~2,
           fn () => valOf (#eigenvalue (hd eigsGross11) (z 7))))

      (* 3. Quaternary even lattice of discriminant 49 (1 class) *)
      val g49 = intMat [
        [2, 1, 0, 0],
        [1, 4, 0, 0],
        [0, 0, 2, 1],
        [0, 0, 1, 4]
      ]
      val sp49 =
        case AM.orthogonalSpace {gram = g49, weight = 0, character = NONE, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => raise Fail "disc 49 quaternary genus should be decided"
      val t49_2 = AM.heckeOperator (sp49, z 2)
      val () =
        (Expect.eq Int.toString ("AlgMF rk=4 disc=49 genusSize = 1", 1, fn () => AM.genusSize sp49);
         Expect.eq Int.toString ("AlgMF rk=4 disc=49 cuspidalDim = 0", 0, fn () => RM.rows (AM.cuspidalSubspace sp49));
         Expect.eq R.toString ("AlgMF rk=4 disc=49 T_2 = [9]", R.fromInt 9, fn () => RM.sub (t49_2, 0, 0)))

      (* 4. Quaternary even lattice of discriminant 121 (3 classes: |Aut| = 24, 32, 72; mass = 25/288) *)
      val g121 = intMat [
        [2, 1, 0, 0],
        [1, 6, 0, 0],
        [0, 0, 2, 1],
        [0, 0, 1, 6]
      ]
      val sp121 =
        case AM.orthogonalSpace {gram = g121, weight = 0, character = NONE, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => raise Fail "disc 121 quaternary genus should be decided"
      val auts121 = sortInfList (Vector.foldr op:: [] (AM.automorphismOrders sp121))
      val t121_2 = AM.heckeOperator (sp121, z 2)
      val t121_3 = AM.heckeOperator (sp121, z 3)
      val t121_5 = AM.heckeOperator (sp121, z 5)
      val t121_22 = AM.heckeOperatorK (sp121, z 2, 2)
      val eigs121 = AM.eigenformDecomposition (sp121, [z 2, z 3])
      val () =
        (Expect.eq Int.toString ("AlgMF rk=4 disc=121 genusSize = 3", 3, fn () => AM.genusSize sp121);
         Expect.that ("AlgMF rk=4 disc=121 sorted |Aut| = [24, 32, 72]",
           auts121 = [z 24, z 32, z 72]);
         Expect.eq R.toString ("AlgMF rk=4 disc=121 mass = 25/288", q (25, 288), fn () => AM.mass sp121);
         Expect.that ("AlgMF rk=4 disc=121 T_2 self-adjoint", AM.isSelfAdjoint (sp121, t121_2));
         Expect.that ("AlgMF rk=4 disc=121 T_3 self-adjoint", AM.isSelfAdjoint (sp121, t121_3));
         Expect.that ("AlgMF rk=4 disc=121 T_5 self-adjoint", AM.isSelfAdjoint (sp121, t121_5));
         Expect.that ("AlgMF rk=4 disc=121 T_{2,2} self-adjoint", AM.isSelfAdjoint (sp121, t121_22));
         Expect.that ("AlgMF rk=4 disc=121 T_2 * T_3 = T_3 * T_2",
           RM.mul (t121_2, t121_3) = RM.mul (t121_3, t121_2));
         Expect.that ("AlgMF rk=4 disc=121 T_2 * T_5 = T_5 * T_2",
           RM.mul (t121_2, t121_5) = RM.mul (t121_5, t121_2));
         Expect.that ("AlgMF rk=4 disc=121 T_2 * T_{2,2} = T_{2,2} * T_2",
           RM.mul (t121_2, t121_22) = RM.mul (t121_22, t121_2));
         Expect.eq Int.toString ("AlgMF rk=4 disc=121 2 cuspidal dimensions", 2,
           fn () => List.foldl (fn (e, s) => s + #dimension e) 0 eigs121))

      (* 5. Definite unitary space over Z[i] (D = -4): diag(1, 5) *)
      val hUnit : (R.t * R.t) vector vector = Vector.fromList [
        Vector.fromList [(R.fromInt 1, R.zero), (R.zero, R.zero)],
        Vector.fromList [(R.zero, R.zero), (R.fromInt 5, R.zero)]
      ]
      val spUnit =
        case AM.unitarySpace {hermitianGram = hUnit, disc = z ~4, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => raise Fail "unitary diag(1,5) over Z[i] should be decided"
      val tu3 = AM.heckeOperator (spUnit, z 3)
      val tu7 = AM.heckeOperator (spUnit, z 7)
      val () =
        (Expect.that ("AlgMF unitary diag(1,5) genusSize >= 1", AM.genusSize spUnit >= 1);
         Expect.that ("AlgMF unitary diag(1,5) T_3 self-adjoint", AM.isSelfAdjoint (spUnit, tu3));
         Expect.that ("AlgMF unitary diag(1,5) T_7 self-adjoint", AM.isSelfAdjoint (spUnit, tu7));
         Expect.that ("AlgMF unitary diag(1,5) T_3 * T_7 = T_7 * T_3",
           RM.mul (tu3, tu7) = RM.mul (tu7, tu3)))

      (* 6. Budget cap returns MathError.Undetermined cleanly inside 16 MiB *)
      val tightBudget : MathBudget.t = {
        maxBits = 256, maxDegree = 8, maxMatrixDim = 1, maxSeriesTerms = 16,
        maxIters = 1, maxFactorWork = 100, maxDataBytes = 1024
      }
      val capRes = AM.orthogonalSpace {gram = g121, weight = 0, character = NONE, budget = tightBudget}
      val isUndet =
        case capRes of
          MathError.Undetermined _ => true
        | MathError.Decided _ => false
    in
      Expect.that ("AlgMF tight budget returns Undetermined cleanly", isUndet)
    end

  (* ---- 4. AdmissibleGL2 (H152) tests ---- *)

  fun testAdmissibleGL2 () : unit =
    let
      fun polyFromInts (cs : int list) : RP.t =
        RP.fromCoeffs (Vector.fromList (List.map R.fromInt cs))

      fun checkRootSign (tag : string, pi : AG.t, expSign : int) =
        case AG.localRootNumber 64 pi of
          NONE => Expect.that (tag ^ " rootNumber should be SOME", false)
        | SOME w =>
            let val re = ComplexBall.re w in
              Expect.that (tag ^ " rootNumber = " ^ Int.toString expSign,
                RealBall.containsInt (re, z expSign) andalso ComplexBall.containsZero (ComplexBall.fromRealBall (ComplexBall.im w)))
            end

      (* 1. 11a1 via localComponent AND localComponentFromModForm *)
      val g11 = ZnStar.init (z 11)
      val triv11 = ZnStar.conreyChar (g11, z 1)
      val sp11 = ModForm.init ({level = 11, weight = R.fromInt 2, nebentypus = (g11, triv11)}, ModForm.NewCuspidal)
      val f11 = hd (ModForm.eigenBasis sp11)
      val pi11_11 = AG.localComponentFromModForm (sp11, f11, z 11)
      val wd11_11 = valOf (AG.weilDeligne pi11_11)
      val pi11_2 = AG.localComponentFromModForm (sp11, f11, z 2)
      val pi11_3 = AG.localComponentFromModForm (sp11, f11, z 3)
      val pi11_5 = AG.localComponentFromModForm (sp11, f11, z 5)

      val () =
        (Expect.that ("11a1 at p=11 isSteinberg", AG.isSteinberg pi11_11);
         Expect.that ("11a1 at p=11 isSpecial", AG.isSpecial pi11_11);
         Expect.eq Int.toString ("11a1 at p=11 conductorExponent = 1", 1, fn () => AG.conductorExponent pi11_11);
         Expect.that ("11a1 at p=11 hasNonzeroMonodromy", AG.hasNonzeroMonodromy pi11_11);
         Expect.that ("11a1 at p=11 eulerFactor = 1 - T", AG.eulerFactor pi11_11 = polyFromInts [1, ~1]);
         checkRootSign ("11a1 at p=11", pi11_11, ~1);
         Expect.eq Int.toString ("11a1 WD p=11 artinConductor = 1", 1, fn () => LocalGalRep.artinConductor wd11_11);
         Expect.eq Int.toString ("11a1 WD p=11 inertiaDim = 2", 2, fn () => LocalGalRep.inertiaDim wd11_11);
         Expect.eq Int.toString ("11a1 WD p=11 inertiaMonodromyDim = 1", 1, fn () => LocalGalRep.inertiaMonodromyDim wd11_11);
         Expect.that ("11a1 at p=2 isUnramified PS", AG.isUnramified pi11_2 andalso AG.isPrincipalSeries pi11_2);
         Expect.that ("11a1 at p=2 eulerFactor = 1 + 2T + 2T^2", AG.eulerFactor pi11_2 = polyFromInts [1, 2, 2]);
         Expect.that ("11a1 at p=3 eulerFactor = 1 + T + 3T^2", AG.eulerFactor pi11_3 = polyFromInts [1, 1, 3]);
         Expect.that ("11a1 at p=5 eulerFactor = 1 - T + 5T^2", AG.eulerFactor pi11_5 = polyFromInts [1, ~1, 5]))

      (* 2. 14a1 at p = 2 and p = 7 (both Steinberg) *)
      val g14 = ZnStar.init (z 14)
      val triv14 = ZnStar.conreyChar (g14, z 1)
      val sp14 = ModForm.init ({level = 14, weight = R.fromInt 2, nebentypus = (g14, triv14)}, ModForm.NewCuspidal)
      val f14 = hd (ModForm.eigenBasis sp14)
      val pi14_2 = AG.localComponentFromModForm (sp14, f14, z 2)
      val pi14_7 = AG.localComponentFromModForm (sp14, f14, z 7)
      val () =
        (Expect.that ("14a1 at p=2 isSteinberg", AG.isSteinberg pi14_2);
         Expect.that ("14a1 at p=2 eulerFactor = 1 + T", AG.eulerFactor pi14_2 = polyFromInts [1, 1]);
         checkRootSign ("14a1 at p=2", pi14_2, 1);
         Expect.that ("14a1 at p=7 isSteinberg", AG.isSteinberg pi14_7);
         Expect.that ("14a1 at p=7 eulerFactor = 1 - T", AG.eulerFactor pi14_7 = polyFromInts [1, ~1]);
         checkRootSign ("14a1 at p=7", pi14_7, ~1))

      (* 3. 20a1 at p = 2 (c = 2 supercuspidal vs twist of PS/Steinberg) and p = 5 (Steinberg) *)
      val g20 = ZnStar.init (z 20)
      val triv20 = ZnStar.conreyChar (g20, z 1)
      val sp20 = ModForm.init ({level = 20, weight = R.fromInt 2, nebentypus = (g20, triv20)}, ModForm.NewCuspidal)
      val f20 = hd (ModForm.eigenBasis sp20)
      val pi20_2 = AG.localComponentFromModForm (sp20, f20, z 2)
      val pi20_5 = AG.localComponentFromModForm (sp20, f20, z 5)
      val piTwistPS = AG.localComponent {
        prime = z 2, level = z 20, weight = 2, nebentypusConductor = z 1,
        ap = R.zero, apCharPoly = NONE, atkinLehnerSign = NONE, minimalTwistLevel = SOME (z 5)
      }
      val piTwistSt = AG.localComponent {
        prime = z 2, level = z 20, weight = 2, nebentypusConductor = z 1,
        ap = R.zero, apCharPoly = NONE, atkinLehnerSign = NONE, minimalTwistLevel = SOME (z 10)
      }
      val () =
        (Expect.that ("20a1 at p=2 isSupercuspidal (DihedralUnramified)",
           AG.isSupercuspidal pi20_2 andalso AG.supercuspidalKind pi20_2 = SOME AG.DihedralUnramified);
         Expect.eq Int.toString ("20a1 at p=2 conductor = 2", 2, fn () => AG.conductorExponent pi20_2);
         Expect.that ("20a1 at p=2 eulerFactor = 1", AG.eulerFactor pi20_2 = RP.one);
         Expect.that ("20a1 at p=5 isSteinberg", AG.isSteinberg pi20_5);
         Expect.that ("c=2, c_min=0 -> PrincipalSeries twist", AG.isPrincipalSeries piTwistPS andalso not (AG.isMinimal piTwistPS));
         Expect.that ("c=2, c_min=1 -> Special twist (N<>0)", AG.isSpecial piTwistSt andalso AG.hasNonzeroMonodromy piTwistSt))

      (* 4. 27a1 at p = 3 (dihedral ramified supercuspidal, c = 3, minimal, L_3 = 1, N = 0) *)
      val pi27_3 = AG.localComponent {
        prime = z 3, level = z 27, weight = 2, nebentypusConductor = z 1,
        ap = R.zero, apCharPoly = NONE, atkinLehnerSign = SOME 1, minimalTwistLevel = SOME (z 27)
      }
      val wd27 = valOf (AG.weilDeligne pi27_3)
      val () =
        (Expect.that ("27a1 at p=3 DihedralRamified SC",
           AG.isSupercuspidal pi27_3 andalso AG.supercuspidalKind pi27_3 = SOME AG.DihedralRamified);
         Expect.eq Int.toString ("27a1 at p=3 conductor = 3", 3, fn () => AG.conductorExponent pi27_3);
         Expect.that ("27a1 at p=3 isMinimal", AG.isMinimal pi27_3);
         Expect.that ("27a1 at p=3 eulerFactor = 1", AG.eulerFactor pi27_3 = RP.one);
         Expect.that ("27a1 at p=3 monodromy N = 0", not (AG.hasNonzeroMonodromy pi27_3));
         Expect.eq Int.toString ("27a1 WD p=3 artinConductor = 3", 3, fn () => LocalGalRep.artinConductor wd27))

      (* 5. 32a1 at p = 2 (dihedral ramified supercuspidal, c = 5, minimal, L_2 = 1) *)
      val pi32_2 = AG.localComponent {
        prime = z 2, level = z 32, weight = 2, nebentypusConductor = z 1,
        ap = R.zero, apCharPoly = NONE, atkinLehnerSign = SOME 1, minimalTwistLevel = SOME (z 32)
      }
      val wd32 = valOf (AG.weilDeligne pi32_2)
      val () =
        (Expect.that ("32a1 at p=2 DihedralRamified SC",
           AG.isSupercuspidal pi32_2 andalso AG.supercuspidalKind pi32_2 = SOME AG.DihedralRamified);
         Expect.eq Int.toString ("32a1 at p=2 conductor = 5", 5, fn () => AG.conductorExponent pi32_2);
         Expect.that ("32a1 at p=2 isMinimal", AG.isMinimal pi32_2);
         Expect.that ("32a1 at p=2 eulerFactor = 1", AG.eulerFactor pi32_2 = RP.one);
         Expect.eq Int.toString ("32a1 WD p=2 artinConductor = 5", 5, fn () => LocalGalRep.artinConductor wd32))

      (* 6. 49a1 at p = 7 (c = 2: CM supercuspidal via ModForm AND twist of unram PS when c_min = 0) *)
      val g49 = ZnStar.init (z 49)
      val triv49 = ZnStar.conreyChar (g49, z 1)
      val sp49 = ModForm.init ({level = 49, weight = R.fromInt 2, nebentypus = (g49, triv49)}, ModForm.NewCuspidal)
      val f49 = hd (ModForm.eigenBasis sp49)
      val pi49_7 = AG.localComponentFromModForm (sp49, f49, z 7)
      val pi49_tw = AG.localComponent {
        prime = z 7, level = z 49, weight = 12, nebentypusConductor = z 1,
        ap = R.zero, apCharPoly = NONE, atkinLehnerSign = NONE, minimalTwistLevel = SOME (z 1)
      }
      val () =
        (Expect.eq Int.toString ("49a1 at p=7 conductor = 2", 2, fn () => AG.conductorExponent pi49_7);
         Expect.that ("49a1 at p=7 isSupercuspidal (CM by -7)",
           AG.isSupercuspidal pi49_7 andalso AG.supercuspidalKind pi49_7 = SOME AG.DihedralRamified);
         Expect.that ("49a1 at p=7 eulerFactor = 1", AG.eulerFactor pi49_7 = RP.one);
         Expect.that ("Delta x chi_-7 at p=7 isPrincipalSeries twist",
           AG.isPrincipalSeries pi49_tw andalso AG.minimalTwistConductor pi49_tw = 0))

      (* 7. Gamma_1(13) weight-2 Nebentypus newform at p = 13: ramified PS with c = 1, L_13(T) = 1 - a_13*T *)
      val pi13 = AG.localComponent {
        prime = z 13, level = z 13, weight = 2, nebentypusConductor = z 13,
        ap = R.fromInt 3, apCharPoly = NONE, atkinLehnerSign = NONE, minimalTwistLevel = SOME (z 13)
      }
      val wd13 = valOf (AG.weilDeligne pi13)
      val () =
        (Expect.that ("Gamma_1(13) at p=13 isPrincipalSeries (ramified)",
           AG.isPrincipalSeries pi13 andalso not (AG.isUnramified pi13));
         Expect.eq Int.toString ("Gamma_1(13) at p=13 conductor = 1", 1, fn () => AG.conductorExponent pi13);
         Expect.eq Int.toString ("Gamma_1(13) at p=13 centralCharConductor = 1", 1,
           fn () => AG.centralCharacterConductor pi13);
         Expect.that ("Gamma_1(13) at p=13 eulerFactor = 1 - 3T",
           AG.eulerFactor pi13 = polyFromInts [1, ~3]);
         Expect.that ("Gamma_1(13) at p=13 monodromy N = 0", not (AG.hasNonzeroMonodromy pi13));
         Expect.eq Int.toString ("Gamma_1(13) WD p=13 artinConductor = 1", 1, fn () => LocalGalRep.artinConductor wd13);
         Expect.eq Int.toString ("Gamma_1(13) WD p=13 inertiaMonodromyDim = 1", 1,
           fn () => LocalGalRep.inertiaMonodromyDim wd13))

      (* 8. Direct constructors and error checks *)
      val stDir = AG.steinberg {prime = z 11, sign = 1, weight = 2}
      val psDir = AG.principalSeries {
        prime = z 5,
        chi1 = LocalGalRep.unramifiedCharRat (z 5, R.fromInt 2),
        chi2 = LocalGalRep.tameChar (z 5, ComplexBall.one, 4, 1)
      }
      val qf3 = LocalField.fromIntPoly (z 3, IP.fromCoeffs (Vector.fromList [z 3, z 0, z 1]), PadicExt.FreePrec 20)
      val scDir = AG.dihedralSupercuspidal {
        prime = z 3, quadField = qf3, condExp = 2, centralCharCond = 0,
        frobVal = ComplexBall.one, unitPhase = fn _ => R.zero
      }
    in
      Expect.that ("direct steinberg matches 11a1", AG.isSteinberg stDir andalso AG.eulerFactor stDir = polyFromInts [1, ~1]);
      Expect.that ("direct principalSeries c = 1", AG.isPrincipalSeries psDir andalso AG.conductorExponent psDir = 1);
      Expect.that ("direct dihedralSupercuspidal c = 3",
        AG.isSupercuspidal scDir andalso AG.conductorExponent scDir = 3 andalso
        AG.supercuspidalKind scDir = SOME AG.DihedralRamified);
      expectErr ("AdmissibleGL2 composite prime -> NotPrime", MathError.NotPrime,
        fn () => AG.steinberg {prime = z 9, sign = 1, weight = 2});
      expectErr ("HilbertMF imaginary field -> Domain", MathError.Domain,
        fn () => HM.hilbertSpace {
          field = Nf.init {poly = QuadField.poly (z ~4), prec = 64, partialMaxOrder = false},
          level = Ideal.fromInt (Nf.init {poly = QuadField.poly (z ~4), prec = 64, partialMaxOrder = false}, z 1),
          weight = [2, 2], budget = MathBudget.default
        });
      expectErr ("BianchiMF bad weight -> Unsupported", MathError.Unsupported,
        fn () => BM.bianchiSpace {
          disc = z ~4,
          level = Ideal.fromInt (Nf.init {poly = QuadField.poly (z ~4), prec = 64, partialMaxOrder = false}, z 1),
          weight = 4, budget = MathBudget.default
        });
      expectErr ("AlgMF non-prime p=4 -> NotPrime", MathError.NotPrime,
        fn () =>
          case AM.orthogonalSpace {gram = intMat [[2, 1], [1, 12]], weight = 0, character = NONE, budget = MathBudget.default} of
            MathError.Decided s => ignore (AM.heckeOperator (s, z 4))
          | MathError.Undetermined _ => ())
    end

  val tests =
    Test.describe "math/modform/modform_p7_part2"
      [Test.it "hilbert-mf-sqrt5" testHilbertSqrt5,
       Test.it "hilbert-mf-sqrt2-sqrt3-odd" testHilbertSqrt2And3AndOdd,
       Test.it "bianchi-mf-five-euclidean" testBianchiFiveEuclideanFields,
       Test.it "alg-mf-orthogonal-unitary" testAlgMF,
       Test.it "admissible-gl2-lmfdb" testAdmissibleGL2]
end

structure ModFormP7Part2TestMain =
  Main (struct val name = "math/modform/modform_p7_part2" val tests = ModFormP7Part2Test.tests end)
val () = ModFormP7Part2TestMain.main ()
