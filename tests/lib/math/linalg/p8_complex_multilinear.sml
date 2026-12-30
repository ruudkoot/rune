(* libraries: test/unit collections rational random math/algebra math/nt math/poly math/realinf sparse/exact math/linalg *)
(* Pillar 8 (P8.M1) acceptance tests for lib/math/linalg Part B:
   ChainComplex (H62) and Multilinear (H63, Brooksbank-Wilson tensor spaces). *)

structure P8ComplexMultilinearTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure CC = ChainComplex
  structure ML = Multilinear
  structure VS = VecSpace

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun intVec (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map z xs)

  fun ratVecI (xs : int list) : R.t vector =
    Vector.fromList (List.map R.fromInt xs)

  fun ratVecQ (xs : (int * int) list) : R.t vector =
    Vector.fromList (List.map q xs)

  fun intMat (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map intVec rows))

  fun ratMatI (rows : int list list) : R.t MatCtx.mat =
    Vector.fromList (List.map ratVecI rows)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong error kind (" ^ msg ^ ")")

  fun vecEq (ctx : 'a RC.field_ctx) (a : 'a vector, b : 'a vector) : bool =
    Vector.length a = Vector.length b andalso
    let
      val eq = #equal (#ring ctx)
      fun go i =
        if i >= Vector.length a then true
        else eq (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun vecMatMul (ctx : 'a RC.field_ctx) (v : 'a vector, m : 'a MatCtx.mat) : 'a vector =
    let
      val r = #ring ctx
      val cols = if Vector.length m = 0 then 0 else Vector.length (Vector.sub (m, 0))
    in
      Vector.tabulate (cols, fn j =>
        let
          fun dot (i, acc) =
            if i >= Vector.length v then acc
            else dot (i + 1, #add r (acc, #mul r (Vector.sub (v, i), Vector.sub (Vector.sub (m, i), j))))
        in
          dot (0, #zero r)
        end)
    end

  (* ================================================================ *)
  (* 1. ChainComplex (H62)                                            *)
  (* ================================================================ *)

  fun testChainComplexZ () =
    let
      (* RP^2 CW complex: C_2 = Z --[2]--> C_1 = Z --[0]--> C_0 = Z *)
      val rp2 = CC.fromIntMats {
        low = 0,
        ranks = [1, 1, 1],
        diffs = [intMat [[0]], intMat [[2]]]
      }
      val h0RP2 = CC.homologyZ (rp2, 0)
      val h1RP2 = CC.homologyZ (rp2, 1)
      val h2RP2 = CC.homologyZ (rp2, 2)

      (* Sparse RP^2 via fromSparseZ *)
      val rp2Sparse = CC.fromSparseZ {
        low = 0,
        ranks = [1, 1, 1],
        diffs = [SparseMatBridge.intMatToCsr (intMat [[0]]),
                 SparseMatBridge.intMatToCsr (intMat [[2]])]
      }

      (* Klein bottle: C_2 = Z --[[0, 2]]--> C_1 = Z^2 --[[0],[0]]--> C_0 = Z *)
      val klein = CC.fromIntMats {
        low = 0,
        ranks = [1, 2, 1],
        diffs = [intMat [[0], [0]], intMat [[0, 2]]]
      }
      val h1Klein = CC.homologyZ (klein, 1)

      (* Exact short sequence: 0 -> Z --[[1, 2]]--> Z^2 --[[2], [-1]]--> Z -> 0 *)
      val exactSeq = CC.fromIntMats {
        low = 0,
        ranks = [1, 2, 1],
        diffs = [intMat [[2], [~1]], intMat [[1, 2]]]
      }

      (* Shift & DirectSum *)
      val rp2Shift = CC.shiftZ (rp2, 2) (* H_3(rp2[2]) = Z/2Z *)
      val moore3 = CC.fromIntMats {
        low = 0,
        ranks = [1, 1, 1],
        diffs = [intMat [[0]], intMat [[3]]]
      }
      val sumRP2M3 = CC.directSumZ (rp2, moore3) (* H_1 = Z/2Z (+) Z/3Z = Z/6Z! *)
      val sumRP2RP2 = CC.directSumZ (rp2, rp2)   (* H_1 = Z/2Z (+) Z/2Z *)

      (* Chain map RP^2 -> Moore(Z/4Z, 1) sending C_2 by *1, C_1 by *2, C_0 by *1:
         Check commutativity: d^{RP2}_2 * f_1 = [2] * [2] = [4] = [1] * [4] = f_2 * d^{M4}_2! *)
      val moore4 = CC.fromIntMats {
        low = 0,
        ranks = [1, 1, 1],
        diffs = [intMat [[0]], intMat [[4]]]
      }
      val cmapTors = CC.chainMapZ (rp2, moore4, [(0, intMat [[1]]), (1, intMat [[2]]), (2, intMat [[1]])])
      val indH1 = CC.inducedHomologyZ (cmapTors, 1)
      val gRP2 = AbelianGroup.fromCoords (h1RP2, intVec [1])
      val imgInM4 = MathMap.applyHom (indH1, gRP2)

      (* Mapping cone of id_{RP^2} MUST be exact! *)
      val idRP2 = CC.chainMapZ (rp2, rp2, [(0, intMat [[1]]), (1, intMat [[1]]), (2, intMat [[1]])])
      val coneIdRP2 = CC.mappingConeZ idRP2

      (* Mapping cone of multiplication-by-5 on S^1 (C_1 = Z -0-> C_0 = Z):
         Cone(f)_2 = Z, Cone(f)_1 = Z (+) Z, Cone(f)_0 = Z
         d_2 = [[0, 5]], d_1 = [[5], [0]] => H_1 = Z/5Z, H_0 = Z/5Z! *)
      val s1 = CC.fromIntMats {low = 0, ranks = [1, 1], diffs = [intMat [[0]]]}
      val mul5 = CC.chainMapZ (s1, s1, [(0, intMat [[5]]), (1, intMat [[5]])])
      val coneMul5 = CC.mappingConeZ mul5

      (* Invalid differential d_{k+1} * d_k <> 0 *)
      val badSpec = {low = 0, ranks = [1, 1, 1], diffs = [intMat [[1]], intMat [[2]]]}
    in
      Expect.that ("rp2-H0", AbelianGroup.freeRank h0RP2 = 1 andalso AbelianGroup.invariants h0RP2 = []);
      Expect.that ("rp2-H1-torsion-Z2", AbelianGroup.freeRank h1RP2 = 0 andalso AbelianGroup.invariants h1RP2 = [z 2]);
      Expect.that ("rp2-H2-zero", AbelianGroup.freeRank h2RP2 = 0 andalso AbelianGroup.invariants h2RP2 = []);
      Expect.that ("rp2-euler-and-exact", CC.eulerCharacteristicZ rp2 = 1 andalso not (CC.isExactZ rp2));
      Expect.that ("rp2-sparse-matches",
        AbelianGroup.invariants (CC.homologyZ (rp2Sparse, 1)) = [z 2] andalso
        CC.bettiNumberZ (rp2Sparse, 0) = 1);
      Expect.that ("klein-H1",
        AbelianGroup.freeRank h1Klein = 1 andalso AbelianGroup.invariants h1Klein = [z 2] andalso
        CC.eulerCharacteristicZ klein = 0);
      Expect.that ("exact-sequence-Z", CC.isExactZ exactSeq);
      Expect.that ("shift-Z",
        AbelianGroup.invariants (CC.homologyZ (rp2Shift, 3)) = [z 2] andalso
        CC.bettiNumberZ (rp2Shift, 2) = 1);
      Expect.that ("directSum-Z-torsion-merge",
        AbelianGroup.invariants (CC.homologyZ (sumRP2M3, 1)) = [z 6] andalso
        AbelianGroup.invariants (CC.homologyZ (sumRP2RP2, 1)) = [z 2, z 2]);
      Expect.that ("induced-homology-torsion-injection",
        AbelianGroup.toCoords imgInM4 = intVec [2]);
      Expect.that ("mappingCone-id-RP2-exact", CC.isExactZ coneIdRP2);
      Expect.that ("mappingCone-mul5-H1-Z5",
        AbelianGroup.freeRank (CC.homologyZ (coneMul5, 1)) = 0 andalso
        AbelianGroup.invariants (CC.homologyZ (coneMul5, 1)) = [z 5] andalso
        AbelianGroup.invariants (CC.homologyZ (coneMul5, 0)) = [z 5] andalso
        AbelianGroup.freeRank (CC.homologyZ (coneMul5, 2)) = 0);
      Expect.that ("verifyBoundaryZ-rejects-bad", not (CC.verifyBoundaryZ badSpec));
      expectMathError ("fromIntMats-rejects-bad", MathError.Domain, fn () => CC.fromIntMats badSpec);
      Expect.that ("verifyChainMapZ-rejects-noncommuting",
        not (CC.verifyChainMapZ (rp2, moore4, [(0, intMat [[1]]), (1, intMat [[1]]), (2, intMat [[1]])])))
    end

  fun testChainComplexField () =
    let
      val qCtx = RC.ratFieldCtx
      val f2Ctx = #field RC.gf2FiniteFieldCtx
      (* Universal Coefficient Theorem on RP^2: over Q vs over F_2! *)
      val rp2Q = CC.fromFieldMats qCtx {
        low = 0,
        ranks = [1, 1, 1],
        diffs = [ratMatI [[0]], ratMatI [[2]]]
      }
      val rp2F2 = CC.fromFieldMats f2Ctx {
        low = 0,
        ranks = [1, 1, 1],
        diffs = [Vector.fromList [Vector.fromList [false]],
                 Vector.fromList [Vector.fromList [false]]] (* 2 = 0 in F_2! *)
      }
      (* Quasi-isomorphism from 3-term complex to 1-term complex over Q:
         A: 0 -> Q -[[1, 0]]-> Q^2 -[[0],[0]]-> Q -> 0  (H_0 = Q, H_1 = Q, H_2 = 0)
         B: 0 -> 0 -> Q -[[0]]-> Q -> 0                 (H_0 = Q, H_1 = Q)
         f_0 = [1], f_1 = [[0], [1]] (kills first coord which is im d_2!) *)
      val cA = CC.fromFieldMats qCtx {
        low = 0,
        ranks = [1, 2, 1],
        diffs = [ratMatI [[0], [0]], ratMatI [[1, 0]]]
      }
      val cB = CC.fromFieldMats qCtx {
        low = 0,
        ranks = [1, 1],
        diffs = [ratMatI [[0]]]
      }
      val qiso = CC.chainMapField (cA, cB, [(0, ratMatI [[1]]), (1, ratMatI [[0], [1]])])
      val ind0 = CC.inducedHomologyField (qiso, 0)
      val ind1 = CC.inducedHomologyField (qiso, 1)
      val coneQiso = CC.mappingConeField qiso
    in
      Expect.that ("rp2-Q-betti",
        CC.bettiNumberField (rp2Q, 0) = 1 andalso CC.bettiNumberField (rp2Q, 1) = 0 andalso
        CC.bettiNumberField (rp2Q, 2) = 0 andalso CC.eulerCharacteristicField rp2Q = 1);
      Expect.that ("rp2-F2-betti",
        CC.bettiNumberField (rp2F2, 0) = 1 andalso CC.bettiNumberField (rp2F2, 1) = 1 andalso
        CC.bettiNumberField (rp2F2, 2) = 1 andalso CC.eulerCharacteristicField rp2F2 = 1);
      Expect.that ("qiso-induced-iso",
        MatCtx.rank qCtx (#matrix ind0) = 1 andalso MatCtx.rank qCtx (#matrix ind1) = 1);
      Expect.that ("qiso-mappingCone-exact", CC.isExactField coneQiso)
    end

  (* ================================================================ *)
  (* 2. Multilinear (H63, Brooksbank-Wilson Tensor Spaces)            *)
  (* ================================================================ *)

  (* 3D Lie algebra so(3) = cross product over Q *)
  fun mkSo3Q () : R.t ML.tensor =
    ML.fromAlgebraTable (RC.ratFieldCtx, 3, fn (i, j) =>
      if i = 0 andalso j = 1 then ratVecI [0, 0, 1]
      else if i = 1 andalso j = 0 then ratVecI [0, 0, ~1]
      else if i = 1 andalso j = 2 then ratVecI [1, 0, 0]
      else if i = 2 andalso j = 1 then ratVecI [~1, 0, 0]
      else if i = 2 andalso j = 0 then ratVecI [0, 1, 0]
      else if i = 0 andalso j = 2 then ratVecI [0, ~1, 0]
      else ratVecI [0, 0, 0])

  (* 4D Hamilton Quaternions H over Q: basis 1, i, j, k *)
  fun mkQuatQ () : R.t ML.tensor =
    ML.fromAlgebraTable (RC.ratFieldCtx, 4, fn (a, b) =>
      case (a, b) of
        (0, 0) => ratVecI [1, 0, 0, 0]
      | (0, 1) => ratVecI [0, 1, 0, 0]
      | (0, 2) => ratVecI [0, 0, 1, 0]
      | (0, 3) => ratVecI [0, 0, 0, 1]
      | (1, 0) => ratVecI [0, 1, 0, 0]
      | (1, 1) => ratVecI [~1, 0, 0, 0]
      | (1, 2) => ratVecI [0, 0, 0, 1]
      | (1, 3) => ratVecI [0, 0, ~1, 0]
      | (2, 0) => ratVecI [0, 0, 1, 0]
      | (2, 1) => ratVecI [0, 0, 0, ~1]
      | (2, 2) => ratVecI [~1, 0, 0, 0]
      | (2, 3) => ratVecI [0, 1, 0, 0]
      | (3, 0) => ratVecI [0, 0, 0, 1]
      | (3, 1) => ratVecI [0, 0, 1, 0]
      | (3, 2) => ratVecI [0, ~1, 0, 0]
      | (3, 3) => ratVecI [~1, 0, 0, 0]
      | _ => ratVecI [0, 0, 0, 0])

  (* 3D Simple Jordan algebra H_2(Q): basis e_0 = [[1,0],[0,0]], e_1 = [[0,0],[0,1]], e_2 = [[0,1],[1,0]]
     under A o B = (1/2)*(AB + BA):
     e_0 o e_0 = e_0, e_1 o e_1 = e_1, e_0 o e_1 = 0,
     e_0 o e_2 = (1/2) e_2, e_1 o e_2 = (1/2) e_2, e_2 o e_2 = e_0 + e_1. *)
  fun mkJordanH2Q () : R.t ML.tensor =
    ML.fromAlgebraTable (RC.ratFieldCtx, 3, fn (a, b) =>
      case (a, b) of
        (0, 0) => ratVecQ [(1, 1), (0, 1), (0, 1)]
      | (1, 1) => ratVecQ [(0, 1), (1, 1), (0, 1)]
      | (2, 2) => ratVecQ [(1, 1), (1, 1), (0, 1)]
      | (0, 2) => ratVecQ [(0, 1), (0, 1), (1, 2)]
      | (2, 0) => ratVecQ [(0, 1), (0, 1), (1, 2)]
      | (1, 2) => ratVecQ [(0, 1), (0, 1), (1, 2)]
      | (2, 1) => ratVecQ [(0, 1), (0, 1), (1, 2)]
      | _ => ratVecQ [(0, 1), (0, 1), (0, 1)])

  (* 3D Heisenberg Lie algebra: [e_0, e_1] = e_2 *)
  fun mkHeisenbergQ () : R.t ML.tensor =
    ML.fromAlgebraTable (RC.ratFieldCtx, 3, fn (a, b) =>
      case (a, b) of
        (0, 1) => ratVecI [0, 0, 1]
      | (1, 0) => ratVecI [0, 0, ~1]
      | _ => ratVecI [0, 0, 0])

  fun verifyDerivationTuple (t : 'a ML.tensor, ds : 'a MatCtx.mat vector) : bool =
    let
      val ctx = ML.field t
      val r = #ring ctx
      val d1 = Vector.sub (ML.domainDims t, 0)
      val d2 = Vector.sub (ML.domainDims t, 1)
      val d0 = ML.codomainDim t
      val (m0, m1, m2) = (Vector.sub (ds, 0), Vector.sub (ds, 1), Vector.sub (ds, 2))
      fun checkI i =
        if i >= d1 then true
        else
          let
            val ei = Vector.tabulate (d1, fn p => if p = i then #one r else #zero r)
            val eiM1 = Vector.sub (m1, i)
            fun checkJ j =
              if j >= d2 then true
              else
                let
                  val ej = Vector.tabulate (d2, fn p => if p = j then #one r else #zero r)
                  val ejM2 = Vector.sub (m2, j)
                  val t1 = ML.eval (t, [eiM1, ej])
                  val t2 = ML.eval (t, [ei, ejM2])
                  val lhs = Vector.tabulate (d0, fn k => #add r (Vector.sub (t1, k), Vector.sub (t2, k)))
                  val rhs = vecMatMul ctx (ML.eval (t, [ei, ej]), m0)
                in
                  vecEq ctx (lhs, rhs) andalso checkJ (j + 1)
                end
          in
            checkJ 0 andalso checkI (i + 1)
          end
    in
      checkI 0
    end

  fun verifyCentroidTuple (t : 'a ML.tensor, cs : 'a MatCtx.mat vector) : bool =
    let
      val ctx = ML.field t
      val r = #ring ctx
      val d1 = Vector.sub (ML.domainDims t, 0)
      val d2 = Vector.sub (ML.domainDims t, 1)
      val (c0, c1, c2) = (Vector.sub (cs, 0), Vector.sub (cs, 1), Vector.sub (cs, 2))
      fun checkI i =
        if i >= d1 then true
        else
          let
            val ei = Vector.tabulate (d1, fn p => if p = i then #one r else #zero r)
            val eiC1 = Vector.sub (c1, i)
            fun checkJ j =
              if j >= d2 then true
              else
                let
                  val ej = Vector.tabulate (d2, fn p => if p = j then #one r else #zero r)
                  val ejC2 = Vector.sub (c2, j)
                  val rhs = vecMatMul ctx (ML.eval (t, [ei, ej]), c0)
                  val l1 = ML.eval (t, [eiC1, ej])
                  val l2 = ML.eval (t, [ei, ejC2])
                in
                  vecEq ctx (l1, rhs) andalso vecEq ctx (l2, rhs) andalso checkJ (j + 1)
                end
          in
            checkJ 0 andalso checkI (i + 1)
          end
    in
      checkI 0
    end

  fun testMultilinearAlgebras () =
    let
      val qCtx = RC.ratFieldCtx
      val so3 = mkSo3Q ()
      val quat = mkQuatQ ()
      val jord = mkJordanH2Q ()
      val heis = mkHeisenbergQ ()

      val so3Der = ML.derivations so3
      val so3AlgDer = ML.algebraDerivations so3
      val so3Cent = ML.centroid so3
      val so3Adj = ML.adjointAlgebra so3

      val quatDer = ML.derivations quat
      val quatAlgDer = ML.algebraDerivations quat
      val quatCent = ML.centroid quat
      val quatLN = ML.leftNucleus quat
      val quatMN = ML.midNucleus quat
      val quatRN = ML.rightNucleus quat

      val jordCent = ML.centroid jord
      val jordLN = ML.leftNucleus jord
      val jordMN = ML.midNucleus jord
      val jordRN = ML.rightNucleus jord
      val jordAdj = ML.adjointAlgebra jord

      val heisAlgDer = ML.algebraDerivations heis
      val heisForms = ML.systemOfForms heis
      val heisSlice = ML.slice (heis, 0, 2)
      val heisContract = ML.contraction (heis, 0, ratVecI [0, 0, 1])

      (* Valence-4 trilinear map V_1 x V_2 x V_3 -> V_0: (x, y, z) |-> (x_0 y_0 z_0, x_1 y_1 z_1) *)
      val tri = ML.fromTabulate (qCtx, [2, 2, 2], 2, fn idxs =>
        case idxs of
          [0, 0, 0] => ratVecI [1, 0]
        | [1, 1, 1] => ratVecI [0, 1]
        | _ => ratVecI [0, 0])
      val triCent = ML.centroid tri
      val triDer = ML.derivations tri
      val triCon = ML.contraction (tri, 1, ratVecI [1, 1]) (* bilinear (y, z) |-> (y_0 z_0, y_1 z_1) *)
    in
      (* so(3) checks *)
      Expect.that ("so3-props",
        ML.valence so3 = 3 andalso ML.isAlternating so3 andalso not (ML.isSymmetric so3) andalso
        ML.isNondegenerate so3 andalso VS.dimension (ML.image so3) = 3);
      Expect.that ("so3-algDeriv-dim3", List.length so3AlgDer = 3);
      Expect.that ("so3-derivations-valid",
        #dim so3Der >= 3 andalso List.all (fn d => verifyDerivationTuple (so3, d)) (#basis so3Der));
      Expect.that ("so3-centroid-dim1",
        #dim so3Cent = 1 andalso List.all (fn c => verifyCentroidTuple (so3, c)) (#basis so3Cent));
      Expect.that ("so3-adjoint-star", #isStarAlgebra so3Adj andalso Option.isSome (#involutionOpt so3Adj));

      (* Hamilton quaternions H checks *)
      Expect.that ("quat-nondeg-nonsym",
        ML.isNondegenerate quat andalso not (ML.isSymmetric quat) andalso not (ML.isAlternating quat));
      Expect.that ("quat-centroid-dim1",
        #dim quatCent = 1 andalso List.all (fn c => verifyCentroidTuple (quat, c)) (#basis quatCent));
      Expect.that ("quat-nuclei-dim4",
        #dim quatLN = 4 andalso #dim quatMN = 4 andalso #dim quatRN = 4);
      Expect.that ("quat-algDeriv-dim3", List.length quatAlgDer = 3);
      Expect.that ("quat-derivations-valid",
        List.all (fn d => verifyDerivationTuple (quat, d)) (#basis quatDer));

      (* Jordan algebra H_2(Q) checks *)
      Expect.that ("jordan-sym-nondeg",
        ML.isSymmetric jord andalso not (ML.isAlternating jord) andalso ML.isNondegenerate jord);
      Expect.that ("jordan-central-simple-nonassoc",
        #dim jordCent = 1 andalso #dim jordLN = 1 andalso #dim jordMN = 1 andalso #dim jordRN = 1 andalso
        #isStarAlgebra jordAdj);

      (* Heisenberg Lie algebra checks *)
      Expect.that ("heisenberg-rad-and-deriv",
        ML.isAlternating heis andalso not (ML.isNondegenerate heis) andalso
        VS.dimension (ML.radical (heis, 1)) = 1 andalso VS.dimension (ML.image heis) = 1 andalso
        List.length heisAlgDer = 6 andalso List.length heisForms = 3 andalso
        ML.equal (heisSlice, heisContract));

      (* Valence-4 trilinear checks *)
      Expect.that ("trilinear-valence4",
        ML.valence tri = 4 andalso ML.isSymmetric tri andalso ML.isNondegenerate tri andalso
        #dim triCent = 2 andalso #dim triDer >= 4 andalso ML.valence triCon = 3 andalso
        vecEq qCtx (ML.eval (triCon, [ratVecI [2, 3], ratVecI [5, 7]]), ratVecI [10, 21]))
    end

  fun testMultilinearDecompositions () =
    let
      val qCtx = RC.ratFieldCtx
      (* 1. Central decomposition over Q of scrambled so(3) (+) H (dim 7)! *)
      val so3 = mkSo3Q ()
      val quat = mkQuatQ ()
      val ds7 = ML.directSum [so3, quat]
      val h0 = ratMatI [
        [1, 0, 1, 0, 0, 0, 0],
        [0, 1, 0, 1, 0, 0, 0],
        [0, 0, 1, 0, 1, 0, 0],
        [0, 0, 0, 1, 0, 1, 0],
        [0, 0, 0, 0, 1, 0, 1],
        [1, 0, 0, 0, 0, 1, 0],
        [0, 1, 0, 0, 0, 0, 1]
      ]
      val h1 = ratMatI [
        [1, 1, 0, 0, 0, 0, 0],
        [0, 1, 1, 0, 0, 0, 0],
        [0, 0, 1, 1, 0, 0, 0],
        [0, 0, 0, 1, 1, 0, 0],
        [0, 0, 0, 0, 1, 1, 0],
        [0, 0, 0, 0, 0, 1, 1],
        [0, 0, 0, 0, 0, 0, 1]
      ]
      val h2 = ratMatI [
        [1, 0, 0, 0, 0, 0, 1],
        [1, 1, 0, 0, 0, 0, 0],
        [0, 1, 1, 0, 0, 0, 0],
        [0, 0, 1, 1, 0, 0, 0],
        [0, 0, 0, 1, 1, 0, 0],
        [0, 0, 0, 0, 1, 1, 0],
        [0, 0, 0, 0, 0, 1, 1]
      ]
      val isoH = Vector.fromList [h0, h1, h2]
      val scrambled7 = ML.applyIsotopism (ds7, isoH)
      val {summands = sum7, idempotents = idem7, isotopism = iso7} = ML.centralDecompositionRat scrambled7
      val sum7Dims = List.map ML.codomainDim sum7

      (* 2. Central decomposition over F_2 of scrambled F_4 (+) F_4 (tests Berlekamp Frobenius splitting!) *)
      val f2FF = RC.gf2FiniteFieldCtx
      val f2Ctx = #field f2FF
      (* F_4 = F_2[w]/(w^2 + w + 1): e_0 = 1, e_1 = w *)
      val f4Alg = ML.fromAlgebraTable (f2Ctx, 2, fn (a, b) =>
        case (a, b) of
          (0, 0) => Vector.fromList [true, false]
        | (0, 1) => Vector.fromList [false, true]
        | (1, 0) => Vector.fromList [false, true]
        | (1, 1) => Vector.fromList [true, true]
        | _ => Vector.fromList [false, false])
      val f4Sum = ML.directSum [f4Alg, f4Alg]
      fun bMat rows = Vector.fromList (List.map (fn r => Vector.fromList (List.map (fn x => x <> 0) r)) rows)
      val g4 = bMat [[1, 1, 0, 1], [0, 1, 1, 0], [0, 0, 1, 1], [1, 0, 0, 1]]
      val f4Scrambled = ML.applyIsotopism (f4Sum, Vector.fromList [g4, g4, g4])
      val f4Cent = ML.centroid f4Scrambled
      val {summands = f4Parts, isotopism = f4Iso, ...} = ML.centralDecompositionFinite f2FF f4Scrambled

      (* 3. Orthogonal domain decomposition of a scrambled pencil of two symmetric 4x4 forms over Q:
         F_0 = I_4, F_1 = diag(1, 1, 3, 3) conjugated by P => splits V into two orthogonal 2D spaces! *)
      val f0 = ratMatI [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
      val f1 = ratMatI [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 3, 0], [0, 0, 0, 3]]
      val p4 = ratMatI [[1, 1, 0, 1], [0, 1, 1, 0], [1, 0, 1, 1], [0, 0, 1, 2]]
      val qRing = #ring qCtx
      val f0s = MatCtx.mul qRing (MatCtx.mul qRing (p4, f0), MatCtx.transpose p4)
      val f1s = MatCtx.mul qRing (MatCtx.mul qRing (p4, f1), MatCtx.transpose p4)
      val pencil = ML.fromBilinearForms (qCtx, [f0s, f1s])
      val {blocks = pBlocks, subspaces = pSubs, ...} = ML.orthogonalDecompositionRat pencil
      (* Verify cross terms vanish between distinct orthogonal blocks *)
      val crossZero =
        case pSubs of
          [(u1, _), (u2, _)] =>
            VS.dimension u1 = 2 andalso VS.dimension u2 = 2 andalso
            Vector.all (fn x => Vector.all (fn y => Vector.all R.isZero (ML.eval (pencil, [x, y]))) (VS.basis u2))
              (VS.basis u1)
        | _ => false
      (* 4. Central decomposition of H (+) H (two ISOMORPHIC 4D summands over Q, dim 8!) *)
      val quat2 = ML.directSum [quat, quat]
      val q8 = ratMatI [
        [1, 0, 0, 0, 1, 0, 0, 0],
        [0, 1, 0, 0, 0, 1, 0, 0],
        [0, 0, 1, 0, 0, 0, 1, 0],
        [0, 0, 0, 1, 0, 0, 0, 1],
        [0, 1, 0, 0, ~1, 0, 0, 0],
        [0, 0, 1, 0, 0, ~1, 0, 0],
        [0, 0, 0, 1, 0, 0, ~1, 0],
        [2, 0, 0, 0, 0, 0, 0, ~1]
      ]
      val quat2Scram = ML.applyIsotopism (quat2, Vector.fromList [q8, q8, q8])
      val {summands = q2Parts, isotopism = q2Iso, ...} = ML.centralDecompositionRat quat2Scram

      (* 5. Non-square homotopism check: canonical inclusion so(3) -> so(3) (+) H *)
      val incMat = ratMatI [
        [1, 0, 0, 0, 0, 0, 0],
        [0, 1, 0, 0, 0, 0, 0],
        [0, 0, 1, 0, 0, 0, 0]
      ]
      val incHom = Vector.fromList [incMat, incMat, incMat]

      (* 6. Orthogonal decomposition over finite field F_5 *)
      val f5 = FiniteField.init (z 5, 1)
      val f5FF = FiniteField.finiteFieldCtx f5
      val f5Ctx = #field f5FF
      fun f5M rows = Vector.fromList (List.map (fn r => Vector.fromList (List.map (fn x => FiniteField.ofInt (f5, z x)) r)) rows)
      val a5 = f5M [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
      val b5 = f5M [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 2, 0], [0, 0, 0, 2]]
      val p5 = f5M [[1, 1, 0, 1], [0, 1, 1, 0], [1, 0, 1, 1], [0, 0, 1, 2]]
      val f5R = #ring f5Ctx
      val a5s = MatCtx.mul f5R (MatCtx.mul f5R (p5, a5), MatCtx.transpose p5)
      val b5s = MatCtx.mul f5R (MatCtx.mul f5R (p5, b5), MatCtx.transpose p5)
      val pen5 = ML.fromBilinearForms (f5Ctx, [a5s, b5s])
      val {blocks = p5Blocks, ...} = ML.orthogonalDecompositionFinite f5FF pen5
    in
      Expect.that ("isotopismCheck-true", ML.isotopismCheck (scrambled7, ds7, isoH));
      Expect.that ("isotopismCheck-false-wrong-dir", not (ML.isotopismCheck (ds7, scrambled7, isoH)));
      Expect.that ("homotopism-nonsquare-not-isotopism",
        ML.homotopismCheck (so3, ds7, incHom) andalso not (ML.isotopismCheck (so3, ds7, incHom)));
      Expect.that ("centralDecomp-Q-so3+quat",
        List.length sum7 = 2 andalso List.length idem7 = 2 andalso
        (sum7Dims = [3, 4] orelse sum7Dims = [4, 3]) andalso
        ML.isotopismCheck (ML.directSum sum7, scrambled7, iso7));
      Expect.that ("centralDecomp-Q-quat+quat",
        List.length q2Parts = 2 andalso List.all (fn s => ML.codomainDim s = 4) q2Parts andalso
        ML.isotopismCheck (ML.directSum q2Parts, quat2Scram, q2Iso));
      Expect.that ("centralDecomp-F2-F4+F4",
        #dim f4Cent = 4 andalso List.length f4Parts = 2 andalso
        List.all (fn s => ML.codomainDim s = 2) f4Parts andalso
        ML.isotopismCheck (ML.directSum f4Parts, f4Scrambled, f4Iso));
      Expect.that ("orthDecomp-Q-pencil",
        List.length pBlocks = 2 andalso crossZero);
      Expect.that ("orthDecomp-F5-pencil", List.length p5Blocks = 2)
    end

  val tests =
    Test.describe "math/linalg/p8-complex-multilinear"
      [Test.it "chain-complex-Z-H62" testChainComplexZ,
       Test.it "chain-complex-field-H62" testChainComplexField,
       Test.it "multilinear-algebras-H63" testMultilinearAlgebras,
       Test.it "multilinear-decompositions-H63" testMultilinearDecompositions]
end

structure P8ComplexMultilinearTestMain =
  Main (struct val name = "math/linalg/p8-complex-multilinear" val tests = P8ComplexMultilinearTest.tests end)
val () = P8ComplexMultilinearTestMain.main ()
