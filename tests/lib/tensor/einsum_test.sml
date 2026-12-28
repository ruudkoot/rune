(* libraries: test/unit random rational tensor *)
(* Black-box acceptance tests for Einsum: parse, makeSpec, Naive/Greedy/Optimal
   contraction path planning, K=15 fallback, 0-D/zero-size/LimitExceeded edge
   cases, tensordot, kron, outer, inner, and Rational/Bool/I64 contractions. *)
structure TensorEinsumTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure ES = Einsum
  structure Q = Rational

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun realListApprox (eps, xs, ys) =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (xs, ys)

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun testParseAndMakeSpec () =
    let
      val a = T.fromList D.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val b = T.fromList D.f64 ([3, 2], [1.0, 0.0, 0.0, 1.0, 1.0, ~1.0])
      val sq = T.fromList D.f64 ([3, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0])
      val r3 = T.fromList D.f64 ([2, 2, 3], List.tabulate (12, fn i => Real.fromInt (i + 1)))
      val batA = T.fromList D.f64 ([2, 1, 2, 3], List.tabulate (12, fn i => Real.fromInt (i + 1)))
      val batB = T.fromList D.f64 ([1, 2, 3, 2], List.tabulate (12, fn i => Real.fromInt (i + 1)))
      val s1 = T.scalar D.f64 3.0
      val s2 = T.scalar D.f64 4.5

      val expMat = ES.einsum ("ij,jk->ik", [a, b])
      val impMat = ES.einsum ("ij,jk", [a, b])
      val batEll = ES.einsum ("...ij,...jk->...ik", [batA, batB])
      val scl = ES.einsum (",->", [s1, s2])
      val tr = ES.einsum ("ii->", [sq])
      val diag = ES.einsum ("ii->i", [sq])
      val rep = ES.einsum ("iij->ij", [r3])

      val sp = ES.makeSpec {inputs = [[0, 1], [1, 2]], output = [0, 2]}
      val spOut = ES.contract {strategy = ES.Optimal} (sp, [a, b])
    in
      check ("explicit vs implicit matmul",
        T.shape expMat = [2, 2]
        andalso realListApprox (1.0e~14, T.toList expMat, [4.0, ~1.0, 10.0, ~1.0])
        andalso realListApprox (1.0e~14, T.toList impMat, T.toList expMat));
      check ("ellipsis batched matmul",
        T.shape batEll = [2, 2, 2, 2]
        andalso realListApprox (1.0e~13, T.toList batEll, T.toList (B.matmul (batA, batB))));
      check ("scalar ,-> contraction",
        T.shape scl = [] andalso approx (1.0e~14, T.item scl, 13.5));
      check ("trace ii-> and diagonal ii->i",
        T.shape tr = [] andalso approx (1.0e~14, T.item tr, 15.0)
        andalso T.shape diag = [3]
        andalso realListApprox (1.0e~14, T.toList diag, [1.0, 5.0, 9.0]));
      check ("repeated single-operand iij->ij",
        T.shape rep = [2, 3]
        andalso realListApprox (1.0e~14, T.toList rep, [1.0, 2.0, 3.0, 10.0, 11.0, 12.0]));
      check ("makeSpec matches explicit matmul",
        realListApprox (1.0e~14, T.toList spOut, T.toList expMat));
      expectErr ("invalid syntax multiple -> raises InvalidEinsum", E.InvalidEinsum,
        fn () => ES.parse "ij->i->j");
      expectErr ("invalid syntax output unknown label raises InvalidEinsum", E.InvalidEinsum,
        fn () => ES.parse "ij,jk->iz");
      expectErr ("invalid syntax repeated output label raises InvalidEinsum", E.InvalidEinsum,
        fn () => ES.parse "ij->ii");
      expectErr ("invalid syntax multiple ellipsis raises InvalidEinsum", E.InvalidEinsum,
        fn () => ES.parse "...i...j->i");
      expectErr ("makeSpec empty inputs raises InvalidEinsum", E.InvalidEinsum,
        fn () => ES.makeSpec {inputs = [], output = []});
      expectErr ("makeSpec repeated output raises InvalidEinsum", E.InvalidEinsum,
        fn () => ES.makeSpec {inputs = [[0, 1]], output = [0, 0]});
      expectErr ("makeSpec missing label raises InvalidEinsum", E.InvalidEinsum,
        fn () => ES.makeSpec {inputs = [[0, 1]], output = [2]})
    end

  fun testPlanningAndStrategies () =
    let
      (* Matrix chain [20, 2] x [2, 30] x [30, 3] x [3, 40] *)
      val chainSpec = ES.parse "ab,bc,cd,de->ae"
      val chainShapes = [[20, 2], [2, 30], [30, 3], [3, 40]]
      val pNaive = ES.plan {strategy = ES.Naive} (chainSpec, chainShapes)
      val pGreedy = ES.plan {strategy = ES.Greedy} (chainSpec, chainShapes)
      val pOpt = ES.plan {strategy = ES.Optimal} (chainSpec, chainShapes)

      val g0 = Random.fromSeed 0wxE145001122334455
      val (c0, g1) = T.randUniform {low = ~1.0, high = 1.0} [20, 2] g0
      val (c1, g2) = T.randUniform {low = ~1.0, high = 1.0} [2, 30] g1
      val (c2, g3) = T.randUniform {low = ~1.0, high = 1.0} [30, 3] g2
      val (c3, g4) = T.randUniform {low = ~1.0, high = 1.0} [3, 40] g3
      val rNaive = ES.contract {strategy = ES.Naive} (chainSpec, [c0, c1, c2, c3])
      val rGreedy = ES.contract {strategy = ES.Greedy} (chainSpec, [c0, c1, c2, c3])
      val rOpt = ES.contract {strategy = ES.Optimal} (chainSpec, [c0, c1, c2, c3])

      (* 5-operand tensor network: "ab,bc,cd,de,ef->af" *)
      val net5Spec = ES.parse "ab,bc,cd,de,ef->af"
      val net5Shapes = [[40, 2], [2, 80], [80, 2], [2, 90], [90, 3]]
      val p5N = ES.plan {strategy = ES.Naive} (net5Spec, net5Shapes)
      val p5G = ES.plan {strategy = ES.Greedy} (net5Spec, net5Shapes)
      val p5O = ES.plan {strategy = ES.Optimal} (net5Spec, net5Shapes)

      val (n0, g5) = T.randUniform {low = ~0.5, high = 0.5} [40, 2] g4
      val (n1, g6) = T.randUniform {low = ~0.5, high = 0.5} [2, 80] g5
      val (n2, g7) = T.randUniform {low = ~0.5, high = 0.5} [80, 2] g6
      val (n3, g8) = T.randUniform {low = ~0.5, high = 0.5} [2, 90] g7
      val (n4, _) = T.randUniform {low = ~0.5, high = 0.5} [90, 3] g8
      val res5N = ES.contract {strategy = ES.Naive} (net5Spec, [n0, n1, n2, n3, n4])
      val res5G = ES.contract {strategy = ES.Greedy} (net5Spec, [n0, n1, n2, n3, n4])
      val res5O = ES.contract {strategy = ES.Optimal} (net5Spec, [n0, n1, n2, n3, n4])

      (* K = 15 operands: Optimal falls back to Greedy cleanly *)
      val labels15 = ["ab", "bc", "cd", "de", "ef", "fg", "gh", "hi", "ij", "jk", "kl", "lm", "mn", "no", "op"]
      val expr15 = String.concatWith "," labels15 ^ "->ap"
      val mats15 = List.tabulate (15, fn i =>
        T.tabulate D.f64 ([2, 2], fn [r, c] => if r = c then 1.0 else Real.fromInt (i mod 2) * 0.1 | _ => 0.0))
      val res15N = ES.einsumWith {strategy = ES.Naive} (expr15, mats15)
      val res15G = ES.einsumWith {strategy = ES.Greedy} (expr15, mats15)
      val res15O = ES.einsumWith {strategy = ES.Optimal} (expr15, mats15)
    in
      check ("4-operand chain Optimal/Greedy FLOPs << Naive FLOPs",
        IntInf.< (#totalFlops pOpt, #totalFlops pNaive)
        andalso IntInf.<= (#totalFlops pOpt, #totalFlops pGreedy)
        andalso List.length (#steps pOpt) = 3);
      check ("4-operand chain Naive == Greedy == Optimal values",
        T.shape rOpt = [20, 40]
        andalso realListApprox (1.0e~11, T.toList rNaive, T.toList rOpt)
        andalso realListApprox (1.0e~11, T.toList rGreedy, T.toList rOpt));
      check ("5-operand network Optimal/Greedy FLOPs << Naive FLOPs",
        IntInf.< (#totalFlops p5O, #totalFlops p5N)
        andalso IntInf.< (#totalFlops p5G, #totalFlops p5N)
        andalso realListApprox (1.0e~10, T.toList res5N, T.toList res5O)
        andalso realListApprox (1.0e~10, T.toList res5G, T.toList res5O));
      check ("K=15 operands Optimal fallback to Greedy matches Naive",
        T.shape res15O = [2, 2]
        andalso realListApprox (1.0e~12, T.toList res15N, T.toList res15O)
        andalso realListApprox (1.0e~12, T.toList res15G, T.toList res15O))
    end

  fun testEdgeCasesAndCombinators () =
    let
      (* Zero-size tensors *)
      val zA = T.zeros D.f64 [0, 3]
      val zB = T.ones D.f64 [3, 4]
      val zOut = ES.einsum ("ij,jk->ik", [zA, zB])
      val s = T.scalar D.f64 2.5
      val m = T.fromList D.f64 ([2, 2], [1.0, 2.0, 3.0, 4.0])
      val smOut = ES.einsum (",ij->ij", [s, m])

      (* LimitExceeded on excessive output size or operand count *)
      val bigExpr = "a,b,c,d->abcd"
      val tooManyN = #maxEinsumOperands E.defaultLimits + 1
      val tooManyOps =
        String.concatWith "," (List.tabulate (tooManyN, fn _ => "i")) ^ "->i"

      (* tensordot, kron, outer, inner *)
      val tdA = T.tabulate D.f64 ([2, 3, 4], fn [i, j, k] => Real.fromInt (i * 12 + j * 4 + k) | _ => 0.0)
      val tdB = T.tabulate D.f64 ([4, 3, 5], fn [k, j, l] => Real.fromInt (k * 15 + j * 5 + l) | _ => 0.0)
      val tdRes = ES.tensordot {axesA = [1, 2], axesB = [1, 0]} (tdA, tdB)
      val tdRef = ES.einsum ("ijk,kjl->il", [tdA, tdB])

      val kA = T.fromList D.i64 ([2, 2], List.map Int64.fromInt [1, 2, 3, 4])
      val kB = T.fromList D.i64 ([2, 2], List.map Int64.fromInt [0, 5, 6, 7])
      val kr = ES.kron (kA, kB)

      val oA = T.fromList D.f64 ([2], [1.0, 2.0])
      val oB = T.fromList D.f64 ([3], [3.0, 4.0, 5.0])
      val outR = ES.outer (oA, oB)
      val inR = ES.inner (T.fromList D.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]),
                          T.fromList D.f64 ([2, 3], [1.0, 0.0, 1.0, 0.0, 1.0, 0.0]))

      (* Non-float contractions: Rational, Bool, I64 *)
      val qA = T.fromList D.rational ([2, 2], [Q.make (1, 2), Q.make (1, 3), Q.make (1, 4), Q.make (1, 5)])
      val qB = T.fromList D.rational ([2, 2], [Q.make (2, 3), Q.one, Q.make (3, 4), Q.zero])
      val qOut = ES.einsum ("ij,jk->ik", [qA, qB])
      val bA = T.fromList D.bool ([2, 2], [true, false, false, false])
      val bB = T.fromList D.bool ([2, 2], [true, true, false, true])
      val bOut = ES.einsum ("ij,jk->ik", [bA, bB])
      val iOut = ES.einsum ("ij,jk->ik", [kA, kB])
    in
      check ("zero-size and scalar*matrix einsum",
        T.shape zOut = [0, 4] andalso T.isEmpty zOut
        andalso realListApprox (1.0e~14, T.toList smOut, [2.5, 5.0, 7.5, 10.0]));
      expectErr ("huge output tensor raises LimitExceeded", E.LimitExceeded,
        fn () => ES.plan {strategy = ES.Greedy} (ES.parse bigExpr, [[10000], [10000], [10000], [10000]]));
      expectErr ("excess operands raises LimitExceeded", E.LimitExceeded,
        fn () => ES.plan {strategy = ES.Greedy} (ES.parse tooManyOps, List.tabulate (tooManyN, fn _ => [2])));
      check ("tensordot matches einsum",
        T.shape tdRes = [2, 5] andalso realListApprox (1.0e~11, T.toList tdRes, T.toList tdRef));
      check ("kron 2x2 x 2x2",
        T.shape kr = [4, 4]
        andalso T.toList kr = List.map Int64.fromInt [0, 5, 0, 10, 6, 7, 12, 14, 0, 15, 0, 20, 18, 21, 24, 28]);
      check ("outer and inner",
        T.shape outR = [2, 3] andalso realListApprox (1.0e~14, T.toList outR, [3.0, 4.0, 5.0, 6.0, 8.0, 10.0])
        andalso T.shape inR = [2, 2] andalso realListApprox (1.0e~14, T.toList inR, [4.0, 2.0, 10.0, 5.0]));
      check ("Rational / Bool / I64 einsum",
        T.toList qOut = [Q.make (7, 12), Q.make (1, 2), Q.make (19, 60), Q.make (1, 4)]
        andalso T.toList bOut = [true, true, false, false]
        andalso T.toList iOut = List.map Int64.fromInt [12, 19, 24, 43]);

      (* Regression tests: negative dim, non-contiguous/flipped, 3-way repeat,
         mixed-rank ellipsis, [1] vs [0] broadcast, Optimal/Greedy limit-avoiding
         path, kron overflow & rank > 16 fallback *)
      let
        val aFlip = T.flip (T.fromList D.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]), [0, 1])
        val bTr = T.transpose (T.fromList D.f64 ([2, 3], [1.0, 0.0, ~1.0, 2.0, 1.0, 0.5]))
        val ncOut = ES.einsum ("ij,jk->ik", [aFlip, bTr])
        val ncRef = ES.einsum ("ij,jk->ik", [T.contiguous aFlip, T.contiguous bTr])

        val cube = T.tabulate D.f64 ([2, 2, 2], fn [i, j, k] => Real.fromInt (i * 4 + j * 2 + k + 1) | _ => 0.0)
        val diag3 = ES.einsum ("iii->i", [cube])
        val trace3 = ES.einsum ("iii->", [cube])
        val mat4 = T.tabulate D.f64 ([2, 2, 2, 2], fn [i, j, k, l] =>
          Real.fromInt (i * 8 + j * 4 + k * 2 + l) | _ => 0.0)
        val repPair = ES.einsum ("ijij->ij", [mat4])

        val ellA = T.tabulate D.f64 ([2, 3, 4], fn [i, j, k] => Real.fromInt (i + j + k + 1) | _ => 0.0)
        val ellB = T.fromList D.f64 ([4], [1.0, 2.0, 3.0, 4.0])
        val ellMix = ES.einsum ("...i,...i->...", [ellA, ellB])
        val bcast01 = ES.einsum ("i,i->", [T.ones D.f64 [1], T.zeros D.f64 [0]])

        (* Optimal & Greedy skip over-limit intermediate [10000, 10000] (> maxElements) *)
        val limSpec = ES.parse "a,b,bc,c->a"
        val limPlanOpt = ES.plan {strategy = ES.Optimal} (limSpec, [[10000], [10000], [10000, 2], [2]])
        val limPlanGr = ES.plan {strategy = ES.Greedy} (limSpec, [[10000], [10000], [10000, 2], [2]])

        (* High-rank kron (r = 18 -> 2*r = 36 > maxRank) uses tabulate fallback *)
        val hiShp = List.tabulate (18, fn _ => 1)
        val krHi = ES.kron (T.full D.f64 (hiShp, 3.0), T.full D.f64 (hiShp, 4.0))
      in
        expectErr ("plan rejects negative dimension with InvalidShape", E.InvalidShape,
          fn () => ES.plan {strategy = ES.Greedy} (ES.parse "ij->ij", [[2, ~3]]));
        check ("non-contiguous flipped/transposed einsum matches contiguous",
          T.shape ncOut = [2, 2]
          andalso realListApprox (1.0e~13, T.toList ncOut, T.toList ncRef));
        check ("3-way repeated index iii->i / iii-> and paired ijij->ij",
          realListApprox (1.0e~14, T.toList diag3, [1.0, 8.0])
          andalso approx (1.0e~14, T.item trace3, 9.0)
          andalso T.shape repPair = [2, 2]
          andalso realListApprox (1.0e~14, T.toList repPair, [0.0, 5.0, 10.0, 15.0]));
        check ("mixed-rank ellipsis ...i,...i->... and [1] vs [0] broadcast",
          T.shape ellMix = [2, 3]
          andalso approx (1.0e~14, T.get (ellMix, [0, 0]), 30.0)
          andalso T.shape bcast01 = [] andalso Real.== (T.item bcast01, 0.0));
        check ("Optimal and Greedy skip over-limit intermediates when valid path exists",
          List.length (#steps limPlanOpt) = 3
          andalso #resultShape (List.last (#steps limPlanOpt)) = [10000]
          andalso IntInf.< (#peakElements limPlanOpt, #maxElements E.defaultLimits)
          andalso List.length (#steps limPlanGr) = 3
          andalso #resultShape (List.last (#steps limPlanGr)) = [10000]
          andalso IntInf.< (#peakElements limPlanGr, #maxElements E.defaultLimits));
        expectErr ("kron output overflow raises LimitExceeded", E.LimitExceeded,
          fn () => ES.kron (T.zeros D.f64 [100000], T.zeros D.f64 [100000]));
        check ("high-rank kron (rank=18) succeeds via tabulate fallback",
          T.shape krHi = hiShp andalso approx (1.0e~14, T.item krHi, 12.0))
      end
    end

  val tests =
    Test.describe "tensor/einsum"
      [Test.it "parse-and-makeSpec" testParseAndMakeSpec,
       Test.it "planning-and-strategies" testPlanningAndStrategies,
       Test.it "edge-cases-and-combinators" testEdgeCasesAndCombinators]
end

structure TensorEinsumTestsMain =
  Main (struct val name = "tensor/einsum" val tests = TensorEinsumTests.tests end)
val () = TensorEinsumTestsMain.main ()
