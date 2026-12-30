(* libraries: test/unit rational math/algebra math/nt math/poly math/padic *)
(* Comprehensive unit & PARI/GP-oracle tests for LocalField (Magma V2.30 H50):
   - Arbitrary irreducible polynomials (non-Eisenstein, non-maximal equation orders,
     mixed e > 1 and f > 1 towers, wild p = 2 and p = 3 extensions) verified against PARI/GP
   - Exact ramIndex, inertiaDeg, discVal, differentVal, uniformizer, integralBasis
   - Automorphism group (composition table, right-action Perm.t homomorphism check)
   - Ramification filtration: lower G_i, upper G^v, Herbrand phi/psi exact bijection,
     Hilbert's different formula delta_L = sum (|G_i| - 1), Hasse-Arf integrality,
     and exact conductors of Q_2(sqrt 2), Q_2(i), Q_2(zeta_8), Q_3(zeta_9)
   - Subfields (Galois and non-Galois extensions)
   - Krasner isomorphism testing & explicit MathMap.iso round-trip verification
   - Number field completions at primes (x^4 - 2, x^4 + 1, x^3 - 2 at p = 2, 3, 5, 7). *)

structure LocalFieldTest =
struct
  structure LF = LocalField
  structure PE = PadicExt
  structure P = Padic
  structure R = Rational
  structure IP = IntPoly
  structure RP = RatPoly

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun polyZ (desc : int list) : IP.t = IP.fromDescCoeffs (List.map z desc)

  fun expectError (label : string, kindExp : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": expected MathError"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = kindExp then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong error kind (" ^ msg ^ ")")

  (* 1. PARI/GP oracle checks for arbitrary non-Eisenstein / non-maximal / mixed (e, f) polynomials *)
  fun testGeneralLocalFieldsVsPari () =
    let
      val cases : (string * int * int list * int * int * int) list = [
        ("q2-sqrt2",       2, [1, 0, ~2],            2, 1, 3),
        ("q2-i",           2, [1, 0, 1],             2, 1, 2),
        ("q2-sqrt12-nonmax", 2, [1, 0, ~12],         2, 1, 2),
        ("q2-sqrt20-ur",   2, [1, 0, ~20],           1, 2, 0),
        ("q2-zeta8",       2, [1, 0, 0, 0, 1],       4, 1, 8),
        ("q2-x4+2x2+2",    2, [1, 0, 2, 0, 2],       4, 1, 9),
        ("q2-x4+4x+2",     2, [1, 0, 0, 4, 2],       4, 1, 8),
        ("q2-x4+2x2+4-mix",2, [1, 0, 2, 0, 4],       2, 2, 6),
        ("q2-x4+2x3+2x2+2x+2", 2, [1, 2, 2, 2, 2],   4, 1, 4),
        ("q3-x3-81-nonmax",3, [1, 0, 0, ~81],        3, 1, 5),
        ("q3-x3+3x+3",     3, [1, 0, 3, 3],          3, 1, 3),
        ("q3-x3+3x2+3",    3, [1, 3, 0, 3],          3, 1, 4),
        ("q3-x3-3",        3, [1, 0, 0, ~3],         3, 1, 5),
        ("q3-zeta9",       3, [1, 0, 0, 1, 0, 0, 1], 6, 1, 9),
        ("q3-x4-6x2+18-mix", 3, [1, 0, ~6, 0, 18],   2, 2, 2),
        ("q3-x4+2x2+2-ur", 3, [1, 0, 2, 0, 2],       1, 4, 0),
        ("q5-x4+5x2+25-mix", 5, [1, 0, 5, 0, 25],    2, 2, 2),
        ("q5-x4+5x2+10",   5, [1, 0, 5, 0, 10],      4, 1, 3)
      ]
      val () = List.app (fn (lbl, pi, coeffs, expE, expF, expD) =>
        let
          val lf = LF.fromIntPoly (z pi, polyZ coeffs, PE.FreePrec 16)
          val tw = LF.tower lf
          val g = LF.gen lf
          val defInTw = Vector.tabulate (LF.degree lf + 1, fn i =>
            PE.fromRat (tw, RP.coeff (LF.definingPoly lf, i)))
          val ev = PE.evalPoly (tw, defInTw, g)
          val ib = LF.integralBasisElts lf
        in
          Expect.eq Int.toString (lbl ^ "-e", expE, fn () => LF.ramIndex lf);
          Expect.eq Int.toString (lbl ^ "-f", expF, fn () => LF.inertiaDeg lf);
          Expect.eq Int.toString (lbl ^ "-discVal", expD, fn () => LF.discVal lf);
          Expect.eq Int.toString (lbl ^ "-diffVal", expD div expF, fn () => LF.differentVal lf);
          Expect.that (lbl ^ "-gen-satisfies-defPoly", PE.valuation ev >= 10);
          Expect.eq Int.toString (lbl ^ "-intBasis-len", expE * expF, fn () => Vector.length ib);
          Expect.that (lbl ^ "-intBasis-integral",
            Vector.all (fn w => PE.valuation w >= 0) ib);
          Expect.eq Int.toString (lbl ^ "-unif-val", 1, fn () => LF.valuation (LF.uniformizer lf))
        end) cases
    in
      (* Reducible polynomials must be rejected *)
      expectError ("reducible-q5-x4+2x2+5", MathError.NotIrreducible,
        fn () => LF.fromIntPoly (z 5, polyZ [1, 0, 2, 0, 5], PE.FreePrec 10));
      expectError ("reducible-q5-x2-1", MathError.NotIrreducible,
        fn () => LF.fromIntPoly (z 5, polyZ [1, 0, ~1], PE.FreePrec 10))
    end

  (* 2. Automorphism group, Perm.t homomorphism, ramification filtration, Herbrand phi/psi, Hilbert formula *)
  fun testAutomorphismsAndRamification () =
    let
      fun verifyGaloisLaws (lbl : string, lf : LF.field, expOrder : int, expGalois : bool,
                            expLowerJumps : int list, expUpperJumps : R.t list,
                            expCondOpt : int option) =
        let
          val ag = LF.automorphismGroup lf
          val rf = LF.ramificationFiltration lf
          val m = #order ag
          val tbl = #mulTable ag
          val perms = #permElements ag
          val elems = #elements ag
          val tw = LF.tower lf
        in
          Expect.eq Int.toString (lbl ^ "-aut-order", expOrder, fn () => m);
          Expect.that (lbl ^ "-isGalois", #isGalois ag = expGalois);

          (* Check every automorphism preserves defPoly and Perm.compose matches mulTable *)
          let
            val defInTw = Vector.tabulate (LF.degree lf + 1, fn i =>
              PE.fromRat (tw, RP.coeff (LF.definingPoly lf, i)))
            val autsOk =
              List.all (fn i =>
                let
                  val s = Vector.sub (elems, i)
                  val img = LF.autoGenImage s
                in
                  PE.valuation (PE.evalPoly (tw, defInTw, img)) >= 10
                end) (List.tabulate (m, fn i => i))
            val permHomOk =
              List.all (fn i =>
                List.all (fn j =>
                  let
                    val prodIdx = Vector.sub (Vector.sub (tbl, i), j)
                    val pProd = Perm.compose (Vector.sub (perms, i), Vector.sub (perms, j))
                  in
                    pProd = Vector.sub (perms, prodIdx)
                  end) (List.tabulate (m, fn j => j))) (List.tabulate (m, fn i => i))
          in
            Expect.that (lbl ^ "-auts-preserve-defPoly", autsOk);
            Expect.that (lbl ^ "-perm-hom", permHomOk)
          end;

          (* Check ramification jumps and conductor *)
          Expect.that (lbl ^ "-lowerJumps", #lowerJumps rf = expLowerJumps);
          Expect.that (lbl ^ "-upperJumps",
            List.length (#upperJumps rf) = List.length expUpperJumps andalso
            ListPair.all (fn (a, b) => R.compare (a, b) = EQUAL) (#upperJumps rf, expUpperJumps));
          Expect.that (lbl ^ "-conductor", #conductorExpOpt rf = expCondOpt);

          (* Hilbert's different formula for Galois extensions: delta_L = sum_{i >= 0} (|G_i| - 1) *)
          if expGalois then
            let
              val hilbSum = List.foldl (fn (st, acc) =>
                if #lowerIndex st >= 0 then acc + (#order st - 1) else acc) 0 (#steps rf)
            in
              Expect.eq Int.toString (lbl ^ "-hilbert-different", LF.differentVal lf, fn () => hilbSum)
            end
          else ();

          (* Herbrand phi / psi exact rational bijection on sample grid *)
          let
            val sampleU = [R.fromInt (~1), R.make (z (~1), z 2), R.zero, R.make (z 1, z 3),
                           R.make (z 1, z 2), R.one, R.make (z 3, z 2), R.fromInt 2,
                           R.make (z 5, z 2), R.fromInt 3, R.fromInt 5]
            val bijOk = List.all (fn u =>
              let
                val v = LF.herbrandPhi (lf, u)
                val uBack = LF.herbrandPsi (lf, v)
                val vBack = LF.herbrandPhi (lf, LF.herbrandPsi (lf, u))
              in
                R.compare (u, uBack) = EQUAL andalso R.compare (u, vBack) = EQUAL
              end) sampleU
          in
            Expect.that (lbl ^ "-herbrand-phi-psi-bijection", bijOk)
          end
        end

      (* Q_2(sqrt 2): Galois C_2, lower jump [2], upper jump [2], conductor 2^3 *)
      val q2s2 = LF.fromIntPoly (z 2, polyZ [1, 0, ~2], PE.FreePrec 20)
      (* Q_2(i): Galois C_2, lower jump [1], upper jump [1], conductor 2^2 *)
      val q2i = LF.fromIntPoly (z 2, polyZ [1, 0, 1], PE.FreePrec 20)
      (* Q_2(zeta_8): Galois C_2 x C_2, lower jumps [1, 3], upper jumps [1, 2], conductor 2^3 *)
      val q2z8 = LF.fromIntPoly (z 2, polyZ [1, 0, 0, 0, 1], PE.FreePrec 24)
      (* Q_3(zeta_9): Galois C_6, lower jumps [0, 2], upper jumps [0, 1], conductor 3^2 *)
      val q3z9 = LF.fromIntPoly (z 3, polyZ [1, 0, 0, 1, 0, 0, 1], PE.FreePrec 30)
      (* Tame Q_5(5^{1/4}): Galois C_4, lower jump [0], upper jump [0], conductor 5^1 *)
      val q5r4 = LF.fromIntPoly (z 5, polyZ [1, 0, 0, 0, ~5], PE.FreePrec 20)
      (* Non-Galois Q_5(5^{1/3}): |Aut| = 1 *)
      val q5r3 = LF.fromIntPoly (z 5, polyZ [1, 0, 0, ~5], PE.FreePrec 18)
      (* Unramified Q_{5^3}: Galois C_3, no jumps, conductor 0 *)
      val q5ur3 = LF.fromTower (PE.unramified (z 5, 3, PE.FreePrec 12))
    in
      verifyGaloisLaws ("q2s2", q2s2, 2, true, [2], [R.fromInt 2], SOME 3);
      verifyGaloisLaws ("q2i", q2i, 2, true, [1], [R.fromInt 1], SOME 2);
      verifyGaloisLaws ("q2z8", q2z8, 4, true, [1, 3], [R.fromInt 1, R.fromInt 2], SOME 3);
      verifyGaloisLaws ("q3z9", q3z9, 6, true, [0, 2], [R.zero, R.fromInt 1], SOME 2);
      verifyGaloisLaws ("q5r4", q5r4, 4, true, [0], [R.zero], SOME 1);
      verifyGaloisLaws ("q5r3-nongal", q5r3, 1, false, [], [], NONE);
      verifyGaloisLaws ("q5ur3", q5ur3, 3, true, [], [], SOME 0);

      (* Check upperSubgroup on Q_2(zeta_8): G^1 has order 4, G^{3/2} has order 2, G^2 has order 2, G^3 has order 1 *)
      Expect.eq Int.toString ("q2z8-G^1", 4, fn () => List.length (LF.upperSubgroup (q2z8, R.one)));
      Expect.eq Int.toString ("q2z8-G^2", 2, fn () => List.length (LF.upperSubgroup (q2z8, R.fromInt 2)));
      Expect.eq Int.toString ("q2z8-G^3", 1, fn () => List.length (LF.upperSubgroup (q2z8, R.fromInt 3)))
    end

  (* 3. Subfields and Krasner isomorphism testing *)
  fun testSubfieldsAndIsomorphism () =
    let
      (* Q_2(zeta_8) has Klein-4 Galois group C_2 x C_2 -> 5 subfields:
         Q_2 (deg 1), three quadratics Q_2(i), Q_2(sqrt 2), Q_2(sqrt(-2)) (deg 2), and Q_2(zeta_8) (deg 4)! *)
      val q2z8 = LF.fromIntPoly (z 2, polyZ [1, 0, 0, 0, 1], PE.FreePrec 24)
      val subsZ8 = LF.subfields q2z8
      val degsZ8 = List.map #degree subsZ8

      (* Q_3(zeta_9) has cyclic C_6 Galois group -> 4 subfields of degrees [1, 2, 3, 6]! *)
      val q3z9 = LF.fromIntPoly (z 3, polyZ [1, 0, 0, 1, 0, 0, 1], PE.FreePrec 30)
      val subsZ9 = LF.subfields q3z9
      val degsZ9 = List.map #degree subsZ9

      (* Mixed e=2, f=2 field Q_3[x]/(x^4 - 6*x^2 + 18) has unramified quadratic Q_{3^2} subfield *)
      val q3mix = LF.fromIntPoly (z 3, polyZ [1, 0, ~6, 0, 18], PE.FreePrec 20)
      val subsMix = LF.subfields q3mix

      (* Isomorphisms:
         1. Q_2[x]/(x^2 - 12) ~= Q_2[x]/(x^2 - 3) (both Q_2(sqrt 3), discVal = 2)
         2. Q_2[x]/(x^2 - 12) !~= Q_2[x]/(x^2 + 1) (different quadratic extensions of Q_2: sqrt(3) vs sqrt(-1)!)
         3. Q_2[x]/(x^2 - 20) ~= Q_{2^2} = Q_2[x]/(x^2 + x + 1) (both unique unramified quadratic!)
         4. Q_3[x]/(x^3 - 81) ~= Q_3[x]/(x^3 - 3) (since 81 = 3^4 = 3 * 3^3!) *)
      val k12 = LF.fromIntPoly (z 2, polyZ [1, 0, ~12], PE.FreePrec 20)
      val k3 = LF.fromIntPoly (z 2, polyZ [1, 0, ~3], PE.FreePrec 20)
      val ki = LF.fromIntPoly (z 2, polyZ [1, 0, 1], PE.FreePrec 20)
      val k20 = LF.fromIntPoly (z 2, polyZ [1, 0, ~20], PE.FreePrec 16)
      val kur2 = LF.fromTower (PE.unramified (z 2, 2, PE.FreePrec 16))
      val k81 = LF.fromIntPoly (z 3, polyZ [1, 0, 0, ~81], PE.FreePrec 24)
      val k3c = LF.fromIntPoly (z 3, polyZ [1, 0, 0, ~3], PE.FreePrec 24)
    in
      Expect.eq Int.toString ("q2z8-subfields-count", 5, fn () => List.length subsZ8);
      Expect.that ("q2z8-subfields-degs", degsZ8 = [1, 2, 2, 2, 4]);
      Expect.eq Int.toString ("q3z9-subfields-count", 4, fn () => List.length subsZ9);
      Expect.that ("q3z9-subfields-degs", degsZ9 = [1, 2, 3, 6]);
      Expect.that ("q3mix-has-deg2-subfield", List.exists (fn s => #degree s = 2) subsMix);

      Expect.that ("iso-q2-sqrt12-sqrt3", LF.isIsomorphic (k12, k3));
      Expect.that ("noniso-q2-sqrt12-i", not (LF.isIsomorphic (k12, ki)));
      Expect.that ("iso-q2-sqrt20-ur2", LF.isIsomorphic (k20, kur2));
      Expect.that ("iso-q3-81-3", LF.isIsomorphic (k81, k3c));

      (* Verify explicit isomorphism round-trip on elements *)
      case LF.isomorphismOpt (k12, k3) of
        NONE => Expect.fail "iso-q2-sqrt12-sqrt3-witness"
      | SOME iso =>
          let
            val tw1 = LF.tower k12
            val tw2 = LF.tower k3
            val pi1 = LF.uniformizer k12
            val x1 = PE.add (tw1, PE.fromInt (tw1, z 3), pi1)
            val y2 = MathMap.applyHom (#forward iso, x1)
            val x1Back = MathMap.applyHom (#backward iso, y2)
            (* Check homomorphism preserves multiplication *)
            val ySq = MathMap.applyHom (#forward iso, PE.mul (tw1, x1, x1))
            val y2Sq = PE.mul (tw2, y2, y2)
          in
            Expect.that ("iso-roundtrip", PE.equalToPrec (tw1, x1, x1Back, 12));
            Expect.that ("iso-mul-hom", PE.equalToPrec (tw2, ySq, y2Sq, 12))
          end
    end

  (* 4. Completions of number fields at primes (verified against PARI idealprimedec) *)
  fun testCompletions () =
    let
      fun sortPairs (xs : (int * int) list) : (int * int) list =
        let
          fun ins (x as (e1, f1), []) = [x]
            | ins (x as (e1, f1), (y as (e2, f2)) :: ys) =
                if e1 < e2 orelse (e1 = e2 andalso f1 <= f2) then x :: y :: ys
                else y :: ins (x, ys)
        in
          List.foldl ins [] xs
        end
      fun checkComp (lbl : string, f : int list, p : int, expEF : (int * int) list) =
        let
          val comps = LF.completionsAtPrime (polyZ f, z p, PE.FreePrec 14)
          val gotEF = sortPairs (List.map (fn c => (#ramIndex c, #inertiaDeg c)) comps)
          val sumDeg = List.foldl (fn ((e, f), acc) => acc + e * f) 0 gotEF
          val expDeg = List.length f - 1
        in
          Expect.eq Int.toString (lbl ^ "-sum-ef", expDeg, fn () => sumDeg);
          Expect.that (lbl ^ "-ef-list", gotEF = sortPairs expEF);
          (* Check embedding sends f(theta) to 0 in every completion *)
          List.app (fn c =>
            let
              val ev = #embed c (RP.fromIntPoly (polyZ f))
            in
              Expect.that (lbl ^ "-embed-vanishes", LF.valuation ev >= 10)
            end) comps
        end
    in
      checkComp ("x4-2@2", [1, 0, 0, 0, ~2], 2, [(4, 1)]);
      checkComp ("x4-2@3", [1, 0, 0, 0, ~2], 3, [(1, 2), (1, 2)]);
      checkComp ("x4-2@5", [1, 0, 0, 0, ~2], 5, [(1, 4)]);
      checkComp ("x4-2@7", [1, 0, 0, 0, ~2], 7, [(1, 1), (1, 1), (1, 2)]);
      checkComp ("x4+1@2", [1, 0, 0, 0, 1], 2, [(4, 1)]);
      checkComp ("x4+1@3", [1, 0, 0, 0, 1], 3, [(1, 2), (1, 2)]);
      checkComp ("x4+1@5", [1, 0, 0, 0, 1], 5, [(1, 2), (1, 2)]);
      checkComp ("x3-2@2", [1, 0, 0, ~2], 2, [(3, 1)]);
      checkComp ("x3-2@3", [1, 0, 0, ~2], 3, [(3, 1)]);
      checkComp ("x3-2@5", [1, 0, 0, ~2], 5, [(1, 1), (1, 2)]);
      checkComp ("x3-2@7", [1, 0, 0, ~2], 7, [(1, 3)])
    end

  val tests =
    Test.describe "math/padic/local_field"
      [Test.it "general-local-fields-vs-pari" testGeneralLocalFieldsVsPari,
       Test.it "automorphisms-and-ramification-filtration" testAutomorphismsAndRamification,
       Test.it "subfields-and-krasner-isomorphism" testSubfieldsAndIsomorphism,
       Test.it "number-field-completions" testCompletions]
end

structure LocalFieldTestMain =
  Main (struct val name = "math/padic/local_field" val tests = LocalFieldTest.tests end)
val () = LocalFieldTestMain.main ()
