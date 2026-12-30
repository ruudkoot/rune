(* Constant-memory streaming parsers and writers over `lib/io` and `lib/csv`
   for Matrix Market (.mtx), DIMACS (.gr, .max, .col), Pajek (.net), and
   CSV/TSV/EdgeList/AdjacencyList.

   Implements: GRAPH_STREAM_IO *)
structure GraphStreamIo :> GRAPH_STREAM_IO =
struct
  datatype mtx_format = MtxCoordinate | MtxArray
  datatype mtx_field = MtxReal | MtxInteger | MtxComplex | MtxPattern
  datatype mtx_symmetry = MtxGeneral | MtxSymmetric | MtxSkewSymmetric | MtxHermitian

  type mtx_header = {
    format : mtx_format,
    field : mtx_field,
    symmetry : mtx_symmetry,
    rows : int,
    cols : int,
    nnz : int
  }

  datatype dimacs_kind =
      DimacsShortestPath
    | DimacsMaxFlow
    | DimacsColoring

  type pajek_node = {
    pajekId : int,
    label : string option,
    coords : (real * real * real) option
  }

  type csv_options = {
    delim : char,
    hasHeader : bool,
    srcCol : int,
    dstCol : int,
    weightCol : int option,
    directed : bool
  }

  val defaultCsvOptions : csv_options = {
    delim = #",",
    hasHeader = true,
    srcCol = 0,
    dstCol = 1,
    weightCol = SOME 2,
    directed = true
  }

  val tsvEdgeOptions : csv_options = {
    delim = #"\t",
    hasHeader = true,
    srcCol = 0,
    dstCol = 1,
    weightCol = SOME 2,
    directed = true
  }

  fun failSyn (fmt, msg) = GraphIoError.fail (GraphIoError.SyntaxError, fmt, msg)
  fun failVal (fmt, msg) = GraphIoError.fail (GraphIoError.ValidationError, fmt, msg)

  (* ---- Constant-Memory Bounded Line Reader ---- *)

  type line_reader = {
    fmt : string,
    src : ByteSource.source,
    offset : IntInf.int ref,
    size : IntInf.int,
    buf : Word8Vector.vector ref,
    bufPos : int ref,
    peek : char option ref,
    maxLine : int
  }

  fun mkLineReader (fmt : string, lim : GraphIoLimits.limits, src : ByteSource.source) : line_reader =
    let
      val () = GraphIoLimits.validate lim
      val maxLine = Int.max (4096, Int.min (#maxXmlBytes lim, 16777216))
    in
      {
        fmt = fmt,
        src = src,
        offset = ref (IntInf.fromInt 0),
        size = ByteSource.size src,
        buf = ref (Word8Vector.fromList []),
        bufPos = ref 0,
        peek = ref NONE,
        maxLine = maxLine
      }
    end

  fun readByteRaw (lr : line_reader) : char option =
    let
      val bv = !(#buf lr)
      val p = !(#bufPos lr)
    in
      if p < Word8Vector.length bv then
        (#bufPos lr := p + 1;
         SOME (Char.chr (Word8.toInt (Word8Vector.sub (bv, p)))))
      else if !(#offset lr) >= #size lr then NONE
      else
        let
          val chunk = ByteSource.readAt (#src lr, !(#offset lr), 65536)
          val n = Word8Vector.length chunk
        in
          if n = 0 then NONE
          else
            (#offset lr := !(#offset lr) + IntInf.fromInt n;
             #buf lr := chunk;
             #bufPos lr := 1;
             SOME (Char.chr (Word8.toInt (Word8Vector.sub (chunk, 0)))))
        end
    end

  fun readByte (lr : line_reader) : char option =
    case !(#peek lr) of
      SOME c => (#peek lr := NONE; SOME c)
    | NONE => readByteRaw lr

  fun readLine (lr : line_reader) : string option =
    let
      val cbuf = CharBuf.newBounded {initial = 128, maxLen = #maxLine lr}
      fun loop hasAny =
        case readByte lr of
          NONE => if hasAny then SOME (CharBuf.toString cbuf) else NONE
        | SOME #"\n" => SOME (CharBuf.toString cbuf)
        | SOME #"\r" =>
            (case readByteRaw lr of
               NONE => SOME (CharBuf.toString cbuf)
             | SOME #"\n" => SOME (CharBuf.toString cbuf)
             | SOME nextC => (#peek lr := SOME nextC; SOME (CharBuf.toString cbuf)))
        | SOME c =>
            (CharBuf.pushChar (cbuf, c)
             handle CharBuf.CapacityExceeded =>
               GraphIoError.fail (GraphIoError.LimitExceeded, #fmt lr,
                 "line length exceeds cap " ^ Int.toString (#maxLine lr));
             loop true)
    in
      loop false
    end

  fun trimWS (s : string) : string =
    let
      val n = size s
      fun isWS c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i >= n orelse not (isWS (String.sub (s, i))) then i else lo (i + 1)
      fun hi i = if i <= 0 orelse not (isWS (String.sub (s, i - 1))) then i else hi (i - 1)
      val a = lo 0
      val b = hi n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun splitWS (s : string) : string list =
    String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") s

  fun lowerStr s = String.map Char.toLower s

  fun isNonFiniteKeyword (s : string) : bool =
    let val l = lowerStr s
    in
      l = "nan" orelse l = "+nan" orelse l = "-nan"
      orelse l = "inf" orelse l = "+inf" orelse l = "-inf"
      orelse l = "infinity" orelse l = "+infinity" orelse l = "-infinity"
    end

  fun isStrictIntLexeme (s : string) : bool =
    let
      val n = size s
    in
      if n = 0 orelse n > 1024 then false
      else
        let
          val c0 = String.sub (s, 0)
          val i0 = if c0 = #"+" orelse c0 = #"-" then 1 else 0
          fun allDigits i =
            if i >= n then true
            else Char.isDigit (String.sub (s, i)) andalso allDigits (i + 1)
        in
          i0 < n andalso allDigits i0
        end
    end

  fun isStrictRealLexeme (s : string) : bool =
    let
      val n = size s
    in
      if n = 0 orelse n > 1024 then false
      else
        let
          val c0 = String.sub (s, 0)
          val i0 = if c0 = #"+" orelse c0 = #"-" then 1 else 0
          fun skipDigits i =
            if i < n andalso Char.isDigit (String.sub (s, i)) then skipDigits (i + 1) else i
          val i1 = skipDigits i0
          val hasIntDigits = i1 > i0
          val (i2, hasFracDigits) =
            if i1 < n andalso String.sub (s, i1) = #"." then
              let val j = skipDigits (i1 + 1)
              in (j, j > i1 + 1) end
            else (i1, false)
        in
          if not (hasIntDigits orelse hasFracDigits) then false
          else if i2 = n then true
          else
            let val ce = String.sub (s, i2)
            in
              if ce = #"e" orelse ce = #"E" then
                let
                  val e0 = i2 + 1
                  val e1 =
                    if e0 < n andalso (String.sub (s, e0) = #"+" orelse String.sub (s, e0) = #"-") then e0 + 1
                    else e0
                  val e2 = skipDigits e1
                in
                  e2 > e1 andalso e2 = n
                end
              else false
            end
        end
    end

  fun normRealForSml (s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new (n + 2)
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            (if c = #"-" then CharBuf.pushChar (buf, #"~")
             else if c = #"+" then ()
             else CharBuf.pushChar (buf, c));
            loop (i + 1)
          end
    in
      loop 0;
      CharBuf.toString buf
    end

  fun parseRealStr (fmt : string, s : string) : real =
    if isNonFiniteKeyword s then failVal (fmt, "non-finite number: " ^ s)
    else if not (isStrictRealLexeme s) then failSyn (fmt, "invalid number: " ^ s)
    else
      case Real.fromString (normRealForSml s) of
        SOME x => if Real.isFinite x then x else failVal (fmt, "non-finite number: " ^ s)
      | NONE => failSyn (fmt, "invalid number: " ^ s)

  fun tryParseReal (fmt : string, s : string) : real option =
    if isNonFiniteKeyword s then failVal (fmt, "non-finite number: " ^ s)
    else if isStrictRealLexeme s then SOME (parseRealStr (fmt, s))
    else if size s > 0 andalso
            let val c0 = String.sub (s, 0)
            in Char.isDigit c0 orelse c0 = #"-" orelse c0 = #"+" orelse c0 = #"." end then
      failSyn (fmt, "invalid number: " ^ s)
    else NONE

  fun parseIntInfStr (fmt : string, s : string) : IntInf.int =
    if not (isStrictIntLexeme s) then failSyn (fmt, "invalid integer: " ^ s)
    else
      let
        val clean =
          if String.sub (s, 0) = #"+" then String.extract (s, 1, NONE)
          else if String.sub (s, 0) = #"-" then "~" ^ String.extract (s, 1, NONE)
          else s
      in
        case IntInf.fromString clean of
          SOME v => v
        | NONE => failSyn (fmt, "invalid integer: " ^ s)
      end

  fun parseBoundedIndex (fmt : string, s : string, lo : int, hi : int, what : string) : int =
    let
      val v = parseIntInfStr (fmt, s)
    in
      if v < IntInf.fromInt lo orelse v > IntInf.fromInt hi then
        failVal (fmt, what ^ " " ^ s ^ " out of bounds " ^ Int.toString lo ^ ".." ^ Int.toString hi)
      else IntInf.toInt v
    end

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then failVal ("GraphStreamIo", "cannot write non-finite real value")
    else if Real.== (x, 0.0) then "0.0"
    else String.translate (fn #"~" => "-" | c => String.str c) (Real.toString x)

  fun fmtIntInf (v : IntInf.int) : string =
    if v < IntInf.fromInt 0 then "-" ^ IntInf.toString (IntInf.~ v)
    else IntInf.toString v

  (* ---- Matrix Market (.mtx) ---- *)

  fun parseMtxBanner (line : string) : mtx_format * mtx_field * mtx_symmetry =
    case splitWS line of
      [b0, obj, fmtStr, fldStr, symStr] =>
        let
          val () =
            if b0 = "%%MatrixMarket" then ()
            else failSyn ("MatrixMarket", "expected %%MatrixMarket header")
          val () =
            if lowerStr obj = "matrix" then ()
            else failSyn ("MatrixMarket", "expected 'matrix' object, got " ^ obj)
          val fmt =
            case lowerStr fmtStr of
              "coordinate" => MtxCoordinate
            | "array" => MtxArray
            | s => failSyn ("MatrixMarket", "unknown format: " ^ s)
          val fld =
            case lowerStr fldStr of
              "real" => MtxReal
            | "integer" => MtxInteger
            | "complex" => MtxComplex
            | "pattern" => MtxPattern
            | s => failSyn ("MatrixMarket", "unknown field: " ^ s)
          val sym =
            case lowerStr symStr of
              "general" => MtxGeneral
            | "symmetric" => MtxSymmetric
            | "skew-symmetric" => MtxSkewSymmetric
            | "hermitian" => MtxHermitian
            | s => failSyn ("MatrixMarket", "unknown symmetry: " ^ s)
        in
          (fmt, fld, sym)
        end
    | _ => failSyn ("MatrixMarket", "malformed %%MatrixMarket banner")

  fun foldMatrixMarket (lim : GraphIoLimits.limits) (src : ByteSource.source)
                       (onHeader : mtx_header -> 'a)
                       (onEntry : int * int * real * 'a -> 'a) : 'a =
    let
      val lr = mkLineReader ("MatrixMarket", lim, src)
      val bannerLine =
        case readLine lr of
          SOME l => trimWS l
        | NONE => failSyn ("MatrixMarket", "empty Matrix Market input")
      val (fmt, fld, sym) = parseMtxBanner bannerLine

      fun nextNonComment () =
        case readLine lr of
          NONE => NONE
        | SOME l =>
            let val t = trimWS l
            in
              if size t = 0 orelse String.sub (t, 0) = #"%" then nextNonComment ()
              else SOME t
            end

      val dimLine =
        case nextNonComment () of
          SOME l => l
        | NONE => failSyn ("MatrixMarket", "missing dimension line")

      val (rows, cols, nnz) =
        case (fmt, splitWS dimLine) of
          (MtxCoordinate, [rs, cs, zs]) =>
            let
              val rInf = parseIntInfStr ("MatrixMarket", rs)
              val cInf = parseIntInfStr ("MatrixMarket", cs)
              val zInf = parseIntInfStr ("MatrixMarket", zs)
              val () = GraphIoLimits.checkNodesInf (lim, rInf)
              val () = GraphIoLimits.checkNodesInf (lim, cInf)
              val () =
                case sym of
                  MtxGeneral => ()
                | _ =>
                    if rInf <> cInf then
                      failVal ("MatrixMarket", "symmetric/skew-symmetric/hermitian matrix must be square")
                    else ()
              val () = GraphIoLimits.checkEdgesInf (lim, zInf)
            in
              (IntInf.toInt rInf, IntInf.toInt cInf, IntInf.toInt zInf)
            end
        | (MtxArray, [rs, cs]) =>
            let
              val () =
                case fld of
                  MtxPattern => failVal ("MatrixMarket", "array format does not support pattern field")
                | _ => ()
              val rInf = parseIntInfStr ("MatrixMarket", rs)
              val cInf = parseIntInfStr ("MatrixMarket", cs)
              val () = GraphIoLimits.checkNodesInf (lim, rInf)
              val () = GraphIoLimits.checkNodesInf (lim, cInf)
              val () =
                case sym of
                  MtxGeneral => ()
                | _ =>
                    if rInf <> cInf then
                      failVal ("MatrixMarket", "symmetric/skew-symmetric/hermitian array matrix must be square")
                    else ()
              val totalInf =
                case sym of
                  MtxGeneral => rInf * cInf
                | MtxSymmetric => (rInf * (rInf + IntInf.fromInt 1)) div IntInf.fromInt 2
                | MtxHermitian => (rInf * (rInf + IntInf.fromInt 1)) div IntInf.fromInt 2
                | MtxSkewSymmetric =>
                    if rInf <= IntInf.fromInt 1 then IntInf.fromInt 0
                    else (rInf * (rInf - IntInf.fromInt 1)) div IntInf.fromInt 2
              val () = GraphIoLimits.checkEdgesInf (lim, totalInf)
            in
              (IntInf.toInt rInf, IntInf.toInt cInf, IntInf.toInt totalInf)
            end
        | _ => failSyn ("MatrixMarket", "malformed dimension line: " ^ dimLine)

      val hdr : mtx_header = {
        format = fmt, field = fld, symmetry = sym,
        rows = rows, cols = cols, nnz = nnz
      }
      val acc0 = onHeader hdr

      fun parseIntAsReal (s : string) : real =
        let
          val v = parseIntInfStr ("MatrixMarket", s)
          val r = Real.fromLargeInt v
        in
          if Real.isFinite r then r else failVal ("MatrixMarket", "integer overflows finite real: " ^ s)
        end

      fun parseCoordEntry (line : string) : int * int * real =
        let
          val toks = splitWS line
        in
          case (fld, toks) of
            (MtxPattern, [is, js]) =>
              let
                val i = parseBoundedIndex ("MatrixMarket", is, 1, rows, "row index") - 1
                val j = parseBoundedIndex ("MatrixMarket", js, 1, cols, "column index") - 1
              in
                (i, j, 1.0)
              end
          | (MtxInteger, [is, js, ws]) =>
              let
                val i = parseBoundedIndex ("MatrixMarket", is, 1, rows, "row index") - 1
                val j = parseBoundedIndex ("MatrixMarket", js, 1, cols, "column index") - 1
                val w = parseIntAsReal ws
              in
                (i, j, w)
              end
          | (MtxReal, [is, js, ws]) =>
              let
                val i = parseBoundedIndex ("MatrixMarket", is, 1, rows, "row index") - 1
                val j = parseBoundedIndex ("MatrixMarket", js, 1, cols, "column index") - 1
                val w = parseRealStr ("MatrixMarket", ws)
              in
                (i, j, w)
              end
          | (MtxComplex, [is, js, ws, ims]) =>
              let
                val i = parseBoundedIndex ("MatrixMarket", is, 1, rows, "row index") - 1
                val j = parseBoundedIndex ("MatrixMarket", js, 1, cols, "column index") - 1
                val w = parseRealStr ("MatrixMarket", ws)
                val _ = parseRealStr ("MatrixMarket", ims)
              in
                (i, j, w)
              end
          | _ => failSyn ("MatrixMarket", "malformed coordinate entry: " ^ line)
        end

      fun loopCoord (count, acc) =
        case nextNonComment () of
          NONE =>
            if count <> nnz then
              failSyn ("MatrixMarket", "expected " ^ Int.toString nnz ^ " entries, got " ^ Int.toString count)
            else acc
        | SOME line =>
            if count >= nnz then
              failSyn ("MatrixMarket", "more entries than declared nnz=" ^ Int.toString nnz)
            else
              let val (i, j, w) = parseCoordEntry line
              in loopCoord (count + 1, onEntry (i, j, w, acc)) end

      val (initI, initJ) =
        case sym of
          MtxSkewSymmetric => (1, 0)
        | _ => (0, 0)

      fun nextArrayPos (i : int, j : int) : int * int =
        if i + 1 < rows then (i + 1, j)
        else
          case sym of
            MtxGeneral => (0, j + 1)
          | MtxSymmetric => (j + 1, j + 1)
          | MtxHermitian => (j + 1, j + 1)
          | MtxSkewSymmetric => (j + 2, j + 1)

      fun parseArrayVal (line : string) : real =
        case (fld, splitWS line) of
          (MtxReal, [ws]) => parseRealStr ("MatrixMarket", ws)
        | (MtxInteger, [ws]) => parseIntAsReal ws
        | (MtxComplex, [ws, ims]) =>
            let
              val re = parseRealStr ("MatrixMarket", ws)
              val _ = parseRealStr ("MatrixMarket", ims)
            in re end
        | _ => failSyn ("MatrixMarket", "malformed array entry: " ^ line)

      fun loopArray (idx, i, j, acc) =
        case nextNonComment () of
          NONE =>
            if idx <> nnz then
              failSyn ("MatrixMarket", "truncated array entries")
            else acc
        | SOME line =>
            if idx >= nnz then
              failSyn ("MatrixMarket", "excess array entries")
            else
              let
                val w = parseArrayVal line
                val (ni, nj) = nextArrayPos (i, j)
              in
                loopArray (idx + 1, ni, nj, onEntry (i, j, w, acc))
              end
    in
      case fmt of
        MtxCoordinate => loopCoord (0, acc0)
      | MtxArray => loopArray (0, initI, initJ, acc0)
    end

  fun readMatrixMarketWith (lim : GraphIoLimits.limits) (src : ByteSource.source) =
    let
      val hdrRef = ref (NONE : mtx_header option)
      val gLim = GraphIoLimits.toGraphLimits lim
      val bRef = ref (GraphBuilder.newWithLimits gLim GraphCsr.Directed)
      val edgeAdded = ref 0
      fun onHdr (h : mtx_header) =
        let
          val n = Int.max (#rows h, #cols h)
          val dir =
            case #symmetry h of
              MtxSymmetric => GraphCsr.Undirected
            | MtxHermitian => GraphCsr.Undirected
            | _ => GraphCsr.Directed
          val b = GraphBuilder.newWithLimits gLim dir
          fun addNs i = if i >= n then () else (ignore (GraphBuilder.addNode (b, ())); addNs (i + 1))
        in
          hdrRef := SOME h;
          bRef := b;
          addNs 0
        end
      fun onEnt (i, j, w, ()) =
        let
          val b = !bRef
          fun addE (u, v, wt) =
            (edgeAdded := !edgeAdded + 1;
             GraphIoLimits.checkEdges (lim, !edgeAdded);
             ignore (GraphBuilder.addEdge (b, {src = u, dst = v, data = wt})))
        in
          case hdrRef of
            ref (SOME h) =>
              (case #symmetry h of
                 MtxSkewSymmetric =>
                   (addE (i, j, w);
                    if i <> j then addE (j, i, ~w) else ())
               | _ => addE (i, j, w))
          | ref NONE => addE (i, j, w)
        end
      val () = foldMatrixMarket lim src onHdr onEnt
    in
      case !hdrRef of
        SOME h => {header = h, graph = GraphBuilder.freeze (!bRef)}
      | NONE => failSyn ("MatrixMarket", "missing header")
    end

  fun readMatrixMarket src = readMatrixMarketWith GraphIoLimits.defaultLimits src

  fun writeMatrixMarket (sink : ByteSink.sink, hdr : mtx_header, g : ('n, real) Graph.t) =
    let
      val fldStr =
        case #field hdr of
          MtxReal => "real"
        | MtxInteger => "integer"
        | MtxComplex => "complex"
        | MtxPattern => "pattern"
      val symStr =
        case #symmetry hdr of
          MtxGeneral => "general"
        | MtxSymmetric => "symmetric"
        | MtxSkewSymmetric => "skew-symmetric"
        | MtxHermitian => "hermitian"
      val n = Graph.nodeCount g
      val m = Graph.edgeCount g
      val r = if #rows hdr > 0 then #rows hdr else n
      val c = if #cols hdr > 0 then #cols hdr else n
      val () = ByteSink.writeString (sink, "%%MatrixMarket matrix coordinate " ^ fldStr ^ " " ^ symStr ^ "\n")
      val () = ByteSink.writeString (sink, Int.toString r ^ " " ^ Int.toString c ^ " " ^ Int.toString m ^ "\n")
      val () =
        Graph.foldEdges (fn (_, info, ()) =>
          let
            val (ri, ci) =
              case #symmetry hdr of
                MtxSymmetric => (Int.max (#src info, #dst info), Int.min (#src info, #dst info))
              | MtxHermitian => (Int.max (#src info, #dst info), Int.min (#src info, #dst info))
              | _ => (#src info, #dst info)
            val u = Int.toString (ri + 1)
            val v = Int.toString (ci + 1)
            val line =
              case #field hdr of
                MtxPattern => u ^ " " ^ v ^ "\n"
              | MtxInteger =>
                  if Real.isFinite (#data info) then
                    u ^ " " ^ v ^ " " ^ fmtIntInf (Real.toLargeInt IEEEReal.TO_NEAREST (#data info)) ^ "\n"
                  else failVal ("MatrixMarket", "cannot write non-finite integer weight")
              | MtxComplex => u ^ " " ^ v ^ " " ^ fmtReal (#data info) ^ " 0.0\n"
              | MtxReal => u ^ " " ^ v ^ " " ^ fmtReal (#data info) ^ "\n"
          in
            ByteSink.writeString (sink, line)
          end) () g
    in
      ByteSink.flush sink
    end

  (* ---- DIMACS (.gr, .max, .col) ---- *)

  fun foldDimacs (lim : GraphIoLimits.limits) (src : ByteSource.source)
                 (onProblem : dimacs_kind * int * int -> 'a)
                 (onNodeRole : int * string * 'a -> 'a)
                 (onArc : int * int * real * 'a -> 'a) : 'a =
    let
      val lr = mkLineReader ("DIMACS", lim, src)
      fun nextNonComment () =
        case readLine lr of
          NONE => NONE
        | SOME l =>
            let val t = trimWS l
            in
              if size t = 0 orelse String.sub (t, 0) = #"c" then nextNonComment ()
              else SOME t
            end
      val pLine =
        case nextNonComment () of
          SOME l => l
        | NONE => failSyn ("DIMACS", "missing problem line 'p <fmt> <n> <m>'")
      val (kind, n, m) =
        case splitWS pLine of
          ["p", fmtTok, nStr, mStr] =>
            let
              val k =
                if fmtTok = "sp" then DimacsShortestPath
                else if fmtTok = "max" then DimacsMaxFlow
                else if fmtTok = "edge" orelse fmtTok = "col" then DimacsColoring
                else failSyn ("DIMACS", "unknown problem format: " ^ fmtTok)
              val nInf = parseIntInfStr ("DIMACS", nStr)
              val mInf = parseIntInfStr ("DIMACS", mStr)
              val () = GraphIoLimits.checkNodesInf (lim, nInf)
              val () = GraphIoLimits.checkEdgesInf (lim, mInf)
            in
              (k, IntInf.toInt nInf, IntInf.toInt mInf)
            end
        | _ => failSyn ("DIMACS", "malformed problem line: " ^ pLine)

      val acc0 = onProblem (kind, n, m)
      val edgeSeen = ref 0

      fun parseNodeIdx (s : string) : int =
        parseBoundedIndex ("DIMACS", s, 1, n, "vertex id") - 1

      fun loop acc =
        case nextNonComment () of
          NONE => acc
        | SOME line =>
            (case splitWS line of
               ["n", uStr, role] =>
                 let val u = parseNodeIdx uStr
                 in loop (onNodeRole (u, role, acc)) end
             | ["a", uStr, vStr, wStr] =>
                 let
                   val () = (edgeSeen := !edgeSeen + 1; GraphIoLimits.checkEdges (lim, !edgeSeen))
                   val u = parseNodeIdx uStr
                   val v = parseNodeIdx vStr
                   val w = parseRealStr ("DIMACS", wStr)
                 in
                   loop (onArc (u, v, w, acc))
                 end
             | ["e", uStr, vStr] =>
                 let
                   val () = (edgeSeen := !edgeSeen + 1; GraphIoLimits.checkEdges (lim, !edgeSeen))
                   val u = parseNodeIdx uStr
                   val v = parseNodeIdx vStr
                 in
                   loop (onArc (u, v, 1.0, acc))
                 end
             | ["e", uStr, vStr, wStr] =>
                 let
                   val () = (edgeSeen := !edgeSeen + 1; GraphIoLimits.checkEdges (lim, !edgeSeen))
                   val u = parseNodeIdx uStr
                   val v = parseNodeIdx vStr
                   val w = parseRealStr ("DIMACS", wStr)
                 in
                   loop (onArc (u, v, w, acc))
                 end
             | _ => failSyn ("DIMACS", "unrecognized line: " ^ line))
    in
      loop acc0
    end

  fun readDimacsWith (lim : GraphIoLimits.limits) (src : ByteSource.source) =
    let
      val kindRef = ref DimacsShortestPath
      val srcRef = ref (NONE : int option)
      val sinkRef = ref (NONE : int option)
      val gLim = GraphIoLimits.toGraphLimits lim
      val bRef = ref (GraphBuilder.newWithLimits gLim GraphCsr.Directed)
      fun onProb (k, n, _) =
        let
          val dir = case k of DimacsColoring => GraphCsr.Undirected | _ => GraphCsr.Directed
          val b = GraphBuilder.newWithLimits gLim dir
          fun addNs i = if i >= n then () else (ignore (GraphBuilder.addNode (b, ())); addNs (i + 1))
        in
          kindRef := k;
          bRef := b;
          addNs 0
        end
      fun onRole (u, role, ()) =
        if role = "s" then srcRef := SOME u
        else if role = "t" then sinkRef := SOME u
        else ()
      fun onArc (u, v, w, ()) =
        ignore (GraphBuilder.addEdge (!bRef, {src = u, dst = v, data = w}))
      val () = foldDimacs lim src onProb onRole onArc
    in
      {
        kind = !kindRef,
        graph = GraphBuilder.freeze (!bRef),
        sourceNode = !srcRef,
        sinkNode = !sinkRef
      }
    end

  fun readDimacs src = readDimacsWith GraphIoLimits.defaultLimits src

  fun writeDimacs (sink : ByteSink.sink, kind : dimacs_kind, {sourceNode, sinkNode, graph}) =
    let
      val n = Graph.nodeCount graph
      val m = Graph.edgeCount graph
      val pTok =
        case kind of
          DimacsShortestPath => "sp"
        | DimacsMaxFlow => "max"
        | DimacsColoring => "edge"
      val () = ByteSink.writeString (sink, "p " ^ pTok ^ " " ^ Int.toString n ^ " " ^ Int.toString m ^ "\n")
      val () =
        case sourceNode of
          SOME s =>
            if s < 0 orelse s >= n then
              failVal ("DIMACS", "source node " ^ Int.toString s ^ " out of bounds")
            else ByteSink.writeString (sink, "n " ^ Int.toString (s + 1) ^ " s\n")
        | NONE => ()
      val () =
        case sinkNode of
          SOME t =>
            if t < 0 orelse t >= n then
              failVal ("DIMACS", "sink node " ^ Int.toString t ^ " out of bounds")
            else ByteSink.writeString (sink, "n " ^ Int.toString (t + 1) ^ " t\n")
        | NONE => ()
      val () =
        Graph.foldEdges (fn (_, info, ()) =>
          let
            val u = Int.toString (#src info + 1)
            val v = Int.toString (#dst info + 1)
            val line =
              case kind of
                DimacsColoring => "e " ^ u ^ " " ^ v ^ "\n"
              | _ => "a " ^ u ^ " " ^ v ^ " " ^ fmtReal (#data info) ^ "\n"
          in
            ByteSink.writeString (sink, line)
          end) () graph
    in
      ByteSink.flush sink
    end

  (* ---- Pajek (.net) ---- *)

  datatype pajek_section = PSecNone | PSecVertices | PSecArcs | PSecEdges | PSecMatrix

  fun escapePajekLabel (s : string) : string =
    let
      val buf = CharBuf.new (size s + 4)
      val () = CharBuf.pushChar (buf, #"\"")
      fun loop i =
        if i >= size s then ()
        else
          let val c = String.sub (s, i)
          in
            (case c of
               #"\"" => CharBuf.pushString (buf, "\\\"")
             | #"\\" => CharBuf.pushString (buf, "\\\\")
             | #"\n" => CharBuf.pushString (buf, "\\n")
             | #"\r" => CharBuf.pushString (buf, "\\r")
             | #"\t" => CharBuf.pushString (buf, "\\t")
             | _ => CharBuf.pushChar (buf, c));
            loop (i + 1)
          end
    in
      loop 0;
      CharBuf.pushChar (buf, #"\"");
      CharBuf.toString buf
    end

  fun tokenizePajekLine (s : string) : string list =
    let
      val n = size s
      fun skipWS i =
        if i < n andalso (String.sub (s, i) = #" " orelse String.sub (s, i) = #"\t") then skipWS (i + 1)
        else i
      fun loop (i, acc) =
        let val i0 = skipWS i
        in
          if i0 >= n then List.rev acc
          else if String.sub (s, i0) = #"\"" then
            let
              val buf = CharBuf.new 16
              fun scanQ j =
                if j >= n then failSyn ("Pajek", "unterminated quoted label")
                else
                  let val c = String.sub (s, j)
                  in
                    if c = #"\"" then (j + 1, CharBuf.toString buf)
                    else if c = #"\\" then
                      if j + 1 >= n then failSyn ("Pajek", "unterminated escape in quoted label")
                      else
                        let
                          val esc = String.sub (s, j + 1)
                          val dec =
                            case esc of
                              #"n" => #"\n"
                            | #"r" => #"\r"
                            | #"t" => #"\t"
                            | #"\"" => #"\""
                            | #"\\" => #"\\"
                            | _ => esc
                        in
                          CharBuf.pushChar (buf, dec);
                          scanQ (j + 2)
                        end
                    else (CharBuf.pushChar (buf, c); scanQ (j + 1))
                  end
              val (j1, tok) = scanQ (i0 + 1)
            in
              loop (j1, tok :: acc)
            end
          else
            let
              fun scanW j =
                if j < n andalso String.sub (s, j) <> #" " andalso String.sub (s, j) <> #"\t" then scanW (j + 1)
                else j
              val j1 = scanW i0
            in
              loop (j1, String.substring (s, i0, j1 - i0) :: acc)
            end
        end
    in
      loop (0, [])
    end

  fun foldPajek (lim : GraphIoLimits.limits) (src : ByteSource.source)
                onVerts onNode onEdge init =
    let
      val lr = mkLineReader ("Pajek", lim, src)
      val secRef = ref PSecNone
      val seenVerts = ref false
      val nRef = ref 0
      val edgeSeen = ref 0
      val matRow = ref 0

      fun parseIdx1 (s : string) : int =
        parseBoundedIndex ("Pajek", s, 1, !nRef, "vertex index")

      fun parseIdx0 (s : string) : int = parseIdx1 s - 1

      fun loop acc =
        case readLine lr of
          NONE => acc
        | SOME raw =>
            let val t = trimWS raw
            in
              if size t = 0 orelse String.sub (t, 0) = #"%" then loop acc
              else if String.sub (t, 0) = #"*" then
                let
                  val ws = splitWS t
                  val head = lowerStr (hd ws)
                in
                  if head = "*vertices" then
                    if !seenVerts then failSyn ("Pajek", "duplicate *Vertices section")
                    else
                      (case ws of
                         [_, nStr] =>
                           let
                             val nInf = parseIntInfStr ("Pajek", nStr)
                             val () = GraphIoLimits.checkNodesInf (lim, nInf)
                             val n = IntInf.toInt nInf
                           in
                             seenVerts := true;
                             secRef := PSecVertices;
                             nRef := n;
                             loop (onVerts (n, acc))
                           end
                       | _ => failSyn ("Pajek", "malformed *Vertices line: " ^ t))
                  else if head = "*arcs" then (secRef := PSecArcs; loop acc)
                  else if head = "*edges" then (secRef := PSecEdges; loop acc)
                  else if head = "*matrix" then (secRef := PSecMatrix; matRow := 0; loop acc)
                  else (secRef := PSecNone; loop acc)
                end
              else
                case !secRef of
                  PSecVertices =>
                    let val toks = tokenizePajekLine t
                    in
                      case toks of
                        idStr :: rest =>
                          let
                            val pid = parseIdx1 idStr
                            val (lblOpt, coordsOpt) =
                              case rest of
                                [] => (NONE, NONE)
                              | lbl :: more =>
                                  let
                                    val crd =
                                      case more of
                                        [] => NONE
                                      | xs :: r1 =>
                                          (case tryParseReal ("Pajek", xs) of
                                             NONE => NONE
                                           | SOME x =>
                                               (case r1 of
                                                  [] => SOME (x, 0.0, 0.0)
                                                | ys :: r2 =>
                                                    (case tryParseReal ("Pajek", ys) of
                                                       NONE => SOME (x, 0.0, 0.0)
                                                     | SOME y =>
                                                         (case r2 of
                                                            [] => SOME (x, y, 0.0)
                                                          | zs :: _ =>
                                                              (case tryParseReal ("Pajek", zs) of
                                                                 NONE => SOME (x, y, 0.0)
                                                               | SOME z => SOME (x, y, z))))))
                                  in
                                    (SOME lbl, crd)
                                  end
                            val pn : pajek_node = {pajekId = pid, label = lblOpt, coords = coordsOpt}
                          in
                            loop (onNode (pn, acc))
                          end
                      | [] => loop acc
                    end
                | PSecArcs =>
                    (case tokenizePajekLine t of
                       uStr :: vStr :: rest =>
                         let
                           val () = (edgeSeen := !edgeSeen + 1; GraphIoLimits.checkEdges (lim, !edgeSeen))
                           val u = parseIdx0 uStr
                           val v = parseIdx0 vStr
                           val w =
                             case rest of
                               wStr :: _ => (case tryParseReal ("Pajek", wStr) of SOME x => x | NONE => 1.0)
                             | [] => 1.0
                         in
                           loop (onEdge (u, v, w, true, acc))
                         end
                     | _ => failSyn ("Pajek", "malformed *Arcs line: " ^ t))
                | PSecEdges =>
                    (case tokenizePajekLine t of
                       uStr :: vStr :: rest =>
                         let
                           val () = (edgeSeen := !edgeSeen + 1; GraphIoLimits.checkEdges (lim, !edgeSeen))
                           val u = parseIdx0 uStr
                           val v = parseIdx0 vStr
                           val w =
                             case rest of
                               wStr :: _ => (case tryParseReal ("Pajek", wStr) of SOME x => x | NONE => 1.0)
                             | [] => 1.0
                         in
                           loop (onEdge (u, v, w, false, acc))
                         end
                     | _ => failSyn ("Pajek", "malformed *Edges line: " ^ t))
                | PSecMatrix =>
                    let
                      val row = !matRow
                      val () =
                        if row >= !nRef then
                          failSyn ("Pajek", "*Matrix row count exceeds *Vertices " ^ Int.toString (!nRef))
                        else ()
                      val () = matRow := row + 1
                      val vals = splitWS t
                      fun addCols (col, [], a) = a
                        | addCols (col, vs :: vr, a) =
                            if col >= !nRef then
                              failSyn ("Pajek", "*Matrix column count exceeds *Vertices " ^ Int.toString (!nRef))
                            else
                              let val w = parseRealStr ("Pajek", vs)
                              in
                                if not (Real.== (w, 0.0)) then
                                  (edgeSeen := !edgeSeen + 1;
                                   GraphIoLimits.checkEdges (lim, !edgeSeen);
                                   addCols (col + 1, vr, onEdge (row, col, w, true, a)))
                                else addCols (col + 1, vr, a)
                              end
                    in
                      loop (addCols (0, vals, acc))
                    end
                | PSecNone => loop acc
            end
    in
      loop init
    end

  fun readPajekWith (lim : GraphIoLimits.limits) (src : ByteSource.source) : (pajek_node, real) Graph.t =
    let
      val nCount = ref 0
      val nodesArr = ref (Array.fromList [] : pajek_node array)
      val seenDir = ref false
      val seenUndir = ref false
      val edgesAcc = DynArray.new (32, (0, 0, 1.0, true))

      fun onVerts (n, ()) =
        (nCount := n;
         nodesArr := Array.tabulate (n, fn i => {pajekId = i + 1, label = NONE, coords = NONE}))
      fun onNode (pn : pajek_node, ()) =
        let val idx = #pajekId pn - 1
        in
          if idx >= 0 andalso idx < !nCount then Array.update (!nodesArr, idx, pn) else ()
        end
      fun onEdge (u, v, w, dir, ()) =
        (if dir then seenDir := true else seenUndir := true;
         DynArray.push (edgesAcc, (u, v, w, dir)))

      val () = foldPajek lim src onVerts onNode onEdge ()
      val gLim = GraphIoLimits.toGraphLimits lim
      val dirMode =
        if !seenDir andalso !seenUndir then GraphCsr.Mixed
        else if !seenUndir then GraphCsr.Undirected
        else GraphCsr.Directed
    in
      if dirMode = GraphCsr.Mixed then
        let
          val b = GraphBuilder.newWithLimits gLim GraphCsr.Mixed
          val () = Array.app (fn nl => ignore (GraphBuilder.addNode (b, nl))) (!nodesArr)
          val () =
            DynArray.app (fn (u, v, w, dir) =>
              ignore (if dir then GraphBuilder.addDirectedEdge (b, {src = u, dst = v, data = w})
                      else GraphBuilder.addUndirectedEdge (b, {src = u, dst = v, data = w}))) edgesAcc
        in
          GraphBuilder.freeze b
        end
      else
        let
          val nList = Array.foldr (op ::) [] (!nodesArr)
          val eList = DynArray.foldr (fn ((u, v, w, _), acc) => (u, v, w) :: acc) [] edgesAcc
        in
          Graph.fromEdgesWithLimits gLim dirMode {nodes = nList, edges = eList}
        end
    end

  fun readPajek src = readPajekWith GraphIoLimits.defaultLimits src

  fun writePajek (sink : ByteSink.sink, g : (pajek_node, real) Graph.t) =
    let
      val n = Graph.nodeCount g
      val () = ByteSink.writeString (sink, "*Vertices " ^ Int.toString n ^ "\n")
      val () =
        Graph.foldNodes (fn (u, nl : pajek_node, ()) =>
          let
            val lbl = case #label nl of SOME s => " " ^ escapePajekLabel s | NONE => ""
            val crd =
              case #coords nl of
                SOME (x, y, z) => " " ^ fmtReal x ^ " " ^ fmtReal y ^ " " ^ fmtReal z
              | NONE => ""
          in
            ByteSink.writeString (sink, Int.toString (u + 1) ^ lbl ^ crd ^ "\n")
          end) () g
      val arcs = ref ([] : string list)
      val edges = ref ([] : string list)
      val () =
        Graph.foldEdges (fn (_, info, ()) =>
          let
            val line =
              Int.toString (#src info + 1) ^ " "
              ^ Int.toString (#dst info + 1) ^ " "
              ^ fmtReal (#data info) ^ "\n"
          in
            if #directed info then arcs := line :: !arcs
            else edges := line :: !edges
          end) () g
      val () =
        if null (!arcs) then ()
        else (ByteSink.writeString (sink, "*Arcs\n");
              List.app (fn l => ByteSink.writeString (sink, l)) (List.rev (!arcs)))
      val () =
        if null (!edges) then ()
        else (ByteSink.writeString (sink, "*Edges\n");
              List.app (fn l => ByteSink.writeString (sink, l)) (List.rev (!edges)))
    in
      ByteSink.flush sink
    end

  (* ---- CSV / TSV / EdgeList / AdjacencyList ---- *)

  fun csvCfgOf (lim : GraphIoLimits.limits, opts : csv_options) : CsvConfig.config =
    let
      val () = GraphIoLimits.validate lim
      val maxRows =
        case Int.maxInt of
          SOME mx => if #maxEdges lim >= mx then mx else #maxEdges lim + 1
        | NONE => #maxEdges lim + 1
      val cLim : CsvConfig.limits = {
        maxRows = maxRows,
        maxFields = Int.max (64, #maxAttrCount lim),
        maxCellBytes = Int.min (#maxXmlBytes lim, 1048576),
        maxInputBytes = IntInf.fromInt 2147483647
      }
    in
      {
        delim = #delim opts,
        quote = #"\"",
        hasHeader = #hasHeader opts,
        trimWhitespace = true,
        missingTokens = ["", "NA", "null"],
        limits = cLim
      }
    end

  fun mapCsvExn (CsvPos.CsvError err) =
        let
          val code =
            case #kind err of
              CsvPos.LimitError => GraphIoError.LimitExceeded
            | CsvPos.IoError => GraphIoError.IoError
            | CsvPos.SyntaxError => GraphIoError.SyntaxError
        in
          raise GraphIoError.GraphIoError {
            code = code,
            format = "CSV",
            message = CsvPos.formatError err,
            pos = SOME (#startPos (#span err))
          }
        end
    | mapCsvExn ex = raise ex

  fun foldCsvEdges (lim : GraphIoLimits.limits) (opts : csv_options) (src : ByteSource.source)
                   (f : string * string * real * 'a -> 'a) (init : 'a) : 'a =
    let
      val () =
        if #srcCol opts < 0 orelse #dstCol opts < 0 then
          failVal ("CSV", "srcCol and dstCol must be non-negative")
        else
          (case #weightCol opts of
             SOME wc => if wc < 0 then failVal ("CSV", "weightCol must be non-negative") else ()
           | NONE => ())
      val cfg = csvCfgOf (lim, opts)
      val r = CsvStream.fromSource cfg src handle ex => mapCsvExn ex
      val edgeCount = ref 0
      fun step (ev, acc) =
        case ev of
          CsvStream.Header _ => acc
        | CsvStream.EndOfStream => acc
        | CsvStream.Row (rowIdx, fields) =>
            let
              val nFields = Vector.length fields
              val sc = #srcCol opts
              val dc = #dstCol opts
              val () =
                if sc < 0 orelse sc >= nFields orelse dc < 0 orelse dc >= nFields then
                  failSyn ("CSV", "row " ^ Int.toString rowIdx ^ " missing source/target column")
                else ()
              val u = Vector.sub (fields, sc)
              val v = Vector.sub (fields, dc)
              val w =
                case #weightCol opts of
                  NONE => 1.0
                | SOME wc =>
                    if wc < 0 orelse wc >= nFields then 1.0
                    else
                      let val ws = trimWS (Vector.sub (fields, wc))
                      in if size ws = 0 then 1.0 else parseRealStr ("CSV", ws) end
            in
              edgeCount := !edgeCount + 1;
              GraphIoLimits.checkEdges (lim, !edgeCount);
              f (u, v, w, acc)
            end
    in
      CsvStream.fold step init r handle ex => mapCsvExn ex
    end

  fun readCsvEdges (lim : GraphIoLimits.limits) (opts : csv_options) (src : ByteSource.source) : (string, real) Graph.t =
    let
      val nodeIndex : int StringTable.table = StringTable.new 64
      val nodesArr = DynArray.new (32, "")
      val edgesArr = DynArray.new (32, (0, 0, 1.0))
      fun internNode s =
        case StringTable.find (nodeIndex, s) of
          SOME u => u
        | NONE =>
            let val u = DynArray.length nodesArr
            in
              GraphIoLimits.checkNodes (lim, u + 1);
              StringTable.insert (nodeIndex, s, u);
              DynArray.push (nodesArr, s);
              u
            end
      val () =
        foldCsvEdges lim opts src (fn (us, vs, w, ()) =>
          let
            val u = internNode us
            val v = internNode vs
          in
            DynArray.push (edgesArr, (u, v, w))
          end) ()
      val dir = if #directed opts then GraphCsr.Directed else GraphCsr.Undirected
    in
      Graph.fromEdgesWithLimits (GraphIoLimits.toGraphLimits lim) dir {
        nodes = DynArray.toList nodesArr,
        edges = DynArray.toList edgesArr
      }
    end

  fun writeCsvEdges (opts : csv_options) (sink : ByteSink.sink, g : (string, real) Graph.t) =
    let
      val cfg = csvCfgOf (GraphIoLimits.defaultLimits, opts)
      val w = CsvStream.writerToSink cfg sink handle ex => mapCsvExn ex
      val () =
        if #hasHeader opts then
          let
            val hdr =
              case #weightCol opts of
                SOME _ => Vector.fromList ["source", "target", "weight"]
              | NONE => Vector.fromList ["source", "target"]
          in
            CsvStream.writeRow (w, hdr) handle ex => mapCsvExn ex
          end
        else ()
      val () =
        Graph.foldEdges (fn (_, info, ()) =>
          let
            val u = Graph.nodeLabel (g, #src info)
            val v = Graph.nodeLabel (g, #dst info)
            val row =
              case #weightCol opts of
                SOME _ => Vector.fromList [u, v, fmtReal (#data info)]
              | NONE => Vector.fromList [u, v]
          in
            CsvStream.writeRow (w, row) handle ex => mapCsvExn ex
          end) () g
    in
      CsvStream.finishWriter w handle ex => mapCsvExn ex
    end

  fun foldEdgeList (lim : GraphIoLimits.limits) (src : ByteSource.source)
                   (f : string * string * real * 'a -> 'a) (init : 'a) : 'a =
    let
      val lr = mkLineReader ("EdgeList", lim, src)
      val edgeCount = ref 0
      fun splitLine l =
        String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #",") l
      fun loop acc =
        case readLine lr of
          NONE => acc
        | SOME raw =>
            let val t = trimWS raw
            in
              if size t = 0 orelse String.sub (t, 0) = #"#" orelse String.sub (t, 0) = #"%" then
                loop acc
              else
                case splitLine t of
                  [u, v] =>
                    (edgeCount := !edgeCount + 1;
                     GraphIoLimits.checkEdges (lim, !edgeCount);
                     loop (f (u, v, 1.0, acc)))
                | [u, v, ws] =>
                    let val w = parseRealStr ("EdgeList", ws)
                    in
                      edgeCount := !edgeCount + 1;
                      GraphIoLimits.checkEdges (lim, !edgeCount);
                      loop (f (u, v, w, acc))
                    end
                | _ => failSyn ("EdgeList", "expected 'src dst [weight]', got: " ^ t)
            end
    in
      loop init
    end

  fun readEdgeList (lim : GraphIoLimits.limits) (dir : GraphCsr.direction) (src : ByteSource.source) : (string, real) Graph.t =
    let
      val nodeIndex : int StringTable.table = StringTable.new 64
      val nodesArr = DynArray.new (32, "")
      val edgesArr = DynArray.new (32, (0, 0, 1.0))
      fun internNode s =
        case StringTable.find (nodeIndex, s) of
          SOME u => u
        | NONE =>
            let val u = DynArray.length nodesArr
            in
              GraphIoLimits.checkNodes (lim, u + 1);
              StringTable.insert (nodeIndex, s, u);
              DynArray.push (nodesArr, s);
              u
            end
      val () =
        foldEdgeList lim src (fn (us, vs, w, ()) =>
          let val u = internNode us val v = internNode vs
          in DynArray.push (edgesArr, (u, v, w)) end) ()
    in
      Graph.fromEdgesWithLimits (GraphIoLimits.toGraphLimits lim) dir {
        nodes = DynArray.toList nodesArr,
        edges = DynArray.toList edgesArr
      }
    end

  fun writeEdgeList (sink : ByteSink.sink, nodeLabel : 'n -> string, edgeWeight : 'e -> real option, g : ('n, 'e) Graph.t) =
    let
      val () =
        Graph.foldEdges (fn (_, info, ()) =>
          let
            val u = nodeLabel (Graph.nodeLabel (g, #src info))
            val v = nodeLabel (Graph.nodeLabel (g, #dst info))
            val line =
              case edgeWeight (#data info) of
                NONE => u ^ " " ^ v ^ "\n"
              | SOME w => u ^ " " ^ v ^ " " ^ fmtReal w ^ "\n"
          in
            ByteSink.writeString (sink, line)
          end) () g
    in
      ByteSink.flush sink
    end

  fun foldAdjList (lim : GraphIoLimits.limits) (src : ByteSource.source)
                  (f : string * string list * 'a -> 'a) (init : 'a) : 'a =
    let
      val lr = mkLineReader ("AdjList", lim, src)
      val nodeCount = ref 0
      val edgeCount = ref 0
      fun loop acc =
        case readLine lr of
          NONE => acc
        | SOME raw =>
            let val t = trimWS raw
            in
              if size t = 0 orelse String.sub (t, 0) = #"#" orelse String.sub (t, 0) = #"%" then
                loop acc
              else
                let
                  val (u, nbrs) =
                    case Substring.splitl (fn c => c <> #":") (Substring.full t) of
                      (lhs, rhs) =>
                        if Substring.isEmpty rhs then
                          case splitWS t of
                            x :: xs => (x, xs)
                          | [] => failSyn ("AdjList", "empty line")
                        else
                          let
                            val uStr = trimWS (Substring.string lhs)
                            val rest = Substring.string (Substring.triml 1 rhs)
                          in
                            if size uStr = 0 then failSyn ("AdjList", "missing source node before ':'")
                            else (uStr, splitWS rest)
                          end
                in
                  nodeCount := !nodeCount + 1;
                  GraphIoLimits.checkNodes (lim, !nodeCount);
                  edgeCount := !edgeCount + length nbrs;
                  GraphIoLimits.checkEdges (lim, !edgeCount);
                  loop (f (u, nbrs, acc))
                end
            end
    in
      loop init
    end

  fun readAdjList (lim : GraphIoLimits.limits) (dir : GraphCsr.direction) (src : ByteSource.source) : (string, unit) Graph.t =
    let
      val nodeIndex : int StringTable.table = StringTable.new 64
      val nodesArr = DynArray.new (32, "")
      val edgesArr = DynArray.new (32, (0, 0, ()))
      fun internNode s =
        case StringTable.find (nodeIndex, s) of
          SOME u => u
        | NONE =>
            let val u = DynArray.length nodesArr
            in
              GraphIoLimits.checkNodes (lim, u + 1);
              StringTable.insert (nodeIndex, s, u);
              DynArray.push (nodesArr, s);
              u
            end
      val () =
        foldAdjList lim src (fn (us, nbrs, ()) =>
          let val u = internNode us
          in
            List.app (fn vs =>
              let val v = internNode vs
              in DynArray.push (edgesArr, (u, v, ())) end) nbrs
          end) ()
    in
      Graph.fromEdgesWithLimits (GraphIoLimits.toGraphLimits lim) dir {
        nodes = DynArray.toList nodesArr,
        edges = DynArray.toList edgesArr
      }
    end

  fun writeAdjList (sink : ByteSink.sink, nodeLabel : 'n -> string, g : ('n, 'e) Graph.t) =
    let
      val () =
        Graph.foldNodes (fn (u, lbl, ()) =>
          let
            val outNbrs =
              map (fn (_, v, _) => nodeLabel (Graph.nodeLabel (g, v))) (Graph.outEdges (g, u))
            val line =
              case outNbrs of
                [] => nodeLabel lbl ^ ":\n"
              | xs => nodeLabel lbl ^ ": " ^ String.concatWith " " xs ^ "\n"
          in
            ByteSink.writeString (sink, line)
          end) () g
    in
      ByteSink.flush sink
    end
end
