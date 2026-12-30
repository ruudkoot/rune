(* libraries: rational random collections math/algebra math/nt math/poly math/linalg sparse/exact *)
(* Comprehensive verification suite for Pillar 4 Milestone P4.M5 (`InvarRing`,
   H120), cross-checked against live Singular 4.3.2 (`finvar.lib` & elimination)
   ground-truth outputs, covering non-modular finite groups, modular CM and
   non-CM finite groups, tori, and SL_2 Derksen invariants.

   Pure functional state threading: 100% immutable SML '97, strictly ASCII. *)

structure InvarRingTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MP = MPoly
  structure GC = GroebnerCtx
  structure PC = PolyCtx
  structure RF = RatFunc
  structure IR = InvarRing

  type tally = {passed : int, failed : int}

  val initTally : tally = {passed = 0, failed = 0}

  fun check (t : tally, label : string, cond : bool) : tally =
    if cond then
      {passed = #passed t + 1, failed = #failed t}
    else
      (print ("FAIL: " ^ label ^ "\n");
       {passed = #passed t, failed = #failed t + 1})

  fun expectMathError (t : tally, label : string, expected : MathError.kind, f : unit -> 'a) : tally =
    let
      val ok =
        (ignore (f ()); false)
        handle MathError.Error {kind, ...} => kind = expected
             | _ => false
    in
      check (t, label, ok)
    end

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromInt n
  fun mkM (es : int list) : MP.mono = Vector.fromList es
  fun mkSpec (vs : string list) : MP.ring_spec = {vars = Vector.fromList vs}

  fun matQ (rows : int list list) : R.t MatCtx.mat =
    Vector.fromList (List.map (fn row => Vector.fromList (List.map qi row)) rows)

  fun matField (fctx : 'a RC.field_ctx) (rows : int list list) : 'a MatCtx.mat =
    let val rCtx = #ring fctx in
      Vector.fromList (List.map (fn row => Vector.fromList (List.map (fn k => #fromInt rCtx (z k)) row)) rows)
    end

  fun mpQ (sp : MP.ring_spec, terms : (int * int list) list) : R.t MP.mpoly =
    MP.fromTerms (#ring RC.ratFieldCtx) (sp, List.map (fn (c, es) => (qi c, mkM es)) terms)

  fun mpField (fctx : 'a RC.field_ctx) (sp : MP.ring_spec, terms : (int * int list) list) : 'a MP.mpoly =
    let val rCtx = #ring fctx in
      MP.fromTerms rCtx (sp, List.map (fn (c, es) => (#fromInt rCtx (z c), mkM es)) terms)
    end

  fun ratPolyFromInts (cs : int list) : R.t PC.poly =
    PC.normalize (#ring RC.ratFieldCtx) (Vector.fromList (List.map qi cs))

  fun equalRatPoly (a : R.t PC.poly, b : R.t PC.poly) : bool =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun go i = i >= na orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      na = nb andalso go 0
    end

  fun equalRatFunc (actual : R.t RF.rfrac, numCs : int list, denCs : int list) : bool =
    let
      val expect = RF.make RC.ratFieldCtx (ratPolyFromInts numCs, ratPolyFromInts denCs)
    in
      equalRatPoly (RF.numerator actual, RF.numerator expect)
      andalso equalRatPoly (RF.denominator actual, RF.denominator expect)
    end

  fun sortInts (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun degsOf (ps : 'a MP.mpoly list) : int list =
    sortInts (List.map MP.totalDegree ps)

  fun polyMonicCmp (fctx : 'a RC.field_ctx) (a : 'a MP.mpoly, b : 'a MP.mpoly) : bool =
    let
      val rCtx = #ring fctx
      fun norm p =
        case MP.toTerms p of
          [] => p
        | ts =>
            let
              fun monoDeg m = Vector.foldl (op +) 0 m
              fun cmpGL (m1, m2) =
                case Int.compare (monoDeg m1, monoDeg m2) of
                  EQUAL =>
                    let
                      val n = Vector.length m1
                      fun go i =
                        if i < 0 then EQUAL
                        else
                          case Int.compare (Vector.sub (m2, i), Vector.sub (m1, i)) of
                            EQUAL => go (i - 1)
                          | ord => ord
                    in
                      go (n - 1)
                    end
                | ord => ord
              val (lc, _) =
                List.foldl (fn (t as (_, m), best as (_, bm)) =>
                  if cmpGL (m, bm) = GREATER then t else best) (List.hd ts) (List.tl ts)
            in
              MP.scale rCtx (#inv fctx lc, p)
            end
    in
      MP.equal rCtx (norm a, norm b)
    end

  (* Evaluate a relation polynomial rel(y_1, ..., y_m) at y_j = fundInvars_j in ambient ring *)
  fun evalRelAtInvars (rCtx : 'a RC.ring_ctx, sp : MP.ring_spec,
                       rel : 'a MP.mpoly, invs : 'a MP.mpoly list) : 'a MP.mpoly =
    let
      val invVec = Vector.fromList invs
      val m = Vector.length invVec
      val oneP = MP.const rCtx (sp, #one rCtx)
      fun evalTerm (c, mo) =
        let
          fun mulVars (j, acc) =
            if j >= m then acc
            else
              let val e = Vector.sub (mo, j) in
                if e = 0 then mulVars (j + 1, acc)
                else mulVars (j + 1, MP.mul rCtx (acc, MP.pow rCtx (Vector.sub (invVec, j), e)))
              end
        in
          MP.scale rCtx (c, mulVars (0, oneP))
        end
    in
      List.foldl (fn (term, acc) => MP.add rCtx (acc, evalTerm term))
        (MP.zero sp) (MP.toTerms rel)
    end

  (* Verify zero-dimensional HSOP property independently via F4 + HilbertGb *)
  fun isZeroDimHsop (bdg : IR.budget, fctx : 'a RC.field_ctx, sp : MP.ring_spec,
                     ps : 'a MP.mpoly list) : bool =
    let
      val rCtx = #ring fctx
      val n = Vector.length (#vars sp)
      val ring : GC.ring = {spec = sp, order = GC.GrevLex}
      val gs = List.map (fn p => GC.fromMPoly rCtx (ring, p)) ps
    in
      case F4.groebner bdg F4.defaultOptions fctx (ring, gs) of
        MathError.Undetermined _ => false
      | MathError.Decided {basis, ...} =>
          let
            val lms = List.mapPartial GC.leadMono basis
            val hs = HilbertGb.monomialHilbertSeries (n, lms)
          in
            not (IntPoly.isZero (#numerator hs)) andalso #denominatorExp hs = 0
          end
    end

  val bdg : IR.budget = CommAlgBudget.default

  (* ====================================================================== *)
  (* 1. Actions, fromGroupCtx, and Error Contracts                          *)
  (* ====================================================================== *)
  fun testActionsAndErrors (t0 : tally) : tally =
    let
      val ratF = RC.ratFieldCtx
      val ratR = #ring ratF
      val sp3 = mkSpec ["x", "y", "z"]
      val sp2 = mkSpec ["x", "y"]
      val p12 = Perm.fromCycles (3, [[1, 2]])
      val p23 = Perm.fromCycles (3, [[2, 3]])
      val p123 = Perm.fromCycles (3, [[1, 2, 3]])
      val f = mpQ (sp3, [(1, [2, 1, 0]), (3, [0, 0, 1])]) (* x^2 y + 3 z *)

      (* Right-action composition law for applyPerm: (f^p)^q = f^(p * q) *)
      val fpq1 = IR.applyPerm ratR (p23, IR.applyPerm ratR (p12, f))
      val fpq2 = IR.applyPerm ratR (Perm.compose (p12, p23), f)
      val t1 = check (t0, "applyPerm right-action law (f^p)^q = f^(p*q)", MP.equal ratR (fpq1, fpq2))

      (* Exact agreement between applyPerm and applyMatrix with row-action permutation matrix *)
      val mat123 = matQ [[0, 0, 1], [1, 0, 0], [0, 1, 0]]
      val fm = IR.applyMatrix ratR (mat123, f)
      val fp = IR.applyPerm ratR (p123, f)
      val t2 = check (t1, "applyMatrix agrees with applyPerm on 3-cycle", MP.equal ratR (fm, fp))

      (* Matrix right-action: applyMatrix(h, applyMatrix(g, f)) = applyMatrix(h * g, f) *)
      val g1 = matQ [[1, 2], [0, 1]]
      val g2 = matQ [[0, 1], [~1, 3]]
      val f2 = mpQ (sp2, [(1, [2, 0]), (2, [1, 1]), (~1, [0, 1])])
      val mComp1 = IR.applyMatrix ratR (g2, IR.applyMatrix ratR (g1, f2))
      val mComp2 = IR.applyMatrix ratR (MatCtx.mul ratR (g2, g1), f2)
      val t3 = check (t2, "applyMatrix composition f(x*h*g)", MP.equal ratR (mComp1, mComp2))

      (* fromGroupCtx decoupled from lib/math/group using Perm.groupCtx 3 *)
      fun permToMat3 (p : Perm.t) : R.t MatCtx.mat =
        Vector.tabulate (3, fn i =>
          Vector.tabulate (3, fn j =>
            if Perm.apply (p, j + 1) - 1 = i then R.one else R.zero))
      val irCtx = IR.fromGroupCtx (ratF, sp3, Perm.groupCtx 3, [p12, p123], permToMat3)
      val t4 = check (t3, "fromGroupCtx isFiniteGroup", IR.isFiniteGroup irCtx)
      val t5 = check (t4, "fromGroupCtx groupOrderOpt = SOME 6", IR.groupOrderOpt bdg irCtx = SOME (z 6))
      val t6 = check (t5, "fromGroupCtx isModular = false", not (IR.isModular bdg irCtx))
      val t7 =
        case IR.molienSeries bdg irCtx of
          MathError.Decided rf =>
            check (t6, "fromGroupCtx S3 Molien matches Singular",
              equalRatFunc (rf, [1], [1, ~1, ~1, 0, 1, 1, ~1]))
        | MathError.Undetermined _ => check (t6, "fromGroupCtx S3 Molien decided", false)

      (* Error contracts *)
      val t8 = expectMathError (t7, "init DimensionMismatch matrix", MathError.DimensionMismatch,
                 fn () => IR.init (ratF, sp3, IR.MatrixGroup [matQ [[1, 0], [0, 1]]]))
      val t9 = expectMathError (t8, "init Domain singular matrix", MathError.Domain,
                 fn () => IR.init (ratF, sp2, IR.MatrixGroup [matQ [[1, 0], [0, 0]]]))
      val t10 = expectMathError (t9, "init DimensionMismatch perm", MathError.DimensionMismatch,
                  fn () => IR.init (ratF, sp3, IR.PermGroup [Perm.identity 2]))
      val t11 = expectMathError (t10, "init DimensionMismatch torus", MathError.DimensionMismatch,
                  fn () => IR.init (ratF, sp3, IR.TorusAction (Vector.fromList [Vector.fromList [z 1, z ~1]])))
      val t12 = expectMathError (t11, "init Domain SLAction dim < 2", MathError.Domain,
                  fn () => IR.init (ratF, sp2, IR.SLAction {dim = 1, reps = []}))
      val t13 = expectMathError (t12, "invariantsOfDegree Domain deg < 0", MathError.Domain,
                  fn () => IR.invariantsOfDegree bdg (irCtx, ~1))
      val t14 = expectMathError (t13, "isInvariant RingMismatch", MathError.RingMismatch,
                  fn () => IR.isInvariant (irCtx, f2))
      val t15 = expectMathError (t14, "secondaryInvariants Domain non-HSOP", MathError.Domain,
                  fn () =>
                    let val e1 = mpQ (sp3, [(1,[1,0,0]), (1,[0,1,0]), (1,[0,0,1])]) in
                      IR.secondaryInvariants bdg (irCtx, [e1, e1, e1])
                    end)
    in
      t15
    end

  (* ====================================================================== *)
  (* 2. S3 Permutation Group over Q (Singular finvar.lib cross-check)       *)
  (* ====================================================================== *)
  fun testS3 (t0 : tally) : tally =
    let
      val ratF = RC.ratFieldCtx
      val ratR = #ring ratF
      val sp = mkSpec ["x", "y", "z"]
      val s1 = Perm.fromCycles (3, [[1, 2]])
      val s2 = Perm.fromCycles (3, [[1, 2, 3]])
      val ir = IR.init (ratF, sp, IR.PermGroup [s1, s2])
      val t1 = check (t0, "S3 groupOrder = 6", IR.groupOrderOpt bdg ir = SOME (z 6))
      val t2 = check (t1, "S3 isModular = false", not (IR.isModular bdg ir))
      val t3 =
        case IR.molienSeries bdg ir of
          MathError.Decided rf =>
            (* Singular: 1 / (-t^6 + t^5 + t^4 - t^2 - t + 1) *)
            check (t2, "S3 Molien exact match to Singular",
              equalRatFunc (rf, [1], [1, ~1, ~1, 0, 1, 1, ~1]))
        | MathError.Undetermined _ => check (t2, "S3 Molien decided", false)

      (* Reynolds operator check *)
      val xPoly = mpQ (sp, [(1, [1, 0, 0])])
      val t4 =
        case IR.reynoldsOperator bdg (ir, xPoly) of
          MathError.Decided rx =>
            let
              val expect = MP.scale ratR (R.make (z 1, z 3), mpQ (sp, [(1,[1,0,0]), (1,[0,1,0]), (1,[0,0,1])]))
            in
              check (t3, "S3 Reynolds(x) = (x+y+z)/3",
                MP.equal ratR (rx, expect) andalso IR.isInvariant (ir, rx))
            end
        | MathError.Undetermined _ => check (t3, "S3 Reynolds decided", false)

      (* Homogeneous invariant dimensions d = 0..6: [1, 1, 2, 3, 4, 5, 7] *)
      val expectDims = [1, 1, 2, 3, 4, 5, 7]
      val actualDims =
        List.tabulate (7, fn d =>
          case IR.invariantsOfDegree bdg (ir, d) of
            MathError.Decided bs =>
              if List.all (fn p => IR.isInvariant (ir, p)) bs then List.length bs else ~1
          | MathError.Undetermined _ => ~2)
      val t5 = check (t4, "S3 invariantsOfDegree dims 0..6 = [1,1,2,3,4,5,7]", actualDims = expectDims)

      (* Primary invariants: degrees [1, 2, 3], zero-dim HSOP *)
      val (t6, prims) =
        case IR.primaryInvariants bdg ir of
          MathError.Decided ps =>
            (check (t5, "S3 primaryInvariants degs [1,2,3] & HSOP",
               degsOf ps = [1, 2, 3]
               andalso List.all (fn p => IR.isInvariant (ir, p)) ps
               andalso isZeroDimHsop (bdg, ratF, sp, ps)), ps)
        | MathError.Undetermined _ => (check (t5, "S3 primaryInvariants decided", false), [])

      (* Secondary invariants: [1], 0 irreducible, CM = true *)
      val t7 =
        case IR.secondaryInvariants bdg (ir, prims) of
          MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
            check (t6, "S3 secondary = [1], irred = [], CM = true",
              degsOf secondary = [0]
              andalso List.null irreducibleSecondary
              andalso isCohenMacaulay)
        | MathError.Undetermined _ => check (t6, "S3 secondaryInvariants decided", false)

      (* Fundamental invariants & empty syzygy ideal *)
      val t8 =
        case IR.fundamentalInvariants bdg ir of
          MathError.Decided fund =>
            let
              val tA = check (t7, "S3 fundamentalInvariants degs [1,2,3]", degsOf fund = [1, 2, 3])
            in
              case IR.algebraRelations bdg (ir, fund) of
                MathError.Decided {relations, ...} =>
                  check (tA, "S3 algebraRelations empty (free poly ring)", List.null relations)
              | MathError.Undetermined _ => check (tA, "S3 algebraRelations decided", false)
            end
        | MathError.Undetermined _ => check (t7, "S3 fundamentalInvariants decided", false)
    in
      t8
    end

  (* ====================================================================== *)
  (* 3. A3 = C3 Permutation Group over Q (Singular cross-check + Vandermonde) *)
  (* ====================================================================== *)
  fun testA3 (t0 : tally) : tally =
    let
      val ratF = RC.ratFieldCtx
      val ratR = #ring ratF
      val sp = mkSpec ["x", "y", "z"]
      val c3 = Perm.fromCycles (3, [[1, 2, 3]])
      val ir = IR.init (ratF, sp, IR.PermGroup [c3])
      val t1 = check (t0, "A3 groupOrder = 3", IR.groupOrderOpt bdg ir = SOME (z 3))
      val t2 =
        case IR.molienSeries bdg ir of
          MathError.Decided rf =>
            (* Singular: (t^2 - t + 1) / (-t^5 + 2t^4 - t^3 + t^2 - 2t + 1) *)
            check (t1, "A3 Molien exact match to Singular",
              equalRatFunc (rf, [1, ~1, 1], [1, ~2, 1, ~1, 2, ~1]))
        | MathError.Undetermined _ => check (t1, "A3 Molien decided", false)

      val (t3, prims) =
        case IR.primaryInvariants bdg ir of
          MathError.Decided ps =>
            (check (t2, "A3 primaryInvariants degs [1,2,3] & HSOP",
               degsOf ps = [1, 2, 3]
               andalso List.all (fn p => IR.isInvariant (ir, p)) ps
               andalso isZeroDimHsop (bdg, ratF, sp, ps)), ps)
        | MathError.Undetermined _ => (check (t2, "A3 primaryInvariants decided", false), [])

      val t4 =
        case IR.secondaryInvariants bdg (ir, prims) of
          MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
            check (t3, "A3 secondary degs [0,3], irred [3], CM = true",
              degsOf secondary = [0, 3]
              andalso degsOf irreducibleSecondary = [3]
              andalso List.all (fn p => IR.isInvariant (ir, p)) secondary
              andalso isCohenMacaulay)
        | MathError.Undetermined _ => check (t3, "A3 secondaryInvariants decided", false)

      (* Explicit Singular cross-check: Vandermonde syzygy Delta^2 = disc(e1, e2, e3) *)
      val e1 = mpQ (sp, [(1,[1,0,0]), (1,[0,1,0]), (1,[0,0,1])])
      val e2 = mpQ (sp, [(1,[1,1,0]), (1,[1,0,1]), (1,[0,1,1])])
      val e3 = mpQ (sp, [(1,[1,1,1])])
      val delta =
        mpQ (sp, [(1,[2,0,1]), (~1,[2,1,0]), (1,[1,2,0]), (~1,[0,2,1]), (1,[0,1,2]), (~1,[1,0,2])])
      val t5 =
        case IR.algebraRelations bdg (ir, [e1, e2, e3, delta]) of
          MathError.Decided {spec = relSpec, relations} =>
            let
              (* Singular: y1^2*y2^2 - 4*y1^3*y3 - 4*y2^3 + 18*y1*y2*y3 - 27*y3^2 - y4^2 *)
              val expectRel =
                mpQ (relSpec,
                  [(1,[2,2,0,0]), (~4,[3,0,1,0]), (~4,[0,3,0,0]),
                   (18,[1,1,1,0]), (~27,[0,0,2,0]), (~1,[0,0,0,2])])
              val ok =
                List.length relations = 1
                andalso polyMonicCmp ratF (List.hd relations, expectRel)
                andalso MP.isZero (evalRelAtInvars (ratR, sp, List.hd relations, [e1, e2, e3, delta]))
            in
              check (t4, "A3 Vandermonde syzygy exact match to Singular", ok)
            end
        | MathError.Undetermined _ => check (t4, "A3 Vandermonde algebraRelations decided", false)

      (* Computed fundamental invariants & syzygy relation *)
      val t6 =
        case IR.fundamentalInvariants bdg ir of
          MathError.Decided fund =>
            let
              val tA = check (t5, "A3 fundamentalInvariants degs [1,2,3,3]", degsOf fund = [1, 2, 3, 3])
            in
              case IR.algebraRelations bdg (ir, fund) of
                MathError.Decided {relations, ...} =>
                  check (tA, "A3 fundamental syzygy count=1 & vanishes on invars",
                    List.length relations = 1
                    andalso MP.isZero (evalRelAtInvars (ratR, sp, List.hd relations, fund)))
              | MathError.Undetermined _ => check (tA, "A3 fundamental algebraRelations decided", false)
            end
        | MathError.Undetermined _ => check (t5, "A3 fundamentalInvariants decided", false)
    in
      t6
    end

  (* ====================================================================== *)
  (* 4. D4 and C4 Matrix Groups in GL_2(Q) (Singular finvar.lib cross-check)*)
  (* ====================================================================== *)
  fun testD4AndC4 (t0 : tally) : tally =
    let
      val ratF = RC.ratFieldCtx
      val ratR = #ring ratF
      val sp = mkSpec ["x", "y"]
      val r4 = matQ [[0, 1], [~1, 0]]
      val ref2 = matQ [[1, 0], [0, ~1]]

      (* D4 (order 8, reflection group) *)
      val irD4 = IR.init (ratF, sp, IR.MatrixGroup [r4, ref2])
      val t1 = check (t0, "D4 groupOrder = 8", IR.groupOrderOpt bdg irD4 = SOME (z 8))
      val t2 =
        case IR.molienSeries bdg irD4 of
          MathError.Decided rf =>
            (* Singular: 1 / (t^6 - t^4 - t^2 + 1) *)
            check (t1, "D4 Molien exact match to Singular",
              equalRatFunc (rf, [1], [1, 0, ~1, 0, ~1, 0, 1]))
        | MathError.Undetermined _ => check (t1, "D4 Molien decided", false)
      val (t3, d4Prims) =
        case IR.primaryInvariants bdg irD4 of
          MathError.Decided ps =>
            (check (t2, "D4 primaryInvariants degs [2,4] & HSOP",
               degsOf ps = [2, 4]
               andalso List.all (fn p => IR.isInvariant (irD4, p)) ps
               andalso isZeroDimHsop (bdg, ratF, sp, ps)), ps)
        | MathError.Undetermined _ => (check (t2, "D4 primaryInvariants decided", false), [])
      val t4 =
        case IR.secondaryInvariants bdg (irD4, d4Prims) of
          MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
            check (t3, "D4 secondary = [1], irred = [], CM = true",
              degsOf secondary = [0] andalso List.null irreducibleSecondary andalso isCohenMacaulay)
        | MathError.Undetermined _ => check (t3, "D4 secondaryInvariants decided", false)
      val t5 =
        case IR.fundamentalInvariants bdg irD4 of
          MathError.Decided fund =>
            check (t4, "D4 fundamentalInvariants degs [2,4]", degsOf fund = [2, 4])
        | MathError.Undetermined _ => check (t4, "D4 fundamentalInvariants decided", false)

      (* C4 (order 4) *)
      val irC4 = IR.init (ratF, sp, IR.MatrixGroup [r4])
      val t6 = check (t5, "C4 groupOrder = 4", IR.groupOrderOpt bdg irC4 = SOME (z 4))
      val t7 =
        case IR.molienSeries bdg irC4 of
          MathError.Decided rf =>
            (* Singular: (t^4 + 1) / (t^6 - t^4 - t^2 + 1) *)
            check (t6, "C4 Molien exact match to Singular",
              equalRatFunc (rf, [1, 0, 0, 0, 1], [1, 0, ~1, 0, ~1, 0, 1]))
        | MathError.Undetermined _ => check (t6, "C4 Molien decided", false)
      val (t8, c4Prims) =
        case IR.primaryInvariants bdg irC4 of
          MathError.Decided ps =>
            (check (t7, "C4 primaryInvariants degs [2,4] & HSOP",
               degsOf ps = [2, 4]
               andalso List.all (fn p => IR.isInvariant (irC4, p)) ps
               andalso isZeroDimHsop (bdg, ratF, sp, ps)), ps)
        | MathError.Undetermined _ => (check (t7, "C4 primaryInvariants decided", false), [])
      val t9 =
        case IR.secondaryInvariants bdg (irC4, c4Prims) of
          MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
            check (t8, "C4 secondary degs [0,4], irred [4], CM = true",
              degsOf secondary = [0, 4]
              andalso degsOf irreducibleSecondary = [4]
              andalso List.all (fn p => IR.isInvariant (irC4, p)) secondary
              andalso isCohenMacaulay)
        | MathError.Undetermined _ => check (t8, "C4 secondaryInvariants decided", false)

      (* Explicit Singular cross-check for C4 syzygy: y1^2*y2 - 4*y2^2 - y3^2 *)
      val c1 = mpQ (sp, [(1,[2,0]), (1,[0,2])])
      val c2 = mpQ (sp, [(1,[2,2])])
      val cs = mpQ (sp, [(1,[3,1]), (~1,[1,3])])
      val t10 =
        case IR.algebraRelations bdg (irC4, [c1, c2, cs]) of
          MathError.Decided {spec = relSpec, relations} =>
            let
              val expectRel = mpQ (relSpec, [(1,[2,1,0]), (~4,[0,2,0]), (~1,[0,0,2])])
            in
              check (t9, "C4 quadratic syzygy exact match to Singular",
                List.length relations = 1
                andalso polyMonicCmp ratF (List.hd relations, expectRel)
                andalso MP.isZero (evalRelAtInvars (ratR, sp, List.hd relations, [c1, c2, cs])))
            end
        | MathError.Undetermined _ => check (t9, "C4 algebraRelations decided", false)

      val t11 =
        case IR.fundamentalInvariants bdg irC4 of
          MathError.Decided fund =>
            let
              val tA = check (t10, "C4 fundamentalInvariants degs [2,4,4]", degsOf fund = [2, 4, 4])
            in
              case IR.algebraRelations bdg (irC4, fund) of
                MathError.Decided {relations, ...} =>
                  check (tA, "C4 fundamental syzygy count=1 & vanishes",
                    List.length relations = 1
                    andalso MP.isZero (evalRelAtInvars (ratR, sp, List.hd relations, fund)))
              | MathError.Undetermined _ => check (tA, "C4 fundamental algebraRelations decided", false)
            end
        | MathError.Undetermined _ => check (t10, "C4 fundamentalInvariants decided", false)
    in
      t11
    end

  (* ====================================================================== *)
  (* 5. Non-Modular Positive Characteristic (F_5 Cyclotomic & Brauer Lift)  *)
  (* ====================================================================== *)
  fun testNonModularFp (t0 : tally) : tally =
    let
      val f5 = FF.init (z 5, 1)
      val f5Ctx = FF.fieldCtx f5
      val sp = mkSpec ["x", "y"]
      (* C4 rotation over F_5 (5 does not divide 4) *)
      val r4 = matField f5Ctx [[0, 1], [4, 0]]
      val irRot = IR.init (f5Ctx, sp, IR.MatrixGroup [r4])
      val t1 = check (t0, "C4/F5 isModular = false", not (IR.isModular bdg irRot))
      val t2 =
        case IR.molienSeries bdg irRot of
          MathError.Decided rf =>
            check (t1, "C4/F5 Molien via cyclotomic lift matches Q",
              equalRatFunc (rf, [1, 0, 0, 0, 1], [1, 0, ~1, 0, ~1, 0, 1]))
        | MathError.Undetermined _ => check (t1, "C4/F5 Molien decided", false)

      (* Scalar C4 = <diag(2, 2)> over F_5: eigenvalues split in F_5, exercises Brauer lift!
         Molien = (1 + 3 t^4) / (1 - t^4)^2 = (1 + 3 t^4) / (1 - 2 t^4 + t^8) *)
      val sc4 = matField f5Ctx [[2, 0], [0, 2]]
      val irSc = IR.init (f5Ctx, sp, IR.MatrixGroup [sc4])
      val t3 =
        case IR.molienSeries bdg irSc of
          MathError.Decided rf =>
            check (t2, "scalar C4/F5 Brauer-lifted Molien = (1+3t^4)/(1-t^4)^2",
              equalRatFunc (rf, [1, 0, 0, 0, 3], [1, 0, 0, 0, ~2, 0, 0, 0, 1]))
        | MathError.Undetermined _ => check (t2, "scalar C4/F5 Molien decided", false)
      val t4 =
        case IR.invariantsOfDegree bdg (irSc, 4) of
          MathError.Decided bs => check (t3, "scalar C4/F5 dim(deg 4) = 5", List.length bs = 5)
        | MathError.Undetermined _ => check (t3, "scalar C4/F5 deg 4 decided", false)
    in
      t4
    end

  (* ====================================================================== *)
  (* 6. Modular Finite Groups (CM and Non-CM!) - Singular Cross-Checks      *)
  (* ====================================================================== *)
  fun testModularGroups (t0 : tally) : tally =
    let
      (* 6a. C2 swap on F2[x, y] *)
      val f2Ctx = #field RC.gf2FiniteFieldCtx
      val sp2 = mkSpec ["x", "y"]
      val swap = matField f2Ctx [[0, 1], [1, 0]]
      val irC2 = IR.init (f2Ctx, sp2, IR.MatrixGroup [swap])
      val t1 = check (t0, "C2/F2 isModular = true", IR.isModular bdg irC2)
      val t2 = check (t1, "C2/F2 groupOrder = 2", IR.groupOrderOpt bdg irC2 = SOME (z 2))
      val t3 = expectMathError (t2, "C2/F2 molienSeries Unsupported", MathError.Unsupported,
                 fn () => IR.molienSeries bdg irC2)
      val t4 = expectMathError (t3, "C2/F2 reynoldsOperator Domain", MathError.Domain,
                 fn () => IR.reynoldsOperator bdg (irC2, mpField f2Ctx (sp2, [(1,[1,0])])))
      val t5 = expectMathError (t4, "C2/F2 reductiveInvariants Unsupported", MathError.Unsupported,
                 fn () => IR.reductiveInvariants bdg irC2)
      val (t6, c2Prims) =
        case IR.primaryInvariants bdg irC2 of
          MathError.Decided ps =>
            (check (t5, "C2/F2 primaries degs [1,2] & HSOP",
               degsOf ps = [1, 2]
               andalso List.all (fn p => IR.isInvariant (irC2, p)) ps
               andalso isZeroDimHsop (bdg, f2Ctx, sp2, ps)), ps)
        | MathError.Undetermined _ => (check (t5, "C2/F2 primaries decided", false), [])
      val t7 =
        case IR.secondaryInvariants bdg (irC2, c2Prims) of
          MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
            check (t6, "C2/F2 secondary = [1], irred = [], CM = true",
              degsOf secondary = [0] andalso List.null irreducibleSecondary andalso isCohenMacaulay)
        | MathError.Undetermined _ => check (t6, "C2/F2 secondary decided", false)

      (* 6b. C3 unipotent on F3[x, y, z] (CM modular!) - Singular cross-check *)
      val f3 = FF.init (z 3, 1)
      val f3Ctx = FF.fieldCtx f3
      val sp3 = mkSpec ["x", "y", "z"]
      val u3 = matField f3Ctx [[1, 1, 0], [0, 1, 1], [0, 0, 1]]
      val irC3 = IR.init (f3Ctx, sp3, IR.MatrixGroup [u3])
      val t8 = check (t7, "C3/F3 isModular = true", IR.isModular bdg irC3)
      val t9 = check (t8, "C3/F3 groupOrder = 3", IR.groupOrderOpt bdg irC3 = SOME (z 3))
      val c3Dims =
        List.tabulate (4, fn d =>
          case IR.invariantsOfDegree bdg (irC3, d) of
            MathError.Decided bs =>
              if List.all (fn p => IR.isInvariant (irC3, p)) bs then List.length bs else ~1
          | MathError.Undetermined _ => ~2)
      val t10 = check (t9, "C3/F3 invariantsOfDegree dims 0..3 = [1,1,2,4]", c3Dims = [1, 1, 2, 4])
      val (t11, c3Prims) =
        case IR.primaryInvariants bdg irC3 of
          MathError.Decided ps =>
            (check (t10, "C3/F3 primaries degs [1,2,3] & HSOP (Singular match)",
               degsOf ps = [1, 2, 3]
               andalso List.all (fn p => IR.isInvariant (irC3, p)) ps
               andalso isZeroDimHsop (bdg, f3Ctx, sp3, ps)), ps)
        | MathError.Undetermined _ => (check (t10, "C3/F3 primaries decided", false), [])
      val t12 =
        case IR.secondaryInvariants bdg (irC3, c3Prims) of
          MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
            check (t11, "C3/F3 secondary degs [0,3], irred [3], CM = true (Singular match)",
              degsOf secondary = [0, 3]
              andalso degsOf irreducibleSecondary = [3]
              andalso List.all (fn p => IR.isInvariant (irC3, p)) secondary
              andalso isCohenMacaulay)
        | MathError.Undetermined _ => check (t11, "C3/F3 secondary decided", false)

      (* 6c. C3 on 2*V2 over F3[x1, x2, y1, y2]: reducible secondary s3 = s2^2! *)
      val sp4a = mkSpec ["x1", "x2", "y1", "y2"]
      val g3_2v2 = matField f3Ctx [[1, 0, 0, 0], [1, 1, 0, 0], [0, 0, 1, 0], [0, 0, 1, 1]]
      val irC3_4 = IR.init (f3Ctx, sp4a, IR.MatrixGroup [g3_2v2])
      val (t13, c34Prims) =
        case IR.primaryInvariants bdg irC3_4 of
          MathError.Decided ps =>
            (check (t12, "C3 on 2*V2/F3 primaries degs [1,1,3,3] & HSOP (Singular match)",
               degsOf ps = [1, 1, 3, 3]
               andalso List.all (fn p => IR.isInvariant (irC3_4, p)) ps
               andalso isZeroDimHsop (bdg, f3Ctx, sp4a, ps)), ps)
        | MathError.Undetermined _ => (check (t12, "C3 on 2*V2/F3 primaries decided", false), [])
      val t14 =
        case IR.secondaryInvariants bdg (irC3_4, c34Prims) of
          MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
            check (t13, "C3 on 2*V2/F3 secondary [0,2,4], irred [2] (reducible s^2!), CM = true",
              degsOf secondary = [0, 2, 4]
              andalso degsOf irreducibleSecondary = [2]
              andalso isCohenMacaulay)
        | MathError.Undetermined _ => check (t13, "C3 on 2*V2/F3 secondary decided", false)

      (* 6d. Bertin (1967) Classic NON-COHEN-MACAULAY Example: C4 cyclic perm on F2[x,y,z,w] *)
      val sp4 = mkSpec ["x", "y", "z", "w"]
      val c4Perm = Perm.fromCycles (4, [[1, 2, 3, 4]])
      val irBertin = IR.init (f2Ctx, sp4, IR.PermGroup [c4Perm])
      val t15 = check (t14, "Bertin C4/F2 isModular = true", IR.isModular bdg irBertin)
      val t16 = check (t15, "Bertin C4/F2 groupOrder = 4", IR.groupOrderOpt bdg irBertin = SOME (z 4))
      val (t17, bertPrims) =
        case IR.primaryInvariants bdg irBertin of
          MathError.Decided ps =>
            (check (t16, "Bertin C4/F2 primaries degs [1,2,2,4] & HSOP (Singular match)",
               degsOf ps = [1, 2, 2, 4]
               andalso List.all (fn p => IR.isInvariant (irBertin, p)) ps
               andalso isZeroDimHsop (bdg, f2Ctx, sp4, ps)), ps)
        | MathError.Undetermined _ => (check (t16, "Bertin C4/F2 primaries decided", false), [])
      val t18 =
        case IR.secondaryInvariants bdg (irBertin, bertPrims) of
          MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
            (* Singular finvar.lib: 5 secondaries of degrees [0, 3, 3, 4, 5], freeRank = 16/4 = 4 => NON-CM! *)
            check (t17, "Bertin C4/F2 5 secondaries [0,3,3,4,5], 4 irred, isCohenMacaulay = false!",
              degsOf secondary = [0, 3, 3, 4, 5]
              andalso degsOf irreducibleSecondary = [3, 3, 4, 5]
              andalso List.all (fn p => IR.isInvariant (irBertin, p)) secondary
              andalso not isCohenMacaulay)
        | MathError.Undetermined _ => check (t17, "Bertin C4/F2 secondaryInvariants decided", false)

      (* 6e. V4 matrix group on F2[x,y,z,w] - Singular cross-check *)
      val k1 = matField f2Ctx [[1, 0, 0, 0], [0, 1, 0, 0], [1, 0, 1, 0], [0, 1, 0, 1]]
      val k2 = matField f2Ctx [[1, 0, 0, 0], [0, 1, 0, 0], [0, 1, 1, 0], [1, 0, 0, 1]]
      val irV4 = IR.init (f2Ctx, sp4, IR.MatrixGroup [k1, k2])
      val t19 = check (t18, "V4/F2^4 groupOrder = 4 & isModular",
                  IR.groupOrderOpt bdg irV4 = SOME (z 4) andalso IR.isModular bdg irV4)
      val t20 =
        case IR.primaryInvariants bdg irV4 of
          MathError.Decided ps =>
            (case IR.secondaryInvariants bdg (irV4, ps) of
               MathError.Decided {secondary, isCohenMacaulay, ...} =>
                 check (t19, "V4/F2^4 primaries [1,1,2,4], secondaries [0,3], CM = true (Singular match)",
                   degsOf ps = [1, 1, 2, 4]
                   andalso degsOf secondary = [0, 3]
                   andalso isCohenMacaulay)
             | MathError.Undetermined _ => check (t19, "V4/F2^4 secondary decided", false))
        | MathError.Undetermined _ => check (t19, "V4/F2^4 primaries decided", false)
    in
      t20
    end

  (* ====================================================================== *)
  (* 7. Torus Actions (Hilbert Basis, Derksen Ideal, Binomial Syzygy)       *)
  (* ====================================================================== *)
  fun testTorus (t0 : tally) : tally =
    let
      val ratF = RC.ratFieldCtx
      val ratR = #ring ratF
      val sp = mkSpec ["x", "y", "z", "w"]
      val w1 = Vector.fromList [Vector.fromList [z 1, z ~1, z 2, z ~2]]
      val ir = IR.init (ratF, sp, IR.TorusAction w1)
      val t1 = check (t0, "Torus isFiniteGroup = false, groupOrder = NONE, isModular = false",
                 not (IR.isFiniteGroup ir)
                 andalso IR.groupOrderOpt bdg ir = NONE
                 andalso not (IR.isModular bdg ir))
      val t2 = expectMathError (t1, "Torus molienSeries Unsupported", MathError.Unsupported,
                 fn () => IR.molienSeries bdg ir)
      val t3 = expectMathError (t2, "Torus reynoldsOperator Unsupported", MathError.Unsupported,
                 fn () => IR.reynoldsOperator bdg (ir, mpQ (sp, [(1,[1,1,0,0])])))

      val mXY = mpQ (sp, [(1,[1,1,0,0])])
      val mZW = mpQ (sp, [(1,[0,0,1,1])])
      val mX2W = mpQ (sp, [(1,[2,0,0,1])])
      val mY2Z = mpQ (sp, [(1,[0,2,1,0])])
      val t4 = check (t3, "Torus isInvariant checks",
                 IR.isInvariant (ir, mXY)
                 andalso IR.isInvariant (ir, mZW)
                 andalso IR.isInvariant (ir, mX2W)
                 andalso IR.isInvariant (ir, mY2Z)
                 andalso not (IR.isInvariant (ir, mpQ (sp, [(1,[1,0,0,0])])))
                 andalso not (IR.isInvariant (ir, mpQ (sp, [(1,[1,0,1,0])]))))

      (* Homogeneous dims d = 0..4: [1, 0, 2, 2, 3] *)
      val torDims =
        List.tabulate (5, fn d =>
          case IR.invariantsOfDegree bdg (ir, d) of
            MathError.Decided bs => List.length bs
          | MathError.Undetermined _ => ~1)
      val t5 = check (t4, "Torus (1,-1,2,-2) invariantsOfDegree dims 0..4 = [1,0,2,2,3]",
                 torDims = [1, 0, 2, 2, 3])

      (* Fundamental / reductive invariants: exact 4 Hilbert basis monomials *)
      val (t6, fund) =
        case IR.fundamentalInvariants bdg ir of
          MathError.Decided fs =>
            let
              fun has p = List.exists (fn q => MP.equal ratR (p, q)) fs
              val ok = List.length fs = 4 andalso has mXY andalso has mZW andalso has mX2W andalso has mY2Z
            in
              (check (t5, "Torus (1,-1,2,-2) exact Hilbert basis {xy, zw, x^2w, y^2z}", ok), fs)
            end
        | MathError.Undetermined _ => (check (t5, "Torus fundamentalInvariants decided", false), [])

      (* Binomial syzygy relation u1^2 * u2 - u3 * u4 (Singular cross-check) *)
      val t7 =
        case IR.algebraRelations bdg (ir, [mXY, mZW, mX2W, mY2Z]) of
          MathError.Decided {spec = relSpec, relations} =>
            let
              val expectRel = mpQ (relSpec, [(1,[2,1,0,0]), (~1,[0,0,1,1])])
            in
              check (t6, "Torus (1,-1,2,-2) binomial syzygy u1^2*u2 - u3*u4 matches Singular",
                List.length relations = 1
                andalso polyMonicCmp ratF (List.hd relations, expectRel)
                andalso MP.isZero (evalRelAtInvars (ratR, sp, List.hd relations, [mXY, mZW, mX2W, mY2Z])))
            end
        | MathError.Undetermined _ => check (t6, "Torus algebraRelations decided", false)

      val t8 =
        case IR.algebraRelations bdg (ir, fund) of
          MathError.Decided {relations, ...} =>
            check (t7, "Torus computed fund syzygy count=1 & vanishes",
              List.length relations = 1
              andalso MP.isZero (evalRelAtInvars (ratR, sp, List.hd relations, fund)))
        | MathError.Undetermined _ => check (t7, "Torus computed fund algebraRelations decided", false)

      (* Derksen ideal of Torus (1,-1,2,-2): check setting y=0 yields all 4 Hilbert basis monomials *)
      val t9 =
        case IR.derksenIdeal bdg ir of
          MathError.Decided dGens =>
            let
              fun projYZero p =
                let
                  val ts =
                    List.mapPartial (fn (c, mo) =>
                      if Vector.sub (mo, 4) = 0 andalso Vector.sub (mo, 5) = 0
                         andalso Vector.sub (mo, 6) = 0 andalso Vector.sub (mo, 7) = 0
                      then SOME (c, Vector.tabulate (4, fn i => Vector.sub (mo, i)))
                      else NONE) (MP.toTerms p)
                in
                  MP.fromTerms ratR (sp, ts)
                end
              val nullGens = List.filter (fn p => not (MP.isZero p)) (List.map projYZero dGens)
              fun hasNull p = List.exists (fn q => polyMonicCmp ratF (p, q)) nullGens
            in
              check (t8, "Torus Derksen ideal D|_{y=0} contains {xy, zw, x^2w, y^2z} (Singular match)",
                hasNull mXY andalso hasNull mZW andalso hasNull mX2W andalso hasNull mY2Z)
            end
        | MathError.Undetermined _ => check (t8, "Torus derksenIdeal decided", false)

      (* Positive-weight torus has only constant invariants (empty fundamental list) *)
      val sp2 = mkSpec ["x", "y"]
      val irPos = IR.init (ratF, sp2, IR.TorusAction (Vector.fromList [Vector.fromList [z 1, z 2]]))
      val t10 =
        case IR.reductiveInvariants bdg irPos of
          MathError.Decided fs => check (t9, "Positive-weight torus has [] non-constant invariants", List.null fs)
        | MathError.Undetermined _ => check (t9, "Positive-weight torus decided", false)
    in
      t10
    end

  (* ====================================================================== *)
  (* 8. SL_2 Derksen Algorithm (Binary Quadratic, Lie/Unipotent, 2*V1, Cubic) *)
  (* ====================================================================== *)
  fun testSL2Derksen (t0 : tally) : tally =
    let
      val ratF = RC.ratFieldCtx
      val sp3 = mkSpec ["a", "b", "c"]
      val disc2 = mpQ (sp3, [(1,[0,2,0]), (~4,[1,0,1])]) (* b^2 - 4ac *)

      (* 8a. Canonical SL_2 binary quadratic (reps = []) *)
      val irQuad = IR.init (ratF, sp3, IR.SLAction {dim = 2, reps = []})
      val t1 = check (t0, "SL2 binary quad isFiniteGroup = false, groupOrder = NONE",
                 not (IR.isFiniteGroup irQuad) andalso IR.groupOrderOpt bdg irQuad = NONE)
      val t2 = check (t1, "SL2 binary quad isInvariant(b^2 - 4ac) = true, isInvariant(ac) = false",
                 IR.isInvariant (irQuad, disc2)
                 andalso not (IR.isInvariant (irQuad, mpQ (sp3, [(1,[1,0,1])]))))
      val t3 =
        case IR.invariantsOfDegree bdg (irQuad, 2) of
          MathError.Decided bs =>
            check (t2, "SL2 binary quad invariantsOfDegree 2 = [b^2 - 4ac]",
              List.length bs = 1 andalso polyMonicCmp ratF (List.hd bs, disc2))
        | MathError.Undetermined _ => check (t2, "SL2 binary quad deg 2 decided", false)
      val t4 =
        case IR.derksenIdeal bdg irQuad of
          MathError.Decided ds =>
            let
              (* Singular: b^2 - 4ac - (y2^2 - 4*y1*y3) *)
              val ok =
                List.length ds = 1
                andalso
                let
                  val d0 = List.hd ds
                  val expectD =
                    MP.fromTerms (#ring ratF) (MP.spec d0,
                      [(qi 1, mkM [0,2,0,0,0,0]), (qi ~4, mkM [1,0,1,0,0,0]),
                       (qi ~1, mkM [0,0,0,0,2,0]), (qi 4, mkM [0,0,0,1,0,1])])
                in
                  polyMonicCmp ratF (d0, expectD)
                end
            in
              check (t3, "SL2 binary quad derksenIdeal matches Singular Dsl[1]", ok)
            end
        | MathError.Undetermined _ => check (t3, "SL2 binary quad derksenIdeal decided", false)
      val t5 =
        case IR.reductiveInvariants bdg irQuad of
          MathError.Decided fs =>
            check (t4, "SL2 binary quad reductiveInvariants = [b^2 - 4ac]",
              List.length fs = 1 andalso polyMonicCmp ratF (List.hd fs, disc2))
        | MathError.Undetermined _ => check (t4, "SL2 binary quad reductiveInvariants decided", false)

      (* 8b. Explicit Lie algebra sl_2 triple reps = [M_E, M_F, M_H] -> Bruhat Derksen! *)
      val mE = matQ [[0, 0, 0], [1, 0, 0], [0, 2, 0]]
      val mF = matQ [[0, 2, 0], [0, 0, 1], [0, 0, 0]]
      val mH = matQ [[2, 0, 0], [0, 0, 0], [0, 0, ~2]]
      val irQuadLie = IR.init (ratF, sp3, IR.SLAction {dim = 2, reps = [mE, mF, mH]})
      val t6 =
        case IR.fundamentalInvariants bdg irQuadLie of
          MathError.Decided fs =>
            check (t5, "SL2 Lie reps Bruhat Derksen -> [b^2 - 4ac]",
              List.length fs = 1 andalso polyMonicCmp ratF (List.hd fs, disc2))
        | MathError.Undetermined _ => check (t5, "SL2 Lie reps decided", false)

      (* 8c. Explicit unipotent group reps = [exp(M_E), exp(M_F)] -> matLogUnipotent + Bruhat Derksen! *)
      val uE = matQ [[1, 0, 0], [1, 1, 0], [1, 2, 1]]
      val uF = matQ [[1, 2, 1], [0, 1, 1], [0, 0, 1]]
      val irQuadUnip = IR.init (ratF, sp3, IR.SLAction {dim = 2, reps = [uE, uF]})
      val t7 =
        case IR.reductiveInvariants bdg irQuadUnip of
          MathError.Decided fs =>
            check (t6, "SL2 unipotent reps -> [b^2 - 4ac]",
              List.length fs = 1 andalso polyMonicCmp ratF (List.hd fs, disc2))
        | MathError.Undetermined _ => check (t6, "SL2 unipotent reps decided", false)

      (* 8d. SL_2 on two copies of K^2 via block-diagonal Lie reps -> det(x1*y2 - y1*x2) *)
      val sp4v = mkSpec ["x1", "y1", "x2", "y2"]
      val e2 = matQ [[0, 0, 0, 0], [1, 0, 0, 0], [0, 0, 0, 0], [0, 0, 1, 0]]
      val f2 = matQ [[0, 1, 0, 0], [0, 0, 0, 0], [0, 0, 0, 1], [0, 0, 0, 0]]
      val h2 = matQ [[1, 0, 0, 0], [0, ~1, 0, 0], [0, 0, 1, 0], [0, 0, 0, ~1]]
      val irTwoVec = IR.init (ratF, sp4v, IR.SLAction {dim = 2, reps = [e2, f2, h2]})
      val det2 = mpQ (sp4v, [(1,[1,0,0,1]), (~1,[0,1,1,0])])
      val t8 =
        case IR.reductiveInvariants bdg irTwoVec of
          MathError.Decided fs =>
            check (t7, "SL2 on K^2 (+) K^2 Bruhat Derksen -> [x1*y2 - y1*x2]",
              List.length fs = 1 andalso polyMonicCmp ratF (List.hd fs, det2))
        | MathError.Undetermined _ => check (t7, "SL2 on K^2 (+) K^2 decided", false)

      (* 8e. SL_2 binary cubic form a*X^3 + b*X^2*Y + c*X*Y^2 + d*Y^3 -> cubic discriminant *)
      val sp4c = mkSpec ["a", "b", "c", "d"]
      val irCubic = IR.init (ratF, sp4c, IR.SLAction {dim = 2, reps = []})
      (* Singular: b^2*c^2 - 4*a*c^3 - 4*b^3*d + 18*a*b*c*d - 27*a^2*d^2 *)
      val disc3 =
        mpQ (sp4c,
          [(1,[0,2,2,0]), (~4,[1,0,3,0]), (~4,[0,3,0,1]), (18,[1,1,1,1]), (~27,[2,0,0,2])])
      val t9 = check (t8, "SL2 binary cubic isInvariant(disc3)", IR.isInvariant (irCubic, disc3))
      val t10 =
        case (IR.invariantsOfDegree bdg (irCubic, 2), IR.invariantsOfDegree bdg (irCubic, 4)) of
          (MathError.Decided b2, MathError.Decided b4) =>
            check (t9, "SL2 binary cubic deg 2 = [], deg 4 = [disc3] (Singular match)",
              List.null b2 andalso List.length b4 = 1 andalso polyMonicCmp ratF (List.hd b4, disc3))
        | _ => check (t9, "SL2 binary cubic deg 2 & 4 decided", false)

      (* 8f. SL_2 primaryInvariants & secondaryInvariants on binary quadratic *)
      val t11 =
        case IR.primaryInvariants bdg irQuad of
          MathError.Decided ps =>
            let
              val tA = check (t10, "SL2 binary quad primaryInvariants = [b^2 - 4ac]",
                         List.length ps = 1 andalso polyMonicCmp ratF (List.hd ps, disc2))
            in
              case IR.secondaryInvariants bdg (irQuad, ps) of
                MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
                  check (tA, "SL2 binary quad secondary = [1], irred = [], CM = true",
                    degsOf secondary = [0] andalso List.null irreducibleSecondary andalso isCohenMacaulay)
              | MathError.Undetermined _ => check (tA, "SL2 binary quad secondary decided", false)
            end
        | MathError.Undetermined _ => check (t10, "SL2 binary quad primaryInvariants decided", false)

      (* 8g. SL_2 on Sym^2(K^2) (+) K^2 (5 vars: a,b,c,x,y) -> 2 invariants [b^2-4ac, c*x^2-b*x*y+a*y^2] *)
      val sp5sl = mkSpec ["a", "b", "c", "x", "y"]
      val e5 = matQ [
        [0, 0, 0, 0, 0],
        [1, 0, 0, 0, 0],
        [0, 2, 0, 0, 0],
        [0, 0, 0, 0, 0],
        [0, 0, 0, 1, 0]
      ]
      val f5 = matQ [
        [0, 2, 0, 0, 0],
        [0, 0, 1, 0, 0],
        [0, 0, 0, 0, 0],
        [0, 0, 0, 0, 1],
        [0, 0, 0, 0, 0]
      ]
      val h5 = matQ [
        [2, 0, 0, 0, 0],
        [0, 0, 0, 0, 0],
        [0, 0, ~2, 0, 0],
        [0, 0, 0, 1, 0],
        [0, 0, 0, 0, ~1]
      ]
      val irSym2Vec = IR.init (ratF, sp5sl, IR.SLAction {dim = 2, reps = [e5, f5, h5]})
      val inv5a = mpQ (sp5sl, [(1,[0,2,0,0,0]), (~4,[1,0,1,0,0])])
      val inv5b = mpQ (sp5sl, [(1,[0,0,1,2,0]), (~1,[0,1,0,1,1]), (1,[1,0,0,0,2])])
      val t12 =
        case IR.reductiveInvariants bdg irSym2Vec of
          MathError.Decided fs =>
            let
              fun has p = List.exists (fn q => polyMonicCmp ratF (p, q)) fs
            in
              check (t11, "SL2 Sym^2 (+) K^2 Bruhat Derksen -> [b^2-4ac, c*x^2-b*x*y+a*y^2] (Singular match)",
                List.length fs = 2 andalso has inv5a andalso has inv5b)
            end
        | MathError.Undetermined _ => check (t11, "SL2 Sym^2 (+) K^2 decided", false)

      (* 8h. SL_2 standard 2D rep (no non-constant invariants) *)
      val sp2 = mkSpec ["x", "y"]
      val irStd2 = IR.init (ratF, sp2, IR.SLAction {dim = 2, reps = []})
      val t13 =
        case IR.reductiveInvariants bdg irStd2 of
          MathError.Decided fs => check (t12, "SL2 standard 2D rep has [] non-constant invariants", List.null fs)
        | MathError.Undetermined _ => check (t12, "SL2 standard 2D rep decided", false)
    in
      t13
    end

  (* ====================================================================== *)
  (* 9. Extended Cross-Checks: S4, C6, Q(i), 2D Torus, C2/3V2 Non-CM,       *)
  (*    Finite Derksen Ideal, Trivial Group                                 *)
  (* ====================================================================== *)
  fun testExtended (t0 : tally) : tally =
    let
      val ratF = RC.ratFieldCtx
      val ratR = #ring ratF

      (* 9a. S4 (order 24) Molien & primary invariants (Singular cross-check) *)
      val sp4 = mkSpec ["x", "y", "z", "w"]
      val s4g1 = Perm.fromCycles (4, [[1, 2]])
      val s4g2 = Perm.fromCycles (4, [[1, 2, 3, 4]])
      val irS4 = IR.init (ratF, sp4, IR.PermGroup [s4g1, s4g2])
      val t1 = check (t0, "S4 groupOrder = 24", IR.groupOrderOpt bdg irS4 = SOME (z 24))
      val t2 =
        case IR.molienSeries bdg irS4 of
          MathError.Decided rf =>
            (* Singular: 1 / (t^10 - t^9 - t^8 + 2t^5 - t^2 - t + 1) *)
            check (t1, "S4 Molien exact match to Singular",
              equalRatFunc (rf, [1], [1, ~1, ~1, 0, 0, 2, 0, 0, ~1, ~1, 1]))
        | MathError.Undetermined _ => check (t1, "S4 Molien decided", false)
      val t3 =
        case IR.primaryInvariants bdg irS4 of
          MathError.Decided ps =>
            check (t2, "S4 primaryInvariants degs [1,2,3,4] & HSOP",
              degsOf ps = [1, 2, 3, 4]
              andalso List.all (fn p => IR.isInvariant (irS4, p)) ps
              andalso isZeroDimHsop (bdg, ratF, sp4, ps))
        | MathError.Undetermined _ => check (t2, "S4 primaryInvariants decided", false)

      (* 9b. C6 in GL_2(Q) (Singular cross-check) *)
      val sp2 = mkSpec ["x", "y"]
      val g6 = matQ [[1, ~1], [1, 0]]
      val irC6 = IR.init (ratF, sp2, IR.MatrixGroup [g6])
      val t4 = check (t3, "C6 groupOrder = 6", IR.groupOrderOpt bdg irC6 = SOME (z 6))
      val t5 =
        case IR.molienSeries bdg irC6 of
          MathError.Decided rf =>
            (* Singular: (t^6 + 1) / (t^8 - t^6 - t^2 + 1) *)
            check (t4, "C6 Molien exact match to Singular",
              equalRatFunc (rf, [1, 0, 0, 0, 0, 0, 1], [1, 0, ~1, 0, 0, 0, ~1, 0, 1]))
        | MathError.Undetermined _ => check (t4, "C6 Molien decided", false)
      val t6 =
        case IR.primaryInvariants bdg irC6 of
          MathError.Decided ps =>
            (case IR.secondaryInvariants bdg (irC6, ps) of
               MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
                 check (t5, "C6 primaries [2,6], secondaries [0,6], irred [6], CM = true (Singular match)",
                   degsOf ps = [2, 6]
                   andalso degsOf secondary = [0, 6]
                   andalso degsOf irreducibleSecondary = [6]
                   andalso isCohenMacaulay)
             | MathError.Undetermined _ => check (t5, "C6 secondary decided", false))
        | MathError.Undetermined _ => check (t5, "C6 primary decided", false)

      (* 9c. Number field Q(i) = Q[t]/(t^2 + 1): diagonal C4 = <diag(i, -i)> *)
      val qiMod = ratPolyFromInts [1, 0, 1] (* t^2 + 1 *)
      val qiField = PC.algExtFieldCtx ratF (qiMod, "i")
      val qiRing = #ring qiField
      val iElem = Vector.fromList [R.zero, R.one]
      val negIElem = #neg qiRing iElem
      val zeroQi = #zero qiRing
      val diagC4 = Vector.fromList [
        Vector.fromList [iElem, zeroQi],
        Vector.fromList [zeroQi, negIElem]
      ]
      val irQi = IR.init (qiField, sp2, IR.MatrixGroup [diagC4])
      val t7 = check (t6, "Q(i) diag(i,-i) groupOrder = 4", IR.groupOrderOpt bdg irQi = SOME (z 4))
      val t8 =
        case IR.molienSeries bdg irQi of
          MathError.Decided rf =>
            (* Conjugate over Q(i) to real rotation C4: same Molien (1+t^4)/(1-t^2-t^4+t^6)! *)
            check (t7, "Q(i) diag(i,-i) Molien via cyclotomic lift matches C4",
              equalRatFunc (rf, [1, 0, 0, 0, 1], [1, 0, ~1, 0, ~1, 0, 1]))
        | MathError.Undetermined _ => check (t7, "Q(i) diag(i,-i) Molien decided", false)
      val t9 =
        case IR.fundamentalInvariants bdg irQi of
          MathError.Decided fund =>
            check (t8, "Q(i) diag(i,-i) fundamentalInvariants degs [2,4,4]",
              degsOf fund = [2, 4, 4] andalso List.all (fn p => IR.isInvariant (irQi, p)) fund)
        | MathError.Undetermined _ => check (t8, "Q(i) diag(i,-i) fundamentalInvariants decided", false)

      (* 9d. 2D Torus G_m^2 with weights [[1,-1,0,1,-1],[0,1,-1,1,-1]] (Singular cross-check) *)
      val sp5 = mkSpec ["x1", "x2", "x3", "x4", "x5"]
      val w2 = Vector.fromList [
        Vector.fromList [z 1, z ~1, z 0, z 1, z ~1],
        Vector.fromList [z 0, z 1, z ~1, z 1, z ~1]
      ]
      val irT2 = IR.init (ratF, sp5, IR.TorusAction w2)
      val mA = mpQ (sp5, [(1,[0,0,0,1,1])]) (* x4*x5 *)
      val mB = mpQ (sp5, [(1,[1,1,1,0,0])]) (* x1*x2*x3 *)
      val mC = mpQ (sp5, [(1,[2,1,0,0,1])]) (* x1^2*x2*x5 *)
      val mD = mpQ (sp5, [(1,[0,1,2,1,0])]) (* x2*x3^2*x4 *)
      val t10 =
        case IR.reductiveInvariants bdg irT2 of
          MathError.Decided fs =>
            let
              fun has p = List.exists (fn q => MP.equal ratR (p, q)) fs
            in
              check (t9, "2D Torus exact 4-element Hilbert basis matches Singular",
                List.length fs = 4 andalso has mA andalso has mB andalso has mC andalso has mD)
            end
        | MathError.Undetermined _ => check (t9, "2D Torus reductiveInvariants decided", false)
      val t11 =
        case IR.primaryInvariants bdg irT2 of
          MathError.Decided ps =>
            check (t10, "2D Torus primaryInvariants Krull dim = 3",
              List.length ps = 3 andalso List.all (fn p => IR.isInvariant (irT2, p)) ps)
        | MathError.Undetermined _ => check (t10, "2D Torus primaryInvariants decided", false)

      (* 9e. 6-variable NON-CM Modular MatrixGroup: C2 on 3*V2 over F2[x1,x2,y1,y2,z1,z2] *)
      val f2Ctx = #field RC.gf2FiniteFieldCtx
      val sp6 = mkSpec ["x1", "x2", "y1", "y2", "z1", "z2"]
      val g3v2 = matField f2Ctx [
        [1, 0, 0, 0, 0, 0],
        [1, 1, 0, 0, 0, 0],
        [0, 0, 1, 0, 0, 0],
        [0, 0, 1, 1, 0, 0],
        [0, 0, 0, 0, 1, 0],
        [0, 0, 0, 0, 1, 1]
      ]
      val ir3V2 = IR.init (f2Ctx, sp6, IR.MatrixGroup [g3v2])
      val t12 = check (t11, "C2 on 3*V2/F2^6 isModular & order 2",
                  IR.isModular bdg ir3V2 andalso IR.groupOrderOpt bdg ir3V2 = SOME (z 2))
      val t13 =
        case IR.primaryInvariants bdg ir3V2 of
          MathError.Decided ps =>
            (case IR.secondaryInvariants bdg (ir3V2, ps) of
               MathError.Decided {secondary, irreducibleSecondary, isCohenMacaulay, ...} =>
                 (* Singular: primaries [1,1,1,2,2,2], 5 secondaries [0,2,2,2,3], freeRank = 8/2 = 4 => NON-CM! *)
                 check (t12, "C2 on 3*V2/F2^6 primaries [1,1,1,2,2,2], 5 secondaries [0,2,2,2,3], NON-CM (Singular match)",
                   degsOf ps = [1, 1, 1, 2, 2, 2]
                   andalso degsOf secondary = [0, 2, 2, 2, 3]
                   andalso degsOf irreducibleSecondary = [2, 2, 2, 3]
                   andalso not isCohenMacaulay)
             | MathError.Undetermined _ => check (t12, "C2 on 3*V2/F2^6 secondary decided", false))
        | MathError.Undetermined _ => check (t12, "C2 on 3*V2/F2^6 primary decided", false)

      (* 9f. Finite group Derksen ideal (C2 swap over Q) & reductiveInvariants on non-modular C4 *)
      val irC2Q = IR.init (ratF, sp2, IR.PermGroup [Perm.fromCycles (2, [[1, 2]])])
      val t14 =
        case IR.derksenIdeal bdg irC2Q of
          MathError.Decided ds =>
            check (t13, "Finite C2 Derksen ideal has 2 generators (Singular match)",
              List.length ds = 2)
        | MathError.Undetermined _ => check (t13, "Finite C2 Derksen ideal decided", false)
      val irC4Q = IR.init (ratF, sp2, IR.MatrixGroup [matQ [[0, 1], [~1, 0]]])
      val t15 =
        case IR.reductiveInvariants bdg irC4Q of
          MathError.Decided fs => check (t14, "Non-modular C4 reductiveInvariants degs [2,4,4]", degsOf fs = [2, 4, 4])
        | MathError.Undetermined _ => check (t14, "Non-modular C4 reductiveInvariants decided", false)

      (* 9g. Trivial group MatrixGroup [] and PermGroup [] *)
      val irTriv = IR.init (ratF, sp2, IR.MatrixGroup [])
      val t16 = check (t15, "Trivial group order = 1, Molien = 1/(1-t)^2",
                  IR.groupOrderOpt bdg irTriv = SOME (z 1)
                  andalso
                  (case IR.molienSeries bdg irTriv of
                     MathError.Decided rf => equalRatFunc (rf, [1], [1, ~2, 1])
                   | MathError.Undetermined _ => false))
      val t17 =
        case IR.fundamentalInvariants bdg irTriv of
          MathError.Decided fs => check (t16, "Trivial group fundamentalInvariants = [x, y]", degsOf fs = [1, 1])
        | MathError.Undetermined _ => check (t16, "Trivial group fundamentalInvariants decided", false)
    in
      t17
    end

  (* ====================================================================== *)
  (* 10. Budget Guard & 16 MiB Strict Mode                                  *)
  (* ====================================================================== *)
  fun testBudgets (t0 : tally) : tally =
    let
      val ratF = RC.ratFieldCtx
      val sp2 = mkSpec ["x", "y"]
      (* Infinite unipotent matrix group over Q: must terminate cleanly via budget! *)
      val infGen = matQ [[1, 1], [0, 1]]
      val irInf = IR.init (ratF, sp2, IR.MatrixGroup [infGen])
      val tightBdg : IR.budget = {
        math = MathBudget.strict16MiB,
        maxSPolys = 16,
        maxMatrixRows = 64,
        maxMatrixCols = 64,
        maxNnz = 4096,
        maxBasisSize = 32,
        maxDegree = 6,
        maxTerms = 500
      }
      val t1 = check (t0, "Infinite matrix group groupOrderOpt = NONE under budget",
                 IR.groupOrderOpt tightBdg irInf = NONE)
      val t2 =
        case IR.molienSeries tightBdg irInf of
          MathError.Undetermined _ => check (t1, "Infinite matrix group molienSeries Undetermined", true)
        | MathError.Decided _ => check (t1, "Infinite matrix group molienSeries Undetermined", false)
      val t3 =
        case IR.invariantsOfDegree tightBdg (irInf, 10) of
          MathError.Undetermined _ => check (t2, "invariantsOfDegree > maxDegree returns Undetermined", true)
        | MathError.Decided _ => check (t2, "invariantsOfDegree > maxDegree returns Undetermined", false)

      (* Run S3 under CommAlgBudget.strict16MiB *)
      val sp3 = mkSpec ["x", "y", "z"]
      val irS3 = IR.init (ratF, sp3, IR.PermGroup [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])])
      val t4 =
        case IR.fundamentalInvariants CommAlgBudget.strict16MiB irS3 of
          MathError.Decided fs => check (t3, "S3 fundamentalInvariants under strict16MiB", degsOf fs = [1, 2, 3])
        | MathError.Undetermined _ => check (t3, "S3 fundamentalInvariants under strict16MiB", false)
    in
      t4
    end

  fun main () : unit =
    let
      val t0 = initTally
      val t1 = testActionsAndErrors t0
      val t2 = testS3 t1
      val t3 = testA3 t2
      val t4 = testD4AndC4 t3
      val t5 = testNonModularFp t4
      val t6 = testModularGroups t5
      val t7 = testTorus t6
      val t8 = testSL2Derksen t7
      val t9 = testExtended t8
      val t10 = testBudgets t9
      val () =
        print ("InvarRingTest: " ^ Int.toString (#passed t10) ^ " passed, "
               ^ Int.toString (#failed t10) ^ " failed.\n")
    in
      if #failed t10 > 0 then OS.Process.exit OS.Process.failure
      else print "PASS invar_ring_test\n"
    end
end

val () = InvarRingTest.main ()
