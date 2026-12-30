(* Automatic differentiation hooks bridging `Autograd` and `Dual` to
   optimization models, Curtis-Powell-Reid graph-colored sparse Jacobians and
   Hessians, and NAG `e04ya` derivative checking.

   Implements: OPT_AUTOGRAD *)
structure OptAutograd :> OPT_AUTOGRAD =
struct
  structure E = OptError
  structure C = OptCommon

  datatype diff_method =
      CentralFd
    | ComplexStep

  type check_options = {
    step : real option,
    rtol : real,
    atol : real,
    method : diff_method
  }

  type entry_diag = {
    row : int,
    col : int,
    analytic : real,
    numeric : real,
    absErr : real,
    relErr : real,
    ok : bool
  }

  type check_report = {
    ok : bool,
    maxAbsErr : real,
    maxRelErr : real,
    worstEntry : entry_diag option,
    entries : entry_diag list
  }

  val defaultCheckOptions : check_options = {
    step = NONE,
    rtol = 1.0e~4,
    atol = 1.0e~5,
    method = CentralFd
  }

  fun validateCheckOpts (opts : check_options) : unit =
    let
      val () =
        if not (Real.isFinite (#rtol opts)) orelse #rtol opts < 0.0 then
          E.fail (E.InvalidConfig, "rtol must be finite and non-negative")
        else if not (Real.isFinite (#atol opts)) orelse #atol opts < 0.0 then
          E.fail (E.InvalidConfig, "atol must be finite and non-negative")
        else ()
    in
      case #step opts of
        NONE => ()
      | SOME h =>
          if not (Real.isFinite h) orelse h <= 0.0 then
            E.fail (E.InvalidConfig, "step must be finite and strictly positive")
          else ()
    end

  fun valueAndGrad (f : Autograd.f64 -> Autograd.f64) (x : RealVector.vector) : real * RealVector.vector =
    let
      val () = C.checkFiniteVec ("x", x)
      val xT = C.vecToTensor1 x
      val (vT, gT) =
        Autograd.valueAndGrad f xT
        handle ex => E.fail (E.ShapeMismatch, "Autograd.valueAndGrad failed: " ^ General.exnMessage ex)
      val v = Tensor.item vT
      val g = Tensor.toRealVector gT
      val () = C.checkFinite ("f(x)", v)
      val () = C.checkFiniteVec ("grad f(x)", g)
    in
      (v, g)
    end

  fun grad (f : Autograd.f64 -> Autograd.f64) (x : RealVector.vector) : RealVector.vector =
    #2 (valueAndGrad f x)

  fun valueAndGradDual (f : Dual.t vector -> Dual.t) (x : RealVector.vector) : real * RealVector.vector =
    let
      val () = C.checkFiniteVec ("x", x)
      val n = RealVector.length x
      val g = RealArray.array (n, 0.0)
      val fVal = ref 0.0
      fun evalCol j =
        let
          val inp = Vector.tabulate (n, fn k =>
            Dual.make (RealVector.sub (x, k), if k = j then 1.0 else 0.0))
          val out = f inp
          val p = Dual.primal out
          val t = Dual.tangent out
          val () = C.checkFinite ("f(x)", p)
          val () = C.checkFinite ("df/dx[" ^ Int.toString j ^ "]", t)
        in
          if j = 0 then fVal := p else ();
          RealArray.update (g, j, t)
        end
      fun loop j =
        if j >= n then ()
        else (evalCol j; loop (j + 1))
    in
      if n = 0 then
        let
          val out = f (Vector.fromList [])
          val p = Dual.primal out
          val () = C.checkFinite ("f(x)", p)
        in
          (p, C.zerosVec 0)
        end
      else
        (loop 0; (!fVal, RealArray.vector g))
    end

  fun jacobianDense (f : Autograd.f64 -> Autograd.f64) (x : RealVector.vector) : Tensor.f64 =
    let
      val () = C.checkFiniteVec ("x", x)
      val xT = C.vecToTensor1 x
      val jT =
        Autograd.jacrev f xT
        handle ex => E.fail (E.ShapeMismatch, "Autograd.jacrev failed: " ^ General.exnMessage ex)
      val () =
        case Tensor.shape jT of
          [_, _] => C.checkFiniteTensor ("jacobian", jT)
        | _ => E.fail (E.ShapeMismatch, "jacobianDense requires 1-D vector output")
    in
      jT
    end

  fun hvp (f : Autograd.f64 -> Autograd.f64) (x : RealVector.vector, v : RealVector.vector) : RealVector.vector =
    let
      val () = C.checkFiniteVec ("x", x)
      val () = C.checkFiniteVec ("v", v)
      val () =
        if RealVector.length x <> RealVector.length v then
          E.fail (E.ShapeMismatch, "hvp vector lengths must match")
        else ()
      val outT =
        Autograd.hvp f (C.vecToTensor1 x, C.vecToTensor1 v)
        handle ex => E.fail (E.ShapeMismatch, "Autograd.hvp failed: " ^ General.exnMessage ex)
      val out = Tensor.toRealVector outT
      val () = C.checkFiniteVec ("hvp", out)
    in
      out
    end

  fun hessian (f : Autograd.f64 -> Autograd.f64) (x : RealVector.vector) : Tensor.f64 =
    let
      val () = C.checkFiniteVec ("x", x)
      val hT =
        Autograd.hessian f (C.vecToTensor1 x)
        handle ex => E.fail (E.ShapeMismatch, "Autograd.hessian failed: " ^ General.exnMessage ex)
      val () = C.checkFiniteTensor ("hessian", hT)
    in
      C.symmetrizeTensor hT
    end

  (* ---- Curtis-Powell-Reid Column Conflict Graph Coloring ---- *)

  fun dedupInts (xs : int list) : int list =
    let
      val sorted = ListSort.sort Int.compare xs
      fun go ([], acc) = List.rev acc
        | go (a :: rest, acc) =
            case acc of
              b :: _ => if a = b then go (rest, acc) else go (rest, a :: acc)
            | [] => go (rest, [a])
    in
      go (sorted, [])
    end

  fun colorColumns ({rows, cols, pattern} : {rows : int, cols : int, pattern : (int * int) list})
      : {numColors : int, colors : int vector} =
    let
      val () =
        if rows < 0 orelse cols < 0 then
          E.fail (E.ShapeMismatch, "colorColumns requires non-negative rows and cols")
        else ()
      val rowCols = Array.array (rows, [] : int list)
      val colUsed = Array.array (cols, false)
      val () = List.app (fn (r, c) =>
        if r < 0 orelse r >= rows orelse c < 0 orelse c >= cols then
          E.fail (E.ShapeMismatch,
            "pattern index (" ^ Int.toString r ^ ", " ^ Int.toString c ^ ") out of bounds")
        else
          (Array.update (rowCols, r, c :: Array.sub (rowCols, r));
           Array.update (colUsed, c, true))) pattern
      (* Build conflict adjacency lists per column *)
      val adj = Array.array (cols, [] : int list)
      fun buildRow r =
        if r >= rows then ()
        else
          let
            val cs = dedupInts (Array.sub (rowCols, r))
            fun addPairs [] = ()
              | addPairs (u :: rest) =
                  (List.app (fn v =>
                     (Array.update (adj, u, v :: Array.sub (adj, u));
                      Array.update (adj, v, u :: Array.sub (adj, v)))) rest;
                   addPairs rest)
          in
            addPairs cs;
            buildRow (r + 1)
          end
      val () = buildRow 0
      val deg = Array.tabulate (cols, fn c =>
        let val u = dedupInts (Array.sub (adj, c))
        in Array.update (adj, c, u); List.length u end)
      (* Welsh-Powell largest-degree-first ordering *)
      val order = ListSort.sort (fn (a, b) =>
        case Int.compare (Array.sub (deg, b), Array.sub (deg, a)) of
          EQUAL => Int.compare (a, b)
        | ord => ord) (List.tabulate (cols, fn i => i))
      val colors = Array.array (cols, ~1)
      val maxCol = ref ~1
      val usedMark = Array.array (cols + 1, ~1)
      val () = List.app (fn c =>
        if not (Array.sub (colUsed, c)) then
          (Array.update (colors, c, 0);
           if !maxCol < 0 then maxCol := 0 else ())
        else
          let
            val () = List.app (fn nb =>
              let val nc = Array.sub (colors, nb)
              in if nc >= 0 then Array.update (usedMark, nc, c) else () end) (Array.sub (adj, c))
            fun findColor k =
              if Array.sub (usedMark, k) <> c then k else findColor (k + 1)
            val chosen = findColor 0
          in
            Array.update (colors, c, chosen);
            if chosen > !maxCol then maxCol := chosen else ()
          end) order
      val numColors = if cols = 0 then 0 else !maxCol + 1
    in
      {numColors = numColors, colors = Array.vector colors}
    end

  fun dedupPattern (pattern : (int * int) list) : (int * int) list =
    let
      val sorted = ListSort.sort (fn ((r1, c1), (r2, c2)) =>
        case Int.compare (r1, r2) of
          EQUAL => Int.compare (c1, c2)
        | ord => ord) pattern
      fun go ([], acc) = List.rev acc
        | go (p :: rest, acc) =
            case acc of
              q :: _ => if p = q then go (rest, acc) else go (rest, p :: acc)
            | [] => go (rest, [p])
    in
      go (sorted, [])
    end

  fun sparseJacobian ({f, rows, pattern} : {
        f : Dual.t vector -> Dual.t vector,
        rows : int,
        pattern : (int * int) list
      }) (x : RealVector.vector) : SparseMat.f64 =
    let
      val () = C.checkFiniteVec ("x", x)
      val cols = RealVector.length x
      val pat = dedupPattern pattern
      val {numColors, colors} = colorColumns {rows = rows, cols = cols, pattern = pat}
      (* Group pattern entries by column color *)
      val byColor = Array.array (numColors, [] : (int * int) list)
      val () = List.app (fn (r, c) =>
        let val k = Vector.sub (colors, c)
        in Array.update (byColor, k, (r, c) :: Array.sub (byColor, k)) end) pat
      fun evalColor (k, acc) =
        if k >= numColors then acc
        else
          case Array.sub (byColor, k) of
            [] => evalColor (k + 1, acc)
          | entriesK =>
              let
                val inp = Vector.tabulate (cols, fn j =>
                  Dual.make (RealVector.sub (x, j), if Vector.sub (colors, j) = k then 1.0 else 0.0))
                val y = f inp
                val () =
                  if Vector.length y <> rows then
                    E.fail (E.ShapeMismatch, "sparseJacobian callback output length does not match rows")
                  else ()
                val acc' = List.foldl (fn ((r, c), a) =>
                  let
                    val d = Dual.tangent (Vector.sub (y, r))
                    val () = C.checkFinite ("J[" ^ Int.toString r ^ "," ^ Int.toString c ^ "]", d)
                  in
                    (r, c, d) :: a
                  end) acc entriesK
              in
                evalColor (k + 1, acc')
              end
      val triplets = evalColor (0, [])
    in
      SparseMat.fromTriplets TensorDtype.f64 {rows = rows, cols = cols, entries = triplets}
    end

  fun sparseJacobianFd ({f, rows, pattern, step} : {
        f : RealVector.vector -> RealVector.vector,
        rows : int,
        pattern : (int * int) list,
        step : real option
      }) (x : RealVector.vector) : SparseMat.f64 =
    let
      val () = C.checkFiniteVec ("x", x)
      val () =
        case step of
          NONE => ()
        | SOME h =>
            if not (Real.isFinite h) orelse h <= 0.0 then
              E.fail (E.InvalidConfig, "step must be finite and positive")
            else ()
      val cols = RealVector.length x
      val pat = dedupPattern pattern
      val {numColors, colors} = colorColumns {rows = rows, cols = cols, pattern = pat}
      val byColor = Array.array (numColors, [] : (int * int) list)
      val () = List.app (fn (r, c) =>
        let val k = Vector.sub (colors, c)
        in Array.update (byColor, k, (r, c) :: Array.sub (byColor, k)) end) pat
      val steps = RealVector.tabulate (cols, fn j =>
        case step of
          SOME h => h
        | NONE => C.cbrtEps * Real.max (1.0, Real.abs (RealVector.sub (x, j))))
      fun evalColor (k, acc) =
        if k >= numColors then acc
        else
          case Array.sub (byColor, k) of
            [] => evalColor (k + 1, acc)
          | entriesK =>
              let
                val xp = RealVector.tabulate (cols, fn j =>
                  if Vector.sub (colors, j) = k then
                    RealVector.sub (x, j) + RealVector.sub (steps, j)
                  else RealVector.sub (x, j))
                val xm = RealVector.tabulate (cols, fn j =>
                  if Vector.sub (colors, j) = k then
                    RealVector.sub (x, j) - RealVector.sub (steps, j)
                  else RealVector.sub (x, j))
                val yp = f xp
                val ym = f xm
                val () =
                  if RealVector.length yp <> rows orelse RealVector.length ym <> rows then
                    E.fail (E.ShapeMismatch, "sparseJacobianFd callback output length does not match rows")
                  else ()
                val () = C.checkFiniteVec ("f(x+h)", yp)
                val () = C.checkFiniteVec ("f(x-h)", ym)
                val acc' = List.foldl (fn ((r, c), a) =>
                  let
                    val h = RealVector.sub (steps, c)
                    val d = (RealVector.sub (yp, r) - RealVector.sub (ym, r)) / (2.0 * h)
                  in
                    (r, c, d) :: a
                  end) acc entriesK
              in
                evalColor (k + 1, acc')
              end
      val triplets = evalColor (0, [])
    in
      SparseMat.fromTriplets TensorDtype.f64 {rows = rows, cols = cols, entries = triplets}
    end

  fun sparseHessian ({f, pattern} : {
        f : Autograd.f64 -> Autograd.f64,
        pattern : (int * int) list
      }) (x : RealVector.vector) : SparseMat.f64 =
    let
      val () = C.checkFiniteVec ("x", x)
      val n = RealVector.length x
      (* Symmetrize pattern so both (i,j) and (j,i) are captured *)
      val symPat = dedupPattern (List.foldl (fn ((r, c), acc) => (r, c) :: (c, r) :: acc) [] pattern)
      val {numColors, colors} = colorColumns {rows = n, cols = n, pattern = symPat}
      val byColor = Array.array (numColors, [] : (int * int) list)
      val () = List.app (fn (r, c) =>
        let val k = Vector.sub (colors, c)
        in Array.update (byColor, k, (r, c) :: Array.sub (byColor, k)) end) symPat
      fun evalColor (k, acc) =
        if k >= numColors then acc
        else
          case Array.sub (byColor, k) of
            [] => evalColor (k + 1, acc)
          | entriesK =>
              let
                val seed = RealVector.tabulate (n, fn j =>
                  if Vector.sub (colors, j) = k then 1.0 else 0.0)
                val hv = hvp f (x, seed)
                val acc' = List.foldl (fn ((r, c), a) =>
                  (r, c, RealVector.sub (hv, r)) :: a) acc entriesK
              in
                evalColor (k + 1, acc')
              end
      val raw = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = evalColor (0, [])}
    in
      C.symmetrizeSparse raw
    end

  (* ---- NAG e04ya Derivative Checkers ---- *)

  fun makeDiag (opts : check_options, row : int, col : int, a : real, num : real) : entry_diag =
    let
      val absE = Real.abs (a - num)
      val scale = Real.max (1.0, Real.max (Real.abs a, Real.abs num))
      val relE = absE / scale
      val passed = absE <= #atol opts + #rtol opts * Real.max (Real.abs a, Real.abs num)
    in
      {row = row, col = col, analytic = a, numeric = num, absErr = absE, relErr = relE, ok = passed}
    end

  fun summarizeDiags (entries : entry_diag list) : check_report =
    let
      fun step (d : entry_diag, (okAll, maxAbs, maxRel, worstOpt)) =
        let
          val okAll' = okAll andalso #ok d
          val maxAbs' = Real.max (maxAbs, #absErr d)
          val maxRel' = Real.max (maxRel, #relErr d)
          val worst' =
            case worstOpt of
              NONE => SOME d
            | SOME w => if #relErr d > #relErr w then SOME d else SOME w
        in
          (okAll', maxAbs', maxRel', worst')
        end
      val (okAll, maxAbs, maxRel, worstOpt) = List.foldl step (true, 0.0, 0.0, NONE) entries
    in
      {ok = okAll, maxAbsErr = maxAbs, maxRelErr = maxRel, worstEntry = worstOpt, entries = entries}
    end

  fun checkGrad (opts : check_options) ({f, grad = gradFn, fComplex} : {
        f : RealVector.vector -> real,
        grad : RealVector.vector -> RealVector.vector,
        fComplex : (Complex.t vector -> Complex.t) option
      }) (x : RealVector.vector) : check_report =
    let
      val () = validateCheckOpts opts
      val () = C.checkFiniteVec ("x", x)
      val n = RealVector.length x
      val gAnal = gradFn x
      val () =
        if RealVector.length gAnal <> n then
          E.fail (E.ShapeMismatch, "analytic gradient length does not match x")
        else C.checkFiniteVec ("analytic grad", gAnal)
      fun numDeriv j =
        let
          val xj = RealVector.sub (x, j)
        in
          case (#method opts, fComplex) of
            (ComplexStep, SOME fc) =>
              let
                val h = case #step opts of SOME s => s | NONE => 1.0e~30 * Real.max (1.0, Real.abs xj)
                val xc = Vector.tabulate (n, fn k =>
                  if k = j then Complex.rect (xj, h) else Complex.fromReal (RealVector.sub (x, k)))
                val yc = fc xc
                val d = #im yc / h
                val () = C.checkFinite ("complex-step deriv", d)
              in
                d
              end
          | _ =>
              let
                val h = case #step opts of SOME s => s | NONE => C.cbrtEps * Real.max (1.0, Real.abs xj)
                val xp = RealVector.tabulate (n, fn k =>
                  if k = j then xj + h else RealVector.sub (x, k))
                val xm = RealVector.tabulate (n, fn k =>
                  if k = j then xj - h else RealVector.sub (x, k))
                val fp = f xp
                val fm = f xm
                val () = C.checkFinite ("f(x+h)", fp)
                val () = C.checkFinite ("f(x-h)", fm)
              in
                (fp - fm) / (2.0 * h)
              end
        end
      val entries = List.tabulate (n, fn j =>
        makeDiag (opts, 0, j, RealVector.sub (gAnal, j), numDeriv j))
    in
      summarizeDiags entries
    end

  fun checkJacobian (opts : check_options) ({f, jac, fComplex} : {
        f : RealVector.vector -> RealVector.vector,
        jac : RealVector.vector -> Tensor.f64,
        fComplex : (Complex.t vector -> Complex.t vector) option
      }) (x : RealVector.vector) : check_report =
    let
      val () = validateCheckOpts opts
      val () = C.checkFiniteVec ("x", x)
      val n = RealVector.length x
      val y0 = f x
      val () = C.checkFiniteVec ("f(x)", y0)
      val m = RealVector.length y0
      val jT = jac x
      val () =
        case Tensor.shape jT of
          [r, c] =>
            if r <> m orelse c <> n then
              E.fail (E.ShapeMismatch, "analytic Jacobian shape does not match [m, n]")
            else C.checkFiniteTensor ("analytic Jacobian", jT)
        | _ => E.fail (E.ShapeMismatch, "analytic Jacobian must be a 2-D tensor")
      val jFlat = Tensor.toRealVector jT
      fun numCol j =
        let
          val xj = RealVector.sub (x, j)
        in
          case (#method opts, fComplex) of
            (ComplexStep, SOME fc) =>
              let
                val h = case #step opts of SOME s => s | NONE => 1.0e~30 * Real.max (1.0, Real.abs xj)
                val xc = Vector.tabulate (n, fn k =>
                  if k = j then Complex.rect (xj, h) else Complex.fromReal (RealVector.sub (x, k)))
                val yc = fc xc
                val () =
                  if Vector.length yc <> m then
                    E.fail (E.ShapeMismatch, "complex callback output length mismatch")
                  else ()
              in
                RealVector.tabulate (m, fn i =>
                  let val d = #im (Vector.sub (yc, i)) / h
                  in C.checkFinite ("complex-step jac", d); d end)
              end
          | _ =>
              let
                val h = case #step opts of SOME s => s | NONE => C.cbrtEps * Real.max (1.0, Real.abs xj)
                val xp = RealVector.tabulate (n, fn k =>
                  if k = j then xj + h else RealVector.sub (x, k))
                val xm = RealVector.tabulate (n, fn k =>
                  if k = j then xj - h else RealVector.sub (x, k))
                val yp = f xp
                val ym = f xm
                val () =
                  if RealVector.length yp <> m orelse RealVector.length ym <> m then
                    E.fail (E.ShapeMismatch, "perturbed f(x) length mismatch")
                  else ()
                val () = C.checkFiniteVec ("f(x+h)", yp)
                val () = C.checkFiniteVec ("f(x-h)", ym)
              in
                RealVector.tabulate (m, fn i =>
                  (RealVector.sub (yp, i) - RealVector.sub (ym, i)) / (2.0 * h))
              end
        end
      val cols = Vector.tabulate (n, numCol)
      fun buildEntries (i, j, acc) =
        if i >= m then List.rev acc
        else if j >= n then buildEntries (i + 1, 0, acc)
        else
          let
            val a = RealVector.sub (jFlat, i * n + j)
            val num = RealVector.sub (Vector.sub (cols, j), i)
          in
            buildEntries (i, j + 1, makeDiag (opts, i, j, a, num) :: acc)
          end
    in
      summarizeDiags (buildEntries (0, 0, []))
    end

  fun checkHessian (opts : check_options) ({grad = gradFn, hess, gradComplex} : {
        grad : RealVector.vector -> RealVector.vector,
        hess : RealVector.vector -> Tensor.f64,
        gradComplex : (Complex.t vector -> Complex.t vector) option
      }) (x : RealVector.vector) : check_report =
    checkJacobian opts {f = gradFn, jac = hess, fComplex = gradComplex} x
end
