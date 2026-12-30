(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg math/group math/ncalg math/lie *)
(* Pillar 3 Milestone P3.M3 (`LieAlg` H110, `LieStruct` H110, `Uea` H110)
   comprehensive acceptance, mathematical self-verification, GAP 4.12.1
   cross-check, and 16 MiB fixed-heap test suite. *)

structure LieAlgUeaTest =
struct
  structure RC = RingCtx
  structure Q = Rational
  structure E = MathError
  structure VS = VecSpace
  structure MM = MathMap

  val bdg = LieBudget.strict16MiB
  val qCtx = RC.ratFieldCtx
  val f2Ctx = valOf (Zn.fieldCtxOpt (Zn.make (IntInf.fromInt 2)))
  val f3Ctx = valOf (Zn.fieldCtxOpt (Zn.make (IntInf.fromInt 3)))
  val f5Ctx = valOf (Zn.fieldCtxOpt (Zn.make (IntInf.fromInt 5)))

  fun qInt n = Q.fromInt n
  fun qRat (a, b) = Q.make (IntInf.fromInt a, IntInf.fromInt b)
  fun qVec xs = Vector.fromList (List.map qInt xs)

  fun showIntList xs = "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"
  fun showIntVec v = showIntList (Vector.foldr op:: [] v)

  fun expectInt (label, actual, expected) =
    Expect.that (label ^ " (got " ^ Int.toString actual ^ ", expected " ^ Int.toString expected ^ ")",
                 actual = expected)

  fun expectIntList (label, actual, expected) =
    Expect.that (label ^ " (got " ^ showIntList actual ^ ", expected " ^ showIntList expected ^ ")",
                 actual = expected)

  fun expectMathError (label : string, expected : E.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn E.Error {kind, ...} => kind = expected | _ => false,
       f)

  (* Helper: strip rootDatumOpt by rebuilding from structure constants so LieStruct discovers everything from scratch! *)
  fun stripDatum (l : 'k LieAlg.t) : 'k LieAlg.t =
    LieAlg.fromStructureConstants bdg (LieAlg.field l, LieAlg.structureConstants l)

  (* Verify exact sl_2-triple relations [h, e] = 2e, [h, f] = -2f, [e, f] = h *)
  fun verifySl2Triple (label : string, l : Q.t LieAlg.t, tr : Q.t LieStruct.sl2_triple) : unit =
    let
      val e = #e tr
      val h = #h tr
      val f = #f tr
      val he = LieAlg.bracket (l, h, e)
      val hf = LieAlg.bracket (l, h, f)
      val ef = LieAlg.bracket (l, e, f)
      val twoE = LieAlg.scale (l, qInt 2, e)
      val mTwoF = LieAlg.scale (l, qInt ~2, f)
    in
      Expect.that (label ^ ": [h, e] = 2e", LieAlg.equal (l, he, twoE));
      Expect.that (label ^ ": [h, f] = -2f", LieAlg.equal (l, hf, mTwoF));
      Expect.that (label ^ ": [e, f] = h", LieAlg.equal (l, ef, h))
    end

  (* Build 6D non-semisimple Lie algebra sl_2 |x V_3 (adjoint module) over Q *)
  fun makeSl2SemiV3 () : Q.t LieAlg.t =
    let
      (* Basis: 0=f, 1=h, 2=e (sl_2); 3=v0, 4=v1, 5=v2 (abelian 3D adjoint module)
         Brackets matching GAP cross-check:
         [h, e] = 2e, [h, f] = -2f, [e, f] = h
         [h, v0] = -2v0, [h, v1] = 0, [h, v2] = 2v2
         [e, v0] = v1, [e, v1] = -2v2, [f, v1] = 2v0, [f, v2] = -v1 *)
      fun br (i, j) =
        let
          fun raw (a, b) =
            case (a, b) of
              (1, 2) => qVec [0, 0, 2, 0, 0, 0]
            | (1, 0) => qVec [~2, 0, 0, 0, 0, 0]
            | (2, 0) => qVec [0, 1, 0, 0, 0, 0]
            | (1, 3) => qVec [0, 0, 0, ~2, 0, 0]
            | (1, 5) => qVec [0, 0, 0, 0, 0, 2]
            | (2, 3) => qVec [0, 0, 0, 0, 1, 0]
            | (2, 4) => qVec [0, 0, 0, 0, 0, ~2]
            | (0, 4) => qVec [0, 0, 0, 2, 0, 0]
            | (0, 5) => qVec [0, 0, 0, 0, ~1, 0]
            | _ => qVec [0, 0, 0, 0, 0, 0]
        in
          if i = j then qVec [0, 0, 0, 0, 0, 0]
          else
            let val v1 = raw (i, j) val v2 = raw (j, i) in
              Vector.tabulate (6, fn k => Q.- (Vector.sub (v1, k), Vector.sub (v2, k)))
            end
        end
    in
      LieAlg.fromBasisBracket bdg (qCtx, 6, br)
    end

  (* Build 6D Lie algebra sl_2 |x H_1 with NON-ABELIAN Heisenberg radical H_1 = <p, q, z>:
     sl_2 acts via standard 2D rep on <p, q> and trivially on z = [p, q]! *)
  fun makeSl2SemiHeisenberg () : Q.t LieAlg.t =
    let
      (* Basis: 0=f, 1=h, 2=e; 3=p(wt +1), 4=q(wt -1), 5=z(wt 0, [p, q] = z)
         Check derivation of [p, q] = z:
         [h, p] = p, [h, q] = -q => [h, [p, q]] = [p, q] - [p, q] = 0!
         [e, p] = 0, [e, q] = p => [e, [p, q]] = [p, p] = 0!
         [f, p] = q, [f, q] = 0 => [f, [p, q]] = [q, q] = 0! *)
      fun br (i, j) =
        let
          fun raw (a, b) =
            case (a, b) of
              (1, 2) => qVec [0, 0, 2, 0, 0, 0]
            | (1, 0) => qVec [~2, 0, 0, 0, 0, 0]
            | (2, 0) => qVec [0, 1, 0, 0, 0, 0]
            | (1, 3) => qVec [0, 0, 0, 1, 0, 0]
            | (1, 4) => qVec [0, 0, 0, 0, ~1, 0]
            | (2, 4) => qVec [0, 0, 0, 1, 0, 0]
            | (0, 3) => qVec [0, 0, 0, 0, 1, 0]
            | (3, 4) => qVec [0, 0, 0, 0, 0, 1]
            | _ => qVec [0, 0, 0, 0, 0, 0]
        in
          if i = j then qVec [0, 0, 0, 0, 0, 0]
          else
            let val v1 = raw (i, j) val v2 = raw (j, i) in
              Vector.tabulate (6, fn k => Q.- (Vector.sub (v1, k), Vector.sub (v2, k)))
            end
        end
    in
      LieAlg.fromBasisBracket bdg (qCtx, 6, br)
    end

  (* Build 2D solvable non-nilpotent Borel Lie algebra B_2 = <h, e | [h, e] = e> *)
  fun makeBorel2 () : Q.t LieAlg.t =
    LieAlg.fromBasisBracket bdg (qCtx, 2, fn (i, j) =>
      if i = 0 andalso j = 1 then qVec [0, 1]
      else if i = 1 andalso j = 0 then qVec [0, ~1]
      else qVec [0, 0])

  (* ---- 1. LieAlg constructors, classical, Chevalley, modular Cartan-type ---- *)

  fun testConstructorsAndClassical () =
    let
      val gl3 = LieAlg.gl bdg (qCtx, 3)
      val sl3 = LieAlg.sl bdg (qCtx, 3)
      val so5 = LieAlg.so bdg (qCtx, 5)
      val so6 = LieAlg.so bdg (qCtx, 6)
      val sp4 = LieAlg.sp bdg (qCtx, 4)
      val ab4 = LieAlg.abelian (qCtx, 4)
      val h1 = LieAlg.heisenberg (qCtx, 1)
      val h2 = LieAlg.heisenberg (qCtx, 2)

      (* Matrix Lie algebra generated by E_01 and E_10 -> sl_2 (dim 3) *)
      val e01 = Vector.fromList [qVec [0, 1], qVec [0, 0]]
      val e10 = Vector.fromList [qVec [0, 0], qVec [1, 0]]
      val matSl2 = LieAlg.fromMatrixGenerators bdg (qCtx, 2, [e01, e10])

      (* GenAlg round-trip *)
      val ga = LieAlg.toGenAlg sl3
      val backOpt = LieAlg.fromGenAlgOpt ga

      (* Direct sum A1 (+) A2 *)
      val ds = LieAlg.directSum (matSl2, sl3)
    in
      expectInt ("dim gl3", LieAlg.dim gl3, 9);
      expectInt ("dim sl3", LieAlg.dim sl3, 8);
      expectInt ("dim so5", LieAlg.dim so5, 10);
      expectInt ("dim so6", LieAlg.dim so6, 15);
      expectInt ("dim sp4", LieAlg.dim sp4, 10);
      expectInt ("dim abelian 4", LieAlg.dim ab4, 4);
      expectInt ("dim heisenberg 1", LieAlg.dim h1, 3);
      expectInt ("dim heisenberg 2", LieAlg.dim h2, 5);
      expectInt ("dim fromMatrixGenerators(E01, E10)", LieAlg.dim matSl2, 3);
      expectInt ("dim directSum(sl2, sl3)", LieAlg.dim ds, 11);

      Expect.that ("gl3 satisfies Jacobi", LieStruct.isLieAlgebra (qCtx, LieAlg.structureConstants gl3));
      Expect.that ("sl3 satisfies Jacobi", LieStruct.isLieAlgebra (qCtx, LieAlg.structureConstants sl3));
      Expect.that ("so5 satisfies Jacobi", LieStruct.isLieAlgebra (qCtx, LieAlg.structureConstants so5));
      Expect.that ("so6 satisfies Jacobi", LieStruct.isLieAlgebra (qCtx, LieAlg.structureConstants so6));
      Expect.that ("sp4 satisfies Jacobi", LieStruct.isLieAlgebra (qCtx, LieAlg.structureConstants sp4));
      Expect.that ("h1 satisfies Jacobi", LieStruct.isLieAlgebra (qCtx, LieAlg.structureConstants h1));
      Expect.that ("matSl2 satisfies Jacobi", LieStruct.isLieAlgebra (qCtx, LieAlg.structureConstants matSl2));
      Expect.that ("toGenAlg -> GenAlg.isLie", GenAlg.isLie ga);
      Expect.that ("fromGenAlgOpt succeeds on Lie algebra", Option.isSome backOpt);
      expectInt ("fromGenAlgOpt dim", LieAlg.dim (valOf backOpt), 8);

      (* Non-Lie table rejection *)
      let
        val badSkew = Vector.fromList [
          Vector.fromList [qVec [1, 0], qVec [0, 0]],
          Vector.fromList [qVec [0, 0], qVec [0, 0]]
        ]
      in
        Expect.that ("isLieAlgebra rejects non-alternating table", not (LieStruct.isLieAlgebra (qCtx, badSkew)));
        expectMathError ("fromStructureConstants rejects non-alternating", E.Domain,
          fn () => LieAlg.fromStructureConstants bdg (qCtx, badSkew))
      end;

      (* Domain errors *)
      expectMathError ("sp rejects odd degree", E.Domain, fn () => LieAlg.sp bdg (qCtx, 3));
      expectMathError ("heisenberg rejects n=0", E.Domain, fn () => LieAlg.heisenberg (qCtx, 0));
      expectMathError ("cartanTypeModular rejects char 0", E.Unsupported,
        fn () => LieAlg.cartanTypeModular bdg (qCtx, LieAlg.WittW, Vector.fromList [1]))
    end

  fun testSubalgIdealQuotientDer () =
    let
      val sl2 = LieAlg.simpleByName bdg (qCtx, "A1")
      val sl3 = LieAlg.simpleByName bdg (qCtx, "A2")
      val h1 = LieAlg.heisenberg (qCtx, 1)
      val bSl2 = LieAlg.basis sl2

      (* Subalgebra generated by e and f in sl_2 is all of sl_2 (dim 3) *)
      val subFull = LieAlg.subalgebra bdg (sl2, [Vector.sub (bSl2, 0), Vector.sub (bSl2, 2)])
      (* Borel subalgebra generated by h and e in sl_2 has dim 2 *)
      val subBorel = LieAlg.subalgebra bdg (sl2, [Vector.sub (bSl2, 1), Vector.sub (bSl2, 2)])
      (* Ideal generated by e in simple sl_2 is all of sl_2 *)
      val idFull = LieAlg.ideal bdg (sl2, [Vector.sub (bSl2, 2)])

      (* Center & quotient of Heisenberg H_1 *)
      val zH1 = LieAlg.center h1
      val qH1 = LieAlg.quotient (h1, zH1)
      val qAlg = #quot qH1
      val proj = #projection qH1

      (* Verify projection is a Lie homomorphism: proj([x, y]) = [proj(x), proj(y)] *)
      val p0 = Vector.sub (LieAlg.basis h1, 0)
      val q0 = Vector.sub (LieAlg.basis h1, 1)
      val lhsProj = MM.applyHom (proj, LieAlg.bracket (h1, p0, q0))
      val rhsProj = LieAlg.bracket (qAlg, MM.applyHom (proj, p0), MM.applyHom (proj, q0))

      (* Normalizer of Cartan subalgebra in sl_2 equals Cartan itself *)
      val hLine = VS.fromGenerators (qCtx, 3, [Vector.sub (bSl2, 1)])
      val normH = LieAlg.normalizer (sl2, hLine)
      val centH = LieAlg.centralizer (sl2, hLine)

      (* Derivations: GAP cross-checks! Der(sl_2) = 3, Der(sl_3) = 8, Der(H_1) = 6 *)
      val derSl2 = LieAlg.derivations sl2
      val derSl3 = LieAlg.derivations sl3
      val derH1 = LieAlg.derivations h1

      (* Ideal operations on sl_2 |x V_3 *)
      val l6 = makeSl2SemiV3 ()
      val v0 = Vector.sub (LieAlg.basis l6, 3)
      val idV3 = LieAlg.ideal bdg (l6, [v0])
      val qL6 = LieAlg.quotient (l6, idV3)
      val idBr = LieAlg.idealBracket bdg (idV3, idV3)
      val idSum = LieAlg.idealSum (idV3, LieAlg.center l6)
      val idMeet = LieAlg.idealMeet (idV3, idV3)
    in
      expectInt ("subalgebra(e, f) in sl_2 dim", LieAlg.dim (#subalg subFull), 3);
      expectInt ("Borel subalgebra(h, e) in sl_2 dim", LieAlg.dim (#subalg subBorel), 2);
      expectInt ("ideal(e) in simple sl_2 dim", LieAlg.idealDim idFull, 3);
      expectInt ("center(H_1) dim", LieAlg.idealDim zH1, 1);
      expectInt ("dim(H_1 / Z(H_1))", LieAlg.dim qAlg, 2);
      Expect.that ("H_1 / Z(H_1) is abelian", LieStruct.isAbelian qAlg);
      Expect.that ("quotient projection is Lie hom", LieAlg.equal (qAlg, lhsProj, rhsProj));
      expectInt ("normalizer(h) in sl_2 dim", LieAlg.dim (#subalg normH), 1);
      expectInt ("centralizer(h) in sl_2 dim", LieAlg.dim (#subalg centH), 1);
      expectInt ("GAP: dim Der(sl_2) = 3", List.length derSl2, 3);
      expectInt ("GAP: dim Der(sl_3) = 8", List.length derSl3, 8);
      expectInt ("GAP: dim Der(H_1) = 6", List.length derH1, 6);
      expectInt ("ideal(v0) in sl_2|xV_3 dim", LieAlg.idealDim idV3, 3);
      expectInt ("dim((sl_2|xV_3)/V_3)", LieAlg.dim (#quot qL6), 3);
      Expect.that ("(sl_2|xV_3)/V_3 is semisimple A1",
        Cartan.formatName (LieStruct.semisimpleType bdg (#quot qL6)) = "A1");
      expectInt ("idealBracket(V3, V3) dim (abelian)", LieAlg.idealDim idBr, 0);
      expectInt ("idealSum(V3, Z) dim", LieAlg.idealDim idSum, 3);
      expectInt ("idealMeet(V3, V3) dim", LieAlg.idealDim idMeet, 3);
      Expect.that ("idealMember(idV3, v0)", LieAlg.idealMember (idV3, v0));
      expectInt ("idealBasis(idV3) rows = 3", Vector.length (LieAlg.idealBasis idV3), 3);
      Expect.that ("LieAlg.toString non-empty", String.size (LieAlg.toString (sl2, Vector.sub (bSl2, 1))) > 0);
      Expect.that ("LieAlg.algebraCtx bracket matches",
        let
          val actx = LieAlg.algebraCtx sl2
          val br1 = #mul actx (Vector.sub (bSl2, 2), Vector.sub (bSl2, 0))
        in
          LieAlg.equal (sl2, br1, Vector.sub (bSl2, 1))
        end)
    end

  fun testModularCartanType () =
    let
      (* 1. Witt algebra W(1; 1) over F_5: dim 5, simple non-classical! *)
      val w15 = LieAlg.cartanTypeModular bdg (f5Ctx, LieAlg.WittW, Vector.fromList [1])
      val w15Rad = LieStruct.solvableRadical w15
      val w15Der = LieAlg.derivations w15
      val w15H = LieStruct.cartanSubalgebraDet bdg w15
      val w15Rdc = LieStruct.rootSpaceDecomposition bdg (w15, w15H)

      (* 2. Generalized Witt W(1; 2) over F_3: dim 9, simple! *)
      val w12_3 = LieAlg.cartanTypeModular bdg (f3Ctx, LieAlg.WittW, Vector.fromList [2])

      (* 3. Special algebra S(3; (1,1,1)) over F_2: dim (3-1)*2^3 + 1 = 17 *)
      val s32 = LieAlg.cartanTypeModular bdg (f2Ctx, LieAlg.SpecialS, Vector.fromList [1, 1, 1])

      (* 4. Hamiltonian H(2; (1,1)) over F_3: dim 3^2 - 1 = 8, derived algebra dim 7 simple! *)
      val h23 = LieAlg.cartanTypeModular bdg (f3Ctx, LieAlg.HamiltonianH, Vector.fromList [1, 1])
      val h23DerSer = LieStruct.derivedSeries h23

      (* 5. Contact K(3; (1,1,1)) over F_3: dim 3^3 = 27 *)
      val k33 = LieAlg.cartanTypeModular bdg (f3Ctx, LieAlg.ContactK, Vector.fromList [1, 1, 1])
    in
      expectInt ("W(1;1)/F_5 dim", LieAlg.dim w15, 5);
      Expect.that ("W(1;1)/F_5 satisfies Jacobi", LieStruct.isLieAlgebra (f5Ctx, LieAlg.structureConstants w15));
      expectInt ("GAP: W(1;1)/F_5 solvableRadical dim = 0", VS.dimension w15Rad, 0);
      Expect.that ("W(1;1)/F_5 is simple", LieStruct.isSimple w15);
      Expect.that ("W(1;1)/F_5 is semisimple", LieStruct.isSemisimple w15);
      expectInt ("GAP: W(1;1)/F_5 dim Der = 5", List.length w15Der, 5);
      expectInt ("GAP: W(1;1)/F_5 Cartan dim = 1", VS.dimension w15H, 1);
      expectInt ("W(1;1)/F_5 has 4 nonzero root spaces", List.length (#rootSpaces w15Rdc), 4);

      expectInt ("W(1;2)/F_3 dim", LieAlg.dim w12_3, 9);
      Expect.that ("W(1;2)/F_3 satisfies Jacobi", LieStruct.isLieAlgebra (f3Ctx, LieAlg.structureConstants w12_3));
      Expect.that ("W(1;2)/F_3 is simple", LieStruct.isSimple w12_3);

      expectInt ("S(3;(1,1,1))/F_2 dim", LieAlg.dim s32, 17);
      Expect.that ("S(3;(1,1,1))/F_2 satisfies Jacobi", LieStruct.isLieAlgebra (f2Ctx, LieAlg.structureConstants s32));

      expectInt ("H(2;(1,1))/F_3 dim", LieAlg.dim h23, 8);
      Expect.that ("H(2;(1,1))/F_3 satisfies Jacobi", LieStruct.isLieAlgebra (f3Ctx, LieAlg.structureConstants h23));
      expectIntList ("H(2;(1,1))/F_3 derived series dims [8, 7]",
        List.map VS.dimension h23DerSer, [8, 7]);

      expectInt ("K(3;(1,1,1))/F_3 dim", LieAlg.dim k33, 27);
      Expect.that ("K(3;(1,1,1))/F_3 satisfies Jacobi", LieStruct.isLieAlgebra (f3Ctx, LieAlg.structureConstants k33))
    end

  fun testHallAndFpLie () =
    let
      (* Witt formula M(2, 1..5) = [2, 1, 2, 3, 6] => total up to deg 5 = 14 *)
      val hb25 = LieAlg.hallBasis bdg (2, 5)
      val hb33 = LieAlg.hallBasis bdg (3, 3)

      (* Free Lie algebra truncation *)
      val free2 = LieAlg.freeLie (qCtx, Vector.fromList ["x", "y"])
      val freeRes = LieAlg.fpTruncate bdg (free2, 5)

      (* FP presentation of sl_2: <f=0, h=1, e=2 | [h,e]-2e, [h,f]+2f, [e,f]-h> *)
      val gF = LieAlg.Gen 0
      val gH = LieAlg.Gen 1
      val gE = LieAlg.Gen 2
      val sl2Rels = [
        [(qInt 1, LieAlg.Bracket (gH, gE)), (qInt ~2, gE)],
        [(qInt 1, LieAlg.Bracket (gH, gF)), (qInt 2, gF)],
        [(qInt 1, LieAlg.Bracket (gE, gF)), (qInt ~1, gH)]
      ]
      val fpSl2 = LieAlg.fpLie (qCtx, Vector.fromList ["f", "h", "e"], sl2Rels)
      val sl2Trunc = LieAlg.fpTruncate bdg (fpSl2, 2)

      (* FP presentation of nilpotent n^+(sl_3) ~= H_1: <x, y | [x,[x,y]], [y,[x,y]]> *)
      val gX = LieAlg.Gen 0
      val gY = LieAlg.Gen 1
      val gXY = LieAlg.Bracket (gX, gY)
      val nPlusRels = [
        [(qInt 1, LieAlg.Bracket (gX, gXY))],
        [(qInt 1, LieAlg.Bracket (gY, gXY))]
      ]
      val fpNPlus = LieAlg.fpLie (qCtx, Vector.fromList ["x", "y"], nPlusRels)
      val nPlusTrunc = LieAlg.fpTruncate bdg (fpNPlus, 3)

      (* Tight budget bomb bound on free Lie algebra -> clean Undetermined *)
      val tinyBdg : LieAlg.budget = {
        math = #math bdg,
        maxLieDim = 10,
        maxRoots = #maxRoots bdg,
        maxWeylOrder = #maxWeylOrder bdg,
        maxPbwDegree = 10,
        maxWeightDim = #maxWeightDim bdg,
        maxKlLength = #maxKlLength bdg,
        maxKmHeight = #maxKmHeight bdg
      }
      val free3 = LieAlg.freeLie (qCtx, Vector.fromList ["x", "y", "z"])
      val bombRes = LieAlg.fpTruncate tinyBdg (free3, 5)
    in
      expectInt ("hallBasis(2, 5) count = 2+1+2+3+6 = 14", List.length hb25, 14);
      expectInt ("hallBasis(3, 3) count = 3+3+8 = 14", List.length hb33, 14);

      (case freeRes of
         E.Decided tr => (
           expectIntList ("Free(2) gradedDims up to deg 5 = Witt [2,1,2,3,6]",
             Vector.foldr op:: [] (#gradedDims tr), [2, 1, 2, 3, 6]);
           Expect.that ("Free(2) lieAlgOpt = NONE", not (Option.isSome (#lieAlgOpt tr)))
         )
       | E.Undetermined _ => Expect.that ("Free(2) up to deg 5 decided", false));

      (case sl2Trunc of
         E.Decided tr => (
           expectIntList ("FP sl_2 gradedDims [3, 0]",
             Vector.foldr op:: [] (#gradedDims tr), [3, 0]);
           case #lieAlgOpt tr of
             SOME l => (
               expectInt ("FP sl_2 dim = 3", LieAlg.dim l, 3);
               Expect.that ("FP sl_2 semisimpleType = A1",
                 Cartan.formatName (LieStruct.semisimpleType bdg l) = "A1")
             )
           | NONE => Expect.that ("FP sl_2 produces finite Lie algebra", false)
         )
       | E.Undetermined _ => Expect.that ("FP sl_2 decided", false));

      (case nPlusTrunc of
         E.Decided tr => (
           expectIntList ("FP n^+(sl_3) gradedDims [2, 1, 0]",
             Vector.foldr op:: [] (#gradedDims tr), [2, 1, 0]);
           case #lieAlgOpt tr of
             SOME l => (
               expectInt ("FP n^+(sl_3) dim = 3", LieAlg.dim l, 3);
               Expect.that ("FP n^+(sl_3) is nilpotent", LieStruct.isNilpotent l);
               Expect.that ("FP n^+(sl_3) is non-abelian", not (LieStruct.isAbelian l))
             )
           | NONE => Expect.that ("FP n^+(sl_3) produces finite Lie algebra", false)
         )
       | E.Undetermined _ => Expect.that ("FP n^+(sl_3) decided", false));

      (case bombRes of
         E.Undetermined {partial, ...} =>
           Expect.that ("FP bomb bound stops cleanly below deg 5", #maxDegree partial < 5)
       | E.Decided _ => Expect.that ("FP bomb bound should return Undetermined", false))
    end

  (* ---- 2. LieStruct: Chevalley A2, B2, G2, A3, D4, F4, Levi, ChevalleyBasis, Jordan, Orbits ---- *)

  fun verifyChevalleySimple (name : string, expDim : int, expRank : int, expPos : int, checkChev : bool) : unit =
    let
      val l = LieAlg.simpleByName bdg (qCtx, name)
      val d = LieAlg.dim l
      val kMat = LieStruct.killingForm l
      val kRk = MatCtx.rank qCtx kMat
      val (hRand, _) = LieStruct.cartanSubalgebra bdg (Random.fromSeed 0w42, l)
      val hDet = LieStruct.cartanSubalgebraDet bdg l
      val rdc = LieStruct.rootSpaceDecomposition bdg (l, hDet)
      val ssType = Cartan.formatName (LieStruct.semisimpleType bdg l)
      (* Also test from scratch on stripped algebra (no rootDatumOpt!) for smaller ranks *)
      val () =
        if checkChev then
          let
            val lStripped = stripDatum l
            val hS = LieStruct.cartanSubalgebraDet bdg lStripped
            val ssTypeS = Cartan.formatName (LieStruct.semisimpleType bdg lStripped)
            val cb = LieStruct.chevalleyBasis bdg (lStripped, hS)
            val rd = #rootDatum cb
            val rs = RootDatum.rootSystem rd
            val posV = #posRootVecs cb
            val negV = #negRootVecs cb
            val hV = #cartanVecs cb
            val cmat = RootDatum.cartanMatrix rd
            val nP = Vector.length posV
            val rk = Vector.length hV
            (* Verify ALL Chevalley relations on simple generators + positive root brackets! *)
            val simpleOk =
              let
                fun chkI i =
                  if i >= rk then true
                  else
                    let
                      val ei = Vector.sub (posV, i)
                      val fi = Vector.sub (negV, i)
                      val hi = Vector.sub (hV, i)
                      val efOk = LieAlg.equal (lStripped, LieAlg.bracket (lStripped, ei, fi), hi)
                      fun chkJ j =
                        if j >= rk then true
                        else
                          let
                            val ej = Vector.sub (posV, j)
                            val cij = Q.fromIntInf (IntMat.sub (cmat, j, i))
                            val lhs = LieAlg.bracket (lStripped, hi, ej)
                            val rhs = LieAlg.scale (lStripped, cij, ej)
                          in
                            LieAlg.equal (lStripped, lhs, rhs) andalso chkJ (j + 1)
                          end
                    in
                      efOk andalso chkJ 0 andalso chkI (i + 1)
                    end
              in
                chkI 0
              end
            val posBrOk =
              let
                fun chk (a, b) =
                  if a >= nP then true
                  else if b >= nP then chk (a + 1, a + 2)
                  else
                    let
                      val br = LieAlg.bracket (lStripped, Vector.sub (posV, a), Vector.sub (posV, b))
                      val expected =
                        case RootSys.sumRootIndex (rs, a, b) of
                          NONE => LieAlg.zero lStripped
                        | SOME k =>
                            LieAlg.scale (lStripped, Q.fromIntInf (RootSys.lieConstantN (rs, a, b)),
                                          Vector.sub (posV, k))
                    in
                      LieAlg.equal (lStripped, br, expected) andalso chk (a, b + 1)
                    end
              in
                chk (0, 1)
              end
          in
            Expect.that ("GAP: stripped " ^ name ^ " semisimpleType = " ^ name, ssTypeS = name);
            expectInt ("chevalleyBasis(" ^ name ^ ") pos roots", nP, expPos);
            expectInt ("chevalleyBasis(" ^ name ^ ") cartan vecs", rk, expRank);
            Expect.that ("chevalleyBasis(" ^ name ^ ") simple [e_i,f_i]=h_i & [h_i,e_j]=C_ji e_j", simpleOk);
            Expect.that ("chevalleyBasis(" ^ name ^ ") [e_a,e_b] = N_{a,b} e_{a+b}", posBrOk)
          end
        else ()
    in
      expectInt ("GAP: dim(" ^ name ^ ")", d, expDim);
      Expect.that (name ^ " satisfies exact Jacobi", LieStruct.isLieAlgebra (qCtx, LieAlg.structureConstants l));
      expectInt ("GAP: Killing rank(" ^ name ^ ") = dim", kRk, expDim);
      Expect.that (name ^ " isSemisimple", LieStruct.isSemisimple l);
      Expect.that (name ^ " isSimple", LieStruct.isSimple l);
      expectInt ("GAP: Cartan(rand) dim(" ^ name ^ ")", VS.dimension hRand, expRank);
      expectInt ("GAP: Cartan(det) dim(" ^ name ^ ")", VS.dimension hDet, expRank);
      Expect.that (name ^ " Cartan isSplit", LieStruct.isSplitCartan (l, hDet));
      expectInt (name ^ " rootSpaceDecomposition count = 2*nPos", List.length (#rootSpaces rdc), 2 * expPos);
      Expect.that ("GAP: semisimpleType(" ^ name ^ ") = " ^ name, ssType = name)
    end

  fun testChevalleyAndStructure () =
    let
      val () = verifyChevalleySimple ("A2", 8, 2, 3, true)
      val () = verifyChevalleySimple ("B2", 10, 2, 4, true)
      val () = verifyChevalleySimple ("G2", 14, 2, 6, true)
      val () = verifyChevalleySimple ("A3", 15, 3, 6, true)
      val () = verifyChevalleySimple ("D4", 28, 4, 12, true)
      val () = verifyChevalleySimple ("F4", 52, 4, 24, false)

      (* Also verify F4 stripped semisimpleType and isSimple discover F4 from scratch! *)
      val f4Stripped = stripDatum (LieAlg.simpleByName bdg (qCtx, "F4"))
      val f4Type = Cartan.formatName (LieStruct.semisimpleType bdg f4Stripped)
      val f4SimpleStripped = LieStruct.isSimple f4Stripped

      (* Explicit LieAlg.chevalley with Adjoint and extended (reductive) root data *)
      val rdA2Adj = RootDatum.fromName bdg ("A2", RootDatum.Adjoint)
      val a2Adj = LieAlg.chevalley bdg (qCtx, rdA2Adj)
      val rdGl3 = RootDatum.extended bdg (RootDatum.fromName bdg ("A2", RootDatum.SC), 1)
      val cheGl3 = LieAlg.chevalley bdg (qCtx, rdGl3)
      val cheGl3Red = LieStruct.reductiveType bdg cheGl3

      (* Classical matrix Lie algebras -> exact Cartan types! *)
      val sl3Type = Cartan.formatName (LieStruct.semisimpleType bdg (LieAlg.sl bdg (qCtx, 3)))
      val so5Type = Cartan.formatName (LieStruct.semisimpleType bdg (LieAlg.so bdg (qCtx, 5)))
      val sp4Type = Cartan.formatName (LieStruct.semisimpleType bdg (LieAlg.sp bdg (qCtx, 4)))
      val so6Type = Cartan.formatName (LieStruct.semisimpleType bdg (LieAlg.so bdg (qCtx, 6)))

      (* Reductive gl_3 = A2 + 1D torus *)
      val gl3 = LieAlg.gl bdg (qCtx, 3)
      val gl3Red = LieStruct.reductiveType bdg gl3
      val gl3Parts = LieStruct.directSumDecomposition bdg gl3

      (* Direct sum A1 (+) A2 -> 2 simple summands *)
      val ds12 = LieAlg.directSum (LieAlg.simpleByName bdg (qCtx, "A1"),
                                   LieAlg.simpleByName bdg (qCtx, "A2"))
      val dsParts = LieStruct.directSumDecomposition bdg ds12
      val dsDims = ListSort.sort Int.compare (List.map LieAlg.dim dsParts)

      (* Series on Heisenberg H_1 and Borel B_2 *)
      val h1 = LieAlg.heisenberg (qCtx, 1)
      val b2 = makeBorel2 ()
    in
      Expect.that ("GAP: stripped F4 semisimpleType = F4", f4Type = "F4");
      Expect.that ("stripped F4 isSimple via Norton's theorem", f4SimpleStripped);
      expectInt ("chevalley(A2, Adjoint) dim = 8", LieAlg.dim a2Adj, 8);
      Expect.that ("chevalley(A2, Adjoint) semisimpleType = A2",
        Cartan.formatName (LieStruct.semisimpleType bdg a2Adj) = "A2");
      expectInt ("chevalley(extended(A2, 1)) dim = 9", LieAlg.dim cheGl3, 9);
      Expect.that ("chevalley(extended(A2, 1)) isReductive with toralDim = 1",
        LieStruct.isReductive cheGl3 andalso #toralDim cheGl3Red = 1);
      Expect.that ("killingEval(A2, h0, h0) = 12",
        let
          val a2 = LieAlg.simpleByName bdg (qCtx, "A2")
          val h0 = Vector.sub (LieAlg.basis a2, 3)
        in
          LieStruct.killingEval (a2, h0, h0) = qInt 12
        end);
      Expect.that ("sl_3 semisimpleType = A2", sl3Type = "A2");
      Expect.that ("split so_5 semisimpleType = B2", so5Type = "B2");
      Expect.that ("split sp_4 semisimpleType = B2 (C2=B2)", sp4Type = "B2");
      Expect.that ("split so_6 semisimpleType = A3 (D3=A3)", so6Type = "A3");

      Expect.that ("gl_3 isReductive", LieStruct.isReductive gl3);
      Expect.that ("gl_3 is not semisimple", not (LieStruct.isSemisimple gl3));
      Expect.that ("gl_3 reductiveType semisimple = A2", Cartan.formatName (#semisimple gl3Red) = "A2");
      expectInt ("gl_3 reductiveType toralDim = 1", #toralDim gl3Red, 1);
      expectIntList ("gl_3 directSumDecomposition dims [1, 8]",
        ListSort.sort Int.compare (List.map LieAlg.dim gl3Parts), [1, 8]);
      expectIntList ("(A1+A2) directSumDecomposition dims [3, 8]", dsDims, [3, 8]);

      (* Heisenberg H_1 *)
      Expect.that ("H_1 isNilpotent", LieStruct.isNilpotent h1);
      Expect.that ("H_1 isSolvable", LieStruct.isSolvable h1);
      Expect.that ("H_1 not isAbelian", not (LieStruct.isAbelian h1));
      expectIntList ("GAP: H_1 lowerCentralSeries [3, 1, 0]",
        List.map VS.dimension (LieStruct.lowerCentralSeries h1), [3, 1, 0]);
      expectIntList ("H_1 upperCentralSeries [0, 1, 3]",
        List.map VS.dimension (LieStruct.upperCentralSeries h1), [0, 1, 3]);
      expectInt ("H_1 nilradical dim = 3", VS.dimension (LieStruct.nilradical h1), 3);

      (* Borel B_2: solvable, NOT nilpotent, nilradical dim 1 *)
      Expect.that ("B_2 isSolvable", LieStruct.isSolvable b2);
      Expect.that ("B_2 not isNilpotent", not (LieStruct.isNilpotent b2));
      expectInt ("B_2 solvableRadical dim = 2", VS.dimension (LieStruct.solvableRadical b2), 2);
      expectInt ("B_2 nilradical dim = 1", VS.dimension (LieStruct.nilradical b2), 1)
    end

  fun testLeviAndJordan () =
    let
      (* 1. Non-semisimple sl_2 |x V_3 (dim 6, abelian radical dim 3) *)
      val l6 = makeSl2SemiV3 ()
      val rad6 = LieStruct.solvableRadical l6
      val nil6 = LieStruct.nilradical l6
      val levi6 = LieStruct.leviDecomposition bdg l6
      val leviSub6 = #leviSubalg levi6
      val radSub6 = #radicalSubalg levi6

      (* Verify Levi basis actually spans a Lie subalgebra complementary to radical *)
      val leviSp6 = VS.fromGenerators (qCtx, 6, Vector.foldr op:: [] (#leviBasis levi6))
      val meet6 = VS.meet (leviSp6, rad6)
      val sum6 = VS.sum (leviSp6, rad6)

      (* 2. Non-abelian radical sl_2 |x H_1 (dim 6, non-abelian Heisenberg radical dim 3) *)
      val l6h = makeSl2SemiHeisenberg ()
      val rad6h = LieStruct.solvableRadical l6h
      val nil6h = LieStruct.nilradical l6h
      val levi6h = LieStruct.leviDecomposition bdg l6h

      (* 3. Jordan-Chevalley decomposition in A2 (dim 8) *)
      val a2 = LieAlg.simpleByName bdg (qCtx, "A2")
      val bA2 = LieAlg.basis a2
      (* Basis of A2: 0..2 = f0,f1,f2; 3..4 = h0,h1; 5..7 = e0,e1,e2.
         Pick mixed element x = (h0 + 2*h1) + e2? Wait: [h0+2*h1, e2] = 3*e2 <> 0,
         so x_s is conjugate to h0+2*h1 and x_n = 0!
         To get a GENUINE non-trivial Jordan decomposition with BOTH x_s <> 0 AND x_n <> 0:
         Pick h_perp = h0 - h1 (notice alpha_2 = alpha_0 + alpha_1 satisfies alpha_2(h0 - h1) = 1 - 1 = 0!),
         so [h0 - h1, e2] = 0! Thus x = (h0 - h1) + e2 has x_s = h0 - h1 and x_n = e2! *)
      val hPerp = LieAlg.sub (a2, Vector.sub (bA2, 3), Vector.sub (bA2, 4))
      val eHighest = Vector.sub (bA2, 7)
      val xMixed = LieAlg.add (a2, hPerp, eHighest)
      val jd = LieStruct.jordanDecomposition (a2, xMixed)
      val xs = #semisimple jd
      val xn = #nilpotent jd
      val sumBack = LieAlg.add (a2, xs, xn)
      val commSN = LieAlg.bracket (a2, xs, xn)
      val adXn = LieAlg.adjointMatrix (a2, xn)
      val adXn3 = MatCtx.mul (#ring qCtx) (MatCtx.mul (#ring qCtx) (adXn, adXn), adXn)
    in
      expectInt ("GAP: sl_2|xV_3 solvableRadical dim = 3", VS.dimension rad6, 3);
      expectInt ("GAP: sl_2|xV_3 nilradical dim = 3", VS.dimension nil6, 3);
      expectInt ("GAP: sl_2|xV_3 Levi dim = 3", LieAlg.dim leviSub6, 3);
      expectInt ("GAP: sl_2|xV_3 radicalSubalg dim = 3", LieAlg.dim radSub6, 3);
      Expect.that ("GAP: sl_2|xV_3 Levi type = A1",
        Cartan.formatName (LieStruct.semisimpleType bdg leviSub6) = "A1");
      expectInt ("sl_2|xV_3 Levi cap Rad = 0", VS.dimension meet6, 0);
      expectInt ("sl_2|xV_3 Levi + Rad = 6", VS.dimension sum6, 6);

      expectInt ("sl_2|xH_1 solvableRadical dim = 3", VS.dimension rad6h, 3);
      expectInt ("sl_2|xH_1 nilradical dim = 3", VS.dimension nil6h, 3);
      expectInt ("sl_2|xH_1 Levi dim = 3", LieAlg.dim (#leviSubalg levi6h), 3);
      Expect.that ("sl_2|xH_1 Levi type = A1",
        Cartan.formatName (LieStruct.semisimpleType bdg (#leviSubalg levi6h)) = "A1");
      Expect.that ("sl_2|xH_1 radical is non-abelian nilpotent",
        LieStruct.isNilpotent (#radicalSubalg levi6h) andalso
        not (LieStruct.isAbelian (#radicalSubalg levi6h)));

      Expect.that ("Jordan: x_s + x_n = x", LieAlg.equal (a2, sumBack, xMixed));
      Expect.that ("Jordan: [x_s, x_n] = 0", LieAlg.equal (a2, commSN, LieAlg.zero a2));
      Expect.that ("Jordan: x_s = h0 - h1", LieAlg.equal (a2, xs, hPerp));
      Expect.that ("Jordan: x_n = e_highest", LieAlg.equal (a2, xn, eHighest));
      Expect.that ("Jordan: ad(x_n)^3 = 0",
        Vector.all (Vector.all Q.isZero) adXn3)
    end

  fun testSl2TriplesAndNilpotentOrbits () =
    let
      (* Verify sl2Triple + weightedDynkinDiagram on explicit nilpotent elements *)
      val a2 = LieAlg.simpleByName bdg (qCtx, "A2")
      val bA2 = LieAlg.basis a2
      (* Regular nilpotent e_reg = e0 + e1 in A2 (indices 5, 6) *)
      val eRegA2 = LieAlg.add (a2, Vector.sub (bA2, 5), Vector.sub (bA2, 6))
      val trRegA2 = LieStruct.sl2Triple bdg (a2, eRegA2)
      val wddRegA2 = LieStruct.weightedDynkinDiagram bdg (a2, eRegA2)
      (* Minimal nilpotent e_min = e2 in A2 (index 7) *)
      val eMinA2 = Vector.sub (bA2, 7)
      val trMinA2 = LieStruct.sl2Triple bdg (a2, eMinA2)
      val wddMinA2 = LieStruct.weightedDynkinDiagram bdg (a2, eMinA2)

      (* Verify nilpotentOrbits across A2, B2, G2, A3, D4, F4! *)
      fun verifyOrbits (name : string, expCount : int, expDims : int list option) =
        let
          val l = LieAlg.simpleByName bdg (qCtx, name)
          val d = LieAlg.dim l
          val orbs = LieStruct.nilpotentOrbits bdg l
          val dims = List.map #orbitDim orbs
        in
          expectInt ("nilpotentOrbits(" ^ name ^ ") count", List.length orbs, expCount);
          (case expDims of
             SOME ed => expectIntList ("nilpotentOrbits(" ^ name ^ ") dims", dims, ed)
           | NONE => ());
          List.app (fn orb =>
            let
              val tr = #triple orb
              val wdd = #weightedDynkin orb
              val e = #e tr
              val kerDim = Vector.length (MatCtx.ker qCtx (LieAlg.adjointMatrix (l, e)))
            in
              verifySl2Triple (name ^ " orbit " ^ #balaCarterLabel orb, l, tr);
              expectInt (name ^ " orbitDim = dim - dim Z(e) for " ^ #balaCarterLabel orb,
                #orbitDim orb, d - kerDim);
              Expect.that (name ^ " WDD entries in {0,1,2}",
                Vector.all (fn x => x = 0 orelse x = 1 orelse x = 2) wdd)
            end) orbs
        end

      val a3 = LieAlg.simpleByName bdg (qCtx, "A3")
      val a3Orbs = LieStruct.nilpotentOrbits bdg a3
      val a3Parts = List.map (fn o1 => valOf (#partitionOpt o1)) a3Orbs

      val d4 = LieAlg.simpleByName bdg (qCtx, "D4")
      val d4Orbs = LieStruct.nilpotentOrbits bdg d4
      val d4Parts = List.map (fn o1 => valOf (#partitionOpt o1)) d4Orbs
    in
      verifySl2Triple ("A2 regular e0+e1", a2, trRegA2);
      verifySl2Triple ("A2 minimal e_highest", a2, trMinA2);
      expectIntList ("A2 regular WDD = [2, 2]", Vector.foldr op:: [] wddRegA2, [2, 2]);
      expectIntList ("A2 minimal WDD = [1, 1]", Vector.foldr op:: [] wddMinA2, [1, 1]);

      verifyOrbits ("A2", 3, SOME [0, 4, 6]);
      verifyOrbits ("B2", 4, SOME [0, 4, 6, 8]);
      verifyOrbits ("G2", 5, SOME [0, 6, 8, 10, 12]);
      verifyOrbits ("A3", 5, SOME [0, 6, 8, 10, 12]);
      verifyOrbits ("D4", 12, SOME [0, 10, 12, 12, 12, 16, 18, 20, 20, 20, 22, 24]);
      verifyOrbits ("F4", 16, NONE);

      (* Verify classical Jordan partitions of A3 (all 5 partitions of 4!) *)
      Expect.that ("A3 partitions include [4], [3,1], [2,2], [2,1,1], [1,1,1,1]",
        List.exists (fn p => p = [4]) a3Parts andalso
        List.exists (fn p => p = [3, 1]) a3Parts andalso
        List.exists (fn p => p = [2, 2]) a3Parts andalso
        List.exists (fn p => p = [2, 1, 1]) a3Parts andalso
        List.exists (fn p => p = [1, 1, 1, 1]) a3Parts);

      (* Verify D4 very even partitions [4, 4] and [2, 2, 2, 2] each occur TWICE (I & II)! *)
      expectInt ("D4 partition [4, 4] multiplicity = 2 (very even I & II)",
        List.length (List.filter (fn p => p = [4, 4]) d4Parts), 2);
      expectInt ("D4 partition [2, 2, 2, 2] multiplicity = 2 (very even I & II)",
        List.length (List.filter (fn p => p = [2, 2, 2, 2]) d4Parts), 2);

      (* Non-nilpotent element rejected by sl2Triple *)
      expectMathError ("sl2Triple rejects semisimple h0", E.Domain,
        fn () => LieStruct.sl2Triple bdg (a2, Vector.sub (bA2, 3)))
    end

  (* ---- 3. Uea: PBW associativity, antipode, Casimir, center, Verma quotients ---- *)

  fun verifyUeaAssociativity (name : string, l : Q.t LieAlg.t, idxs : int list) : unit =
    let
      val u = Uea.make bdg l
      val gs = List.map (fn i => Uea.generator (u, i)) idxs
      val g0 = List.nth (gs, 0)
      val g1 = List.nth (gs, 1)
      val g2 = List.nth (gs, 2)
      (* Build mixed degree-2 elements and test (a * b) * c = a * (b * c)! *)
      val a = Uea.add (u, Uea.mul bdg (u, g2, g0), Uea.scale (u, qInt 3, g1))
      val b = Uea.sub (u, Uea.mul bdg (u, g1, g0), g2)
      val c = Uea.add (u, Uea.mul bdg (u, g2, g1), Uea.one u)
      val ab = Uea.mul bdg (u, a, b)
      val lhs = Uea.mul bdg (u, ab, c)
      val bc = Uea.mul bdg (u, b, c)
      val rhs = Uea.mul bdg (u, a, bc)
      (* Antipode anti-homomorphism S(a * b) = S(b) * S(a) and involution S(S(a)) = a *)
      val sab = Uea.antipode (u, ab)
      val sbsa = Uea.mul bdg (u, Uea.antipode (u, b), Uea.antipode (u, a))
      val ssa = Uea.antipode (u, Uea.antipode (u, a))
    in
      Expect.that ("U(" ^ name ^ ") PBW associativity (a*b)*c = a*(b*c)", Uea.equal (u, lhs, rhs));
      Expect.that ("U(" ^ name ^ ") antipode S(a*b) = S(b)*S(a)", Uea.equal (u, sab, sbsa));
      Expect.that ("U(" ^ name ^ ") antipode involution S(S(a)) = a", Uea.equal (u, ssa, a))
    end

  fun verifyCasimir (name : string, l : Q.t LieAlg.t) : unit =
    let
      val u = Uea.make bdg l
      val om = Uea.casimirElement bdg u
      val sOm = Uea.antipode (u, om)
    in
      expectInt ("U(" ^ name ^ ") Casimir filtration degree = 2", Uea.filtrationDegree om, 2);
      Expect.that ("U(" ^ name ^ ") Casimir commutes with EVERY generator (isCentral)",
        Uea.isCentral bdg (u, om));
      Expect.that ("U(" ^ name ^ ") antipode preserves Casimir S(Omega) = Omega",
        Uea.equal (u, sOm, om))
    end

  (* Verify actionMatrices of Verma quotient form an EXACT Lie algebra representation
     [A(g_i), A(g_j)] = A([g_i, g_j]) and Casimir acts as scalar matrix! *)
  fun verifyVermaQuotient (name : string, l : Q.t LieAlg.t, hw : int list, expDim : int, expCasimirOpt : Q.t option) : unit =
    let
      val u = Uea.make bdg l
      val res = Uea.vermaQuotient bdg (u, qVec hw)
      val r = #ring qCtx
      val nG = LieAlg.dim l
      val tbl = LieAlg.structureConstants l
    in
      case res of
        E.Undetermined {reason, ...} =>
          Expect.that ("vermaQuotient(" ^ name ^ ", " ^ showIntList hw ^ ") decided: " ^ reason, false)
      | E.Decided vq =>
          let
            val mDim = #dim vq
            val mats = #actionMatrices vq
            val () = expectInt ("GAP: dim L(" ^ name ^ ", " ^ showIntList hw ^ ")", mDim, expDim)
            val () = expectInt ("vermaQuotient basis length = dim", Vector.length (#basis vq), expDim)
            val () = expectInt ("vermaQuotient actionMatrices count = dim g", Vector.length mats, nG)
            (* Check [A_i, A_j] = sum_k c_{ij}^k A_k for ALL pairs 0 <= i < j < nG! *)
            fun matEq (a, b) =
              let
                fun lp (i, j) =
                  if i >= mDim then true
                  else if j >= mDim then lp (i + 1, 0)
                  else Vector.sub (Vector.sub (a, i), j) = Vector.sub (Vector.sub (b, i), j)
                       andalso lp (i, j + 1)
              in
                lp (0, 0)
              end
            val repOk =
              let
                fun chk (i, j) =
                  if i >= nG then true
                  else if j >= nG then chk (i + 1, i + 2)
                  else
                    let
                      val ai = Vector.sub (mats, i)
                      val aj = Vector.sub (mats, j)
                      val lhs = MatCtx.subMat r (MatCtx.mul r (ai, aj), MatCtx.mul r (aj, ai))
                      val cij = Vector.sub (Vector.sub (tbl, i), j)
                      val rhs =
                        let
                          val zMat = Vector.tabulate (mDim, fn _ => Vector.tabulate (mDim, fn _ => Q.zero))
                          fun lp (k, acc) =
                            if k >= nG then acc
                            else
                              let val c = Vector.sub (cij, k) in
                                if Q.isZero c then lp (k + 1, acc)
                                else
                                  let
                                    val ak = Vector.sub (mats, k)
                                    val sc = Vector.map (Vector.map (fn x => Q.* (c, x))) ak
                                  in
                                    lp (k + 1, MatCtx.add r (acc, sc))
                                  end
                              end
                        in
                          lp (0, zMat)
                        end
                    in
                      matEq (lhs, rhs) andalso chk (i, j + 1)
                    end
              in
                chk (0, 1)
              end
            val () = Expect.that ("vermaQuotient(" ^ name ^ ", " ^ showIntList hw ^ ") exact Lie rep [A_i,A_j]=A_[i,j]", repOk)
          in
            case expCasimirOpt of
              NONE => ()
            | SOME lamC =>
                (* Evaluate Casimir element Omega on representation matrices! *)
                let
                  val om = Uea.casimirElement bdg u
                  val idM = Vector.tabulate (mDim, fn i => Vector.tabulate (mDim, fn j => if i = j then Q.one else Q.zero))
                  val zMat = Vector.tabulate (mDim, fn _ => Vector.tabulate (mDim, fn _ => Q.zero))
                  fun evalMono m =
                    List.foldl (fn ((idx, e), acc) =>
                      let
                        val a = Vector.sub (mats, idx)
                        fun pwr (k, cur) = if k <= 0 then cur else pwr (k - 1, MatCtx.mul r (cur, a))
                      in
                        pwr (e, acc)
                      end) idM m
                  val omMat =
                    List.foldl (fn ((c, m), acc) =>
                      let
                        val mm = evalMono m
                        val sc = Vector.map (Vector.map (fn x => Q.* (c, x))) mm
                      in
                        MatCtx.add r (acc, sc)
                      end) zMat (Uea.toTerms om)
                  val expectedScalar = Vector.map (Vector.map (fn x => Q.* (lamC, x))) idM
                in
                  Expect.that ("vermaQuotient(" ^ name ^ ", " ^ showIntList hw ^ ") Casimir eigenvalue = " ^ Q.toString lamC,
                    matEq (omMat, expectedScalar))
                end
          end
    end

  fun testUea () =
    let
      val sl2 = LieAlg.simpleByName bdg (qCtx, "A1")
      val sl3 = LieAlg.simpleByName bdg (qCtx, "A2")
      val b2 = LieAlg.simpleByName bdg (qCtx, "B2")
      val g2 = LieAlg.simpleByName bdg (qCtx, "G2")
      val h1 = LieAlg.heisenberg (qCtx, 1)

      val uSl2 = Uea.make bdg sl2
      val uH1 = Uea.make bdg h1

      (* Center basis up to degree 2 and 4 in U(sl_2), and degree 2 in U(H_1) *)
      val zSl2_2 = Uea.centerBasisUpToDegree bdg (uSl2, 2)
      val zSl2_4 = Uea.centerBasisUpToDegree bdg (uSl2, 4)
      val zH1_2 = Uea.centerBasisUpToDegree bdg (uH1, 2)

      (* Tight PBW degree budget and weight budget bomb tests *)
      val tightDegBdg : Uea.budget = {
        math = #math bdg,
        maxLieDim = #maxLieDim bdg,
        maxRoots = #maxRoots bdg,
        maxWeylOrder = #maxWeylOrder bdg,
        maxPbwDegree = 3,
        maxWeightDim = 12,
        maxKlLength = #maxKlLength bdg,
        maxKmHeight = #maxKmHeight bdg
      }
      val g0 = Uea.generator (uSl2, 0)
      val uSl3 = Uea.make bdg sl3
      val bigVerma = Uea.vermaQuotient tightDegBdg (uSl3, qVec [3, 3]) (* dim 64 > 12 *)
    in
      (* 1. PBW associativity & antipode in U(sl_2), U(sl_3), U(g_2) *)
      verifyUeaAssociativity ("sl_2", sl2, [0, 1, 2]);
      verifyUeaAssociativity ("sl_3", sl3, [0, 3, 7]);
      verifyUeaAssociativity ("g_2", g2, [0, 6, 13]);

      (* 2. Exact commutator in U(g) matches Lie bracket + API helpers *)
      let
        val f = Uea.generator (uSl2, 0)
        val h = Uea.generator (uSl2, 1)
        val e = Uea.generator (uSl2, 2)
        val commEF = Uea.commutator bdg (uSl2, e, f)
        val fromVec = Uea.fromLieElt (uSl2, Vector.sub (LieAlg.basis sl2, 1))
        val fromT = Uea.fromTerms (uSl2, [(qInt 2, [(0, 1), (2, 1)]), (qInt 3, [(0, 1), (2, 1)])])
        val sc5 = Uea.fromScalar (uSl2, qInt 5)
        val uCtx = Uea.algebraCtx bdg uSl2
      in
        expectInt ("Uea.numGenerators(sl_2) = 3", Uea.numGenerators uSl2, 3);
        Expect.that ("Uea.isZero(zero)", Uea.isZero (uSl2, Uea.zero uSl2));
        Expect.that ("U(sl_2): [e, f] = h", Uea.equal (uSl2, commEF, h));
        Expect.that ("Uea.fromLieElt(h) = generator 1", Uea.equal (uSl2, fromVec, h));
        Expect.that ("Uea.fromTerms combines duplicates",
          Uea.equal (uSl2, fromT, Uea.mul bdg (uSl2, sc5, Uea.mul bdg (uSl2, f, e))));
        Expect.that ("Uea.toString non-empty", String.size (Uea.toString (uSl2, fromT)) > 0);
        Expect.that ("Uea.algebraCtx mul matches",
          Uea.equal (uSl2, #mul uCtx (e, f), Uea.add (uSl2, Uea.mul bdg (uSl2, f, e), h)))
      end;

      (* 3. Quadratic Casimir centrality in sl_2, sl_3, B2, G2 *)
      verifyCasimir ("sl_2", sl2);
      verifyCasimir ("sl_3", sl3);
      verifyCasimir ("B2", b2);
      verifyCasimir ("G2", g2);
      expectMathError ("Casimir rejects degenerate Heisenberg", E.Singular,
        fn () => Uea.casimirElement bdg uH1);

      (* 4. Center basis up to degree *)
      (case zSl2_2 of
         E.Decided bs => (
           expectInt ("Z(U(sl_2)) deg <= 2 has dim 2 (1, Omega)", List.length bs, 2);
           Expect.that ("all Z(U(sl_2)) deg <= 2 elements are central",
             List.all (fn x => Uea.isCentral bdg (uSl2, x)) bs)
         )
       | E.Undetermined _ => Expect.that ("Z(U(sl_2)) deg <= 2 decided", false));

      (case zSl2_4 of
         E.Decided bs => (
           expectInt ("Z(U(sl_2)) deg <= 4 has dim 3 (1, Omega, Omega^2)", List.length bs, 3);
           Expect.that ("all Z(U(sl_2)) deg <= 4 elements are central",
             List.all (fn x => Uea.isCentral bdg (uSl2, x)) bs)
         )
       | E.Undetermined _ => Expect.that ("Z(U(sl_2)) deg <= 4 decided", false));

      (case zH1_2 of
         E.Decided bs => (
           expectInt ("Z(U(H_1)) deg <= 2 has dim 3 (1, z, z^2)", List.length bs, 3);
           Expect.that ("all Z(U(H_1)) deg <= 2 elements are central",
             List.all (fn x => Uea.isCentral bdg (uH1, x)) bs)
         )
       | E.Undetermined _ => Expect.that ("Z(U(H_1)) deg <= 2 decided", false));

      (* 5. Verma quotients (exact GAP-verified dimensions & Casimir eigenvalues!) *)
      verifyVermaQuotient ("A1", sl2, [0], 1, SOME (qInt 0));
      verifyVermaQuotient ("A1", sl2, [1], 2, SOME (qRat (3, 8)));
      verifyVermaQuotient ("A1", sl2, [2], 3, SOME (qInt 1));      (* 3D adjoint rep, Casimir = 1! *)
      verifyVermaQuotient ("A1", sl2, [3], 4, SOME (qRat (15, 8))); (* 4D spin-3/2 rep! *)
      verifyVermaQuotient ("A2", sl3, [1, 0], 3, NONE);
      verifyVermaQuotient ("A2", sl3, [1, 1], 8, SOME (qInt 1));   (* 8D adjoint rep, Casimir = 1! *)
      verifyVermaQuotient ("B2", b2, [1, 0], 5, NONE);             (* 5D vector rep of so_5! *)
      verifyVermaQuotient ("B2", b2, [0, 1], 4, NONE);             (* 4D spin rep of so_5! *)
      verifyVermaQuotient ("G2", g2, [1, 0], 7, NONE);             (* 7D fundamental rep of G2! *)

      (* 6. Budget bomb bounds *)
      expectMathError ("Uea.pow exceeding maxPbwDegree raises Budget", E.Budget,
        fn () => Uea.pow tightDegBdg (uSl2, g0, 4));
      (case bigVerma of
         E.Undetermined {partial, ...} =>
           Expect.that ("vermaQuotient exceeding maxWeightDim returns Undetermined", partial > 12)
       | E.Decided _ => Expect.that ("vermaQuotient(A2,[3,3]) with maxWeightDim=12 must halt Undetermined", false))
    end

  val tests =
    Test.describe "math/lie/p3_m3_lie_alg_uea" [
      Test.it "lie-alg-constructors-classical-matrix-genalg" testConstructorsAndClassical,
      Test.it "lie-alg-subalg-ideal-quotient-derivations" testSubalgIdealQuotientDer,
      Test.it "lie-alg-cartan-type-modular-w-s-h-k" testModularCartanType,
      Test.it "lie-alg-hall-shirshov-fp-lie" testHallAndFpLie,
      Test.it "lie-struct-chevalley-a2-to-f4-cartan-roots" testChevalleyAndStructure,
      Test.it "lie-struct-levi-jordan" testLeviAndJordan,
      Test.it "lie-struct-sl2-triples-nilpotent-orbits" testSl2TriplesAndNilpotentOrbits,
      Test.it "uea-pbw-antipode-casimir-center-verma" testUea
    ]
end

structure LieAlgUeaTestMain =
  Main (struct val name = "math/lie/p3_m3_lie_alg_uea" val tests = LieAlgUeaTest.tests end)
val () = LieAlgUeaTestMain.main ()
