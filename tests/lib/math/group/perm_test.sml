(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/group *)
(* Pillar 1 Milestone P1.M1 acceptance and GAP 4.12.1 cross-check suite for
   GroupBudget, GroupOps, SpinBasis, SlpGroup, BlackBoxGroup, Bsgs, PermGroup,
   PermBacktrack, and PermSubgroups. *)

structure GroupP1M1Test =
struct
  val bdg = GroupBudget.default
  val oneI = IntInf.fromInt 1

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun intInfListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.that
      (label ^ " (got " ^ IntInf.toString actual ^ ", expected " ^ IntInf.toString expected ^ ")",
       actual = expected)

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.that
      (label ^ " (got " ^ Int.toString actual ^ ", expected " ^ Int.toString expected ^ ")",
       actual = expected)

  fun expectIntInfList (label : string, actual : IntInf.int list, expected : IntInf.int list) : unit =
    Expect.that
      (label ^ " (got " ^ intInfListShow actual ^ ", expected " ^ intInfListShow expected ^ ")",
       actual = expected)

  (* Standard GAP 4.12.1 reference groups *)
  fun mkM11 () : PermGroup.t =
    PermGroup.fromGens bdg
      (11,
       [Perm.fromCycles (11, [[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]]),
        Perm.fromCycles (11, [[3, 7, 11, 8], [4, 10, 5, 6]])])

  fun mkM12 () : PermGroup.t =
    PermGroup.fromGens bdg
      (12,
       [Perm.fromCycles (12, [[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]]),
        Perm.fromCycles (12, [[3, 7, 11, 8], [4, 10, 5, 6]]),
        Perm.fromCycles (12, [[1, 12], [2, 11], [3, 6], [4, 8], [5, 9], [7, 10]])])

  fun mkPsl27 () : PermGroup.t =
    PermGroup.fromGens bdg
      (8,
       [Perm.fromCycles (8, [[3, 7, 5], [4, 8, 6]]),
        Perm.fromCycles (8, [[1, 2, 6], [3, 4, 8]])])

  fun mkAgl17 () : PermGroup.t =
    PermGroup.fromGens bdg
      (7,
       [Perm.fromCycles (7, [[1, 2, 3, 4, 5, 6, 7]]),
        Perm.fromCycles (7, [[2, 4, 3, 7, 5, 6]])])

  fun mkQ8 () : PermGroup.t =
    PermGroup.fromGens bdg
      (8,
       [Perm.fromCycles (8, [[1, 2, 3, 4], [5, 6, 7, 8]]),
        Perm.fromCycles (8, [[1, 5, 3, 7], [2, 8, 4, 6]])])

  (* ---- 1. GroupBudget ---- *)
  fun testGroupBudget () =
    let
      val d = GroupBudget.default
      val s = GroupBudget.strict16MiB
      val d2 = GroupBudget.withMath (d, MathBudget.strict16MiB)
    in
      Expect.that ("default > strict16MiB cosets", #maxCosets d > #maxCosets s);
      Expect.that ("withMath updates math field", #maxMatrixDim (#math d2) = #maxMatrixDim MathBudget.strict16MiB);
      GroupBudget.checkCosets (s, "test", 0);
      GroupBudget.checkCosets (s, "test", #maxCosets s);
      GroupBudget.checkBacktrackNodes (s, "test", #maxBacktrackNodes s);
      GroupBudget.checkRewriteRules (s, "test", #maxRewriteRules s);
      GroupBudget.checkFsaStates (s, "test", #maxFsaStates s);
      GroupBudget.checkSubgroups (s, "test", #maxSubgroups s);
      GroupBudget.checkCompTreeDepth (s, "test", #maxCompTreeDepth s);
      expectMathError ("checkCosets overflow", MathError.Budget, fn () => GroupBudget.checkCosets (s, "t", #maxCosets s + 1));
      expectMathError ("checkCosets negative", MathError.Budget, fn () => GroupBudget.checkCosets (s, "t", ~1));
      expectMathError ("checkBacktrackNodes overflow", MathError.Budget, fn () => GroupBudget.checkBacktrackNodes (s, "t", #maxBacktrackNodes s + 1));
      expectMathError ("checkRewriteRules overflow", MathError.Budget, fn () => GroupBudget.checkRewriteRules (s, "t", #maxRewriteRules s + 1));
      expectMathError ("checkFsaStates overflow", MathError.Budget, fn () => GroupBudget.checkFsaStates (s, "t", #maxFsaStates s + 1));
      expectMathError ("checkSubgroups overflow", MathError.Budget, fn () => GroupBudget.checkSubgroups (s, "t", #maxSubgroups s + 1));
      expectMathError ("checkCompTreeDepth overflow", MathError.Budget, fn () => GroupBudget.checkCompTreeDepth (s, "t", #maxCompTreeDepth s + 1))
    end

  (* ---- 2. GroupOps (H64 + H77) ---- *)
  fun testGroupOps () =
    let
      val s5Ctx = Perm.groupCtx 5
      val a = Perm.fromCycles (5, [[1, 2, 3]])
      val b = Perm.fromCycles (5, [[2, 3, 4, 5]])
      val c = Perm.fromCycles (5, [[1, 5]])
      val conj = GroupOps.conjugate s5Ctx (a, b)
      val comm = GroupOps.commutator s5Ctx (a, b)
      val comm3 = GroupOps.commutatorList s5Ctx [a, b, c]
      val p = GroupOps.prod s5Ctx [a, b, c]
      val w = GroupOps.evalWord s5Ctx (Vector.fromList [a, b], Vector.fromList [1, 2, ~1])
      (* Strip orderOpt to exercise BSGS element order *)
      val s5NoOrd : Perm.t RingCtx.group_ctx = {
        name = #name s5Ctx, isAbelian = false, identity = #identity s5Ctx,
        isIdentity = #isIdentity s5Ctx, equal = #equal s5Ctx, compare = #compare s5Ctx,
        toString = #toString s5Ctx, mul = #mul s5Ctx, inv = #inv s5Ctx, pow = #pow s5Ctx,
        orderOpt = NONE, randomOpt = #randomOpt s5Ctx
      }
      val ab = Perm.compose (a, b)
      val tightBdg : GroupBudget.t = {
        math = MathBudget.strict16MiB, maxCosets = 10, maxBacktrackNodes = 100,
        maxRewriteRules = 10, maxFsaStates = 10, maxSubgroups = 10, maxCompTreeDepth = 5
      }
      (* Semidirect product C_3 :| C_2 = S_3 *)
      val c3Ctx = PermGroup.groupCtx (PermGroup.cyclic 3)
      val c2Ctx = PermGroup.groupCtx (PermGroup.cyclic 2)
      val sdpCtx =
        GroupOps.semidirectProductCtx
          (c3Ctx, c2Ctx,
           fn (nElem, hElem) => if Perm.isIdentity hElem then nElem else Perm.inv nElem)
      val genN = (Perm.fromCycles (3, [[1, 2, 3]]), Perm.identity 2)
      val genH = (Perm.identity 3, Perm.fromCycles (2, [[1, 2]]))
      val sdpElems =
        case GroupOps.closure bdg sdpCtx [genN, genH] of
          MathError.Decided xs => xs
        | MathError.Undetermined _ => []
      val conjCheck = GroupOps.conjugate sdpCtx (genN, genH)
      val dpCtx = GroupOps.directProductCtx (c3Ctx, c2Ctx)
      val dpElems =
        case GroupOps.closure bdg dpCtx [genN, genH] of
          MathError.Decided xs => xs
        | MathError.Undetermined _ => []
      (* Abelian bridges H77 *)
      val abG = AbelianGroup.fromInvariants (0, [z 12, z 18])  (* invariants [6, 36], order 216 *)
      val abGens = GroupOps.abelianGenerators abG
      val abPrim = GroupOps.abelianPrimaryDecomposition abG
      val {sub = syl2, inclusion = inc2} = GroupOps.abelianSylowSubgroup (abG, z 2)
      val {sub = syl3, ...} = GroupOps.abelianSylowSubgroup (abG, z 3)
      val abG2 = AbelianGroup.fromInvariants (0, [z 6, z 36])
      val abG3 = AbelianGroup.fromInvariants (0, [z 2, z 108])
      val abC6 = AbelianGroup.fromInvariants (0, [z 6])
      val c6Perm = Perm.fromCycles (6, [[1, 2, 3, 4, 5, 6]])
      val homAbToPerm = GroupOps.abelianHomToGroup (abC6, Perm.groupCtx 6, [c6Perm])
      val s4Grp = PermGroup.sym 4
      val abC2 = AbelianGroup.fromInvariants (0, [z 2])
      val c2Gen = List.hd (GroupOps.abelianGenerators abC2)
      val signHom =
        GroupOps.groupHomToAbelian
          (PermGroup.groupCtx s4Grp, abC2,
           fn x => if Perm.sign x = 1 then AbelianGroup.zero abC2 else c2Gen,
           PermGroup.generators s4Grp)
    in
      Expect.that ("conjugate matches Perm.conjugate", conj = Perm.conjugate (a, b));
      Expect.that ("commutator matches Perm.commutator", comm = Perm.commutator (a, b));
      Expect.that ("commutatorList matches left-normed", comm3 = Perm.commutator (comm, c));
      Expect.that ("prod left-to-right", p = Perm.compose (Perm.compose (a, b), c));
      Expect.that ("evalWord matches a * b * a^-1", w = Perm.compose (Perm.compose (a, b), Perm.inv a));
      expectMathError ("commutatorList too short", MathError.Domain, fn () => GroupOps.commutatorList s5Ctx [a]);
      expectMathError ("evalWord 0", MathError.Domain, fn () => GroupOps.evalWord s5Ctx (Vector.fromList [a], Vector.fromList [0]));
      Expect.that ("elemOrder with orderOpt", GroupOps.elemOrder bdg s5Ctx ab = SOME (Perm.order ab));
      Expect.that ("elemOrder BSGS without orderOpt", GroupOps.elemOrder bdg s5NoOrd ab = SOME (Perm.order ab));
      expectIntInf ("elemOrderWithMultiple", GroupOps.elemOrderWithMultiple s5Ctx (ab, z 120), Perm.order ab);
      expectIntInf ("elemOrderFactored", GroupOps.elemOrderFactored s5Ctx (ab, [(z 2, 3), (z 3, 1), (z 5, 1)]), Perm.order ab);
      (case GroupOps.closure bdg s5Ctx [a, b] of
         MathError.Decided xs => expectInt ("closure <a, b> = S5 size 120", List.length xs, 120)
       | MathError.Undetermined _ => Expect.that ("closure should succeed", false));
      (case GroupOps.closure tightBdg s5Ctx [a, b] of
         MathError.Undetermined _ => Expect.that ("tight closure undetermined", true)
       | MathError.Decided _ => Expect.that ("tight closure should be undetermined", false));
      (case GroupOps.orbit bdg (fn (pt, g) => Perm.apply (g, pt), Int.compare) ([a, b], 1) of
         MathError.Decided orb => Expect.that ("orbit of 1 is 1..5", orb = [1, 2, 3, 4, 5])
       | MathError.Undetermined _ => Expect.that ("orbit should decide", false));
      expectInt ("semidirect C3 :| C2 order 6", List.length sdpElems, 6);
      Expect.that ("semidirect group axioms", GroupOps.verifyGroupAxioms (sdpCtx, sdpElems));
      Expect.that ("semidirect right-action conj law", #equal sdpCtx (conjCheck, (Perm.inv (#1 genN), Perm.identity 2)));
      expectInt ("direct product C3 x C2 order 6", List.length dpElems, 6);
      Expect.that ("direct product group axioms", GroupOps.verifyGroupAxioms (dpCtx, dpElems));
      expectInt ("abelianGenerators count", List.length abGens, 2);
      Expect.that ("abelianExponent = 36", GroupOps.abelianExponent abG = SOME (z 36));
      Expect.that ("abelianExponent free = NONE", GroupOps.abelianExponent (AbelianGroup.freeAbelian 1) = NONE);
      expectInt ("abelianPrimaryDecomposition count", List.length abPrim, 2);
      expectIntInf ("abelianSylow 2 order 8", AbelianGroup.order syl2, z 8);
      expectIntInf ("abelianSylow 3 order 27", AbelianGroup.order syl3, z 27);
      Expect.that ("abelianSylow inclusion is hom",
        GroupOps.isHomomorphism (GroupOps.abelianToGroupCtx syl2, GroupOps.abelianToGroupCtx abG)
          (inc2, GroupOps.abelianGenerators syl2));
      Expect.that ("abelianIsIsomorphic true", Option.isSome (GroupOps.abelianIsIsomorphic (abG, abG2)));
      Expect.that ("abelianIsIsomorphic false", not (Option.isSome (GroupOps.abelianIsIsomorphic (abG, abG3))));
      Expect.that ("abelianHomToGroup works",
        GroupOps.isHomomorphism (GroupOps.abelianToGroupCtx abC6, Perm.groupCtx 6)
          (homAbToPerm, GroupOps.abelianGenerators abC6));
      expectMathError ("abelianHomToGroup torsion fail", MathError.Domain,
        fn () => GroupOps.abelianHomToGroup (abC6, Perm.groupCtx 6, [Perm.fromCycles (6, [[1, 2, 3, 4, 5]])]));
      Expect.that ("groupHomToAbelian sign hom",
        GroupOps.isHomomorphism (PermGroup.groupCtx s4Grp, GroupOps.abelianToGroupCtx abC2)
          (signHom, PermGroup.generators s4Grp))
    end

  (* ---- 3. SpinBasis (MeatAxe & Classical Forms) ---- *)
  fun testSpinBasis () =
    let
      val rng0 = Random.fromSeed 0wx123456789ABCDEF1
      (* Field F_2, F_3, F_5, F_4 *)
      val f2 = FiniteField.init (z 2, 1)
      val ff2 = FiniteField.finiteFieldCtx f2
      val fc2 = #field ff2
      val f3 = FiniteField.init (z 3, 1)
      val ff3 = FiniteField.finiteFieldCtx f3
      val fc3 = #field ff3
      val f5 = FiniteField.init (z 5, 1)
      val ff5 = FiniteField.finiteFieldCtx f5
      val fc5 = #field ff5
      val f4 = FiniteField.init (z 2, 2)
      val ff4 = FiniteField.finiteFieldCtx f4
      val fc4 = #field ff4

      fun mkMat (f : FiniteField.field) (rows : int list list) : FiniteField.elt MatCtx.mat =
        Vector.fromList (List.map (fn row => Vector.fromList (List.map (fn x => FiniteField.ofInt (f, z x)) row)) rows)

      fun permToMat (f : FiniteField.field) (p : Perm.t) : FiniteField.elt MatCtx.mat =
        let val n = Perm.degree p in
          Vector.tabulate (n, fn i =>
            let val img = Perm.apply (p, i + 1) - 1 in
              Vector.tabulate (n, fn j => if j = img then FiniteField.one f else FiniteField.zero f)
            end)
        end

      (* 1. Irreducible but NOT absolutely irreducible over F_2: C_3 acting on F_2^2 *)
      val c3Mat = mkMat f2 [[0, 1], [1, 1]]
      val actC3 : FiniteField.elt SpinBasis.module_action = {dim = 2, gens = [c3Mat]}
      val ({value = irredC3, provenance = provC3}, rng1) =
        SpinBasis.isIrreducible bdg ff2 MathError.LasVegas (rng0, actC3)
      val (absC3, rng2) = SpinBasis.isAbsolutelyIrreducible bdg ff2 (rng1, actC3)
      val (endoC3, rng3) = SpinBasis.endoAlgebraBasis bdg ff2 (rng2, actC3)

      (* 2. S_5 permutation module (dim 5) over F_5 -> composition factors of dims 1, 3, 1 *)
      val s5 = PermGroup.sym 5
      val s5ActF5 : FiniteField.elt SpinBasis.module_action = {
        dim = 5,
        gens = List.map (permToMat f5) (PermGroup.generators s5)
      }
      val ({value = irredS5F5, ...}, rng4) =
        SpinBasis.isIrreducible bdg ff5 MathError.LasVegas (rng3, s5ActF5)
      val ({basis = csBasis5, factors = csFacs5}, rng5) =
        SpinBasis.compositionSeries bdg ff5 (rng4, s5ActF5)
      val (cfS5F5, rng6) = SpinBasis.compositionFactors bdg ff5 (rng5, s5ActF5)
      val csDims5 = ListSort.sort Int.compare (List.map #dim csFacs5)

      (* 3. S_5 permutation module (dim 5) over F_3 -> 1 + 4 (both irreducible, 4-dim abs irred) *)
      val s5ActF3 : FiniteField.elt SpinBasis.module_action = {
        dim = 5,
        gens = List.map (permToMat f3) (PermGroup.generators s5)
      }
      val ({factors = csFacs3, ...}, rng7) = SpinBasis.compositionSeries bdg ff3 (rng6, s5ActF3)
      val csDims3 = ListSort.sort Int.compare (List.map #dim csFacs3)
      val fourDimAct = List.hd (List.filter (fn a => #dim a = 4) csFacs3)
      val (abs4, rng8) = SpinBasis.isAbsolutelyIrreducible bdg ff3 (rng7, fourDimAct)

      (* 4. Direct sum W (+) W with scrambled basis over F_5 (hard MeatAxe case!) *)
      val sl2F5 : FiniteField.elt SpinBasis.module_action = {
        dim = 2,
        gens = [mkMat f5 [[1, 1], [0, 1]], mkMat f5 [[0, 4], [1, 0]]]
      }
      val r5 = #ring fc5
      val dblGens = List.map (fn g => MatCtx.directSum r5 [g, g]) (#gens sl2F5)
      val scramble = mkMat f5 [[1, 2, 1, 0], [0, 1, 3, 1], [2, 0, 1, 4], [1, 1, 0, 1]]
      val dblAct = SpinBasis.changeBasis fc5 ({dim = 4, gens = dblGens}, scramble)
      val ({value = dblSplit, provenance = dblProv}, rng9) =
        SpinBasis.nortonTest bdg ff5 MathError.LasVegas (rng8, dblAct)
      val (cfDbl, rng10) = SpinBasis.compositionFactors bdg ff5 (rng9, dblAct)

      (* 5. Isomorphism test: conjugated 4-dim S_5 rep over F_3 (det = 1 mod 3) *)
      val conjMat3 = mkMat f3 [[1, 1, 0, 2], [0, 1, 2, 1], [0, 0, 1, 2], [0, 0, 0, 1]]
      val fourDimConj = SpinBasis.changeBasis fc3 (fourDimAct, conjMat3)
      val (isoOpt, rng11) = SpinBasis.areIsomorphic bdg ff3 (rng10, fourDimAct, fourDimConj)
      val isoVerified =
        case isoOpt of
          NONE => false
        | SOME pMat =>
            Option.isSome (MatCtx.invOpt fc3 pMat) andalso
            ListPair.all
              (fn (g, h) =>
                let
                  val r3 = #ring fc3
                  val lhs = MatCtx.mul r3 (pMat, g)
                  val rhs = MatCtx.mul r3 (h, pMat)
                in
                  lhs = rhs
                end)
              (#gens fourDimAct, #gens fourDimConj)

      (* 6. Classical invariant forms: Symplectic SL(2,3), Orthogonal SO(3,5), Unitary GU(2,2)/F_4 *)
      val sl2F3 : FiniteField.elt SpinBasis.module_action = {
        dim = 2,
        gens = [mkMat f3 [[1, 1], [0, 1]], mkMat f3 [[0, 2], [1, 0]]]
      }
      val (formSp, rng12) = SpinBasis.invariantForm bdg ff3 (rng11, sl2F3)

      (* Orthogonal group in dim 3 over F_5 preserving I_3: signed permutations *)
      val orth3F5 : FiniteField.elt SpinBasis.module_action = {
        dim = 3,
        gens = [mkMat f5 [[0, 1, 0], [0, 0, 1], [1, 0, 0]],
                mkMat f5 [[4, 0, 0], [0, 0, 1], [0, 1, 0]]]
      }
      val (formOrth, rng13) = SpinBasis.invariantForm bdg ff5 (rng12, orth3F5)

      (* Unitary group over F_4 preserving I_2: diagonal (w, 1) and swap where w^3 = 1 *)
      val w4 = FiniteField.gen f4
      val o4 = FiniteField.one f4
      val z4 = FiniteField.zero f4
      val u2F4 : FiniteField.elt SpinBasis.module_action = {
        dim = 2,
        gens = [Vector.fromList [Vector.fromList [w4, z4], Vector.fromList [z4, o4]],
                Vector.fromList [Vector.fromList [z4, o4], Vector.fromList [o4, z4]]]
      }
      val (formUnit, rng14) = SpinBasis.invariantForm bdg ff4 (rng13, u2F4)

      (* Char-2 OrthogonalMinus: GO-(2, 2) = S_3 on F_2^2 preserving Q(x,y) = x^2 + xy + y^2 *)
      val goMinus2F2 : FiniteField.elt SpinBasis.module_action = {
        dim = 2,
        gens = [mkMat f2 [[0, 1], [1, 1]], mkMat f2 [[0, 1], [1, 0]]]
      }
      val (formChar2Orth, rng15) = SpinBasis.invariantForm bdg ff2 (rng14, goMinus2F2)

      (* Char-2 Symplectic: Sp(4, 2) on F_2^4 (transitive on 15 nonzero vectors -> no quadratic form!) *)
      val sp4F2 : FiniteField.elt SpinBasis.module_action = {
        dim = 4,
        gens = [mkMat f2 [[1, 1, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]],
                mkMat f2 [[0, 1, 0, 0], [1, 0, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]],
                mkMat f2 [[1, 0, 0, 0], [0, 1, 1, 0], [0, 0, 1, 0], [1, 0, 0, 1]],
                mkMat f2 [[0, 0, 1, 0], [0, 0, 0, 1], [1, 0, 0, 0], [0, 1, 0, 0]]]
      }
      val (formChar2Sp, rng16) = SpinBasis.invariantForm bdg ff2 (rng15, sp4F2)

      (* Subspace spinning, dualAction, transposeAction, restriction/quotient *)
      val vAllOnes = Vector.tabulate (5, fn _ => FiniteField.one f5)
      val trivSub = SpinBasis.spinVector fc5 (s5ActF5, vAllOnes)
      val spunSub = SpinBasis.spinSubspace fc5 (s5ActF5, Vector.fromList [vAllOnes])
      val dualC3 = SpinBasis.dualAction fc2 actC3
      val transC3 = SpinBasis.transposeAction actC3
      val restAct = SpinBasis.restrictToSubspace fc5 (s5ActF5, trivSub)
      val quotAct = SpinBasis.quotientBySubspace fc5 (s5ActF5, trivSub)
      val _ = (rng16, dualC3, transC3)
    in
      Expect.that ("C_3 on F_2^2 proven irreducible", irredC3 andalso provC3 = MathError.Proven);
      Expect.that ("C_3 on F_2^2 NOT abs irred, fieldDeg=2",
        not (#isAbsIrred absC3) andalso #fieldDeg absC3 = 2 andalso Option.isSome (#endoGenOpt absC3));
      expectInt ("End(C_3 on F_2^2) has dim 2", List.length endoC3, 2);
      Expect.that ("S_5 perm mod over F_5 is reducible", not irredS5F5);
      Expect.that ("S_5 perm mod F_5 comp series dims [1,1,3]", csDims5 = [1, 1, 3]);
      Expect.that ("S_5 comp series basis invertible", Option.isSome (MatCtx.invOpt fc5 csBasis5));
      expectInt ("S_5 F_5 distinct comp factors = 2 (1^2 and 3^1)", List.length cfS5F5, 2);
      Expect.that ("S_5 perm mod F_3 comp series dims [1,4]", csDims3 = [1, 4]);
      Expect.that ("S_5 4-dim over F_3 is abs irred", #isAbsIrred abs4 andalso #fieldDeg abs4 = 1);
      Expect.that ("W (+) W over F_5 splits with Proven",
        (case dblSplit of SpinBasis.ProperSubmodule s => #dim s = 2 | _ => false)
        andalso dblProv = MathError.Proven);
      Expect.that ("W (+) W has 1 comp factor of mult 2",
        case cfDbl of [{action, mult}] => #dim action = 2 andalso mult = 2 | _ => false);
      Expect.that ("areIsomorphic finds exact intertwining matrix", isoVerified);
      Expect.that ("SL(2,3) preserves SymplecticForm",
        case formSp of SOME {kind = SpinBasis.SymplecticForm, ...} => true | _ => false);
      Expect.that ("O(3,5) preserves OrthogonalZero",
        case formOrth of SOME {kind = SpinBasis.OrthogonalZero, ...} => true | _ => false);
      Expect.that ("U(2,2) over F_4 preserves UnitaryForm",
        case formUnit of SOME {kind = SpinBasis.UnitaryForm, ...} => true | _ => false);
      Expect.that ("GO-(2,2) over F_2 preserves char-2 OrthogonalMinus",
        case formChar2Orth of SOME {kind = SpinBasis.OrthogonalMinus, ...} => true | _ => false);
      Expect.that ("Sp(4,2) over F_2 preserves char-2 SymplecticForm",
        case formChar2Sp of SOME {kind = SpinBasis.SymplecticForm, ...} => true | _ => false);
      expectInt ("spinVector all-ones dim 1", #dim trivSub, 1);
      expectInt ("spinSubspace all-ones dim 1", #dim spunSub, 1);
      expectInt ("restrictToSubspace dim 1", #dim restAct, 1);
      expectInt ("quotientBySubspace dim 4", #dim quotAct, 4)
    end

  (* ---- 4. SlpGroup (H85) ---- *)
  fun testSlpGroup () =
    let
      val g = SlpGroup.makeGroup 2
      val s1 = SlpGroup.generator (g, 1)
      val s2 = SlpGroup.generator (g, 2)
      val s5Ctx = Perm.groupCtx 5
      val a = Perm.fromCycles (5, [[1, 2, 3]])
      val b = Perm.fromCycles (5, [[1, 2, 3, 4, 5]])
      val gens = Vector.fromList [a, b]
      val prodSlp = SlpGroup.mul (s1, s2)
      val conjSlp = SlpGroup.conjugate (s1, s2)
      val commSlp = SlpGroup.commutator (s1, s2)
      val powSlp = SlpGroup.pow (prodSlp, z 7)
      (* Build redundant DAG with dead nodes and duplicates to test compress *)
      val redundant =
        SlpGroup.fromSteps
          (g,
           Vector.fromList
             [SlpGroup.Gen 0,            (* 0: g1 *)
              SlpGroup.Gen 1,            (* 1: g2 *)
              SlpGroup.Mul (0, 1),       (* 2: g1*g2 *)
              SlpGroup.Mul (0, 1),       (* 3: duplicate g1*g2 *)
              SlpGroup.Inv 0,            (* 4: dead *)
              SlpGroup.Inv 4,            (* 5: dead *)
              SlpGroup.Identity,         (* 6: id *)
              SlpGroup.Mul (2, 6),       (* 7: g1*g2 * id *)
              SlpGroup.Mul (3, 7)],      (* 8: (g1*g2)^2 *)
           8)
      val compressed = SlpGroup.compress redundant
      val compSub = SlpGroup.compose (commSlp, Vector.fromList [SlpGroup.inv s2, prodSlp])
      val w = Vector.fromList [1, 2, ~1, 2, 2]
      val fromW = SlpGroup.fromWord (g, w)
      val toW = SlpGroup.toWordOpt 20 fromW
      val hugePow = SlpGroup.pow (s1, z 1000000)
      val hom = SlpGroup.homFromImages (g, s5Ctx, gens)
    in
      expectInt ("rank = 2", SlpGroup.rank g, 2);
      expectInt ("slpRank = 2", SlpGroup.slpRank prodSlp, 2);
      Expect.that ("evaluate mul", SlpGroup.evaluate s5Ctx (prodSlp, gens) = Perm.compose (a, b));
      Expect.that ("evaluate conj", SlpGroup.evaluate s5Ctx (conjSlp, gens) = Perm.conjugate (a, b));
      Expect.that ("evaluate comm", SlpGroup.evaluate s5Ctx (commSlp, gens) = Perm.commutator (a, b));
      Expect.that ("evaluate pow", SlpGroup.evaluate s5Ctx (powSlp, gens) = Perm.pow (Perm.compose (a, b), z 7));
      Expect.that ("compress strictly shrinks redundant DAG", SlpGroup.length compressed < SlpGroup.length redundant);
      Expect.that ("compress preserves evaluation",
        SlpGroup.evaluate s5Ctx (compressed, gens) = SlpGroup.evaluate s5Ctx (redundant, gens));
      Expect.that ("compose matches manual substitution",
        SlpGroup.evaluate s5Ctx (compSub, gens) = Perm.commutator (Perm.inv b, Perm.compose (a, b)));
      Expect.that ("fromWord/evaluate matches GroupOps.evalWord",
        SlpGroup.evaluate s5Ctx (fromW, gens) = GroupOps.evalWord s5Ctx (gens, w));
      Expect.that ("toWordOpt round-trip evaluates identically",
        case toW of
          SOME w2 => GroupOps.evalWord s5Ctx (gens, w2) = GroupOps.evalWord s5Ctx (gens, w)
        | NONE => false);
      Expect.that ("toWordOpt respects maxLen on huge power", SlpGroup.toWordOpt 10 hugePow = NONE);
      Expect.that ("homFromImages evaluates", MathMap.applyHom (hom, commSlp) = Perm.commutator (a, b));
      expectMathError ("fromSteps forward ref", MathError.Domain,
        fn () => SlpGroup.fromSteps (g, Vector.fromList [SlpGroup.Inv 0], 0))
    end

  (* ---- 5. BlackBoxGroup (H71) ---- *)
  fun testBlackBoxGroup () =
    let
      val rng0 = Random.fromSeed 0wxCAFEBABE12345678
      val a5 = PermGroup.alt 5
      val s5Ctx = Perm.groupCtx 5
      val a5Gens = PermGroup.generators a5
      val a5GenVec = Vector.fromList a5Gens
      val bb = BlackBoxGroup.make (s5Ctx, a5Gens)
      val prOpts : BlackBoxGroup.pr_opts = {slots = 10, scrambleSteps = 60, trackSlp = true}
      val (proc0, rng1) = BlackBoxGroup.initRandomProcess prOpts (bb, rng0)
      fun checkDraws (0, _, r) = (true, r)
        | checkDraws (k, proc, r) =
            let
              val (w, proc', r') = BlackBoxGroup.randomWithSlp (proc, r)
              val evalOk = SlpGroup.evaluate s5Ctx (#slp w, a5GenVec) = #elem w
              val memOk = PermGroup.member (a5, #elem w)
            in
              if evalOk andalso memOk then checkDraws (k - 1, proc', r')
              else (false, r')
            end
      val (drawsOk, rng2) = checkDraws (25, proc0, rng1)
      val (ord5Opt, rng3) = BlackBoxGroup.findElementOfOrder bdg (bb, z 5, 200, rng2)
      val (ord2Opt, rng4) = BlackBoxGroup.findElementOfOrder bdg (bb, z 2, 200, rng3)
      val ({value = estOrd, provenance = estProv}, rng5) =
        BlackBoxGroup.estimateOrder bdg MathError.LasVegas (bb, rng4)
      val invol = Perm.fromCycles (5, [[1, 2], [3, 4]])
      val (centSample, rng6) = BlackBoxGroup.centralizerSample bdg (bb, invol, 80, rng5)
      val (derSample, rng7) = BlackBoxGroup.derivedSubgroupSample bdg (bb, 40, rng6)
      val (ncSample, rng8) = BlackBoxGroup.normalClosureSample bdg (bb, [invol], 40, rng7)
      val _ = rng8
    in
      Expect.that ("A5 black-box not trivial", not (BlackBoxGroup.isTrivial bb));
      Expect.that ("A5 black-box not abelian", not (BlackBoxGroup.isAbelian bb));
      Expect.that ("25 PR draws with exact SLP witnesses", drawsOk);
      Expect.that ("findElementOfOrder 5 in A5 with SLP witness",
        case ord5Opt of
          SOME w => Perm.order (#elem w) = z 5 andalso SlpGroup.evaluate s5Ctx (#slp w, a5GenVec) = #elem w
        | NONE => false);
      Expect.that ("findElementOfOrder 2 in A5 with SLP witness",
        case ord2Opt of
          SOME w => Perm.order (#elem w) = z 2 andalso SlpGroup.evaluate s5Ctx (#slp w, a5GenVec) = #elem w
        | NONE => false);
      Expect.that ("estimateOrder A5 exact Proven 60", estOrd = z 60 andalso estProv = MathError.Proven);
      Expect.that ("centralizerSample elements all commute with invol",
        not (List.null centSample) andalso
        List.all (fn x => Perm.compose (x, invol) = Perm.compose (invol, x)) centSample);
      Expect.that ("derivedSubgroupSample non-empty in A5", not (List.null derSample));
      Expect.that ("normalClosureSample non-empty in A5", not (List.null ncSample))
    end

  (* ---- 6. Bsgs (Schreier-Sims, RandomSchreier, SimsVerify, BaseChange) ---- *)
  fun testBsgs () =
    let
      val rng0 = Random.fromSeed 0wxABCDEF0123456789
      val m11Gens =
        [Perm.fromCycles (11, [[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]]),
         Perm.fromCycles (11, [[3, 7, 11, 8], [4, 10, 5, 6]])]
      val m12Gens =
        [Perm.fromCycles (12, [[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]]),
         Perm.fromCycles (12, [[3, 7, 11, 8], [4, 10, 5, 6]]),
         Perm.fromCycles (12, [[1, 12], [2, 11], [3, 6], [4, 8], [5, 9], [7, 10]])]
      (* Deterministic Schreier-Sims on M11 *)
      val m11Det = Bsgs.schreierSims bdg (11, m11Gens)
      (* Randomized Schreier-Sims + SimsVerify on M11 and M12 *)
      val ({value = m11Rand, provenance = m11Prov}, rng1) =
        Bsgs.randomSchreierSims bdg MathError.LasVegas
          {degree = 11, gens = m11Gens, knownOrderOpt = NONE, baseHint = []} rng0
      val ({value = m12Rand, provenance = m12Prov}, rng2) =
        Bsgs.randomSchreierSims bdg MathError.LasVegas
          {degree = 12, gens = m12Gens, knownOrderOpt = NONE, baseHint = []} rng1
      (* Base change on M11 to [11, 7, 3] *)
      val m11Changed = Bsgs.changeBase bdg (m11Det, [11, 7, 3])
      val m11Stab = Bsgs.stabilizer bdg (m11Det, 5)
      val m12Stab = Bsgs.stabilizer bdg (m12Rand, 12)
      val m11Red = Bsgs.reduceStrongGens m11Det
      (* Sift test for element in M11 and element outside M11 *)
      val (randInM11, rng3) = Bsgs.randomElement (m11Det, rng2)
      val siftIn = Bsgs.sift (m11Det, randInM11)
      val wordProdIn = List.foldl (fn (p, acc) => Perm.compose (acc, p)) (Perm.identity 11) (#word siftIn)
      val outsideM11 = Perm.fromCycles (11, [[1, 2]]) (* odd perm, M11 <= A11 *)
      val siftOut = Bsgs.sift (m11Det, outsideM11)
      val wordProdOut = List.foldl (fn (p, acc) => Perm.compose (acc, p)) (Perm.identity 11) (#word siftOut)
      (* Conjugate base test *)
      val conjPerm = Perm.fromCycles (11, [[1, 5, 9], [2, 6]])
      val m11Conj = Bsgs.conjugateBase (m11Det, conjPerm)
      (* Elements test on S_4 *)
      val s4Bsgs = Bsgs.schreierSims bdg (4, [Perm.fromCycles (4, [[1, 2]]), Perm.fromCycles (4, [[1, 2, 3, 4]])])
      val s4Elems = Bsgs.elements bdg s4Bsgs
      val _ = rng3
    in
      expectIntInf ("M11 det Schreier-Sims order = 7920", Bsgs.order m11Det, z 7920);
      Expect.that ("M11 det simsVerify = true", Bsgs.simsVerify bdg m11Det);
      expectIntInf ("M11 rand Schreier-Sims order = 7920", Bsgs.order m11Rand, z 7920);
      Expect.that ("M11 rand LasVegas provenance = Proven", m11Prov = MathError.Proven);
      expectIntInf ("M12 rand Schreier-Sims + SimsVerify order = 95040", Bsgs.order m12Rand, z 95040);
      Expect.that ("M12 rand LasVegas provenance = Proven", m12Prov = MathError.Proven);
      Expect.that ("M12 simsVerify = true", Bsgs.simsVerify bdg m12Rand);
      expectIntInf ("M11 changeBase preserves order 7920", Bsgs.order m11Changed, z 7920);
      Expect.that ("M11 changeBase starts with [11, 7, 3]",
        case Bsgs.base m11Changed of 11 :: 7 :: 3 :: _ => true | _ => false);
      Expect.that ("M11 changeBase simsVerify = true", Bsgs.simsVerify bdg m11Changed);
      expectIntInf ("M11 point stabilizer order = 720", Bsgs.order m11Stab, z 720);
      expectIntInf ("M12 point stabilizer order = 7920", Bsgs.order m12Stab, z 7920);
      expectIntInf ("M11 reduceStrongGens preserves order", Bsgs.order m11Red, z 7920);
      Expect.that ("sift in M11 gives id remainder and exact word",
        Perm.isIdentity (#remainder siftIn) andalso wordProdIn = randInM11);
      Expect.that ("sift outside M11 gives non-id remainder and word = x * rem^-1",
        not (Perm.isIdentity (#remainder siftOut)) andalso
        wordProdOut = Perm.compose (outsideM11, Perm.inv (#remainder siftOut)));
      expectIntInf ("conjugateBase preserves order", Bsgs.order m11Conj, z 7920);
      Expect.that ("conjugateBase simsVerify = true", Bsgs.simsVerify bdg m11Conj);
      expectInt ("S_4 elements count = 24", List.length s4Elems, 24)
    end

  (* ---- 7. PermGroup (Orbits, Atkinson Blocks, Actions, Products, Homs) ---- *)
  fun testPermGroup () =
    let
      val s4 = PermGroup.sym 4
      val a4 = PermGroup.alt 4
      val s5 = PermGroup.sym 5
      val a5 = PermGroup.alt 5
      val d8 = PermGroup.dihedral 8   (* order 16, deg 8 *)
      val q8 = mkQ8 ()
      val psl27 = mkPsl27 ()
      val agl17 = mkAgl17 ()
      val m11 = mkM11 ()
      val m12 = mkM12 ()
      val c6 = PermGroup.cyclic 6
      val ea8 = PermGroup.elementaryAbelian (2, 3)
      val v4 = PermGroup.klein4 ()
      val w32 = PermGroup.wreathProduct bdg (PermGroup.sym 3, PermGroup.sym 2)
      val w24 = PermGroup.wreathProduct bdg (PermGroup.cyclic 2, PermGroup.sym 4)
      val w32pa = PermGroup.wreathProductProductAction bdg (PermGroup.sym 3, PermGroup.sym 2)
      val w24pa = PermGroup.wreathProductProductAction bdg (PermGroup.cyclic 2, PermGroup.sym 4)
      (* Blocks *)
      val c6MinBlocks = PermGroup.minimalBlocks c6
      val d8AllBlocks = PermGroup.allBlocks bdg d8
      val w32MinBlocks = PermGroup.minimalBlocks w32
      val w24MinBlocks = PermGroup.minimalBlocks w24
      (* Block action on S3 wr S2 *)
      val w32BlkAct = PermGroup.actionOnBlocks bdg (w32, List.hd w32MinBlocks)
      (* Quotient S_4 / V_4 = S_3 *)
      val {quot = s4ModV4, hom = qHom} = PermGroup.quotient bdg (s4, v4)
      (* G-set action: S_4 acting on unordered pairs {i, j} of {1..4} (6 points) *)
      val pairs6 = Vector.fromList [(1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)]
      fun actPair ((i, j), p) =
        let val a = Perm.apply (p, i) val b = Perm.apply (p, j) in
          if a < b then (a, b) else (b, a)
        end
      fun cmpPair ((a1, b1), (a2, b2)) =
        case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | c => c
      val gsetRes = PermGroup.actionOnGSet bdg (s4, {points = pairs6, action = actPair, compare = cmpPair})
      (* Regular action & degree reduction *)
      val {image = regS3, iso = regIso} = PermGroup.regularAction bdg (PermGroup.sym 3)
      val {image = redS3, iso = redIso} = PermGroup.reduceDegree bdg regS3
      (* Direct product & subdirect product (S_3 x_{C_2} S_3 of order 18) *)
      val s3 = PermGroup.sym 3
      val dp = PermGroup.directProduct bdg [s3, PermGroup.cyclic 4]
      val c2 = PermGroup.cyclic 2
      val c2Swap = Perm.fromCycles (2, [[1, 2]])
      val signHomS3 =
        PermGroup.homFromImages bdg
          (s3, PermGroup.groupCtx c2,
           List.map (fn p => if Perm.sign p = 1 then Perm.identity 2 else c2Swap) (PermGroup.generators s3))
      val sdpPullback = PermGroup.subdirectProduct bdg (s3, s3, signHomS3, signHomS3)
      val signKern = PermGroup.homKernel bdg (s3, signHomS3, op=)
      (* Semidirect product C_7 :| C_6 = AGL(1, 7) *)
      val c7 = PermGroup.cyclic 7
      val c6g = PermGroup.cyclic 6
      val c6Gen = List.hd (PermGroup.generators c6g)
      fun autAct (x, y) =
        (* Find exponent k of y = c6Gen^k, map x |-> x^(3^k) *)
        let
          fun findK (k, cur) =
            if cur = y then k
            else findK (k + 1, Perm.compose (cur, c6Gen))
          val k = findK (0, Perm.identity 6)
          fun pow3 0 = 1 | pow3 m = (3 * pow3 (m - 1)) mod 7
        in
          Perm.pow (x, z (pow3 k))
        end
      val semiAgl = PermGroup.semidirectProduct bdg (c7, c6g, autAct)
    in
      expectIntInf ("|S4| = 24", PermGroup.order s4, z 24);
      expectIntInf ("|A4| = 12", PermGroup.order a4, z 12);
      expectIntInf ("|S5| = 120", PermGroup.order s5, z 120);
      expectIntInf ("|A5| = 60", PermGroup.order a5, z 60);
      expectIntInf ("|D8| = 16", PermGroup.order d8, z 16);
      expectIntInf ("|Q8| = 8", PermGroup.order q8, z 8);
      expectIntInf ("|PSL(2,7)| = 168", PermGroup.order psl27, z 168);
      expectIntInf ("|AGL(1,7)| = 42", PermGroup.order agl17, z 42);
      expectIntInf ("|(C2)^3| = 8", PermGroup.order ea8, z 8);
      Expect.that ("(C2)^3 is regular and abelian and not cyclic",
        PermGroup.isRegular ea8 andalso PermGroup.isAbelian ea8 andalso not (PermGroup.isCyclic ea8));
      Expect.that ("C6 is cyclic and regular", PermGroup.isCyclic c6 andalso PermGroup.isRegular c6);
      Expect.that ("S5 isSymmetric", PermGroup.isSymmetric s5 andalso not (PermGroup.isAlternating s5));
      Expect.that ("A5 isAlternating", PermGroup.isAlternating a5 andalso not (PermGroup.isSymmetric a5));
      expectInt ("Transitivity S5 = 5", PermGroup.transitivity s5, 5);
      expectInt ("Transitivity A5 = 3", PermGroup.transitivity a5, 3);
      expectInt ("Transitivity M11 = 4", PermGroup.transitivity m11, 4);
      expectInt ("Transitivity M12 = 5", PermGroup.transitivity m12, 5);
      expectInt ("Transitivity PSL(2,7) = 2", PermGroup.transitivity psl27, 2);
      expectInt ("Transitivity AGL(1,7) = 2", PermGroup.transitivity agl17, 2);
      Expect.that ("AGL(1,7) isFrobenius", PermGroup.isFrobenius agl17);
      Expect.that ("D8 is not Frobenius", not (PermGroup.isFrobenius d8));
      Expect.that ("M11, M12, PSL(2,7), AGL(1,7), S5, A5 primitive",
        PermGroup.isPrimitive m11 andalso PermGroup.isPrimitive m12
        andalso PermGroup.isPrimitive psl27 andalso PermGroup.isPrimitive agl17
        andalso PermGroup.isPrimitive s5 andalso PermGroup.isPrimitive a5);
      Expect.that ("D8, Q8, S3 wr S2, C2 wr S4 imprimitive",
        not (PermGroup.isPrimitive d8) andalso not (PermGroup.isPrimitive q8)
        andalso not (PermGroup.isPrimitive w32) andalso not (PermGroup.isPrimitive w24));
      expectInt ("C6 has 2 minimal block systems", List.length c6MinBlocks, 2);
      expectInt ("D8 has 2 nontrivial block systems", List.length d8AllBlocks, 2);
      expectInt ("S3 wr S2 has 1 minimal block system", List.length w32MinBlocks, 1);
      expectInt ("C2 wr S4 has 1 minimal block system", List.length w24MinBlocks, 1);
      expectIntInf ("S3 wr S2 order = 72", PermGroup.order w32, z 72);
      expectInt ("S3 wr S2 deg = 6", PermGroup.degree w32, 6);
      expectIntInf ("C2 wr S4 order = 384", PermGroup.order w24, z 384);
      expectInt ("C2 wr S4 deg = 8", PermGroup.degree w24, 8);
      expectIntInf ("S3 wr S2 productAction order = 72", PermGroup.order w32pa, z 72);
      expectInt ("S3 wr S2 productAction deg = 9", PermGroup.degree w32pa, 9);
      expectIntInf ("C2 wr S4 productAction order = 384", PermGroup.order w24pa, z 384);
      expectInt ("C2 wr S4 productAction deg = 16", PermGroup.degree w24pa, 16);
      expectIntInf ("S3 wr S2 block action image order = 2", PermGroup.order (#image w32BlkAct), z 2);
      expectIntInf ("S3 wr S2 block action kernel order = 36", PermGroup.order (#kernel w32BlkAct), z 36);
      expectIntInf ("S4 / V4 quotient order = 6", PermGroup.order s4ModV4, z 6);
      Expect.that ("S4 / V4 hom is valid",
        GroupOps.isHomomorphism (PermGroup.groupCtx s4, PermGroup.groupCtx s4ModV4)
          (qHom, PermGroup.generators s4));
      expectIntInf ("S4 on 2-subsets faithful order = 24", PermGroup.order (#image gsetRes), z 24);
      Expect.that ("S4 on 2-subsets trivial kernel", PermGroup.isTrivial (#kernel gsetRes));
      expectInt ("regularAction S3 degree = 6", PermGroup.degree regS3, 6);
      Expect.that ("regularAction iso verifies",
        MathMap.verifyIsoOn (op=, op=) (regIso, PermGroup.generators s3, PermGroup.generators regS3));
      expectIntInf ("reduceDegree preserves order 6", PermGroup.order redS3, z 6);
      Expect.that ("reduceDegree iso verifies",
        MathMap.verifyIsoOn (op=, op=) (redIso, PermGroup.generators regS3, PermGroup.generators redS3));
      expectIntInf ("directProduct S3 x C4 order = 24", PermGroup.order (#group dp), z 24);
      expectIntInf ("subdirectProduct S3 x_{C2} S3 order = 18", PermGroup.order sdpPullback, z 18);
      expectIntInf ("homKernel of sign on S3 has order 3", PermGroup.order signKern, z 3);
      expectMathError ("invalid homFromImages raises Domain", MathError.Domain,
        fn () => PermGroup.homFromImages bdg (a4, PermGroup.groupCtx c2, [c2Swap, Perm.identity 2]));
      expectIntInf ("semidirectProduct C7 :| C6 order = 42", PermGroup.order semiAgl, z 42);
      (* Unverified MonteCarlo handle upgraded to Proven via verifyBsgs *)
      let
        val (m11Prob, _) =
          PermGroup.fromGensUnverified bdg (11, PermGroup.generators m11, Random.fromSeed 0wx42)
        val m11Ver = PermGroup.verifyBsgs bdg m11Prob
      in
        Expect.that ("fromGensUnverified is Probable", PermGroup.provenance m11Prob = MathError.Probable);
        Expect.that ("verifyBsgs upgrades to Proven with order 7920",
          PermGroup.provenance m11Ver = MathError.Proven andalso PermGroup.order m11Ver = z 7920)
      end;
      Expect.that ("semiregular check on C2 diagonal of deg 4",
        PermGroup.isSemiregular (PermGroup.fromGens bdg (4, [Perm.fromCycles (4, [[1, 2], [3, 4]])])))
    end

  (* ---- 8. PermBacktrack (Leon Partition Backtrack & Kantor/Butler-Cannon Sylow) ---- *)
  fun testPermBacktrack () =
    let
      val m11 = mkM11 ()
      val m12 = mkM12 ()
      val s5 = PermGroup.sym 5
      val a5 = PermGroup.alt 5
      val psl27 = mkPsl27 ()
      val w24 = PermGroup.wreathProduct bdg (PermGroup.cyclic 2, PermGroup.sym 4)
      (* Set & partition stabilizers and transporters *)
      val m11Set3 = PermBacktrack.setStabilizer bdg (m11, [1, 2, 3])
      val m11Set4 = PermBacktrack.setStabilizer bdg (m11, [1, 2, 3, 4])
      val m11TransOpt = PermBacktrack.setTransporter bdg (m11, [1, 2, 3], [5, 8, 11])
      val s5PartStab = PermBacktrack.partitionStabilizer bdg (s5, [[1, 2], [3, 4, 5]])
      val s5PartTrans = PermBacktrack.partitionTransporter bdg (s5, [[1, 2], [3, 4, 5]], [[4, 5], [1, 2, 3]])
      (* Centralizers & Centers *)
      val g4M11 = Perm.fromCycles (11, [[3, 7, 11, 8], [4, 10, 5, 6]])
      val g11M11 = Perm.fromCycles (11, [[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]])
      val c4M11 = PermBacktrack.centralizerElem bdg (m11, g4M11)
      val c11M11 = PermBacktrack.centralizerElem bdg (m11, g11M11)
      val invM12 = Perm.fromCycles (12, [[1, 12], [2, 11], [3, 6], [4, 8], [5, 9], [7, 10]])
      val cInvM12 = PermBacktrack.centralizerElem bdg (m12, invM12)
      val zW24 = PermBacktrack.center bdg w24
      (* Sylow subgroups *)
      val m11S2 = PermBacktrack.sylowSubgroup bdg (m11, z 2)
      val m11S3 = PermBacktrack.sylowSubgroup bdg (m11, z 3)
      val m11S5 = PermBacktrack.sylowSubgroup bdg (m11, z 5)
      val m11S11 = PermBacktrack.sylowSubgroup bdg (m11, z 11)
      val m12S2 = PermBacktrack.sylowSubgroup bdg (m12, z 2)
      val m12S3 = PermBacktrack.sylowSubgroup bdg (m12, z 3)
      val m12S5 = PermBacktrack.sylowSubgroup bdg (m12, z 5)
      val m12S11 = PermBacktrack.sylowSubgroup bdg (m12, z 11)
      val pslS2 = PermBacktrack.sylowSubgroup bdg (psl27, z 2)
      val pslS7 = PermBacktrack.sylowSubgroup bdg (psl27, z 7)
      val w24S2 = PermBacktrack.sylowSubgroup bdg (w24, z 2)
      val w24S3 = PermBacktrack.sylowSubgroup bdg (w24, z 3)
      (* Normalizers *)
      val nM11S2 = PermBacktrack.normalizer bdg (m11, m11S2)
      val nM11S3 = PermBacktrack.normalizer bdg (m11, m11S3)
      val nM11S5 = PermBacktrack.normalizer bdg (m11, m11S5)
      val nM11S11 = PermBacktrack.normalizer bdg (m11, m11S11)
      val nPslS7 = PermBacktrack.normalizer bdg (psl27, pslS7)
      val nPslS2 = PermBacktrack.normalizer bdg (psl27, pslS2)
      (* Intersection *)
      val m11Stab1 = PermGroup.stabilizer bdg (m11, 1)
      val m11Stab2 = PermGroup.stabilizer bdg (m11, 2)
      val m11Inter12 = PermBacktrack.intersection bdg (m11Stab1, m11Stab2)
      (* Element & subgroup conjugacy *)
      val p5a = Perm.fromCycles (5, [[1, 2, 3, 4, 5]])
      val p5b = Perm.fromCycles (5, [[1, 3, 5, 2, 4]])
      val conjS5Opt = PermBacktrack.conjugatingElement bdg (s5, p5a, p5b)
      val conjA5 = PermBacktrack.isConjugate bdg (a5, p5a, p5b)
      val m11S3Conj = PermGroup.conjugateSubgroup bdg (m11S3, g11M11)
      val subConjOpt = PermBacktrack.conjugatingSubgroup bdg (m11, m11S3, m11S3Conj)
      (* Double cosets *)
      val s3InS5 = PermGroup.fromGens bdg (5, [Perm.fromCycles (5, [[1, 2]]), Perm.fromCycles (5, [[1, 2, 3]])])
      val d5InS5 = PermGroup.fromGens bdg (5, [Perm.fromCycles (5, [[1, 2, 3, 4, 5]]), Perm.fromCycles (5, [[2, 5], [3, 4]])])
      val s4InS5 = PermGroup.stabilizer bdg (s5, 5)
      val dc1 = PermBacktrack.doubleCosetReps bdg (s5, s3InS5, s3InS5)
      val dc2 = PermBacktrack.doubleCosetReps bdg (s5, d5InS5, s4InS5)
    in
      expectIntInf ("M11 setStab [1,2,3] = 48", PermGroup.order m11Set3, z 48);
      expectIntInf ("M11 setStab [1,2,3,4] = 24", PermGroup.order m11Set4, z 24);
      Expect.that ("M11 setTransporter [1,2,3]->[5,8,11] valid",
        case m11TransOpt of
          SOME c =>
            PermGroup.member (m11, c) andalso
            ListSort.sort Int.compare (List.map (fn p => Perm.apply (c, p)) [1, 2, 3]) = [5, 8, 11]
        | NONE => false);
      expectIntInf ("S5 partitionStabilizer [[1,2],[3,4,5]] = 12", PermGroup.order s5PartStab, z 12);
      Expect.that ("S5 partitionTransporter valid", Option.isSome s5PartTrans);
      expectIntInf ("M11 cent(4-elem) = 8", PermGroup.order c4M11, z 8);
      expectIntInf ("M11 cent(11-cycle) = 11", PermGroup.order c11M11, z 11);
      expectIntInf ("M12 cent(invol) = 240", PermGroup.order cInvM12, z 240);
      expectIntInf ("Z(C2 wr S4) = 2", PermGroup.order zW24, z 2);
      expectIntInf ("M11 Sylow 2 = 16", PermGroup.order m11S2, z 16);
      expectIntInf ("M11 Sylow 3 = 9", PermGroup.order m11S3, z 9);
      expectIntInf ("M11 Sylow 5 = 5", PermGroup.order m11S5, z 5);
      expectIntInf ("M11 Sylow 11 = 11", PermGroup.order m11S11, z 11);
      expectIntInf ("M12 Sylow 2 = 64", PermGroup.order m12S2, z 64);
      expectIntInf ("M12 Sylow 3 = 27", PermGroup.order m12S3, z 27);
      expectIntInf ("M12 Sylow 5 = 5", PermGroup.order m12S5, z 5);
      expectIntInf ("M12 Sylow 11 = 11", PermGroup.order m12S11, z 11);
      expectIntInf ("PSL(2,7) Sylow 2 = 8", PermGroup.order pslS2, z 8);
      expectIntInf ("PSL(2,7) Sylow 7 = 7", PermGroup.order pslS7, z 7);
      expectIntInf ("C2 wr S4 Sylow 2 = 128", PermGroup.order w24S2, z 128);
      expectIntInf ("C2 wr S4 Sylow 3 = 3", PermGroup.order w24S3, z 3);
      expectMathError ("Sylow non-prime raises NotPrime", MathError.NotPrime,
        fn () => PermBacktrack.sylowSubgroup bdg (s5, z 4));
      expectIntInf ("M11 N(Sylow2) = 16", PermGroup.order nM11S2, z 16);
      expectIntInf ("M11 N(Sylow3) = 144", PermGroup.order nM11S3, z 144);
      expectIntInf ("M11 N(Sylow5) = 20", PermGroup.order nM11S5, z 20);
      expectIntInf ("M11 N(Sylow11) = 55", PermGroup.order nM11S11, z 55);
      expectIntInf ("PSL(2,7) N(Sylow7) = 21", PermGroup.order nPslS7, z 21);
      expectIntInf ("PSL(2,7) N(Sylow2) = 8", PermGroup.order nPslS2, z 8);
      expectIntInf ("M11 stab(1) cap stab(2) = 72", PermGroup.order m11Inter12, z 72);
      Expect.that ("5-cycles conjugate in S5 with valid witness",
        case conjS5Opt of SOME c => PermGroup.member (s5, c) andalso Perm.conjugate (p5a, c) = p5b | NONE => false);
      Expect.that ("5-cycles NOT conjugate in A5", not conjA5);
      Expect.that ("conjugatingSubgroup in M11 finds exact conjugator",
        case subConjOpt of
          SOME c => PermGroup.member (m11, c) andalso PermGroup.equal (PermGroup.conjugateSubgroup bdg (m11S3, c), m11S3Conj)
        | NONE => false);
      expectInt ("doubleCosetReps S3\\S5/S3 = 7", List.length dc1, 7);
      expectInt ("doubleCosetReps D5\\S5/S4 = 1", List.length dc2, 1);
      Expect.that ("centralizerSubgroup C_{S5}(S3) = C2",
        PermGroup.order (PermBacktrack.centralizerSubgroup bdg (s5, s3InS5)) = z 2);
      Expect.that ("isConjugateSubgroup M11 Sylow3",
        PermBacktrack.isConjugateSubgroup bdg (m11, m11S3, m11S3Conj))
    end

  (* ---- 9. PermSubgroups (Series, Radical, Socle, Classes, Lattice, Isomorphism) ---- *)
  fun testPermSubgroups () =
    let
      val s4 = PermGroup.sym 4
      val a4 = PermGroup.alt 4
      val s5 = PermGroup.sym 5
      val a5 = PermGroup.alt 5
      val d8 = PermGroup.dihedral 8
      val q8 = mkQ8 ()
      val psl27 = mkPsl27 ()
      val agl17 = mkAgl17 ()
      val w32 = PermGroup.wreathProduct bdg (PermGroup.sym 3, PermGroup.sym 2)
      val w24 = PermGroup.wreathProduct bdg (PermGroup.cyclic 2, PermGroup.sym 4)
      val m11 = mkM11 ()
      val m12 = mkM12 ()

      fun seriesOrders xs = List.map PermGroup.order xs
      fun classSummary cs = List.map (fn c => (#order c, #length c)) cs
      fun sortedSubOrders cs = ListSort.sort IntInf.compare (List.map #order cs)

      (* Conjugacy classes *)
      val ccS4 = PermSubgroups.conjugacyClasses bdg s4
      val ccA4 = PermSubgroups.conjugacyClasses bdg a4
      val ccS5 = PermSubgroups.conjugacyClasses bdg s5
      val ccA5 = PermSubgroups.conjugacyClasses bdg a5
      val ccD8 = PermSubgroups.conjugacyClasses bdg d8
      val ccQ8 = PermSubgroups.conjugacyClasses bdg q8
      val ccPsl = PermSubgroups.conjugacyClasses bdg psl27
      val ccAgl = PermSubgroups.conjugacyClasses bdg agl17
      val ccW32 = PermSubgroups.conjugacyClasses bdg w32
      val ccW24 = PermSubgroups.conjugacyClasses bdg w24
      val ccM11 = PermSubgroups.conjugacyClasses bdg m11
      val ccM12 = PermSubgroups.conjugacyClasses bdg m12

      (* classMap verification on S5 *)
      val cmS5 = PermSubgroups.classMap bdg (s5, ccS5)
      val cmOk =
        List.all
          (fn (idx, c) => cmS5 (#rep c) = idx)
          (List.tabulate (List.length ccS5, fn i => (i, List.nth (ccS5, i))))

      (* Normal subgroups *)
      val nsS4 = PermSubgroups.normalSubgroups bdg s4
      val nsS5 = PermSubgroups.normalSubgroups bdg s5
      val nsD8 = PermSubgroups.normalSubgroups bdg d8
      val nsQ8 = PermSubgroups.normalSubgroups bdg q8
      val nsAgl = PermSubgroups.normalSubgroups bdg agl17
      val nsW32 = PermSubgroups.normalSubgroups bdg w32
      val nsW24 = PermSubgroups.normalSubgroups bdg w24
      val nsM11 = PermSubgroups.normalSubgroups bdg m11

      (* Subgroup lattices & maximal subgroups *)
      val latS4 = PermSubgroups.subgroupLattice bdg s4
      val latA4 = PermSubgroups.subgroupLattice bdg a4
      val latS5 = PermSubgroups.subgroupLattice bdg s5
      val latA5 = PermSubgroups.subgroupLattice bdg a5
      val latD8 = PermSubgroups.subgroupLattice bdg d8
      val latQ8 = PermSubgroups.subgroupLattice bdg q8
      val latPsl = PermSubgroups.subgroupLattice bdg psl27
      val latAgl = PermSubgroups.subgroupLattice bdg agl17
      val latW32 = PermSubgroups.subgroupLattice bdg w32
      val latW24 = PermSubgroups.subgroupLattice bdg w24

      val maxS4 = PermSubgroups.maximalSubgroups bdg s4
      val maxS5 = PermSubgroups.maximalSubgroups bdg s5
      val maxA5 = PermSubgroups.maximalSubgroups bdg a5
      val maxPsl = PermSubgroups.maximalSubgroups bdg psl27
      val maxD8 = PermSubgroups.maximalSubgroups bdg d8
      val maxQ8 = PermSubgroups.maximalSubgroups bdg q8
      val maxW24 = PermSubgroups.maximalSubgroups bdg w24

      (* Filtered subgroups on S5: order dividing 12 and multiple of 4 -> 4 (x3), 12 (x2) = 5 *)
      val filtS5 =
        PermSubgroups.subgroups bdg
          {orderEqual = NONE, orderDividing = SOME (z 12), orderMultipleOf = SOME (z 4), indexLimit = NONE}
          s5

      (* Composition & chief factors *)
      val cfS5 = PermSubgroups.compositionFactors bdg s5
      val cfPsl = PermSubgroups.compositionFactors bdg psl27
      val cfM11 = PermSubgroups.compositionFactors bdg m11
      val cfM12 = PermSubgroups.compositionFactors bdg m12
      val chfS4 = PermSubgroups.chiefFactors bdg s4

      (* Abelian quotients *)
      val {quot = aqS4, ...} = PermSubgroups.abelianQuotient bdg s4
      val {quot = aqD8, ...} = PermSubgroups.abelianQuotient bdg d8
      val {quot = aqAgl, ...} = PermSubgroups.abelianQuotient bdg agl17
      val {quot = aqA5, ...} = PermSubgroups.abelianQuotient bdg a5

      (* Isomorphism tests *)
      val d4 = PermGroup.dihedral 4
      val isoD4Q8 = PermSubgroups.isIsomorphic bdg (d4, q8)
      val d3 = PermGroup.dihedral 3
      val s3 = PermGroup.sym 3
      val isoD3S3 = PermSubgroups.isIsomorphic bdg (d3, s3)
      (* PSL(2,7) degree 8 vs degree 7 (action on cosets of a maximal S_4 subgroup of order 24!) *)
      val s4InPsl = List.hd (List.filter (fn sc => #order sc = z 24) maxPsl)
      val pslDeg7 = #image (PermGroup.actionOnCosets bdg (psl27, #subgroup s4InPsl))
      val isoPsl78 = PermSubgroups.isIsomorphic bdg (psl27, pslDeg7)
    in
      (* Series checks against GAP 4.12.1 *)
      expectIntInfList ("S4 derivedSeries", seriesOrders (PermSubgroups.derivedSeries bdg s4), [z 24, z 12, z 4, z 1]);
      expectIntInfList ("S4 LCS", seriesOrders (PermSubgroups.lowerCentralSeries bdg s4), [z 24, z 12]);
      expectIntInfList ("S4 UCS", seriesOrders (PermSubgroups.upperCentralSeries bdg s4), [z 1]);
      expectIntInfList ("D8 derivedSeries", seriesOrders (PermSubgroups.derivedSeries bdg d8), [z 16, z 4, z 1]);
      expectIntInfList ("D8 LCS", seriesOrders (PermSubgroups.lowerCentralSeries bdg d8), [z 16, z 4, z 2, z 1]);
      expectIntInfList ("D8 UCS ascending", seriesOrders (PermSubgroups.upperCentralSeries bdg d8), [z 1, z 2, z 4, z 16]);
      expectIntInfList ("W24 derivedSeries", seriesOrders (PermSubgroups.derivedSeries bdg w24), [z 384, z 96, z 32, z 2, z 1]);
      expectIntInfList ("W24 UCS ascending", seriesOrders (PermSubgroups.upperCentralSeries bdg w24), [z 1, z 2]);

      (* Predicates *)
      Expect.that ("S4 solvable, not nilpotent", PermSubgroups.isSolvable bdg s4 andalso not (PermSubgroups.isNilpotent bdg s4));
      Expect.that ("D8 nilpotent, solvable", PermSubgroups.isNilpotent bdg d8 andalso PermSubgroups.isSolvable bdg d8);
      Expect.that ("A5, PSL(2,7), M11 simple & perfect",
        PermSubgroups.isSimple bdg a5 andalso PermSubgroups.isPerfect bdg a5
        andalso PermSubgroups.isSimple bdg psl27 andalso PermSubgroups.isSimple bdg m11);
      Expect.that ("S5 almost simple, not simple",
        PermSubgroups.isAlmostSimple bdg s5 andalso not (PermSubgroups.isSimple bdg s5));
      Expect.that ("S4 not almost simple", not (PermSubgroups.isAlmostSimple bdg s4));
      Expect.that ("klein4 elementary abelian, C4 not",
        PermSubgroups.isElementaryAbelian bdg (PermGroup.klein4 ())
        andalso not (PermSubgroups.isElementaryAbelian bdg (PermGroup.cyclic 4)));

      (* Exponents *)
      expectIntInf ("exp(S4) = 12", PermSubgroups.exponent bdg s4, z 12);
      expectIntInf ("exp(S5) = 60", PermSubgroups.exponent bdg s5, z 60);
      expectIntInf ("exp(A5) = 30", PermSubgroups.exponent bdg a5, z 30);
      expectIntInf ("exp(PSL(2,7)) = 84", PermSubgroups.exponent bdg psl27, z 84);
      expectIntInf ("exp(M11) = 1320", PermSubgroups.exponent bdg m11, z 1320);
      expectIntInf ("exp(M12) = 1320", PermSubgroups.exponent bdg m12, z 1320);
      expectIntInf ("exp(C2 wr S4) = 24", PermSubgroups.exponent bdg w24, z 24);

      (* Radical, Fitting, Frattini, Socle, pCore *)
      expectIntInf ("Rad(S4) = 24", PermGroup.order (PermSubgroups.solvableRadical bdg s4), z 24);
      expectIntInf ("Rad(S5) = 1", PermGroup.order (PermSubgroups.solvableRadical bdg s5), z 1);
      expectIntInf ("Fit(S4) = 4", PermGroup.order (PermSubgroups.fittingSubgroup bdg s4), z 4);
      expectIntInf ("Fit(W24) = 64", PermGroup.order (PermSubgroups.fittingSubgroup bdg w24), z 64);
      expectIntInf ("Fit(W32) = 9", PermGroup.order (PermSubgroups.fittingSubgroup bdg w32), z 9);
      expectIntInf ("Soc(S5) = 60", PermGroup.order (PermSubgroups.socle bdg s5), z 60);
      expectIntInf ("Soc(W24) = 2", PermGroup.order (PermSubgroups.socle bdg w24), z 2);
      expectInt ("SocleFactors(W32) count = 2 (C3 x C3)", List.length (PermSubgroups.socleFactors bdg w32), 2);
      expectIntInf ("pCore(W24, 2) = 64", PermGroup.order (PermSubgroups.pCore bdg (w24, z 2)), z 64);
      expectIntInf ("pCore(W32, 3) = 9", PermGroup.order (PermSubgroups.pCore bdg (w32, z 3)), z 9);
      expectIntInf ("Frattini(S4) = 1", PermGroup.order (PermSubgroups.frattiniSubgroup bdg s4), z 1);
      expectIntInf ("Frattini(D8) = 4", PermGroup.order (PermSubgroups.frattiniSubgroup bdg d8), z 4);
      expectIntInf ("Frattini(Q8) = 2", PermGroup.order (PermSubgroups.frattiniSubgroup bdg q8), z 2);
      expectIntInf ("Frattini(W24) = 8", PermGroup.order (PermSubgroups.frattiniSubgroup bdg w24), z 8);

      (* Abelian quotients *)
      expectIntInfList ("S4 abelian quotient invs [2]", AbelianGroup.invariants aqS4, [z 2]);
      expectIntInfList ("D8 abelian quotient invs [2, 2]", AbelianGroup.invariants aqD8, [z 2, z 2]);
      expectIntInfList ("AGL(1,7) abelian quotient invs [6]", AbelianGroup.invariants aqAgl, [z 6]);
      expectIntInfList ("A5 abelian quotient invs []", AbelianGroup.invariants aqA5, []);

      (* Conjugacy classes exact GAP 4.12.1 match *)
      expectInt ("S4 #CC = 5", List.length ccS4, 5);
      expectInt ("A4 #CC = 4", List.length ccA4, 4);
      expectInt ("S5 #CC = 7", List.length ccS5, 7);
      expectInt ("A5 #CC = 5", List.length ccA5, 5);
      expectInt ("D8 #CC = 7", List.length ccD8, 7);
      expectInt ("Q8 #CC = 5", List.length ccQ8, 5);
      expectInt ("PSL(2,7) #CC = 6", List.length ccPsl, 6);
      expectInt ("AGL(1,7) #CC = 7", List.length ccAgl, 7);
      expectInt ("S3 wr S2 #CC = 9", List.length ccW32, 9);
      expectInt ("C2 wr S4 #CC = 20", List.length ccW24, 20);
      expectInt ("M11 #CC = 10", List.length ccM11, 10);
      expectInt ("M12 #CC = 15", List.length ccM12, 15);
      Expect.that ("M11 exact CC (order, len) matches GAP",
        classSummary ccM11 =
          [(z 1, z 1), (z 2, z 165), (z 3, z 440), (z 4, z 990), (z 5, z 1584),
           (z 6, z 1320), (z 8, z 990), (z 8, z 990), (z 11, z 720), (z 11, z 720)]);
      Expect.that ("M12 exact CC (order, len) matches GAP",
        classSummary ccM12 =
          [(z 1, z 1), (z 2, z 396), (z 2, z 495), (z 3, z 1760), (z 3, z 2640),
           (z 4, z 2970), (z 4, z 2970), (z 5, z 9504), (z 6, z 7920), (z 6, z 15840),
           (z 8, z 11880), (z 8, z 11880), (z 10, z 9504), (z 11, z 8640), (z 11, z 8640)]);
      Expect.that ("classMap S5 exact", cmOk);

      (* Normal subgroups exact GAP 4.12.1 match *)
      expectIntInfList ("S4 normal orders", sortedSubOrders nsS4, [z 1, z 4, z 12, z 24]);
      expectIntInfList ("S5 normal orders", sortedSubOrders nsS5, [z 1, z 60, z 120]);
      expectIntInfList ("D8 normal orders", sortedSubOrders nsD8, [z 1, z 2, z 4, z 8, z 8, z 8, z 16]);
      expectIntInfList ("Q8 normal orders", sortedSubOrders nsQ8, [z 1, z 2, z 4, z 4, z 4, z 8]);
      expectIntInfList ("AGL(1,7) normal orders", sortedSubOrders nsAgl, [z 1, z 7, z 14, z 21, z 42]);
      expectIntInfList ("S3 wr S2 normal orders", sortedSubOrders nsW32, [z 1, z 9, z 18, z 36, z 36, z 36, z 72]);
      expectIntInfList ("C2 wr S4 normal orders", sortedSubOrders nsW24,
        [z 1, z 2, z 8, z 16, z 32, z 64, z 96, z 192, z 192, z 192, z 384]);
      expectInt ("M11 normal subgroups = 2", List.length nsM11, 2);
      expectInt ("S4 maximalNormalSubgroups = 1 (A4)", List.length (PermSubgroups.maximalNormalSubgroups bdg s4), 1);

      (* Subgroup lattices & maximal subgroups exact GAP 4.12.1 match *)
      expectInt ("S4 lattice classes = 11", Vector.length latS4, 11);
      expectInt ("A4 lattice classes = 5", Vector.length latA4, 5);
      expectInt ("S5 lattice classes = 19", Vector.length latS5, 19);
      expectInt ("A5 lattice classes = 9", Vector.length latA5, 9);
      expectInt ("D8 lattice classes = 11", Vector.length latD8, 11);
      expectInt ("Q8 lattice classes = 6", Vector.length latQ8, 6);
      expectInt ("PSL(2,7) lattice classes = 15", Vector.length latPsl, 15);
      expectInt ("AGL(1,7) lattice classes = 8", Vector.length latAgl, 8);
      expectInt ("S3 wr S2 lattice classes = 26", Vector.length latW32, 26);
      expectInt ("C2 wr S4 lattice classes = 193", Vector.length latW24, 193);
      expectIntInfList ("S4 maximal orders", sortedSubOrders maxS4, [z 6, z 8, z 12]);
      expectIntInfList ("S5 maximal orders", sortedSubOrders maxS5, [z 12, z 20, z 24, z 60]);
      expectIntInfList ("A5 maximal orders", sortedSubOrders maxA5, [z 6, z 10, z 12]);
      expectIntInfList ("PSL(2,7) maximal orders", sortedSubOrders maxPsl, [z 21, z 24, z 24]);
      expectIntInfList ("D8 maximal orders", sortedSubOrders maxD8, [z 8, z 8, z 8]);
      expectIntInfList ("Q8 maximal orders", sortedSubOrders maxQ8, [z 4, z 4, z 4]);
      expectIntInfList ("C2 wr S4 maximal orders", sortedSubOrders maxW24, [z 96, z 128, z 192, z 192, z 192]);
      expectInt ("S5 filtered subgroups (4 | ord | 12) = 5", List.length filtS5, 5);

      (* Composition & chief factors *)
      Expect.that ("S5 compositionFactors = C2, A5",
        ListSort.sort String.compare (List.map #name cfS5) = ["A5", "C2"]);
      Expect.that ("PSL(2,7) compositionFactors = [PSL(2,7)]",
        List.map #name cfPsl = ["PSL(2,7)"]);
      Expect.that ("M11 compositionFactors = [M11]", List.map #name cfM11 = ["M11"]);
      Expect.that ("M12 compositionFactors = [M12]", List.map #name cfM12 = ["M12"]);
      expectIntInf ("S4 chiefFactors product = 24",
        List.foldl (fn (f, acc) => IntInf.* (acc, #order f)) oneI chfS4, z 24);

      (* Isomorphism checks *)
      Expect.that ("D4 not isomorphic to Q8", not (Option.isSome isoD4Q8));
      Expect.that ("D3 isomorphic to S3 with verified iso",
        case isoD3S3 of
          SOME iso => MathMap.verifyIsoOn (op=, op=) (iso, PermGroup.generators d3, PermGroup.generators s3)
        | NONE => false);
      expectInt ("PSL(2,7) coset action degree = 7", PermGroup.degree pslDeg7, 7);
      Expect.that ("PSL(2,7) deg 8 isomorphic to deg 7 with verified iso",
        case isoPsl78 of
          SOME iso => MathMap.verifyIsoOn (op=, op=) (iso, PermGroup.generators psl27, PermGroup.generators pslDeg7)
        | NONE => false);
      expectIntInf ("core(S4, S3) = 1",
        PermGroup.order (PermSubgroups.core bdg (s4, PermGroup.stabilizer bdg (s4, 4))), z 1);
      expectInt ("S4 minimalNormalSubgroups = 1 (V4)",
        List.length (PermSubgroups.minimalNormalSubgroups bdg s4), 1);
      expectInt ("S4 compositionSeries length = 5 (24>12>4>2>1)",
        List.length (PermSubgroups.compositionSeries bdg s4), 5);
      expectInt ("S4 chiefSeries length = 4 (24>12>4>1)",
        List.length (PermSubgroups.chiefSeries bdg s4), 4)
    end

  val tests =
    Test.describe "math/group/p1_m1"
      [Test.it "group-budget" testGroupBudget,
       Test.it "group-ops" testGroupOps,
       Test.it "spin-basis" testSpinBasis,
       Test.it "slp-group" testSlpGroup,
       Test.it "black-box-group" testBlackBoxGroup,
       Test.it "bsgs" testBsgs,
       Test.it "perm-group" testPermGroup,
       Test.it "perm-backtrack" testPermBacktrack,
       Test.it "perm-subgroups" testPermSubgroups]
end

structure GroupP1M1TestMain =
  Main (struct val name = "math/group/p1_m1" val tests = GroupP1M1Test.tests end)
val () = GroupP1M1TestMain.main ()
