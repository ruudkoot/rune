(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* Pillar 5 acceptance tests for ModDed generic Dedekind modules (Magma V2.30 H61) cross-checked vs PARI/GP. *)

structure ModDedTest =
struct
  structure R = Rational
  structure MD = ModDed

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun descPoly (cs : int list) : IntPoly.t = IntPoly.fromDescCoeffs (List.map z cs)

  fun constNf (k : Nf.t, n : int) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const (R.fromInt n))

  fun algNf (k : Nf.t, cs : int list) : Nf.elt =
    Nf.algToBasis (k, RatPoly.fromCoeffs (Vector.fromList (List.map R.fromInt cs)))

  fun rowVec (xs : Nf.elt list) : Nf.elt vector = Vector.fromList xs

  fun pmOf (rows : Nf.elt list list, idls : Ideal.t list) : (Nf.elt, Ideal.t) MD.pseudo_mat =
    {rows = Vector.fromList (List.map rowVec rows), ideals = Vector.fromList idls}

  fun ratListStr (rs : R.t list) : string =
    "[" ^ String.concatWith ", " (List.map R.toString rs) ^ "]"

  fun testHnfAndSteinitzOverSqrtNeg5 () =
    (* Q(sqrt(-5)) has class number 2; P2 = (2, 1+sqrt(-5)) is non-principal *)
    let
      val bnf5 = Bnf.certify (Bnf.init {poly = descPoly [1, 0, 5], prec = 128, tech = NONE})
      val k = Bnf.nf bnf5
      val dom = MD.bnfDomain bnf5
      val prs2 = Ideal.primeDec (k, z 2, NONE)
      val prs3 = Ideal.primeDec (k, z 3, NONE)
      val p2 = Ideal.fromPrime (k, List.hd prs2)
      val p3a = Ideal.fromPrime (k, List.nth (prs3, 0))
      val p3b = Ideal.fromPrime (k, List.nth (prs3, 1))
      val ok = Ideal.fromInt (k, z 1)
      val e0 = constNf (k, 0)
      val e1 = constNf (k, 1)
      val e2 = constNf (k, 2)
      val sq5 = algNf (k, [0, 1])

      (* Cross-check vs PARI nfhnf (transposed to global row convention):
         PARI A = [1, 2, 1; 0, 1, x] with col ideals [I2, I3a, I3b] => row pm A^T with row ideals [I2, I3a, I3b] *)
      val pmPari = pmOf ([[e1, e0], [e2, e1], [e1, sq5]], [p2, p3a, p3b])
      val hPari = MD.pseudoHnf (dom, pmPari)
      val hNorms = List.tabulate (Vector.length (#ideals hPari), fn i =>
        Ideal.norm (k, Vector.sub (#ideals hPari, i)))
      val () = Expect.eq ratListStr ("pari-nfhnf-norms", [R.one, R.one], fn () => hNorms)
      val () = Expect.that ("hnf-idempotent",
        MD.equal (MD.fromPseudoMat (dom, hPari),
                  MD.fromPseudoMat (dom, MD.pseudoHnf (dom, hPari))))

      (* Non-free vs Free projective modules via Steinitz class! *)
      val modNonFree = MD.fromPseudoMat (dom, pmOf ([[e1, e0], [e0, e1]], [p2, ok]))
      val () = Expect.eq Int.toString ("nonfree-rank", 2, fn () => MD.rank modNonFree)
      val () = Expect.that ("nonfree-isFree-false", not (MD.isFree modNonFree))
      val () = Expect.that ("nonfree-steinitz-nonprinc",
        not (Option.isSome (#isPrincipal (#dedekind dom) (MD.steinitzClass modNonFree))))

      (* Steinitz miracle: P2 (+) P2 IS FREE over O_K because P2^2 = (2) is principal! *)
      val pmP2P2 = pmOf ([[e1, e0], [e0, e1]], [p2, p2])
      val modFree = MD.fromPseudoMat (dom, pmP2P2)
      val () = Expect.eq Int.toString ("p2p2-rank", 2, fn () => MD.rank modFree)
      val () = Expect.that ("p2p2-isFree-true", MD.isFree modFree)
      val (stPm, stIdl) = MD.steinitzForm (dom, pmP2P2)
      val () = Expect.that ("steinitz-preserves-module",
        MD.equal (modFree, MD.fromPseudoMat (dom, stPm)))
      val () = Expect.that ("steinitz-first-ideal-is-ok", Vector.sub (#ideals stPm, 0) = ok)
      val () = Expect.that ("steinitz-class-is-p2sq", stIdl = Ideal.mul (k, p2, p2))
    in
      ()
    end

  fun testAscendingSnfPariCrossCheck () =
    (* Cross-checked against live PARI/GP nfsnf on Q(sqrt(-5)) *)
    let
      val bnf5 = Bnf.certify (Bnf.init {poly = descPoly [1, 0, 5], prec = 128, tech = NONE})
      val k = Bnf.nf bnf5
      val dom = MD.bnfDomain bnf5
      val p2 = Ideal.fromPrime (k, List.hd (Ideal.primeDec (k, z 2, NONE)))
      val p3a = Ideal.fromPrime (k, List.hd (Ideal.primeDec (k, z 3, NONE)))
      val ok = Ideal.fromInt (k, z 1)
      val e0 = constNf (k, 0)
      val e1 = constNf (k, 1)
      val e2 = constNf (k, 2)
      val e3 = constNf (k, 3)
      val e6 = constNf (k, 6)

      (* Case 1: diag(2, 3) with [p2, p3a] <= [p2, p3a] -> ascending divisors norms [1, 36] (PARI: [36, 1]) *)
      val amb1 = pmOf ([[e1, e0], [e0, e1]], [p2, p3a])
      val sub1 = pmOf ([[e2, e0], [e0, e3]], [p2, p3a])
      val snf1 = MD.pseudoSnf (dom, amb1, sub1)
      val allNorms1 = List.map (fn i => Ideal.norm (k, i)) (#allDivisors snf1)
      val invNorms1 = List.map (fn i => Ideal.norm (k, i)) (#invariantFactors snf1)
      val () = Expect.eq ratListStr ("snf1-all-norms", [R.one, R.fromInt 36], fn () => allNorms1)
      val () = Expect.eq ratListStr ("snf1-inv-norms", [R.fromInt 36], fn () => invNorms1)

      (* Case 2: transpose of PARI C=[1,2;0,6] with [I2, I3a] inside O_K^2 -> ascending norms [2, 108] (PARI: [108, 2]) *)
      val amb2 = pmOf ([[e1, e0], [e0, e1]], [ok, ok])
      val sub2 = pmOf ([[e1, e0], [e2, e6]], [p2, p3a])
      val snf2 = MD.pseudoSnf (dom, amb2, sub2)
      val invNorms2 = List.map (fn i => Ideal.norm (k, i)) (#invariantFactors snf2)
      val () = Expect.eq ratListStr ("snf2-inv-norms", [R.fromInt 2, R.fromInt 108], fn () => invNorms2)
      (* Verify ascending divisibility d1 | d2: d1 + d2 = d1 *)
      val d1 = List.nth (#invariantFactors snf2, 0)
      val d2 = List.nth (#invariantFactors snf2, 1)
      val () = Expect.that ("snf2-ascending-div", Ideal.add (k, d1, d2) = d1)

      (* Case 3: Mixed torsion + free summand: (O_K (+) P2) / (P2 * (2, 0)) *)
      val amb3 = pmOf ([[e1, e0], [e0, e1]], [ok, p2])
      val rel3 = pmOf ([[e2, e0]], [p2])
      val m3 = MD.fromQuotient (dom, amb3, rel3)
      val () = Expect.eq Int.toString ("m3-rank", 1, fn () => MD.rank m3)
      val () = Expect.that ("m3-not-free", not (MD.isFree m3))
      val () = Expect.eq Int.toString ("m3-inv-count", 1, fn () => List.length (MD.invariantFactors m3))
      val () = Expect.that ("m3-inv-norm",
        Ideal.norm (k, List.hd (MD.invariantFactors m3)) = R.fromInt 8)
      val () = Expect.that ("m3-elem-divs-nonempty", not (List.null (MD.elementaryDivisors m3)))
    in
      ()
    end

  fun testSubmoduleSumIntersectQuotientHom () =
    let
      val bnf5 = Bnf.certify (Bnf.init {poly = descPoly [1, 0, 5], prec = 128, tech = NONE})
      val k = Bnf.nf bnf5
      val dom = MD.bnfDomain bnf5
      val p2 = Ideal.fromPrime (k, List.hd (Ideal.primeDec (k, z 2, NONE)))
      val p3a = Ideal.fromPrime (k, List.hd (Ideal.primeDec (k, z 3, NONE)))
      val ok = Ideal.fromInt (k, z 1)
      val e0 = constNf (k, 0)
      val e1 = constNf (k, 1)
      val e2 = constNf (k, 2)
      val e3 = constNf (k, 3)

      val f2 = MD.free (dom, 2)
      val subA = MD.submodule (f2, pmOf ([[e1, e0], [e0, e1]], [p2, ok]))
      val subB = MD.submodule (f2, pmOf ([[e1, e0], [e0, e1]], [p3a, p2]))
      val sAB = MD.sum (subA, subB)
      val iAB = MD.intersect (subA, subB)
      (* P2 + P3a = O_K, O_K + P2 = O_K => sum = O_K^2 *)
      val () = Expect.that ("sum-is-free2", MD.equal (sAB, f2))
      (* P2 cap P3a = P2*P3a, O_K cap P2 = P2 *)
      val expInter = MD.submodule (f2, pmOf ([[e1, e0], [e0, e1]], [Ideal.mul (k, p2, p3a), p2]))
      val () = Expect.that ("intersect-exact", MD.equal (iAB, expInter))

      (* Member and equalElem *)
      val () = Expect.that ("member-true", MD.member (subA, rowVec [e2, e3]))
      val () = Expect.that ("member-false", not (MD.member (subA, rowVec [e1, e0])))

      (* Quotient and projection homomorphism *)
      val {quot, projection} = MD.quotient (f2, subA)
      val () = Expect.eq Int.toString ("quot-rank", 0, fn () => MD.rank quot)
      val () = Expect.that ("quot-ker-eq-subA", MD.equal (MD.kernel projection, subA))
      val () = Expect.that ("quot-img-eq-quot", MD.equal (MD.image projection, quot))
      val mHom = MD.toMathHom projection
      val () = Expect.that ("mathhom-apply",
        MD.equalElem (quot, MathMap.applyHom (mHom, rowVec [e1, e0]), rowVec [e3, e0]))

      (* Hom_R(M1, M2) tests *)
      (* 1. Hom(P2, P2) = O_K (rank 1, free) *)
      val mP2 = MD.fromPseudoMat (dom, pmOf ([[e1]], [p2]))
      val homP2P2 = MD.homSpace (mP2, mP2)
      val () = Expect.eq Int.toString ("hom-p2-p2-rank", 1, fn () => MD.rank (#module homP2P2))
      val () = Expect.that ("hom-p2-p2-free", MD.isFree (#module homP2P2))
      val () = Expect.that ("hom-p2-p2-apply",
        let
          val h = List.hd (#basisHoms homP2P2)
          val img = MD.applyHom (h, rowVec [e2])
        in
          MD.member (mP2, img)
        end)

      (* 2. Hom(P2, O_K) = P2^-1 (rank 1, non-free!) *)
      val mOK = MD.free (dom, 1)
      val homP2OK = MD.homSpace (mP2, mOK)
      val () = Expect.eq Int.toString ("hom-p2-ok-rank", 1, fn () => MD.rank (#module homP2OK))
      val () = Expect.that ("hom-p2-ok-nonfree", not (MD.isFree (#module homP2OK)))

      (* 3. Hom(O_K / P2^2, O_K / (P2*P3a)) = O_K / P2 (norm 2 torsion!) *)
      val q1 = MD.fromQuotient (dom, pmOf ([[e1]], [ok]), pmOf ([[e1]], [Ideal.mul (k, p2, p2)]))
      val q2 = MD.fromQuotient (dom, pmOf ([[e1]], [ok]), pmOf ([[e1]], [Ideal.mul (k, p2, p3a)]))
      val homTors = MD.homSpace (q1, q2)
      val () = Expect.eq Int.toString ("hom-tors-rank", 0, fn () => MD.rank (#module homTors))
      val torsInvs = MD.invariantFactors (#module homTors)
      val () = Expect.eq Int.toString ("hom-tors-inv-count", 1, fn () => List.length torsInvs)
      val () = Expect.that ("hom-tors-inv-is-p2", List.hd torsInvs = p2)
    in
      ()
    end

  val tests =
    Test.describe "math/nf/mod_ded"
      [Test.it "hnf-and-steinitz-over-sqrt-neg5" testHnfAndSteinitzOverSqrtNeg5,
       Test.it "ascending-snf-pari-crosscheck" testAscendingSnfPariCrossCheck,
       Test.it "submodule-sum-intersect-quotient-hom" testSubmoduleSumIntersectQuotientHom]
end

structure ModDedTestMain =
  Main (struct val name = "math/nf/mod_ded" val tests = ModDedTest.tests end)
val () = ModDedTestMain.main ()
