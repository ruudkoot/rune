(* Differentiable unconstrained-to-constrained bijectors with exact log-abs-det
   Jacobians over `Tensor.f64` and `Autograd.f64`.

   Implements: BIJECTOR *)
structure Bijector :> BIJECTOR =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure A = Autograd

  datatype repr =
      BIdentity of int
    | BExp of int
    | BLowerBounded of real * int
    | BUpperBounded of real * int
    | BInterval of real * real * int
    | BStickBreaking of int
    | BOrdered of int
    | BPositiveOrdered of int
    | BUnitVector of int
    | BCorrCholesky of int
    | BCholeskyCov of int
    | BAffine of {dim : int, shift : T.f64, scale : T.f64, logAbsDet : real}
    | BCompose of {outer : repr, inner : repr}
    | BBlock of {totalU : int, totalC : int, items : (string * repr) list}

  type t = repr

  val ln2 = Math.ln 2.0

  val translateBoundary = StatsInternal.translateBoundary

  fun prodShape (shp : int list) : int =
    List.foldl op * 1 shp

  fun checkDim (name : string, d : int, minD : int) : unit =
    if d < minD then
      StatsError.fail (StatsError.InvalidInput,
        name ^ " requires dimension >= " ^ Int.toString minD ^ ", got " ^ Int.toString d)
    else if d > #maxFeatures StatsLimits.default then
      StatsError.fail (StatsError.LimitExceeded,
        name ^ " dimension exceeds maxFeatures limit")
    else ()

  fun checkFiniteReal (name : string, x : real) : unit =
    if not (Real.isFinite x) then
      StatsError.fail (StatsError.NonFiniteInput, name ^ " must be finite")
    else ()

  fun checkFiniteTensor (name : string, t : T.f64) : RealVector.vector =
    let
      val v = T.toRealVector t
      val n = RealVector.length v
      fun loop i =
        if i >= n then v
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains non-finite value")
        else loop (i + 1)
    in
      loop 0
    end

  fun checkShape (name : string, expected : int list, got : int list) : unit =
    if expected = got then ()
    else
      let
        fun fmt s = "[" ^ String.concatWith "," (List.map Int.toString s) ^ "]"
      in
        StatsError.fail (StatsError.ShapeMismatch,
          name ^ ": expected shape " ^ fmt expected ^ ", got " ^ fmt got)
      end

  fun unconstrainedDimRep (r : repr) : int =
    case r of
      BIdentity d => d
    | BExp d => d
    | BLowerBounded (_, d) => d
    | BUpperBounded (_, d) => d
    | BInterval (_, _, d) => d
    | BStickBreaking k => k - 1
    | BOrdered k => k
    | BPositiveOrdered k => k
    | BUnitVector k => k
    | BCorrCholesky k => k * (k - 1) div 2
    | BCholeskyCov k => k * (k + 1) div 2
    | BAffine {dim, ...} => dim
    | BCompose {inner, ...} => unconstrainedDimRep inner
    | BBlock {totalU, ...} => totalU

  fun constrainedShapeRep (r : repr) : int list =
    case r of
      BIdentity d => [d]
    | BExp d => [d]
    | BLowerBounded (_, d) => [d]
    | BUpperBounded (_, d) => [d]
    | BInterval (_, _, d) => [d]
    | BStickBreaking k => [k]
    | BOrdered k => [k]
    | BPositiveOrdered k => [k]
    | BUnitVector k => [k]
    | BCorrCholesky k => [k, k]
    | BCholeskyCov k => [k, k]
    | BAffine {dim, ...} => [dim]
    | BCompose {outer, ...} => constrainedShapeRep outer
    | BBlock {totalC, ...} => [totalC]

  (* ---- Constructors ---- *)

  fun identity (d : int) : t =
    (checkDim ("Bijector.identity", d, 1); BIdentity d)

  fun exp (d : int) : t =
    (checkDim ("Bijector.exp", d, 1); BExp d)

  fun lowerBounded (lo : real, d : int) : t =
    (checkFiniteReal ("Bijector.lowerBounded.lo", lo);
     checkDim ("Bijector.lowerBounded", d, 1);
     BLowerBounded (lo, d))

  fun upperBounded (hi : real, d : int) : t =
    (checkFiniteReal ("Bijector.upperBounded.hi", hi);
     checkDim ("Bijector.upperBounded", d, 1);
     BUpperBounded (hi, d))

  fun interval (lo : real, hi : real, d : int) : t =
    (checkFiniteReal ("Bijector.interval.lo", lo);
     checkFiniteReal ("Bijector.interval.hi", hi);
     if lo >= hi orelse not (Real.isFinite (hi - lo)) then
       StatsError.fail (StatsError.InvalidInput, "Bijector.interval requires finite lo < hi with finite width")
     else ();
     checkDim ("Bijector.interval", d, 1);
     BInterval (lo, hi, d))

  fun stickBreaking (k : int) : t =
    (checkDim ("Bijector.stickBreaking", k, 2);
     BStickBreaking k)

  fun ordered (k : int) : t =
    (checkDim ("Bijector.ordered", k, 1);
     BOrdered k)

  fun positiveOrdered (k : int) : t =
    (checkDim ("Bijector.positiveOrdered", k, 1);
     BPositiveOrdered k)

  fun unitVector (k : int) : t =
    (checkDim ("Bijector.unitVector", k, 2);
     BUnitVector k)

  fun corrCholesky (k : int) : t =
    (checkDim ("Bijector.corrCholesky", k, 2);
     if IntInf.> (IntInf.* (IntInf.fromInt k, IntInf.fromInt k),
                  IntInf.fromInt (#maxFeatures StatsLimits.default)) then
       StatsError.fail (StatsError.LimitExceeded, "Bijector.corrCholesky matrix size exceeds maxFeatures limit")
     else BCorrCholesky k)

  fun choleskyCov (k : int) : t =
    (checkDim ("Bijector.choleskyCov", k, 1);
     if IntInf.> (IntInf.* (IntInf.fromInt k, IntInf.fromInt k),
                  IntInf.fromInt (#maxFeatures StatsLimits.default)) then
       StatsError.fail (StatsError.LimitExceeded, "Bijector.choleskyCov matrix size exceeds maxFeatures limit")
     else BCholeskyCov k)

  fun affine {shift : T.f64, scale : T.f64} : t =
    translateBoundary (fn () =>
      let
        val sh1 = if T.rank shift = 0 then T.reshape (shift, [1]) else shift
        val sc1 = if T.rank scale = 0 then T.reshape (scale, [1]) else scale
        val () =
          if T.rank sh1 <> 1 orelse T.rank sc1 <> 1 then
            StatsError.fail (StatsError.ShapeMismatch, "Bijector.affine requires 1-D shift and scale tensors")
          else ()
        val d = T.dim (sh1, 0)
        val () = checkDim ("Bijector.affine", d, 1)
        val () = checkShape ("Bijector.affine.scale", [d], T.shape sc1)
        val _ = checkFiniteTensor ("Bijector.affine.shift", sh1)
        val scVec = checkFiniteTensor ("Bijector.affine.scale", sc1)
        fun sumLogScale (i, acc) =
          if i >= d then acc
          else
            let val s = RealVector.sub (scVec, i)
            in
              if Real.== (s, 0.0) then
                StatsError.fail (StatsError.InvalidInput, "Bijector.affine scale entries must be non-zero")
              else sumLogScale (i + 1, acc + Math.ln (Real.abs s))
            end
        val lad = sumLogScale (0, 0.0)
      in
        BAffine {dim = d, shift = T.contiguous sh1, scale = T.contiguous sc1, logAbsDet = lad}
      end)

  fun compose (outer : t, inner : t) : t =
    let
      val cInner = constrainedShapeRep inner
      val uOuter = unconstrainedDimRep outer
    in
      if cInner <> [uOuter] then
        StatsError.fail (StatsError.ShapeMismatch,
          "Bijector.compose: constrainedShape inner mismatches unconstrainedDim outer")
      else BCompose {outer = outer, inner = inner}
    end

  fun block (named : (string * t) list) : t =
    if null named then
      StatsError.fail (StatsError.InvalidInput, "Bijector.block requires at least one named bijector")
    else
      let
        val maxFeatI = IntInf.fromInt (#maxFeatures StatsLimits.default)
        fun checkNames ([], _, accU, accC) = (IntInf.toInt accU, IntInf.toInt accC)
          | checkNames ((nm, b) :: rest, seen, accU, accC) =
              if nm = "" then
                StatsError.fail (StatsError.InvalidInput, "Bijector.block names must be non-empty")
              else if List.exists (fn s => s = nm) seen then
                StatsError.fail (StatsError.InvalidInput, "Bijector.block duplicate name: " ^ nm)
              else
                let
                  val nextU = IntInf.+ (accU, IntInf.fromInt (unconstrainedDimRep b))
                  val nextC = IntInf.+ (accC, IntInf.fromInt (prodShape (constrainedShapeRep b)))
                in
                  if IntInf.> (nextU, maxFeatI) orelse IntInf.> (nextC, maxFeatI) then
                    StatsError.fail (StatsError.LimitExceeded, "Bijector.block total dimension exceeds maxFeatures limit")
                  else
                    checkNames (rest, nm :: seen, nextU, nextC)
                end
        val (totalU, totalC) = checkNames (named, [], IntInf.fromInt 0, IntInf.fromInt 0)
      in
        BBlock {totalU = totalU, totalC = totalC, items = named}
      end

  fun unconstrainedDim b = unconstrainedDimRep b
  fun constrainedShape b = constrainedShapeRep b

  (* ---- Scalar Helpers ---- *)

  fun sechReal (y : real) : real =
    let val ay = Real.abs y
    in
      if ay > 710.0 then 0.0
      else 2.0 * Math.exp (~ay) / (1.0 + Math.exp (~2.0 * ay))
    end

  fun logSechSqReal (y : real) : real =
    2.0 * ln2 - Special.log1pexp (2.0 * y) - Special.log1pexp (~2.0 * y)

  fun atanhReal (z : real) : real =
    0.5 * (Special.log1p z - Special.log1p (~z))

  (* ---- Forward (`Tensor.f64 -> Tensor.f64`) ---- *)

  fun forwardRep (b : repr) (u : T.f64) : T.f64 =
    let
      val ud = unconstrainedDimRep b
      val uv = checkFiniteTensor ("Bijector.forward", u)
      val () = checkShape ("Bijector.forward", [ud], T.shape u)
    in
      case b of
        BIdentity _ => T.contiguous u
      | BExp _ => T.exp u
      | BLowerBounded (lo, _) => T.add (T.scalar D.f64 lo, T.exp u)
      | BUpperBounded (hi, _) => T.sub (T.scalar D.f64 hi, T.exp u)
      | BInterval (lo, hi, d) =>
          let
            val w = hi - lo
            val out = RealVector.tabulate (d, fn i =>
              let val ui = RealVector.sub (uv, i)
              in
                if ui >= 0.0 then hi - w * Special.expit (~ui)
                else lo + w * Special.expit ui
              end)
          in
            T.fromRealVector ([d], out)
          end
      | BStickBreaking k =>
          let
            val arr = RealArray.array (k, 0.0)
            fun loop (i, rem) =
              if i >= k - 1 then
                RealArray.update (arr, k - 1, rem)
              else
                let
                  val shift = Math.ln (Real.fromInt (k - 1 - i))
                  val shifted = RealVector.sub (uv, i) - shift
                  val zi = Special.expit shifted
                  val omzi = Special.expit (~shifted)
                  val xi = rem * zi
                in
                  RealArray.update (arr, i, xi);
                  loop (i + 1, rem * omzi)
                end
            val () = loop (0, 1.0)
          in
            T.fromRealVector ([k], RealArray.vector arr)
          end
      | BOrdered k =>
          let
            val arr = RealArray.array (k, 0.0)
            val x0 = RealVector.sub (uv, 0)
            val () = RealArray.update (arr, 0, x0)
            fun loop (i, prev) =
              if i >= k then ()
              else
                let val cur = prev + Math.exp (RealVector.sub (uv, i))
                in
                  RealArray.update (arr, i, cur);
                  loop (i + 1, cur)
                end
            val () = loop (1, x0)
          in
            T.fromRealVector ([k], RealArray.vector arr)
          end
      | BPositiveOrdered k =>
          let
            val arr = RealArray.array (k, 0.0)
            fun loop (i, prev) =
              if i >= k then ()
              else
                let val cur = prev + Math.exp (RealVector.sub (uv, i))
                in
                  RealArray.update (arr, i, cur);
                  loop (i + 1, cur)
                end
            val () = loop (0, 0.0)
          in
            T.fromRealVector ([k], RealArray.vector arr)
          end
      | BUnitVector k =>
          let
            val norm = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} u)
          in
            if norm <= 0.0 orelse not (Real.isFinite norm) then
              StatsError.fail (StatsError.InvalidInput, "Bijector.unitVector: zero or non-finite norm")
            else
              T.div (u, T.scalar D.f64 norm)
          end
      | BCorrCholesky k =>
          let
            val arr = RealArray.array (k * k, 0.0)
            val () = RealArray.update (arr, 0, 1.0)
            fun fillRow (i, idx) =
              if i >= k then ()
              else
                let
                  fun fillCols (j, rem, curIdx) =
                    if j >= i then
                      (RealArray.update (arr, i * k + i, rem);
                       curIdx)
                    else
                      let
                        val yij = RealVector.sub (uv, curIdx)
                        val zij = Math.tanh yij
                      in
                        RealArray.update (arr, i * k + j, zij * rem);
                        fillCols (j + 1, rem * sechReal yij, curIdx + 1)
                      end
                  val nextIdx = fillCols (0, 1.0, idx)
                in
                  fillRow (i + 1, nextIdx)
                end
            val () = fillRow (1, 0)
          in
            T.fromRealVector ([k, k], RealArray.vector arr)
          end
      | BCholeskyCov k =>
          let
            val arr = RealArray.array (k * k, 0.0)
            fun fillRow (i, idx) =
              if i >= k then ()
              else
                let
                  fun fillCols (j, curIdx) =
                    if j > i then curIdx
                    else
                      let
                        val v = RealVector.sub (uv, curIdx)
                        val entry = if j = i then Math.exp v else v
                      in
                        RealArray.update (arr, i * k + j, entry);
                        fillCols (j + 1, curIdx + 1)
                      end
                  val nextIdx = fillCols (0, idx)
                in
                  fillRow (i + 1, nextIdx)
                end
            val () = fillRow (0, 0)
          in
            T.fromRealVector ([k, k], RealArray.vector arr)
          end
      | BAffine {shift, scale, ...} =>
          T.add (shift, T.mul (scale, u))
      | BCompose {outer, inner} =>
          forwardRep outer (forwardRep inner u)
      | BBlock {totalC, items, ...} =>
          let
            fun evalAll ([], _, acc) = List.rev acc
              | evalAll ((_, bi) :: rest, off, acc) =
                  let
                    val uiLen = unconstrainedDimRep bi
                    val ui = T.slice (u, [T.Range {start = SOME off, stop = SOME (off + uiLen), step = NONE}])
                    val xi = T.reshape (forwardRep bi ui, [prodShape (constrainedShapeRep bi)])
                  in
                    evalAll (rest, off + uiLen, xi :: acc)
                  end
            val parts = evalAll (items, 0, [])
          in
            T.reshape (T.concat {axis = 0} parts, [totalC])
          end
    end

  fun forward (b : t) (u : T.f64) : T.f64 =
    translateBoundary (fn () => forwardRep b u)

  (* ---- Inverse (`Tensor.f64 -> Tensor.f64`) ---- *)

  fun inverseRep (b : repr) (x : T.f64) : T.f64 =
    let
      val cs = constrainedShapeRep b
      val xv = checkFiniteTensor ("Bijector.inverse", x)
      val () = checkShape ("Bijector.inverse", cs, T.shape x)
    in
      case b of
        BIdentity _ => T.contiguous x
      | BExp d =>
          let
            val out = RealVector.tabulate (d, fn i =>
              let val xi = RealVector.sub (xv, i)
              in
                if xi <= 0.0 then
                  StatsError.fail (StatsError.InvalidInput, "Bijector.exp inverse requires x > 0")
                else Math.ln xi
              end)
          in
            T.fromRealVector ([d], out)
          end
      | BLowerBounded (lo, d) =>
          let
            val out = RealVector.tabulate (d, fn i =>
              let val diff = RealVector.sub (xv, i) - lo
              in
                if diff <= 0.0 then
                  StatsError.fail (StatsError.InvalidInput, "Bijector.lowerBounded inverse requires x > lo")
                else Math.ln diff
              end)
          in
            T.fromRealVector ([d], out)
          end
      | BUpperBounded (hi, d) =>
          let
            val out = RealVector.tabulate (d, fn i =>
              let val diff = hi - RealVector.sub (xv, i)
              in
                if diff <= 0.0 then
                  StatsError.fail (StatsError.InvalidInput, "Bijector.upperBounded inverse requires x < hi")
                else Math.ln diff
              end)
          in
            T.fromRealVector ([d], out)
          end
      | BInterval (lo, hi, d) =>
          let
            val out = RealVector.tabulate (d, fn i =>
              let
                val xi = RealVector.sub (xv, i)
              in
                if xi <= lo orelse xi >= hi then
                  StatsError.fail (StatsError.InvalidInput, "Bijector.interval inverse requires lo < x < hi")
                else
                  Math.ln (xi - lo) - Math.ln (hi - xi)
              end)
          in
            T.fromRealVector ([d], out)
          end
      | BStickBreaking k =>
          let
            val remArr = RealArray.array (k, 0.0)
            fun buildRem (i, acc) =
              if i < 0 then acc
              else
                let
                  val xi = RealVector.sub (xv, i)
                  val () =
                    if xi <= 0.0 then
                      StatsError.fail (StatsError.InvalidInput, "Bijector.stickBreaking inverse requires x_i > 0")
                    else ()
                  val nxt = acc + xi
                in
                  RealArray.update (remArr, i, nxt);
                  buildRem (i - 1, nxt)
                end
            val total = buildRem (k - 1, 0.0)
            val () =
              if Real.abs (total - 1.0) > 1.0e~5 then
                StatsError.fail (StatsError.InvalidInput, "Bijector.stickBreaking inverse requires sum(x) = 1")
              else ()
            val out = RealVector.tabulate (k - 1, fn i =>
              let
                val xi = RealVector.sub (xv, i)
                val remNext = RealArray.sub (remArr, i + 1)
                val shift = Math.ln (Real.fromInt (k - 1 - i))
              in
                if xi <= 0.0 orelse remNext <= 0.0 then
                  StatsError.fail (StatsError.InvalidInput, "Bijector.stickBreaking inverse simplex out of interior")
                else Math.ln xi - Math.ln remNext + shift
              end)
          in
            T.fromRealVector ([k - 1], out)
          end
      | BOrdered k =>
          let
            val out = RealVector.tabulate (k, fn i =>
              if i = 0 then RealVector.sub (xv, 0)
              else
                let val d = RealVector.sub (xv, i) - RealVector.sub (xv, i - 1)
                in
                  if d <= 0.0 then
                    StatsError.fail (StatsError.InvalidInput, "Bijector.ordered inverse requires strictly increasing x")
                  else Math.ln d
                end)
          in
            T.fromRealVector ([k], out)
          end
      | BPositiveOrdered k =>
          let
            val out = RealVector.tabulate (k, fn i =>
              let
                val prev = if i = 0 then 0.0 else RealVector.sub (xv, i - 1)
                val d = RealVector.sub (xv, i) - prev
              in
                if d <= 0.0 then
                  StatsError.fail (StatsError.InvalidInput, "Bijector.positiveOrdered inverse requires 0 < x_0 < ... < x_{k-1}")
                else Math.ln d
              end)
          in
            T.fromRealVector ([k], out)
          end
      | BUnitVector k =>
          let
            val norm = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} x)
          in
            if Real.abs (norm - 1.0) > 1.0e~5 then
              StatsError.fail (StatsError.InvalidInput, "Bijector.unitVector inverse requires unit norm ||x||_2 = 1")
            else
              T.div (x, T.scalar D.f64 norm)
          end
      | BCorrCholesky k =>
          let
            val m = k * (k - 1) div 2
            val outArr = RealArray.array (m, 0.0)
            fun checkRow0 () =
              let
                val l00 = RealVector.sub (xv, 0)
                fun chkU j =
                  if j >= k then ()
                  else if Real.abs (RealVector.sub (xv, j)) > 1.0e~8 then
                    StatsError.fail (StatsError.InvalidInput, "Bijector.corrCholesky inverse requires lower triangular matrix")
                  else chkU (j + 1)
              in
                if Real.abs (l00 - 1.0) > 1.0e~5 then
                  StatsError.fail (StatsError.InvalidInput, "Bijector.corrCholesky inverse requires L[0,0] = 1")
                else chkU 1
              end
            val () = checkRow0 ()
            fun processRow (i, idx) =
              if i >= k then ()
              else
                let
                  fun chkUpper j =
                    if j >= k then ()
                    else if Real.abs (RealVector.sub (xv, i * k + j)) > 1.0e~8 then
                      StatsError.fail (StatsError.InvalidInput, "Bijector.corrCholesky inverse requires lower triangular matrix")
                    else chkUpper (j + 1)
                  val () = chkUpper (i + 1)
                  val lii = RealVector.sub (xv, i * k + i)
                  val remSqArr = RealArray.array (i + 1, 0.0)
                  val () = RealArray.update (remSqArr, i, lii * lii)
                  fun buildRemSq j =
                    if j < 0 then ()
                    else
                      let val lij = RealVector.sub (xv, i * k + j)
                      in
                        RealArray.update (remSqArr, j, lij * lij + RealArray.sub (remSqArr, j + 1));
                        buildRemSq (j - 1)
                      end
                  val () = buildRemSq (i - 1)
                  val rsq = RealArray.sub (remSqArr, 0)
                  val () =
                    if lii <= 0.0 orelse Real.abs (rsq - 1.0) > 1.0e~5 then
                      StatsError.fail (StatsError.InvalidInput, "Bijector.corrCholesky inverse requires unit-norm rows with L_ii > 0")
                    else ()
                  fun fillCols (j, curIdx) =
                    if j >= i then curIdx
                    else
                      let
                        val lij = RealVector.sub (xv, i * k + j)
                        val remSq = RealArray.sub (remSqArr, j)
                        val remNextSq = RealArray.sub (remSqArr, j + 1)
                        val rem = Math.sqrt remSq
                        val absL = Real.abs lij
                        val yij =
                          if absL <= 0.5 * rem then
                            atanhReal (lij / rem)
                          else
                            let val mag = Math.ln (rem + absL) - 0.5 * Math.ln remNextSq
                            in if lij < 0.0 then ~mag else mag end
                        val () =
                          if not (Real.isFinite yij) then
                            StatsError.fail (StatsError.InvalidInput, "Bijector.corrCholesky inverse partial correlation out of (-1, 1)")
                          else ()
                      in
                        RealArray.update (outArr, curIdx, yij);
                        fillCols (j + 1, curIdx + 1)
                      end
                  val nextIdx = fillCols (0, idx)
                in
                  processRow (i + 1, nextIdx)
                end
            val () = processRow (1, 0)
          in
            T.fromRealVector ([m], RealArray.vector outArr)
          end
      | BCholeskyCov k =>
          let
            val m = k * (k + 1) div 2
            val outArr = RealArray.array (m, 0.0)
            fun processRow (i, idx) =
              if i >= k then ()
              else
                let
                  fun chkUpper j =
                    if j >= k then ()
                    else if Real.abs (RealVector.sub (xv, i * k + j)) > 1.0e~8 then
                      StatsError.fail (StatsError.InvalidInput, "Bijector.choleskyCov inverse requires lower triangular matrix")
                    else chkUpper (j + 1)
                  val () = chkUpper (i + 1)
                  fun fillCols (j, curIdx) =
                    if j > i then curIdx
                    else
                      let
                        val v = RealVector.sub (xv, i * k + j)
                        val uij =
                          if j = i then
                            if v <= 0.0 then
                              StatsError.fail (StatsError.InvalidInput, "Bijector.choleskyCov inverse requires positive diagonal")
                            else Math.ln v
                          else v
                      in
                        RealArray.update (outArr, curIdx, uij);
                        fillCols (j + 1, curIdx + 1)
                      end
                  val nextIdx = fillCols (0, idx)
                in
                  processRow (i + 1, nextIdx)
                end
            val () = processRow (0, 0)
          in
            T.fromRealVector ([m], RealArray.vector outArr)
          end
      | BAffine {shift, scale, ...} =>
          T.div (T.sub (x, shift), scale)
      | BCompose {outer, inner} =>
          inverseRep inner (inverseRep outer x)
      | BBlock {items, ...} =>
          let
            fun evalAll ([], _, acc) = List.rev acc
              | evalAll ((_, bi) :: rest, off, acc) =
                  let
                    val cShp = constrainedShapeRep bi
                    val cLen = prodShape cShp
                    val xiFlat = T.slice (x, [T.Range {start = SOME off, stop = SOME (off + cLen), step = NONE}])
                    val xi = T.reshape (xiFlat, cShp)
                    val ui = inverseRep bi xi
                  in
                    evalAll (rest, off + cLen, ui :: acc)
                  end
            val parts = evalAll (items, 0, [])
          in
            T.concat {axis = 0} parts
          end
    end

  fun inverse (b : t) (x : T.f64) : T.f64 =
    translateBoundary (fn () => inverseRep b x)

  (* ---- logAbsDetJacobian (`Tensor.f64 -> real`) ---- *)

  fun logAbsDetJacobianRep (b : repr) (u : T.f64) : real =
    let
      val ud = unconstrainedDimRep b
      val uv = checkFiniteTensor ("Bijector.logAbsDetJacobian", u)
      val () = checkShape ("Bijector.logAbsDetJacobian", [ud], T.shape u)
    in
      case b of
        BIdentity _ => 0.0
      | BExp d =>
          let
            fun loop (i, acc) = if i >= d then acc else loop (i + 1, acc + RealVector.sub (uv, i))
          in loop (0, 0.0) end
      | BLowerBounded (_, d) =>
          let
            fun loop (i, acc) = if i >= d then acc else loop (i + 1, acc + RealVector.sub (uv, i))
          in loop (0, 0.0) end
      | BUpperBounded (_, d) =>
          let
            fun loop (i, acc) = if i >= d then acc else loop (i + 1, acc + RealVector.sub (uv, i))
          in loop (0, 0.0) end
      | BInterval (lo, hi, d) =>
          let
            val lnW = Math.ln (hi - lo)
            fun loop (i, acc) =
              if i >= d then acc
              else
                let val ui = RealVector.sub (uv, i)
                in loop (i + 1, acc + lnW - Special.log1pexp ui - Special.log1pexp (~ui)) end
          in loop (0, 0.0) end
      | BStickBreaking k =>
          let
            fun loop (i, acc) =
              if i >= k - 1 then acc
              else
                let
                  val remCount = Real.fromInt (k - 1 - i)
                  val ui = RealVector.sub (uv, i) - Math.ln remCount
                  val term = ~(Special.log1pexp (~ui)) - remCount * Special.log1pexp ui
                in
                  loop (i + 1, acc + term)
                end
          in loop (0, 0.0) end
      | BOrdered k =>
          let
            fun loop (i, acc) = if i >= k then acc else loop (i + 1, acc + RealVector.sub (uv, i))
          in loop (1, 0.0) end
      | BPositiveOrdered k =>
          let
            fun loop (i, acc) = if i >= k then acc else loop (i + 1, acc + RealVector.sub (uv, i))
          in loop (0, 0.0) end
      | BUnitVector k =>
          let
            fun loop (i, acc) =
              if i >= k then ~0.5 * acc
              else
                let val ui = RealVector.sub (uv, i)
                in loop (i + 1, acc + ui * ui) end
          in loop (0, 0.0) end
      | BCorrCholesky k =>
          let
            fun loopRow (i, idx, acc) =
              if i >= k then acc
              else
                let
                  fun loopCol (j, curIdx, rowAcc) =
                    if j >= i then (curIdx, rowAcc)
                    else
                      let
                        val yij = RealVector.sub (uv, curIdx)
                        val w = 0.5 * Real.fromInt (i - j + 1)
                      in
                        loopCol (j + 1, curIdx + 1, rowAcc + w * logSechSqReal yij)
                      end
                  val (nextIdx, rowAcc) = loopCol (0, idx, acc)
                in
                  loopRow (i + 1, nextIdx, rowAcc)
                end
          in
            loopRow (1, 0, 0.0)
          end
      | BCholeskyCov k =>
          let
            fun loopRow (i, idx, acc) =
              if i >= k then acc
              else
                let
                  val diagIdx = idx + i
                  val uii = RealVector.sub (uv, diagIdx)
                in
                  loopRow (i + 1, diagIdx + 1, acc + uii)
                end
          in
            loopRow (0, 0, 0.0)
          end
      | BAffine {logAbsDet, ...} => logAbsDet
      | BCompose {outer, inner} =>
          let
            val mid = forwardRep inner u
          in
            logAbsDetJacobianRep inner u + logAbsDetJacobianRep outer mid
          end
      | BBlock {items, ...} =>
          let
            fun evalAll ([], _, acc) = acc
              | evalAll ((_, bi) :: rest, off, acc) =
                  let
                    val uiLen = unconstrainedDimRep bi
                    val ui = T.slice (u, [T.Range {start = SOME off, stop = SOME (off + uiLen), step = NONE}])
                  in
                    evalAll (rest, off + uiLen, acc + logAbsDetJacobianRep bi ui)
                  end
          in
            evalAll (items, 0, 0.0)
          end
    end

  fun logAbsDetJacobian (b : t) (u : T.f64) : real =
    translateBoundary (fn () => logAbsDetJacobianRep b u)

  (* ---- Differentiable Autograd Helpers ---- *)

  fun lowerTriOnesMat (k : int) : T.f64 =
    T.tabulate D.f64 ([k, k], fn [i, j] => if i >= j then 1.0 else 0.0 | _ => 0.0)

  fun slice1D (v : A.f64, startIdx : int, stopIdx : int) : A.f64 =
    A.slice (v, [T.Range {start = SOME startIdx, stop = SOME stopIdx, step = NONE}])

  fun sechVar (y : A.f64) : A.f64 =
    let
      val twoY = A.scale (2.0, y)
      val spSum = A.add (A.softplus twoY, A.softplus (A.neg twoY))
      val exponent = A.add (A.const (T.full D.f64 (A.shape y, ln2)), A.scale (~0.5, spSum))
    in
      A.exp exponent
    end

  fun logSechSqVar (y : A.f64) : A.f64 =
    let
      val twoY = A.scale (2.0, y)
      val spSum = A.add (A.softplus twoY, A.softplus (A.neg twoY))
    in
      A.sub (A.const (T.full D.f64 (A.shape y, 2.0 * ln2)), spSum)
    end

  fun forwardVarRep (b : repr) (u : A.f64) : A.f64 =
    let
      val ud = unconstrainedDimRep b
      val pu = A.primal u
      val _ = checkFiniteTensor ("Bijector.forwardVar", pu)
      val () = checkShape ("Bijector.forwardVar", [ud], T.shape pu)
    in
      case b of
        BIdentity _ => u
      | BExp _ => A.exp u
      | BLowerBounded (lo, _) =>
          A.add (A.const (T.scalar D.f64 lo), A.exp u)
      | BUpperBounded (hi, _) =>
          A.sub (A.const (T.scalar D.f64 hi), A.exp u)
      | BInterval (lo, hi, _) =>
          A.add (A.const (T.scalar D.f64 lo),
                 A.scale (hi - lo, A.sigmoid u))
      | BStickBreaking k =>
          let
            val shifts = T.tabulate D.f64 ([k - 1],
              fn [i] => Math.ln (Real.fromInt (k - 1 - i)) | _ => 0.0)
            val shifted = A.sub (u, A.const shifts)
            val z = A.sigmoid shifted
            val oneMinusZ = A.sigmoid (A.neg shifted)
            val one1 = A.const (T.ones D.f64 [1])
            fun build (i, rem, acc) =
              if i >= k - 1 then
                A.concat {axis = 0} (List.rev (rem :: acc))
              else
                let
                  val zi = slice1D (z, i, i + 1)
                  val omzi = slice1D (oneMinusZ, i, i + 1)
                  val xi = A.mul (rem, zi)
                  val nextRem = A.mul (rem, omzi)
                  val _ = one1
                in
                  build (i + 1, nextRem, xi :: acc)
                end
          in
            build (0, one1, [])
          end
      | BOrdered k =>
          if k = 1 then u
          else
            let
              val u0 = slice1D (u, 0, 1)
              val uTail = slice1D (u, 1, k)
              val v = A.concat {axis = 0} [u0, A.exp uTail]
              val m = A.const (lowerTriOnesMat k)
            in
              A.reshape (A.matmul (m, A.reshape (v, [k, 1])), [k])
            end
      | BPositiveOrdered k =>
          let
            val v = A.exp u
            val m = A.const (lowerTriOnesMat k)
          in
            A.reshape (A.matmul (m, A.reshape (v, [k, 1])), [k])
          end
      | BUnitVector _ =>
          let
            val normP = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} pu)
            val () =
              if normP <= 0.0 orelse not (Real.isFinite normP) then
                StatsError.fail (StatsError.InvalidInput, "Bijector.unitVector: zero or non-finite norm")
              else ()
            val norm = A.sqrt (A.sum {axes = NONE, keepdims = false} (A.mul (u, u)))
          in
            A.divOp (u, norm)
          end
      | BCorrCholesky k =>
          let
            val zAll = A.tanh u
            val sAll = sechVar u
            val one1 = A.const (T.ones D.f64 [1])
            val row0 = A.concat {axis = 0}
              [one1, A.const (T.zeros D.f64 [k - 1])]
            fun buildRows (i, idx, rowAcc) =
              if i >= k then A.stack {axis = 0} (List.rev rowAcc)
              else
                let
                  fun buildCols (j, rem, curIdx, colAcc) =
                    if j >= i then
                      let
                        val diagPart = rem :: colAcc
                        val parts =
                          if i < k - 1 then
                            List.rev (A.const (T.zeros D.f64 [k - 1 - i]) :: diagPart)
                          else
                            List.rev diagPart
                      in
                        (A.concat {axis = 0} parts, curIdx)
                      end
                    else
                      let
                        val zij = slice1D (zAll, curIdx, curIdx + 1)
                        val sij = slice1D (sAll, curIdx, curIdx + 1)
                        val lij = A.mul (zij, rem)
                      in
                        buildCols (j + 1, A.mul (rem, sij), curIdx + 1, lij :: colAcc)
                      end
                  val (rowI, nextIdx) = buildCols (0, one1, idx, [])
                in
                  buildRows (i + 1, nextIdx, rowI :: rowAcc)
                end
          in
            buildRows (1, 0, [row0])
          end
      | BCholeskyCov k =>
          let
            fun buildRows (i, idx, rowAcc) =
              if i >= k then A.stack {axis = 0} (List.rev rowAcc)
              else
                let
                  val off =
                    if i > 0 then [slice1D (u, idx, idx + i)] else []
                  val diag = [A.exp (slice1D (u, idx + i, idx + i + 1))]
                  val zeros =
                    if i < k - 1 then [A.const (T.zeros D.f64 [k - 1 - i])] else []
                  val rowI = A.concat {axis = 0} (off @ diag @ zeros)
                in
                  buildRows (i + 1, idx + i + 1, rowI :: rowAcc)
                end
          in
            buildRows (0, 0, [])
          end
      | BAffine {shift, scale, ...} =>
          A.add (A.const shift, A.mul (A.const scale, u))
      | BCompose {outer, inner} =>
          forwardVarRep outer (forwardVarRep inner u)
      | BBlock {totalC, items, ...} =>
          let
            fun evalAll ([], _, acc) = List.rev acc
              | evalAll ((_, bi) :: rest, off, acc) =
                  let
                    val uiLen = unconstrainedDimRep bi
                    val ui = slice1D (u, off, off + uiLen)
                    val xi = A.reshape (forwardVarRep bi ui, [prodShape (constrainedShapeRep bi)])
                  in
                    evalAll (rest, off + uiLen, xi :: acc)
                  end
          in
            A.reshape (A.concat {axis = 0} (evalAll (items, 0, [])), [totalC])
          end
    end

  fun forwardVar (b : t) (u : A.f64) : A.f64 =
    translateBoundary (fn () => forwardVarRep b u)

  fun logAbsDetJacobianVarRep (b : repr) (u : A.f64) : A.f64 =
    let
      val ud = unconstrainedDimRep b
      val pu = A.primal u
      val _ = checkFiniteTensor ("Bijector.logAbsDetJacobianVar", pu)
      val () = checkShape ("Bijector.logAbsDetJacobianVar", [ud], T.shape pu)
    in
      case b of
        BIdentity _ => A.const (T.scalar D.f64 0.0)
      | BExp _ => A.sum {axes = NONE, keepdims = false} u
      | BLowerBounded _ => A.sum {axes = NONE, keepdims = false} u
      | BUpperBounded _ => A.sum {axes = NONE, keepdims = false} u
      | BInterval (lo, hi, d) =>
          let
            val lnW = Real.fromInt d * Math.ln (hi - lo)
            val terms = A.neg (A.add (A.softplus u, A.softplus (A.neg u)))
          in
            A.add (A.const (T.scalar D.f64 lnW),
                   A.sum {axes = NONE, keepdims = false} terms)
          end
      | BStickBreaking k =>
          let
            val shifts = T.tabulate D.f64 ([k - 1],
              fn [i] => Math.ln (Real.fromInt (k - 1 - i)) | _ => 0.0)
            val weights = T.tabulate D.f64 ([k - 1],
              fn [i] => Real.fromInt (k - 1 - i) | _ => 0.0)
            val shifted = A.sub (u, A.const shifts)
            val term = A.neg (A.add (A.softplus (A.neg shifted),
                                     A.mul (A.const weights, A.softplus shifted)))
          in
            A.sum {axes = NONE, keepdims = false} term
          end
      | BOrdered k =>
          if k = 1 then A.const (T.scalar D.f64 0.0)
          else A.sum {axes = NONE, keepdims = false} (slice1D (u, 1, k))
      | BPositiveOrdered _ =>
          A.sum {axes = NONE, keepdims = false} u
      | BUnitVector _ =>
          A.scale (~0.5, A.sum {axes = NONE, keepdims = false} (A.mul (u, u)))
      | BCorrCholesky k =>
          let
            val m = k * (k - 1) div 2
            val wArr = RealArray.array (m, 0.0)
            fun fillW (i, idx) =
              if i >= k then ()
              else
                let
                  fun fillCol (j, curIdx) =
                    if j >= i then curIdx
                    else
                      (RealArray.update (wArr, curIdx, 0.5 * Real.fromInt (i - j + 1));
                       fillCol (j + 1, curIdx + 1))
                in
                  fillW (i + 1, fillCol (0, idx))
                end
            val () = fillW (1, 0)
            val wTensor = T.fromRealVector ([m], RealArray.vector wArr)
            val terms = A.mul (A.const wTensor, logSechSqVar u)
          in
            A.sum {axes = NONE, keepdims = false} terms
          end
      | BCholeskyCov k =>
          let
            val diagIdxs = Vector.tabulate (k, fn i => (i + 1) * (i + 2) div 2 - 1)
            val diags = A.indexSelect {axis = 0} (u, diagIdxs)
          in
            A.sum {axes = NONE, keepdims = false} diags
          end
      | BAffine {logAbsDet, ...} =>
          A.const (T.scalar D.f64 logAbsDet)
      | BCompose {outer, inner} =>
          let
            val mid = forwardVarRep inner u
          in
            A.add (logAbsDetJacobianVarRep inner u,
                   logAbsDetJacobianVarRep outer mid)
          end
      | BBlock {items, ...} =>
          let
            fun evalAll ([], _, acc) = acc
              | evalAll ((_, bi) :: rest, off, acc) =
                  let
                    val uiLen = unconstrainedDimRep bi
                    val ui = slice1D (u, off, off + uiLen)
                    val term = logAbsDetJacobianVarRep bi ui
                  in
                    evalAll (rest, off + uiLen, A.add (acc, term))
                  end
          in
            evalAll (items, 0, A.const (T.scalar D.f64 0.0))
          end
    end

  fun logAbsDetJacobianVar (b : t) (u : A.f64) : A.f64 =
    translateBoundary (fn () => logAbsDetJacobianVarRep b u)
end
