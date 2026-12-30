(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/padic math/linalg sparse/exact math/realinf math/group math/nf math/funfield math/ncalg math/csa math/curve math/modform *)
(* Pillar 7 Milestone P7.M4 acceptance tests:
   CongSubgrp (H142), BrandtMod (H146), ModSS (H147), ModAbVar (H148),
   and ModFormExt (H144-H145). *)

structure ModFormP7Part1Test =
struct
  structure Z = IntInf
  structure R = Rational
  structure IP = IntPoly
  structure RP = RatPoly
  structure IM = IntMat
  structure RM = RatMat
  structure FF = FiniteField
  structure CS = CongSubgrp
  structure BM = BrandtMod
  structure MS = ModSS
  structure MV = ModAbVar
  structure ME = ModFormExt

  fun z (n : int) : Z.int = Z.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun mat (a : int, b : int, c : int, d : int) : CS.mat =
    {u00 = z a, u01 = z b, u10 = z c, u11 = z d}

  fun matMul (a : CS.mat, b : CS.mat) : CS.mat =
    {
      u00 = Z.+ (Z.* (#u00 a, #u00 b), Z.* (#u01 a, #u10 b)),
      u01 = Z.+ (Z.* (#u00 a, #u01 b), Z.* (#u01 a, #u11 b)),
      u10 = Z.+ (Z.* (#u10 a, #u00 b), Z.* (#u11 a, #u10 b)),
      u11 = Z.+ (Z.* (#u10 a, #u01 b), Z.* (#u11 a, #u11 b))
    }

  fun matInv (a : CS.mat) : CS.mat =
    {u00 = #u11 a, u01 = Z.~ (#u01 a), u10 = Z.~ (#u10 a), u11 = #u00 a}

  fun pslEq (a : CS.mat, b : CS.mat) : bool =
    (#u00 a = #u00 b andalso #u01 a = #u01 b andalso #u10 a = #u10 b andalso #u11 a = #u11 b)
    orelse
    (#u00 a = Z.~ (#u00 b) andalso #u01 a = Z.~ (#u01 b)
     andalso #u10 a = Z.~ (#u10 b) andalso #u11 a = Z.~ (#u11 b))

  fun intListStr (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun infListStr (xs : Z.int list) : string =
    "[" ^ String.concatWith ", " (List.map Z.toString xs) ^ "]"

  fun ratPolyConst (p : RP.t) : R.t =
    if RP.isZero p then R.zero else RP.coeff (p, 0)

  (* ---- 1. CongSubgrp (H142) tests ---- *)

  fun testCongSubgrpGamma0 () : unit =
    let
      (* Reference data verified against PARI/GP mspolygon:
         (N, index, numCusps, nu2, nu3, genus) *)
      val cases = [
        (1,  1,  1, 1, 1, 0),
        (2,  3,  2, 1, 0, 0),
        (3,  4,  2, 0, 1, 0),
        (5,  6,  2, 2, 0, 0),
        (6,  12, 4, 0, 0, 0),
        (7,  8,  2, 0, 2, 0),
        (11, 12, 2, 0, 0, 1),
        (12, 24, 6, 0, 0, 0),
        (13, 14, 2, 2, 2, 0),
        (23, 24, 2, 0, 0, 2),
        (37, 38, 2, 2, 2, 2)
      ]
      fun checkOne (n, expIdx, expCusps, expNu2, expNu3, expGenus) =
        let
          val tag = "Gamma_0(" ^ Int.toString n ^ ")"
          val g = CS.gamma0 n
          val {nu2, nu3} = CS.ellipticPoints g
          val cs = CS.cusps g
          val sumWidths = List.foldl (fn ({width, ...}, acc) => acc + width) 0 cs
          val gens = CS.generators g
          val fs = CS.fareySymbol g
          val dom = CS.fundamentalDomain g
        in
          Expect.eq Int.toString (tag ^ " index", expIdx, fn () => CS.index g);
          Expect.eq Int.toString (tag ^ " numCusps", expCusps, fn () => CS.numCusps g);
          Expect.eq Int.toString (tag ^ " sum cusp widths = index", expIdx, fn () => sumWidths);
          Expect.eq Int.toString (tag ^ " Wohlfahrt level", n, fn () => CS.level g);
          Expect.eq Int.toString (tag ^ " nu2", expNu2, fn () => nu2);
          Expect.eq Int.toString (tag ^ " nu3", expNu3, fn () => nu3);
          Expect.eq Int.toString (tag ^ " genus", expGenus, fn () => CS.genus g);
          Expect.eq Int.toString (tag ^ " cuspWidth(oo) = 1", 1, fn () => CS.cuspWidth (g, NONE));
          Expect.eq Int.toString (tag ^ " cuspWidth(0) = N", n, fn () => CS.cuspWidth (g, SOME R.zero));
          Expect.that (tag ^ " all gens in Gamma_0(N)",
            List.all (fn m => CS.member (g, m) andalso Z.mod (#u10 m, z n) = z 0) gens);
          Expect.that (tag ^ " Farey cusps length = labels + 1",
            Vector.length (#cusps fs) = Vector.length (#labels fs) + 1);
          Expect.that (tag ^ " fundamental domain non-empty", not (List.null dom));
          (* Test exact word decomposition on products of generators and conjugates! *)
          let
            val testMats =
              case gens of
                [] => [mat (1, 0, 0, 1)]
              | [g0] => [g0, matMul (g0, g0)]
              | g0 :: g1 :: _ =>
                  [g0, g1,
                   matMul (g0, g1),
                   matMul (g1, matInv g0),
                   matMul (matMul (g0, g1), matMul (g0, matInv g1)),
                   mat (1, 17, 0, 1),
                   mat (1 + n, 1, n, 1)]
          in
            List.app (fn m =>
              let
                val w = CS.wordDecomposition (g, m)
                val reconstructed = CS.evalWord (g, w)
              in
                Expect.that (tag ^ " wordDecomposition round-trip", pslEq (reconstructed, m))
              end) testMats
          end
        end
    in
      List.app checkOne cases;
      (* Non-member test for Gamma_0(11) *)
      let
        val g11 = CS.gamma0 11
        val s = mat (0, ~1, 1, 0)
        val good = mat (1, 1, 11, 12)
      in
        Expect.that ("Gamma_0(11) excludes S", not (CS.member (g11, s)));
        Expect.that ("Gamma_0(11) contains [1,1;11,12]", CS.member (g11, good));
        Expect.that ("Gamma_0(11) word for [1,1;11,12]",
          pslEq (CS.evalWord (g11, CS.wordDecomposition (g11, good)), good));
        (* Verify elliptic representatives for Gamma_0(5) (nu2 = 2) and Gamma_0(7) (nu3 = 2) *)
        let
          val {order2, order3} = CS.ellipticReps (CS.gamma0 5)
          val {order2 = o2_7, order3 = o3_7} = CS.ellipticReps (CS.gamma0 7)
        in
          Expect.eq Int.toString ("Gamma_0(5) #ell2Reps", 2, fn () => List.length order2);
          Expect.eq Int.toString ("Gamma_0(5) #ell3Reps", 0, fn () => List.length order3);
          Expect.eq Int.toString ("Gamma_0(7) #ell2Reps", 0, fn () => List.length o2_7);
          Expect.eq Int.toString ("Gamma_0(7) #ell3Reps", 2, fn () => List.length o3_7)
        end
      end
    end

  fun testCongSubgrpGamma1AndGamma () : unit =
    let
      (* Gamma_1(N) in PSL_2(Z): (N, idx, numCusps, nu2, nu3, genus) *)
      val g1Cases = [
        (1,  1,  1,  1, 1, 0),
        (2,  3,  2,  1, 0, 0),
        (3,  4,  2,  0, 1, 0),
        (4,  6,  3,  0, 0, 0),
        (5,  12, 4,  0, 0, 0),
        (7,  24, 6,  0, 0, 0),
        (11, 60, 10, 0, 0, 1),
        (13, 84, 12, 0, 0, 2)
      ]
      val () = List.app (fn (n, expIdx, expCusps, expNu2, expNu3, expGenus) =>
        let
          val tag = "Gamma_1(" ^ Int.toString n ^ ")"
          val g1 = CS.gamma1 n
          val g0 = CS.gamma0 n
          val {nu2, nu3} = CS.ellipticPoints g1
        in
          Expect.eq Int.toString (tag ^ " index", expIdx, fn () => CS.index g1);
          Expect.eq Int.toString (tag ^ " numCusps", expCusps, fn () => CS.numCusps g1);
          Expect.eq Int.toString (tag ^ " nu2", expNu2, fn () => nu2);
          Expect.eq Int.toString (tag ^ " nu3", expNu3, fn () => nu3);
          Expect.eq Int.toString (tag ^ " genus", expGenus, fn () => CS.genus g1);
          Expect.that (tag ^ " <= Gamma_0(N)", CS.isSubgroup (g1, g0));
          let
            val m = mat (1 + n, 3, n, 1)
            val mGood = mat (1, 1, n, n + 1)
          in
            ignore m;
            Expect.that (tag ^ " member [1,1;N,N+1]", CS.member (g1, mGood));
            Expect.that (tag ^ " word round-trip",
              pslEq (CS.evalWord (g1, CS.wordDecomposition (g1, mGood)), mGood))
          end
        end) g1Cases

      (* Principal congruence subgroups Gamma(N) in PSL_2(Z) *)
      val gnCases = [
        (1, 1,  1,  1, 1, 0),
        (2, 6,  3,  0, 0, 0),
        (3, 12, 4,  0, 0, 0),
        (4, 24, 6,  0, 0, 0),
        (5, 60, 12, 0, 0, 0)
      ]
      val () = List.app (fn (n, expIdx, expCusps, expNu2, expNu3, expGenus) =>
        let
          val tag = "Gamma(" ^ Int.toString n ^ ")"
          val gn = CS.gamma n
          val g1 = CS.gamma1 n
          val {nu2, nu3} = CS.ellipticPoints gn
        in
          Expect.eq Int.toString (tag ^ " index", expIdx, fn () => CS.index gn);
          Expect.eq Int.toString (tag ^ " numCusps", expCusps, fn () => CS.numCusps gn);
          Expect.eq Int.toString (tag ^ " nu2", expNu2, fn () => nu2);
          Expect.eq Int.toString (tag ^ " nu3", expNu3, fn () => nu3);
          Expect.eq Int.toString (tag ^ " genus", expGenus, fn () => CS.genus gn);
          Expect.eq Int.toString (tag ^ " cuspWidth(oo) = N", n, fn () => CS.cuspWidth (gn, NONE));
          Expect.that (tag ^ " all cusps have width N",
            List.all (fn {width, ...} => width = n) (CS.cusps gn));
          Expect.that (tag ^ " <= Gamma_1(N)", CS.isSubgroup (gn, g1));
          let
            val m = mat (1 + n * n, n, n, 1)
          in
            Expect.that (tag ^ " member", CS.member (gn, m));
            Expect.that (tag ^ " word round-trip",
              pslEq (CS.evalWord (gn, CS.wordDecomposition (gn, m)), m))
          end
        end) gnCases

      (* General finite-index subgroup: intersect(Gamma_0(2), Gamma_0(3)) = Gamma_0(6),
         fromFareySymbol round-trip, cusp equivalence, and index-2 subgroup Gamma^3 *)
      val g23 = CS.intersect (CS.gamma0 2, CS.gamma0 3)
      val g6 = CS.gamma0 6
      val () = Expect.that ("Gamma_0(2) cap Gamma_0(3) = Gamma_0(6)", CS.equal (g23, g6))

      val fs11 = CS.fareySymbol (CS.gamma0 11)
      val g11Rec = CS.fromFareySymbol {cusps = #cusps fs11, labels = #labels fs11}
      val () = Expect.that ("fromFareySymbol(Gamma_0(11)) = Gamma_0(11)", CS.equal (g11Rec, CS.gamma0 11))

      (* Cusp equivalence on Gamma_0(6): 1/6 ~ oo, 0 not ~ oo *)
      val () =
        (case CS.cuspEquivalent (g6, SOME (q (1, 6)), NONE) of
           SOME m => Expect.that ("Gamma_0(6) 1/6 ~ oo via g in Gamma_0(6)", CS.member (g6, m))
         | NONE => Expect.that ("Gamma_0(6) 1/6 should be equivalent to oo", false));
      val () = Expect.that ("Gamma_0(6) 0 not ~ oo", not (Option.isSome (CS.cuspEquivalent (g6, SOME R.zero, NONE))))

      (* Non-congruence/index-2 subgroup Gamma^3 via fromFareySymbol [-oo, 0, +oo] with [Odd, Odd] *)
      val gammaCube = CS.fromFareySymbol {
        cusps = Vector.fromList [NONE, SOME R.zero, NONE],
        labels = Vector.fromList [CS.Odd, CS.Odd]
      }
      val {nu2 = gc2, nu3 = gc3} = CS.ellipticPoints gammaCube
    in
      Expect.eq Int.toString ("Gamma^3 index", 2, fn () => CS.index gammaCube);
      Expect.eq Int.toString ("Gamma^3 nu2", 0, fn () => gc2);
      Expect.eq Int.toString ("Gamma^3 nu3", 2, fn () => gc3);
      Expect.eq Int.toString ("Gamma^3 numCusps", 1, fn () => CS.numCusps gammaCube);
      Expect.eq Int.toString ("Gamma^3 cuspWidth(oo)", 2, fn () => CS.cuspWidth (gammaCube, NONE));
      Expect.eq Int.toString ("Gamma^3 genus", 0, fn () => CS.genus gammaCube)
    end

  (* ---- 2. BrandtMod (H146) tests ---- *)

  fun checkRowSums (label : string, m : IM.t, expectedSum : Z.int) : unit =
    let
      val r = IM.rows m
      val c = IM.cols m
      fun ok i =
        if i >= r then true
        else
          let
            fun sumJ (j, acc) = if j >= c then acc else sumJ (j + 1, Z.+ (acc, IM.sub (m, i, j)))
          in
            sumJ (0, z 0) = expectedSum andalso ok (i + 1)
          end
    in
      Expect.that (label, ok 0)
    end

  fun testBrandtWeight2 () : unit =
    let
      (* B(11, 1): rank 2, cuspidal eigenvalue matching elliptic curve 11a1 (a2=-2, a3=-1, a5=1, a7=-2) *)
      val bm11 = BM.init {disc = z 11, level = z 1, weight = 2}
      val cusp11 = BM.cuspidalSubspace bm11
      val eis11 = BM.eisensteinSubspace bm11
      val w11 = BM.monodromyPairing bm11
      val () =
        (Expect.eq Int.toString ("B(11,1) rank", 2, fn () => BM.dimension bm11);
         Expect.eq R.toString ("B(11,1) Eichler mass", q (5, 12), fn () => BM.mass bm11);
         Expect.eq Int.toString ("B(11,1) cuspidal dim", 1, fn () => BM.subspaceDim cusp11);
         Expect.eq Int.toString ("B(11,1) Eisenstein dim", 1, fn () => BM.subspaceDim eis11);
         (* Verify exact 11a1 eigenvalues *)
         List.app (fn (p, expAp) =>
           let
             val bp = BM.brandtMatrix (bm11, p)
             val tpCusp = BM.restrictHecke (bm11, cusp11, p)
             val ap = RM.sub (tpCusp, 0, 0)
             val trB = IM.trace bp
             val trEich = BM.eichlerTrace (bm11, p)
           in
             Expect.eq R.toString ("B(11,1) a_" ^ Int.toString p ^ " (11a1)", R.fromInt expAp, fn () => ap);
             checkRowSums ("B(11,1) row sum B(" ^ Int.toString p ^ ") = p+1", bp, z (p + 1));
             Expect.that ("B(11,1) B(" ^ Int.toString p ^ ") monodromy self-adjoint",
               IM.mul (bp, w11) = IM.mul (w11, IM.transpose bp));
             Expect.eq R.toString ("B(11,1) Eichler trace m=" ^ Int.toString p,
               R.fromIntInf trB, fn () => trEich)
           end) [(2, ~2), (3, ~1), (5, 1), (7, ~2)];
         (* Hecke commutativity & multiplicativity B(4) = B(2)^2 - 2*B(1) *)
         let
           val b1 = BM.brandtMatrix (bm11, 1)
           val b2 = BM.brandtMatrix (bm11, 2)
           val b3 = BM.brandtMatrix (bm11, 3)
           val b4 = BM.brandtMatrix (bm11, 4)
           val b5 = BM.brandtMatrix (bm11, 5)
           val th = BM.thetaSeries (bm11, 0, 0, 5)
           val b0 = BM.brandtMatrix0 bm11
         in
           Expect.that ("B(11,1) B(1) = I", b1 = IM.identity 2);
           Expect.that ("B(11,1) B(2)B(3) = B(3)B(2)", IM.mul (b2, b3) = IM.mul (b3, b2));
           Expect.that ("B(11,1) B(2)B(5) = B(5)B(2)", IM.mul (b2, b5) = IM.mul (b5, b2));
           Expect.that ("B(11,1) B(4) = B(2)^2 - 2*I",
             b4 = IM.subMat (IM.mul (b2, b2), IM.scale (z 2, b1)));
           Expect.eq R.toString ("B(11,1) theta_{0,0}[0] = B(0)_{0,0}", RM.sub (b0, 0, 0),
             fn () => Vector.sub (th, 0));
           Expect.eq R.toString ("B(11,1) theta_{0,0}[2] = B(2)_{0,0}", R.fromIntInf (IM.sub (b2, 0, 0)),
             fn () => Vector.sub (th, 2))
         end)

      (* B(23, 1): rank 3, cuspidal dim 2, T_2 charpoly x^2 + x - 1 *)
      val bm23 = BM.init {disc = z 23, level = z 1, weight = 2}
      val cusp23 = BM.cuspidalSubspace bm23
      val t2_23 = BM.restrictHecke (bm23, cusp23, 2)
      val cp2_23 = RM.charPoly t2_23
      val expCp23 = RP.fromCoeffs (Vector.fromList [R.fromInt (~1), R.one, R.one])
      val b2_23 = BM.brandtMatrix (bm23, 2)
      val b3_23 = BM.brandtMatrix (bm23, 3)
      val b4_23 = BM.brandtMatrix (bm23, 4)
      val () =
        (Expect.eq Int.toString ("B(23,1) rank", 3, fn () => BM.dimension bm23);
         Expect.eq R.toString ("B(23,1) mass", q (11, 12), fn () => BM.mass bm23);
         Expect.eq (fn p => RP.toString ("x", p)) ("B(23,1) cuspidal T_2 charpoly", expCp23, fn () => cp2_23);
         Expect.that ("B(23,1) B(2)B(3) = B(3)B(2)", IM.mul (b2_23, b3_23) = IM.mul (b3_23, b2_23));
         Expect.that ("B(23,1) B(4) = B(2)^2 - 2*I",
           b4_23 = IM.subMat (IM.mul (b2_23, b2_23), IM.scale (z 2, IM.identity 3)));
         Expect.eq R.toString ("B(23,1) Eichler trace m=3",
           R.fromIntInf (IM.trace b3_23), fn () => BM.eichlerTrace (bm23, 3));
         let
           val {fieldPoly, coeffs} = BM.eigenformQExpansion (bm23, cusp23, 5)
         in
           Expect.eq Int.toString ("B(23,1) eigenform field deg = 2", 2, fn () => RP.degree fieldPoly);
           Expect.eq Int.toString ("B(23,1) q-exp length", 5, fn () => Vector.length coeffs)
         end)

      (* B(37, 1): rank 3, cuspidal splits into 37a1 (a2=-2,a3=-3,a5=-2,a7=-1) and 37b1 (a2=0,a3=1,a5=0,a7=-1) *)
      val bm37 = BM.init {disc = z 37, level = z 1, weight = 2}
      val cusp37 = BM.cuspidalSubspace bm37
      val dec37 = BM.decompose (bm37, SOME cusp37)
      val a2s37 = List.map (fn s => RM.sub (BM.restrictHecke (bm37, s, 2), 0, 0)) dec37
      val a3s37 = List.map (fn s => RM.sub (BM.restrictHecke (bm37, s, 3), 0, 0)) dec37
      val () =
        (Expect.eq Int.toString ("B(37,1) rank", 3, fn () => BM.dimension bm37);
         Expect.eq R.toString ("B(37,1) mass", q (3, 2), fn () => BM.mass bm37);
         Expect.eq Int.toString ("B(37,1) cuspidal splits into 2 factors", 2, fn () => List.length dec37);
         Expect.that ("B(37,1) a_2 eigenvalues are {-2, 0}",
           (a2s37 = [R.fromInt (~2), R.zero]) orelse (a2s37 = [R.zero, R.fromInt (~2)]));
         Expect.that ("B(37,1) a_3 eigenvalues are {-3, 1}",
           (a3s37 = [R.fromInt (~3), R.one]) orelse (a3s37 = [R.one, R.fromInt (~3)]));
         Expect.eq R.toString ("B(37,1) Eichler trace m=5",
           R.fromIntInf (IM.trace (BM.brandtMatrix (bm37, 5))), fn () => BM.eichlerTrace (bm37, 5)))

      (* Non-trivial Eichler orders: B(2, 11) (rank 1, mass 1/2), B(11, 2) (rank 3 -> 11a1 oldforms!),
         and Jacquet-Langlands pairs B(2, 7) ~ B(7, 2) (14a1) & B(3, 5) ~ B(5, 3) (15a1)! *)
      val bm2_11 = BM.init {disc = z 2, level = z 11, weight = 2}
      val bm11_2 = BM.init {disc = z 11, level = z 2, weight = 2}
      val bm2_7 = BM.init {disc = z 2, level = z 7, weight = 2}
      val bm7_2 = BM.init {disc = z 7, level = z 2, weight = 2}
      val bm3_5 = BM.init {disc = z 3, level = z 5, weight = 2}
      val bm5_3 = BM.init {disc = z 5, level = z 3, weight = 2}
    in
      Expect.eq Int.toString ("B(2,11) rank = 1 (S_2^{2-new}(22) = 0)", 1, fn () => BM.dimension bm2_11);
      Expect.eq R.toString ("B(2,11) mass = 1/2", q (1, 2), fn () => BM.mass bm2_11);
      Expect.eq Int.toString ("B(11,2) rank = 3 (11a1 oldforms)", 3, fn () => BM.dimension bm11_2);
      Expect.eq R.toString ("B(11,2) mass = 5/4", q (5, 4), fn () => BM.mass bm11_2);
      (* On B(11,2) cuspidal (dim 2), T_3 has charpoly (x + 1)^2 and T_5 has charpoly (x - 1)^2 (11a1)! *)
      let
        val c11_2 = BM.cuspidalSubspace bm11_2
        val t3 = BM.restrictHecke (bm11_2, c11_2, 3)
        val t5 = BM.restrictHecke (bm11_2, c11_2, 5)
      in
        Expect.eq (fn p => RP.toString ("x", p)) ("B(11,2) T_3 charpoly = (x+1)^2",
          RP.pow (RP.add (RP.x, RP.one), 2), fn () => RM.charPoly t3);
        Expect.eq (fn p => RP.toString ("x", p)) ("B(11,2) T_5 charpoly = (x-1)^2",
          RP.pow (RP.sub (RP.x, RP.one), 2), fn () => RM.charPoly t5)
      end;
      (* Jacquet-Langlands: B(2, 7) and B(7, 2) both give 14a1 (a_3 = -2, a_5 = 0) *)
      Expect.eq Int.toString ("B(2,7) rank", 2, fn () => BM.dimension bm2_7);
      Expect.eq Int.toString ("B(7,2) rank", 2, fn () => BM.dimension bm7_2);
      Expect.eq R.toString ("B(2,7) a_3 (14a1)", R.fromInt (~2),
        fn () => RM.sub (BM.restrictHecke (bm2_7, BM.cuspidalSubspace bm2_7, 3), 0, 0));
      Expect.eq R.toString ("B(7,2) a_3 (14a1)", R.fromInt (~2),
        fn () => RM.sub (BM.restrictHecke (bm7_2, BM.cuspidalSubspace bm7_2, 3), 0, 0));
      Expect.eq R.toString ("B(2,7) Eichler trace m=3",
        R.fromIntInf (IM.trace (BM.brandtMatrix (bm2_7, 3))), fn () => BM.eichlerTrace (bm2_7, 3));
      Expect.eq R.toString ("B(7,2) Eichler trace m=5",
        R.fromIntInf (IM.trace (BM.brandtMatrix (bm7_2, 5))), fn () => BM.eichlerTrace (bm7_2, 5));
      (* Jacquet-Langlands: B(3, 5) and B(5, 3) both give 15a1 (a_2 = -1, a_7 = 0) *)
      Expect.eq Int.toString ("B(3,5) rank", 2, fn () => BM.dimension bm3_5);
      Expect.eq Int.toString ("B(5,3) rank", 2, fn () => BM.dimension bm5_3);
      Expect.eq R.toString ("B(3,5) a_2 (15a1)", R.fromInt (~1),
        fn () => RM.sub (BM.restrictHecke (bm3_5, BM.cuspidalSubspace bm3_5, 2), 0, 0));
      Expect.eq R.toString ("B(5,3) a_2 (15a1)", R.fromInt (~1),
        fn () => RM.sub (BM.restrictHecke (bm5_3, BM.cuspidalSubspace bm5_3, 2), 0, 0))
    end

  fun testBrandtHigherWeights () : unit =
    let
      (* Higher even weights verified against PARI/GP:
         D=5 k=4: dim 1, a2=-4, a3=2, a5=-5
         D=7 k=4: dim 1, a2=-1, a3=-2, a5=16
         D=3 k=6: dim 1, a2=-6, a3=9
         D=2 k=8: dim 1, a2=-8, a3=12 *)
      val bm5_4 = BM.init {disc = z 5, level = z 1, weight = 4}
      val bm7_4 = BM.init {disc = z 7, level = z 1, weight = 4}
      val bm3_6 = BM.init {disc = z 3, level = z 1, weight = 6}
      val bm2_8 = BM.init {disc = z 2, level = z 1, weight = 8}
    in
      Expect.eq Int.toString ("B_4(5,1) dim", 1, fn () => BM.dimension bm5_4);
      Expect.eq R.toString ("B_4(5,1) a_2 = -4", R.fromInt (~4), fn () => RM.sub (BM.heckeOperator (bm5_4, 2), 0, 0));
      Expect.eq R.toString ("B_4(5,1) a_3 = 2", R.fromInt 2, fn () => RM.sub (BM.heckeOperator (bm5_4, 3), 0, 0));
      Expect.eq R.toString ("B_4(5,1) a_5 = -5", R.fromInt (~5), fn () => RM.sub (BM.heckeOperator (bm5_4, 5), 0, 0));
      (* Multiplicativity B_4(4) = B_4(2)^2 - 2^3 * I = 16 - 8 = 8 *)
      Expect.eq R.toString ("B_4(5,1) a_4 = a_2^2 - 8 = 8", R.fromInt 8,
        fn () => RM.sub (BM.heckeOperator (bm5_4, 4), 0, 0));

      Expect.eq Int.toString ("B_4(7,1) dim", 1, fn () => BM.dimension bm7_4);
      Expect.eq R.toString ("B_4(7,1) a_2 = -1", R.fromInt (~1), fn () => RM.sub (BM.heckeOperator (bm7_4, 2), 0, 0));
      Expect.eq R.toString ("B_4(7,1) a_3 = -2", R.fromInt (~2), fn () => RM.sub (BM.heckeOperator (bm7_4, 3), 0, 0));

      Expect.eq Int.toString ("B_6(3,1) dim", 1, fn () => BM.dimension bm3_6);
      Expect.eq R.toString ("B_6(3,1) a_2 = -6", R.fromInt (~6), fn () => RM.sub (BM.heckeOperator (bm3_6, 2), 0, 0));
      Expect.eq R.toString ("B_6(3,1) a_3 = 9", R.fromInt 9, fn () => RM.sub (BM.heckeOperator (bm3_6, 3), 0, 0));

      Expect.eq Int.toString ("B_8(2,1) dim", 1, fn () => BM.dimension bm2_8);
      Expect.eq R.toString ("B_8(2,1) a_2 = -8", R.fromInt (~8), fn () => RM.sub (BM.heckeOperator (bm2_8, 2), 0, 0));
      Expect.eq R.toString ("B_8(2,1) a_3 = 12", R.fromInt 12, fn () => RM.sub (BM.heckeOperator (bm2_8, 3), 0, 0))
    end

  (* ---- 3. ModSS (H147) tests ---- *)

  fun testModSS () : unit =
    let
      (* Verify ALL primes p in {2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37}:
         exact supersingular j-invariant count & Eichler-Deuring mass (p-1)/24! *)
      val primeCases = [
        (2, 1), (3, 1), (5, 1), (7, 1), (11, 2), (13, 1),
        (17, 2), (19, 2), (23, 3), (29, 3), (31, 3), (37, 3)
      ]
      val () = List.app (fn (p, expRank) =>
        let
          val ms = MS.init (z p)
          val js = MS.jInvariants ms
          val frob = MS.frobeniusOperator ms
          val expMass = q (p - 1, 24)
        in
          Expect.eq Int.toString ("ModSS(" ^ Int.toString p ^ ") rank", expRank, fn () => MS.rank ms);
          Expect.eq Int.toString ("ModSS(" ^ Int.toString p ^ ") #jInvariants", expRank, fn () => List.length js);
          Expect.eq R.toString ("ModSS(" ^ Int.toString p ^ ") Eichler-Deuring mass", expMass,
            fn () => MS.eichlerDeuringMass ms);
          Expect.that ("ModSS(" ^ Int.toString p ^ ") Frobenius F_p^2 = I",
            IM.mul (frob, frob) = IM.identity expRank)
        end) primeCases

      (* EXACT Hecke-module isomorphism ModSS(p) ~= BrandtMod(p, 1) for p = 11, 23, 37! *)
      val () = List.app (fn p =>
        let
          val ms = MS.init (z p)
          val bm = BM.init {disc = z p, level = z 1, weight = 2}
          val wSS = MS.monodromyPairing ms
          val tag = "ModSS(" ^ Int.toString p ^ ") vs BrandtMod(" ^ Int.toString p ^ ",1)"
          val t2 = MS.heckeOperator (ms, 2)
          val t3 = MS.heckeOperator (ms, 3)
        in
          Expect.eq Int.toString (tag ^ " same rank", BM.dimension bm, fn () => MS.rank ms);
          Expect.that (tag ^ " T_2 T_3 = T_3 T_2", IM.mul (t2, t3) = IM.mul (t3, t2));
          List.app (fn ell =>
            let
              val tSS = MS.heckeOperator (ms, ell)
              val tBM = BM.brandtMatrix (bm, ell)
              val cpSS = IM.charPoly tSS
              val cpBM = IM.charPoly tBM
            in
              Expect.eq (fn poly => IP.toString ("x", poly))
                (tag ^ " charpoly(T_" ^ Int.toString ell ^ ")", cpBM, fn () => cpSS);
              Expect.that (tag ^ " T_" ^ Int.toString ell ^ " monodromy self-adjoint",
                IM.mul (tSS, wSS) = IM.mul (wSS, IM.transpose tSS))
            end) [2, 3, 5, 7]
        end) [11, 23, 37]

      (* Component groups via monodromy pairing on ModSS *)
      val cg11 = MS.componentGroup (MS.init (z 11), NONE)
      val cg23 = MS.componentGroup (MS.init (z 23), NONE)
      val ms37 = MS.init (z 37)
      val cg37 = MS.componentGroup (ms37, NONE)
      val parts37 = MS.decompose (ms37, SOME (MS.cuspidalSubspace ms37))
      val tam37Parts = List.map (fn s => #tamagawa (MS.componentGroup (ms37, SOME s))) parts37
      (* Auxiliary level N > 1: 14a1 at p=2 (geom Z/6, rat Z/2, c_2 = 2) and p=7 (c_7 = 3) *)
      val cg14_2 = MS.componentGroup (MS.initWithLevel {prime = z 2, auxLevel = 7}, NONE)
      val cg14_7 = MS.componentGroup (MS.initWithLevel {prime = z 7, auxLevel = 2}, NONE)
    in
      Expect.eq Z.toString ("ModSS(11) c_11 = 5", z 5, fn () => #tamagawa cg11);
      Expect.eq infListStr ("ModSS(11) Phi_11 = Z/5", [z 5], fn () => AbelianGroup.invariants (#ratGroup cg11));
      Expect.eq Z.toString ("ModSS(23) c_23 = 11", z 11, fn () => #tamagawa cg23);
      Expect.eq Z.toString ("ModSS(37) c_37 = 3", z 3, fn () => #tamagawa cg37);
      Expect.that ("ModSS(37) simple factors have Tamagawa {1, 3}",
        (tam37Parts = [z 1, z 3]) orelse (tam37Parts = [z 3, z 1]));
      Expect.eq Z.toString ("ModSS(2, 7) geom order = 6", z 6, fn () => AbelianGroup.order (#geomGroup cg14_2));
      Expect.eq Z.toString ("ModSS(2, 7) rat c_2 = 2 (non-split mult)", z 2, fn () => #tamagawa cg14_2);
      Expect.eq Z.toString ("ModSS(7, 2) rat c_7 = 3 (split mult)", z 3, fn () => #tamagawa cg14_7)
    end

  (* ---- 4. ModAbVar (H148) tests ---- *)

  fun testModAbVar () : unit =
    let
      (* J_0(11): dim 1, simple, c_11 = 5, torsion = 5, modular degree = 1 *)
      val j11 = MV.jZero 11
      val cg11 = MV.componentGroup (j11, z 11)
      val l11 = MV.lSeriesData j11
      val () =
        (Expect.eq Int.toString ("J_0(11) dim", 1, fn () => MV.dimension j11);
         Expect.eq Int.toString ("J_0(11) level", 11, fn () => MV.level j11);
         Expect.that ("J_0(11) is simple", MV.isSimple j11);
         Expect.eq Int.toString ("J_0(11) End^0 dim", 1, fn () => MV.endomorphismAlgebraDim j11);
         Expect.eq Z.toString ("J_0(11) Tamagawa c_11", z 5, fn () => #tamagawa cg11);
         Expect.eq Z.toString ("J_0(11) torsionMultiple", z 5, fn () => MV.torsionMultiple (j11, 29));
         Expect.eq Z.toString ("J_0(11) cuspidalTorsionOrder", z 5, fn () => MV.cuspidalTorsionOrder j11);
         Expect.eq Z.toString ("J_0(11) modularDegree", z 1, fn () => MV.modularDegree j11);
         Expect.eq Z.toString ("J_0(11) L-series conductor", z 11, fn () => #conductor l11);
         Expect.eq Int.toString ("J_0(11) L-series degree", 2, fn () => #degree l11);
         Expect.that ("J_0(11) rootNumber = SOME 1", #rootNumber l11 = SOME 1))

      (* J_0(23): dim 2, simple, c_23 = 11, torsion = 11 *)
      val j23 = MV.jZero 23
      val cg23 = MV.componentGroup (j23, z 23)
      val l23 = MV.lSeriesData j23
      val () =
        (Expect.eq Int.toString ("J_0(23) dim", 2, fn () => MV.dimension j23);
         Expect.that ("J_0(23) is simple", MV.isSimple j23);
         Expect.eq Int.toString ("J_0(23) End^0 dim", 2, fn () => MV.endomorphismAlgebraDim j23);
         Expect.eq Z.toString ("J_0(23) Tamagawa c_23", z 11, fn () => #tamagawa cg23);
         Expect.eq Z.toString ("J_0(23) torsionMultiple", z 11, fn () => MV.torsionMultiple (j23, 29));
         Expect.eq Z.toString ("J_0(23) cuspidalTorsionOrder", z 11, fn () => MV.cuspidalTorsionOrder j23);
         Expect.eq Z.toString ("J_0(23) L-series conductor = 23^2 = 529", z 529, fn () => #conductor l23))

      (* J_0(37): dim 2, splits into 37a (a2=-2, c37=1, tors=1, md=2) + 37b (a2=0, c37=3, tors=3, md=2) *)
      val j37 = MV.jZero 37
      val dec37 = MV.isogenyDecomposition j37
      val () =
        (Expect.eq Int.toString ("J_0(37) dim", 2, fn () => MV.dimension j37);
         Expect.that ("J_0(37) not simple", not (MV.isSimple j37));
         Expect.eq Int.toString ("J_0(37) 2 simple factors", 2, fn () => List.length dec37);
         Expect.eq Int.toString ("J_0(37) End^0 dim", 2, fn () => MV.endomorphismAlgebraDim j37);
         Expect.eq Z.toString ("J_0(37) Tamagawa c_37", z 3, fn () => #tamagawa (MV.componentGroup (j37, z 37)));
         Expect.eq Z.toString ("J_0(37) torsionMultiple", z 3, fn () => MV.torsionMultiple (j37, 29));
         Expect.eq Z.toString ("J_0(37) cuspidalTorsionOrder", z 3, fn () => MV.cuspidalTorsionOrder j37);
         List.app (fn {variety = af, multiplicity = mult, newLevel = nl} =>
           let
             val a2 = RM.sub (MV.heckeOperator (af, 2), 0, 0)
             val c37 = #tamagawa (MV.componentGroup (af, z 37))
             val tMult = MV.torsionMultiple (af, 29)
             val tCusp = MV.cuspidalTorsionOrder af
             val md = MV.modularDegree af
             val w37 = RM.sub (MV.atkinLehner (af, 37), 0, 0)
           in
             Expect.eq Int.toString ("37 factor mult", 1, fn () => mult);
             Expect.eq Int.toString ("37 factor newLevel", 37, fn () => nl);
             Expect.eq Z.toString ("37 factor modularDegree = 2", z 2, fn () => md);
             if a2 = R.fromInt (~2) then
               (* 37a1: rank 1, w_37 = +1, c_37 = 1, torsion = 1 *)
               (Expect.eq R.toString ("37a w_37 = +1", R.one, fn () => w37);
                Expect.eq Z.toString ("37a c_37 = 1", z 1, fn () => c37);
                Expect.eq Z.toString ("37a torsionMultiple = 1", z 1, fn () => tMult);
                Expect.eq Z.toString ("37a cuspidalTorsionOrder = 1", z 1, fn () => tCusp))
             else
               (* 37b1: rank 0, w_37 = -1, c_37 = 3, torsion = 3 *)
               (Expect.eq R.toString ("37b a_2 = 0", R.zero, fn () => a2);
                Expect.eq R.toString ("37b w_37 = -1", R.fromInt (~1), fn () => w37);
                Expect.eq Z.toString ("37b c_37 = 3", z 3, fn () => c37);
                Expect.eq Z.toString ("37b torsionMultiple = 3", z 3, fn () => tMult);
                Expect.eq Z.toString ("37b cuspidalTorsionOrder = 3", z 3, fn () => tCusp))
           end) dec37)

      (* J_0(43): dim 3, splits into 43a (dim 1, c_43=1, tors=1, md=2) + 43b (dim 2, c_43=7, tors=7, md=2) *)
      val j43 = MV.jZero 43
      val dec43 = MV.isogenyDecomposition j43
      val dims43 = List.map (fn f => MV.dimension (#variety f)) dec43
      val () =
        (Expect.eq Int.toString ("J_0(43) dim", 3, fn () => MV.dimension j43);
         Expect.eq Int.toString ("J_0(43) End^0 dim", 3, fn () => MV.endomorphismAlgebraDim j43);
         Expect.that ("J_0(43) factor dims {1, 2}", dims43 = [1, 2] orelse dims43 = [2, 1]);
         Expect.eq Z.toString ("J_0(43) Tamagawa c_43", z 7, fn () => #tamagawa (MV.componentGroup (j43, z 43)));
         Expect.eq Z.toString ("J_0(43) torsionMultiple", z 7, fn () => MV.torsionMultiple (j43, 29));
         Expect.eq Z.toString ("J_0(43) cuspidalTorsionOrder", z 7, fn () => MV.cuspidalTorsionOrder j43);
         List.app (fn {variety = af, ...} =>
           let
             val d = MV.dimension af
             val c43 = #tamagawa (MV.componentGroup (af, z 43))
             val tMult = MV.torsionMultiple (af, 29)
             val tCusp = MV.cuspidalTorsionOrder af
             val md = MV.modularDegree af
           in
             Expect.eq Z.toString ("43 factor modularDegree = 2", z 2, fn () => md);
             if d = 1 then
               (Expect.eq Z.toString ("43a c_43 = 1", z 1, fn () => c43);
                Expect.eq Z.toString ("43a torsion = 1", z 1, fn () => tMult);
                Expect.eq Z.toString ("43a cuspidalTorsion = 1", z 1, fn () => tCusp))
             else
               (Expect.eq Z.toString ("43b c_43 = 7", z 7, fn () => c43);
                Expect.eq Z.toString ("43b torsion = 7", z 7, fn () => tMult);
                Expect.eq Z.toString ("43b cuspidalTorsion = 7", z 7, fn () => tCusp))
           end) dec43)

      (* J_0(14) and J_0(15): composite levels with exact split/non-split Tamagawa numbers *)
      val j14 = MV.jZero 14
      val j15 = MV.jZero 15
      val () =
        (Expect.eq Z.toString ("J_0(14) c_2 = 2", z 2, fn () => #tamagawa (MV.componentGroup (j14, z 2)));
         Expect.eq Z.toString ("J_0(14) c_7 = 3", z 3, fn () => #tamagawa (MV.componentGroup (j14, z 7)));
         Expect.eq Z.toString ("J_0(15) c_3 = 2", z 2, fn () => #tamagawa (MV.componentGroup (j15, z 3)));
         Expect.eq Z.toString ("J_0(15) c_5 = 4", z 4, fn () => #tamagawa (MV.componentGroup (j15, z 5))))

      (* Verify analytic functional equation of L(J_0(11), s) via LSeries.checkFeq *)
      val () =
        let
          val box : LSeries.domain_box = {
            center = RealBall.one,
            halfWidth = RealBall.fromRational 64 (q (1, 2)),
            tMax = RealBall.fromInt 2,
            derivOrder = 0
          }
          val h11 = LSeries.init 64 (#spec l11, box)
          val feqBits = LSeries.checkFeq 64 (h11, NONE)
        in
          Expect.that ("L(J_0(11), s) functional equation passes (< -20 bits)", feqBits < ~20)
        end

      (* J_0(22): dim 2, A_{11a}^2, End^0 dim = 4 *)
      val j22 = MV.jZero 22
      val dec22 = MV.isogenyDecomposition j22
      val () =
        (Expect.eq Int.toString ("J_0(22) dim", 2, fn () => MV.dimension j22);
         Expect.eq Int.toString ("J_0(22) 1 isogeny factor A_{11a}^2", 1, fn () => List.length dec22);
         Expect.eq Int.toString ("J_0(22) End^0 dim = 4", 4, fn () => MV.endomorphismAlgebraDim j22))

      (* J_1(11) and J_1(13): dim(J_1(13)) = 2, simple, exact Mazur-Tate torsionMultiple = 19! *)
      val j1_11 = MV.jOne 11
      val j1_13 = MV.jOne 13
    in
      Expect.eq Int.toString ("J_1(11) dim", 1, fn () => MV.dimension j1_11);
      Expect.eq Int.toString ("J_1(13) dim", 2, fn () => MV.dimension j1_13);
      Expect.that ("J_1(13) is simple", MV.isSimple j1_13);
      Expect.eq Z.toString ("J_1(13) torsionMultiple = 19 (Mazur-Tate)", z 19,
        fn () => MV.torsionMultiple (j1_13, 29))
    end

  (* ---- 5. ModFormExt (H144-H145) tests ---- *)

  fun testModFormExt () : unit =
    let
      (* Jacobi theta theta(z) = 1 + 2*q + 2*q^4 + 2*q^9 + 2*q^16 *)
      val th = ME.jacobiTheta ()
      val thCoefs = ModForm.coefs (th, 16, NONE)
      val expTh = [1, 2, 0, 0, 2, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 2]
      val () = List.app (fn i =>
        Expect.eq R.toString ("theta[" ^ Int.toString i ^ "]", R.fromInt (List.nth (expTh, i)),
          fn () => ratPolyConst (Vector.sub (thCoefs, i)))) (List.tabulate (17, fn i => i))

      (* Cohen-Eisenstein H_{5/2} and H_{7/2} *)
      val h52 = ME.cohenEisenstein 5
      val h52c = ModForm.coefs (h52, 8, NONE)
      val expH52 = [q (1, 120), q (~1, 12), R.zero, R.zero, q (~7, 12), q (~2, 5), R.zero, R.zero, R.fromInt (~1)]
      val () = List.app (fn i =>
        Expect.eq R.toString ("H_{5/2}[" ^ Int.toString i ^ "]", List.nth (expH52, i),
          fn () => ratPolyConst (Vector.sub (h52c, i)))) (List.tabulate (9, fn i => i))

      val h72 = ME.cohenEisenstein 7
      val h72c = ModForm.coefs (h72, 7, NONE)
      val expH72 = [q (~1, 252), R.zero, R.zero, q (~2, 9), q (~1, 2), R.zero, R.zero, q (~16, 7)]
      val () = List.app (fn i =>
        Expect.eq R.toString ("H_{7/2}[" ^ Int.toString i ^ "]", List.nth (expH72, i),
          fn () => ratPolyConst (Vector.sub (h72c, i)))) (List.tabulate (8, fn i => i))

      (* Kohnen plus-space dimensions on Gamma_0(4): 5/2, 7/2, 13/2 *)
      val () =
        (Expect.eq Int.toString ("dim S^+_{5/2}(Gamma_0(4))", 0,
           fn () => ME.kohnenPlusDim {level4N = 4, twoWeight = 5, cuspidal = true});
         Expect.eq Int.toString ("dim M^+_{5/2}(Gamma_0(4))", 1,
           fn () => ME.kohnenPlusDim {level4N = 4, twoWeight = 5, cuspidal = false});
         Expect.eq Int.toString ("dim S^+_{7/2}(Gamma_0(4))", 0,
           fn () => ME.kohnenPlusDim {level4N = 4, twoWeight = 7, cuspidal = true});
         Expect.eq Int.toString ("dim M^+_{7/2}(Gamma_0(4))", 1,
           fn () => ME.kohnenPlusDim {level4N = 4, twoWeight = 7, cuspidal = false});
         Expect.eq Int.toString ("dim S^+_{13/2}(Gamma_0(4))", 1,
           fn () => ME.kohnenPlusDim {level4N = 4, twoWeight = 13, cuspidal = true}))

      (* S^+_{13/2}(Gamma_0(4)): unique form whose Shimura lift is Ramanujan's Delta! *)
      val hs13 = ME.halfWeightSpace {level4N = 4, twoWeight = 13, nebentypusOpt = NONE, cuspidal = true}
      val kp13 = ME.kohnenPlusBasis hs13
      val () =
        (Expect.eq Int.toString ("#kohnenPlusBasis S^+_{13/2}(4)", 1, fn () => List.length kp13);
         let
           val f13 = hd kp13
           val a1 = ratPolyConst (ModForm.coef (f13, 1))
           val fNorm = ModForm.linear ([f13], [R.inv a1])
           val cs13 = ModForm.coefs (fNorm, 12, NONE)
           val (_, shimDelta) = ME.shimuraLift (hs13, fNorm, z 1)
           val deltaCoefs = ModForm.coefs (shimDelta, 6, NONE)
           val shimDirect = ME.shimuraCoefs (fNorm, 13, z 1, 4)
         in
           Expect.eq R.toString ("S^+_{13/2} a(4) = -56", R.fromInt (~56), fn () => ratPolyConst (Vector.sub (cs13, 4)));
           Expect.eq R.toString ("S^+_{13/2} a(5) = 120", R.fromInt 120, fn () => ratPolyConst (Vector.sub (cs13, 5)));
           Expect.eq R.toString ("S^+_{13/2} a(9) = 9", R.fromInt 9, fn () => ratPolyConst (Vector.sub (cs13, 9)));
           (* Verify Shimura lift matches Ramanujan tau(n): 1, -24, 252, -1472, 4830, -6048 *)
           Expect.eq R.toString ("Shimura(S^+_{13/2}) tau(1)", R.fromInt 1, fn () => ratPolyConst (Vector.sub (deltaCoefs, 1)));
           Expect.eq R.toString ("Shimura(S^+_{13/2}) tau(2)", R.fromInt (~24), fn () => ratPolyConst (Vector.sub (deltaCoefs, 2)));
           Expect.eq R.toString ("Shimura(S^+_{13/2}) tau(3)", R.fromInt 252, fn () => ratPolyConst (Vector.sub (deltaCoefs, 3)));
           Expect.eq R.toString ("Shimura(S^+_{13/2}) tau(4)", R.fromInt (~1472), fn () => ratPolyConst (Vector.sub (deltaCoefs, 4)));
           Expect.eq R.toString ("Shimura(S^+_{13/2}) tau(5)", R.fromInt 4830, fn () => ratPolyConst (Vector.sub (deltaCoefs, 5)));
           Expect.eq R.toString ("Shimura(S^+_{13/2}) tau(6)", R.fromInt (~6048), fn () => ratPolyConst (Vector.sub (deltaCoefs, 6)));
           Expect.eq R.toString ("shimuraCoefs direct tau(3)", R.fromInt 252, fn () => ratPolyConst (Vector.sub (shimDirect, 2)))
         end)

      (* S^+_{5/2}(Gamma_0(20)): 1-dim matching weight-4 level-5 newform (a_2=-4, a_3=2, a_5=-5)! *)
      val hs20 = ME.halfWeightSpace {level4N = 20, twoWeight = 5, nebentypusOpt = NONE, cuspidal = true}
      val kp20 = ME.kohnenPlusBasis hs20
      val () =
        (Expect.eq Int.toString ("dim S^+_{5/2}(Gamma_0(20))", 1, fn () => List.length kp20);
         let
           val f20 = hd kp20
           val a1 = ratPolyConst (ModForm.coef (f20, 1))
           val f20n = ModForm.linear ([f20], [R.inv a1])
           val (_, sh20) = ME.shimuraLift (hs20, f20n, z 1)
         in
           Expect.eq R.toString ("Shimura S^+_{5/2}(20) a_2 = -4", R.fromInt (~4),
             fn () => ratPolyConst (ModForm.coef (sh20, 2)));
           Expect.eq R.toString ("Shimura S^+_{5/2}(20) a_3 = 2", R.fromInt 2,
             fn () => ratPolyConst (ModForm.coef (sh20, 3)));
           Expect.eq R.toString ("Shimura S^+_{5/2}(20) a_5 = -5", R.fromInt (~5),
             fn () => ratPolyConst (ModForm.coef (sh20, 5)))
         end)

      (* Pollack-Stevens truncated distributions D_k(p^M): right-action associativity *)
      val d0 = ME.distFromMoments {
        prime = z 5, weight = 4, prec = 5,
        moments = Vector.fromList [z 3, z 7, z 11, z 2, z 4]
      }
      val gA : CS.mat = mat (2, 3, 5, 8)  (* in Sigma_0(5): 5 nmid 2, 5 | 5 *)
      val gB : CS.mat = mat (3, 1, 10, 4) (* in Sigma_0(5): 5 nmid 3, 5 | 10 *)
      val lhsAct = ME.distAct (ME.distAct (d0, gA), gB)
      val rhsAct = ME.distAct (d0, matMul (gA, gB))
      val () =
        Expect.that ("Pollack-Stevens D_4(5^5) right action associative",
          ME.distMoments lhsAct = ME.distMoments rhsAct)

      (* Pollack-Stevens overconvergent modular symbols & U_p eigenvalue on 11a1 at p = 3 and p = 5! *)
      val e11 = Ell.initQ {
        model = {a1 = R.zero, a2 = R.fromInt (~1), a3 = R.one, a4 = R.fromInt (~10), a6 = R.fromInt (~20)},
        prec = 64
      }
      val (ms11, sym11) = ModSym.fromEll (e11, 1)
      (* Ordinary prime p = 3 (a_3 = -1): alpha_3^2 + alpha_3 + 3 = 0 in Z_3 *)
      val omsSp3 = ME.omsInit {level = 11, weight = 2, prime = z 3, prec = 4}
      val {symbol = phi3, upEigenvalue = alpha3, slope = sl3} = ME.omsLiftClassical (omsSp3, sym11)
      val pf3 = Padic.makeField (z 3)
      val heckeCheck3 = Padic.add (pf3, Padic.add (pf3, Padic.mul (pf3, alpha3, alpha3), alpha3),
                                   Padic.fromInt (pf3, z 3, 4))
      val () =
        (Expect.eq Int.toString ("OMS 11a1 p=3 ordinary slope = 0", 0, fn () => sl3);
         Expect.that ("OMS 11a1 p=3 alpha_3^2 + alpha_3 + 3 = 0 (mod 3^4)",
           Padic.isZero heckeCheck3 orelse Padic.valuation heckeCheck3 >= 4);
         Expect.that ("OMS 11a1 p=3 U_3(phi) = alpha_3 * phi", ME.omsIsUpEigen (omsSp3, phi3, alpha3)))

      (* Ordinary prime p = 5 (a_5 = +1): alpha_5^2 - alpha_5 + 5 = 0 in Z_5 *)
      val omsSp5 = ME.omsInit {level = 11, weight = 2, prime = z 5, prec = 4}
      val {symbol = phi5, upEigenvalue = alpha5, slope = sl5} = ME.omsLiftClassical (omsSp5, sym11)
      val pf5 = Padic.makeField (z 5)
      val heckeCheck5 = Padic.add (pf5, Padic.sub (pf5, Padic.mul (pf5, alpha5, alpha5), alpha5),
                                   Padic.fromInt (pf5, z 5, 4))
      val () =
        (Expect.eq Int.toString ("OMS 11a1 p=5 ordinary slope = 0", 0, fn () => sl5);
         Expect.that ("OMS 11a1 p=5 alpha_5^2 - alpha_5 + 5 = 0 (mod 5^4)",
           Padic.isZero heckeCheck5 orelse Padic.valuation heckeCheck5 >= 4);
         Expect.that ("OMS 11a1 p=5 U_5(phi) = alpha_5 * phi", ME.omsIsUpEigen (omsSp5, phi5, alpha5)))

      (* Winding elements & intersection pairing & modular degree *)
      val () = List.app (fn (n, expOrd) =>
        let
          val m1 = ModSym.init {level = n, weight = 2, sign = 1}
          val {cuspidalOrder, ...} = ME.windingElement (m1, NONE)
          val m0 = ModSym.init {level = n, weight = 2, sign = 0}
          val pairMat = ME.intersectionPairing (m0, NONE)
        in
          Expect.eq Z.toString ("windingElement cuspidalOrder N=" ^ Int.toString n, z expOrd,
            fn () => cuspidalOrder);
          Expect.that ("intersectionPairing skew-symmetric N=" ^ Int.toString n,
            IM.transpose pairMat = IM.neg pairMat);
          Expect.eq Z.toString ("intersectionPairing unimodular det=1 N=" ^ Int.toString n, z 1,
            fn () => IM.det pairMat)
        end) [(11, 5), (23, 11), (37, 3)]

      (* Exact windingEval on 11a1 *)
      val wVal11 = ME.windingEval (ms11, sym11)
      fun expectErr (label : string, expectedKind : MathError.kind, thunk : unit -> 'a) : unit =
        let
          val ok =
            (ignore (thunk ()); false)
            handle MathError.Error {kind, ...} => kind = expectedKind
        in
          Expect.that (label, ok)
        end
    in
      Expect.that ("windingEval(11a1) non-zero (rank 0)", not (RP.isZero wVal11));
      expectErr ("CongSubgrp.gamma0 0 -> Domain", MathError.Domain, fn () => CS.gamma0 0);
      expectErr ("CongSubgrp.wordDecomposition non-member -> Domain", MathError.Domain,
        fn () => CS.wordDecomposition (CS.gamma0 11, mat (0, ~1, 1, 0)));
      expectErr ("BrandtMod.init even #primes D=6 -> Domain", MathError.Domain,
        fn () => BM.init {disc = z 6, level = z 1, weight = 2});
      expectErr ("BrandtMod.init odd weight -> Domain", MathError.Domain,
        fn () => BM.init {disc = z 11, level = z 1, weight = 3});
      expectErr ("ModSS.init composite -> NotPrime", MathError.NotPrime, fn () => MS.init (z 9));
      expectErr ("ModAbVar.jZero 0 -> Domain", MathError.Domain, fn () => MV.jZero 0);
      expectErr ("ModAbVar.componentGroup p^2 | N -> Domain", MathError.Domain,
        fn () => MV.componentGroup (MV.jZero 12, z 2));
      expectErr ("ModFormExt.halfWeightSpace 4 nmid N -> Domain", MathError.Domain,
        fn () => ME.halfWeightSpace {level4N = 6, twoWeight = 5, nebentypusOpt = NONE, cuspidal = true});
      expectErr ("ModFormExt.distAct not in Sigma_0(p) -> Domain", MathError.Domain,
        fn () => ME.distAct (d0, mat (1, 0, 1, 1)))
    end

  val tests =
    Test.describe "math/modform/modform_p7_part1"
      [Test.it "cong-subgrp-gamma0" testCongSubgrpGamma0,
       Test.it "cong-subgrp-gamma1-gamma-farey" testCongSubgrpGamma1AndGamma,
       Test.it "brandt-mod-weight2" testBrandtWeight2,
       Test.it "brandt-mod-higher-weights" testBrandtHigherWeights,
       Test.it "mod-ss-mestre-oesterle" testModSS,
       Test.it "mod-ab-var-stein" testModAbVar,
       Test.it "modform-ext-halfwt-oms-winding" testModFormExt]
end

structure ModFormP7Part1TestMain =
  Main (struct val name = "math/modform/modform_p7_part1" val tests = ModFormP7Part1Test.tests end)
val () = ModFormP7Part1TestMain.main ()
