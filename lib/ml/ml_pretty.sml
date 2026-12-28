(* Pretty-printing documents and tabular/tree summaries for machine learning
   metrics, cross-validation results, hyperparameter search leaderboards,
   fitted models, feature importances, and Shapley explanations.

   Implements: ML_PRETTY *)
structure MlPretty :> ML_PRETTY =
struct
  type print_options = {
    precision : int,
    maxRows : int,
    maxDepth : int,
    lineWidth : int,
    unicode : bool
  }

  val defaultOptions : print_options = {
    precision = 4,
    maxRows = 20,
    maxDepth = 4,
    lineWidth = 80,
    unicode = false
  }

  (* ---- Formatting Primitives ---- *)

  fun clampPrec (opts : print_options) : int =
    Int.max (0, Int.min (12, #precision opts))

  fun clampRows (opts : print_options) : int =
    Int.max (1, #maxRows opts)

  fun clampDepth (opts : print_options) : int =
    Int.max (0, #maxDepth opts)

  fun clampWidth (opts : print_options) : int =
    Int.max (20, #lineWidth opts)

  fun fixTilde (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun sanitizeText (s : string) : string =
    let
      val n = String.size s
      fun hasCtrl i =
        if i >= n then false
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b < 32 orelse b = 127 then true
            else if b = 194 andalso i + 1 < n then
              let val b2 = Char.ord (String.sub (s, i + 1))
              in (b2 >= 128 andalso b2 <= 159) orelse hasCtrl (i + 1) end
            else hasCtrl (i + 1)
          end
    in
      if not (hasCtrl 0) then s
      else
        let
          fun lp (i, accRev) =
            if i >= n then String.implode (List.rev accRev)
            else
              let
                val c = String.sub (s, i)
                val b = Char.ord c
              in
                if b < 32 orelse b = 127 then
                  lp (i + 1, #" " :: accRev)
                else if b = 194 andalso i + 1 < n then
                  let val b2 = Char.ord (String.sub (s, i + 1))
                  in
                    if b2 >= 128 andalso b2 <= 159 then lp (i + 2, #" " :: accRev)
                    else lp (i + 1, c :: accRev)
                  end
                else
                  lp (i + 1, c :: accRev)
              end
        in
          lp (0, [])
        end
    end

  fun fmtInt (n : int) : string =
    fixTilde (Int.toString n)

  fun fmtInt64 (n : Int64.int) : string =
    fixTilde (Int64.toString n)

  fun fmtReal (opts : print_options) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val p = clampPrec opts
        val ax = Real.abs x
        val eff = if ax < 0.5e~14 then 0.0 else x
        val raw =
          if Real.== (eff, 0.0) then
            if p = 0 then "0" else "0." ^ CharVector.tabulate (p, fn _ => #"0")
          else if ax >= 1.0e7 orelse (ax > 0.0 andalso ax < 1.0e~4) then
            Real.fmt (StringCvt.SCI (SOME p)) eff
          else
            Real.fmt (StringCvt.FIX (SOME p)) eff
      in
        fixTilde raw
      end

  fun fmtSignedReal (opts : print_options) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "+inf"
    else
      let
        val eff = if Real.abs x < 0.5e~14 then 0.0 else x
        val s = fmtReal opts eff
      in
        if eff >= 0.0 andalso (String.size s = 0 orelse String.sub (s, 0) <> #"-") then
          "+" ^ s
        else
          s
      end

  fun fmtBool (b : bool) : string =
    if b then "true" else "false"

  fun sepDot (opts : print_options) : string =
    if #unicode opts then " \194\183 " else " | "

  fun dispWidth (s : string) : int =
    let
      val n = String.size s
      fun lp (i, cols) =
        if i >= n then cols
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b >= 128 andalso b < 192 then lp (i + 1, cols)
            else lp (i + 1, cols + 1)
          end
    in
      lp (0, 0)
    end

  fun repeatStr (n : int, s : string) : string =
    if n <= 0 then ""
    else String.concat (List.tabulate (n, fn _ => s))

  fun padLeft (w : int, s : string) : string =
    let val k = w - dispWidth s
    in if k <= 0 then s else CharVector.tabulate (k, fn _ => #" ") ^ s end

  fun padRight (w : int, s : string) : string =
    let val k = w - dispWidth s
    in if k <= 0 then s else s ^ CharVector.tabulate (k, fn _ => #" ") end

  fun joinLines ([] : unit Pretty.doc list) : unit Pretty.doc = Pretty.empty
    | joinLines [d] = d
    | joinLines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinLines ds]

  (* ---- Boxed / Aligned Table Builder ---- *)

  datatype align_dir = AlignLeft | AlignRight

  fun makeTableDoc (opts : print_options)
                   (aligns : align_dir list)
                   (headers : string list)
                   (rows : string list list) : unit Pretty.doc =
    let
      val nCols = List.length headers
      val widthsArr = Array.array (nCols, 0)
      fun updWidths (cells : string list) : unit =
        let
          fun lp (_, []) = ()
            | lp (c, s :: ss) =
                (if c < nCols then
                   let val w = dispWidth s
                   in if w > Array.sub (widthsArr, c) then Array.update (widthsArr, c, w) else () end
                 else ();
                 lp (c + 1, ss))
        in
          lp (0, cells)
        end
      val () = updWidths headers
      val () = List.app updWidths rows
      val widths = List.tabulate (nCols, fn c => Array.sub (widthsArr, c))

      val uni = #unicode opts
      val hCh = if uni then "\226\148\128" else "-"
      val vCh = if uni then "\226\148\130" else "|"
      val tlCh = if uni then "\226\148\140" else "+"
      val tmCh = if uni then "\226\148\172" else "+"
      val trCh = if uni then "\226\148\144" else "+"
      val mlCh = if uni then "\226\148\156" else "+"
      val mmCh = if uni then "\226\148\188" else "+"
      val mrCh = if uni then "\226\148\164" else "+"
      val blCh = if uni then "\226\148\148" else "+"
      val bmCh = if uni then "\226\148\180" else "+"
      val brCh = if uni then "\226\148\152" else "+"

      fun ruleLine (l : string, m : string, r : string) : unit Pretty.doc =
        let
          val segs = List.map (fn w => repeatStr (w + 2, hCh)) widths
        in
          Pretty.text (l ^ String.concatWith m segs ^ r)
        end

      fun rowLine (useAlign : bool) (cells : string list) : unit Pretty.doc =
        let
          fun fmtCells (_, _, []) = []
            | fmtCells (w :: ws, a :: als, s :: ss) =
                let
                  val padded =
                    if not useAlign then padRight (w, s)
                    else
                      case a of
                        AlignLeft => padRight (w, s)
                      | AlignRight => padLeft (w, s)
                in
                  (" " ^ padded ^ " ") :: fmtCells (ws, als, ss)
                end
            | fmtCells _ = []
        in
          Pretty.text (vCh ^ String.concatWith vCh (fmtCells (widths, aligns, cells)) ^ vCh)
        end

      val topRule = ruleLine (tlCh, tmCh, trCh)
      val midRule = ruleLine (mlCh, mmCh, mrCh)
      val botRule = ruleLine (blCh, bmCh, brCh)
      val hdrLine = rowLine false headers
      val bodyLines = List.map (rowLine true) rows
    in
      joinLines ([topRule, hdrLine, midRule] @ bodyLines @ [botRule])
    end

  (* ---- Numeric Vector Stats & NaN-Safe O(n log n) Sorts ---- *)

  fun cmpRealAscSafe (a : real, b : real) : order =
    if Real.isNan a andalso Real.isNan b then EQUAL
    else if Real.isNan a then GREATER
    else if Real.isNan b then LESS
    else Real.compare (a, b)

  fun cmpIdxValDescSafe ((j1 : int, v1 : real), (j2 : int, v2 : real)) : order =
    if Real.isNan v1 andalso Real.isNan v2 then Int.compare (j1, j2)
    else if Real.isNan v1 then GREATER
    else if Real.isNan v2 then LESS
    else if Real.== (v1, v2) then Int.compare (j1, j2)
    else if v1 > v2 then LESS
    else GREATER

  fun cmpIdxAbsValDescSafe ((j1 : int, v1 : real), (j2 : int, v2 : real)) : order =
    if Real.isNan v1 andalso Real.isNan v2 then Int.compare (j1, j2)
    else if Real.isNan v1 then GREATER
    else if Real.isNan v2 then LESS
    else
      let
        val a1 = Real.abs v1
        val a2 = Real.abs v2
      in
        if Real.== (a1, a2) then Int.compare (j1, j2)
        else if a1 > a2 then LESS
        else GREATER
      end

  fun realListMedian (xs : real list) : real =
    let
      val arr = Array.fromList xs
      val n = Array.length arr
      val () = ArraySort.sort cmpRealAscSafe arr
    in
      if n = 0 then 0.0
      else if n mod 2 = 1 then Array.sub (arr, n div 2)
      else 0.5 * (Array.sub (arr, n div 2 - 1) + Array.sub (arr, n div 2))
    end

  (* ---- 1. Confusion Matrix ---- *)

  fun docConfusionMatrix (opts : print_options)
                         ({labels, matrix} : {labels : Tensor.i64, matrix : Tensor.i64})
      : unit Pretty.doc =
    let
      val k =
        case Tensor.shape labels of
          [m] =>
            if m <= 0 then MlError.fail (MlError.EmptyData, "confusionMatrix labels is empty")
            else m
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "confusionMatrix labels must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        case Tensor.shape matrix of
          [r, c] =>
            if r <> k orelse c <> k then
              MlError.fail (MlError.ShapeMismatch,
                "confusionMatrix matrix shape does not match labels length " ^ Int.toString k)
            else ()
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "confusionMatrix matrix must be 2-D, got rank " ^ Int.toString (List.length s))
      val lv = Tensor.toVector (Tensor.contiguous labels)
      val mv = Tensor.toVector (Tensor.contiguous matrix)
      val total =
        let
          val len = Vector.length mv
          fun acc (i, s) = if i >= len then s else acc (i + 1, Int64.+ (s, Vector.sub (mv, i)))
        in
          acc (0, Int64.fromInt 0)
        end
      val maxR = clampRows opts
      val shown = Int.min (k, maxR)
      val trunc = k > shown
      val hdrCols =
        List.tabulate (shown, fn j => "pred " ^ fmtInt64 (Vector.sub (lv, j)))
        @ (if trunc then ["..."] else [])
      val headers = "true \\ pred" :: hdrCols
      val aligns = AlignLeft :: List.tabulate (List.length hdrCols, fn _ => AlignRight)
      val bodyRows =
        List.tabulate (shown, fn i =>
          let
            val rLab = fmtInt64 (Vector.sub (lv, i))
            val cells =
              List.tabulate (shown, fn j => fmtInt64 (Vector.sub (mv, i * k + j)))
              @ (if trunc then ["..."] else [])
          in
            rLab :: cells
          end)
        @ (if trunc then
             [ "..." :: List.tabulate (List.length hdrCols, fn _ => "...") ]
           else [])
      val title =
        Pretty.text ("ConfusionMatrix (classes=" ^ fmtInt k ^ sepDot opts ^ "total=" ^ fmtInt64 total ^ ")")
    in
      joinLines [title, makeTableDoc opts aligns headers bodyRows]
    end

  (* ---- 2. Classification Report ---- *)

  fun docClassReport (opts : print_options) (report : MlMetrics.class_report) : unit Pretty.doc =
    let
      val rowsVec = #rows report
      val k = Vector.length rowsVec
      val maxR = clampRows opts
      val shown = Int.min (k, maxR)
      val trunc = k > shown
      val headers = ["Class", "Precision", "Recall", "F1-Score", "Support"]
      val aligns = [AlignLeft, AlignRight, AlignRight, AlignRight, AlignRight]
      val classRows =
        List.tabulate (shown, fn i =>
          let val r = Vector.sub (rowsVec, i)
          in
            [fmtInt64 (#label r),
             fmtReal opts (#precision r),
             fmtReal opts (#recall r),
             fmtReal opts (#f1 r),
             fmtInt (#support r)]
          end)
        @ (if trunc then [["...", "...", "...", "...", "..."]] else [])
      val tot = #totalSupport report
      val accRow = ["accuracy", "", "", fmtReal opts (#accuracy report), fmtInt tot]
      val mac = #macroAvg report
      val macRow = ["macro avg", fmtReal opts (#precision mac), fmtReal opts (#recall mac), fmtReal opts (#f1 mac), fmtInt tot]
      val wgt = #weightedAvg report
      val wgtRow = ["weighted avg", fmtReal opts (#precision wgt), fmtReal opts (#recall wgt), fmtReal opts (#f1 wgt), fmtInt tot]
      val title =
        Pretty.text ("ClassificationReport (classes=" ^ fmtInt k ^ sepDot opts ^ "support=" ^ fmtInt tot ^ ")")
    in
      joinLines [title, makeTableDoc opts aligns headers (classRows @ [accRow, macRow, wgtRow])]
    end

  (* ---- 3. Cross-Validation Scores ---- *)

  fun docCvScores (opts : print_options) ({name, scores} : {name : string, scores : Tensor.f64})
      : unit Pretty.doc =
    let
      val n =
        case Tensor.shape scores of
          [m] =>
            if m <= 0 then MlError.fail (MlError.EmptyData, "CV scores tensor is empty")
            else m
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "CV scores must be 1-D, got rank " ^ Int.toString (List.length s))
      val rv = Tensor.toRealVector (Tensor.contiguous scores)
      val xs = List.tabulate (n, fn i => RealVector.sub (rv, i))
      val rn = Real.fromInt n
      val allFin = List.all Real.isFinite xs
      val (vmin, vmax) =
        let
          fun lp ([], lo, hi) = (lo, hi)
            | lp (v :: vs, lo, hi) =
                if Real.isNan v then (v, v)
                else if Real.isNan lo then (lo, hi)
                else lp (vs, Real.min (lo, v), Real.max (hi, v))
        in
          lp (tl xs, hd xs, hd xs)
        end
      val (mean, std) =
        if not allFin then
          let
            val m = List.foldl (fn (v, a) => v + a) 0.0 xs / rn
            val v = List.foldl (fn (x, a) => let val d = x - m in a + d * d end) 0.0 xs / rn
          in
            (m, Math.sqrt (Real.max (0.0, v)))
          end
        else if Real.== (vmin, vmax) then
          (vmin, 0.0)
        else if Real.isFinite (vmax - vmin) then
          let
            val m = vmin + List.foldl (fn (v, a) => a + (v - vmin)) 0.0 xs / rn
            val maxDev = Real.max (Real.abs (vmax - m), Real.abs (vmin - m))
            val s =
              if maxDev <= 0.0 then 0.0
              else maxDev * Math.sqrt (List.foldl (fn (v, a) =>
                     let val u = (v - m) / maxDev in a + u * u end) 0.0 xs / rn)
          in
            (m, s)
          end
        else
          let
            val sc = Real.max (Real.abs vmin, Real.abs vmax)
            val mS = List.foldl (fn (v, a) => a + v / sc) 0.0 xs / rn
            val m = sc * mS
            val s = sc * Math.sqrt (List.foldl (fn (v, a) =>
                      let val d = v / sc - mS in a + d * d end) 0.0 xs / rn)
          in
            (m, s)
          end
      val med = realListMedian xs
      val label = sanitizeText (if name = "" then "score" else name)
      val hdr =
        Pretty.text ("CV Scores [" ^ label ^ "]" ^ sepDot opts ^ "folds=" ^ fmtInt n)
      val sumLine =
        Pretty.text (
          "mean=" ^ fmtReal opts mean ^ " +/- " ^ fmtReal opts std
          ^ sepDot opts ^ "median=" ^ fmtReal opts med
          ^ sepDot opts ^ "range=[" ^ fmtReal opts vmin ^ ", " ^ fmtReal opts vmax ^ "]")
      val maxR = clampRows opts
      val shown = Int.min (n, maxR)
      val trunc = n > shown
      val tblRows =
        List.tabulate (shown, fn i =>
          [fmtInt i, fmtReal opts (RealVector.sub (rv, i)), fmtSignedReal opts (RealVector.sub (rv, i) - mean)])
        @ (if trunc then [["...", "...", "..."]] else [])
      val tbl = makeTableDoc opts [AlignRight, AlignRight, AlignRight] ["Fold", "Score", "DeltaMean"] tblRows
    in
      joinLines [hdr, sumLine, tbl]
    end

  (* ---- 4. Hyperparameter Search Leaderboard ---- *)

  fun fmtParamValue (opts : print_options) (pv : MlHpo.param_value) : string =
    case pv of
      MlHpo.ParamInt n => fmtInt n
    | MlHpo.ParamReal x => fmtReal opts x
    | MlHpo.ParamBool b => fmtBool b
    | MlHpo.ParamStr s => "\"" ^ sanitizeText s ^ "\""

  fun fmtParamRow (opts : print_options) (row : MlHpo.param_row) : string =
    if List.null row then "{}"
    else
      String.concatWith ", "
        (List.map (fn (k, v) => sanitizeText k ^ "=" ^ fmtParamValue opts v) row)

  fun docHpoResult (opts : print_options) (res : MlHpo.hpo_result) : unit Pretty.doc =
    let
      val rows = #cvResults res
      val nCand = List.length rows
      val maxR = clampRows opts
      val shown = Int.min (nCand, maxR)
      val trunc = nCand > shown
      fun takeN (_, []) = []
        | takeN (0, _) = []
        | takeN (k, x :: xs) = x :: takeN (k - 1, xs)
      val topRows = takeN (shown, rows)
      val tblRows =
        List.map (fn r =>
          [fmtInt (#rank r),
           fmtReal opts (#meanScore r),
           fmtReal opts (#stdScore r),
           fmtParamRow opts (#params r)]) topRows
        @ (if trunc then [["...", "...", "...", "..."]] else [])
      val hdr =
        Pretty.text (
          "HPO Result" ^ sepDot opts
          ^ "candidates=" ^ fmtInt nCand ^ sepDot opts
          ^ "bestScore=" ^ fmtReal opts (#bestScore res))
      val bestLine =
        Pretty.text ("Best params: " ^ fmtParamRow opts (#bestParams res))
      val tbl =
        makeTableDoc opts [AlignRight, AlignRight, AlignRight, AlignLeft]
          ["Rank", "Mean", "Std", "Params"] tblRows
    in
      joinLines [hdr, bestLine, tbl]
    end

  (* ---- 5 & 6. CART Decision Tree Diagrams ---- *)

  fun cartTreeStats (t : MlTree.cart_tree) : int * int * int =
    let
      val leftV = #leftChild t
      val rightV = #rightChild t
      val nNodes = Vector.length leftV
      fun walk (u, depth) =
        let
          val lc = Vector.sub (leftV, u)
          val rc = Vector.sub (rightV, u)
        in
          if lc = ~1 then (1, 1, depth)
          else
            let
              val (n1, l1, d1) = walk (lc, depth + 1)
              val (n2, l2, d2) = walk (rc, depth + 1)
            in
              (1 + n1 + n2, l1 + l2, Int.max (d1, d2))
            end
        end
    in
      if nNodes = 0 then (0, 0, 0) else walk (0, 0)
    end

  fun renderCartTreeLines (opts : print_options)
                          (leafDesc : int -> string)
                          (t : MlTree.cart_tree) : unit Pretty.doc list =
    let
      val featV = #feature t
      val thrV = #threshold t
      val leftV = #leftChild t
      val rightV = #rightChild t
      val impV = #impurity t
      val nsV = #nNodeSamples t
      val maxD = clampDepth opts
      val uni = #unicode opts
      val branchMid = if uni then "\226\148\156\226\148\128 " else "|-- "
      val branchEnd = if uni then "\226\148\148\226\148\128 " else "`-- "
      val barPipe = if uni then "\226\148\130  " else "|  "
      val barBlank = "   "

      fun nodeLine (u : int, edgeTag : string) : string =
        let
          val lc = Vector.sub (leftV, u)
          val ns = Vector.sub (nsV, u)
          val imp = RealVector.sub (impV, u)
        in
          if lc = ~1 then
            edgeTag ^ "leaf: " ^ leafDesc u
            ^ " (samples=" ^ fmtInt ns ^ ", imp=" ^ fmtReal opts imp ^ ")"
          else
            let
              val f = Vector.sub (featV, u)
              val thr = RealVector.sub (thrV, u)
            in
              edgeTag ^ "x[" ^ fmtInt f ^ "] <= " ^ fmtReal opts thr
              ^ " (samples=" ^ fmtInt ns ^ ", imp=" ^ fmtReal opts imp ^ ")"
            end
        end

      fun build (u : int, depth : int, prefix : string, isLast : bool, edgeLabel : string, acc : unit Pretty.doc list)
          : unit Pretty.doc list =
        let
          val conn =
            if depth = 0 then ""
            else prefix ^ (if isLast then branchEnd else branchMid)
          val tag = if edgeLabel = "" then "" else edgeLabel ^ " "
          val lineDoc = Pretty.text (conn ^ nodeLine (u, tag))
          val acc' = lineDoc :: acc
          val lc = Vector.sub (leftV, u)
          val rc = Vector.sub (rightV, u)
        in
          if lc = ~1 then acc'
          else if depth >= maxD then
            let
              val childPref =
                if depth = 0 then ""
                else prefix ^ (if isLast then barBlank else barPipe)
            in
              Pretty.text (childPref ^ branchEnd ^ "... (maxDepth=" ^ fmtInt maxD ^ " reached)") :: acc'
            end
          else
            let
              val childPref =
                if depth = 0 then ""
                else prefix ^ (if isLast then barBlank else barPipe)
              val accL = build (lc, depth + 1, childPref, false, "[<=]", acc')
              val accR = build (rc, depth + 1, childPref, true, "[> ]", accL)
            in
              accR
            end
        end
    in
      if Vector.length featV = 0 then [Pretty.text "<empty tree>"]
      else List.rev (build (0, 0, "", true, "", []))
    end

  fun docDtClassifier (opts : print_options) (model : MlTree.dt_classifier) : unit Pretty.doc =
    let
      val info = MlTree.dtClassifierTree model
      val classes = #classes info
      val nClasses = Tensor.size classes
      val cv = Tensor.toVector (Tensor.contiguous classes)
      val t = #tree info
      val (activeNodes, nLeaves, depth) = cartTreeStats t
      val valRv = Tensor.toRealVector (Tensor.contiguous (#value t))
      fun leafDesc (u : int) : string =
        let
          val base = u * nClasses
          fun sumW (c, s) =
            if c >= nClasses then s
            else sumW (c + 1, s + Real.max (0.0, RealVector.sub (valRv, base + c)))
          val tot = sumW (0, 0.0)
          fun argBest (c, bc, bv) =
            if c >= nClasses then (bc, bv)
            else
              let val v = RealVector.sub (valRv, base + c)
              in if v > bv then argBest (c + 1, c, v) else argBest (c + 1, bc, bv) end
          val (bestC, bestV) = argBest (1, 0, RealVector.sub (valRv, base))
          val p = if tot > 0.0 then bestV / tot else 1.0 / Real.fromInt (Int.max (1, nClasses))
          val lbl = fmtInt64 (Vector.sub (cv, bestC))
        in
          "class=" ^ lbl ^ " (p=" ^ fmtReal opts p ^ ")"
        end
      val hdr =
        Pretty.text (
          "DecisionTreeClassifier(n_features=" ^ fmtInt (#nFeatures info)
          ^ ", n_classes=" ^ fmtInt nClasses
          ^ ", nodes=" ^ fmtInt activeNodes
          ^ ", leaves=" ^ fmtInt nLeaves
          ^ ", depth=" ^ fmtInt depth ^ ")")
      val treeLines = renderCartTreeLines opts leafDesc t
    in
      joinLines (hdr :: treeLines)
    end

  fun docDtRegressor (opts : print_options) (model : MlTree.dt_regressor) : unit Pretty.doc =
    let
      val info = MlTree.dtRegressorTree model
      val t = #tree info
      val (activeNodes, nLeaves, depth) = cartTreeStats t
      val valRv = Tensor.toRealVector (Tensor.contiguous (#value t))
      fun leafDesc (u : int) : string =
        "val=" ^ fmtReal opts (RealVector.sub (valRv, u))
      val hdr =
        Pretty.text (
          "DecisionTreeRegressor(n_features=" ^ fmtInt (#nFeatures info)
          ^ ", nodes=" ^ fmtInt activeNodes
          ^ ", leaves=" ^ fmtInt nLeaves
          ^ ", depth=" ^ fmtInt depth ^ ")")
      val treeLines = renderCartTreeLines opts leafDesc t
    in
      joinLines (hdr :: treeLines)
    end

  (* ---- 7 & 8. GBDT Trees & Summaries ---- *)

  fun gbdtTreeStats (t : MlGbdt.gbdt_tree) : int * int * int =
    let
      val nodes = #nodes t
      val n = Vector.length nodes
      fun walk (u, depth) =
        let val nd = Vector.sub (nodes, u)
        in
          if #feature nd = ~1 then (1, 1, depth)
          else
            let
              val (n1, l1, d1) = walk (#leftChild nd, depth + 1)
              val (n2, l2, d2) = walk (#rightChild nd, depth + 1)
            in
              (1 + n1 + n2, l1 + l2, Int.max (d1, d2))
            end
        end
    in
      if n = 0 then (0, 0, 0) else walk (0, 0)
    end

  fun renderGbdtTreeLines (opts : print_options) (t : MlGbdt.gbdt_tree) : unit Pretty.doc list =
    let
      val nodes = #nodes t
      val maxD = clampDepth opts
      val uni = #unicode opts
      val branchMid = if uni then "\226\148\156\226\148\128 " else "|-- "
      val branchEnd = if uni then "\226\148\148\226\148\128 " else "`-- "
      val barPipe = if uni then "\226\148\130  " else "|  "
      val barBlank = "   "

      fun nodeLine (u : int, edgeTag : string) : string =
        let val nd = Vector.sub (nodes, u)
        in
          if #feature nd = ~1 then
            edgeTag ^ "leaf=" ^ fmtReal opts (#value nd)
            ^ " (cover=" ^ fmtReal opts (#cover nd) ^ ")"
          else
            let
              val fStr = "x[" ^ fmtInt (#feature nd) ^ "]"
              val condStr =
                case #catLeft nd of
                  NONE => fStr ^ " <= " ^ fmtReal opts (#threshold nd)
                | SOME cats =>
                    fStr ^ " in {" ^ String.concatWith "," (List.map fmtInt cats) ^ "}"
              val nanStr = if #defaultLeft nd then "L" else "R"
            in
              edgeTag ^ condStr
              ^ " (nan->" ^ nanStr
              ^ ", gain=" ^ fmtReal opts (#gain nd)
              ^ ", cover=" ^ fmtReal opts (#cover nd) ^ ")"
            end
        end

      fun build (u : int, depth : int, prefix : string, isLast : bool, edgeLabel : string, acc : unit Pretty.doc list)
          : unit Pretty.doc list =
        let
          val conn =
            if depth = 0 then ""
            else prefix ^ (if isLast then branchEnd else branchMid)
          val tag = if edgeLabel = "" then "" else edgeLabel ^ " "
          val acc' = Pretty.text (conn ^ nodeLine (u, tag)) :: acc
          val nd = Vector.sub (nodes, u)
        in
          if #feature nd = ~1 then acc'
          else if depth >= maxD then
            let
              val childPref =
                if depth = 0 then ""
                else prefix ^ (if isLast then barBlank else barPipe)
            in
              Pretty.text (childPref ^ branchEnd ^ "... (maxDepth=" ^ fmtInt maxD ^ " reached)") :: acc'
            end
          else
            let
              val childPref =
                if depth = 0 then ""
                else prefix ^ (if isLast then barBlank else barPipe)
              val accL = build (#leftChild nd, depth + 1, childPref, false, "[T]", acc')
              val accR = build (#rightChild nd, depth + 1, childPref, true, "[F]", accL)
            in
              accR
            end
        end
    in
      if Vector.length nodes = 0 then [Pretty.text "<empty tree>"]
      else List.rev (build (0, 0, "", true, "", []))
    end

  fun topGainSummary (opts : print_options) (imp : Tensor.f64) : string =
    let
      val rv = Tensor.toRealVector (Tensor.contiguous imp)
      val p = RealVector.length rv
      val arr = Array.tabulate (p, fn j => (j, RealVector.sub (rv, j)))
      val () = ArraySort.sort cmpIdxValDescSafe arr
      val k = Int.min (p, Int.min (5, clampRows opts))
      val top = List.tabulate (k, fn i => Array.sub (arr, i))
    in
      String.concatWith ", "
        (List.map (fn (j, v) => "x[" ^ fmtInt j ^ "]=" ^ fmtReal opts v) top)
    end

  fun gbdtLossName (loss : MlGbdt.loss_fn) : string =
    case loss of
      MlGbdt.SquaredError => "SquaredError"
    | MlGbdt.AbsoluteError => "AbsoluteError"
    | MlGbdt.Huber d => "Huber(" ^ fixTilde (Real.toString d) ^ ")"
    | MlGbdt.Quantile a => "Quantile(" ^ fixTilde (Real.toString a) ^ ")"
    | MlGbdt.Poisson => "Poisson"
    | MlGbdt.LogLoss => "LogLoss"
    | MlGbdt.MultiSoftmax => "MultiSoftmax"
    | MlGbdt.LambdaRank => "LambdaRank"

  fun docGbdtClassifier (opts : print_options) (model : MlGbdt.classifier_model) : unit Pretty.doc =
    let
      val info = MlGbdt.classifierTrees model
      val classes = #classes info
      val nClasses = Tensor.size classes
      val trees = #trees info
      val nTrees = Vector.length trees
      val baseVec = #baseScores info
      val baseStr =
        "[" ^ String.concatWith ", "
          (List.tabulate (Vector.length baseVec, fn i => fmtReal opts (Vector.sub (baseVec, i)))) ^ "]"
      val imp = MlGbdt.classifierImportances {kind = "gain"} model
      val hdr =
        Pretty.text (
          "HistGbdtClassifier(n_classes=" ^ fmtInt nClasses
          ^ ", n_features=" ^ fmtInt (#nFeatures info)
          ^ ", n_trees=" ^ fmtInt nTrees
          ^ ", lr=" ^ fmtReal opts (#learningRate info) ^ ")")
      val meta =
        Pretty.text (
          "Base scores: " ^ baseStr ^ sepDot opts ^ "Top gain: " ^ topGainSummary opts imp)
      val previewLines =
        if nTrees = 0 then [Pretty.text "No trees."]
        else
          let
            val t0 = Vector.sub (trees, 0)
            val (nn, nl, d) = gbdtTreeStats t0
            val tHdr =
              Pretty.text (
                "Tree[0] (nodes=" ^ fmtInt nn ^ ", leaves=" ^ fmtInt nl ^ ", depth=" ^ fmtInt d ^ "):")
          in
            tHdr :: renderGbdtTreeLines opts t0
          end
    in
      joinLines (hdr :: meta :: previewLines)
    end

  fun docGbdtRegressor (opts : print_options) (model : MlGbdt.regressor_model) : unit Pretty.doc =
    let
      val info = MlGbdt.regressorTrees model
      val trees = #trees info
      val nTrees = Vector.length trees
      val imp = MlGbdt.regressorImportances {kind = "gain"} model
      val hdr =
        Pretty.text (
          "HistGbdtRegressor(loss=" ^ gbdtLossName (#loss info)
          ^ ", n_features=" ^ fmtInt (#nFeatures info)
          ^ ", n_trees=" ^ fmtInt nTrees
          ^ ", lr=" ^ fmtReal opts (#learningRate info)
          ^ ", base_score=" ^ fmtReal opts (#baseScore info) ^ ")")
      val meta = Pretty.text ("Top gain: " ^ topGainSummary opts imp)
      val previewLines =
        if nTrees = 0 then [Pretty.text "No trees."]
        else
          let
            val t0 = Vector.sub (trees, 0)
            val (nn, nl, d) = gbdtTreeStats t0
            val tHdr =
              Pretty.text (
                "Tree[0] (nodes=" ^ fmtInt nn ^ ", leaves=" ^ fmtInt nl ^ ", depth=" ^ fmtInt d ^ "):")
          in
            tHdr :: renderGbdtTreeLines opts t0
          end
    in
      joinLines (hdr :: meta :: previewLines)
    end

  (* ---- 9. SVM Classifier Summary ---- *)

  fun fmtKernel (opts : print_options) (k : MlSvm.kernel) : string =
    case k of
      MlSvm.LinearKernel => "linear"
    | MlSvm.RbfKernel NONE => "rbf(auto)"
    | MlSvm.RbfKernel (SOME g) => "rbf(gamma=" ^ fmtReal opts g ^ ")"
    | MlSvm.PolyKernel {degree, gamma, coef0} =>
        let
          val gStr = case gamma of NONE => "auto" | SOME g => fmtReal opts g
        in
          "poly(deg=" ^ fmtInt degree ^ ", gamma=" ^ gStr ^ ", coef0=" ^ fmtReal opts coef0 ^ ")"
        end
    | MlSvm.SigmoidKernel {gamma, coef0} =>
        let
          val gStr = case gamma of NONE => "auto" | SOME g => fmtReal opts g
        in
          "sigmoid(gamma=" ^ gStr ^ ", coef0=" ^ fmtReal opts coef0 ^ ")"
        end
    | MlSvm.PrecomputedKernel => "precomputed"

  fun docSvc (opts : print_options) (model : MlSvm.svc_model) : unit Pretty.doc =
    let
      val info = MlSvm.svcSupportVectors model
      val kkt = MlSvm.svcKktViolation model
      val classes = Tensor.toVector (Tensor.contiguous (#classes info))
      val nSupport = Tensor.toVector (Tensor.contiguous (#nSupport info))
      val intercepts = Tensor.toRealVector (Tensor.contiguous (#intercept info))
      val svShape = Tensor.shape (#supportVectors info)
      val (nSv, nFeat) =
        case svShape of
          [r, c] => (r, c)
        | _ => (Tensor.size (#supportIdx info), 0)
      val nClasses = Vector.length classes
      val cal = case #probA info of SOME _ => true | NONE => false
      val hdr =
        Pretty.text (
          "Svc(kernel=" ^ fmtKernel opts (#kernel info)
          ^ ", n_classes=" ^ fmtInt nClasses
          ^ ", n_features=" ^ fmtInt nFeat
          ^ ", n_sv=" ^ fmtInt nSv
          ^ ", calibrated=" ^ fmtBool cal ^ ")")
      val kktLine = Pretty.text ("KKT violation: " ^ fmtReal opts kkt)
      val maxR = clampRows opts
      val shownC = Int.min (nClasses, maxR)
      val truncC = nClasses > shownC
      val classRows =
        List.tabulate (shownC, fn i =>
          [fmtInt64 (Vector.sub (classes, i)), fmtInt64 (Vector.sub (nSupport, i))])
        @ (if truncC then [["...", "..."]] else [])
      val tbl = makeTableDoc opts [AlignLeft, AlignRight] ["Class", "SupportVectors"] classRows
      val nInt = RealVector.length intercepts
      val intStr =
        "[" ^ String.concatWith ", "
          (List.tabulate (Int.min (nInt, maxR), fn i => fmtReal opts (RealVector.sub (intercepts, i))))
        ^ (if nInt > maxR then ", ..." else "") ^ "]"
      val intLine = Pretty.text ("Intercepts: " ^ intStr)
    in
      joinLines [hdr, kktLine, intLine, tbl]
    end

  (* ---- 10. Logistic Regression Summary ---- *)

  fun docLogistic (opts : print_options) (model : MlLinear.logistic_model) : unit Pretty.doc =
    let
      val info = MlLinear.logisticParams model
      val classes = Tensor.toVector (Tensor.contiguous (#classes info))
      val nClasses = Vector.length classes
      val coef = #coef info
      val coefRv = Tensor.toRealVector (Tensor.contiguous coef)
      val intRv = Tensor.toRealVector (Tensor.contiguous (#intercept info))
      val (nRowsCoef, nFeat) =
        case Tensor.shape coef of
          [r, c] => (r, c)
        | [c] => (1, c)
        | _ => (0, 0)
      val hdr =
        Pretty.text (
          "LogisticRegression(n_classes=" ^ fmtInt nClasses
          ^ ", n_features=" ^ fmtInt nFeat
          ^ ", n_iter=" ^ fmtInt (#nIter info) ^ ")")
      val clsStr =
        "[" ^ String.concatWith ", "
          (List.tabulate (Int.min (nClasses, 8), fn i => fmtInt64 (Vector.sub (classes, i))))
        ^ (if nClasses > 8 then ", ..." else "") ^ "]"
      val intStr =
        "[" ^ String.concatWith ", "
          (List.tabulate (Int.min (RealVector.length intRv, 8), fn i => fmtReal opts (RealVector.sub (intRv, i))))
        ^ (if RealVector.length intRv > 8 then ", ..." else "") ^ "]"
      val metaLine = Pretty.text ("Classes: " ^ clsStr ^ sepDot opts ^ "Intercept: " ^ intStr)
      val maxR = clampRows opts
      val shownF = Int.min (nFeat, maxR)
      val truncF = nFeat > shownF
      val shownM = Int.min (nRowsCoef, 4)
      val headers =
        "Feature" :: List.tabulate (shownM, fn m =>
          if nClasses = 2 andalso nRowsCoef = 1 then "Coef"
          else "Coef[" ^ fmtInt64 (Vector.sub (classes, m)) ^ "]")
      val aligns = AlignLeft :: List.tabulate (shownM, fn _ => AlignRight)
      val tblRows =
        List.tabulate (shownF, fn j =>
          ("x[" ^ fmtInt j ^ "]")
          :: List.tabulate (shownM, fn m =>
               fmtReal opts (RealVector.sub (coefRv, m * nFeat + j))))
        @ (if truncF then ["..." :: List.tabulate (shownM, fn _ => "...")] else [])
    in
      if nFeat = 0 orelse shownM = 0 then joinLines [hdr, metaLine]
      else joinLines [hdr, metaLine, makeTableDoc opts aligns headers tblRows]
    end

  (* ---- 11. KMeans Summary ---- *)

  fun docKMeans (opts : print_options) (model : MlCluster.kmeans_model) : unit Pretty.doc =
    let
      val info = MlCluster.kmeansInfo model
      val centers = #centers info
      val labels = #labels info
      val (k, p) =
        case Tensor.shape centers of
          [r, c] => (r, c)
        | _ => (0, 0)
      val nSamples = Tensor.size labels
      val lv = Tensor.toVector (Tensor.contiguous labels)
      val counts = Array.array (Int.max (1, k), 0)
      val () =
        let
          fun acc i =
            if i >= nSamples then ()
            else
              let val cid = Int64.toInt (Vector.sub (lv, i))
              in
                if cid >= 0 andalso cid < k then
                  Array.update (counts, cid, Array.sub (counts, cid) + 1)
                else ();
                acc (i + 1)
              end
        in
          acc 0
        end
      val cv = Tensor.toRealVector (Tensor.contiguous centers)
      val maxR = clampRows opts
      val shownK = Int.min (k, maxR)
      val truncK = k > shownK
      val shownF = Int.min (p, 6)
      val truncF = p > shownF
      val headers =
        ["Cluster", "Size"]
        @ List.tabulate (shownF, fn j => "x[" ^ fmtInt j ^ "]")
        @ (if truncF then ["..."] else [])
      val aligns =
        [AlignRight, AlignRight]
        @ List.tabulate (shownF + (if truncF then 1 else 0), fn _ => AlignRight)
      val tblRows =
        List.tabulate (shownK, fn c =>
          [fmtInt c, fmtInt (Array.sub (counts, c))]
          @ List.tabulate (shownF, fn j => fmtReal opts (RealVector.sub (cv, c * p + j)))
          @ (if truncF then ["..."] else []))
        @ (if truncK then
             [["...", "..."] @ List.tabulate (shownF + (if truncF then 1 else 0), fn _ => "...")]
           else [])
      val hdr =
        Pretty.text (
          "KMeans(n_clusters=" ^ fmtInt k
          ^ ", n_features=" ^ fmtInt p
          ^ ", n_samples=" ^ fmtInt nSamples
          ^ ", inertia=" ^ fmtReal opts (#inertia info)
          ^ ", n_iter=" ^ fmtInt (#nIter info) ^ ")")
    in
      if k = 0 then hdr
      else joinLines [hdr, makeTableDoc opts aligns headers tblRows]
    end

  (* ---- 12. PCA Summary ---- *)

  fun docPca (opts : print_options) (model : MlDimReduce.pca_model) : unit Pretty.doc =
    let
      val info = MlDimReduce.pcaInfo model
      val whiten = MlDimReduce.pcaWhiten model
      val nc = #nComponents info
      val nFeat =
        case Tensor.shape (#components info) of
          [_, c] => c
        | _ => 0
      val evRv = Tensor.toRealVector (Tensor.contiguous (#explainedVariance info))
      val evrRv = Tensor.toRealVector (Tensor.contiguous (#explainedVarianceRatio info))
      val svRv = Tensor.toRealVector (Tensor.contiguous (#singularValues info))
      val totRatio =
        let
          fun acc (i, s) =
            if i >= nc then s else acc (i + 1, s + RealVector.sub (evrRv, i))
        in
          acc (0, 0.0)
        end
      val maxR = clampRows opts
      val shown = Int.min (nc, maxR)
      val trunc = nc > shown
      val cumRef = ref 0.0
      val tblRows =
        List.tabulate (shown, fn i =>
          let
            val sv = RealVector.sub (svRv, i)
            val ev = RealVector.sub (evRv, i)
            val evr = RealVector.sub (evrRv, i)
            val () = cumRef := !cumRef + evr
          in
            ["PC" ^ fmtInt (i + 1),
             fmtReal opts sv,
             fmtReal opts ev,
             fmtReal opts evr,
             fmtReal opts (!cumRef)]
          end)
        @ (if trunc then [["...", "...", "...", "...", "..."]] else [])
      val hdr =
        Pretty.text (
          "Pca(n_components=" ^ fmtInt nc
          ^ ", n_features=" ^ fmtInt nFeat
          ^ ", whiten=" ^ fmtBool whiten
          ^ ", total_var_ratio=" ^ fmtReal opts totRatio ^ ")")
      val tbl =
        makeTableDoc opts [AlignLeft, AlignRight, AlignRight, AlignRight, AlignRight]
          ["Component", "SingularVal", "ExplainedVar", "VarRatio", "CumRatio"] tblRows
    in
      joinLines [hdr, tbl]
    end

  (* ---- 13. Feature Importances ---- *)

  fun makeBar (opts : print_options, frac : real, maxBar : int) : string =
    if not (Real.isFinite frac) then ""
    else
      let
        val clamped = Real.max (0.0, Real.min (1.0, frac))
        val len = Real.round (clamped * Real.fromInt maxBar)
        val ch = if #unicode opts then "\226\150\136" else "#"
      in
        repeatStr (len, ch)
      end

  fun docFeatureImportances (opts : print_options)
                            ({names, importances} : {names : string vector option, importances : Tensor.f64})
      : unit Pretty.doc =
    let
      val p =
        case Tensor.shape importances of
          [m] =>
            if m <= 0 then MlError.fail (MlError.EmptyData, "importances tensor is empty")
            else m
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "importances must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        case names of
          NONE => ()
        | SOME nv =>
            if Vector.length nv <> p then
              MlError.fail (MlError.ShapeMismatch,
                "names length " ^ Int.toString (Vector.length nv)
                ^ " does not match importances length " ^ Int.toString p)
            else ()
      val rv = Tensor.toRealVector (Tensor.contiguous importances)
      fun featName j =
        case names of
          NONE => "x[" ^ fmtInt j ^ "]"
        | SOME nv => sanitizeText (Vector.sub (nv, j))
      val arr = Array.tabulate (p, fn j => (j, RealVector.sub (rv, j)))
      val () = ArraySort.sort cmpIdxValDescSafe arr
      val maxAbs =
        let
          fun lp (i, mx) =
            if i >= p then mx
            else
              let val (_, v) = Array.sub (arr, i)
              in if Real.isFinite v then lp (i + 1, Real.max (mx, Real.abs v)) else lp (i + 1, mx) end
        in lp (0, 0.0) end
      val maxR = clampRows opts
      val shown = Int.min (p, maxR)
      val trunc = p > shown
      val top = List.tabulate (shown, fn i => Array.sub (arr, i))
      val barW = 16
      fun mkRows (_, []) = []
        | mkRows (rk, (j, v) :: rest) =
            let
              val frac = if maxAbs > 0.0 then Real.abs v / maxAbs else 0.0
            in
              [fmtInt rk, featName j, fmtReal opts v, makeBar (opts, frac, barW)]
              :: mkRows (rk + 1, rest)
            end
      val tblRows = mkRows (1, top) @ (if trunc then [["...", "...", "...", "..."]] else [])
      val hdr = Pretty.text ("FeatureImportances (n_features=" ^ fmtInt p ^ ")")
      val tbl =
        makeTableDoc opts [AlignRight, AlignLeft, AlignRight, AlignLeft]
          ["Rank", "Feature", "Importance", "Bar"] tblRows
    in
      joinLines [hdr, tbl]
    end

  (* ---- 14. SHAP Explanations ---- *)

  fun docShap (opts : print_options)
              ({names, sampleIdx, explanation} : {names : string vector option, sampleIdx : int, explanation : MlExplain.shap_explanation})
      : unit Pretty.doc =
    let
      val baseT = #baseValues explanation
      val valT = #values explanation
      val valShape = Tensor.shape valT
      val baseRv = Tensor.toRealVector (Tensor.contiguous baseT)
      val valRv = Tensor.toRealVector (Tensor.contiguous valT)

      fun checkNames p =
        case names of
          NONE => ()
        | SOME nv =>
            if Vector.length nv <> p then
              MlError.fail (MlError.ShapeMismatch,
                "names length " ^ Int.toString (Vector.length nv)
                ^ " does not match feature count " ^ Int.toString p)
            else ()

      fun featName j =
        case names of
          NONE => "x[" ^ fmtInt j ^ "]"
        | SOME nv => sanitizeText (Vector.sub (nv, j))

      fun renderClassBlock (classLabelOpt : int option, baseVal : real, p : int, getPhi : int -> real) : unit Pretty.doc =
        let
          val arr = Array.tabulate (p, fn j => (j, getPhi j))
          val (phiSum, maxAbs) =
            let
              fun lp (i, s, mx) =
                if i >= p then (s, mx)
                else
                  let val (_, v) = Array.sub (arr, i)
                  in lp (i + 1, s + v, if Real.isFinite v then Real.max (mx, Real.abs v) else mx) end
            in lp (0, 0.0, 0.0) end
          val predVal = baseVal + phiSum
          val () = ArraySort.sort cmpIdxAbsValDescSafe arr
          val maxR = clampRows opts
          val shown = Int.min (p, maxR)
          val trunc = p > shown
          val top = List.tabulate (shown, fn i => Array.sub (arr, i))
          val barW = 14
          val tblRows =
            List.map (fn (j, v) =>
              let
                val frac = if maxAbs > 0.0 then Real.abs v / maxAbs else 0.0
                val sgn = if v >= 0.0 then "(+)" else "(-)"
              in
                [featName j, fmtSignedReal opts v, sgn ^ " " ^ makeBar (opts, frac, barW)]
              end) top
            @ (if trunc then [["...", "...", "..."]] else [])
          val classTag =
            case classLabelOpt of
              NONE => ""
            | SOME c => " class[" ^ fmtInt c ^ "]"
          val sumHdr =
            Pretty.text (
              "SHAP" ^ classTag
              ^ " (sample=" ^ fmtInt sampleIdx ^ sepDot opts
              ^ "base=" ^ fmtReal opts baseVal ^ sepDot opts
              ^ "f(x)=" ^ fmtReal opts predVal ^ ")")
          val tbl =
            makeTableDoc opts [AlignLeft, AlignRight, AlignLeft]
              ["Feature", "Contribution", "Effect"] tblRows
        in
          joinLines [sumHdr, tbl]
        end
    in
      case valShape of
        [n, p] =>
          let
            val () =
              if n <= 0 orelse p <= 0 then
                MlError.fail (MlError.EmptyData, "SHAP values tensor is empty")
              else if sampleIdx < 0 orelse sampleIdx >= n then
                MlError.fail (MlError.InvalidInput,
                  "sampleIdx " ^ fmtInt sampleIdx ^ " out of range [0, " ^ fmtInt n ^ ")")
              else ()
            val () = checkNames p
            val baseVal =
              if RealVector.length baseRv = 1 then RealVector.sub (baseRv, 0)
              else if RealVector.length baseRv = n then RealVector.sub (baseRv, sampleIdx)
              else MlError.fail (MlError.ShapeMismatch, "baseValues shape incompatible with 2-D SHAP values")
            val rowOff = sampleIdx * p
          in
            renderClassBlock (NONE, baseVal, p, fn j => RealVector.sub (valRv, rowOff + j))
          end
      | [n, p, k] =>
          let
            val () =
              if n <= 0 orelse p <= 0 orelse k <= 0 then
                MlError.fail (MlError.EmptyData, "SHAP values tensor is empty")
              else if sampleIdx < 0 orelse sampleIdx >= n then
                MlError.fail (MlError.InvalidInput,
                  "sampleIdx " ^ fmtInt sampleIdx ^ " out of range [0, " ^ fmtInt n ^ ")")
              else ()
            val () = checkNames p
            val () =
              if RealVector.length baseRv <> k then
                MlError.fail (MlError.ShapeMismatch,
                  "baseValues length must equal nClasses (" ^ fmtInt k ^ ")")
              else ()
            val shownK = Int.min (k, Int.max (1, clampRows opts div 4))
            val blocks =
              List.tabulate (shownK, fn c =>
                renderClassBlock (SOME c, RealVector.sub (baseRv, c), p,
                  fn j => RealVector.sub (valRv, (sampleIdx * p + j) * k + c)))
            val extra =
              if k > shownK then
                [Pretty.text ("... (" ^ fmtInt (k - shownK) ^ " more classes omitted)")]
              else []
          in
            joinLines (blocks @ extra)
          end
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "SHAP values must be 2-D or 3-D, got rank " ^ Int.toString (List.length s))
    end

  (* ---- 15. Render ---- *)

  fun render (width : int) (doc : unit Pretty.doc) : string =
    Pretty.render (Int.max (20, width)) doc
end
