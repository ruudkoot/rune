(* libraries: test/unit random rational tensor *)
(* Black-box acceptance tests for Tensor structural ops, padding, indexing,
   im2col/col2im adjoint identity, random/NN initializers, elementwise &
   elementary ufuncs (F64/F32/F16/BF16/C128/C64), softmax/logsumexp stability,
   pairwise/Kahan reductions, overflow-safe norms, and sorting/set operations. *)
structure TensorOpsTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure F16 = D.Float16
  structure BF16 = D.BFloat16
  structure T = Tensor
  structure Q = Rational

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun realListEq (xs : real list, ys : real list) : bool =
    List.length xs = List.length ys andalso ListPair.all Real.== (xs, ys)

  fun listApprox (eps, xs, ys) =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (xs, ys)

  fun i64s xs = List.map Int64.fromInt xs
  fun r32 x = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun expectTensorErr (label, expectedCode, f) =
    Expect.raises (label,
      fn E.TensorError {code, ...} => code = expectedCode | _ => false,
      f)

  fun testStructuralAndPadding () =
    let
      val a = T.fromList D.i64 ([2, 2], i64s [1, 2, 3, 4])
      val b = T.fromList D.i64 ([2, 2], i64s [5, 6, 7, 8])
      val cat0 = T.concat {axis = 0} [a, b]
      val cat1 = T.concat {axis = 1} [a, b]
      val stk = T.stack {axis = 1} [a, b]
      val v1 = T.fromList D.i64 ([3], i64s [1, 2, 3])
      val v2 = T.fromList D.i64 ([3], i64s [4, 5, 6])
      val vst = T.vstack [v1, v2]
      val hst = T.hstack [v1, v2]
      val spl = T.split {axis = 0, sizes = [1, 3]} cat0
      val chk = T.chunk {axis = 0, chunks = 3} (T.arangeInt {start = 0, stop = 5, step = 1})
      val tl = T.tile (T.fromList D.i64 ([1, 2], i64s [1, 2]), [2, 3])
      val repFlat = T.repeat {axis = NONE, repeats = 2} v1
      val repAx = T.repeat {axis = SOME 0, repeats = 2} (T.fromList D.i64 ([2, 1], i64s [7, 8]))
      val rld = T.roll {shifts = [1, ~1], axes = [0, 1]} a
      (* Padding *)
      val pSrc = T.fromList D.i64 ([3], i64s [1, 2, 3])
      val pConst = T.padConstant {widths = [(2, 2)], value = Int64.fromInt 9} pSrc
      val pRefl = T.padReflect {widths = [(2, 2)]} pSrc
      val pSym = T.padSymmetric {widths = [(2, 2)]} pSrc
      val pEdge = T.padEdge {widths = [(2, 2)]} pSrc
      val pWrap = T.padWrap {widths = [(2, 2)]} pSrc
      (* triu / tril *)
      val m3 = T.fromList D.i64 ([3, 3], i64s [1, 2, 3, 4, 5, 6, 7, 8, 9])
      val tu = T.triu (m3, 1)
      val tl0 = T.tril (m3, 0)
    in
      check ("concat axis 0/1",
        T.shape cat0 = [4, 2] andalso T.toList cat0 = i64s [1, 2, 3, 4, 5, 6, 7, 8]
        andalso T.shape cat1 = [2, 4] andalso T.toList cat1 = i64s [1, 2, 5, 6, 3, 4, 7, 8]);
      check ("stack axis 1",
        T.shape stk = [2, 2, 2] andalso T.toList stk = i64s [1, 2, 5, 6, 3, 4, 7, 8]);
      check ("vstack / hstack",
        T.shape vst = [2, 3] andalso T.toList vst = i64s [1, 2, 3, 4, 5, 6]
        andalso T.shape hst = [6] andalso T.toList hst = i64s [1, 2, 3, 4, 5, 6]);
      check ("split / chunk",
        List.map T.shape spl = [[1, 2], [3, 2]]
        andalso List.map T.toList chk = [i64s [0, 1], i64s [2, 3], i64s [4]]);
      check ("tile / repeat / roll",
        T.shape tl = [2, 6] andalso T.toList tl = i64s [1, 2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2]
        andalso T.toList repFlat = i64s [1, 1, 2, 2, 3, 3]
        andalso T.shape repAx = [4, 1] andalso T.toList repAx = i64s [7, 7, 8, 8]
        andalso T.toList rld = i64s [4, 3, 2, 1]);
      check ("all 5 pad* modes",
        T.toList pConst = i64s [9, 9, 1, 2, 3, 9, 9]
        andalso T.toList pRefl = i64s [3, 2, 1, 2, 3, 2, 1]
        andalso T.toList pSym = i64s [2, 1, 1, 2, 3, 3, 2]
        andalso T.toList pEdge = i64s [1, 1, 1, 2, 3, 3, 3]
        andalso T.toList pWrap = i64s [2, 3, 1, 2, 3, 1, 2]);
      check ("triu / tril",
        T.toList tu = i64s [0, 2, 3, 0, 0, 6, 0, 0, 0]
        andalso T.toList tl0 = i64s [1, 0, 0, 4, 5, 0, 7, 8, 9])
    end

  fun testIndexingAndSelection () =
    let
      val x = T.fromList D.i64 ([2, 3], i64s [10, 20, 30, 40, 50, 60])
      val tkFlat = T.take {axis = NONE} (x, T.fromList D.i64 ([3], i64s [5, 0, ~2]))
      val tkAx = T.take {axis = SOME 1} (x, T.fromList D.i64 ([2], i64s [2, 0]))
      val idx2d = T.fromList D.i64 ([2, 2], i64s [2, 0, 1, 2])
      val gth = T.gather {axis = 1} (x, idx2d)
      val taa = T.takeAlongAxis {axis = 1} (x, T.fromList D.i64 ([1, 2], i64s [2, 0]))
      val dst = T.zeros D.i64 [2, 3]
      val sIdx = T.fromList D.i64 ([2, 2], i64s [0, 0, 1, 1])
      val sSrc = T.fromList D.i64 ([2, 2], i64s [5, 7, 11, 13])
      val scat = T.scatter {axis = 1} {dst = dst, index = sIdx, src = sSrc}
      val scatAdd = T.scatterAdd {axis = 1} {dst = dst, index = sIdx, src = sSrc}
      val isel = T.indexSelect {axis = 1} (x, Vector.fromList [2, 0])
      val bm = T.booleanMask (x, T.fromList D.bool ([2, 3], [true, false, true, false, true, false]))
      val cond = T.fromList D.bool ([2, 1], [true, false])
      val wOut = T.where' (cond, T.fromList D.i64 ([1, 3], i64s [1, 2, 3]), T.fromList D.i64 ([2, 3], i64s [10, 20, 30, 40, 50, 60]))
      val nzSrc = T.fromList D.i64 ([2, 3], i64s [0, 5, 0, 7, 0, 9])
      val nz = T.nonzero nzSrc
      val aw = T.argwhere nzSrc
    in
      check ("take NONE and axis",
        T.toList tkFlat = i64s [60, 10, 50]
        andalso T.shape tkAx = [2, 2] andalso T.toList tkAx = i64s [30, 10, 60, 40]);
      check ("gather / takeAlongAxis",
        T.toList gth = i64s [30, 10, 50, 60]
        andalso T.shape taa = [2, 2] andalso T.toList taa = i64s [30, 10, 60, 40]);
      check ("scatter vs scatterAdd accumulation on duplicate index",
        T.toList scat = i64s [7, 0, 0, 0, 13, 0]
        andalso T.toList scatAdd = i64s [12, 0, 0, 0, 24, 0]);
      check ("indexSelect / booleanMask / where'",
        T.toList isel = i64s [30, 10, 60, 40]
        andalso T.toList bm = i64s [10, 30, 50]
        andalso T.toList wOut = i64s [1, 2, 3, 40, 50, 60]);
      check ("nonzero returns per-axis 1-D coordinate tensors",
        case nz of
          [rIdx, cIdx] => T.toList rIdx = i64s [0, 1, 1] andalso T.toList cIdx = i64s [1, 0, 2]
        | _ => false);
      check ("argwhere returns [nnz, rank] coordinate matrix",
        T.shape aw = [3, 2]
        andalso T.toList aw = i64s [0, 1, 1, 0, 1, 2])
    end

  fun testIm2ColCol2ImAdjoint () =
    let
      (* Exact rational adjoint check: <im2col(x), y> = <x, col2im(y)> *)
      fun dotQ (a : T.q_t, b : T.q_t) : Q.t =
        T.item (T.sum {axes = NONE, keepdims = false} (T.mul (a, b)))
      fun dotF64 (a : T.f64, b : T.f64) : real =
        T.item (T.sum {axes = NONE, keepdims = false} (T.mul (a, b)))

      (* Config 1: 4D [2, 2, 5, 6], kernel=(2,3), stride=(2,1), padding=(1,1), dilation=(2,1) *)
      val cfg1 = {kernel = (2, 3), stride = (2, 1), padding = (1, 1), dilation = (2, 1)}
      val xQ = T.tabulate D.rational ([2, 2, 5, 6], fn [n, c, h, w] =>
        Q.make (IntInf.fromInt (1 + n * 17 + c * 11 + h * 5 + w), IntInf.fromInt 7) | _ => Q.zero)
      val colQ = T.im2col cfg1 xQ
      val colShp1 = T.shape colQ
      val yQ = T.tabulate D.rational (colShp1, fn [n, ck, l] =>
        Q.make (IntInf.fromInt (3 + n * 7 + ck * 3 + l), IntInf.fromInt 5) | _ => Q.zero)
      val recX = T.col2im {outputSize = (5, 6), kernel = #kernel cfg1, stride = #stride cfg1,
                           padding = #padding cfg1, dilation = #dilation cfg1} yQ
      val lhsQ = dotQ (colQ, yQ)
      val rhsQ = dotQ (xQ, recX)

      (* Config 2: 3D [3, 6, 5], kernel=(3,2), stride=(1,2), padding=(2,1), dilation=(1,2) in F64 *)
      val cfg2 = {kernel = (3, 2), stride = (1, 2), padding = (2, 1), dilation = (1, 2)}
      val xF = T.tabulate D.f64 ([3, 6, 5], fn [c, h, w] =>
        Real.fromInt (1 + c * 13 + h * 3 - w) * 0.125 | _ => 0.0)
      val colF = T.im2col cfg2 xF
      val yF = T.tabulate D.f64 (T.shape colF, fn [ck, l] =>
        Real.fromInt (ck * 2 - l + 5) * 0.25 | _ => 0.0)
      val recXF = T.col2im {outputSize = (6, 5), kernel = #kernel cfg2, stride = #stride cfg2,
                            padding = #padding cfg2, dilation = #dilation cfg2} yF
      val lhsF = dotF64 (colF, yF)
      val rhsF = dotF64 (xF, recXF)
    in
      check ("im2col/col2im exact Rational adjoint (4D, stride+pad+dilation)",
        T.shape recX = [2, 2, 5, 6] andalso lhsQ = rhsQ);
      check ("im2col/col2im F64 adjoint (3D, stride+pad+dilation)",
        T.shape recXF = [3, 6, 5] andalso approx (1.0e~12, lhsF, rhsF))
    end

  fun testRandomAndInitializers () =
    let
      val g0 = Random.fromSeed 0wxBEEFCAFE00112233
      val (u, g1) = T.randUniform {low = ~2.0, high = 3.0} [400] g0
      val (uDup, _) = T.randUniform {low = ~2.0, high = 3.0} [400] g0
      val (nrm, g2) = T.randNormal {mean = 1.5, std = 2.0} [1200] g1
      val (ri, g3) = T.randInt {low = 10, high = 20} [500] g2
      val (rp, g4) = T.randPerm 25 g3
      val (xu, g5) = T.xavierUniform {fanIn = 64, fanOut = 32, gain = 1.0} [800] g4
      val (xn, g6) = T.xavierNormal {fanIn = 64, fanOut = 32, gain = 1.0} [800] g5
      val (ku, g7) = T.kaimingUniform {fanIn = 100, negativeSlope = 0.0} [800] g6
      val (kn, _) = T.kaimingNormal {fanIn = 100, negativeSlope = 0.0} [800] g7

      val uList = T.toList u
      val riList = T.toList ri
      val rpSorted = T.toList (T.sort {axis = 0, descending = false} rp)
      val nMean = T.item (T.mean {axes = NONE, keepdims = false} nrm)
      val nStd = T.item (T.std {axes = NONE, keepdims = false, ddof = 1} nrm)
      val xLim = Math.sqrt (6.0 / Real.fromInt (64 + 32))
      val kLim = Math.sqrt (6.0 / Real.fromInt 100)
      val xnStd = T.item (T.std {axes = NONE, keepdims = false, ddof = 1} xn)
      val knStd = T.item (T.std {axes = NONE, keepdims = false, ddof = 1} kn)
      val expXnStd = Math.sqrt (2.0 / Real.fromInt (64 + 32))
      val expKnStd = Math.sqrt (2.0 / Real.fromInt 100)
    in
      check ("randUniform deterministic & in [low, high)",
        realListEq (uList, T.toList uDup)
        andalso List.all (fn x => x >= ~2.0 andalso x < 3.0) uList);
      check ("randNormal empirical mean/std sanity",
        Real.abs (nMean - 1.5) < 0.3 andalso Real.abs (nStd - 2.0) < 0.3);
      check ("randInt in [10, 20)",
        List.all (fn x => x >= Int64.fromInt 10 andalso x < Int64.fromInt 20) riList);
      check ("randPerm is bijection 0..24",
        rpSorted = List.tabulate (25, Int64.fromInt));
      check ("xavierUniform / kaimingUniform bounds",
        List.all (fn x => Real.abs x <= xLim + 1.0e~12) (T.toList xu)
        andalso List.all (fn x => Real.abs x <= kLim + 1.0e~12) (T.toList ku));
      check ("xavierNormal / kaimingNormal std sanity",
        Real.abs (xnStd - expXnStd) < 0.05 andalso Real.abs (knStd - expKnStd) < 0.05)
    end

  fun testElementwiseUfuncsAndNanPropagation () =
    let
      val nan = Real.posInf - Real.posInf
      val a = T.fromList D.f64 ([4], [1.0, ~2.5, nan, 4.0])
      val b = T.fromList D.f64 ([4], [2.0, 3.0, 5.0, Real.posInf])
      val c = T.fromList D.f64 ([1], [10.0])
      val added = T.add (a, b)
      val maxd = T.maximum (a, b)
      val mind = T.minimum (a, b)
      val clp = T.clip {min = SOME ~1.0, max = SOME 3.0} a
      val fmaR = T.fma (T.fromList D.f64 ([3], [2.0, 3.0, 4.0]),
                        T.fromList D.f64 ([3], [5.0, 6.0, 7.0]),
                        c)
      val cmpLt = T.lt (T.fromList D.i64 ([3], i64s [1, 5, 3]), T.fromList D.i64 ([3], i64s [2, 5, 1]))
      val cmpEq = T.eq (T.fromList D.i64 ([3], i64s [1, 5, 3]), T.fromList D.i64 ([3], i64s [2, 5, 1]))
      (* Int arithmetic: floorDiv & rem *)
      val iA = T.fromList D.i64 ([4], i64s [7, ~7, 7, ~7])
      val iB = T.fromList D.i64 ([4], i64s [3, 3, ~3, ~3])
      val fd = T.floorDiv (iA, iB)
      val rm = T.rem (iA, iB)
      (* Bitwise / Logical *)
      val m1 = T.fromList D.bool ([3], [true, true, false])
      val m2 = T.fromList D.bool ([3], [true, false, true])
      val u1 = T.fromList D.u8 ([3], [0wx0F, 0wxAA, 0wx01])
      val u2 = T.fromList D.u8 ([3], [0wx33, 0wx55, 0wx03])
      val sh = T.fromList D.u8 ([3], [0w1, 0w2, 0w4])
    in
      check ("NaN propagation in add/maximum/minimum/clip",
        Real.isNan (T.get (added, [2]))
        andalso Real.isNan (T.get (maxd, [2]))
        andalso Real.isNan (T.get (mind, [2]))
        andalso Real.isNan (T.get (clp, [2]))
        andalso Real.== (T.get (clp, [1]), ~1.0)
        andalso Real.== (T.get (clp, [3]), 3.0));
      check ("isNan / isInf / isFinite",
        T.toList (T.isNan a) = [false, false, true, false]
        andalso T.toList (T.isInf b) = [false, false, false, true]
        andalso T.toList (T.isFinite b) = [true, true, true, false]);
      check ("isClose / allClose with equalNan",
        T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = true} (a, a)
        andalso not (T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (a, a))
        andalso T.toList (T.isClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false}
                  (T.fromList D.f64 ([2], [1.0, 2.0]), T.fromList D.f64 ([2], [1.0 + 1.0e~8, 2.5])))
                = [true, false]);
      check ("fma / comparisons",
        realListEq (T.toList fmaR, [20.0, 28.0, 38.0])
        andalso T.toList cmpLt = [true, false, false]
        andalso T.toList cmpEq = [false, true, false]);
      check ("floorDiv and rem Python semantics",
        T.toList fd = i64s [2, ~3, ~3, 2]
        andalso T.toList rm = i64s [1, 2, ~2, ~1]);
      check ("logicalAnd/Or/Xor/Not",
        T.toList (T.logicalAnd (m1, m2)) = [true, false, false]
        andalso T.toList (T.logicalOr (m1, m2)) = [true, true, true]
        andalso T.toList (T.logicalXor (m1, m2)) = [false, true, true]
        andalso T.toList (T.logicalNot m1) = [false, false, true]);
      check ("bitAnd/Or/Xor/Not/shiftL/shiftR on u8",
        T.toList (T.bitAnd (u1, u2)) = [0wx03, 0wx00, 0wx01]
        andalso T.toList (T.bitOr (u1, u2)) = [0wx3F, 0wxFF, 0wx03]
        andalso T.toList (T.bitXor (u1, u2)) = [0wx3C, 0wxFF, 0wx02]
        andalso T.toList (T.bitNot (T.fromList D.u8 ([1], [0wx0F]))) = [0wxF0]
        andalso T.toList (T.shiftL (T.fromList D.u8 ([3], [0w1, 0w3, 0w5]), sh)) = [0w2, 0w12, 0w80]
        andalso T.toList (T.shiftR (T.fromList D.u8 ([3], [0w8, 0w16, 0w64]), sh)) = [0w4, 0w4, 0w4])
    end

  fun testElementaryAndSoftmax () =
    let
      val x = T.fromList D.f64 ([3], [0.0, 0.5, 1.0])
      val xF16 = T.cast D.f16 x
      val xBF16 = T.cast D.bf16 x
      val expRound = T.ln (T.exp x)
      val log2Round = T.exp2 (T.log2 (T.fromList D.f64 ([3], [1.0, 4.0, 16.0])))
      val trigId = T.add (T.pow (T.sin x, T.scalar D.f64 2.0), T.pow (T.cos x, T.scalar D.f64 2.0))
      val hypId = T.sub (T.pow (T.cosh x, T.scalar D.f64 2.0), T.pow (T.sinh x, T.scalar D.f64 2.0))
      val atan2V = T.atan2 (T.fromList D.f64 ([2], [1.0, ~1.0]), T.fromList D.f64 ([2], [1.0, ~1.0]))
      val rndVals = T.fromList D.f64 ([4], [~2.5, ~1.5, 1.5, 2.5])
      (* Complex *)
      val z128 = T.makeComplex128 (T.fromList D.f64 ([2], [3.0, 0.0]), T.fromList D.f64 ([2], [4.0, 1.0]))
      val z128Conj = T.conj z128
      val z64 = T.makeComplex64 (T.fromList D.f32 ([1], [r32 3.0]), T.fromList D.f32 ([1], [r32 4.0]))
      val expZ = T.exp z128
      (* F16 / BF16 ufuncs *)
      val sinF16 = T.cast D.f64 (T.sin xF16)
      val expBF16 = T.cast D.f64 (T.exp xBF16)
      (* Extreme logits for logsumexp / softmax / logSoftmax *)
      val hiLogits = T.fromList D.f64 ([2], [1000.0, 1000.0])
      val loLogits = T.fromList D.f64 ([2], [~1000.0, ~999.0])
      val negInfLogits = T.fromList D.f64 ([2], [Real.negInf, Real.negInf])
      val lseHi = T.item (T.logsumexp {axes = NONE, keepdims = false} hiLogits)
      val smHi = T.toList (T.softmax {axis = 0} hiLogits)
      val smLo = T.toList (T.softmax {axis = 0} loLogits)
      val lsmLo = T.toList (T.logSoftmax {axis = 0} loLogits)
      val lseNegInf = T.item (T.logsumexp {axes = NONE, keepdims = false} negInfLogits)
      val exp1 = Math.exp (~1.0)
    in
      check ("exp/ln/exp2/log2/expm1/log1p/sqrt/cbrt",
        listApprox (1.0e~14, T.toList expRound, [0.0, 0.5, 1.0])
        andalso listApprox (1.0e~14, T.toList log2Round, [1.0, 4.0, 16.0])
        andalso listApprox (1.0e~12, T.toList (T.expm1 (T.log1p x)), [0.0, 0.5, 1.0])
        andalso listApprox (1.0e~14, T.toList (T.sqrt (T.fromList D.f64 ([2], [4.0, 9.0]))), [2.0, 3.0])
        andalso listApprox (1.0e~14, T.toList (T.cbrt (T.fromList D.f64 ([2], [~8.0, 27.0]))), [~2.0, 3.0]));
      check ("trig & hyperbolic identities + atan2",
        listApprox (1.0e~14, T.toList trigId, [1.0, 1.0, 1.0])
        andalso listApprox (1.0e~14, T.toList hypId, [1.0, 1.0, 1.0])
        andalso listApprox (1.0e~14, T.toList (T.atan (T.tan x)), [0.0, 0.5, 1.0])
        andalso listApprox (1.0e~14, T.toList (T.tanh (T.atanh (T.fromList D.f64 ([2], [0.0, 0.5])))), [0.0, 0.5])
        andalso listApprox (1.0e~14, T.toList atan2V, [Math.pi / 4.0, ~3.0 * Math.pi / 4.0]));
      check ("floor/ceil/round/trunc",
        realListEq (T.toList (T.floor rndVals), [~3.0, ~2.0, 1.0, 2.0])
        andalso realListEq (T.toList (T.ceil rndVals), [~2.0, ~1.0, 2.0, 3.0])
        andalso realListEq (T.toList (T.round rndVals), [~2.0, ~2.0, 2.0, 2.0])
        andalso realListEq (T.toList (T.trunc rndVals), [~2.0, ~1.0, 1.0, 2.0]));
      check ("complex128/complex64 ops",
        listApprox (1.0e~14, T.toList (T.absC128 z128), [5.0, 1.0])
        andalso listApprox (1.0e~14, T.toList (T.angleC128 z128), [Math.atan2 (4.0, 3.0), Math.pi / 2.0])
        andalso listApprox (1.0e~14, T.toList (T.imagPartC128 z128Conj), [~4.0, ~1.0])
        andalso Real32.== (T.item (T.absC64 z64), r32 5.0)
        andalso listApprox (1.0e~14, T.toList (T.realPartC128 expZ), [Math.exp 3.0 * Math.cos 4.0, Math.cos 1.0]));
      check ("F16/BF16 elementary ufuncs",
        listApprox (2.0e~3, T.toList sinF16, [0.0, Math.sin 0.5, Math.sin 1.0])
        andalso listApprox (2.0e~2, T.toList expBF16, [1.0, Math.exp 0.5, Math.exp 1.0]));
      check ("logsumexp extreme positive logits",
        approx (1.0e~12, lseHi, 1000.0 + Math.ln 2.0));
      check ("softmax extreme positive/negative logits",
        listApprox (1.0e~14, smHi, [0.5, 0.5])
        andalso listApprox (1.0e~14, smLo, [exp1 / (1.0 + exp1), 1.0 / (1.0 + exp1)]));
      check ("logSoftmax extreme negative logits without cancellation",
        listApprox (1.0e~14, lsmLo, [~1.0 - Math.ln (1.0 + exp1), ~ (Math.ln (1.0 + exp1))]));
      check ("logsumexp all -inf returns -inf",
        Real.== (lseNegInf, Real.negInf))
    end

  fun testReductionsNormsAndSorting () =
    let
      val nan = Real.posInf - Real.posInf
      (* Cancellation test for pairwise / two-pass variance:
         Large shifted distribution [1e9 + 1, 1e9 + 2, 1e9 + 3] has exact mean 1e9+2 and variance 2/3 (ddof=0) / 1.0 (ddof=1).
         Naive E[X^2]-E[X]^2 suffers catastrophic cancellation here! *)
      val shifted = T.fromList D.f64 ([3], [1.0e9 + 1.0, 1.0e9 + 2.0, 1.0e9 + 3.0])
      val v0 = T.item (T.variance {axes = NONE, keepdims = false, ddof = 0} shifted)
      val v1 = T.item (T.variance {axes = NONE, keepdims = false, ddof = 1} shifted)
      val s1 = T.item (T.std {axes = NONE, keepdims = false, ddof = 1} shifted)
      (* Large pairwise sum accuracy test *)
      val bigOnes = T.ones D.f64 [10000]
      val sumOnes = T.item (T.sum {axes = NONE, keepdims = false} bigOnes)
      (* NaN-aware reductions *)
      val withNan = T.fromList D.f64 ([2, 3], [1.0, nan, 3.0, 4.0, 5.0, nan])
      val nSum = T.nanSum {axes = SOME [1], keepdims = false} withNan
      val nMean = T.nanMean {axes = SOME [1], keepdims = false} withNan
      val nMin = T.nanMin {axes = SOME [1], keepdims = false} withNan
      val nMax = T.nanMax {axes = SOME [1], keepdims = false} withNan
      val nVar = T.nanVar {axes = SOME [1], keepdims = false, ddof = 0} withNan
      val nStd = T.nanStd {axes = SOME [1], keepdims = false, ddof = 0} withNan
      (* Overflow-safe norm near 1e200 and underflow-safe near 1e-200 *)
      val huge = T.fromList D.f64 ([2], [3.0e200, 4.0e200])
      val tiny = T.fromList D.f64 ([2], [3.0e~200, 4.0e~200])
      val vecN = T.fromList D.f64 ([3], [~1.0, 2.0, ~3.0])
      (* Scans, diff, quantile, trace *)
      val sq = T.fromList D.f64 ([5], [1.0, 2.0, 4.0, 7.0, 11.0])
      val cs = T.cumsum {axis = 0} sq
      val cp = T.cumprod {axis = 0} (T.fromList D.f64 ([4], [1.0, 2.0, 3.0, 4.0]))
      val df1 = T.diff {axis = 0, n = 1} sq
      val df2 = T.diff {axis = 0, n = 2} sq
      val q50 = T.item (T.quantile {q = 0.5, axis = NONE, keepdims = false} sq)
      val q25 = T.item (T.quantile {q = 0.25, axis = NONE, keepdims = false} sq)
      val tr = T.item (T.trace {offset = 0, axis1 = 0, axis2 = 1} (T.fromList D.f64 ([2, 2], [3.0, 5.0, 7.0, 9.0])))
      (* Sorting, topk, partition, searchsorted, unique, bincount *)
      val uSort = T.fromList D.f64 ([5], [3.0, nan, 1.0, 4.0, 2.0])
      val srtAsc = T.sort {axis = 0, descending = false} uSort
      val argAsc = T.argsort {axis = 0, descending = false} uSort
      val {values = tkV, indices = tkI} = T.topk {axis = 0, k = 2, largest = true, sorted = true}
                                            (T.fromList D.i64 ([5], i64s [10, 50, 20, 40, 30]))
      val part = T.partition {axis = 0, kth = 2} (T.fromList D.i64 ([5], i64s [9, 1, 5, 3, 7]))
      val sorted1d = T.fromList D.i64 ([5], i64s [1, 2, 2, 4, 7])
      val ssL = T.searchsorted {side = T.SearchLeft} (sorted1d, T.fromList D.i64 ([4], i64s [0, 2, 3, 9]))
      val ssR = T.searchsorted {side = T.SearchRight} (sorted1d, T.fromList D.i64 ([4], i64s [0, 2, 3, 9]))
      val uniqSrc = T.fromList D.i64 ([6], i64s [3, 1, 2, 1, 3, 3])
      val {values = uVals, inverse = uInv, counts = uCnt} = T.unique uniqSrc
      val bc = T.bincount {minlength = 5} (T.fromList D.i64 ([4], i64s [0, 2, 2, 3]))
    in
      check ("two-pass variance/std cancellation resistance",
        approx (1.0e~12, v0, 2.0 / 3.0)
        andalso approx (1.0e~12, v1, 1.0)
        andalso approx (1.0e~12, s1, 1.0)
        andalso Real.== (sumOnes, 10000.0));
      check ("nanSum / nanMean / nanMin / nanMax / nanVar / nanStd",
        realListEq (T.toList nSum, [4.0, 9.0])
        andalso realListEq (T.toList nMean, [2.0, 4.5])
        andalso realListEq (T.toList nMin, [1.0, 4.0])
        andalso realListEq (T.toList nMax, [3.0, 5.0])
        andalso listApprox (1.0e~14, T.toList nVar, [1.0, 0.25])
        andalso listApprox (1.0e~14, T.toList nStd, [1.0, 0.5]));
      check ("overflow/underflow-safe norm and all norm_kind",
        approx (1.0e186, T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} huge), 5.0e200)
        andalso approx (1.0e~214, T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} tiny), 5.0e~200)
        andalso Real.== (T.item (T.norm {kind = T.NormL1, axes = NONE, keepdims = false} vecN), 6.0)
        andalso Real.== (T.item (T.norm {kind = T.NormInf, axes = NONE, keepdims = false} vecN), 3.0)
        andalso Real.== (T.item (T.norm {kind = T.NormNegInf, axes = NONE, keepdims = false} vecN), 1.0)
        andalso approx (1.0e~14, T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} vecN), Math.sqrt 14.0)
        andalso approx (1.0e~14, T.item (T.norm {kind = T.NormLp 3.0, axes = NONE, keepdims = false} vecN), Math.pow (36.0, 1.0 / 3.0)));
      check ("cumsum / cumprod / diff / quantile / trace",
        realListEq (T.toList cs, [1.0, 3.0, 7.0, 14.0, 25.0])
        andalso realListEq (T.toList cp, [1.0, 2.0, 6.0, 24.0])
        andalso realListEq (T.toList df1, [1.0, 2.0, 3.0, 4.0])
        andalso realListEq (T.toList df2, [1.0, 1.0, 1.0])
        andalso Real.== (q50, 4.0) andalso Real.== (q25, 2.0)
        andalso Real.== (tr, 12.0));
      check ("sort / argsort puts NaN at end",
        listApprox (1.0e~14, List.take (T.toList srtAsc, 4), [1.0, 2.0, 3.0, 4.0])
        andalso Real.isNan (T.get (srtAsc, [4]))
        andalso T.toList argAsc = i64s [2, 4, 0, 3, 1]);
      check ("topk / partition / searchsorted",
        T.toList tkV = i64s [50, 40] andalso T.toList tkI = i64s [1, 3]
        andalso T.get (part, [2]) = Int64.fromInt 5
        andalso T.toList ssL = i64s [0, 1, 3, 5]
        andalso T.toList ssR = i64s [0, 3, 3, 5]);
      check ("unique reconstruction & bincount",
        T.toList uVals = i64s [1, 2, 3]
        andalso T.toList uCnt = i64s [2, 1, 3]
        andalso T.toList (T.take {axis = SOME 0} (uVals, uInv)) = T.toList uniqSrc
        andalso T.toList bc = i64s [1, 0, 2, 1, 0])
    end

  fun testComplex128RealVectorAndAngleC64 () =
    let
      fun rvToList rv = List.tabulate (RealVector.length rv, fn i => RealVector.sub (rv, i))
      val raw = [1.0, ~2.0, 3.5, 4.5, ~5.0, 6.0, 7.25, ~8.75, 9.0, 0.0, ~11.0, 12.5]
      val rv = RealVector.fromList raw
      val t2d = T.fromComplex128RealVector ([2, 3], rv)
      val rvRound = T.toComplex128RealVector t2d
      val tScalar = T.fromComplex128RealVector ([], RealVector.fromList [1.25, ~3.5])
      val rvScalar = T.toComplex128RealVector tScalar
      (* Non-zero offset contiguous slice: row 1, cols 1..2 -> elements 4, 5 *)
      val sOff = T.slice (t2d, [T.Idx 1, T.Range {start = SOME 1, stop = SOME 3, step = SOME 1}])
      val rvOff = T.toComplex128RealVector sOff
      (* Strided slice: step 2 along cols -> cols 0 and 2 of each row *)
      val sStride = T.slice (t2d, [T.All, T.Range {start = NONE, stop = NONE, step = SOME 2}])
      val rvStride = T.toComplex128RealVector sStride
      (* Transposed 2D view -> col-major order becomes row-major *)
      val tTrans = T.transpose t2d
      val rvTrans = T.toComplex128RealVector tTrans
      (* Flipped view *)
      val tFlip = T.flip (t2d, [0])
      val rvFlip = T.toComplex128RealVector tFlip
      (* Empty 0-size tensors *)
      val e0 = T.fromComplex128RealVector ([0], RealVector.fromList [])
      val eNd = T.fromComplex128RealVector ([2, 0, 3], RealVector.fromList [])
      val eSlice = T.slice (t2d, [T.Idx 0, T.Range {start = SOME 2, stop = SOME 2, step = NONE}])

      (* angleC64 across quadrants, axes, zero, NaN, and strided slice *)
      val nan32 = r32 (Real.posInf - Real.posInf)
      val reVals = [1.0, ~1.0, ~1.0, 1.0, 1.0, 0.0, ~1.0, 0.0, 0.0, 3.0]
      val imVals = [1.0,  1.0, ~1.0, ~1.0, 0.0, 1.0,  0.0, ~1.0, 0.0, 4.0]
      val z64 = T.makeComplex64 (
        T.fromList D.f32 ([10], List.map r32 reVals),
        T.fromList D.f32 ([10], List.map r32 imVals))
      val z128 = T.makeComplex128 (
        T.fromList D.f64 ([10], reVals),
        T.fromList D.f64 ([10], imVals))
      val ang64 = T.angleC64 z64
      val ang128 = T.angleC128 z128
      val ang64Reals = List.map Real32.toLarge (T.toList ang64)
      val ang128Reals = T.toList ang128
      val z64Slice = T.slice (z64, [T.Range {start = SOME 1, stop = SOME 8, step = SOME 2}])
      val ang64Slice = List.map Real32.toLarge (T.toList (T.angleC64 z64Slice))
      val ang64Nan = T.angleC64 (T.makeComplex64 (
        T.fromList D.f32 ([2], [nan32, r32 1.0]),
        T.fromList D.f32 ([2], [r32 1.0, nan32])))
      val ang64NanList = T.toList ang64Nan
    in
      check ("fromComplex128RealVector / toComplex128RealVector round-trip",
        T.shape t2d = [2, 3]
        andalso T.dtypeId t2d = D.C128
        andalso realListEq (rvToList rvRound, raw)
        andalso realListEq (T.toList (T.realPartC128 t2d), [1.0, 3.5, ~5.0, 7.25, 9.0, ~11.0])
        andalso realListEq (T.toList (T.imagPartC128 t2d), [~2.0, 4.5, 6.0, ~8.75, 0.0, 12.5])
        andalso T.isScalar tScalar
        andalso realListEq (rvToList rvScalar, [1.25, ~3.5]));
      check ("toComplex128RealVector non-zero offset, strided, transposed & flipped views",
        realListEq (rvToList rvOff, [9.0, 0.0, ~11.0, 12.5])
        andalso realListEq (rvToList rvStride, [1.0, ~2.0, ~5.0, 6.0, 7.25, ~8.75, ~11.0, 12.5])
        andalso realListEq (rvToList rvTrans, [1.0, ~2.0, 7.25, ~8.75, 3.5, 4.5, 9.0, 0.0, ~5.0, 6.0, ~11.0, 12.5])
        andalso realListEq (rvToList rvFlip, [7.25, ~8.75, 9.0, 0.0, ~11.0, 12.5, 1.0, ~2.0, 3.5, 4.5, ~5.0, 6.0]));
      check ("fromComplex128RealVector / toComplex128RealVector empty 0-size tensors",
        T.shape e0 = [0] andalso T.isEmpty e0 andalso null (rvToList (T.toComplex128RealVector e0))
        andalso T.shape eNd = [2, 0, 3] andalso T.isEmpty eNd andalso null (rvToList (T.toComplex128RealVector eNd))
        andalso T.isEmpty eSlice andalso null (rvToList (T.toComplex128RealVector eSlice)));
      expectTensorErr ("fromComplex128RealVector shape mismatch raises ShapeMismatch",
        E.ShapeMismatch, fn () => T.fromComplex128RealVector ([2, 2], rv));
      expectTensorErr ("fromComplex128RealVector odd RealVector length raises ShapeMismatch",
        E.ShapeMismatch, fn () => T.fromComplex128RealVector ([1], RealVector.fromList [1.0, 2.0, 3.0]));
      expectTensorErr ("fromComplex128RealVector negative dim raises InvalidShape",
        E.InvalidShape, fn () => T.fromComplex128RealVector ([2, ~1], RealVector.fromList []));
      check ("angleC64 quadrants, axes, zero & parity with angleC128",
        T.dtypeId ang64 = D.F32
        andalso T.shape ang64 = [10]
        andalso listApprox (1.0e~6, ang64Reals, ang128Reals)
        andalso listApprox (1.0e~6, ang64Slice, [3.0 * Math.pi / 4.0, ~Math.pi / 4.0, Math.pi / 2.0, ~Math.pi / 2.0]));
      check ("angleC64 NaN propagation",
        List.length ang64NanList = 2
        andalso Real32.isNan (List.nth (ang64NanList, 0))
        andalso Real32.isNan (List.nth (ang64NanList, 1)))
    end

  val tests =
    Test.describe "tensor/ops"
      [Test.it "structural-and-padding" testStructuralAndPadding,
       Test.it "indexing-and-selection" testIndexingAndSelection,
       Test.it "im2col-col2im-exact-adjoint" testIm2ColCol2ImAdjoint,
       Test.it "random-and-nn-initializers" testRandomAndInitializers,
       Test.it "elementwise-ufuncs-and-nan" testElementwiseUfuncsAndNanPropagation,
       Test.it "elementary-and-softmax" testElementaryAndSoftmax,
       Test.it "reductions-norms-and-sorting" testReductionsNormsAndSorting,
       Test.it "complex128-realvector-and-angleC64" testComplex128RealVectorAndAngleC64]
end

structure TensorOpsTestsMain =
  Main (struct val name = "tensor/ops" val tests = TensorOpsTests.tests end)
val () = TensorOpsTestsMain.main ()
