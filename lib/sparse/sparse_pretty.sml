(* Pretty-printing and ASCII/Unicode visualization for sparse matrices,
   dynamically-typed sparse matrices, N-D sparse tensors, direct solver
   factorizations, and Krylov convergence traces via `lib/pretty`.

   Implements: SPARSE_PRETTY *)
structure SparsePretty :> SPARSE_PRETTY =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure M = SparseMat
  structure DS = DynSparse
  structure ST = SparseTensor

  type print_options = {
    precision : int,
    threshold : int,
    edgeItems : int,
    lineWidth : int,
    spyWidth : int,
    spyHeight : int,
    showShape : bool,
    showFormat : bool,
    showDtype : bool,
    unicode : bool
  }

  val defaultOptions : print_options = {
    precision = 4,
    threshold = 1000,
    edgeItems = 3,
    lineWidth = 80,
    spyWidth = 40,
    spyHeight = 20,
    showShape = true,
    showFormat = true,
    showDtype = true,
    unicode = true
  }

  (* ---- Scalar Formatting ---- *)

  fun fmtReal (prec : int) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if Real.< (x, 0.0) then "-inf" else "inf"
    else
      let
        val p = Int.max (0, Int.min (17, prec))
      in
        if Real.== (x, 0.0) then
          if p = 0 then "0" else "0." ^ CharVector.tabulate (p, fn _ => #"0")
        else
          let
            val ax = Real.abs x
            val raw =
              if Real.>= (ax, 1.0E8) orelse Real.< (ax, 1.0E~4) then
                Real.fmt (StringCvt.SCI (SOME p)) x
              else
                Real.fmt (StringCvt.FIX (SOME p)) x
          in
            String.map (fn #"~" => #"-" | c => c) raw
          end
      end

  fun fmtSci (prec : int) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if Real.< (x, 0.0) then "-inf" else "inf"
    else
      let
        val p = Int.max (0, Int.min (17, prec))
      in
        String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.SCI (SOME p)) x)
      end

  fun fmtComplex (prec : int) ({re, im} : D.complex128) : string =
    let
      val rStr = fmtReal prec re
      val sign = if Real.< (im, 0.0) andalso not (Real.isNan im) then "-" else "+"
      val iStr = fmtReal prec (Real.abs im)
    in
      rStr ^ sign ^ iStr ^ "j"
    end

  fun fmtElem (opts : print_options) (dt : 'a D.dtype) (v : 'a) : string =
    let
      val id = D.id dt
      val p = #precision opts
    in
      if D.isFloat id then
        fmtReal p (T.item (T.cast D.f64 (T.scalar dt v)))
      else if D.isComplex id then
        fmtComplex p (T.item (T.cast D.c128 (T.scalar dt v)))
      else
        String.map (fn #"~" => #"-" | c => c) (D.formatElem dt v)
    end

  fun formatName (fmt : M.format) : string =
    case fmt of
      M.Csr => "CSR"
    | M.Csc => "CSC"
    | M.Coo => "COO"
    | M.Bsr (br, bc) => "BSR(" ^ Int.toString br ^ "x" ^ Int.toString bc ^ ")"
    | M.Bsc (br, bc) => "BSC(" ^ Int.toString br ^ "x" ^ Int.toString bc ^ ")"
    | M.Dia => "DIA"

  fun shapeString (r : int, c : int) : string =
    "(" ^ Int.toString r ^ ", " ^ Int.toString c ^ ")"

  (* ---- Spy Grid ---- *)

  fun spyDoc {width : int, height : int, unicode : bool} (a : 'a M.t) : unit Pretty.doc =
    let
      val nrows = M.rows a
      val ncols = M.cols a
      val w = Int.max (1, Int.min (200, width))
      val h = Int.max (1, Int.min (100, height))
      val nz = M.nnz a
      val densStr = fmtSci 2 (M.density a)
      val hdrDoc = Pretty.text ("spy(" ^ shapeString (nrows, ncols) ^ ", nnz=" ^ Int.toString nz ^ ", density=" ^ densStr ^ ")")
    in
      if nrows = 0 orelse ncols = 0 then
        Pretty.concat [hdrDoc, Pretty.hardline, Pretty.text "(empty)"]
      else
        let
          val bw = Int.min (w, ncols)
          val bh = Int.min (h, nrows)
          val grid = Array.array (bh * bw, 0)
          val coo = M.toCoo a
          val rVec = M.cooRows coo
          val cVec = M.cooCols coo
          val nCoo = Vector.length rVec
          val nrInf = IntInf.fromInt nrows
          val ncInf = IntInf.fromInt ncols
          val bhInf = IntInf.fromInt bh
          val bwInf = IntInf.fromInt bw
          fun binRow r = IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt r, bhInf), nrInf))
          fun binCol c = IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt c, bwInf), ncInf))
          fun countLoop i =
            if i >= nCoo then ()
            else
              let
                val r = Vector.sub (rVec, i)
                val c = Vector.sub (cVec, i)
                val br = Int.min (bh - 1, binRow r)
                val bc = Int.min (bw - 1, binCol c)
                val idx = br * bw + bc
              in
                Array.update (grid, idx, Array.sub (grid, idx) + 1);
                countLoop (i + 1)
              end
          val () = countLoop 0
          val maxCnt = Array.foldl Int.max 0 grid
          fun cellGlyph cnt =
            if cnt <= 0 then " "
            else if maxCnt <= 1 then (if unicode then "\226\150\136" else "#")
            else
              let
                val ratio = Real.fromInt cnt / Real.fromInt maxCnt
              in
                if unicode then
                  if ratio <= 0.25 then "\226\150\145"
                  else if ratio <= 0.50 then "\226\150\146"
                  else if ratio <= 0.75 then "\226\150\147"
                  else "\226\150\136"
                else
                  if ratio <= 0.25 then "."
                  else if ratio <= 0.50 then "+"
                  else if ratio <= 0.75 then "*"
                  else "#"
              end
          val hChar = if unicode then "\226\148\128" else "-"
          val vChar = if unicode then "\226\148\130" else "|"
          val tl = if unicode then "\226\148\140" else "+"
          val tr = if unicode then "\226\148\144" else "+"
          val bl = if unicode then "\226\148\148" else "+"
          val brC = if unicode then "\226\148\152" else "+"
          val hBar = String.concat (List.tabulate (bw, fn _ => hChar))
          val topBorder = Pretty.text (tl ^ hBar ^ tr)
          val botBorder = Pretty.text (bl ^ hBar ^ brC)
          val rowDocs = List.tabulate (bh, fn r =>
            let
              val cells = String.concat (List.tabulate (bw, fn c => cellGlyph (Array.sub (grid, r * bw + c))))
            in
              Pretty.text (vChar ^ cells ^ vChar)
            end)
          fun joinHard [] = []
            | joinHard [d] = [d]
            | joinHard (d :: ds) = d :: Pretty.hardline :: joinHard ds
        in
          Pretty.concat (joinHard (hdrDoc :: topBorder :: rowDocs @ [botBorder]))
        end
    end

  fun spyString {width : int, height : int} (a : 'a M.t) : string =
    let
      val w = Int.max (1, Int.min (200, width))
    in
      Pretty.render (Int.max (40, w + 8)) (spyDoc {width = width, height = height, unicode = false} a)
    end

  (* ---- Summary & Matrix Docs ---- *)

  fun metaParts (opts : print_options) (shpStr : string, fmtStrOpt : string option, dtStr : string, nnzVal : int) : string list =
    (if #showShape opts then ["shape=" ^ shpStr] else []) @
    ["nnz=" ^ Int.toString nnzVal] @
    (case fmtStrOpt of
       SOME fs => if #showFormat opts then ["format=" ^ fs] else []
     | NONE => []) @
    (if #showDtype opts then ["dtype=" ^ dtStr] else [])

  fun summaryDoc (opts : print_options) (a : 'a M.t) : unit Pretty.doc =
    let
      val parts = metaParts opts (shapeString (M.shape a), SOME (formatName (M.format a)), D.name (M.dtype a), M.nnz a)
    in
      Pretty.text ("sparse_mat(" ^ String.concatWith ", " parts ^ ")")
    end

  fun doc (opts : print_options) (a : 'a M.t) : unit Pretty.doc =
    let
      val dt = M.dtype a
      val nz = M.nnz a
      val parts = metaParts opts (shapeString (M.shape a), SOME (formatName (M.format a)), D.name dt, nz)
      val metaStr = String.concatWith ", " parts
    in
      if nz = 0 then
        Pretty.text ("sparse_mat([], " ^ metaStr ^ ")")
      else
        let
          val edge = Int.max (1, #edgeItems opts)
          val thresh = Int.max (1, #threshold opts)
          fun fmtTriple (r, c, v) =
            Pretty.text ("(" ^ Int.toString r ^ ", " ^ Int.toString c ^ "): " ^ fmtElem opts dt v)
          val itemDocs =
            if M.format a = M.Csr andalso M.isCanonical a
               andalso nz > thresh andalso edge <= (nz - 1) div 2 then
              let
                val nrows = M.rows a
                val rp = M.rowPtr a
                val ci = M.colIdx a
                fun takeFront (r, k, rem, acc) =
                  if rem <= 0 orelse r >= nrows then List.rev acc
                  else
                    let val e = Vector.sub (rp, r + 1)
                    in
                      if k < e then
                        let val c = Vector.sub (ci, k)
                        in takeFront (r, k + 1, rem - 1, fmtTriple (r, c, M.sub (a, r, c)) :: acc) end
                      else takeFront (r + 1, Vector.sub (rp, r + 1), rem, acc)
                    end
                fun takeBack (r, k, rem, acc) =
                  if rem <= 0 orelse r < 0 then acc
                  else
                    let val s = Vector.sub (rp, r)
                    in
                      if k >= s then
                        let val c = Vector.sub (ci, k)
                        in takeBack (r, k - 1, rem - 1, fmtTriple (r, c, M.sub (a, r, c)) :: acc) end
                      else if r = 0 then acc
                      else takeBack (r - 1, Vector.sub (rp, r) - 1, rem, acc)
                    end
                val headDocs = takeFront (0, 0, edge, [])
                val tailDocs =
                  if nrows = 0 then []
                  else takeBack (nrows - 1, Vector.sub (rp, nrows) - 1, edge, [])
              in
                headDocs @ [Pretty.text "..."] @ tailDocs
              end
            else
              let
                val coo = M.toCoo a
                val rVec = M.cooRows coo
                val cVec = M.cooCols coo
                val vals = M.values coo
                val nCoo = Vector.length rVec
                fun fmtIdx i =
                  fmtTriple (Vector.sub (rVec, i), Vector.sub (cVec, i), Vector.sub (vals, i))
              in
                if nCoo <= thresh orelse edge > (nCoo - 1) div 2 then
                  List.tabulate (nCoo, fmtIdx)
                else
                  List.tabulate (edge, fmtIdx)
                  @ [Pretty.text "..."]
                  @ List.tabulate (edge, fn k => fmtIdx (nCoo - edge + k))
              end
          val body = Pretty.sequence {opening = "[", closing = "]", separator = ","} itemDocs
        in
          Pretty.group (Pretty.concat [
            Pretty.text "sparse_mat(",
            Pretty.align body,
            Pretty.text ",",
            Pretty.line,
            Pretty.text (metaStr ^ ")")
          ])
        end
    end

  fun docDyn (opts : print_options) (dyn : DS.t) : unit Pretty.doc =
    case dyn of
      DS.F64 a => doc opts a
    | DS.F32 a => doc opts a
    | DS.F16 a => doc opts a
    | DS.BF16 a => doc opts a
    | DS.C128 a => doc opts a
    | DS.C64 a => doc opts a
    | DS.I64 a => doc opts a
    | DS.I32 a => doc opts a
    | DS.I16 a => doc opts a
    | DS.I8 a => doc opts a
    | DS.U64 a => doc opts a
    | DS.U32 a => doc opts a
    | DS.U16 a => doc opts a
    | DS.U8 a => doc opts a
    | DS.Bool a => doc opts a
    | DS.IntInf a => doc opts a
    | DS.Rational a => doc opts a
    | DS.Boxed _ =>
        let
          val parts = metaParts opts (shapeString (DS.shape dyn), SOME (formatName (DS.format dyn)),
                                      D.idName (DS.dtypeId dyn), DS.nnz dyn)
        in
          Pretty.text ("sparse_mat(<boxed>, " ^ String.concatWith ", " parts ^ ")")
        end

  fun docTensor (opts : print_options) (t : 'a ST.t) : unit Pretty.doc =
    let
      val dt = ST.dtype t
      val shp = ST.shape t
      val shpStr = "[" ^ String.concatWith ", " (List.map Int.toString shp) ^ "]"
      val fmtStr =
        case ST.format t of
          ST.Coo => "COO"
        | ST.Csf order => "CSF(" ^ String.concatWith "," (List.map Int.toString order) ^ ")"
      val nz = ST.nnz t
      val parts = metaParts opts (shpStr, SOME fmtStr, D.name dt, nz)
      val metaStr = String.concatWith ", " parts
    in
      if nz = 0 then
        Pretty.text ("sparse_tensor([], " ^ metaStr ^ ")")
      else
        let
          val coordVecs = Vector.fromList (ST.coords t)
          val r = ST.rank t
          val vals = ST.values t
          val edge = Int.max (1, #edgeItems opts)
          val thresh = Int.max (1, #threshold opts)
          fun fmtIdx i =
            let
              val cs = List.tabulate (r, fn ax => Int.toString (Vector.sub (Vector.sub (coordVecs, ax), i)))
              val v = Vector.sub (vals, i)
            in
              Pretty.text ("(" ^ String.concatWith ", " cs ^ "): " ^ fmtElem opts dt v)
            end
          val itemDocs =
            if nz <= thresh orelse edge > (nz - 1) div 2 then List.tabulate (nz, fmtIdx)
            else
              List.tabulate (edge, fmtIdx)
              @ [Pretty.text "..."]
              @ List.tabulate (edge, fn k => fmtIdx (nz - edge + k))
          val body = Pretty.sequence {opening = "[", closing = "]", separator = ","} itemDocs
        in
          Pretty.group (Pretty.concat [
            Pretty.text "sparse_tensor(",
            Pretty.align body,
            Pretty.text ",",
            Pretty.line,
            Pretty.text (metaStr ^ ")")
          ])
        end
    end

  fun factorDoc {name, rows, cols, nnzA, nnzL, nnzU, ordering} : unit Pretty.doc =
    let
      val fillTotal = Real.fromInt nnzL + Real.fromInt nnzU
      val ratio =
        if nnzA <= 0 then 0.0
        else fillTotal / Real.fromInt nnzA
      val lines = [
        Pretty.text ("Factorization: " ^ name),
        Pretty.text ("  shape:    " ^ shapeString (rows, cols)),
        Pretty.text ("  ordering: " ^ ordering),
        Pretty.text ("  nnz(A):   " ^ Int.toString nnzA),
        Pretty.text ("  nnz(L):   " ^ Int.toString nnzL),
        Pretty.text ("  nnz(U):   " ^ Int.toString nnzU),
        Pretty.text ("  fill-in:  " ^ fmtReal 2 ratio ^ "x")
      ]
      fun join [] = []
        | join [d] = [d]
        | join (d :: ds) = d :: Pretty.hardline :: join ds
    in
      Pretty.concat (join lines)
    end

  fun convergenceDoc {solver, converged, iterations, residualNorm, relativeResidual, history} : unit Pretty.doc =
    let
      val status = if converged then "converged" else "did not converge"
      val hLen = Vector.length history
      val histStr =
        if hLen = 0 then "[]"
        else if hLen = 1 then "[" ^ fmtSci 2 (Vector.sub (history, 0)) ^ "]"
        else "[" ^ fmtSci 2 (Vector.sub (history, 0)) ^ " -> ... -> " ^ fmtSci 2 (Vector.sub (history, hLen - 1)) ^ "]"
      val lines = [
        Pretty.text ("Krylov(" ^ solver ^ "): " ^ status ^ " in " ^ Int.toString iterations ^ " iters"),
        Pretty.text ("  ||r||_2:  " ^ fmtSci 3 residualNorm),
        Pretty.text ("  rel res:  " ^ fmtSci 3 relativeResidual),
        Pretty.text ("  history:  " ^ histStr)
      ]
      fun join [] = []
        | join [d] = [d]
        | join (d :: ds) = d :: Pretty.hardline :: join ds
    in
      Pretty.concat (join lines)
    end

  fun toStringWith (opts : print_options) (a : 'a M.t) : string =
    Pretty.render (Int.max (20, #lineWidth opts)) (doc opts a)

  fun toString (a : 'a M.t) : string =
    toStringWith defaultOptions a

  fun dynToString (dyn : DS.t) : string =
    Pretty.render (Int.max (20, #lineWidth defaultOptions)) (docDyn defaultOptions dyn)

  fun tensorToString (t : 'a ST.t) : string =
    Pretty.render (Int.max (20, #lineWidth defaultOptions)) (docTensor defaultOptions t)
end
