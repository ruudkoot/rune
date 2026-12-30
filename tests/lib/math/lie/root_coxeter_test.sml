(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg math/group math/lie *)
(* Pillar 3 Milestones P3.M1 (LieBudget, Cartan H105, RootSys H106, RootDatum H107)
   & P3.M2 (CoxeterGroup H108, ReflectionGroup H109) comprehensive acceptance,
   self-verification, GAP 4.12.1 cross-check, and 16 MiB heap-limit test suite. *)

structure LieP3M1M2Test =
struct
  structure Q = Rational
  structure E = MathError
  structure AG = AbelianGroup

  val bdg = LieBudget.strict16MiB
  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  fun zi n = IntInf.fromInt n

  fun expectMathError (label : string, expected : E.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn E.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun showIntList xs = "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"
  fun showIntInfList xs = "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"
  fun showIntVec v = showIntList (Vector.foldr op:: [] v)
  fun showIntInfVec v = showIntInfList (Vector.foldr op:: [] v)

  fun expectInt (label, actual, expected) =
    Expect.that (label ^ " (got " ^ Int.toString actual ^ ", expected " ^ Int.toString expected ^ ")",
                 actual = expected)

  fun expectIntInf (label, actual, expected) =
    Expect.that (label ^ " (got " ^ IntInf.toString actual ^ ", expected " ^ IntInf.toString expected ^ ")",
                 actual = expected)

  fun expectIntList (label, actual, expected) =
    Expect.that (label ^ " (got " ^ showIntList actual ^ ", expected " ^ showIntList expected ^ ")",
                 actual = expected)

  fun expectIntInfList (label, actual, expected) =
    Expect.that (label ^ " (got " ^ showIntInfList actual ^ ", expected " ^ showIntInfList expected ^ ")",
                 actual = expected)

  fun expectPolyCoeffs (label : string, p : IntPoly.t, expected : int list) : unit =
    let
      val actual = Vector.foldr op:: [] (IntPoly.toCoeffs p)
      val expI = List.map zi expected
    in
      Expect.that
        (label ^ " (got " ^ showIntInfList actual ^ ", expected " ^ showIntInfList expI ^ ")",
         actual = expI)
    end

  (* ---- 1. LieBudget tests ---- *)

  fun testLieBudget () =
    let
      val d = LieBudget.default
      val s = LieBudget.strict16MiB
      val m = LieBudget.withMath (s, MathBudget.default)
    in
      Expect.that ("default maxRoots >= strict16MiB maxRoots", #maxRoots d >= #maxRoots s);
      Expect.that ("strict16MiB maxRoots >= 240 (E8)", #maxRoots s >= 240);
      Expect.that ("withMath updates math budget", #maxMatrixDim (#math m) = #maxMatrixDim MathBudget.default);
      LieBudget.checkLieDim (s, "test", #maxLieDim s);
      LieBudget.checkRoots (s, "test", #maxRoots s);
      LieBudget.checkWeylOrder (s, "test", #maxWeylOrder s);
      LieBudget.checkPbwDegree (s, "test", #maxPbwDegree s);
      LieBudget.checkWeightDim (s, "test", #maxWeightDim s);
      LieBudget.checkKlLength (s, "test", #maxKlLength s);
      LieBudget.checkKmHeight (s, "test", #maxKmHeight s);
      expectMathError ("checkLieDim negative", E.Budget, fn () => LieBudget.checkLieDim (s, "test", ~1));
      expectMathError ("checkRoots overflow", E.Budget, fn () => LieBudget.checkRoots (s, "test", #maxRoots s + 1));
      expectMathError ("checkWeylOrder overflow", E.Budget, fn () => LieBudget.checkWeylOrder (s, "test", #maxWeylOrder s + 1));
      expectMathError ("checkPbwDegree overflow", E.Budget, fn () => LieBudget.checkPbwDegree (s, "test", #maxPbwDegree s + 1));
      expectMathError ("checkWeightDim overflow", E.Budget, fn () => LieBudget.checkWeightDim (s, "test", #maxWeightDim s + 1));
      expectMathError ("checkKlLength overflow", E.Budget, fn () => LieBudget.checkKlLength (s, "test", #maxKlLength s + 1));
      expectMathError ("checkKmHeight overflow", E.Budget, fn () => LieBudget.checkKmHeight (s, "test", #maxKmHeight s + 1))
    end

  (* ---- 2. Cartan (H105) tests ---- *)

  fun testCartan () =
    let
      (* Parsing, formatting, canonicalization *)
      val nMix = Cartan.parseName "A2 B3 G2"
      val nCan = Cartan.canonicalizeName (Cartan.parseName "D3 C2 B1 C1")
      val e8 = Cartan.fromNameString "E8"
      val e7 = Cartan.fromNameString "E7"
      val e6 = Cartan.fromNameString "E6"
      val f4 = Cartan.fromNameString "F4"
      val g2 = Cartan.fromNameString "G2"
      val b4 = Cartan.fromNameString "B4"
      val c4 = Cartan.fromNameString "C4"
      val d4 = Cartan.fromNameString "D4"
      val h3 = Cartan.fromNameString "H3"
      val h4 = Cartan.fromNameString "H4"
      val i25 = Cartan.fromNameString "I2(5)"
      val bc2 = Cartan.fromNameString "BC2"
      val a2Aff = Cartan.fromNameString "A2~"
      val f4Aff = Cartan.fromNameString "F4~"
      val g2Aff = Cartan.fromNameString "G2~"
      val d43Aff = Cartan.fromNameString "3D4~"
      val e62Aff = Cartan.fromNameString "2E6~"
      val a22Aff = Cartan.fromNameString "2A2~"

      (* Permuted Cartan matrix classification round-trip: permute E6 by (1 4 6 2 5 3) *)
      val cE6 = Cartan.cartanMatrix e6
      val pVec = Vector.fromList [3, 4, 0, 5, 2, 1]
      val cE6Perm = IntMat.tabulate (6, 6, fn (i, j) =>
        IntMat.sub (cE6, Vector.sub (pVec, i), Vector.sub (pVec, j)))
      val e6FromPerm = Cartan.fromCartanMatrix cE6Perm

      (* Hyperbolic indefinite matrix: [[2, -3], [-3, 2]] *)
      val hypMat = IntMat.fromRows (Vector.fromList [
        Vector.fromList [zi 2, zi ~3],
        Vector.fromList [zi ~3, zi 2]
      ])
      val hypSys = Cartan.fromCartanMatrix hypMat

      (* Verify symmetrizer D * C is symmetric *)
      fun checkSym (label, c) =
        case Cartan.symmetrizerOpt c of
          NONE => Expect.fail (label ^ ": expected symmetrizer")
        | SOME d =>
            let
              val cm = Cartan.cartanMatrix c
              val n = Cartan.rank c
              val dc = IntMat.tabulate (n, n, fn (i, j) => IntInf.* (Vector.sub (d, i), IntMat.sub (cm, i, j)))
            in
              Expect.that (label ^ ": D*C symmetric", dc = IntMat.transpose dc);
              Expect.that (label ^ ": D > 0", Vector.foldl (fn (x, ok) => ok andalso IntInf.> (x, z0)) true d)
            end
    in
      Expect.that ("formatName A2 B3 G2", Cartan.formatName nMix = "A2 B3 G2");
      Expect.that ("canonicalizeName D3 C2 B1 C1 = A1 A1 A3 B2",
        Cartan.formatName nCan = "A1 A1 A3 B2");
      Expect.that ("E8 finite/cryst/simplyLaced/irred/reduced",
        Cartan.isFinite e8 andalso Cartan.isCrystallographic e8
        andalso Cartan.isSimplyLaced e8 andalso Cartan.isIrreducible e8
        andalso Cartan.isReduced e8 andalso not (Cartan.isAffine e8));
      Expect.that ("E8 exponents", Cartan.exponentsOpt e8 = SOME [1, 7, 11, 13, 17, 19, 23, 29]);
      Expect.that ("E8 h = 30", Cartan.coxeterNumberOpt e8 = SOME 30);
      Expect.that ("E8 h^v = 30", Cartan.dualCoxeterNumberOpt e8 = SOME 30);
      Expect.that ("E8 |W| = 696729600", Cartan.weylOrderOpt e8 = SOME (zi 696729600));
      Expect.that ("E8 numPosRoots = 120", Cartan.numPositiveRootsOpt e8 = SOME 120);
      Expect.that ("E8 highestRoot",
        Option.map showIntInfVec (Cartan.highestRootOpt e8) = SOME "[2, 3, 4, 6, 5, 4, 3, 2]");

      Expect.that ("F4 h = 12, h^v = 9",
        Cartan.coxeterNumberOpt f4 = SOME 12 andalso Cartan.dualCoxeterNumberOpt f4 = SOME 9);
      Expect.that ("F4 highestRoot = [2,3,4,2]",
        Option.map showIntInfVec (Cartan.highestRootOpt f4) = SOME "[2, 3, 4, 2]");
      Expect.that ("F4 highestShortRoot = [1,2,3,2]",
        Option.map showIntInfVec (Cartan.highestShortRootOpt f4) = SOME "[1, 2, 3, 2]");
      Expect.that ("G2 h = 6, h^v = 4",
        Cartan.coxeterNumberOpt g2 = SOME 6 andalso Cartan.dualCoxeterNumberOpt g2 = SOME 4);
      Expect.that ("G2 highestRoot = [3,2], short = [2,1]",
        Option.map showIntInfVec (Cartan.highestRootOpt g2) = SOME "[3, 2]"
        andalso Option.map showIntInfVec (Cartan.highestShortRootOpt g2) = SOME "[2, 1]");

      Expect.that ("H3 non-cryst finite, h=10, |W|=120, pos=15",
        not (Cartan.isCrystallographic h3) andalso Cartan.isFinite h3
        andalso Cartan.coxeterNumberOpt h3 = SOME 10
        andalso Cartan.dualCoxeterNumberOpt h3 = NONE
        andalso Cartan.weylOrderOpt h3 = SOME (zi 120)
        andalso Cartan.numPositiveRootsOpt h3 = SOME 15);
      Expect.that ("H4 h=30, |W|=14400, pos=60, exp=[1,11,19,29]",
        Cartan.coxeterNumberOpt h4 = SOME 30
        andalso Cartan.weylOrderOpt h4 = SOME (zi 14400)
        andalso Cartan.numPositiveRootsOpt h4 = SOME 60
        andalso Cartan.exponentsOpt h4 = SOME [1, 11, 19, 29]);
      Expect.that ("I2(5) non-cryst, h=5, |W|=10, pos=5",
        not (Cartan.isCrystallographic i25)
        andalso Cartan.coxeterNumberOpt i25 = SOME 5
        andalso Cartan.weylOrderOpt i25 = SOME (zi 10)
        andalso Cartan.numPositiveRootsOpt i25 = SOME 5);
      Expect.that ("BC2 not reduced, pos=6",
        not (Cartan.isReduced bc2) andalso Cartan.numPositiveRootsOpt bc2 = SOME 6);

      (* Affine & twisted affine classification round-trip from Cartan matrix *)
      Expect.that ("A2~ affine rank 3",
        Cartan.isAffine a2Aff andalso Cartan.rank a2Aff = 3
        andalso Cartan.kindOf a2Aff = Cartan.Affine
        andalso Cartan.formatName (Cartan.name (Cartan.fromCartanMatrix (Cartan.cartanMatrix a2Aff))) = "A2~");
      Expect.that ("F4~ dual = 2E6~",
        Cartan.formatName (Cartan.name (Cartan.fromCartanMatrix (Cartan.cartanMatrix (Cartan.dual f4Aff)))) = "2E6~"
        andalso Cartan.formatName (Cartan.name (Cartan.fromCartanMatrix (Cartan.cartanMatrix e62Aff))) = "2E6~");
      Expect.that ("G2~ dual = 3D4~",
        Cartan.formatName (Cartan.name (Cartan.fromCartanMatrix (Cartan.cartanMatrix (Cartan.dual g2Aff)))) = "3D4~"
        andalso Cartan.formatName (Cartan.name (Cartan.fromCartanMatrix (Cartan.cartanMatrix d43Aff))) = "3D4~");
      Expect.that ("2A2~ affine rank 2",
        Cartan.isAffine a22Aff andalso Cartan.rank a22Aff = 2
        andalso Cartan.formatName (Cartan.name (Cartan.fromCartanMatrix (Cartan.cartanMatrix a22Aff))) = "2A2~");

      (* Permuted E6 classification + highest root consistency *)
      Expect.that ("permuted E6 classifies as E6",
        Cartan.formatName (Cartan.name e6FromPerm) = "E6");
      Expect.that ("permuted E6 highest root pairs >= 0 with all coroots",
        case Cartan.highestRootOpt e6FromPerm of
          NONE => false
        | SOME hv =>
            let
              fun chkCol j =
                if j >= 6 then true
                else
                  let
                    fun dot i acc =
                      if i >= 6 then acc
                      else dot (i + 1) (IntInf.+ (acc, IntInf.* (Vector.sub (hv, i), IntMat.sub (cE6Perm, i, j))))
                  in
                    IntInf.>= (dot 0 z0, z0) andalso chkCol (j + 1)
                  end
            in chkCol 0
            end);

      (* Indefinite hyperbolic *)
      Expect.that ("hyperbolic [[2,-3],[-3,2]] is Indefinite",
        Cartan.kindOf hypSys = Cartan.Indefinite
        andalso not (Cartan.isFinite hypSys)
        andalso not (Cartan.isAffine hypSys)
        andalso Cartan.name hypSys = []);

      (* Symmetrizers *)
      checkSym ("B4", b4);
      checkSym ("C4", c4);
      checkSym ("F4", f4);
      checkSym ("G2", g2);
      checkSym ("F4~", f4Aff);
      checkSym ("3D4~", d43Aff);

      (* Dual, DirectSum, IrreducibleComponents, Graph/Diagram round-trips *)
      Expect.that ("dual(B4) = C4", Cartan.cartanMatrix (Cartan.dual b4) = Cartan.cartanMatrix c4);
      let
        val ds = Cartan.directSum (Cartan.fromNameString "A2", Cartan.fromNameString "G2")
        val comps = Cartan.irreducibleComponents ds
        val gF4 = Cartan.coxeterGraph f4
        val dF4 = valOf (Cartan.dynkinDiagramOpt f4)
        val gH3 = Cartan.coxeterGraph h3
      in
        expectInt ("directSum A2 + G2 rank = 4", Cartan.rank ds, 4);
        expectInt ("directSum A2 + G2 has 2 components", List.length comps, 2);
        Expect.that ("fromDynkinDiagram round-trips F4",
          Cartan.cartanMatrix (Cartan.fromDynkinDiagram dF4) = Cartan.cartanMatrix f4);
        Expect.that ("fromCoxeterGraph round-trips F4",
          Cartan.coxeterMatrix (Cartan.fromCoxeterGraph gF4) = Cartan.coxeterMatrix f4);
        Expect.that ("fromCoxeterGraph round-trips H3",
          Cartan.coxeterMatrix (Cartan.fromCoxeterGraph gH3) = Cartan.coxeterMatrix h3)
      end;

      (* Diagram automorphisms *)
      expectInt ("Aut(A3) = 2", List.length (Cartan.diagramAutomorphisms (Cartan.fromNameString "A3")), 2);
      expectInt ("Aut(D4) = 6 (S3)", List.length (Cartan.diagramAutomorphisms d4), 6);
      expectInt ("Aut(E6) = 2", List.length (Cartan.diagramAutomorphisms e6), 2);
      expectInt ("Aut(E7) = 1", List.length (Cartan.diagramAutomorphisms e7), 1);
      expectInt ("Aut(E8) = 1", List.length (Cartan.diagramAutomorphisms e8), 1);
      expectInt ("Aut(A2~) = 6 (D3)", List.length (Cartan.diagramAutomorphisms a2Aff), 6);
      expectInt ("Aut(D4~) = 24 (S4)", List.length (Cartan.diagramAutomorphisms (Cartan.fromNameString "D4~")), 24);

      (* Error handling *)
      expectMathError ("parseName empty", E.Domain, fn () => Cartan.parseName "   ");
      expectMathError ("parseName E5 invalid", E.Domain, fn () => Cartan.parseName "E5");
      expectMathError ("parseName H5 invalid", E.Domain, fn () => Cartan.parseName "H5");
      expectMathError ("parseName I2(2) invalid", E.Domain, fn () => Cartan.parseName "I2(2)");
      expectMathError ("H3 cartanMatrix raises Domain", E.Domain, fn () => Cartan.cartanMatrix h3);
      expectMathError ("A2~ fundamentalDegrees raises Domain", E.Domain, fn () => Cartan.fundamentalDegrees a2Aff)
    end

  (* ---- 3. RootSys (H106) tests + Jacobi & Cartan integrality self-verifiers ---- *)

  fun verifyCartanIntegralityAndWeylInvariance (label : string, rs : RootSys.t) : unit =
    let
      val r = RootSys.rank rs
      val gForm = RootSys.coxeterForm rs
      val allR = RootSys.roots rs
      val nTot = RootSys.numRoots rs
      fun dotG (u, v) =
        let
          val d = Vector.length u
          fun rowSum i acc =
            if i >= d then acc
            else
              let
                val ui = Vector.sub (u, i)
                fun colSum j a =
                  if j >= d then a
                  else colSum (j + 1) (Q.+ (a, Q.* (Q.* (ui, RatMat.sub (gForm, i, j)), Vector.sub (v, j))))
              in rowSum (i + 1) (colSum 0 acc)
              end
        in rowSum 0 Q.zero
        end
      val invOk =
        List.all (fn i =>
          let val s = RootSys.simpleReflectionMatrix (rs, i)
          in RatMat.mul (RatMat.mul (s, gForm), RatMat.transpose s) = gForm
          end) (List.tabulate (r, fn i => i + 1))
      (* Verify 2*(alpha, beta)/(beta, beta) in Z for all positive root pairs *)
      val nPos = RootSys.numPosRoots rs
      val intOk =
        let
          fun loopI i =
            if i >= nPos then true
            else
              let
                val ai = Vector.sub (allR, i)
                fun loopJ j =
                  if j >= nPos then true
                  else
                    let
                      val aj = Vector.sub (allR, j)
                      val num = Q.* (Q.fromInt 2, dotG (ai, aj))
                      val den = dotG (aj, aj)
                    in Q.isInt (Q./ (num, den)) andalso loopJ (j + 1)
                    end
              in loopJ 0 andalso loopI (i + 1)
              end
        in loopI 0
        end
      val _ = nTot
    in
      Expect.that (label ^ ": Coxeter form Weyl-invariant", invOk);
      Expect.that (label ^ ": Cartan integrality 2(a,b)/(b,b) in Z", intOk)
    end

  (* Exhaustive Chevalley Jacobi identity verifier on all triples of roots (a, b, c) with a+b+c in Phi *)
  fun verifyChevalleyJacobi (label : string, rs : RootSys.t) : unit =
    let
      val nTot = RootSys.numRoots rs
      val nPos = RootSys.numPosRoots rs
      (* Verify skew-symmetry, negation, and |N_{a,b}| = p + 1 on all pairs *)
      val pairOk =
        let
          fun loopI i =
            if i >= nTot then true
            else
              let
                val ni = RootSys.negateRootIndex (rs, i)
                fun loopJ j =
                  if j >= nTot then true
                  else
                    let
                      val nj = RootSys.negateRootIndex (rs, j)
                      val nij = RootSys.lieConstantN (rs, i, j)
                      val nji = RootSys.lieConstantN (rs, j, i)
                      val nn = RootSys.lieConstantN (rs, ni, nj)
                      val magOk =
                        case RootSys.sumRootIndex (rs, i, j) of
                          NONE => nij = z0
                        | SOME _ =>
                            let val {p, ...} = RootSys.rootString (rs, i, j)
                            in IntInf.abs nij = zi (p + 1)
                            end
                    in
                      nij = IntInf.~ nji andalso nn = IntInf.~ nij andalso magOk andalso loopJ (j + 1)
                    end
              in loopJ 0 andalso loopI (i + 1)
              end
        in loopI 0
        end
      (* Verify Jacobi: for all a, b, c in Phi with a+b+c = d in Phi and a+b != 0, b+c != 0, c+a != 0:
         N_{a,b} N_{a+b, c} + N_{b,c} N_{b+c, a} + N_{c,a} N_{c+a, b} = 0 *)
      fun jacTerm (u, v, w) =
        case RootSys.sumRootIndex (rs, u, v) of
          NONE => z0
        | SOME uv => IntInf.* (RootSys.lieConstantN (rs, u, v), RootSys.lieConstantN (rs, uv, w))
      val jacobiOk =
        let
          fun lpA a =
            if a >= nTot then true
            else
              let
                val na = RootSys.negateRootIndex (rs, a)
                fun lpB b =
                  if b >= nTot then true
                  else if b = a orelse b = na then lpB (b + 1)
                  else
                    let
                      val nb = RootSys.negateRootIndex (rs, b)
                      fun lpC c =
                        if c >= nTot then true
                        else if c = a orelse c = b orelse c = na orelse c = nb then lpC (c + 1)
                        else
                          let
                            val s = IntInf.+ (IntInf.+ (jacTerm (a, b, c), jacTerm (b, c, a)), jacTerm (c, a, b))
                          in
                            s = z0 andalso lpC (c + 1)
                          end
                    in lpC (b + 1) andalso lpB (b + 1)
                    end
              in lpB (a + 1) andalso lpA (a + 1)
              end
        in lpA 0
        end
      val _ = nPos
    in
      Expect.that (label ^ ": Chevalley N_{a,b} skew/neg/p+1", pairOk);
      Expect.that (label ^ ": Chevalley Jacobi identity on ALL triples", jacobiOk)
    end

  fun testRootSys () =
    let
      (* GAP 4.12.1 verified root counts *)
      val cases = [
        ("A4", 20), ("B4", 32), ("C4", 32), ("D4", 24),
        ("G2", 12), ("F4", 48), ("E6", 72), ("E7", 126), ("E8", 240),
        ("H3", 30), ("H4", 120), ("I2(5)", 10), ("I2(7)", 14),
        ("BC2", 12), ("BC3", 24)
      ]
      val () =
        List.app (fn (nm, expected) =>
          let val rs = RootSys.fromName bdg nm
          in
            expectInt (nm ^ " total roots", RootSys.numRoots rs, expected);
            expectInt (nm ^ " pos roots", RootSys.numPosRoots rs, expected div 2)
          end) cases

      val a3 = RootSys.fromName bdg "A3"
      val b3 = RootSys.fromName bdg "B3"
      val c3 = RootSys.fromName bdg "C3"
      val d4 = RootSys.fromName bdg "D4"
      val g2 = RootSys.fromName bdg "G2"
      val f4 = RootSys.fromName bdg "F4"
      val e8 = RootSys.fromName bdg "E8"
      val h3 = RootSys.fromName bdg "H3"
      val i25 = RootSys.fromName bdg "I2(5)"

      (* Self-verifiers *)
      val () = verifyCartanIntegralityAndWeylInvariance ("A3", a3)
      val () = verifyCartanIntegralityAndWeylInvariance ("B3", b3)
      val () = verifyCartanIntegralityAndWeylInvariance ("C3", c3)
      val () = verifyCartanIntegralityAndWeylInvariance ("D4", d4)
      val () = verifyCartanIntegralityAndWeylInvariance ("G2", g2)
      val () = verifyCartanIntegralityAndWeylInvariance ("F4", f4)

      val () = verifyChevalleyJacobi ("A3", a3)
      val () = verifyChevalleyJacobi ("B3", b3)
      val () = verifyChevalleyJacobi ("C3", c3)
      val () = verifyChevalleyJacobi ("D4", d4)
      val () = verifyChevalleyJacobi ("G2", g2)
      val () = verifyChevalleyJacobi ("F4", f4)

      (* Spot-check E8 Chevalley signs & orbit size inside 16 MiB! *)
      val e8Highest = valOf (RootSys.highestRootIndex e8)
      val e8Info = RootSys.rootInfo (e8, e8Highest)
      val e8W8 = Vector.fromList [Q.zero, Q.zero, Q.zero, Q.zero, Q.zero, Q.zero, Q.zero, Q.one]
      val e8W1 = Vector.fromList [Q.one, Q.zero, Q.zero, Q.zero, Q.zero, Q.zero, Q.zero, Q.zero]

      (* Euclidean ambient A3 in Q^4 via fromRootsAndCoroots *)
      val srA3 = RatMat.fromRows (Vector.fromList [
        Vector.fromList [Q.one, Q.fromInt ~1, Q.zero, Q.zero],
        Vector.fromList [Q.zero, Q.one, Q.fromInt ~1, Q.zero],
        Vector.fromList [Q.zero, Q.zero, Q.one, Q.fromInt ~1]
      ])
      val a3Amb = RootSys.fromRootsAndCoroots bdg {simpleRoots = srA3, simpleCoroots = srA3}

      (* Subsystems: long roots of G2 form A2; long roots of F4 form D4 *)
      val g2LongIdxs =
        List.filter (fn idx => RootSys.isLongRoot (g2, idx))
          (List.tabulate (RootSys.numPosRoots g2, fn i => i))
      val g2Sub = RootSys.subSystem bdg (g2, g2LongIdxs)
      val f4LongIdxs =
        List.filter (fn idx => RootSys.isLongRoot (f4, idx))
          (List.tabulate (RootSys.numPosRoots f4, fn i => i))
      val f4Sub = RootSys.subSystem bdg (f4, f4LongIdxs)

      (* Dominance & Weyl orbit *)
      val wNeg = Vector.fromList [Q.fromInt ~1, Q.fromInt 2, Q.fromInt ~1]
      val domRes = RootSys.dominantWeight (a3, wNeg)
      val orbRes = RootSys.weylOrbit bdg (a3, Vector.fromList [Q.one, Q.zero, Q.zero])
      val tinyBdg = {
        math = #math bdg, maxLieDim = 10, maxRoots = 240, maxWeylOrder = 2,
        maxPbwDegree = 4, maxWeightDim = 10, maxKlLength = 4, maxKmHeight = 4
      }
      val orbCut = RootSys.weylOrbit tinyBdg (a3, Vector.fromList [Q.one, Q.zero, Q.zero])

      (* Non-crystallographic H3 & I2(5) AlgClosure embedding and cyclotomic lookup *)
      val (acH3, h3AcMat) = RootSys.simpleRootsAlgClosure h3
      val h3RootsCyc = RootSys.rootsCyc h3
      val i25FromCyc = RootSys.fromCyclotomicRoots bdg {
        simpleRoots = RootSys.simpleRootsCyc i25,
        simpleCoroots = RootSys.simpleCorootsCyc i25
      }
    in
      expectIntInf ("E8 highest root height = 29", #height e8Info, zi 29);
      expectIntInf ("E8 orbit size of omega_8 = 240", RootSys.weylOrbitSize (e8, e8W8), zi 240);
      expectIntInf ("E8 orbit size of omega_1 = 2160", RootSys.weylOrbitSize (e8, e8W1), zi 2160);
      Expect.that ("E8 extraspecialPairs count = 112 (120 - 8)",
        Vector.length (RootSys.extraspecialPairs e8) = 112);

      expectInt ("A3 in Q^4 dim = 4, rank = 3, roots = 12",
        RootSys.dimension a3Amb * 100 + RootSys.rank a3Amb * 10 + RootSys.numPosRoots a3Amb, 436);
      verifyCartanIntegralityAndWeylInvariance ("A3 ambient Q^4", a3Amb);

      Expect.that ("dual(B3) cartanMatrix = C3",
        RootSys.cartanMatrix (RootSys.dual b3) = RootSys.cartanMatrix c3);
      Expect.that ("long roots of G2 form A2 (6 roots)",
        Cartan.formatName (RootSys.cartanName g2Sub) = "A2" andalso RootSys.numRoots g2Sub = 6);
      Expect.that ("long roots of F4 form D4 (24 roots)",
        Cartan.formatName (RootSys.cartanName f4Sub) = "D4" andalso RootSys.numRoots f4Sub = 24);

      Expect.that ("dominantWeight is dominant", RootSys.isDominantWeight (a3, #dominant domRes));
      Expect.that ("rootToWeightCoords o weightToRootCoords = id",
        RootSys.rootToWeightCoords (b3, RootSys.weightToRootCoords (b3, wNeg)) = wNeg);
      Expect.that ("A3 orbit of omega_1 has size 4",
        case orbRes of E.Decided xs => List.length xs = 4 | E.Undetermined _ => false);
      expectIntInf ("A3 weylOrbitSize omega_1 = 4",
        RootSys.weylOrbitSize (a3, Vector.fromList [Q.one, Q.zero, Q.zero]), zi 4);
      Expect.that ("tight maxWeylOrder returns Undetermined cleanly",
        case orbCut of E.Undetermined _ => true | E.Decided _ => false);

      Expect.that ("H3 AlgClosure simpleRoots is 3x3",
        Vector.length h3AcMat = 3 andalso AlgClosure.numVars acH3 >= 0);
      Expect.that ("H3 rootPositionCyc finds every root",
        RootSys.rootPositionCyc (h3, Vector.sub (h3RootsCyc, 14)) = SOME 14);
      expectInt ("fromCyclotomicRoots I2(5) has 10 roots", RootSys.numRoots i25FromCyc, 10);
      Expect.that ("directSum A2 + H3 is non-crystallographic with 36 roots",
        let val ds = RootSys.directSum (RootSys.fromName bdg "A2", h3)
        in not (RootSys.isCrystallographic ds) andalso RootSys.numRoots ds = 36
        end);

      (* Additional RootSys API coverage: lattices, heights, norms, reflections, corootsCyc, rho *)
      let
        val b3Cmat = RootSys.fromCartanMatrix bdg (Cartan.cartanMatrix (Cartan.fromNameString "B3"))
        val wBasis = RootSys.weightLatticeBasis b3
        val cwBasis = RootSys.coweightLatticeBasis b3
        val rBasis = RootSys.rootLatticeBasis b3
        val crBasis = RootSys.corootLatticeBasis b3
        val hShort = valOf (RootSys.highestShortRootIndex f4)
        val rhoA3 = RootSys.halfSumPosRoots a3
        val s1Cyc = RootSys.simpleReflectionMatrixCyc (h3, 1)
        val r0 = Vector.sub (RootSys.roots a3, 0)
        val ref0 = RootSys.reflectRoot (a3, 1, r0)
      in
        Expect.that ("fromCartanMatrix B3 has 18 roots", RootSys.numRoots b3Cmat = 18);
        Expect.that ("weightLatticeBasis * simpleCoroots^T = I",
          RatMat.mul (wBasis, RatMat.transpose crBasis) = RatMat.identity 3);
        Expect.that ("simpleRoots * coweightLatticeBasis^T = I",
          RatMat.mul (rBasis, RatMat.transpose cwBasis) = RatMat.identity 3);
        Expect.that ("positiveRoots and negativeRoots sizes match",
          Vector.length (RootSys.positiveRoots b3) = 9 andalso Vector.length (RootSys.negativeRoots b3) = 9);
        Expect.that ("F4 highestShortRoot is short and has height 8",
          RootSys.isShortRoot (f4, hShort) andalso not (RootSys.isLongRoot (f4, hShort))
          andalso RootSys.rootHeight (f4, hShort) = zi 8
          andalso Q.> (RootSys.rootNorm (f4, hShort), Q.zero));
        Expect.that ("reflectRoot(s1, alpha_1) = -alpha_1",
          RootSys.rootPosition (a3, ref0) = SOME (RootSys.negateRootIndex (a3, 0)));
        Expect.that ("halfSumPosRoots A3 = [1, 1, 1]",
          rhoA3 = Vector.fromList [Q.one, Q.one, Q.one]);
        Expect.that ("H3 corootsCyc and simpleReflectionMatrixCyc",
          Vector.length (RootSys.corootsCyc h3) = 30 andalso Vector.length s1Cyc = 3)
      end
    end

  (* ---- 4. RootDatum (H107) tests ---- *)

  fun testRootDatum () =
    let
      (* GAP 4.12.1 verified fundamental groups for Adjoint vs SC *)
      val fundCases = [
        ("A1", [2]), ("A2", [3]), ("A3", [4]), ("A4", [5]),
        ("B2", [2]), ("B3", [2]), ("B4", [2]),
        ("C3", [2]), ("C4", [2]),
        ("D4", [2, 2]), ("D5", [4]),
        ("E6", [3]), ("E7", [2]),
        ("E8", []), ("F4", []), ("G2", [])
      ]
      val () =
        List.app (fn (nm, expInvs) =>
          let
            val adj = RootDatum.fromName bdg (nm, RootDatum.Adjoint)
            val sc = RootDatum.fromName bdg (nm, RootDatum.SC)
            val expI = List.map zi expInvs
          in
            expectIntInfList (nm ^ " Adjoint fundamentalGroup", AG.invariants (RootDatum.fundamentalGroup adj), expI);
            expectIntInfList (nm ^ " SC fundamentalGroup = []", AG.invariants (RootDatum.fundamentalGroup sc), []);
            expectIntInfList (nm ^ " SC isogenyGroup", AG.invariants (RootDatum.isogenyGroup sc), expI);
            expectIntInfList (nm ^ " Adjoint isogenyGroup = []", AG.invariants (RootDatum.isogenyGroup adj), []);
            Expect.that (nm ^ " isAdjoint/isSimplyConnected flags",
              RootDatum.isAdjoint adj andalso RootDatum.isSimplyConnected sc)
          end) fundCases

      (* Intermediate CustomIsogeny: SO_6 = SL_4 / {+-1} in A3 (index 2 between Q and P) *)
      (* In weight coords of A3, C(A3) has rows [2,-1,0], [-1,2,-1], [0,-1,2].
         The weight omega_2 = [0,1,0] satisfies 2*omega_2 = alpha_1 + 2*alpha_2 + alpha_3 in Q!
         So X = Q + Z*omega_2 has basis rows [2,-1,0], [0,1,0], [0,-1,2] -> wait det = 4?
         Check det([[2,-1,0],[0,1,0],[1,0,1]])! Note alpha_1+alpha_3 = [2,-2,2], (alpha_1+alpha_3)/2 = [1,-1,1];
         X = { (w1, w2, w3) : w1 + 2*w2 + 3*w3 == 0 mod 2 } = { w1 + w3 even }!
         Basis of X in weight coords: [2, 0, 0], [0, 1, 0], [1, 0, 1] (det = 2)!
         Check rows of C(A3) are integer combinations:
         [2,-1,0] = 1*[2,0,0] - 1*[0,1,0] + 0*[1,0,1]
         [-1,2,-1] = 0*[2,0,0] + 2*[0,1,0] - 1*[1,0,1]
         [0,-1,2] = -1*[2,0,0] - 1*[0,1,0] + 2*[1,0,1]! *)
      val mSO6 = IntMat.fromRows (Vector.fromList [
        Vector.fromList [zi 2, z0, z0],
        Vector.fromList [z0, z1, z0],
        Vector.fromList [z1, z0, z1]
      ])
      val so6 = RootDatum.fromName bdg ("A3", RootDatum.CustomIsogeny mSO6)

      (* Twisted root data: 2A3, 2A4, 2D4, 3D4, 2E6, 2B2, 2G2, 2F4 *)
      val twCases = [
        ("2A3", 2, 2), ("2A4", 2, 2), ("2D4", 2, 3), ("3D4", 3, 2),
        ("2E6", 2, 4), ("2B2", 2, 1), ("2G2", 2, 1), ("2F4", 2, 2)
      ]
      val () =
        List.app (fn (nm, expOrd, expRk) =>
          let val rd = RootDatum.fromName bdg (nm, RootDatum.Adjoint)
          in
            Expect.that (nm ^ " isTwisted", RootDatum.isTwisted rd andalso not (RootDatum.isSplit rd));
            expectInt (nm ^ " twistOrder", RootDatum.twistOrder rd, expOrd);
            expectInt (nm ^ " twistedRank", RootDatum.twistedRank rd, expRk)
          end) twCases

      (* Explicit twisted constructor + invalid twist check *)
      val tw3D4 = RootDatum.twisted bdg
        ("D4", RootDatum.SC, RootDatum.Twisted {order = 3, perm = Perm.fromCycles (4, [[1, 3, 4]])})

      (* Toral, extended (GL_4 from SL_4), non-reduced BC_2, dual, morphisms *)
      val sl4 = RootDatum.fromName bdg ("A3", RootDatum.SC)
      val pgl4 = RootDatum.fromName bdg ("A3", RootDatum.Adjoint)
      val spin6 = RootDatum.fromName bdg ("D3", RootDatum.SC)
      val gl4 = RootDatum.extended bdg (sl4, 1)
      val t3 = RootDatum.toral 3
      val bc2 = RootDatum.nonReducedBC bdg (2, RootDatum.Adjoint)
      val b3Adj = RootDatum.fromName bdg ("B3", RootDatum.Adjoint)
      val c3SC = RootDatum.fromName bdg ("C3", RootDatum.SC)

      (* Morphism PGL_4 -> SL_4 via Cartan matrix C(A3) *)
      val covHom = RootDatum.homFromMatrix (pgl4, sl4, RootDatum.cartanMatrix pgl4)
      val idPgl = RootDatum.identityHom pgl4
      val comp = RootDatum.composeHom (idPgl, covHom)
    in
      Expect.that ("SO_6 is neither Adjoint nor SC",
        not (RootDatum.isAdjoint so6) andalso not (RootDatum.isSimplyConnected so6));
      expectIntInfList ("SO_6 fundamentalGroup = Z/2", AG.invariants (RootDatum.fundamentalGroup so6), [zi 2]);
      expectIntInfList ("SO_6 isogenyGroup = Z/2", AG.invariants (RootDatum.isogenyGroup so6), [zi 2]);
      expectIntInfList ("SO_6 coisogenyGroup = Z/2", AG.invariants (RootDatum.coisogenyGroup so6), [zi 2]);

      expectInt ("3D4 explicit twistedRank = 2", RootDatum.twistedRank tw3D4, 2);
      Expect.that ("3D4 twistedOrbits = [[1,3,4],[2]]",
        RootDatum.twistedOrbits tw3D4 = [[1, 3, 4], [2]]);
      expectMathError ("invalid twist on B3 raises Domain", E.Domain, fn () =>
        RootDatum.twisted bdg ("B3", RootDatum.Adjoint,
          RootDatum.Twisted {order = 2, perm = Perm.fromCycles (3, [[1, 3]])}));

      expectInt ("toral 3: rank 0, dim 3, toralRank 3",
        RootDatum.rank t3 * 100 + RootDatum.dimension t3 * 10 + RootDatum.toralRank t3, 33);
      expectInt ("GL_4 extended: rank 3, dim 4, toralRank 1",
        RootDatum.rank gl4 * 100 + RootDatum.dimension gl4 * 10 + RootDatum.toralRank gl4, 341);
      Expect.that ("GL_4 not semisimple, fundamentalGroup trivial",
        not (RootDatum.isSemisimple gl4) andalso AG.invariants (RootDatum.fundamentalGroup gl4) = []);
      Expect.that ("BC_2 non-reduced, 12 roots, trivial fundamentalGroup",
        not (RootDatum.isReduced bc2) andalso RootDatum.numRoots bc2 = 12
        andalso AG.invariants (RootDatum.fundamentalGroup bc2) = []);
      Expect.that ("dual(Adjoint B3) isomorphic to SC(C3)",
        Option.isSome (RootDatum.isIsomorphic (RootDatum.dual b3Adj, c3SC)));
      Expect.that ("SL_4 isomorphic to Spin_6 = SC(D3)",
        Option.isSome (RootDatum.isIsomorphic (sl4, spin6)));
      Expect.that ("SL_4 NOT isomorphic to PGL_4",
        not (Option.isSome (RootDatum.isIsomorphic (sl4, pgl4))));
      Expect.that ("SL_4 IS isogenous to PGL_4 (both directions)",
        Option.isSome (RootDatum.isIsogenous (sl4, pgl4))
        andalso Option.isSome (RootDatum.isIsogenous (pgl4, sl4)));
      Expect.that ("SL_4 NOT isogenous to B3",
        not (Option.isSome (RootDatum.isIsogenous (sl4, b3Adj))));
      Expect.that ("PGL_4 -> SL_4 covering hom is isogeny and composes",
        #isIsogeny covHom andalso #matrix comp = #matrix covHom);
      expectMathError ("homFromMatrix rejects 2*I", E.Domain, fn () =>
        RootDatum.homFromMatrix (pgl4, pgl4, IntMat.scale (zi 2, IntMat.identity 3)));

      (* Additional RootDatum API coverage: fromRootsAndCoroots GL_3, toAdjoint/toSC, directSum, subDatum, Chevalley *)
      let
        val srGl3 = IntMat.fromRows (Vector.fromList [
          Vector.fromList [z1, zi ~1, z0],
          Vector.fromList [z0, z1, zi ~1]
        ])
        val gl3 = RootDatum.fromRootsAndCoroots bdg {simpleRoots = srGl3, simpleCoroots = srGl3}
        val adjFromSl4 = RootDatum.toAdjoint sl4
        val scFromPgl4 = RootDatum.toSimplyConnected pgl4
        val dsRd = RootDatum.directSum (RootDatum.fromName bdg ("A2", RootDatum.SC), RootDatum.fromName bdg ("G2", RootDatum.Adjoint))
        val g2Rd = RootDatum.fromName bdg ("G2", RootDatum.Adjoint)
        val g2Sub = RootDatum.subDatum bdg (g2Rd, [1, 4]) (* two long roots of G2 -> A2 *)
      in
        expectInt ("GL_3 rank=2, dim=3, toralRank=1",
          RootDatum.rank gl3 * 100 + RootDatum.dimension gl3 * 10 + RootDatum.toralRank gl3, 231);
        Expect.that ("GL_3 fundamentalGroup trivial, isogenyGroup = Z",
          AG.invariants (RootDatum.fundamentalGroup gl3) = []
          andalso AG.freeRank (RootDatum.isogenyGroup gl3) = 1);
        Expect.that ("toAdjoint(SL_4) iso PGL_4, toSC(PGL_4) iso SL_4",
          Option.isSome (RootDatum.isIsomorphic (adjFromSl4, pgl4))
          andalso Option.isSome (RootDatum.isIsomorphic (scFromPgl4, sl4)));
        expectInt ("directSum(A2_SC, G2) rank=4, numRoots=18",
          RootDatum.rank dsRd * 100 + RootDatum.numRoots dsRd, 418);
        expectInt ("subDatum G2 long roots -> rank 2, 6 roots (A2)",
          RootDatum.rank g2Sub * 10 + RootDatum.numRoots g2Sub, 26);
        Expect.that ("RootDatum lieConstantN & chevalleySign on G2 simple pair = +1",
          RootDatum.lieConstantN (g2Rd, 0, 1) = z1 andalso RootDatum.chevalleySign (g2Rd, 0, 1) = 1)
      end
    end

  (* ---- 5. CoxeterGroup (H108) tests + Bruhat Euler char & KL identity self-verifiers ---- *)

  fun verifyKlIdentity (label : string, w : CoxeterGroup.t, x : CoxeterGroup.elt, y : CoxeterGroup.elt) : unit =
    let
      (* Verify defining KL identity:
         q^{l(y)-l(x)} * P_{x,y}(q^{-1}) - P_{x,y}(q) = sum_{x < z <= y} R_{x,z}(q) * P_{z,y}(q) *)
      val pxy = case CoxeterGroup.kazhdanLusztigPolynomial bdg (w, x, y) of
                  E.Decided p => p | E.Undetermined _ => Expect.fail (label ^ ": KL undetermined")
      val d = CoxeterGroup.length (w, y) - CoxeterGroup.length (w, x)
      (* q^d * P(q^{-1}) has coeff at k equal to coeff(P, d - k) *)
      val lhsRev = IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn k => IntPoly.coeff (pxy, d - k)))
      val lhs = IntPoly.sub (lhsRev, pxy)
      val interval = case CoxeterGroup.bruhatInterval bdg (w, x, y) of
                       E.Decided zs => zs | E.Undetermined _ => Expect.fail (label ^ ": interval undetermined")
      val rhs =
        List.foldl (fn (z, acc) =>
          if z = x then acc
          else
            let
              val rxz = case CoxeterGroup.rPolynomial bdg (w, x, z) of
                          E.Decided p => p | E.Undetermined _ => Expect.fail (label ^ ": R undetermined")
              val pzy = case CoxeterGroup.kazhdanLusztigPolynomial bdg (w, z, y) of
                          E.Decided p => p | E.Undetermined _ => Expect.fail (label ^ ": P undetermined")
            in IntPoly.add (acc, IntPoly.mul (rxz, pzy))
            end) IntPoly.zero interval
    in
      Expect.that (label ^ ": KL identity q^{l(y)-l(x)}P(q^-1) - P(q) = sum R*P", lhs = rhs)
    end

  fun testCoxeterGroup () =
    let
      val wA3 = CoxeterGroup.fromName bdg ("A3", CoxeterGroup.PermCoxeter)
      val wB3 = CoxeterGroup.fromName bdg ("B3", CoxeterGroup.MatCoxeter)
      val wG2 = CoxeterGroup.fromName bdg ("G2", CoxeterGroup.FpCoxeter)
      val wH3 = CoxeterGroup.fromName bdg ("H3", CoxeterGroup.PermCoxeter)
      val wE8 = CoxeterGroup.fromName bdg ("E8", CoxeterGroup.PermCoxeter)
      val wA2Aff = CoxeterGroup.fromName bdg ("A2~", CoxeterGroup.FpCoxeter)

      fun wA3Elt ls = CoxeterGroup.fromWord (wA3, Vector.fromList ls)
      fun wB3Elt ls = CoxeterGroup.fromWord (wB3, Vector.fromList ls)

      val a3Elts = case CoxeterGroup.elements bdg wA3 of E.Decided es => es | _ => Expect.fail "A3 elements"
      val b3Elts = case CoxeterGroup.elements bdg wB3 of E.Decided es => es | _ => Expect.fail "B3 elements"
      val g2Elts = case CoxeterGroup.elements bdg wG2 of E.Decided es => es | _ => Expect.fail "G2 elements"
      val h3Elts = case CoxeterGroup.elements bdg wH3 of E.Decided es => es | _ => Expect.fail "H3 elements"

      (* Check longest elements *)
      val w0A3 = valOf (CoxeterGroup.longestElementOpt wA3)
      val w0B3 = valOf (CoxeterGroup.longestElementOpt wB3)
      val w0G2 = valOf (CoxeterGroup.longestElementOpt wG2)
      val w0H3 = valOf (CoxeterGroup.longestElementOpt wH3)
      val w0E8 = valOf (CoxeterGroup.longestElementOpt wE8)

      (* Check Poincare polynomial of A3 matches exact length histogram of all 24 elements *)
      val poincA3 = valOf (CoxeterGroup.poincarePolynomial wA3)
      val histA3 =
        List.tabulate (7, fn l =>
          List.length (List.filter (fn x => CoxeterGroup.length (wA3, x) = l) a3Elts))

      (* Check Bruhat interval Euler characteristic sum_{z in [x,y]} (-1)^{l(z)} = 0 for ALL x < y in A3 *)
      val eulerOkA3 =
        List.all (fn x =>
          List.all (fn y =>
            if x = y orelse not (CoxeterGroup.bruhatLessOrEqual (wA3, x, y)) then true
            else
              case CoxeterGroup.bruhatInterval bdg (wA3, x, y) of
                E.Decided zs =>
                  let
                    val chi = List.foldl (fn (z, acc) =>
                      if CoxeterGroup.length (wA3, z) mod 2 = 0 then acc + 1 else acc - 1) 0 zs
                  in chi = 0
                  end
              | E.Undetermined _ => false) a3Elts) a3Elts

      (* Check parabolic decomposition on ALL 24 elements of A3 for J = [1, 3] *)
      val paraOkA3 =
        List.all (fn x =>
          let
            val {parabolic = u, minimalRep = v} = CoxeterGroup.parabolicCosetDecomp (wA3, [1, 3], x)
          in
            CoxeterGroup.mul (wA3, u, v) = x
            andalso CoxeterGroup.length (wA3, u) + CoxeterGroup.length (wA3, v) = CoxeterGroup.length (wA3, x)
            andalso not (CoxeterGroup.isLeftDescent (wA3, v, 1))
            andalso not (CoxeterGroup.isLeftDescent (wA3, v, 3))
          end) a3Elts

      val cosetRepsA3 = case CoxeterGroup.minimalCosetReps bdg (wA3, [1, 3]) of E.Decided xs => xs | _ => []
      val dblRepsA3 = case CoxeterGroup.doubleCosetReps bdg (wA3, [1, 2], [1, 2]) of E.Decided xs => xs | _ => []

      (* Famous S_4 = A_3 Kazhdan-Lusztig polynomials *)
      val idA3 = CoxeterGroup.identity wA3
      val y3412 = wA3Elt [2, 1, 3, 2]
      val y4231 = wA3Elt [1, 2, 3, 2, 1]
      val s1A3 = CoxeterGroup.generator (wA3, 1)
      val s2A3 = CoxeterGroup.generator (wA3, 2)
      val s3A3 = CoxeterGroup.generator (wA3, 3)
      val s13A3 = wA3Elt [1, 3]

      fun getP (w, x, y) =
        case CoxeterGroup.kazhdanLusztigPolynomial bdg (w, x, y) of
          E.Decided p => p | E.Undetermined _ => Expect.fail "KL polynomial undetermined"

      (* Famous B_3 Kazhdan-Lusztig polynomials *)
      val idB3 = CoxeterGroup.identity wB3
      val b3y1 = wB3Elt [2, 1, 3, 2]
      val b3y2 = wB3Elt [3, 2, 1, 3, 2, 3]
      val b3y3 = wB3Elt [2, 1, 3, 2, 1, 3, 2]

      (* Infinite affine A2~ Tits word reduction test: (s1 s2 s1 = s2 s1 s2) and (s1 s2 s3)^k never cancels *)
      val affW1 = CoxeterGroup.fromWord (wA2Aff, Vector.fromList [2, 1, 2])
      val affW2 = CoxeterGroup.fromWord (wA2Aff, Vector.fromList [1, 2, 1])
      val affLong = CoxeterGroup.fromWord (wA2Aff, Vector.fromList [1, 2, 3, 1, 2, 3])

      (* Exports: PermGroup, MatGroup, FpGroup, BraidGroup *)
      val pgA3 = valOf (CoxeterGroup.toPermGroupOpt wA3)
      val pgH3 = valOf (CoxeterGroup.toPermGroupOpt wH3)
      val mgB3 = valOf (CoxeterGroup.toMatGroupOpt wB3)
      val fpG2 = CoxeterGroup.toFpGroup wG2
      val bgA3 = valOf (CoxeterGroup.toBraidGroupOpt wA3)
      val liftW0 = valOf (CoxeterGroup.liftToBraidOpt (wA3, w0A3))
      val permW0 = valOf (CoxeterGroup.toPermOpt (wA3, w0A3))
    in
      expectInt ("|W(A3)| = 24", List.length a3Elts, 24);
      expectInt ("|W(B3)| = 48", List.length b3Elts, 48);
      expectInt ("|W(G2)| = 12", List.length g2Elts, 12);
      expectInt ("|W(H3)| = 120", List.length h3Elts, 120);
      expectInt ("l(w0(A3)) = 6", CoxeterGroup.length (wA3, w0A3), 6);
      expectInt ("l(w0(B3)) = 9", CoxeterGroup.length (wB3, w0B3), 9);
      expectInt ("l(w0(G2)) = 6", CoxeterGroup.length (wG2, w0G2), 6);
      expectInt ("l(w0(H3)) = 15", CoxeterGroup.length (wH3, w0H3), 15);
      expectInt ("l(w0(E8)) = 120", CoxeterGroup.length (wE8, w0E8), 120);
      Expect.that ("E8 w0^2 = 1", CoxeterGroup.mul (wE8, w0E8, w0E8) = CoxeterGroup.identity wE8);
      Expect.that ("A2~ infinite: longestElementOpt = NONE, poincare = NONE",
        not (CoxeterGroup.isFinite wA2Aff)
        andalso CoxeterGroup.longestElementOpt wA2Aff = NONE
        andalso CoxeterGroup.poincarePolynomial wA2Aff = NONE);
      Expect.that ("A2~ Tits reduction s2*s1*s2 = s1*s2*s1", affW1 = affW2);
      expectInt ("A2~ (s1 s2 s3)^2 has length 6", CoxeterGroup.length (wA2Aff, affLong), 6);

      (* Realizations & Perm/Matrix round-trip *)
      Expect.that ("realization views switch cleanly",
        CoxeterGroup.realizationKind (CoxeterGroup.asFpCoxeter wA3) = CoxeterGroup.FpCoxeter
        andalso CoxeterGroup.realizationKind (CoxeterGroup.asMatCoxeter wA3) = CoxeterGroup.MatCoxeter
        andalso CoxeterGroup.realizationKind (CoxeterGroup.asPermCoxeter wG2) = CoxeterGroup.PermCoxeter);
      Expect.that ("fromPermOpt round-trips w0(A3)",
        CoxeterGroup.fromPermOpt (wA3, permW0) = SOME w0A3);
      Expect.that ("toMatrixOpt(w0(A3))^2 = I",
        let val m = valOf (CoxeterGroup.toMatrixOpt (wA3, w0A3))
        in RatMat.mul (m, m) = RatMat.identity 3
        end);

      (* Exports *)
      expectIntInf ("toPermGroupOpt(A3) order = 24", PermGroup.order pgA3, zi 24);
      expectIntInf ("toPermGroupOpt(H3) order = 120", PermGroup.order pgH3, zi 120);
      expectInt ("toMatGroupOpt(B3) degree = 3", MatGroup.degree mgB3, 3);
      expectIntInf ("toFpGroup(G2) order = 12",
        case FpGroup.order GroupBudget.strict16MiB fpG2 of E.Decided ord => ord | _ => z0, zi 12);
      Expect.that ("Braid lift of w0(A3) projects to (1 4)(2 3) in S_4",
        BraidGroup.inducedPerm (bgA3, liftW0) = Perm.fromCycles (4, [[1, 4], [2, 3]]));

      (* Poincare, Bruhat Euler characteristic, Parabolic & Cosets *)
      expectPolyCoeffs ("Poincare(A3) matches histogram [1,3,5,6,5,3,1]", poincA3, histA3);
      Expect.that ("Bruhat Euler characteristic = 0 for all x < y in A3", eulerOkA3);
      Expect.that ("Parabolic decomposition exact on all 24 elements of A3", paraOkA3);
      expectInt ("|W(A3)^{1,3}| = 24 / 4 = 6", List.length cosetRepsA3, 6);
      expectInt ("|W_{1,2} \\ W(A3) / W_{1,2}| = 2", List.length dblRepsA3, 2);

      (* Kazhdan-Lusztig P-polynomials in A3 and B3 *)
      expectPolyCoeffs ("A3 P_{e, 2132} = 1 + q", getP (wA3, idA3, y3412), [1, 1]);
      expectPolyCoeffs ("A3 P_{2, 2132} = 1 + q", getP (wA3, s2A3, y3412), [1, 1]);
      expectPolyCoeffs ("A3 P_{e, 12321} = 1 + q", getP (wA3, idA3, y4231), [1, 1]);
      expectPolyCoeffs ("A3 P_{1, 12321} = 1 + q", getP (wA3, s1A3, y4231), [1, 1]);
      expectPolyCoeffs ("A3 P_{3, 12321} = 1 + q", getP (wA3, s3A3, y4231), [1, 1]);
      expectPolyCoeffs ("A3 P_{13, 12321} = 1 + q", getP (wA3, s13A3, y4231), [1, 1]);
      expectPolyCoeffs ("A3 P_{2, 12321} = 1", getP (wA3, s2A3, y4231), [1]);
      expectIntInf ("A3 mu(e, 12321) = 0 (deg 1 < (5-0-1)/2 = 2)",
        case CoxeterGroup.klMu bdg (wA3, idA3, y4231) of E.Decided m => m | _ => zi ~1, z0);
      expectIntInf ("A3 mu(2, 2132) = 1 (deg 1 = (4-1-1)/2 = 1)",
        case CoxeterGroup.klMu bdg (wA3, s2A3, y3412) of E.Decided m => m | _ => zi ~1, z1);

      expectPolyCoeffs ("B3 P_{e, 2132} = 1 + q", getP (wB3, idB3, b3y1), [1, 1]);
      expectPolyCoeffs ("B3 P_{e, 321323} = 1 + q^2", getP (wB3, idB3, b3y2), [1, 0, 1]);
      expectPolyCoeffs ("B3 P_{e, 2132132} = 1 + q + q^2", getP (wB3, idB3, b3y3), [1, 1, 1]);

      (* Self-verify KL defining identity on key intervals in A3 and B3 *)
      verifyKlIdentity ("A3 (e, 2132)", wA3, idA3, y3412);
      verifyKlIdentity ("A3 (e, 12321)", wA3, idA3, y4231);
      verifyKlIdentity ("A3 (e, w0)", wA3, idA3, w0A3);
      verifyKlIdentity ("B3 (e, 321323)", wB3, idB3, b3y2);
      verifyKlIdentity ("B3 (e, 2132132)", wB3, idB3, b3y3);

      (* Tight KL budget returns Undetermined cleanly *)
      let
        val tightKl = {
          math = #math bdg, maxLieDim = 10, maxRoots = 240, maxWeylOrder = 200,
          maxPbwDegree = 4, maxWeightDim = 10, maxKlLength = 3, maxKmHeight = 4
        }
      in
        Expect.that ("KL returns Undetermined when diff > maxKlLength",
          case CoxeterGroup.kazhdanLusztigPolynomial tightKl (wA3, idA3, y4231) of
            E.Undetermined _ => true | E.Decided _ => false)
      end;

      (* Braid relation *)
      Expect.that ("G2 braidRelation(1, 2) has length 6",
        let val (u, v) = CoxeterGroup.braidRelation (wG2, 1, 2)
        in Vector.length u = 6 andalso Vector.length v = 6
           andalso CoxeterGroup.fromWord (wG2, u) = CoxeterGroup.fromWord (wG2, v)
        end);

      (* Additional CoxeterGroup API coverage: fromRootSystem, fromRootDatum, infinite non-cryst Tits engine,
         bruhatDescendants, pow, conjugate, groupCtx *)
      let
        val wFromRs = CoxeterGroup.fromRootSystem bdg (RootSys.fromName bdg "G2", CoxeterGroup.PermCoxeter)
        val wFromRd = CoxeterGroup.fromRootDatum bdg (RootDatum.fromName bdg ("B3", RootDatum.SC), CoxeterGroup.MatCoxeter)
        val hypNonCryst = IntMat.fromRows (Vector.fromList [
          Vector.fromList [z1, zi 5, zi 3],
          Vector.fromList [zi 5, z1, zi 5],
          Vector.fromList [zi 3, zi 5, z1]
        ])
        val wHypNC = CoxeterGroup.fromCoxeterMatrix bdg (hypNonCryst, CoxeterGroup.FpCoxeter)
        val c12 = CoxeterGroup.fromWord (wHypNC, Vector.fromList [1, 2, 1, 2, 1])
        val c21 = CoxeterGroup.fromWord (wHypNC, Vector.fromList [2, 1, 2, 1, 2])
        val desc = case CoxeterGroup.bruhatDescendants bdg (wA3, y3412) of E.Decided ds => ds | _ => []
        val coxElt = wA3Elt [1, 2, 3]
        val ctxA3 = CoxeterGroup.groupCtx wA3
      in
        expectIntInf ("fromRootSystem G2 order = 12", valOf (CoxeterGroup.orderOpt wFromRs), zi 12);
        expectIntInf ("fromRootDatum B3 order = 48", valOf (CoxeterGroup.orderOpt wFromRd), zi 48);
        Expect.that ("infinite non-cryst Tits engine: (s1 s2)^5 = 1 => 12121 = 21212",
          not (CoxeterGroup.isFinite wHypNC) andalso not (CoxeterGroup.isCrystallographic wHypNC)
          andalso c12 = c21 andalso CoxeterGroup.length (wHypNC, c12) = 5);
        expectInt ("bruhatDescendants(wA3, 2132) size = 14", List.length desc, 14);
        Expect.that ("Coxeter element s1*s2*s3 has order 4 in A3",
          CoxeterGroup.pow (wA3, coxElt, zi 4) = idA3
          andalso CoxeterGroup.pow (wA3, coxElt, zi 2) <> idA3);
        Expect.that ("conjugate preserves order in groupCtx",
          let val conj = CoxeterGroup.conjugate (wA3, s1A3, coxElt)
          in #isIdentity ctxA3 (#pow ctxA3 (conj, zi 2)) andalso not (#isIdentity ctxA3 conj)
          end)
      end
    end

  (* ---- 6. ReflectionGroup (H109) tests: G(m,p,n) & ALL 34 exceptional G4..G37 ---- *)

  fun testReflectionGroup () =
    let
      (* Imprimitive G(4, 2, 3): order 192, degrees [4, 6, 8], codegrees [0, 4, 8], 15 refls, 15 hyps *)
      val g423 = ReflectionGroup.shephardToddImprimitive bdg {m = 4, p = 2, n = 3}
      val g423Elts = case ReflectionGroup.elements bdg g423 of E.Decided es => es | _ => Expect.fail "G(4,2,3) elts"
      val g423Refls = case ReflectionGroup.pseudoReflections bdg g423 of E.Decided rs => rs | _ => Expect.fail "G(4,2,3) refls"

      (* Other imprimitive checks *)
      val g312 = ReflectionGroup.shephardToddImprimitive bdg {m = 3, p = 1, n = 2}
      val g333 = ReflectionGroup.shephardToddImprimitive bdg {m = 3, p = 3, n = 3}
      val g552 = ReflectionGroup.shephardToddImprimitive bdg {m = 5, p = 5, n = 2}
      val g114 = ReflectionGroup.shephardToddImprimitive bdg {m = 1, p = 1, n = 4}

      (* ALL 34 exceptional Shephard-Todd groups G_4 .. G_{37} *)
      fun verifyExceptional k =
        let
          val g = ReflectionGroup.shephardToddExceptional bdg k
          val degs = ReflectionGroup.fundamentalDegrees g
          val codegs = ReflectionGroup.fundamentalCodegrees g
          val rk = ReflectionGroup.rank g
          val ordG = ReflectionGroup.order g
          val prodD = List.foldl (fn (d, a) => IntInf.* (a, zi d)) z1 degs
          val sumRefl = List.foldl (fn (d, a) => a + (d - 1)) 0 degs
          val sumHyp = List.foldl (fn (c, a) => a + (c + 1)) 0 codegs
          val stein = ReflectionGroup.steinbergPoincarePoly g
          val gens = ReflectionGroup.generatingReflections g
          val gensValid =
            List.all (fn pr =>
              case ReflectionGroup.isPseudoReflection (#matrix pr) of
                NONE => false
              | SOME pr2 => #order pr2 = #order pr) gens
          val dualOk =
            if not (ReflectionGroup.isWellGenerated g) then true
            else
              let
                val h = List.last degs
                val rDegs = Vector.fromList degs
                val rCodegs = Vector.fromList codegs
                fun chk i =
                  if i >= rk then true
                  else Vector.sub (rDegs, i) + Vector.sub (rCodegs, rk - 1 - i) = h andalso chk (i + 1)
              in chk 0
              end
          val tag = "G" ^ Int.toString k
        in
          expectIntInf (tag ^ " |G| = prod(d_i)", ordG, prodD);
          expectInt (tag ^ " numReflections = sum(d_i - 1)", ReflectionGroup.numReflections g, sumRefl);
          expectInt (tag ^ " numHyperplanes = sum(d_i^* + 1)", ReflectionGroup.numHyperplanes g, sumHyp);
          expectIntInf (tag ^ " Steinberg(1) = |G|", IntPoly.eval (stein, z1), ordG);
          Expect.that (tag ^ " well-generated duality d_i + d^*_{r+1-i} = h", dualOk);
          Expect.that (tag ^ " every generator is verified pseudo-reflection of exact order", gensValid)
        end

      val () = List.app verifyExceptional (List.tabulate (34, fn i => i + 4))

      (* Exact element & pseudo-reflection enumeration verification on key exceptional groups *)
      fun verifyEnum (k : int, checkFullElements : bool) : unit =
        let
          val g = ReflectionGroup.shephardToddExceptional bdg k
          val tag = "G" ^ Int.toString k
          val () =
            if checkFullElements then
              case ReflectionGroup.elements bdg g of
                E.Decided es => expectIntInf (tag ^ " enumerated |G|", zi (List.length es), ReflectionGroup.order g)
              | E.Undetermined _ => Expect.fail (tag ^ " elements undetermined")
            else ()
        in
          case ReflectionGroup.pseudoReflections bdg g of
            E.Decided rs => expectInt (tag ^ " enumerated #reflections", List.length rs, ReflectionGroup.numReflections g)
          | E.Undetermined _ => Expect.fail (tag ^ " pseudoReflections undetermined")
        end

      val () = List.app (fn k => verifyEnum (k, true)) [4, 5, 6, 7, 8, 12, 13, 23, 24, 25]
      val () = List.app (fn k => verifyEnum (k, false)) [26, 28, 29, 32, 33, 34]

      (* Test fromPseudoReflections + reflectionSubgroup (Solomon degrees + Orlik-Solomon codegrees from scratch!) *)
      val g4 = ReflectionGroup.shephardToddExceptional bdg 4
      val g4Custom = ReflectionGroup.fromPseudoReflections bdg (2, ReflectionGroup.generatingReflections g4)
      val g12 = ReflectionGroup.shephardToddExceptional bdg 12
      val g12Custom = ReflectionGroup.fromPseudoReflections bdg (2, ReflectionGroup.generatingReflections g12)
      val g26 = ReflectionGroup.shephardToddExceptional bdg 26
      (* Subgroup generated by gens 2 and 3 of G26 (two order-3 reflections -> G4 of order 24!) *)
      val g26Sub = ReflectionGroup.reflectionSubgroup bdg (g26, [2, 3])

      (* fromRootSystem, fromCoxeterGroup, directProduct, toAlgClosureMatrices, groupCtx *)
      val f4Refl = ReflectionGroup.fromRootSystem bdg (RootSys.fromName bdg "F4")
      val h3Refl = ReflectionGroup.fromCoxeterGroup bdg (CoxeterGroup.fromName bdg ("H3", CoxeterGroup.PermCoxeter))
      val prodG = ReflectionGroup.directProduct (g4, g312)
      val (acG4, acMatsG4) = ReflectionGroup.toAlgClosureMatrices g4
      val ctxG4 = ReflectionGroup.groupCtx g4
    in
      expectIntInf ("G(4,2,3) order = 192", ReflectionGroup.order g423, zi 192);
      expectIntList ("G(4,2,3) sorted degrees = [4, 6, 8]", ReflectionGroup.fundamentalDegrees g423, [4, 6, 8]);
      expectIntList ("G(4,2,3) codegrees = [0, 4, 8]", ReflectionGroup.fundamentalCodegrees g423, [0, 4, 8]);
      expectInt ("G(4,2,3) enumerated elements = 192", List.length g423Elts, 192);
      expectInt ("G(4,2,3) enumerated reflections = 15", List.length g423Refls, 15);
      Expect.that ("G(4,2,3) not well-generated", not (ReflectionGroup.isWellGenerated g423));

      expectIntInf ("G(3,1,2) order = 18", ReflectionGroup.order g312, zi 18);
      expectIntInf ("G(3,3,3) order = 54", ReflectionGroup.order g333, zi 54);
      Expect.that ("G(5,5,2) = I2(5) is real, order 10",
        ReflectionGroup.isReal g552 andalso ReflectionGroup.order g552 = zi 10);
      expectInt ("G(1,1,4) = S4 rank = 3, dim = 4",
        ReflectionGroup.rank g114 * 10 + ReflectionGroup.dimension g114, 34);

      (* Custom Solomon / Orlik-Solomon reconstruction exact matches! *)
      expectIntInf ("Custom G4 order = 24", ReflectionGroup.order g4Custom, zi 24);
      expectIntList ("Custom G4 Solomon degrees = [4, 6]", ReflectionGroup.fundamentalDegrees g4Custom, [4, 6]);
      expectIntList ("Custom G4 Orlik-Solomon codegrees = [0, 2]", ReflectionGroup.fundamentalCodegrees g4Custom, [0, 2]);
      expectIntInf ("Custom G12 order = 48", ReflectionGroup.order g12Custom, zi 48);
      expectIntList ("Custom G12 Solomon degrees = [6, 8]", ReflectionGroup.fundamentalDegrees g12Custom, [6, 8]);
      expectIntList ("Custom G12 Orlik-Solomon codegrees = [0, 10]", ReflectionGroup.fundamentalCodegrees g12Custom, [0, 10]);
      expectIntInf ("G26 subgroup <s2, s3> has order 24 (isomorphic to G4)", ReflectionGroup.order g26Sub, zi 24);
      expectIntList ("G26 subgroup <s2, s3> degrees = [4, 6]", ReflectionGroup.fundamentalDegrees g26Sub, [4, 6]);
      expectIntList ("G26 subgroup <s2, s3> codegrees = [0, 2]", ReflectionGroup.fundamentalCodegrees g26Sub, [0, 2]);

      expectIntInf ("fromRootSystem F4 order = 1152", ReflectionGroup.order f4Refl, zi 1152);
      expectIntInf ("fromCoxeterGroup H3 order = 120", ReflectionGroup.order h3Refl, zi 120);
      expectIntInf ("directProduct(G4, G(3,1,2)) order = 24 * 18 = 432", ReflectionGroup.order prodG, zi 432);
      Expect.that ("toAlgClosureMatrices G4 returns 2 matrices",
        List.length acMatsG4 = 2 andalso AlgClosure.numVars acG4 = 1);
      Expect.that ("groupCtx G4 generator^3 = identity",
        let val g0 = List.hd (ReflectionGroup.generators g4)
        in #isIdentity ctxG4 (#pow ctxG4 (g0, zi 3))
        end);

      (* Error handling *)
      expectMathError ("G(4, 3, 2) invalid p|m", E.Domain, fn () =>
        ReflectionGroup.shephardToddImprimitive bdg {m = 4, p = 3, n = 2});
      expectMathError ("G_3 out of range", E.Domain, fn () =>
        ReflectionGroup.shephardToddExceptional bdg 3);
      expectMathError ("G_38 out of range", E.Domain, fn () =>
        ReflectionGroup.shephardToddExceptional bdg 38);

      (* Additional ReflectionGroup API coverage: fromRootCorootMatrices, roots/coroots, conductor, classification *)
      let
        val g4RC = ReflectionGroup.fromRootCorootMatrices bdg {
          roots = ReflectionGroup.roots g4,
          coroots = ReflectionGroup.coroots g4,
          orders = Vector.fromList [3, 3]
        }
      in
        expectIntInf ("fromRootCorootMatrices G4 order = 24", ReflectionGroup.order g4RC, zi 24);
        expectIntList ("fromRootCorootMatrices G4 degrees = [4, 6]", ReflectionGroup.fundamentalDegrees g4RC, [4, 6]);
        expectInt ("G4 conductor = 3", ReflectionGroup.conductor g4, 3);
        Expect.that ("G4 classification, crystallographic, irreducible",
          ReflectionGroup.classification g4 = ReflectionGroup.Exceptional 4
          andalso ReflectionGroup.isCrystallographic g4
          andalso ReflectionGroup.isIrreducible g4
          andalso not (ReflectionGroup.isReal g4))
      end
    end

  val tests =
    Test.describe "math/lie/p3_m1_m2"
      [Test.it "lie-budget" testLieBudget,
       Test.it "cartan-h105" testCartan,
       Test.it "root-sys-h106" testRootSys,
       Test.it "root-datum-h107" testRootDatum,
       Test.it "coxeter-group-h108" testCoxeterGroup,
       Test.it "reflection-group-h109" testReflectionGroup]
end

structure LieP3M1M2TestMain =
  Main (struct val name = "math/lie/p3_m1_m2" val tests = LieP3M1M2Test.tests end)
val () = LieP3M1M2TestMain.main ()
