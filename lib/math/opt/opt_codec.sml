(* Pure string and byte codecs (zero `lib/io` dependency) for MPS, QPS, SDPA,
   and compact binary `OptModel.t` snapshots.

   Implements: OPT_CODEC *)
structure OptCodec :> OPT_CODEC =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon
  structure M = OptModel

  (* ---- Shared Text Utilities ---- *)

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun left i =
        if i >= n then n
        else
          let val ch = String.sub (s, i)
          in if ch = #" " orelse ch = #"\t" orelse ch = #"\r" orelse ch = #"\n" then left (i + 1) else i end
      fun right i =
        if i <= 0 then 0
        else
          let val ch = String.sub (s, i - 1)
          in if ch = #" " orelse ch = #"\t" orelse ch = #"\r" orelse ch = #"\n" then right (i - 1) else i end
      val l = left 0
      val r = right n
    in
      if r <= l then "" else String.substring (s, l, r - l)
    end

  fun splitLines (s : string) : string list =
    String.fields (fn c => c = #"\n") s

  fun splitTokens (s : string) : string list =
    String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") s

  fun upper (s : string) : string =
    String.map Char.toUpper s

  fun parseRealStr (s : string) : real option =
    let
      val t = trim s
      val norm = String.map (fn #"D" => #"e" | #"d" => #"e" | c => c) t
    in
      case Real.fromString norm of
        SOME r => if Real.isNan r then NONE else SOME r
      | NONE => NONE
    end

  fun parseFiniteReal (ctx : string, s : string) : real =
    case parseRealStr s of
      SOME r =>
        if Real.isFinite r then r
        else E.fail (E.NonFiniteInput, ctx ^ ": non-finite real '" ^ s ^ "'")
    | NONE => E.fail (E.CodecError, ctx ^ ": invalid real literal '" ^ s ^ "'")

  fun parseInt (ctx : string, s : string) : int =
    case Int.fromString (trim s) of
      SOME k => k
    | NONE => E.fail (E.CodecError, ctx ^ ": invalid integer literal '" ^ s ^ "'")

  fun formatReal (x : real) : string =
    if Real.== (x, 0.0) then "0"
    else
      let
        val s = Real.fmt (StringCvt.GEN (SOME 15)) x
      in
        String.translate (fn #"~" => "-" | c => String.str c) s
      end

  fun checkTextBytes (lim : L.t, text : string) : unit =
    let
      val () = L.validate lim
      val sz = IntInf.fromInt (String.size text)
    in
      if IntInf.> (sz, #maxBytes lim) then
        E.fail (E.LimitExceeded,
          "input length " ^ IntInf.toString sz ^ " exceeds maxBytes " ^ IntInf.toString (#maxBytes lim))
      else ()
    end

  (* ================================================================
     1. Fixed & Free-Format MPS / QPS Parser & Serializer
     ================================================================ *)

  datatype mps_sec =
      SecNone | SecName | SecObjSense | SecRows | SecColumns | SecRhs
    | SecRanges | SecBounds | SecQuadObj | SecQMatrix | SecEnd

  datatype row_type = RtN | RtE | RtL | RtG

  (* Fixed-format MPS field extraction helper when lines follow 8-char column layout,
     falling back seamlessly to whitespace tokenization for free-format lines. *)
  fun sliceField (line : string, startCol : int, len : int) : string =
    let val sz = String.size line
    in
      if startCol >= sz then ""
      else
        let val take = Int.min (len, sz - startCol)
        in trim (String.substring (line, startCol, take)) end
    end

  fun parseMpsCore (allowQuad : bool) (lim : L.t) (text : string) : M.t =
    let
      val () = checkTextBytes (lim, text)
      val lines = splitLines text

      val modelName = ref "unnamed"
      val senseRef = ref OptLp.Minimize
      val secRef = ref SecNone
      val sawEndata = ref false

      (* Rows *)
      val rowMap = ref (StringMap.empty : int StringMap.map)
      val objRowName = ref (NONE : string option)
      val rowNamesRev = ref ([] : string list)
      val rowTypesRev = ref ([] : row_type list)
      val numRows = ref 0

      (* Columns *)
      val colMap = ref (StringMap.empty : int StringMap.map)
      val colNamesRev = ref ([] : string list)
      val colIntRev = ref ([] : bool list)
      val numCols = ref 0
      val inIntMarker = ref false

      (* Coefficients: (rowIdx, colIdx, val) and obj coeffs (colIdx, val) *)
      val aTrips = ref ([] : (int * int * real) list)
      val nnzCount = ref 0
      val objCoeffs = ref ([] : (int * real) list)
      val objOffset = ref 0.0

      (* RHS & RANGES & BOUNDS *)
      val rhsNameRef = ref (NONE : string option)
      val rhsVals = ref ([] : (int * real) list)
      val rangeNameRef = ref (NONE : string option)
      val rangeVals = ref ([] : (int * real) list)
      val bndNameRef = ref (NONE : string option)
      datatype bnd_op = BLo of real | BUp of real | BFx of real | BFr | BMi | BPl | BBv | BLi of real | BUi of real
      val bndOps = ref ([] : (int * bnd_op) list)

      (* Quadratic objective triplets *)
      val qTrips = ref ([] : (int * int * real) list)
      val qNnz = ref 0

      fun getOrAddCol (cname : string) : int =
        case StringMap.find (!colMap, cname) of
          SOME idx => idx
        | NONE =>
            let val idx = !numCols
            in
              if idx + 1 > #maxVars lim then
                E.fail (E.LimitExceeded, "MPS column count exceeds maxVars")
              else
                (colMap := StringMap.insert (!colMap, cname, idx);
                 colNamesRev := cname :: !colNamesRev;
                 colIntRev := (!inIntMarker) :: !colIntRev;
                 numCols := idx + 1;
                 idx)
            end

      fun addRow (rt : row_type, rname : string) : unit =
        case rt of
          RtN =>
            (case !objRowName of
               NONE => objRowName := SOME rname
             | SOME _ => ())
        | _ =>
            (case StringMap.find (!rowMap, rname) of
               SOME _ => E.fail (E.CodecError, "duplicate MPS row name: " ^ rname)
             | NONE =>
                 let val idx = !numRows
                 in
                   if idx + 1 > #maxCons lim then
                     E.fail (E.LimitExceeded, "MPS row count exceeds maxCons")
                   else
                     (rowMap := StringMap.insert (!rowMap, rname, idx);
                      rowNamesRev := rname :: !rowNamesRev;
                      rowTypesRev := rt :: !rowTypesRev;
                      numRows := idx + 1)
                 end)

      fun addColEntry (colIdx : int, rname : string, v : real) : unit =
        case !objRowName of
          SOME oname =>
            if rname = oname then objCoeffs := (colIdx, v) :: !objCoeffs
            else
              (case StringMap.find (!rowMap, rname) of
                 SOME rIdx =>
                   (nnzCount := !nnzCount + 1;
                    if !nnzCount > #maxNnz lim then E.fail (E.LimitExceeded, "MPS nonzeros exceed maxNnz")
                    else aTrips := (rIdx, colIdx, v) :: !aTrips)
               | NONE => ())
        | NONE =>
            (case StringMap.find (!rowMap, rname) of
               SOME rIdx =>
                 (nnzCount := !nnzCount + 1;
                  if !nnzCount > #maxNnz lim then E.fail (E.LimitExceeded, "MPS nonzeros exceed maxNnz")
                  else aTrips := (rIdx, colIdx, v) :: !aTrips)
             | NONE => ())

      fun processLine (lineNum : int, rawLine : string) : unit =
        let
          val line =
            let val sz = String.size rawLine
            in if sz > 0 andalso String.sub (rawLine, sz - 1) = #"\r" then String.substring (rawLine, 0, sz - 1) else rawLine end
          val tr = trim line
          val ctx = "MPS line " ^ Int.toString lineNum
        in
          if tr = "" orelse String.sub (line, 0) = #"*" then ()
          else if !secRef = SecEnd then ()
          else if String.sub (line, 0) <> #" " andalso String.sub (line, 0) <> #"\t" then
            (* Section header *)
            let
              val toks = splitTokens tr
              val head = case toks of h :: _ => upper h | [] => ""
            in
              if head = "NAME" then
                (secRef := SecName;
                 case toks of _ :: nm :: _ => modelName := nm | _ => ())
              else if head = "OBJSENSE" then
                (secRef := SecObjSense;
                 case toks of
                   _ :: s :: _ =>
                     let val su = upper s
                     in if su = "MAX" orelse su = "MAXIMIZE" then senseRef := OptLp.Maximize
                        else if su = "MIN" orelse su = "MINIMIZE" then senseRef := OptLp.Minimize
                        else () end
                 | _ => ())
              else if head = "ROWS" then secRef := SecRows
              else if head = "COLUMNS" then secRef := SecColumns
              else if head = "RHS" then secRef := SecRhs
              else if head = "RANGES" then secRef := SecRanges
              else if head = "BOUNDS" then secRef := SecBounds
              else if head = "QUADOBJ" then
                if allowQuad then secRef := SecQuadObj
                else E.fail (E.CodecError, ctx ^ ": QUADOBJ section requires parseQps")
              else if head = "QMATRIX" then
                if allowQuad then secRef := SecQMatrix
                else E.fail (E.CodecError, ctx ^ ": QMATRIX section requires parseQps")
              else if head = "ENDATA" then (secRef := SecEnd; sawEndata := true)
              else E.fail (E.CodecError, ctx ^ ": unknown MPS section '" ^ head ^ "'")
            end
          else
            (* Section body line *)
            let val toks = splitTokens tr
            in
              case !secRef of
                SecObjSense =>
                  (case toks of
                     s :: _ =>
                       let val su = upper s
                       in if su = "MAX" orelse su = "MAXIMIZE" then senseRef := OptLp.Maximize
                          else if su = "MIN" orelse su = "MINIMIZE" then senseRef := OptLp.Minimize
                          else E.fail (E.CodecError, ctx ^ ": invalid OBJSENSE '" ^ s ^ "'") end
                   | [] => ())
              | SecRows =>
                  (case toks of
                     tStr :: rname :: _ =>
                       let val rt =
                             case upper tStr of
                               "N" => RtN
                             | "E" => RtE
                             | "L" => RtL
                             | "G" => RtG
                             | _ => E.fail (E.CodecError, ctx ^ ": invalid row type '" ^ tStr ^ "'")
                       in addRow (rt, rname) end
                   | _ => E.fail (E.CodecError, ctx ^ ": malformed ROWS entry"))
              | SecColumns =>
                  (case toks of
                     _ :: "'MARKER'" :: kind :: _ =>
                       let val ku = upper kind
                       in if ku = "'INTORG'" then inIntMarker := true
                          else if ku = "'INTEND'" then inIntMarker := false
                          else () end
                   | cname :: r1 :: v1 :: rest =>
                       let
                         val cIdx = getOrAddCol cname
                         val () = addColEntry (cIdx, r1, parseFiniteReal (ctx, v1))
                       in
                         case rest of
                           r2 :: v2 :: _ => addColEntry (cIdx, r2, parseFiniteReal (ctx, v2))
                         | [] => ()
                         | _ => E.fail (E.CodecError, ctx ^ ": malformed second COLUMNS pair")
                       end
                   | _ => E.fail (E.CodecError, ctx ^ ": malformed COLUMNS line"))
              | SecRhs =>
                  let
                    (* Fixed-format RHS lines can omit the RHS vector name (cols 4-11 blank) *)
                    fun recordRhs (rname, vStr) =
                      let val v = parseFiniteReal (ctx, vStr)
                      in
                        case !objRowName of
                          SOME oname =>
                            if rname = oname then objOffset := !objOffset - v
                            else (case StringMap.find (!rowMap, rname) of
                                    SOME rIdx => rhsVals := (rIdx, v) :: !rhsVals
                                  | NONE => ())
                        | NONE =>
                            (case StringMap.find (!rowMap, rname) of
                               SOME rIdx => rhsVals := (rIdx, v) :: !rhsVals
                             | NONE => ())
                      end
                    val fName = sliceField (line, 4, 8)
                    val isNamed =
                      case toks of
                        [_, _] => false
                      | [_, _, _, _] => false
                      | _ => true
                    val (vecName, pairs) =
                      if isNamed then
                        case toks of
                          nm :: r1 :: v1 :: r2 :: v2 :: _ => (nm, [(r1, v1), (r2, v2)])
                        | nm :: r1 :: v1 :: _ => (nm, [(r1, v1)])
                        | _ => E.fail (E.CodecError, ctx ^ ": malformed RHS line")
                      else
                        case toks of
                          r1 :: v1 :: r2 :: v2 :: _ => (fName, [(r1, v1), (r2, v2)])
                        | r1 :: v1 :: _ => (fName, [(r1, v1)])
                        | _ => E.fail (E.CodecError, ctx ^ ": malformed RHS line")
                    val useVec =
                      case !rhsNameRef of
                        NONE => (rhsNameRef := SOME vecName; true)
                      | SOME nm => nm = vecName
                  in
                    if useVec then List.app recordRhs pairs else ()
                  end
              | SecRanges =>
                  let
                    fun recordRng (rname, vStr) =
                      let val v = parseFiniteReal (ctx, vStr)
                      in
                        case StringMap.find (!rowMap, rname) of
                          SOME rIdx => rangeVals := (rIdx, v) :: !rangeVals
                        | NONE => ()
                      end
                    val isNamed =
                      case toks of [_, _] => false | [_, _, _, _] => false | _ => true
                    val (vecName, pairs) =
                      if isNamed then
                        case toks of
                          nm :: r1 :: v1 :: r2 :: v2 :: _ => (nm, [(r1, v1), (r2, v2)])
                        | nm :: r1 :: v1 :: _ => (nm, [(r1, v1)])
                        | _ => E.fail (E.CodecError, ctx ^ ": malformed RANGES line")
                      else
                        case toks of
                          r1 :: v1 :: r2 :: v2 :: _ => ("", [(r1, v1), (r2, v2)])
                        | r1 :: v1 :: _ => ("", [(r1, v1)])
                        | _ => E.fail (E.CodecError, ctx ^ ": malformed RANGES line")
                    val useVec =
                      case !rangeNameRef of
                        NONE => (rangeNameRef := SOME vecName; true)
                      | SOME nm => nm = vecName
                  in
                    if useVec then List.app recordRng pairs else ()
                  end
              | SecBounds =>
                  let
                    (* BOUNDS line: TYPE [BNDNAME] COLNAME [VALUE] *)
                    val (bType, bName, cName, vOpt) =
                      case toks of
                        [bt, cn] => (upper bt, "", cn, NONE)
                      | [bt, bn, cn] =>
                          let val btu = upper bt
                          in
                            if btu = "FR" orelse btu = "MI" orelse btu = "PL" orelse btu = "BV" then
                              (btu, bn, cn, NONE)
                            else
                              (btu, "", bn, SOME cn)
                          end
                      | bt :: bn :: cn :: vStr :: _ => (upper bt, bn, cn, SOME vStr)
                      | _ => E.fail (E.CodecError, ctx ^ ": malformed BOUNDS line")
                    val useVec =
                      case !bndNameRef of
                        NONE => (bndNameRef := SOME bName; true)
                      | SOME nm => nm = bName orelse bName = ""
                  in
                    if not useVec then ()
                    else
                      case StringMap.find (!colMap, cName) of
                        NONE => ()
                      | SOME cIdx =>
                          let
                            val opVal =
                              case (bType, vOpt) of
                                ("LO", SOME s) => BLo (parseFiniteReal (ctx, s))
                              | ("UP", SOME s) => BUp (parseFiniteReal (ctx, s))
                              | ("FX", SOME s) => BFx (parseFiniteReal (ctx, s))
                              | ("LI", SOME s) => BLi (parseFiniteReal (ctx, s))
                              | ("UI", SOME s) => BUi (parseFiniteReal (ctx, s))
                              | ("FR", _) => BFr
                              | ("MI", _) => BMi
                              | ("PL", _) => BPl
                              | ("BV", _) => BBv
                              | _ => E.fail (E.CodecError, ctx ^ ": invalid BOUNDS type '" ^ bType ^ "'")
                          in
                            bndOps := (cIdx, opVal) :: !bndOps
                          end
                  end
              | SecQuadObj =>
                  (case toks of
                     c1 :: c2 :: vStr :: _ =>
                       (case (StringMap.find (!colMap, c1), StringMap.find (!colMap, c2)) of
                          (SOME i, SOME j) =>
                            let val v = parseFiniteReal (ctx, vStr)
                            in
                              qNnz := !qNnz + 1;
                              if !qNnz > #maxNnz lim then E.fail (E.LimitExceeded, "QPS QUADOBJ nonzeros exceed maxNnz")
                              else if i = j then qTrips := (i, i, v) :: !qTrips
                              else qTrips := (i, j, v) :: (j, i, v) :: !qTrips
                            end
                        | _ => E.fail (E.CodecError, ctx ^ ": unknown column in QUADOBJ"))
                   | _ => E.fail (E.CodecError, ctx ^ ": malformed QUADOBJ line"))
              | SecQMatrix =>
                  (case toks of
                     c1 :: c2 :: vStr :: _ =>
                       (case (StringMap.find (!colMap, c1), StringMap.find (!colMap, c2)) of
                          (SOME i, SOME j) =>
                            let val v = parseFiniteReal (ctx, vStr)
                            in
                              qNnz := !qNnz + 1;
                              if !qNnz > #maxNnz lim then E.fail (E.LimitExceeded, "QPS QMATRIX nonzeros exceed maxNnz")
                              else qTrips := (i, j, v) :: !qTrips
                            end
                        | _ => E.fail (E.CodecError, ctx ^ ": unknown column in QMATRIX"))
                   | _ => E.fail (E.CodecError, ctx ^ ": malformed QMATRIX line"))
              | _ => E.fail (E.CodecError, ctx ^ ": unexpected data before section header")
            end
        end

      val () = C.listAppi (fn (idx, ln) => processLine (idx + 1, ln)) lines
      val () =
        if not (!sawEndata) then E.fail (E.CodecError, "MPS input missing ENDATA marker")
        else ()

      val n = !numCols
      val m = !numRows
      val colNames = List.rev (!colNamesRev)
      val colInts = Vector.fromList (List.rev (!colIntRev))
      val rowNames = Vector.fromList (List.rev (!rowNamesRev))
      val rowTypes = Vector.fromList (List.rev (!rowTypesRev))

      (* Default MPS bounds: continuous vars in [0, +inf), integer marker vars in [0, 1] unless bounded *)
      val cLo = RealArray.array (n, 0.0)
      val cHi = RealArray.tabulate (n, fn j => if Vector.sub (colInts, j) then 1.0 else C.inf)
      val cKind = Array.tabulate (n, fn j => if Vector.sub (colInts, j) then M.Integer else M.Continuous)
      val loTouched = Array.array (n, false)

      val () = List.app (fn (j, bop) =>
        case bop of
          BLo v => (RealArray.update (cLo, j, v); Array.update (loTouched, j, true))
        | BUp v =>
            (RealArray.update (cHi, j, v);
             if not (Array.sub (loTouched, j)) andalso v < 0.0 then RealArray.update (cLo, j, C.negInf) else ())
        | BFx v => (RealArray.update (cLo, j, v); RealArray.update (cHi, j, v); Array.update (loTouched, j, true))
        | BFr => (RealArray.update (cLo, j, C.negInf); RealArray.update (cHi, j, C.inf); Array.update (loTouched, j, true))
        | BMi => (RealArray.update (cLo, j, C.negInf);
                  if not (Array.sub (loTouched, j)) then RealArray.update (cHi, j, 0.0) else ();
                  Array.update (loTouched, j, true))
        | BPl => RealArray.update (cHi, j, C.inf)
        | BBv => (RealArray.update (cLo, j, 0.0); RealArray.update (cHi, j, 1.0);
                  Array.update (cKind, j, M.Binary); Array.update (loTouched, j, true))
        | BLi v => (RealArray.update (cLo, j, v); Array.update (cKind, j, M.Integer); Array.update (loTouched, j, true))
        | BUi v => (RealArray.update (cHi, j, v); Array.update (cKind, j, M.Integer)))
        (List.rev (!bndOps))

      (* Row RHS and RANGES *)
      val rhsA = RealArray.array (m, 0.0)
      val () = List.app (fn (i, v) => RealArray.update (rhsA, i, v)) (List.rev (!rhsVals))
      val rngA = Array.array (m, NONE : real option)
      val () = List.app (fn (i, v) => Array.update (rngA, i, SOME v)) (List.rev (!rangeVals))

      val rLo = RealArray.array (m, C.negInf)
      val rHi = RealArray.array (m, C.inf)
      val () =
        let
          fun setRow i =
            if i >= m then ()
            else
              let
                val b = RealArray.sub (rhsA, i)
                val (lo, hi) =
                  case (Vector.sub (rowTypes, i), Array.sub (rngA, i)) of
                    (RtE, NONE) => (b, b)
                  | (RtE, SOME r) => if r >= 0.0 then (b, b + r) else (b + r, b)
                  | (RtL, NONE) => (C.negInf, b)
                  | (RtL, SOME r) => (b - Real.abs r, b)
                  | (RtG, NONE) => (b, C.inf)
                  | (RtG, SOME r) => (b, b + Real.abs r)
                  | (RtN, _) => (C.negInf, C.inf)
              in
                RealArray.update (rLo, i, lo);
                RealArray.update (rHi, i, hi);
                setRow (i + 1)
              end
        in setRow 0 end

      (* Group matrix triplets by row *)
      val byRow = Array.array (m, [] : (int * real) list)
      val () = List.app (fn (r, c, v) => Array.update (byRow, r, (c, v) :: Array.sub (byRow, r))) (List.rev (!aTrips))

      (* Build immutable OptModel.t *)
      val m0 = M.withLimits (lim, M.setSense (!senseRef, M.withName (!modelName, M.empty ())))
      val m1 = M.addVars {count = n, names = SOME colNames, lower = 0.0, upper = C.inf, kind = M.Continuous} m0
      val m2 = M.setAllBounds {lower = RealArray.vector cLo, upper = RealArray.vector cHi} m1
      val m3 =
        let
          fun setKinds (j, acc) =
            if j >= n then acc
            else
              case Array.sub (cKind, j) of
                M.Continuous => setKinds (j + 1, acc)
              | k => setKinds (j + 1, M.setVarKind {idx = j, kind = k} acc)
        in setKinds (0, m2) end
      val m4 = M.setLinObjSparse {coeffs = List.rev (!objCoeffs), offset = !objOffset} m3
      val m5 =
        let
          fun addRows (i, acc) =
            if i >= m then acc
            else
              addRows (i + 1, M.addLinCon {
                name = Vector.sub (rowNames, i),
                coeffs = List.rev (Array.sub (byRow, i)),
                lower = RealArray.sub (rLo, i),
                upper = RealArray.sub (rHi, i)
              } acc)
        in addRows (0, m4) end
      val m6 =
        case !qTrips of
          [] => m5
        | qts =>
            let
              val qMat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = qts}
            in M.setQuadObj qMat m5 end
    in
      m6
    end

  fun parseMps (lim : L.t) (text : string) : M.t = parseMpsCore false lim text
  fun parseQps (lim : L.t) (text : string) : M.t = parseMpsCore true lim text

  fun formatMpsCore (allowQuad : bool) (model : M.t) : string =
    let
      val v = M.inspect model
      val () =
        if Vector.length (#quadCons v) > 0 orelse Vector.length (#socCons v) > 0 orelse
           Vector.length (#sdpCons v) > 0 orelse isSome (#nonlinObj v) orelse
           Vector.length (#nonlinCons v) > 0 then
          E.fail (E.UnsupportedProblemClass, "MPS/QPS format supports only linear/quadratic objectives and linear constraints")
        else if not allowQuad andalso isSome (#quadObj v) then
          E.fail (E.UnsupportedProblemClass, "formatMps does not support quadratic objectives; use formatQps")
        else ()
      val n = Vector.length (#varNames v)
      val m = Vector.length (#linCons v)
      val buf = CharBuf.new 256
      fun ln s = (CharBuf.pushString (buf, s); CharBuf.pushChar (buf, #"\n"))
      val () = ln ("NAME          " ^ #name v)
      val () =
        case #sense v of
          OptLp.Maximize => (ln "OBJSENSE"; ln "    MAX")
        | OptLp.Minimize => ()
      val () = ln "ROWS"
      val () = ln " N  OBJ"
      (* Emit rows and classify range/rhs *)
      val rInfo = Vector.tabulate (m, fn i =>
        let
          val con = Vector.sub (#linCons v, i)
          val rname = if #name con = "" then "R" ^ Int.toString i else #name con
          val lo = #lower con
          val hi = #upper con
        in
          if Real.isFinite lo andalso Real.isFinite hi then
            if Real.abs (hi - lo) <= 1.0e~12 then (rname, "E", 0.5 * (lo + hi), NONE)
            else (rname, "G", lo, SOME (hi - lo))
          else if Real.isFinite hi then (rname, "L", hi, NONE)
          else if Real.isFinite lo then (rname, "G", lo, NONE)
          else (rname, "N", 0.0, NONE)
        end)
      val () = Vector.app (fn (rname, ty, _, _) => ln (" " ^ ty ^ "  " ^ rname)) rInfo

      (* Group linear constraint entries by column *)
      val colRows = Array.array (n, [] : (string * real) list)
      val () = Vector.appi (fn (i, con) =>
        let val (rname, _, _, _) = Vector.sub (rInfo, i)
        in
          List.app (fn (j, coeff) =>
            if Real.abs coeff > 0.0 then
              Array.update (colRows, j, (rname, coeff) :: Array.sub (colRows, j))
            else ()) (#coeffs con)
        end) (#linCons v)

      val () = ln "COLUMNS"
      val inInt = ref false
      val markId = ref 0
      val () =
        let
          fun loop j =
            if j >= n then
              if !inInt then
                (ln ("    MARK" ^ Int.toString (!markId) ^ "  'MARKER'  'INTEND'"); inInt := false)
              else ()
            else
              let
                val k = Vector.sub (#varKinds v, j)
                val isDisc = (k <> M.Continuous)
                val () =
                  if isDisc andalso not (!inInt) then
                    (ln ("    MARK" ^ Int.toString (!markId) ^ "  'MARKER'  'INTORG'");
                     markId := !markId + 1; inInt := true)
                  else if not isDisc andalso !inInt then
                    (ln ("    MARK" ^ Int.toString (!markId) ^ "  'MARKER'  'INTEND'");
                     markId := !markId + 1; inInt := false)
                  else ()
                val cname = Vector.sub (#varNames v, j)
                val cj = RealVector.sub (#linObj v, j)
                val ents =
                  let val base = List.rev (Array.sub (colRows, j))
                  in if Real.abs cj > 0.0 then ("OBJ", cj) :: base else base end
                val () =
                  case ents of
                    [] => ln ("    " ^ cname ^ "  OBJ  0")
                  | _ => List.app (fn (rn, cv) => ln ("    " ^ cname ^ "  " ^ rn ^ "  " ^ formatReal cv)) ents
              in loop (j + 1) end
        in loop 0 end

      val () = ln "RHS"
      val () =
        if Real.abs (#objOffset v) > 0.0 then
          ln ("    RHS1  OBJ  " ^ formatReal (~(#objOffset v)))
        else ()
      val () = Vector.app (fn (rname, ty, rhs, _) =>
        if ty <> "N" andalso Real.abs rhs > 0.0 then
          ln ("    RHS1  " ^ rname ^ "  " ^ formatReal rhs)
        else ()) rInfo

      val hasRanges = Vector.exists (fn (_, _, _, rngOpt) => isSome rngOpt) rInfo
      val () =
        if hasRanges then
          (ln "RANGES";
           Vector.app (fn (rname, _, _, rngOpt) =>
             case rngOpt of
               SOME r => ln ("    RNG1  " ^ rname ^ "  " ^ formatReal r)
             | NONE => ()) rInfo)
        else ()

      val () = ln "BOUNDS"
      val () =
        let
          fun loop j =
            if j >= n then ()
            else
              let
                val cname = Vector.sub (#varNames v, j)
                val lo = RealVector.sub (#varLower v, j)
                val hi = RealVector.sub (#varUpper v, j)
                val kind = Vector.sub (#varKinds v, j)
              in
                (case kind of
                   M.Binary => ln (" BV BND1  " ^ cname)
                 | _ =>
                     if not (Real.isFinite lo) andalso not (Real.isFinite hi) then
                       ln (" FR BND1  " ^ cname)
                     else if Real.isFinite lo andalso Real.isFinite hi andalso Real.abs (hi - lo) <= 1.0e~12 then
                       ln (" FX BND1  " ^ cname ^ "  " ^ formatReal lo)
                     else
                       (if not (Real.isFinite lo) then ln (" MI BND1  " ^ cname)
                        else if Real.!= (lo, 0.0) orelse kind = M.Integer then
                          ln (" LO BND1  " ^ cname ^ "  " ^ formatReal lo)
                        else ();
                        if Real.isFinite hi then
                          ln (" UP BND1  " ^ cname ^ "  " ^ formatReal hi)
                        else if kind = M.Integer then
                          ln (" PL BND1  " ^ cname)
                        else ()));
                loop (j + 1)
              end
        in loop 0 end

      val () =
        case #quadObj v of
          NONE => ()
        | SOME qMat =>
            let
              val trips = C.sparseToTriplets qMat
            in
              ln "QUADOBJ";
              List.app (fn (i, j, qv) =>
                if i <= j andalso Real.abs qv > 0.0 then
                  ln ("    " ^ Vector.sub (#varNames v, i) ^ "  "
                      ^ Vector.sub (#varNames v, j) ^ "  " ^ formatReal qv)
                else ()) trips
            end

      val () = ln "ENDATA"
    in
      CharBuf.toString buf
    end

  fun formatMps (m : M.t) : string = formatMpsCore false m
  fun formatQps (m : M.t) : string = formatMpsCore true m

  (* ================================================================
     2. SDPA Sparse SDP Codec (`.dat-s`, NAG e04sa)
     ================================================================ *)

  fun tokenizeSdpaLine (s : string) : string list =
    String.tokens (fn c =>
      c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n" orelse
      c = #"," orelse c = #"{" orelse c = #"}" orelse c = #"(" orelse c = #")") s

  fun parseSdpa (lim : L.t) (text : string) : OptSdp.problem =
    let
      val () = checkTextBytes (lim, text)
      (* Strip comment lines starting with '"' or '*' and blank lines *)
      val rawLines = splitLines text
      val dataLines = List.filter (fn ln =>
        let val t = trim ln
        in t <> "" andalso String.sub (t, 0) <> #"\"" andalso String.sub (t, 0) <> #"*" end) rawLines
      val (mLine, nbLine, bsLine, cLine, entryLines) =
        case dataLines of
          l1 :: l2 :: l3 :: l4 :: rest => (l1, l2, l3, l4, rest)
        | _ => E.fail (E.CodecError, "SDPA input truncated in header")
      val m =
        case tokenizeSdpaLine mLine of
          s :: _ => parseInt ("SDPA mDim", s)
        | [] => E.fail (E.CodecError, "SDPA missing mDim")
      val nBlocks =
        case tokenizeSdpaLine nbLine of
          s :: _ => parseInt ("SDPA nBLOCK", s)
        | [] => E.fail (E.CodecError, "SDPA missing nBLOCK")
      val () =
        if m < 0 orelse nBlocks <= 0 then E.fail (E.CodecError, "SDPA invalid mDim or nBLOCK")
        else if m > #maxCons lim then E.fail (E.LimitExceeded, "SDPA mDim exceeds maxCons")
        else if nBlocks > #maxCons lim then E.fail (E.LimitExceeded, "SDPA nBLOCK exceeds maxCons")
        else ()
      val bsToks = tokenizeSdpaLine bsLine
      val () =
        if List.length bsToks <> nBlocks then E.fail (E.CodecError, "SDPA bLOCKsTRUCT length mismatch")
        else ()
      val blockStruct = List.map (fn s =>
        let val d = parseInt ("SDPA bLOCKsTRUCT", s)
        in
          if d > 0 then
            (if d > #maxSdpDim lim then E.fail (E.LimitExceeded, "SDPA block dim exceeds maxSdpDim")
             else OptSdp.PsdBlock d)
          else if d < 0 then
            (if ~d > #maxVars lim then E.fail (E.LimitExceeded, "SDPA diag block dim exceeds maxVars")
             else OptSdp.DiagBlock (~d))
          else E.fail (E.CodecError, "SDPA block size cannot be zero")
        end) bsToks
      val specsVec = Vector.fromList blockStruct
      val cToks = tokenizeSdpaLine cLine
      val () =
        if List.length cToks <> m then E.fail (E.CodecError, "SDPA cost vector length does not equal mDim")
        else ()
      val bVec = RealVector.fromList (List.map (fn s => parseFiniteReal ("SDPA c", s)) cToks)

      (* Allocate accumulators for C (matno = 0) and A_i (matno = 1..m) *)
      fun allocBlock (OptSdp.PsdBlock d) = RealArray.array (d * d, 0.0)
        | allocBlock (OptSdp.DiagBlock d) = RealArray.array (d, 0.0)
      val cAccs = Vector.tabulate (nBlocks, fn k => allocBlock (Vector.sub (specsVec, k)))
      (* Sparse map of (conIdx, blkIdx) -> RealArray.array *)
      val aMap = Array.array (m, [] : (int * RealArray.array) list)
      fun getABlk (ci : int, bk : int) : RealArray.array =
        let
          fun find [] = NONE
            | find ((b0, arr) :: rest) = if b0 = bk then SOME arr else find rest
        in
          case find (Array.sub (aMap, ci)) of
            SOME arr => arr
          | NONE =>
              let val arr = allocBlock (Vector.sub (specsVec, bk))
              in Array.update (aMap, ci, (bk, arr) :: Array.sub (aMap, ci)); arr end
        end

      val entryCount = ref 0
      val () = List.app (fn ln =>
        let
          val toks = tokenizeSdpaLine ln
        in
          case toks of
            [] => ()
          | [sMat, sBlk, sI, sJ, sVal] =>
              let
                val () = entryCount := !entryCount + 1
                val () = if !entryCount > #maxNnz lim then E.fail (E.LimitExceeded, "SDPA entries exceed maxNnz") else ()
                val matNo = parseInt ("SDPA matno", sMat)
                val blkNo = parseInt ("SDPA blockno", sBlk) - 1
                val i = parseInt ("SDPA i", sI) - 1
                val j = parseInt ("SDPA j", sJ) - 1
                val v = parseFiniteReal ("SDPA value", sVal)
                val () =
                  if matNo < 0 orelse matNo > m orelse blkNo < 0 orelse blkNo >= nBlocks then
                    E.fail (E.CodecError, "SDPA matno/blockno out of bounds")
                  else ()
                val target = if matNo = 0 then Vector.sub (cAccs, blkNo) else getABlk (matNo - 1, blkNo)
              in
                case Vector.sub (specsVec, blkNo) of
                  OptSdp.PsdBlock d =>
                    if i < 0 orelse i >= d orelse j < 0 orelse j >= d then
                      E.fail (E.CodecError, "SDPA matrix entry index out of bounds")
                    else
                      (RealArray.update (target, i * d + j, RealArray.sub (target, i * d + j) + v);
                       if i <> j then RealArray.update (target, j * d + i, RealArray.sub (target, j * d + i) + v) else ())
                | OptSdp.DiagBlock d =>
                    if i <> j orelse i < 0 orelse i >= d then
                      E.fail (E.CodecError, "SDPA diagonal block requires i = j within range")
                    else
                      RealArray.update (target, i, RealArray.sub (target, i) + v)
              end
          | _ => E.fail (E.CodecError, "SDPA malformed entry line: " ^ ln)
        end) entryLines

      fun toBlockTensor (sp, arr) =
        case sp of
          OptSdp.PsdBlock d => Tensor.fromRealVector ([d, d], RealArray.vector arr)
        | OptSdp.DiagBlock d => Tensor.fromRealVector ([d], RealArray.vector arr)

      val cBlocks = List.tabulate (nBlocks, fn k => toBlockTensor (Vector.sub (specsVec, k), Vector.sub (cAccs, k)))
      val aBlocks =
        let
          fun collect (ci, acc) =
            if ci >= m then List.rev acc
            else
              let
                val acc' = List.foldl (fn ((bk, arr), a2) =>
                  (ci, bk, toBlockTensor (Vector.sub (specsVec, bk), arr)) :: a2) acc (Array.sub (aMap, ci))
              in collect (ci + 1, acc') end
        in collect (0, []) end
    in
      {blockStruct = blockStruct, b = bVec, cBlocks = cBlocks, aBlocks = aBlocks}
    end

  fun formatSdpa (prob : OptSdp.problem) : string =
    let
      val m = RealVector.length (#b prob)
      val specs = Vector.fromList (#blockStruct prob)
      val nBlocks = Vector.length specs
      val buf = CharBuf.new 256
      fun ln s = (CharBuf.pushString (buf, s); CharBuf.pushChar (buf, #"\n"))
      val () = ln "\" Generated by Rune OptCodec"
      val () = ln (Int.toString m)
      val () = ln (Int.toString nBlocks)
      val bsStr = String.concatWith " " (List.map (fn sp =>
        case sp of OptSdp.PsdBlock d => Int.toString d | OptSdp.DiagBlock d => "-" ^ Int.toString d)
        (#blockStruct prob))
      val () = ln bsStr
      val bStr = String.concatWith " " (List.tabulate (m, fn i => formatReal (RealVector.sub (#b prob, i))))
      val () = ln bStr
      fun emitBlock (matNo : int, bk : int, t : Tensor.f64) : unit =
        case Vector.sub (specs, bk) of
          OptSdp.PsdBlock d =>
            let
              val v = Tensor.toRealVector t
              fun loopI i =
                if i >= d then ()
                else
                  let
                    fun loopJ j =
                      if j >= d then ()
                      else
                        let val x = RealVector.sub (v, i * d + j)
                        in
                          if Real.abs x > 0.0 then
                            ln (Int.toString matNo ^ " " ^ Int.toString (bk + 1) ^ " "
                                ^ Int.toString (i + 1) ^ " " ^ Int.toString (j + 1) ^ " " ^ formatReal x)
                          else ();
                          loopJ (j + 1)
                        end
                  in loopJ i; loopI (i + 1) end
            in loopI 0 end
        | OptSdp.DiagBlock d =>
            let
              val v = Tensor.toRealVector t
              fun loopI i =
                if i >= d then ()
                else
                  let val x = RealVector.sub (v, i)
                  in
                    if Real.abs x > 0.0 then
                      ln (Int.toString matNo ^ " " ^ Int.toString (bk + 1) ^ " "
                          ^ Int.toString (i + 1) ^ " " ^ Int.toString (i + 1) ^ " " ^ formatReal x)
                    else ();
                    loopI (i + 1)
                  end
            in loopI 0 end
      val () = C.listAppi (fn (bk, t) => emitBlock (0, bk, t)) (#cBlocks prob)
      val () = List.app (fn (ci, bk, t) => emitBlock (ci + 1, bk, t)) (#aBlocks prob)
    in
      CharBuf.toString buf
    end

  fun parseSdpaModel (lim : L.t) (text : string) : M.t =
    let
      val prob = parseSdpa lim text
      val m = RealVector.length (#b prob)
      val specs = Vector.fromList (#blockStruct prob)
      val nBlocks = Vector.length specs
      val m0 = M.withLimits (lim, M.setSense (OptLp.Maximize, M.withName ("sdpa", M.empty ())))
      val m1 = M.addVars {count = m, names = NONE, lower = C.negInf, upper = C.inf, kind = M.Continuous} m0
      val m2 = M.setLinObj {coeffs = #b prob, offset = 0.0} m1
      (* Group A_{i,k} by block k, negate for LMI F0 + sum y_i (-A_{i,k}) >= 0 *)
      val byBlk = Array.array (nBlocks, [] : (int * Tensor.f64) list)
      val () = List.app (fn (ci, bk, t) =>
        Array.update (byBlk, bk, (ci, t) :: Array.sub (byBlk, bk))) (#aBlocks prob)
      fun addBlocks (bk, acc) =
        if bk >= nBlocks then acc
        else
          let
            val cBlk = List.nth (#cBlocks prob, bk)
            val aList = List.rev (Array.sub (byBlk, bk))
          in
            case Vector.sub (specs, bk) of
              OptSdp.PsdBlock d =>
                let
                  val fiNeg = List.map (fn (ci, t) =>
                    (ci, Tensor.fromRealVector ([d, d], RealVector.map (fn x => ~x) (Tensor.toRealVector t)))) aList
                in
                  addBlocks (bk + 1, M.addSdpCon {
                    name = "B" ^ Int.toString bk, dim = d, f0 = cBlk, fi = fiNeg, bij = []
                  } acc)
                end
            | OptSdp.DiagBlock d =>
                (* Diagonal block C_r - sum_i y_i A_{i,r} >= 0  <=>  sum_i A_{i,r} y_i <= C_r *)
                let
                  val cVec = Tensor.toRealVector cBlk
                  fun addDiagRows (r, a2) =
                    if r >= d then a2
                    else
                      let
                        val terms = List.foldl (fn ((ci, t), ts) =>
                          let val v = RealVector.sub (Tensor.toRealVector t, r)
                          in if Real.abs v > 0.0 then (ci, v) :: ts else ts end) [] aList
                      in
                        addDiagRows (r + 1, M.addLinCon {
                          name = "D" ^ Int.toString bk ^ "_" ^ Int.toString r,
                          coeffs = terms, lower = C.negInf, upper = RealVector.sub (cVec, r)
                        } a2)
                      end
                in
                  addBlocks (bk + 1, addDiagRows (0, acc))
                end
          end
    in
      addBlocks (0, m2)
    end

  fun formatSdpaModel (model : M.t) : string =
    let
      val v = M.inspect model
      val cls = M.classify model
      val () =
        if cls <> M.ClassSdp andalso cls <> M.ClassLp then
          E.fail (E.UnsupportedProblemClass, "formatSdpaModel supports only LMI-SDP or LP models")
        else ()
      val n = Vector.length (#varNames v)
      val isMax = (#sense v = OptLp.Maximize)
      val bVec = if isMax then #linObj v else RealVector.map (fn x => ~x) (#linObj v)
      val sdpCons = #sdpCons v
      val nSdp = Vector.length sdpCons
      val specs = List.tabulate (nSdp, fn k => OptSdp.PsdBlock (#dim (Vector.sub (sdpCons, k))))
      val cBlks = List.tabulate (nSdp, fn k => #f0 (Vector.sub (sdpCons, k)))
      val aBlks =
        let
          fun go (k, acc) =
            if k >= nSdp then acc
            else
              let
                val sc = Vector.sub (sdpCons, k)
                val d = #dim sc
                val acc' = List.foldl (fn ((varIdx, mat), a2) =>
                  (varIdx, k, Tensor.fromRealVector ([d, d], RealVector.map (fn x => ~x) (Tensor.toRealVector mat))) :: a2)
                  acc (#fi sc)
              in go (k + 1, acc') end
        in go (0, []) end
    in
      formatSdpa {blockStruct = specs, b = bVec, cBlocks = cBlks, aBlocks = aBlks}
    end

  (* ================================================================
     3. Compact Binary `OptModel.t` Snapshot Codec (`e04sb`)
     ================================================================ *)

  val binMagic : string = "ROPT\000\001"
  val binVersion : int = 1

  fun pushU32 (chunks : Word8Vector.vector list ref, k : int) : unit =
    let
      val w = Word.fromInt k
      val b0 = Word8.fromLargeWord (Word.toLargeWord (Word.andb (w, 0wxFF)))
      val b1 = Word8.fromLargeWord (Word.toLargeWord (Word.andb (Word.>> (w, 0w8), 0wxFF)))
      val b2 = Word8.fromLargeWord (Word.toLargeWord (Word.andb (Word.>> (w, 0w16), 0wxFF)))
      val b3 = Word8.fromLargeWord (Word.toLargeWord (Word.andb (Word.>> (w, 0w24), 0wxFF)))
    in
      chunks := Word8Vector.fromList [b0, b1, b2, b3] :: !chunks
    end

  fun pushByte (chunks : Word8Vector.vector list ref, b : int) : unit =
    chunks := Word8Vector.fromList [Word8.fromInt b] :: !chunks

  fun pushReal (chunks : Word8Vector.vector list ref, x : real) : unit =
    chunks := PackRealLittle.toBytes x :: !chunks

  fun pushStr (chunks : Word8Vector.vector list ref, s : string) : unit =
    (pushU32 (chunks, String.size s);
     chunks := Byte.stringToBytes s :: !chunks)

  fun pushSparse (chunks : Word8Vector.vector list ref, a : SparseMat.f64) : unit =
    let
      val (r, c) = SparseMat.shape a
      val trips = C.sparseToTriplets a
    in
      pushU32 (chunks, r);
      pushU32 (chunks, c);
      pushU32 (chunks, List.length trips);
      List.app (fn (i, j, v) => (pushU32 (chunks, i); pushU32 (chunks, j); pushReal (chunks, v))) trips
    end

  fun pushTensor2 (chunks : Word8Vector.vector list ref, d : int, t : Tensor.f64) : unit =
    let
      val v = Tensor.toRealVector t
      fun loop i = if i >= d * d then () else (pushReal (chunks, RealVector.sub (v, i)); loop (i + 1))
    in loop 0 end

  fun encodeBinary (model : M.t) : Word8Vector.vector =
    let
      val v = M.inspect model
      val () =
        if isSome (#nonlinObj v) orelse Vector.length (#nonlinCons v) > 0 then
          E.fail (E.CodecError, "cannot binary-encode model containing nonlinear SML closures")
        else ()
      val chunks = ref ([] : Word8Vector.vector list)
      val () = chunks := Byte.stringToBytes binMagic :: !chunks
      val () = pushU32 (chunks, binVersion)
      val () = pushStr (chunks, #name v)
      val () = pushByte (chunks, case #sense v of OptLp.Minimize => 0 | OptLp.Maximize => 1)
      val () = pushReal (chunks, #objOffset v)

      val n = Vector.length (#varNames v)
      val () = pushU32 (chunks, n)
      val () =
        let
          fun loop j =
            if j >= n then ()
            else
              (pushStr (chunks, Vector.sub (#varNames v, j));
               pushReal (chunks, RealVector.sub (#varLower v, j));
               pushReal (chunks, RealVector.sub (#varUpper v, j));
               pushByte (chunks, case Vector.sub (#varKinds v, j) of M.Continuous => 0 | M.Integer => 1 | M.Binary => 2);
               pushReal (chunks, RealVector.sub (#linObj v, j));
               loop (j + 1))
        in loop 0 end

      val () =
        case #quadObj v of
          NONE => pushByte (chunks, 0)
        | SOME q => (pushByte (chunks, 1); pushSparse (chunks, q))

      (* Linear constraints *)
      val () = pushU32 (chunks, Vector.length (#linCons v))
      val () = Vector.app (fn con =>
        (pushStr (chunks, #name con);
         pushReal (chunks, #lower con);
         pushReal (chunks, #upper con);
         pushU32 (chunks, List.length (#coeffs con));
         List.app (fn (j, cv) => (pushU32 (chunks, j); pushReal (chunks, cv))) (#coeffs con))) (#linCons v)

      (* Quadratic constraints *)
      val () = pushU32 (chunks, Vector.length (#quadCons v))
      val () = Vector.app (fn con =>
        (pushStr (chunks, #name con);
         pushReal (chunks, #lower con);
         pushReal (chunks, #upper con);
         pushSparse (chunks, #q con);
         pushU32 (chunks, List.length (#lin con));
         List.app (fn (j, cv) => (pushU32 (chunks, j); pushReal (chunks, cv))) (#lin con))) (#quadCons v)

      (* SOC constraints *)
      val () = pushU32 (chunks, Vector.length (#socCons v))
      val () = Vector.app (fn con =>
        (pushStr (chunks, #name con);
         pushByte (chunks, case #kind con of M.StandardSoc => 0 | M.RotatedSoc => 1);
         pushSparse (chunks, #a con);
         pushU32 (chunks, RealVector.length (#b con));
         RealVector.app (fn x => pushReal (chunks, x)) (#b con))) (#socCons v)

      (* SDP / BMI constraints *)
      val () = pushU32 (chunks, Vector.length (#sdpCons v))
      val () = Vector.app (fn con =>
        let val d = #dim con
        in
          pushStr (chunks, #name con);
          pushU32 (chunks, d);
          pushTensor2 (chunks, d, #f0 con);
          pushU32 (chunks, List.length (#fi con));
          List.app (fn (i, mat) => (pushU32 (chunks, i); pushTensor2 (chunks, d, mat))) (#fi con);
          pushU32 (chunks, List.length (#bij con));
          List.app (fn (i, j, mat) => (pushU32 (chunks, i); pushU32 (chunks, j); pushTensor2 (chunks, d, mat))) (#bij con)
        end) (#sdpCons v)

      (* Options *)
      val () = pushU32 (chunks, List.length (#options v))
      val () = List.app (fn (k, ov) =>
        (pushStr (chunks, k);
         case ov of
           M.OptInt i => (pushByte (chunks, 0); pushU32 (chunks, i))
         | M.OptReal r => (pushByte (chunks, 1); pushReal (chunks, r))
         | M.OptBool b => (pushByte (chunks, 2); pushByte (chunks, if b then 1 else 0))
         | M.OptString s => (pushByte (chunks, 3); pushStr (chunks, s)))) (#options v)
    in
      Word8Vector.concat (List.rev (!chunks))
    end

  fun decodeBinary (lim : L.t) (bytes : Word8Vector.vector) : M.t =
    let
      val () = L.validate lim
      val totalLen = Word8Vector.length bytes
      val () =
        if IntInf.> (IntInf.fromInt totalLen, #maxBytes lim) then
          E.fail (E.LimitExceeded, "binary snapshot exceeds maxBytes")
        else ()
      val pos = ref 0

      fun ensure (k : int) : unit =
        if k < 0 orelse !pos + k > totalLen then
          E.fail (E.CodecError, "truncated binary OptModel snapshot")
        else ()

      fun readByte () : int =
        (ensure 1;
         let val b = Word8.toInt (Word8Vector.sub (bytes, !pos))
         in pos := !pos + 1; b end)

      fun readU32 () : int =
        (ensure 4;
         let
           val p = !pos
           val b0 = Word8.toInt (Word8Vector.sub (bytes, p))
           val b1 = Word8.toInt (Word8Vector.sub (bytes, p + 1))
           val b2 = Word8.toInt (Word8Vector.sub (bytes, p + 2))
           val b3 = Word8.toInt (Word8Vector.sub (bytes, p + 3))
         in
           pos := p + 4;
           if b3 >= 128 then E.fail (E.CodecError, "negative or overflowing u32 in snapshot")
           else b0 + 256 * (b1 + 256 * (b2 + 256 * b3))
         end)

      fun readReal () : real =
        (ensure 8;
         let
           val p = !pos
           val slice = Word8Vector.tabulate (8, fn i => Word8Vector.sub (bytes, p + i))
           val r = PackRealLittle.fromBytes slice
         in
           pos := p + 8;
           if Real.isNan r then E.fail (E.NonFiniteInput, "NaN in binary snapshot")
           else r
         end)

      fun readStr () : string =
        let
          val len = readU32 ()
          val () = ensure len
          val p = !pos
          val v = Word8Vector.tabulate (len, fn i => Word8Vector.sub (bytes, p + i))
        in
          pos := p + len;
          Byte.bytesToString v
        end

      fun readSparse () : SparseMat.f64 =
        let
          val r = readU32 ()
          val c = readU32 ()
          val nnz = readU32 ()
          val () =
            if nnz > #maxNnz lim then E.fail (E.LimitExceeded, "snapshot sparse nnz exceeds maxNnz")
            else ()
          fun loop (k, acc) =
            if k >= nnz then List.rev acc
            else
              let val i = readU32 ()
                  val j = readU32 ()
                  val v = readReal ()
              in loop (k + 1, (i, j, v) :: acc) end
        in
          SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = c, entries = loop (0, [])}
        end

      fun readTensor2 (d : int) : Tensor.f64 =
        let
          val n = d * d
          val v = RealVector.tabulate (n, fn _ => readReal ())
        in
          Tensor.fromRealVector ([d, d], v)
        end

      (* Check magic & version *)
      val () = ensure (String.size binMagic)
      val gotMagic =
        Byte.bytesToString (Word8Vector.tabulate (String.size binMagic, fn i => Word8Vector.sub (bytes, i)))
      val () = pos := String.size binMagic
      val () =
        if gotMagic <> binMagic then E.fail (E.CodecError, "invalid binary OptModel magic header")
        else ()
      val ver = readU32 ()
      val () =
        if ver <> binVersion then E.fail (E.CodecError, "unsupported binary OptModel version " ^ Int.toString ver)
        else ()

      val name = readStr ()
      val sense =
        case readByte () of
          0 => OptLp.Minimize
        | 1 => OptLp.Maximize
        | _ => E.fail (E.CodecError, "invalid sense tag in binary snapshot")
      val offset = readReal ()
      val n = readU32 ()
      val () = if n > #maxVars lim then E.fail (E.LimitExceeded, "snapshot numVars exceeds maxVars") else ()

      val namesA = Array.array (n, "")
      val loA = RealArray.array (n, 0.0)
      val hiA = RealArray.array (n, 0.0)
      val kindA = Array.array (n, M.Continuous)
      val objA = RealArray.array (n, 0.0)
      val () =
        let
          fun loop j =
            if j >= n then ()
            else
              (Array.update (namesA, j, readStr ());
               RealArray.update (loA, j, readReal ());
               RealArray.update (hiA, j, readReal ());
               Array.update (kindA, j,
                 case readByte () of
                   0 => M.Continuous
                 | 1 => M.Integer
                 | 2 => M.Binary
                 | _ => E.fail (E.CodecError, "invalid var_kind tag"));
               RealArray.update (objA, j, readReal ());
               loop (j + 1))
        in loop 0 end

      val m0 = M.withLimits (lim, M.setSense (sense, M.withName (name, M.empty ())))
      val m1 = M.addVars {
        count = n,
        names = SOME (List.tabulate (n, fn j => Array.sub (namesA, j))),
        lower = C.negInf, upper = C.inf, kind = M.Continuous
      } m0
      val m2 = M.setAllBounds {lower = RealArray.vector loA, upper = RealArray.vector hiA} m1
      val m3 =
        let
          fun loop (j, acc) =
            if j >= n then acc
            else
              case Array.sub (kindA, j) of
                M.Continuous => loop (j + 1, acc)
              | k => loop (j + 1, M.setVarKind {idx = j, kind = k} acc)
        in loop (0, m2) end
      val m4 = M.setLinObj {coeffs = RealArray.vector objA, offset = offset} m3

      val m5 =
        case readByte () of
          0 => m4
        | 1 => M.setQuadObj (readSparse ()) m4
        | _ => E.fail (E.CodecError, "invalid quadObj flag")

      (* LinCons *)
      val nLin = readU32 ()
      val () = if nLin > #maxCons lim then E.fail (E.LimitExceeded, "snapshot linCons exceed maxCons") else ()
      val m6 =
        let
          fun loop (i, acc) =
            if i >= nLin then acc
            else
              let
                val cname = readStr ()
                val lo = readReal ()
                val hi = readReal ()
                val cnt = readU32 ()
                val () = if cnt > #maxNnz lim then E.fail (E.LimitExceeded, "linCon nnz exceeds maxNnz") else ()
                val cs = List.tabulate (cnt, fn _ => (readU32 (), readReal ()))
              in loop (i + 1, M.addLinCon {name = cname, coeffs = cs, lower = lo, upper = hi} acc) end
        in loop (0, m5) end

      (* QuadCons *)
      val nQuad = readU32 ()
      val () = if nQuad > #maxCons lim then E.fail (E.LimitExceeded, "snapshot quadCons exceed maxCons") else ()
      val m7 =
        let
          fun loop (i, acc) =
            if i >= nQuad then acc
            else
              let
                val cname = readStr ()
                val lo = readReal ()
                val hi = readReal ()
                val qM = readSparse ()
                val cnt = readU32 ()
                val lin = List.tabulate (cnt, fn _ => (readU32 (), readReal ()))
              in loop (i + 1, M.addQuadCon {name = cname, q = qM, lin = lin, lower = lo, upper = hi} acc) end
        in loop (0, m6) end

      (* SocCons *)
      val nSoc = readU32 ()
      val () = if nSoc > #maxCons lim then E.fail (E.LimitExceeded, "snapshot socCons exceed maxCons") else ()
      val m8 =
        let
          fun loop (i, acc) =
            if i >= nSoc then acc
            else
              let
                val cname = readStr ()
                val kind = case readByte () of 0 => M.StandardSoc | 1 => M.RotatedSoc | _ => E.fail (E.CodecError, "invalid soc_kind")
                val aM = readSparse ()
                val bLen = readU32 ()
                val bV = RealVector.tabulate (bLen, fn _ => readReal ())
              in loop (i + 1, M.addSocCon {name = cname, kind = kind, a = aM, b = bV} acc) end
        in loop (0, m7) end

      (* SdpCons *)
      val nSdp = readU32 ()
      val () = if nSdp > #maxCons lim then E.fail (E.LimitExceeded, "snapshot sdpCons exceed maxCons") else ()
      val m9 =
        let
          fun loop (i, acc) =
            if i >= nSdp then acc
            else
              let
                val cname = readStr ()
                val d = readU32 ()
                val () = if d <= 0 orelse d > #maxSdpDim lim then E.fail (E.LimitExceeded, "snapshot sdp dim exceeds maxSdpDim") else ()
                val f0 = readTensor2 d
                val nFi = readU32 ()
                val fi = List.tabulate (nFi, fn _ => (readU32 (), readTensor2 d))
                val nBij = readU32 ()
                val bij = List.tabulate (nBij, fn _ => (readU32 (), readU32 (), readTensor2 d))
              in loop (i + 1, M.addSdpCon {name = cname, dim = d, f0 = f0, fi = fi, bij = bij} acc) end
        in loop (0, m8) end

      (* Options *)
      val nOpt = readU32 ()
      val m10 =
        let
          fun loop (i, acc) =
            if i >= nOpt then acc
            else
              let
                val k = readStr ()
                val ov =
                  case readByte () of
                    0 => M.OptInt (readU32 ())
                  | 1 => M.OptReal (readReal ())
                  | 2 => M.OptBool (readByte () <> 0)
                  | 3 => M.OptString (readStr ())
                  | _ => E.fail (E.CodecError, "invalid option tag")
              in loop (i + 1, M.setOption (k, ov) acc) end
        in loop (0, m9) end

      val () =
        if !pos <> totalLen then E.fail (E.CodecError, "trailing bytes at end of binary snapshot")
        else ()
    in
      m10
    end
end
