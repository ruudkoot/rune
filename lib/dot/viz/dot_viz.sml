(* Visual bridge between Graphviz DOT, HTML-like labels, and xdot streams
   and pure-native GraphViz diagrams, DrawTable layouts, and Draw.scene.

   Implements: DOT_VIZ *)
structure DotViz :> DOT_VIZ =
struct
  structure G = Geom2d
  structure P = DrawPath

  (* ---- Resource caps & safe numeric ranges ---- *)

  val vizDotLimits : DotLimits.limits =
    let
      val dLim = DotLimits.defaultLimits
      val vLim = GraphVizLimits.defaultLimits
    in
      {
        maxInputBytes = #maxInputBytes dLim,
        maxNodes = Int.min (#maxNodes dLim, #maxNodes vLim),
        maxEdges = Int.min (#maxEdges dLim, #maxEdges vLim),
        maxSubgraphDepth = #maxSubgraphDepth dLim,
        maxChainLen = #maxChainLen dLim,
        maxHtmlDepth = #maxHtmlDepth dLim,
        maxTableCells = #maxTableCells dLim,
        maxAttrBytes = #maxAttrBytes dLim,
        maxXdotOps = #maxXdotOps dLim
      }
    end

  val maxCoordPt : real = 1.0e6
  val maxSizeInches : real = 1.0e3
  val maxSepInches : real = 1.0e3
  val maxMarginInches : real = 1.0e2
  val maxFontSizePt : real = 2000.0
  val maxPenWidthPt : real = 500.0
  val maxArrowSize : real = 50.0
  val maxEdgeWeight : real = 1.0e6
  val maxMinLen : int = 256
  val maxPortNameBytes : int = 256
  val maxArrowSpecBytes : int = 256
  val maxPortsPerNode : int = 4096
  val maxPolygonSides : int = 64
  val maxPolygonPeripheries : int = 16
  val maxPolygonSkew : real = 10.0
  val maxPolygonOrientDeg : real = 36000.0
  val maxRecordLabelBytes : int = 65536
  val maxRecordCells : int = 1024
  val maxRecordDepth : int = 64
  val maxHtmlSpan : int = 4096
  val maxHtmlCellTextBytes : int = 65536
  val maxHtmlBorder : int = 64
  val maxHtmlPad : int = 256
  val maxHtmlDim : int = 16384

  (* ---- Small utilities ---- *)

  fun isAsciiDigit (c : char) : bool =
    c >= #"0" andalso c <= #"9"

  fun isAsciiSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\v" orelse c = #"\f"

  fun asciiLower (s : string) : string =
    String.map (fn c =>
      if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c) s

  fun asciiUpper (s : string) : string =
    String.map (fn c =>
      if c >= #"a" andalso c <= #"z" then Char.chr (Char.ord c - 32) else c) s

  fun asciiTrim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso isAsciiSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isAsciiSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun startsWith {prefix : string, text : string} : bool =
    let
      val pn = String.size prefix
      val tn = String.size text
    in
      tn >= pn andalso String.substring (text, 0, pn) = prefix
    end

  fun safeFinite (def : real, x : real) : real =
    if Real.isFinite x then x else def

  fun fmtIntAscii (n : int) : string =
    if n < 0 then
      let val s = Int.toString n
      in
        if String.size s > 0 andalso String.sub (s, 0) = #"~" then
          "-" ^ String.extract (s, 1, NONE)
        else s
      end
    else Int.toString n

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then "0"
    else if Real.abs x < 1.0e~6 then "0"
    else if Real.abs x <= 1.0e6 then
      let
        val neg = x < 0.0
        val mag = Real.abs x
        val scaled = Real.round (mag * 1000.0)
        val whole = scaled div 1000
        val frac = scaled mod 1000
        val prefix = if neg andalso scaled > 0 then "-" else ""
      in
        if frac = 0 then prefix ^ Int.toString whole
        else
          let
            val d1 = frac div 100
            val d2 = (frac div 10) mod 10
            val d3 = frac mod 10
            val fStr =
              if d3 <> 0 then
                Int.toString d1 ^ Int.toString d2 ^ Int.toString d3
              else if d2 <> 0 then
                Int.toString d1 ^ Int.toString d2
              else
                Int.toString d1
          in
            prefix ^ Int.toString whole ^ "." ^ fStr
          end
      end
    else
      let
        val s = Real.toString x
        val n = String.size s
        val buf = CharBuf.new n
        fun loop i =
          if i >= n then CharBuf.toString buf
          else
            let val c = String.sub (s, i)
            in
              CharBuf.pushChar (buf, if c = #"~" then #"-" else c);
              loop (i + 1)
            end
      in
        loop 0
      end

  fun fmtPt (x : real, y : real) : string =
    fmtReal x ^ "," ^ fmtReal y

  (* Strict ASCII integer parser: rejects SML `~`, trailing garbage, and catches Overflow. *)
  fun parseStrictInt (s0 : string) : int option =
    let
      val t = asciiTrim s0
      val len = String.size t
    in
      if len = 0 then NONE
      else
        let
          val c0 = String.sub (t, 0)
          val (neg, startIdx) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
          fun allDigits i =
            i >= len orelse (isAsciiDigit (String.sub (t, i)) andalso allDigits (i + 1))
        in
          if startIdx >= len orelse not (allDigits startIdx) then NONE
          else
            let
              val digs = String.extract (t, startIdx, NONE)
              val smlStr = if neg then "~" ^ digs else digs
            in
              (Int.fromString smlStr handle Overflow => NONE)
            end
        end
    end

  (* Strict ASCII real parser: accurately parses `"1.e5"` and `"2."`, rejects SML `~`,
     trailing garbage, non-finite values, and catches Overflow. *)
  fun parseStrictReal (s0 : string) : real option =
    let
      val t = asciiTrim s0
      val len = String.size t
      fun scanDigits i =
        if i < len andalso isAsciiDigit (String.sub (t, i)) then scanDigits (i + 1) else i
    in
      if len = 0 then NONE
      else
        let
          val c0 = String.sub (t, 0)
          val (neg, i0) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
          val i1 = scanDigits i0
          val hasInt = i1 > i0
          val (hasDot, i2, hasFrac) =
            if i1 < len andalso String.sub (t, i1) = #"." then
              let val j = scanDigits (i1 + 1)
              in (true, j, j > i1 + 1) end
            else (false, i1, false)
        in
          if not (hasInt orelse hasFrac) then NONE
          else
            let
              val expInfoOpt =
                if i2 = len then SOME NONE
                else if String.sub (t, i2) = #"e" orelse String.sub (t, i2) = #"E" then
                  let
                    val (eNeg, eStart) =
                      if i2 + 1 < len andalso String.sub (t, i2 + 1) = #"-" then (true, i2 + 2)
                      else if i2 + 1 < len andalso String.sub (t, i2 + 1) = #"+" then (false, i2 + 2)
                      else (false, i2 + 1)
                    val eEnd = scanDigits eStart
                  in
                    if eEnd > eStart andalso eEnd = len then
                      SOME (SOME (eNeg, String.substring (t, eStart, eEnd - eStart)))
                    else NONE
                  end
                else NONE
            in
              case expInfoOpt of
                NONE => NONE
              | SOME expOpt =>
                  let
                    val buf = CharBuf.new (len + 4)
                    val () = if neg then CharBuf.pushChar (buf, #"~") else ()
                    val () =
                      if hasInt then
                        CharBuf.pushSubstring (buf, Substring.substring (t, i0, i1 - i0))
                      else CharBuf.pushChar (buf, #"0")
                    val () =
                      if hasDot then
                        (CharBuf.pushChar (buf, #".");
                         if hasFrac then
                           CharBuf.pushSubstring (buf, Substring.substring (t, i1 + 1, i2 - (i1 + 1)))
                         else CharBuf.pushChar (buf, #"0"))
                      else ()
                    val () =
                      case expOpt of
                        NONE => ()
                      | SOME (eNeg, eDigs) =>
                          (CharBuf.pushChar (buf, #"e");
                           if eNeg then CharBuf.pushChar (buf, #"~") else ();
                           CharBuf.pushString (buf, eDigs))
                    val smlStr = CharBuf.toString buf
                  in
                    case (Real.fromString smlStr handle Overflow => NONE) of
                      SOME v => if Real.isFinite v then SOME v else NONE
                    | NONE => NONE
                  end
            end
        end
    end

  fun parseOptBoolStrict (sOpt : string option) : bool option =
    case sOpt of
      NONE => NONE
    | SOME s =>
        (case asciiLower (asciiTrim s) of
           "true" => SOME true
         | "1" => SOME true
         | "yes" => SOME true
         | "false" => SOME false
         | "0" => SOME false
         | "no" => SOME false
         | _ => NONE)

  fun findRawAttr (raw : DotAst.attr list, keyLower : string) : string option =
    List.foldl (fn ({name, value}, acc) =>
      if asciiLower (DotAst.idValue name) = keyLower then SOME (DotAst.idValue value)
      else acc) NONE raw

  fun findRawAttrs (raw : DotAst.attr list, keysLower : string list) : string list =
    List.mapPartial (fn {name, value} =>
      let val k = asciiLower (DotAst.idValue name)
      in if List.exists (fn target => target = k) keysLower then SOME (DotAst.idValue value) else NONE end) raw

  fun containsIgnoreCase (haystack : string, needleLower : string) : bool =
    String.isSubstring needleLower (asciiLower haystack)

  (* ---- Attribute validation helpers ---- *)

  fun checkFiniteRange (ctx : string, lo : real, hi : real, v : real) : real =
    if not (Real.isFinite v) orelse v < lo orelse v > hi then
      DotError.fail (DotError.AttrError,
        ctx ^ " out of valid range [" ^ fmtReal lo ^ ", " ^ fmtReal hi ^ "]")
    else v

  fun checkPosRange (ctx : string, hi : real, v : real) : real =
    if not (Real.isFinite v) orelse v <= 0.0 orelse v > hi then
      DotError.fail (DotError.AttrError,
        ctx ^ " must be finite in (0, " ^ fmtReal hi ^ "]")
    else v

  fun checkNonNegRange (ctx : string, hi : real, v : real) : real =
    if not (Real.isFinite v) orelse v < 0.0 orelse v > hi then
      DotError.fail (DotError.AttrError,
        ctx ^ " must be finite in [0, " ^ fmtReal hi ^ "]")
    else v

  fun checkIntRange (ctx : string, lo : int, hi : int, n : int) : int =
    if n < lo orelse n > hi then
      DotError.fail (DotError.AttrError,
        ctx ^ " out of valid range [" ^ fmtIntAscii lo ^ ", " ^ fmtIntAscii hi ^ "]")
    else n

  fun checkPoint2 (ctx : string, {x, y} : DotAttr.point2) : DotAttr.point2 =
    let
      val x' = checkFiniteRange (ctx ^ ".x", ~maxCoordPt, maxCoordPt, x)
      val y' = checkFiniteRange (ctx ^ ".y", ~maxCoordPt, maxCoordPt, y)
    in
      {x = x', y = y'}
    end

  fun checkRect (ctx : string, {llx, lly, urx, ury} : DotAttr.rect) : DotAttr.rect =
    let
      val llx' = checkFiniteRange (ctx ^ ".llx", ~maxCoordPt, maxCoordPt, llx)
      val lly' = checkFiniteRange (ctx ^ ".lly", ~maxCoordPt, maxCoordPt, lly)
      val urx' = checkFiniteRange (ctx ^ ".urx", ~maxCoordPt, maxCoordPt, urx)
      val ury' = checkFiniteRange (ctx ^ ".ury", ~maxCoordPt, maxCoordPt, ury)
    in
      if urx' < llx' orelse ury' < lly' then
        DotError.fail (DotError.AttrError, ctx ^ " has inverted bounding box coordinates")
      else {llx = llx', lly = lly', urx = urx', ury = ury'}
    end

  fun checkPortName (ctx : string, p : string) : string =
    if String.size p > maxPortNameBytes then
      DotError.fail (DotError.LimitExceeded,
        ctx ^ " port name length exceeds " ^ Int.toString maxPortNameBytes ^ " bytes")
    else p

  (* Single-pass DOT label escape & placeholder expansion.
     Avoids double-unescaping `\\n` or `\\lambda` and never re-scans substituted names. *)
  fun expandDotLabel {label : string, nodeName : string, edgeName : string,
                      graphName : string, tailName : string, headName : string} : string =
    let
      val n = String.size label
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (label, i)
          in
            if c = #"\\" andalso i + 1 < n then
              let val nx = String.sub (label, i + 1)
              in
                case nx of
                  #"N" => (CharBuf.pushString (buf, nodeName); loop (i + 2))
                | #"E" => (CharBuf.pushString (buf, edgeName); loop (i + 2))
                | #"G" => (CharBuf.pushString (buf, graphName); loop (i + 2))
                | #"T" => (CharBuf.pushString (buf, tailName); loop (i + 2))
                | #"H" => (CharBuf.pushString (buf, headName); loop (i + 2))
                | #"L" => (CharBuf.pushString (buf, label); loop (i + 2))
                | #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (i + 2))
                | #"\"" => (CharBuf.pushChar (buf, #"\""); loop (i + 2))
                | #"n" => (CharBuf.pushChar (buf, #"\n"); loop (i + 2))
                | #"l" => (CharBuf.pushChar (buf, #"\n"); loop (i + 2))
                | #"r" => (CharBuf.pushChar (buf, #"\n"); loop (i + 2))
                | _ => (CharBuf.pushChar (buf, #"\\"); CharBuf.pushChar (buf, nx); loop (i + 2))
              end
            else (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end

  fun escapeRecordMeta (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if c = #"\\" orelse c = #"|" orelse c = #"{" orelse c = #"}"
               orelse c = #"<" orelse c = #">" then
              (CharBuf.pushChar (buf, #"\\"); CharBuf.pushChar (buf, c))
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
    in
      loop 0
    end

  (* Expand DOT placeholders inside a record/Mrecord label while preserving
     record escapes (`\\`, `\|`, `\{`, `\}`, `\<`, `\>`, `\n`, `\l`, `\r`). *)
  fun expandRecordLabel {label : string, nodeName : string, graphName : string} : string =
    let
      val n = String.size label
      val buf = CharBuf.new n
      val escNode = escapeRecordMeta nodeName
      val escGraph = escapeRecordMeta graphName
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (label, i)
          in
            if c = #"\\" andalso i + 1 < n then
              let val nx = String.sub (label, i + 1)
              in
                case nx of
                  #"N" => (CharBuf.pushString (buf, escNode); loop (i + 2))
                | #"G" => (CharBuf.pushString (buf, escGraph); loop (i + 2))
                | #"L" => (CharBuf.pushString (buf, escapeRecordMeta label); loop (i + 2))
                | _ => (CharBuf.pushChar (buf, #"\\"); CharBuf.pushChar (buf, nx); loop (i + 2))
              end
            else (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end

  (* Validate record/Mrecord label complexity and flip top-level orientation for LR/RL. *)
  fun validateAndPrepareRecordLabel (rankdir : GraphLayered.rankdir, raw : string) : string =
    let
      val n = String.size raw
      val () =
        if n > maxRecordLabelBytes then
          DotError.fail (DotError.LimitExceeded,
            "record label exceeds " ^ Int.toString maxRecordLabelBytes ^ " bytes")
        else ()
      fun scan (i, depth, bars, inPort, portStart) =
        if i >= n then (depth, bars)
        else
          let val c = String.sub (raw, i)
          in
            if c = #"\\" andalso i + 1 < n then
              scan (i + 2, depth, bars, inPort, portStart)
            else if inPort then
              if c = #">" then
                let val pLen = i - portStart
                in
                  if pLen > maxPortNameBytes then
                    DotError.fail (DotError.LimitExceeded,
                      "record port name exceeds " ^ Int.toString maxPortNameBytes ^ " bytes")
                  else scan (i + 1, depth, bars, false, 0)
                end
              else scan (i + 1, depth, bars, true, portStart)
            else if c = #"<" then
              scan (i + 1, depth, bars, true, i + 1)
            else if c = #"|" then
              let val bars' = bars + 1
              in
                if bars' > maxRecordCells then
                  DotError.fail (DotError.LimitExceeded,
                    "record label cell count exceeds " ^ Int.toString maxRecordCells)
                else scan (i + 1, depth, bars', false, 0)
              end
            else if c = #"{" then
              let val depth' = depth + 1
              in
                if depth' > maxRecordDepth then
                  DotError.fail (DotError.LimitExceeded,
                    "record label nesting depth exceeds " ^ Int.toString maxRecordDepth)
                else scan (i + 1, depth', bars, false, 0)
              end
            else if c = #"}" then
              scan (i + 1, Int.max (0, depth - 1), bars, false, 0)
            else scan (i + 1, depth, bars, false, 0)
          end
      val (unclosedDepth, _) = scan (0, 0, 0, false, 0)
      val isHorizRank = (rankdir = GraphLayered.RankLR orelse rankdir = GraphLayered.RankRL)
    in
      if isHorizRank then
        let
          val closers =
            if unclosedDepth > 0 then
              String.implode (List.tabulate (unclosedDepth, fn _ => #"}"))
            else ""
        in
          "{" ^ raw ^ closers ^ "}"
        end
      else raw
    end

  (* ---- HTML <TABLE> -> DrawTable.table ---- *)

  fun parseSidesOpt (sOpt : string option) : DrawTable.sides option =
    case sOpt of
      NONE => NONE
    | SOME s =>
        let
          val u = asciiUpper (asciiTrim s)
        in
          if u = "" then NONE
          else
            SOME {
              left = CharVector.exists (fn c => c = #"L") u,
              right = CharVector.exists (fn c => c = #"R") u,
              top = CharVector.exists (fn c => c = #"T") u,
              bottom = CharVector.exists (fn c => c = #"B") u
            }
        end

  fun mapHtmlHAlign (aOpt : DotHtml.align option) : DrawTable.h_align =
    case aOpt of
      SOME DotHtml.AlignLeft => DrawTable.Left
    | SOME DotHtml.AlignRight => DrawTable.Right
    | _ => DrawTable.Center

  fun mapHtmlVAlign (vOpt : DotHtml.valign option) : DrawTable.v_align =
    case vOpt of
      SOME DotHtml.VAlignTop => DrawTable.Top
    | SOME DotHtml.VAlignBottom => DrawTable.Bottom
    | _ => DrawTable.Middle

  fun pushBounded (buf : CharBuf.t, s : string) : unit =
    let
      val rem = maxHtmlCellTextBytes - CharBuf.length buf
    in
      if rem <= 0 then ()
      else if String.size s <= rem then CharBuf.pushString (buf, s)
      else CharBuf.pushSubstring (buf, Substring.substring (s, 0, rem))
    end

  fun pushCharBounded (buf : CharBuf.t, c : char) : unit =
    if CharBuf.length buf < maxHtmlCellTextBytes then CharBuf.pushChar (buf, c) else ()

  fun inlineExtractToBuf (depth : int, schemeOpt : string option, buf : CharBuf.t,
                          szRef : real option ref, colRef : Color.t option ref,
                          inls : DotHtml.inline list) : unit =
    if depth > #maxHtmlDepth vizDotLimits then ()
    else
      List.app (fn it =>
        if CharBuf.length buf >= maxHtmlCellTextBytes then ()
        else
          case it of
            DotHtml.Text s => pushBounded (buf, s)
          | DotHtml.Br _ => pushCharBounded (buf, #"\n")
          | DotHtml.Bold xs => inlineExtractToBuf (depth + 1, schemeOpt, buf, szRef, colRef, xs)
          | DotHtml.Italic xs => inlineExtractToBuf (depth + 1, schemeOpt, buf, szRef, colRef, xs)
          | DotHtml.Underline xs => inlineExtractToBuf (depth + 1, schemeOpt, buf, szRef, colRef, xs)
          | DotHtml.Overline xs => inlineExtractToBuf (depth + 1, schemeOpt, buf, szRef, colRef, xs)
          | DotHtml.Strike xs => inlineExtractToBuf (depth + 1, schemeOpt, buf, szRef, colRef, xs)
          | DotHtml.Sub xs => inlineExtractToBuf (depth + 1, schemeOpt, buf, szRef, colRef, xs)
          | DotHtml.Sup xs => inlineExtractToBuf (depth + 1, schemeOpt, buf, szRef, colRef, xs)
          | DotHtml.Font (fs, xs) =>
              (case (#pointSize fs, !szRef) of
                 (SOME sz, NONE) =>
                   if Real.isFinite sz andalso sz > 0.0 then
                     szRef := SOME (Real.max (1.0, Real.min (512.0, sz)))
                   else ()
               | _ => ();
               case (#color fs, !colRef) of
                 (SOME cs, NONE) =>
                   (case DotAttr.resolveColor schemeOpt cs of
                      SOME c => colRef := SOME c
                    | NONE => ())
               | _ => ();
               inlineExtractToBuf (depth + 1, schemeOpt, buf, szRef, colRef, xs))
          | DotHtml.Img _ => ()) inls

  fun inlineExtract (schemeOpt : string option) (inls : DotHtml.inline list)
      : string * real option * Color.t option =
    let
      val buf = CharBuf.new 32
      val szRef = ref (NONE : real option)
      val colRef = ref (NONE : Color.t option)
    in
      inlineExtractToBuf (0, schemeOpt, buf, szRef, colRef, inls);
      (CharBuf.toString buf, !szRef, !colRef)
    end

  fun subTableText (depth : int, DotHtml.TableNode {rows, ...}) : string =
    if depth > #maxHtmlDepth vizDotLimits then ""
    else
      let
        val buf = CharBuf.new 64
        val firstRow = ref true
        fun walkRow (DotHtml.Hr) = ()
          | walkRow (DotHtml.Tr {cells, ...}) =
              let
                val firstCell = ref true
                fun sepCell () =
                  if !firstCell then
                    (firstCell := false;
                     if not (!firstRow) then pushCharBounded (buf, #"\n") else ();
                     firstRow := false)
                  else pushBounded (buf, " | ")
              in
                List.app (fn item =>
                  if CharBuf.length buf >= maxHtmlCellTextBytes then ()
                  else
                    case item of
                      DotHtml.Vr => ()
                    | DotHtml.TdCell (DotHtml.Td {content, ...}) =>
                        (sepCell ();
                         case content of
                           DotHtml.CellEmpty => ()
                         | DotHtml.CellInline inls =>
                             let val szR = ref NONE val colR = ref NONE
                             in inlineExtractToBuf (depth + 1, NONE, buf, szR, colR, inls) end
                         | DotHtml.CellTable sub =>
                             pushBounded (buf, subTableText (depth + 1, sub)))) cells
              end
      in
        List.app walkRow rows;
        CharBuf.toString buf
      end

  (* Sorted disjoint half-open column intervals [(lo, hi), ...] for O(1) span marking *)
  fun insertColInterval (lo : int, hi : int, ivs : (int * int) list) : (int * int) list =
    if hi <= lo then ivs
    else
      let
        fun go (a, b, [], acc) = List.rev ((a, b) :: acc)
          | go (a, b, (x, y) :: rest, acc) =
              if y < a then go (a, b, rest, (x, y) :: acc)
              else if b < x then List.revAppend ((a, b) :: acc, (x, y) :: rest)
              else go (Int.min (a, x), Int.max (b, y), rest, acc)
      in
        go (lo, hi, ivs, [])
      end

  fun advancePastOccupied (c : int, ivs : (int * int) list) : int * (int * int) list =
    case ivs of
      [] => (c, [])
    | (lo, hi) :: rest =>
        if hi <= c then advancePastOccupied (c, rest)
        else if lo <= c then advancePastOccupied (hi, rest)
        else (c, ivs)

  fun htmlToDrawTable {table = DotHtml.TableNode {attrs = tAttrs, rows},
                       defaultFontSizePt, defaultColor, defaultFill, colorscheme}
      : DrawTable.table =
    let
      val _ = defaultFontSizePt
      val tblBorderInt = Int.min (maxHtmlBorder, Int.max (0, Option.getOpt (#border tAttrs, 1)))
      val cellBorderDefault = Int.min (maxHtmlBorder, Int.max (0, Option.getOpt (#cellborder tAttrs, 1)))
      val cellPadDefault = Real.fromInt (Int.min (maxHtmlPad, Int.max (0, Option.getOpt (#cellpadding tAttrs, 4))))
      val cellSpacing = Real.fromInt (Int.min (maxHtmlPad, Int.max (0, Option.getOpt (#cellspacing tAttrs, 0))))
      val tblFill =
        case Option.mapPartial (DotAttr.resolveColor colorscheme) (#bgcolor tAttrs) of
          SOME c => SOME c
        | NONE => defaultFill
      val tblBorderColor =
        getOpt (Option.mapPartial (DotAttr.resolveColor colorscheme) (#color tAttrs), defaultColor)
      val tblRounded =
        case #style tAttrs of
          SOME st => containsIgnoreCase (st, "rounded")
        | NONE => false
      val tblSides = getOpt (parseSidesOpt (#sides tAttrs), DrawTable.allSides)

      val totalTrRows =
        List.foldl (fn (DotHtml.Tr _, k) => k + 1 | (DotHtml.Hr, k) => k) 0 rows
      val maxCells = #maxTableCells vizDotLimits

      (* Map from future row index -> sorted disjoint occupied column intervals *)
      val futureOcc : (int * int) list IntMap.map ref = ref IntMap.empty

      fun markFutureRows (r0 : int, c0 : int, rs : int, cs : int) =
        let
          val cEnd = Int.min (maxHtmlSpan, c0 + cs)
          val rEnd = Int.min (totalTrRows, r0 + rs)
          fun loopR rr =
            if rr >= rEnd then ()
            else
              let
                val prev = Option.getOpt (IntMap.find (!futureOcc, rr), [])
                val next = insertColInterval (c0, cEnd, prev)
              in
                futureOcc := IntMap.insert (!futureOcc, rr, next);
                loopR (rr + 1)
              end
        in
          if rs > 1 then loopR (r0 + 1) else ()
        end

      val cellsAcc : DrawTable.cell list ref = ref []
      val cellCountRef = ref 0
      val rowIdxRef = ref 0
      val pendingHrRef = ref false

      val () = List.app (fn rowItem =>
        case rowItem of
          DotHtml.Hr => pendingHrRef := true
        | DotHtml.Tr {attrs = _, cells = items} =>
            let
              val r = !rowIdxRef
              val hrTop = !pendingHrRef
              val curIvsRef = ref (Option.getOpt (IntMap.find (!futureOcc, r), []))
              val () = futureOcc := IntMap.remove (!futureOcc, r)
              val colRef = ref 0
              val vrLeftRef = ref false
              val remRows = Int.max (1, totalTrRows - r)

              val () = List.app (fn item =>
                case item of
                  DotHtml.Vr => vrLeftRef := true
                | DotHtml.TdCell (DotHtml.Td {attrs = tdA, content}) =>
                    if !cellCountRef >= maxCells then ()
                    else
                      let
                        val (cRaw, restIvs) = advancePastOccupied (!colRef, !curIvsRef)
                        val () = curIvsRef := restIvs
                        val c = Int.min (maxHtmlSpan - 1, Int.max (0, cRaw))
                        val rs = Int.min (remRows, Int.min (maxHtmlSpan, Int.max (1, #rowspan tdA)))
                        val maxCs = Int.max (1, maxHtmlSpan - c)
                        val cs = Int.min (maxCs, Int.max (1, #colspan tdA))
                        val () = markFutureRows (r, c, rs, cs)
                        val vrLeft = !vrLeftRef
                        val () = vrLeftRef := false
                        val () = colRef := c + cs
                        val () = cellCountRef := !cellCountRef + 1

                        val (txt, fontSzOpt, fontColOpt) =
                          case content of
                            DotHtml.CellEmpty => ("", NONE, NONE)
                          | DotHtml.CellInline inls => inlineExtract colorscheme inls
                          | DotHtml.CellTable subTbl => (subTableText (1, subTbl), NONE, NONE)

                        val tdFill = Option.mapPartial (DotAttr.resolveColor colorscheme) (#bgcolor tdA)
                        val tdBorderCol = Option.mapPartial (DotAttr.resolveColor colorscheme) (#color tdA)
                        val baseBwInt =
                          Int.min (maxHtmlBorder, Int.max (0, Option.getOpt (#border tdA, cellBorderDefault)))
                        val baseSides = getOpt (parseSidesOpt (#sides tdA), DrawTable.allSides)
                        val (effBw, effSides) =
                          if baseBwInt > 0 then
                            (Real.fromInt baseBwInt, {
                              left = #left baseSides orelse vrLeft,
                              right = #right baseSides,
                              top = #top baseSides orelse hrTop,
                              bottom = #bottom baseSides
                            })
                          else if hrTop orelse vrLeft then
                            (1.0, {
                              left = vrLeft,
                              right = false,
                              top = hrTop,
                              bottom = false
                            })
                          else
                            (0.0, DrawTable.noSides)

                        val tdPad =
                          case #cellpadding tdA of
                            SOME p => SOME (Real.fromInt (Int.min (maxHtmlPad, Int.max (0, p))))
                          | NONE => NONE
                        val tdCorner =
                          case #style tdA of
                            SOME st => if containsIgnoreCase (st, "rounded") then 5.0 else 0.0
                          | NONE => 0.0
                        val minW =
                          case #width tdA of
                            SOME w => Real.fromInt (Int.min (maxHtmlDim, Int.max (0, w)))
                          | NONE => 0.0
                        val minH =
                          case #height tdA of
                            SOME h => Real.fromInt (Int.min (maxHtmlDim, Int.max (0, h)))
                          | NONE => 0.0
                        val portOpt =
                          case #port tdA of
                            SOME p => if String.size p <= maxPortNameBytes then SOME p else NONE
                          | NONE => NONE
                        val cell : DrawTable.cell = {
                          row = r,
                          col = c,
                          rowspan = rs,
                          colspan = cs,
                          text = txt,
                          fontSizePt = fontSzOpt,
                          textColor = fontColOpt,
                          fill = tdFill,
                          borderWidthPt = SOME effBw,
                          borderColor = tdBorderCol,
                          sides = SOME effSides,
                          cornerRadiusPt = tdCorner,
                          paddingPt = tdPad,
                          hAlign = mapHtmlHAlign (#align tdA),
                          vAlign = mapHtmlVAlign (#valign tdA),
                          minWidthPt = minW,
                          minHeightPt = minH,
                          port = portOpt
                        }
                      in
                        cellsAcc := cell :: !cellsAcc
                      end) items
            in
              pendingHrRef := false;
              rowIdxRef := r + 1
            end) rows

      val cells = List.rev (!cellsAcc)
    in
      {
        cells = cells,
        cellSpacingPt = cellSpacing,
        paddingPt = cellPadDefault,
        borderWidthPt = Real.fromInt tblBorderInt,
        borderColor = tblBorderColor,
        fill = tblFill,
        cornerRadiusPt = if tblRounded then 6.0 else 0.0,
        sides = tblSides,
        defaultTextColor = defaultColor,
        maxCellWidthPt = NONE
      }
    end

  (* ---- DOT -> GraphViz.diagram ---- *)

  fun parseReqRawInt (ctx : string, raw : DotAst.attr list, key : string, lo : int, hi : int, def : int) : int =
    case findRawAttr (raw, key) of
      NONE => def
    | SOME s =>
        (case parseStrictInt s of
           SOME v => checkIntRange (ctx ^ "." ^ key, lo, hi, v)
         | NONE => DotError.fail (DotError.AttrError, "invalid integer for " ^ ctx ^ "." ^ key ^ ": '" ^ s ^ "'"))

  fun parseReqRawReal (ctx : string, raw : DotAst.attr list, key : string, lo : real, hi : real, def : real) : real =
    case findRawAttr (raw, key) of
      NONE => def
    | SOME s =>
        (case parseStrictReal s of
           SOME v => checkFiniteRange (ctx ^ "." ^ key, lo, hi, v)
         | NONE => DotError.fail (DotError.AttrError, "invalid real for " ^ ctx ^ "." ^ key ^ ": '" ^ s ^ "'"))

  fun mapDotShape (na : DotAttr.node_attrs) : GraphShape.t * int =
    let
      val isRounded = List.exists (fn s => s = DotAttr.StyleRounded) (#style na)
      val periph = parseReqRawInt ("node", #raw na, "peripheries", 0, maxPolygonPeripheries, 1)
      val shp =
        case #shape na of
          NONE => if isRounded then GraphShape.RoundedBox else GraphShape.Ellipse
        | SOME sk =>
            (case sk of
               DotAttr.ShapeBox => if isRounded then GraphShape.RoundedBox else GraphShape.Box
             | DotAttr.ShapeRect => if isRounded then GraphShape.RoundedBox else GraphShape.Box
             | DotAttr.ShapeRectangle => if isRounded then GraphShape.RoundedBox else GraphShape.Box
             | DotAttr.ShapeSquare => if isRounded then GraphShape.RoundedBox else GraphShape.Box
             | DotAttr.ShapeEllipse => GraphShape.Ellipse
             | DotAttr.ShapeOval => GraphShape.Ellipse
             | DotAttr.ShapeCircle => GraphShape.Circle
             | DotAttr.ShapePoint => GraphShape.Point
             | DotAttr.ShapeEgg => GraphShape.Egg
             | DotAttr.ShapeTriangle => GraphShape.Triangle
             | DotAttr.ShapePlaintext => GraphShape.Plaintext
             | DotAttr.ShapePlain => GraphShape.Plain
             | DotAttr.ShapeNone => GraphShape.Plain
             | DotAttr.ShapeUnderline => GraphShape.Plain
             | DotAttr.ShapeDiamond => GraphShape.Diamond
             | DotAttr.ShapeTrapezium => GraphShape.Trapezium
             | DotAttr.ShapeParallelogram => GraphShape.Parallelogram
             | DotAttr.ShapeHouse => GraphShape.House
             | DotAttr.ShapePentagon => GraphShape.Pentagon
             | DotAttr.ShapeHexagon => GraphShape.Hexagon
             | DotAttr.ShapeSeptagon => GraphShape.Septagon
             | DotAttr.ShapeOctagon => GraphShape.Octagon
             | DotAttr.ShapeDoublecircle => GraphShape.DoubleCircle
             | DotAttr.ShapeDoubleoctagon => GraphShape.DoubleOctagon
             | DotAttr.ShapeTripleoctagon => GraphShape.TripleOctagon
             | DotAttr.ShapeInvtriangle => GraphShape.InvTriangle
             | DotAttr.ShapeInvtrapezium => GraphShape.Trapezium
             | DotAttr.ShapeInvhouse => GraphShape.InvHouse
             | DotAttr.ShapeMdiamond => GraphShape.MDiamond
             | DotAttr.ShapeMsquare => GraphShape.MSquare
             | DotAttr.ShapeMcircle => GraphShape.MCircle
             | DotAttr.ShapeStar => GraphShape.Star
             | DotAttr.ShapeCylinder => GraphShape.Cylinder
             | DotAttr.ShapeNote => GraphShape.Note
             | DotAttr.ShapeTab => GraphShape.Tab
             | DotAttr.ShapeFolder => GraphShape.Folder
             | DotAttr.ShapeBox3d => GraphShape.Box3d
             | DotAttr.ShapeComponent => GraphShape.Component
             | DotAttr.ShapeRecord => if isRounded then GraphShape.MRecord else GraphShape.Record
             | DotAttr.ShapeMrecord => GraphShape.MRecord
             | DotAttr.ShapePolygon =>
                 let
                   val sides = parseReqRawInt ("polygon", #raw na, "sides", 3, maxPolygonSides, 4)
                   val skew = parseReqRawReal ("polygon", #raw na, "skew", ~maxPolygonSkew, maxPolygonSkew, 0.0)
                   val dist = parseReqRawReal ("polygon", #raw na, "distortion", ~maxPolygonSkew, maxPolygonSkew, 0.0)
                   val orient = parseReqRawReal ("polygon", #raw na, "orientation", ~maxPolygonOrientDeg, maxPolygonOrientDeg, 0.0)
                 in
                   GraphShape.Polygon {
                     sides = sides,
                     skew = skew,
                     distortion = dist,
                     orientationDeg = orient,
                     peripheries = Int.max (1, periph)
                   }
                 end
             | DotAttr.ShapeCustom s =>
                 (case GraphShape.fromName s of
                    SOME shp => shp
                  | NONE =>
                      let val lower = asciiLower s
                      in
                        case GraphShape.fromName lower of
                          SOME shp => shp
                        | NONE => if isRounded then GraphShape.RoundedBox else GraphShape.Box
                      end))
    in
      (shp, periph)
    end

  fun isTableDotShape (shp : GraphShape.t) : bool =
    case shp of
      GraphShape.Record => true
    | GraphShape.MRecord => true
    | GraphShape.UmlClass => true
    | _ => false

  fun extractRankConstraints (ast : DotAst.graph, nameToNode : Graph.node_id StringMap.map)
      : GraphLayered.rank_constraint list =
    let
      fun collectSubgraph (depth : int, DotAst.Subgraph {stmts, ...}, accRev : GraphLayered.rank_constraint list)
          : GraphLayered.rank_constraint list =
        let
          val () = DotLimits.checkSubgraphDepth (vizDotLimits, depth)
          val rankOpt = ref (NONE : string option)
          val nodesRev = ref ([] : Graph.node_id list)
          val seenNodes = ref IntSet.empty
          val nestedRev = ref accRev

          fun addNodeId (nid : DotAst.node_id) =
            case StringMap.find (nameToNode, DotAst.idValue (#id nid)) of
              SOME u =>
                if IntSet.member (!seenNodes, u) then ()
                else (seenNodes := IntSet.add (!seenNodes, u); nodesRev := u :: !nodesRev)
            | NONE => ()

          fun addEndpoint (DotAst.NodeEndpoint nid) = addNodeId nid
            | addEndpoint (DotAst.SubgraphEndpoint sg) =
                nestedRev := collectSubgraph (depth + 1, sg, !nestedRev)

          val () = List.app (fn st =>
            case st of
              DotAst.GraphAttr {name, value} =>
                if asciiLower (DotAst.idValue name) = "rank" then
                  rankOpt := SOME (asciiLower (DotAst.idValue value))
                else ()
            | DotAst.AttrStmt {target = DotAst.GraphTarget, attrs} =>
                List.app (fn {name, value} =>
                  if asciiLower (DotAst.idValue name) = "rank" then
                    rankOpt := SOME (asciiLower (DotAst.idValue value))
                  else ()) (DotAst.flattenAttrs attrs)
            | DotAst.NodeStmt {node, ...} => addNodeId node
            | DotAst.EdgeStmt {head, rest, ...} =>
                (addEndpoint head; List.app (fn (_, ep) => addEndpoint ep) rest)
            | DotAst.SubgraphStmt sg =>
                nestedRev := collectSubgraph (depth + 1, sg, !nestedRev)
            | DotAst.AttrStmt _ => ()) stmts

          val us = List.rev (!nodesRev)
        in
          case (!rankOpt, us) of
            (SOME "same", _ :: _) => GraphLayered.RankSame us :: !nestedRev
          | (SOME "min", _ :: _) => GraphLayered.RankMin us :: !nestedRev
          | (SOME "max", _ :: _) => GraphLayered.RankMax us :: !nestedRev
          | (SOME "source", _ :: _) => GraphLayered.RankSource us :: !nestedRev
          | (SOME "sink", _ :: _) => GraphLayered.RankSink us :: !nestedRev
          | _ => !nestedRev
        end

      fun walkTop (stmts : DotAst.stmt list, accRev : GraphLayered.rank_constraint list)
          : GraphLayered.rank_constraint list =
        List.foldl (fn (st, acc) =>
          case st of
            DotAst.SubgraphStmt sg => collectSubgraph (1, sg, acc)
          | DotAst.EdgeStmt {head, rest, ...} =>
              let
                fun epSub (DotAst.SubgraphEndpoint sg, a) = collectSubgraph (1, sg, a)
                  | epSub (DotAst.NodeEndpoint _, a) = a
                val acc1 = epSub (head, acc)
              in
                List.foldl (fn ((_, ep), a) => epSub (ep, a)) acc1 rest
              end
          | _ => acc) accRev stmts
    in
      List.rev (walkTop (#stmts ast, []))
    end

  fun parsePortAndCompass (spec : string) : string option * GraphPort.compass option =
    let
      val parts = String.fields (fn c => c = #":") spec
    in
      case parts of
        [a] =>
          (case GraphPort.parseCompass a of
             SOME c => (NONE, SOME c)
           | NONE => (if a = "" then NONE else SOME a, NONE))
      | [a, b] =>
          (case GraphPort.parseCompass b of
             SOME c => (if a = "" then NONE else SOME a, SOME c)
           | NONE => (SOME spec, NONE))
      | _ => (SOME spec, NONE)
    end

  fun compassPortSpec (id : string, comp : GraphPort.compass) : GraphPort.port_spec =
    let
      val (side, ratio) =
        case comp of
          GraphPort.CompassN => (GraphPort.PortNorth, SOME 0.5)
        | GraphPort.CompassNE => (GraphPort.PortNorth, SOME 1.0)
        | GraphPort.CompassE => (GraphPort.PortEast, SOME 0.5)
        | GraphPort.CompassSE => (GraphPort.PortSouth, SOME 1.0)
        | GraphPort.CompassS => (GraphPort.PortSouth, SOME 0.5)
        | GraphPort.CompassSW => (GraphPort.PortSouth, SOME 0.0)
        | GraphPort.CompassW => (GraphPort.PortWest, SOME 0.5)
        | GraphPort.CompassNW => (GraphPort.PortNorth, SOME 0.0)
        | GraphPort.CompassC => (GraphPort.PortFree, NONE)
    in
      {
        id = id,
        side = side,
        order = 0,
        ratio = ratio,
        borderOffsetPt = 0.0,
        localOffset = NONE,
        size = {width = 0.0, height = 0.0}
      }
    end

  (* Filter non-cluster named subgraphs out of visual cluster hierarchy:
     in Graphviz DOT only `cluster*` (case-insensitive) or `cluster=true` are visual clusters. *)
  fun filterVisualClusters (hier : GraphHierarchy.t,
                            clusterNames : string option vector,
                            clusterAttrs : DotAttr.cluster_attrs vector)
      : GraphHierarchy.t * string option vector * DotAttr.cluster_attrs vector * int StringMap.map =
    let
      val nC = GraphHierarchy.clusterCount hier
      val nN = GraphHierarchy.nodeCount hier
    in
      if nC <= 1 then (hier, clusterNames, clusterAttrs, StringMap.empty)
      else
        let
          fun isRealCluster cid =
            if cid = 0 then true
            else
              let
                val nameMatch =
                  if cid < Vector.length clusterNames then
                    case Vector.sub (clusterNames, cid) of
                      SOME nm => startsWith {prefix = "cluster", text = asciiLower nm}
                    | NONE => false
                  else false
                val attrMatch =
                  if cid < Vector.length clusterAttrs then
                    parseOptBoolStrict (findRawAttr (#raw (Vector.sub (clusterAttrs, cid)), "cluster")) = SOME true
                  else false
              in
                nameMatch orelse attrMatch
              end

          val isKeptArr = Array.tabulate (nC, isRealCluster)
          val remapArr = Array.array (nC, 0)
          val newNamesRev = ref ([if Vector.length clusterNames > 0 then Vector.sub (clusterNames, 0) else NONE])
          val newAttrsRev = ref ([if Vector.length clusterAttrs > 0 then Vector.sub (clusterAttrs, 0) else DotAttr.defaultClusterAttrs])
          val keptOldIdsRev = ref ([0] : int list)
          val nameToCidRef = ref (StringMap.empty : int StringMap.map)
          val nextCidRef = ref 1

          (* Pass 1: assign dense IDs to all kept clusters *)
          fun assignKept c =
            if c >= nC then ()
            else
              (if Array.sub (isKeptArr, c) then
                 let
                   val newId = !nextCidRef
                   val () = nextCidRef := newId + 1
                   val () = Array.update (remapArr, c, newId)
                   val nmOpt = if c < Vector.length clusterNames then Vector.sub (clusterNames, c) else NONE
                   val ca = if c < Vector.length clusterAttrs then Vector.sub (clusterAttrs, c) else DotAttr.defaultClusterAttrs
                 in
                   keptOldIdsRev := c :: !keptOldIdsRev;
                   newNamesRev := nmOpt :: !newNamesRev;
                   newAttrsRev := ca :: !newAttrsRev;
                   case nmOpt of
                     SOME nm => nameToCidRef := StringMap.insert (!nameToCidRef, nm, newId)
                   | NONE => ()
                 end
               else ();
               assignKept (c + 1))

          val () = assignKept 1

          fun nearestKeptAncestor (steps : int, cid : int) : int =
            if steps > nC then 0
            else
              case GraphHierarchy.parent (hier, cid) of
                NONE => 0
              | SOME p =>
                  if p < 0 orelse p >= nC then 0
                  else if Array.sub (isKeptArr, p) then Array.sub (remapArr, p)
                  else nearestKeptAncestor (steps + 1, p)

          (* Pass 2: remap dropped subgraphs to nearest kept ancestor & build parent array *)
          fun assignDropped c =
            if c >= nC then ()
            else
              (if not (Array.sub (isKeptArr, c)) then
                 Array.update (remapArr, c, nearestKeptAncestor (0, c))
               else ();
               assignDropped (c + 1))

          val () = assignDropped 1

          val newCount = !nextCidRef
          val keptOldIds = List.rev (!keptOldIdsRev)
          val newParents = Vector.fromList (List.map (fn oldC =>
            if oldC = 0 then NONE else SOME (nearestKeptAncestor (0, oldC))) keptOldIds)
          val newNames = Vector.fromList (List.rev (!newNamesRev))
          val newAttrs = Vector.fromList (List.rev (!newAttrsRev))
          val newNodeClusters = Vector.tabulate (nN, fn u =>
            let val oldC = GraphHierarchy.nodeCluster (hier, u)
            in if oldC >= 0 andalso oldC < nC then Array.sub (remapArr, oldC) else 0 end)
          val newHier =
            GraphHierarchy.fromParentArray {
              clusterCount = newCount,
              clusterParents = newParents,
              nodeClusters = newNodeClusters
            }
        in
          (newHier, newNames, newAttrs, !nameToCidRef)
        end
    end

  (* Merge duplicate parallel and antiparallel edges when `concentrate=true`. *)
  fun concentrateGraph (isDirected : bool, g : (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t)
      : (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t =
    let
      type kept_edge = {src : int, dst : int, ea : DotAttr.edge_attrs}
      val keptArr : kept_edge DynArray.t = DynArray.new (Int.max (8, Graph.edgeCount g), {
        src = 0, dst = 0, ea = DotAttr.defaultEdgeAttrs
      })
      val keyToIdx : int StringTable.table = StringTable.new (Int.max (16, Graph.edgeCount g))

      fun portTag NONE = ""
        | portTag (SOME p) = p

      fun edgeKey (u, v, tp, hp) =
        Int.toString u ^ ":" ^ Int.toString v ^ ":" ^ portTag tp ^ ":" ^ portTag hp

      fun isDefaultForwardDir (dOpt : DotAttr.dir_type option) =
        case dOpt of
          NONE => true
        | SOME DotAttr.DirForward => true
        | _ => false

      fun promoteToBoth (prev : DotAttr.edge_attrs, revEa : DotAttr.edge_attrs) : DotAttr.edge_attrs = {
        style = #style prev,
        color = #color prev,
        fillcolor = #fillcolor prev,
        fontcolor = #fontcolor prev,
        colorscheme = #colorscheme prev,
        fontname = #fontname prev,
        fontsize = #fontsize prev,
        label = #label prev,
        headlabel = #headlabel prev,
        taillabel = #taillabel prev,
        xlabel = #xlabel prev,
        arrowhead = #arrowhead prev,
        arrowtail = (case #arrowtail prev of SOME a => SOME a | NONE => #arrowhead revEa),
        arrowsize = #arrowsize prev,
        dir = SOME DotAttr.DirBoth,
        penwidth = #penwidth prev,
        constraint = #constraint prev,
        minlen = #minlen prev,
        weight = #weight prev,
        lhead = #lhead prev,
        ltail = #ltail prev,
        samehead = #samehead prev,
        sametail = #sametail prev,
        tailport = #tailport prev,
        headport = #headport prev,
        pos = #pos prev,
        lp = #lp prev,
        raw = #raw prev
      }

      val () = List.app (fn (_, info) =>
        let
          val u = #src info
          val v = #dst info
          val ea = #data info
          val tp = #tailport ea
          val hp = #headport ea
        in
          if isDirected then
            let
              val kFwd = edgeKey (u, v, tp, hp)
            in
              case StringTable.find (keyToIdx, kFwd) of
                SOME _ => ()
              | NONE =>
                  let
                    val kRev = edgeKey (v, u, hp, tp)
                  in
                    case (if u <> v then StringTable.find (keyToIdx, kRev) else NONE) of
                      SOME revIdx =>
                        let
                          val prev = DynArray.sub (keptArr, revIdx)
                        in
                          if isDefaultForwardDir (#dir (#ea prev)) andalso isDefaultForwardDir (#dir ea) then
                            DynArray.update (keptArr, revIdx, {
                              src = #src prev, dst = #dst prev,
                              ea = promoteToBoth (#ea prev, ea)
                            })
                          else
                            let val idx = DynArray.length keptArr
                            in
                              StringTable.insert (keyToIdx, kFwd, idx);
                              DynArray.push (keptArr, {src = u, dst = v, ea = ea})
                            end
                        end
                    | NONE =>
                        let val idx = DynArray.length keptArr
                        in
                          StringTable.insert (keyToIdx, kFwd, idx);
                          DynArray.push (keptArr, {src = u, dst = v, ea = ea})
                        end
                  end
            end
          else
            let
              val (a, b, p1, p2) =
                if u <= v then (u, v, tp, hp) else (v, u, hp, tp)
              val k = edgeKey (a, b, p1, p2)
            in
              case StringTable.find (keyToIdx, k) of
                SOME _ => ()
              | NONE =>
                  let val idx = DynArray.length keptArr
                  in
                    StringTable.insert (keyToIdx, k, idx);
                    DynArray.push (keptArr, {src = u, dst = v, ea = ea})
                  end
            end
        end) (Graph.edges g)

      val builder = GraphBuilder.new (Graph.direction g)
      val () = List.app (fn (_, na) => ignore (GraphBuilder.addNode (builder, na))) (Graph.nodes g)
      val () = DynArray.app (fn {src, dst, ea} =>
        ignore (GraphBuilder.addEdge (builder, {src = src, dst = dst, data = ea}))) keptArr
    in
      GraphBuilder.freeze builder
    end

  (* De Casteljau segment splitting and cluster box clipping for `compound=true` (`lhead`/`ltail`). *)
  fun splitSegmentAt (seg : G.segment, t : real) : G.segment * G.segment =
    case seg of
      G.SegLine (a, b) =>
        let val m = G.lerpPt t (a, b)
        in (G.SegLine (a, m), G.SegLine (m, b)) end
    | G.SegQuad (a, b, c) =>
        let
          val ab = G.lerpPt t (a, b)
          val bc = G.lerpPt t (b, c)
          val abc = G.lerpPt t (ab, bc)
        in
          (G.SegQuad (a, ab, abc), G.SegQuad (abc, bc, c))
        end
    | G.SegCubic (a, b, c, d) =>
        let
          val ab = G.lerpPt t (a, b)
          val bc = G.lerpPt t (b, c)
          val cd = G.lerpPt t (c, d)
          val abc = G.lerpPt t (ab, bc)
          val bcd = G.lerpPt t (bc, cd)
          val abcd = G.lerpPt t (abc, bcd)
        in
          (G.SegCubic (a, ab, abc, abcd), G.SegCubic (abcd, bcd, cd, d))
        end
    | G.SegArc _ =>
        let
          val p0 = G.segmentStart seg
          val pm = G.evalSegment (seg, t)
          val p1 = G.segmentEnd seg
        in
          (G.SegLine (p0, pm), G.SegLine (pm, p1))
        end

  fun bisectBoxBoundary (seg : G.segment, box : G.box, startInside : bool) : real =
    let
      fun loop (0, lo, hi) = 0.5 * (lo + hi)
        | loop (k, lo, hi) =
            let
              val mid = 0.5 * (lo + hi)
              val inside = G.containsPoint (box, G.evalSegment (seg, mid))
            in
              if inside = startInside then loop (k - 1, mid, hi)
              else loop (k - 1, lo, mid)
            end
    in
      loop (20, 0.0, 1.0)
    end

  fun clipSegmentsStartToBox (segs : G.segment list, box : G.box) : G.segment list =
    case segs of
      [] => []
    | s0 :: _ =>
        if not (G.containsPoint (box, G.segmentStart s0)) then segs
        else
          let
            fun walk [] = segs
              | walk (s :: rest) =
                  if G.containsPoint (box, G.segmentEnd s) then walk rest
                  else
                    let
                      val t = bisectBoxBoundary (s, box, true)
                      val (_, rightSeg) = splitSegmentAt (s, t)
                    in
                      rightSeg :: rest
                    end
          in
            walk segs
          end

  fun clipSegmentsEndToBox (segs : G.segment list, box : G.box) : G.segment list =
    case List.rev segs of
      [] => []
    | last :: _ =>
        if not (G.containsPoint (box, G.segmentEnd last)) then segs
        else
          let
            fun walkRev [] = segs
              | walkRev (s :: revRest) =
                  if G.containsPoint (box, G.segmentStart s) then walkRev revRest
                  else
                    let
                      val t = bisectBoxBoundary (s, box, false)
                      val (leftSeg, _) = splitSegmentAt (s, t)
                    in
                      List.rev (leftSeg :: revRest)
                    end
          in
            walkRev (List.rev segs)
          end

  fun validateGraphAttrs (ga : DotAttr.graph_attrs) : unit =
    (case #fontsize ga of SOME fs => ignore (checkPosRange ("graph.fontsize", maxFontSizePt, fs)) | NONE => ();
     case #nodesep ga of SOME ns => ignore (checkNonNegRange ("graph.nodesep", maxSepInches, ns)) | NONE => ();
     case #ranksep ga of SOME rs => ignore (checkNonNegRange ("graph.ranksep", maxSepInches, rs)) | NONE => ();
     case #margin ga of
       SOME (mx, my) =>
         (ignore (checkNonNegRange ("graph.margin.x", maxMarginInches, mx));
          ignore (checkNonNegRange ("graph.margin.y", maxMarginInches, my)))
     | NONE => ();
     case #pad ga of
       SOME (px, py) =>
         (ignore (checkNonNegRange ("graph.pad.x", maxMarginInches, px));
          ignore (checkNonNegRange ("graph.pad.y", maxMarginInches, py)))
     | NONE => ();
     case #sep ga of
       SOME (sx, sy) =>
         (ignore (checkFiniteRange ("graph.sep.x", ~maxSepInches, maxSepInches, sx));
          ignore (checkFiniteRange ("graph.sep.y", ~maxSepInches, maxSepInches, sy)))
     | NONE => ();
     case #bb ga of SOME r => ignore (checkRect ("graph.bb", r)) | NONE => ();
     case #lp ga of SOME p => ignore (checkPoint2 ("graph.lp", p)) | NONE => ())

  fun validateNodeAttrs (na : DotAttr.node_attrs) : unit =
    (case #fontsize na of SOME fs => ignore (checkPosRange ("node.fontsize", maxFontSizePt, fs)) | NONE => ();
     case #width na of SOME w => ignore (checkNonNegRange ("node.width", maxSizeInches, w)) | NONE => ();
     case #height na of SOME h => ignore (checkNonNegRange ("node.height", maxSizeInches, h)) | NONE => ();
     case #penwidth na of SOME pw => ignore (checkNonNegRange ("node.penwidth", maxPenWidthPt, pw)) | NONE => ();
     case #margin na of
       SOME (mx, my) =>
         (ignore (checkNonNegRange ("node.margin.x", maxMarginInches, mx));
          ignore (checkNonNegRange ("node.margin.y", maxMarginInches, my)))
     | NONE => ();
     case #pos na of
       SOME p => ignore (checkPoint2 ("node.pos", p))
     | NONE =>
         (case findRawAttr (#raw na, "pos") of
            SOME rawPos =>
              if asciiTrim rawPos <> "" then
                DotError.fail (DotError.AttrError, "invalid node.pos '" ^ rawPos ^ "'")
              else ()
          | NONE => ());
     List.app (fn r => ignore (checkRect ("node.rects", r))) (#rects na))

  fun validateEdgeAttrs (ea : DotAttr.edge_attrs) : unit =
    (case #fontsize ea of SOME fs => ignore (checkPosRange ("edge.fontsize", maxFontSizePt, fs)) | NONE => ();
     case #penwidth ea of SOME pw => ignore (checkNonNegRange ("edge.penwidth", maxPenWidthPt, pw)) | NONE => ();
     case #arrowsize ea of SOME a => ignore (checkNonNegRange ("edge.arrowsize", maxArrowSize, a)) | NONE => ();
     case #weight ea of SOME w => ignore (checkNonNegRange ("edge.weight", maxEdgeWeight, w)) | NONE => ();
     case #minlen ea of SOME ml => ignore (checkIntRange ("edge.minlen", 0, maxMinLen, ml)) | NONE => ();
     case #lp ea of SOME p => ignore (checkPoint2 ("edge.lp", p)) | NONE => ();
     case #pos ea of
       SOME {startPt, endPt, points} =>
         (case startPt of SOME p => ignore (checkPoint2 ("edge.pos.start", p)) | NONE => ();
          case endPt of SOME p => ignore (checkPoint2 ("edge.pos.end", p)) | NONE => ();
          List.app (fn p => ignore (checkPoint2 ("edge.pos", p))) points)
     | NONE => ();
     case #tailport ea of SOME p => ignore (checkPortName ("edge.tailport", p)) | NONE => ();
     case #headport ea of SOME p => ignore (checkPortName ("edge.headport", p)) | NONE => ();
     case #arrowhead ea of
       SOME s =>
         if String.size s > maxArrowSpecBytes then
           DotError.fail (DotError.LimitExceeded, "edge.arrowhead exceeds max length")
         else ()
     | NONE => ();
     case #arrowtail ea of
       SOME s =>
         if String.size s > maxArrowSpecBytes then
           DotError.fail (DotError.LimitExceeded, "edge.arrowtail exceeds max length")
         else ()
     | NONE => ())

  fun validateClusterAttrs (ca : DotAttr.cluster_attrs) : unit =
    (case #fontsize ca of SOME fs => ignore (checkPosRange ("cluster.fontsize", maxFontSizePt, fs)) | NONE => ();
     case #penwidth ca of SOME pw => ignore (checkNonNegRange ("cluster.penwidth", maxPenWidthPt, pw)) | NONE => ();
     case #bb ca of SOME r => ignore (checkRect ("cluster.bb", r)) | NONE => ();
     case #lp ca of SOME p => ignore (checkPoint2 ("cluster.lp", p)) | NONE => ())

  fun fromDotWithBook (book : FontBook.t) (ast : DotAst.graph)
      : (DotAttr.node_attrs, DotAttr.edge_attrs) GraphViz.diagram =
    let
      val conv = DotGraph.toGraphWithLimits vizDotLimits ast
      val g0 = #graph conv
      val hier0 = #hierarchy conv
      val ga = #graphAttrs conv
      val nodeNames = #nodeNames conv
      val nameToNode = #nameToNode conv
      val graphName = Option.getOpt (Option.map DotAst.idValue (#id ast), "G")
      val isDirected = (#kind ast = DotAst.DigraphKind)

      (* Validate graph, node, edge, and cluster attributes up front *)
      val () = validateGraphAttrs ga
      val () = List.app (fn (_, na) => validateNodeAttrs na) (Graph.nodes g0)
      val () = List.app (fn (_, info) => validateEdgeAttrs (#data info)) (Graph.edges g0)
      val () = Vector.app validateClusterAttrs (#clusterAttrs conv)

      (* Apply concentrate=true if requested *)
      val g =
        case #concentrate ga of
          SOME true => concentrateGraph (isDirected, g0)
        | _ => g0

      (* Filter non-cluster named subgraphs out of visual cluster hierarchy *)
      val (hier, clusterNames, clusterAttrs, clusterNameToId) =
        filterVisualClusters (hier0, #clusterNames conv, #clusterAttrs conv)

      (* Rankdir needed early for record/Mrecord orientation *)
      val lRankdir =
        case #rankdir ga of
          NONE => GraphLayered.RankTB
        | SOME DotAttr.RankTB => GraphLayered.RankTB
        | SOME DotAttr.RankBT => GraphLayered.RankBT
        | SOME DotAttr.RankLR => GraphLayered.RankLR
        | SOME DotAttr.RankRL => GraphLayered.RankRL

      (* Build theme from GraphTheme.graphviz with DOT graph overrides *)
      val baseGTheme = GraphTheme.graphviz
      val baseVTheme = #base baseGTheme
      val bg = getOpt (#bgcolor ga, #background baseVTheme)
      val fg = getOpt (#fontcolor ga, #foreground baseVTheme)
      val lblSize =
        case #fontsize ga of
          SOME fs => fs
        | NONE => #labelSizePt baseGTheme
      val typeface =
        case #fontname ga of
          NONE => #typeface baseVTheme
        | SOME fnm =>
            {
              prose = {
                families = [fnm, "Latin Modern Roman", "DejaVu Sans"],
                weight = #weight (#prose (#typeface baseVTheme)),
                slant = #slant (#prose (#typeface baseVTheme)),
                stretch = #stretch (#prose (#typeface baseVTheme)),
                monospace = #monospace (#prose (#typeface baseVTheme))
              },
              mathFamily = #mathFamily (#typeface baseVTheme),
              scaleMathToExHeight = #scaleMathToExHeight (#typeface baseVTheme)
            }

      (* Scale arrowSizePt if edges specify arrowsize *)
      val firstArrowSize =
        List.foldl (fn ((_, info), acc) =>
          case acc of
            SOME _ => acc
          | NONE => #arrowsize (#data info)) NONE (Graph.edges g)
      val arrowSizePt =
        case firstArrowSize of
          SOME mult =>
            if mult > 0.0 then Real.min (200.0, #arrowSizePt baseGTheme * mult)
            else #arrowSizePt baseGTheme
        | NONE => #arrowSizePt baseGTheme

      val baseVTheme' : VizTheme.t = {
        name = #name baseVTheme,
        background = bg,
        surface = bg,
        foreground = fg,
        mutedForeground = #mutedForeground baseVTheme,
        borderColor = #borderColor baseVTheme,
        typeface = typeface,
        titleSizePt = #titleSizePt baseVTheme,
        subtitleSizePt = #subtitleSizePt baseVTheme,
        labelSizePt = lblSize,
        smallSizePt = Real.max (6.5, lblSize * 0.85),
        palette = #palette baseVTheme,
        colormap = #colormap baseVTheme,
        divergingColormap = #divergingColormap baseVTheme
      }
      val theme : GraphTheme.t = {
        base = baseVTheme',
        nodeFill = #nodeFill baseGTheme,
        nodeStroke = #nodeStroke baseGTheme,
        nodeStrokeWidthPt = #nodeStrokeWidthPt baseGTheme,
        nodeShape = #nodeShape baseGTheme,
        nodePaddingPt = #nodePaddingPt baseGTheme,
        nodeCornerRadiusPt = #nodeCornerRadiusPt baseGTheme,
        nodeShadow = #nodeShadow baseGTheme,
        edgeStroke = #edgeStroke baseGTheme,
        edgeWidthPt = #edgeWidthPt baseGTheme,
        edgeDash = #edgeDash baseGTheme,
        arrowSizePt = arrowSizePt,
        clusterFill = #clusterFill baseGTheme,
        clusterStroke = #clusterStroke baseGTheme,
        clusterStrokeWidthPt = #clusterStrokeWidthPt baseGTheme,
        clusterDash = #clusterDash baseGTheme,
        clusterCornerRadiusPt = #clusterCornerRadiusPt baseGTheme,
        portFill = #portFill baseGTheme,
        portStroke = #portStroke baseGTheme,
        portSizePt = #portSizePt baseGTheme,
        labelColor = fg,
        labelSizePt = lblSize,
        edgeLabelColor = fg,
        edgeLabelSizePt = Real.max (6.5, lblSize * 0.85),
        labelHaloColor = #labelHaloColor baseGTheme
      }

      (* Precompute node shapes, HTML <TABLE> custom draws, record ports, and sizes *)
      type prepared_node = {
        shape : GraphShape.t,
        size : G.size option,
        fill : Color.t,
        stroke : Color.t,
        labelText : string option,
        ports : (string * G.vec) list,
        portMap : G.vec StringMap.map
      }

      fun buildPortMap (pts : (string * G.vec) list) : G.vec StringMap.map =
        List.foldl (fn ((pid, v), pm) =>
          case StringMap.find (pm, pid) of
            SOME _ => pm
          | NONE => StringMap.insert (pm, pid, v)) StringMap.empty pts

      val nodePrep : prepared_node IntMap.map =
        List.foldl (fn ((u, na : DotAttr.node_attrs), m) =>
          let
            val nName =
              if u >= 0 andalso u < Vector.length nodeNames then Vector.sub (nodeNames, u)
              else "n" ^ Int.toString u
            val isInvis = List.exists (fn s => s = DotAttr.StyleInvis) (#style na)
            val isFilled = List.exists (fn s => s = DotAttr.StyleFilled) (#style na)
            val isZeroPen =
              case #penwidth na of SOME pw => pw <= 0.0 | NONE => false
            val (baseShp, periph) = mapDotShape na
            val strokeC =
              if isInvis orelse isZeroPen orelse periph = 0 then Color.transparent
              else getOpt (#color na, #nodeStroke theme)
            val fillC =
              if isInvis then Color.transparent
              else if isFilled then
                case #fillcolor na of
                  SOME fc => fc
                | NONE => getOpt (#color na, #nodeFill theme)
              else
                getOpt (#fillcolor na, #nodeFill theme)
            val textC =
              if isInvis then Color.transparent
              else getOpt (#fontcolor na, #labelColor theme)
            val nFontSz =
              case #fontsize na of
                SOME s => s
              | NONE => #labelSizePt theme
            val nodeScheme =
              case #colorscheme na of
                SOME s => SOME s
              | NONE => #colorscheme ga
            val isFixedSize =
              case parseOptBoolStrict (findRawAttr (#raw na, "fixedsize")) of
                SOME b => b
              | NONE => false

            val explicitW = Option.map (fn w => Real.max (6.0, w * 72.0)) (#width na)
            val explicitH = Option.map (fn h => Real.max (6.0, h * 72.0)) (#height na)

            fun applyExplicitSize ({width, height} : G.size) : G.size =
              {
                width =
                  case explicitW of
                    SOME ew => if isFixedSize then ew else Real.max (ew, width)
                  | NONE => width,
                height =
                  case explicitH of
                    SOME eh => if isFixedSize then eh else Real.max (eh, height)
                  | NONE => height
              }

            fun scalePorts (origSz : G.size, finalSz : G.size, pts : (string * G.vec) list)
                : (string * G.vec) list =
              let
                val sx = if #width origSz > 1.0e~6 then #width finalSz / #width origSz else 1.0
                val sy = if #height origSz > 1.0e~6 then #height finalSz / #height origSz else 1.0
              in
                if Real.abs (sx - 1.0) <= 1.0e~6 andalso Real.abs (sy - 1.0) <= 1.0e~6 then pts
                else List.map (fn (pid, v) => (pid, G.vec (#dx v * sx, #dy v * sy))) pts
              end

            val (padX, padY) =
              case #margin na of
                SOME (mx, my) => (mx * 72.0, my * 72.0)
              | NONE => (#nodePaddingPt theme, 0.8 * #nodePaddingPt theme)

            val (shp, szOpt, lblOpt, portsList) =
              case #label na of
                SOME (DotAttr.HtmlLabel (DotHtml.Table (tbl as DotHtml.TableNode {attrs = tAttrs, ...}))) =>
                  let
                    val dt = htmlToDrawTable {
                      table = tbl,
                      defaultFontSizePt = nFontSz,
                      defaultColor = textC,
                      defaultFill = if isFilled then SOME fillC else #fillcolor na,
                      colorscheme = nodeScheme
                    }
                    val res = DrawTable.layout {
                      book = book,
                      typeface = #typeface (#base theme),
                      defaultSizePt = nFontSz,
                      table = dt
                    }
                    val b = #bounds res
                    val origSz : G.size = {
                      width = Real.max (12.0, #maxX b - #minX b),
                      height = Real.max (12.0, #maxY b - #minY b)
                    }
                    val finalSz = applyExplicitSize origSz
                    val c = G.boxCenter b
                    val cellPts = List.map (fn (pid, pBox) =>
                      let
                        val _ = checkPortName ("html.td", pid)
                        val pc = G.boxCenter pBox
                      in (pid, G.vec (#x pc - #x c, #y pc - #y c)) end) (#ports res)
                    val tblPort =
                      case #port tAttrs of
                        SOME tp =>
                          let val _ = checkPortName ("html.table", tp)
                          in [(tp, G.vec (0.0, 0.0))] end
                      | NONE => []
                    val pts = scalePorts (origSz, finalSz, cellPts @ tblPort)
                    val contours =
                      if #cornerRadiusPt dt > 0.5 then
                        P.roundedRect (b, #cornerRadiusPt dt, #cornerRadiusPt dt)
                      else P.rect b
                    val customShp = GraphShape.CustomDraw {
                      bounds = b,
                      node = if isInvis then Draw.Empty else #node res,
                      contours = contours
                    }
                  in
                    (customShp, SOME finalSz, NONE, pts)
                  end
              | SOME (DotAttr.HtmlLabel (hLbl as DotHtml.Inline _)) =>
                  let
                    val txt = if isInvis then "" else DotHtml.toPlainText hLbl
                    val szOpt0 =
                      case (explicitW, explicitH) of
                        (NONE, NONE) => NONE
                      | _ => SOME {width = getOpt (explicitW, 44.0), height = getOpt (explicitH, 28.0)}
                  in
                    (baseShp, szOpt0, if txt = "" then NONE else SOME txt, [])
                  end
              | SOME (DotAttr.TextLabel rawS) =>
                  if isTableDotShape baseShp then
                    let
                      val expandedRec = expandRecordLabel {
                        label = rawS, nodeName = nName, graphName = graphName
                      }
                      val preparedRec = validateAndPrepareRecordLabel (lRankdir, expandedRec)
                      val tbl = GraphShape.layoutTableShape {
                        shape = baseShp,
                        book = book,
                        typeface = #typeface (#base theme),
                        fontSizePt = nFontSz,
                        label = preparedRec,
                        fill = SOME fillC,
                        stroke = strokeC,
                        strokeWidthPt = #nodeStrokeWidthPt theme,
                        textColor = textC
                      }
                      val origSz = #size tbl
                      val finalSz = applyExplicitSize origSz
                      val rawPts = List.map (fn (pid, pBox) =>
                        let
                          val _ = checkPortName ("record", pid)
                          val pc = G.boxCenter pBox
                        in (pid, G.vec (#x pc - 0.5 * #width origSz, #y pc - 0.5 * #height origSz)) end) (#ports tbl)
                      val pts = scalePorts (origSz, finalSz, rawPts)
                    in
                      (baseShp, SOME finalSz, if isInvis then NONE else SOME preparedRec, pts)
                    end
                  else
                    let
                      val cleanTxt =
                        if isInvis then ""
                        else expandDotLabel {
                          label = rawS, nodeName = nName, edgeName = "",
                          graphName = graphName, tailName = "", headName = ""
                        }
                      val szOpt0 =
                        case (explicitW, explicitH, #margin na) of
                          (NONE, NONE, NONE) => NONE
                        | _ =>
                            let
                              val meas = GraphLabel.measureText {
                                book = book, typeface = #typeface (#base theme),
                                fontSizePt = nFontSz, maxWidthPt = NONE
                              } cleanTxt
                            in
                              SOME (applyExplicitSize {
                                width = Real.max (34.0, #width meas + 2.0 * padX),
                                height = Real.max (22.0, #height meas + 2.0 * padY)
                              })
                            end
                    in
                      (baseShp, szOpt0, if cleanTxt = "" then NONE else SOME cleanTxt, [])
                    end
              | NONE =>
                  let
                    val defaultTxt =
                      if isInvis then NONE
                      else
                        case baseShp of
                          GraphShape.Point => NONE
                        | _ => SOME nName
                    val szOpt0 =
                      case baseShp of
                        GraphShape.Point =>
                          SOME (applyExplicitSize {width = 8.0, height = 8.0})
                      | _ =>
                          (case (explicitW, explicitH) of
                             (NONE, NONE) => NONE
                           | _ => SOME {width = getOpt (explicitW, 44.0), height = getOpt (explicitH, 28.0)})
                  in
                    (baseShp, szOpt0, defaultTxt, [])
                  end
          in
            IntMap.insert (m, u, {
              shape = shp,
              size = szOpt,
              fill = fillC,
              stroke = strokeC,
              labelText = lblOpt,
              ports = portsList,
              portMap = buildPortMap portsList
            })
          end) IntMap.empty (Graph.nodes g)

      (* Build per-node referenced ports in O(E log P) using StringSet *)
      val nodeReferencedPorts : (StringSet.set * string list) IntMap.map =
        List.foldl (fn ((_, info), m) =>
          let
            val ea : DotAttr.edge_attrs = #data info
            fun add (u, SOME p, mp) =
                  let
                    val (seen, revList) = Option.getOpt (IntMap.find (mp, u), (StringSet.empty, []))
                  in
                    if StringSet.member (seen, p) then mp
                    else
                      let
                        val seen' = StringSet.add (seen, p)
                      in
                        if StringSet.size seen' > maxPortsPerNode then
                          DotError.fail (DotError.LimitExceeded,
                            "ports on node exceed limit " ^ Int.toString maxPortsPerNode)
                        else IntMap.insert (mp, u, (seen', p :: revList))
                      end
                  end
              | add (_, NONE, mp) = mp
          in
            add (#dst info, #headport ea, add (#src info, #tailport ea, m))
          end) IntMap.empty (Graph.edges g)

      (* Precompute per-node port configs once in O(N + P log P) *)
      val nodePortCfgMap : GraphLayered.node_port_config IntMap.map =
        List.foldl (fn ((u, _), m) =>
          let
            val (tablePorts, tablePortMap) =
              case IntMap.find (nodePrep, u) of
                SOME pr => (#ports pr, #portMap pr)
              | NONE => ([], StringMap.empty)
            val refPorts =
              case IntMap.find (nodeReferencedPorts, u) of
                SOME (_, revList) => List.rev revList
              | NONE => []
          in
            if List.null tablePorts andalso List.null refPorts then m
            else
              let
                val specsRev = ref ([] : GraphPort.port_spec list)
                val seenIds = ref StringSet.empty
                val hasFixedPos = ref false
                val hasFixedRatio = ref false

                fun addSpec (sp : GraphPort.port_spec) =
                  if StringSet.member (!seenIds, #id sp) then ()
                  else
                    (seenIds := StringSet.add (!seenIds, #id sp);
                     if StringSet.size (!seenIds) > maxPortsPerNode then
                       DotError.fail (DotError.LimitExceeded,
                         "ports on node exceed limit " ^ Int.toString maxPortsPerNode)
                     else specsRev := sp :: !specsRev)

                val () = List.app (fn (pid, offVec) =>
                  (hasFixedPos := true;
                   addSpec {
                     id = pid,
                     side = GraphPort.PortFree,
                     order = 0,
                     ratio = NONE,
                     borderOffsetPt = 0.0,
                     localOffset = SOME offVec,
                     size = {width = 0.0, height = 0.0}
                   })) tablePorts

                val () = List.app (fn rawP =>
                  if StringSet.member (!seenIds, rawP) then ()
                  else
                    let
                      val (pidOpt, compOpt) = parsePortAndCompass rawP
                      val matchedLocal =
                        case pidOpt of
                          SOME pid => StringMap.find (tablePortMap, pid)
                        | NONE => NONE
                    in
                      case (matchedLocal, compOpt) of
                        (SOME offVec, _) =>
                          (hasFixedPos := true;
                           addSpec {
                             id = rawP,
                             side = GraphPort.PortFree,
                             order = 0,
                             ratio = NONE,
                             borderOffsetPt = 0.0,
                             localOffset = SOME offVec,
                             size = {width = 0.0, height = 0.0}
                           })
                      | (NONE, SOME comp) =>
                          (hasFixedRatio := true;
                           addSpec (compassPortSpec (rawP, comp)))
                      | (NONE, NONE) =>
                          addSpec (GraphPort.defaultSpec rawP)
                    end) refPorts

                val specs = List.rev (!specsRev)
              in
                if List.null specs then m
                else
                  let
                    val cMode =
                      if !hasFixedPos then GraphPort.PortsFixedPos
                      else if !hasFixedRatio then GraphPort.PortsFixedRatio
                      else GraphPort.PortsFree
                  in
                    IntMap.insert (m, u, {constraint = cMode, ports = specs})
                  end
              end
          end) IntMap.empty (Graph.nodes g)

      fun resolveNodePortCfg (u : Graph.node_id) : GraphLayered.node_port_config option =
        IntMap.find (nodePortCfgMap, u)

      (* Precompute edge layout metadata (`weight`, `minlen`, `constraint=false`, `lhead`/`ltail`) *)
      val unconstrainedEdges : IntSet.set =
        List.foldl (fn ((eid, info), s) =>
          case #constraint (#data info) of
            SOME false => IntSet.add (s, eid)
          | _ => s) IntSet.empty (Graph.edges g)

      val edgePortCfgMap : GraphLayered.edge_port_config IntMap.map =
        List.foldl (fn ((eid, info), m) =>
          let
            val ea = #data info
            val w = getOpt (#weight ea, 1.0)
            val ml =
              case #constraint ea of
                SOME false => 0
              | _ => Int.max (0, getOpt (#minlen ea, 1))
          in
            IntMap.insert (m, eid, {
              srcPort = #tailport ea,
              dstPort = #headport ea,
              weight = if w > 0.0 then w else 1.0,
              minLen = ml
            })
          end) IntMap.empty (Graph.edges g)

      fun resolveEdgePortCfg (eid : Graph.edge_id) : GraphLayered.edge_port_config option =
        IntMap.find (edgePortCfgMap, eid)

      val hasAnyPortOrEdgeAttr =
        not (IntMap.isEmpty nodePortCfgMap)
        orelse List.exists (fn (_, info) =>
          let val ea = #data info
          in
            Option.isSome (#weight ea)
            orelse Option.isSome (#minlen ea)
            orelse Option.isSome (#constraint ea)
            orelse Option.isSome (#tailport ea)
            orelse Option.isSome (#headport ea)
          end) (Graph.edges g)

      val isCompound = (#compound ga = SOME true)
      val edgeLogicalClusters : (int option * int option) IntMap.map =
        if not isCompound then IntMap.empty
        else
          List.foldl (fn ((eid, info), m) =>
            let
              val ea = #data info
              val ltailCid = Option.mapPartial (fn nm => StringMap.find (clusterNameToId, nm)) (#ltail ea)
              val lheadCid = Option.mapPartial (fn nm => StringMap.find (clusterNameToId, nm)) (#lhead ea)
            in
              case (ltailCid, lheadCid) of
                (NONE, NONE) => m
              | pair => IntMap.insert (m, eid, pair)
            end) IntMap.empty (Graph.edges g)
      val hasCompoundClips = not (IntMap.isEmpty edgeLogicalClusters)

      val lNodesep =
        case #nodesep ga of
          SOME ns => Real.max (4.0, ns * 72.0)
        | NONE => #nodesepPt GraphLayered.defaultOptions

      val lRanksep =
        case #ranksep ga of
          SOME rs => Real.max (6.0, rs * 72.0)
        | NONE => #ranksepPt GraphLayered.defaultOptions

      val lEdgeRouter =
        case #splines ga of
          SOME DotAttr.SplinesOrtho => GraphLayered.RouteOrthogonal
        | SOME DotAttr.SplinesLine => GraphLayered.RoutePolyline
        | SOME DotAttr.SplinesPolyline => GraphLayered.RoutePolyline
        | _ => GraphLayered.RouteSpline

      val rankCs = extractRankConstraints (ast, nameToNode)
      val hasClusters = GraphHierarchy.clusterCount hier > 1

      val baseL = GraphLayered.defaultOptions

      val routeOptsForHook : GraphLayered.options = {
        rankdir = lRankdir,
        cycleBreaker = #cycleBreaker baseL,
        rankAssigner = #rankAssigner baseL,
        crossingMinimizer = #crossingMinimizer baseL,
        coordAssigner = #coordAssigner baseL,
        edgeRouter = lEdgeRouter,
        nodesepPt = lNodesep,
        ranksepPt = lRanksep,
        clusterPaddingPt = #clusterPaddingPt baseL,
        defaultNodeSize = #defaultNodeSize baseL,
        defaultNodeShape = #defaultNodeShape baseL,
        nodeSize = #nodeSize baseL,
        nodeShape = #nodeShape baseL,
        nodePorts = resolveNodePortCfg,
        edgePorts = resolveEdgePortCfg,
        rankConstraints = rankCs,
        hierarchy = if hasClusters then SOME hier else NONE,
        hyperedges = #hyperedges baseL,
        swimlaneOrientation = #swimlaneOrientation baseL,
        swimlanes = #swimlanes baseL,
        limits = #limits baseL,
        crossingPasses = #crossingPasses baseL,
        phaseHooks = GraphLayered.defaultHooks
      }

      val hasUnconstrained = not (IntSet.isEmpty unconstrainedEdges)

      val layeredHooks : GraphLayered.phase_hooks = {
        onCycleBreak =
          if not hasUnconstrained then NONE
          else
            SOME (fn (tg : GraphLayered.topo_graph) =>
              let
                val (uncon, con) = List.partition (fn (e : GraphLayered.topo_edge) =>
                  IntSet.member (unconstrainedEdges, #edge e)) (#edges tg)
                val cyc0 = GraphLayered.breakCycles (#cycleBreaker baseL) {
                  nodes = #nodes tg, edges = con
                }
              in
                {
                  reversedEdges = #reversedEdges cyc0,
                  dagEdges = #dagEdges cyc0 @ uncon
                }
              end),
        onRankAssign =
          if not hasUnconstrained then NONE
          else
            SOME (fn (tg : GraphLayered.topo_graph, cyc : GraphLayered.cycle_result) =>
              let
                val conEdges = List.filter (fn (e : GraphLayered.topo_edge) =>
                  not (IntSet.member (unconstrainedEdges, #edge e))) (#edges tg)
                val conDag = List.filter (fn (e : GraphLayered.topo_edge) =>
                  not (IntSet.member (unconstrainedEdges, #edge e))) (#dagEdges cyc)
                val rr0 = GraphLayered.assignRanks (#rankAssigner baseL) rankCs (
                  {nodes = #nodes tg, edges = conEdges},
                  {reversedEdges = #reversedEdges cyc, dagEdges = conDag}
                )
                (* GraphLayered's network-simplex ranker shifts all components globally,
                   which can bottom-align isolated/shorter constrained components (e.g.
                   a node whose only incident edge has constraint=false). When no global
                   min/source/max/sink anchor constraint is active, normalize each weakly
                   connected component of (conDag U RankSame) so its minimum rank is 0. *)
                val hasAnchor = List.exists (fn rc =>
                  case rc of
                    GraphLayered.RankMin (_ :: _) => true
                  | GraphLayered.RankSource (_ :: _) => true
                  | GraphLayered.RankMax (_ :: _) => true
                  | GraphLayered.RankSink (_ :: _) => true
                  | _ => false) rankCs
                val nodesList = #nodes tg
              in
                if hasAnchor orelse List.null nodesList then rr0
                else
                  let
                    val nodeVec = Vector.fromList nodesList
                    val n = Vector.length nodeVec
                    val nodeToIdx =
                      let
                        fun build (i, m) =
                          if i >= n then m
                          else build (i + 1, IntMap.insert (m, Vector.sub (nodeVec, i), i))
                      in
                        build (0, IntMap.empty)
                      end
                    val parent = Array.tabulate (n, fn i => i)
                    val ufRank = Array.array (n, 0)
                    fun find i0 =
                      let
                        fun loop i =
                          let val p = Array.sub (parent, i)
                          in
                            if p = i then i
                            else
                              let val gp = Array.sub (parent, p)
                              in
                                Array.update (parent, i, gp);
                                loop gp
                              end
                          end
                      in
                        loop i0
                      end
                    fun union (a, b) =
                      let
                        val ra = find a
                        val rb = find b
                      in
                        if ra = rb then ()
                        else
                          let
                            val ka = Array.sub (ufRank, ra)
                            val kb = Array.sub (ufRank, rb)
                          in
                            if ka < kb then Array.update (parent, ra, rb)
                            else if ka > kb then Array.update (parent, rb, ra)
                            else (Array.update (parent, rb, ra); Array.update (ufRank, ra, ka + 1))
                          end
                      end
                    val () = List.app (fn (e : GraphLayered.topo_edge) =>
                      case (IntMap.find (nodeToIdx, #src e), IntMap.find (nodeToIdx, #dst e)) of
                        (SOME iu, SOME iv) => union (iu, iv)
                      | _ => ()) conDag
                    val () = List.app (fn rc =>
                      case rc of
                        GraphLayered.RankSame us =>
                          (case List.mapPartial (fn u => IntMap.find (nodeToIdx, u)) us of
                             i0 :: rest => List.app (fn iu => union (i0, iu)) rest
                           | [] => ())
                      | _ => ()) rankCs
                    val rankArr = Array.array (n, 0)
                    val () = List.app (fn (u, r) =>
                      case IntMap.find (nodeToIdx, u) of
                        SOME iu => Array.update (rankArr, iu, r)
                      | NONE => ()) (#ranks rr0)
                    val hasCompMin = Array.array (n, false)
                    val compMin = Array.array (n, 0)
                    val () =
                      let
                        fun scan i =
                          if i >= n then ()
                          else
                            let
                              val rep = find i
                              val r = Array.sub (rankArr, i)
                            in
                              if not (Array.sub (hasCompMin, rep)) orelse r < Array.sub (compMin, rep) then
                                (Array.update (hasCompMin, rep, true);
                                 Array.update (compMin, rep, r))
                              else ();
                              scan (i + 1)
                            end
                      in
                        scan 0
                      end
                    val maxR = ref 0
                    val newRanks = List.map (fn (u, r) =>
                      case IntMap.find (nodeToIdx, u) of
                        SOME iu =>
                          let
                            val rep = find iu
                            val nr = Int.max (0, r - Array.sub (compMin, rep))
                          in
                            if nr > !maxR then maxR := nr else ();
                            (u, nr)
                          end
                      | NONE =>
                          (if r > !maxR then maxR := r else ();
                           (u, r))) (#ranks rr0)
                  in
                    {ranks = newRanks, maxRank = !maxR}
                  end
              end),
        onCrossingMin = NONE,
        onCoordAssign = NONE,
        onEdgeRoute =
          if not hasCompoundClips then NONE
          else
            SOME (fn (tg, cyc, ord, cr : GraphLayered.coord_result) =>
              let
                val baseEdges = GraphLayered.routeEdges lEdgeRouter routeOptsForHook (tg, cyc, ord, cr)
                val clusBoxMap = Vector.foldl (fn (cg : GraphGeom.cluster_geom, m) =>
                  IntMap.insert (m, #cluster cg, #box cg)) IntMap.empty (#clusters cr)
              in
                Vector.map (fn (eg : GraphGeom.edge_geom) =>
                  case IntMap.find (edgeLogicalClusters, #edge eg) of
                    NONE => eg
                  | SOME (ltailOpt, lheadOpt) =>
                      let
                        val segs1 =
                          case Option.mapPartial (fn cid => IntMap.find (clusBoxMap, cid)) ltailOpt of
                            SOME b => clipSegmentsStartToBox (#segments eg, b)
                          | NONE => #segments eg
                        val segs2 =
                          case Option.mapPartial (fn cid => IntMap.find (clusBoxMap, cid)) lheadOpt of
                            SOME b => clipSegmentsEndToBox (segs1, b)
                          | NONE => segs1
                      in
                        {
                          edge = #edge eg,
                          segments = segs2,
                          bendPoints = #bendPoints eg,
                          junctionPoints = #junctionPoints eg,
                          srcPort = #srcPort eg,
                          dstPort = #dstPort eg
                        }
                      end) baseEdges
              end)
      }

      val layeredOpts : GraphLayered.options = {
        rankdir = lRankdir,
        cycleBreaker = #cycleBreaker baseL,
        rankAssigner = #rankAssigner baseL,
        crossingMinimizer = #crossingMinimizer baseL,
        coordAssigner = #coordAssigner baseL,
        edgeRouter = lEdgeRouter,
        nodesepPt = lNodesep,
        ranksepPt = lRanksep,
        clusterPaddingPt = #clusterPaddingPt baseL,
        defaultNodeSize = #defaultNodeSize baseL,
        defaultNodeShape = #defaultNodeShape baseL,
        nodeSize = #nodeSize baseL,
        nodeShape = #nodeShape baseL,
        nodePorts = #nodePorts baseL,
        edgePorts = #edgePorts baseL,
        rankConstraints = #rankConstraints baseL,
        hierarchy = #hierarchy baseL,
        hyperedges = #hyperedges baseL,
        swimlaneOrientation = #swimlaneOrientation baseL,
        swimlanes = #swimlanes baseL,
        limits = #limits baseL,
        crossingPasses = #crossingPasses baseL,
        phaseHooks = layeredHooks
      }

      (* Check for pinned / precomputed positions *)
      val pinnedNodes = List.foldr (fn ((u, na : DotAttr.node_attrs), acc) =>
        case #pos na of
          NONE => acc
        | SOME {x, y} =>
            let
              val isBang =
                case findRawAttr (#raw na, "pos") of
                  SOME rawPos =>
                    let val tr = asciiTrim rawPos
                    in String.size tr > 0 andalso String.sub (tr, String.size tr - 1) = #"!" end
                | NONE => false
            in
              if isBang then (u, G.pt (x, ~y)) :: acc else acc
            end) [] (Graph.nodes g)

      val layoutName = Option.map asciiLower (#layout ga)
      val baseForce = GraphForce.defaultOptions
      val hasLayeredOnlyAttrs =
        Option.isSome (#rankdir ga) orelse Option.isSome (#nodesep ga)
        orelse Option.isSome (#ranksep ga) orelse not (List.null rankCs)
        orelse hasClusters orelse hasCompoundClips
      val engine =
        case layoutName of
          SOME "dot" => GraphViz.LayoutLayered layeredOpts
        | SOME "neato" =>
            let
              val modeStr = Option.map asciiLower (findRawAttr (#raw ga, "mode"))
              val alg =
                case modeStr of
                  SOME "major" => GraphForce.StressMajorization
                | SOME "ipsep" => GraphForce.IpsepCola
                | _ => GraphForce.KamadaKawai
            in
              GraphViz.LayoutForce (GraphForce.withAlgorithm alg baseForce)
            end
        | SOME "fdp" => GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.ClusterOrganic baseForce)
        | SOME "sfdp" => GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.YifanHuSfdp baseForce)
        | SOME "twopi" => GraphViz.LayoutTree GraphTree.defaultRadialOptions
        | SOME "circo" => GraphViz.LayoutCircular GraphCircular.defaultCircoOptions
        | SOME "osage" => GraphViz.LayoutHierarchy GraphHierarchyLayout.defaultOsageOptions
        | SOME "patchwork" => GraphViz.LayoutHierarchy GraphHierarchyLayout.defaultOptions
        | _ =>
            if not (List.null pinnedNodes) andalso not hasLayeredOnlyAttrs then
              GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.StressMajorization baseForce)
            else if hasLayeredOnlyAttrs orelse isDirected then
              GraphViz.LayoutLayered layeredOpts
            else
              GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.StressMajorization baseForce)

      (* Build diagram fluently *)
      val d0 = GraphViz.diagram g
      val d1 = GraphViz.withTheme theme d0
      val d2 = GraphViz.withLayout engine d1
      val d3 = if hasClusters then GraphViz.withClusters hier d2 else d2
      val d4 =
        if List.null rankCs then d3
        else GraphViz.withConstraints {rankConstraints = rankCs, forceConstraints = []} d3
      val d5 =
        if hasAnyPortOrEdgeAttr then
          GraphViz.withPorts {nodePorts = resolveNodePortCfg, edgePorts = resolveEdgePortCfg} d4
        else d4
      val d6 = if List.null pinnedNodes then d5 else GraphViz.withPinned pinnedNodes d5

      val d7 =
        case #splines ga of
          NONE => d6
        | SOME sp =>
            let
              val rBase = GraphRoute.defaultOptions
              val rModeOpt =
                case sp of
                  DotAttr.SplinesNone => SOME GraphRoute.RouteStraight
                | DotAttr.SplinesLine => SOME GraphRoute.RouteStraight
                | DotAttr.SplinesPolyline => SOME GraphRoute.RouteVisibility
                | DotAttr.SplinesCurved => SOME GraphRoute.RouteCurved
                | DotAttr.SplinesOrtho => SOME GraphRoute.RouteOrthoChannel
                | DotAttr.SplinesSpline => NONE
                | DotAttr.SplinesCompound =>
                    if hasCompoundClips then NONE else SOME GraphRoute.RouteFunnelSpline
            in
              case rModeOpt of
                NONE => d6
              | SOME rm =>
                  let
                    val rOpts : GraphRoute.options = {
                      mode = rm,
                      curved = #curved rBase,
                      edgeCurve = #edgeCurve rBase,
                      selfLoop = #selfLoop rBase,
                      edgeSelfLoop = #edgeSelfLoop rBase,
                      fanSpacingPt = #fanSpacingPt rBase,
                      obstaclePaddingPt = #obstaclePaddingPt rBase,
                      portStubPt = #portStubPt rBase,
                      bendPenaltyPt = #bendPenaltyPt rBase,
                      crossingPenaltyPt = #crossingPenaltyPt rBase,
                      splineTension = #splineTension rBase,
                      clipEndpoints = #clipEndpoints rBase,
                      edgePorts = fn eid =>
                        (case resolveEdgePortCfg eid of
                           SOME ep => SOME (#srcPort ep, #dstPort ep)
                         | NONE => NONE),
                      limits = #limits rBase
                    }
                  in
                    GraphViz.withRouting rOpts d6
                  end
            end

      val d8 =
        case #overlap ga of
          NONE => d7
        | SOME ov =>
            let
              val ovOpt =
                case ov of
                  DotAttr.OverlapTrue => NONE
                | DotAttr.OverlapFalse => SOME GraphOverlap.OverlapVpsc
                | DotAttr.OverlapScale => SOME GraphOverlap.OverlapFta
                | DotAttr.OverlapPrism => SOME GraphOverlap.OverlapPrism
                | DotAttr.OverlapVoronoi => SOME GraphOverlap.OverlapPrism
                | DotAttr.OverlapCompress => SOME GraphOverlap.CompactionSpore
                | DotAttr.OverlapCustom s =>
                    (case asciiLower s of
                       "noverlap" => SOME GraphOverlap.OverlapNoverlap
                     | "vpsc" => SOME GraphOverlap.OverlapVpsc
                     | "fta" => SOME GraphOverlap.OverlapFta
                     | "prism" => SOME GraphOverlap.OverlapPrism
                     | "spore" => SOME GraphOverlap.CompactionSpore
                     | _ => NONE)
            in
              case ovOpt of
                NONE => d7
              | SOME alg => GraphViz.withOverlap (GraphOverlap.withAlgorithm alg GraphOverlap.defaultOptions) d7
            end

      val d9 =
        case #label ga of
          NONE => d8
        | SOME (DotAttr.TextLabel s) =>
            let
              val clean = expandDotLabel {
                label = s, nodeName = "", edgeName = "",
                graphName = graphName, tailName = "", headName = ""
              }
            in
              if clean = "" then d8 else GraphViz.withTitle clean d8
            end
        | SOME (DotAttr.HtmlLabel h) =>
            let val txt = DotHtml.toPlainText h
            in if txt = "" then d8 else GraphViz.withTitle txt d8 end

      (* Node callbacks *)
      val d10 =
        GraphViz.withNodeShape (fn (u, _) =>
          case IntMap.find (nodePrep, u) of
            SOME pr => #shape pr
          | NONE => #nodeShape theme) d9
      val d11 =
        GraphViz.withNodeFill (fn (u, _) =>
          case IntMap.find (nodePrep, u) of
            SOME pr => #fill pr
          | NONE => #nodeFill theme) d10
      val d12 =
        GraphViz.withNodeStroke (fn (u, _) =>
          case IntMap.find (nodePrep, u) of
            SOME pr => #stroke pr
          | NONE => #nodeStroke theme) d11
      val d13 =
        GraphViz.withNodeLabel (fn (u, _) =>
          case IntMap.find (nodePrep, u) of
            SOME pr => #labelText pr
          | NONE => NONE) d12

      val hasCustomSize =
        IntMap.exists (fn pr : prepared_node => Option.isSome (#size pr)) nodePrep
      val d14 =
        if not hasCustomSize then d13
        else
          GraphViz.withNodeSize (fn (u, _) =>
            case IntMap.find (nodePrep, u) of
              SOME {size = SOME sz, ...} => sz
            | SOME {labelText = SOME txt, ...} =>
                let
                  val m = GraphLabel.measureText {
                    book = book, typeface = #typeface (#base theme),
                    fontSizePt = #labelSizePt theme, maxWidthPt = NONE
                  } txt
                  val pad = #nodePaddingPt theme
                in
                  {width = Real.max (34.0, #width m + 2.0 * pad),
                   height = Real.max (22.0, #height m + 1.6 * pad)}
                end
            | _ => {width = 36.0, height = 24.0}) d13

      (* Edge callbacks *)
      fun nameOf u =
        if u >= 0 andalso u < Vector.length nodeNames then Vector.sub (nodeNames, u)
        else Int.toString u

      fun isEdgeInvis (ea : DotAttr.edge_attrs) : bool =
        List.exists (fn s => s = DotAttr.StyleInvis) (#style ea)

      fun edgeLabelText (eid : Graph.edge_id, ea : DotAttr.edge_attrs) : string option =
        if isEdgeInvis ea then NONE
        else
          let
            val lblOpt =
              case #label ea of
                SOME l => SOME l
              | NONE =>
                  (case #xlabel ea of
                     SOME l => SOME l
                   | NONE =>
                       (case #headlabel ea of
                          SOME l => SOME l
                        | NONE => #taillabel ea))
          in
            case lblOpt of
              NONE => NONE
            | SOME (DotAttr.HtmlLabel h) =>
                let val txt = DotHtml.toPlainText h
                in if txt = "" then NONE else SOME txt end
            | SOME (DotAttr.TextLabel rawS) =>
                let
                  val (tn, hn) =
                    case Graph.findEdge (g, eid) of
                      SOME info => (nameOf (#src info), nameOf (#dst info))
                    | NONE => ("", "")
                  val edgeName = tn ^ (if isDirected then "->" else "--") ^ hn
                  val clean = expandDotLabel {
                    label = rawS, nodeName = "", edgeName = edgeName,
                    graphName = graphName, tailName = tn, headName = hn
                  }
                in
                  if clean = "" then NONE else SOME clean
                end
          end

      fun edgeLabelMode (_ : Graph.edge_id, ea : DotAttr.edge_attrs) : GraphLabel.edge_label_pos =
        case (#label ea, #xlabel ea, #headlabel ea, #taillabel ea) of
          (SOME _, _, _, _) => GraphLabel.EdgeLabelMidpoint
        | (NONE, SOME _, _, _) => GraphLabel.EdgeLabelExternal
        | (NONE, NONE, SOME _, _) => GraphLabel.EdgeLabelHead
        | (NONE, NONE, NONE, SOME _) => GraphLabel.EdgeLabelTail
        | _ => GraphLabel.EdgeLabelMidpoint

      fun parseArrowOrDefault (specOpt : string option) : DrawArrow.spec =
        case specOpt of
          NONE => [{prim = DrawArrow.ArrowNormal, side = DrawArrow.SideBoth, fill = DrawArrow.Filled}]
        | SOME s => DrawArrow.parseGraphvizSpec s

      fun edgeArrowHead (_ : Graph.edge_id, ea : DotAttr.edge_attrs) : DrawArrow.spec =
        if isEdgeInvis ea then []
        else
          let
            val d =
              case #dir ea of
                SOME dv => dv
              | NONE => if isDirected then DotAttr.DirForward else DotAttr.DirNone
          in
            case d of
              DotAttr.DirForward => parseArrowOrDefault (#arrowhead ea)
            | DotAttr.DirBoth => parseArrowOrDefault (#arrowhead ea)
            | _ => []
          end

      fun edgeArrowTail (_ : Graph.edge_id, ea : DotAttr.edge_attrs) : DrawArrow.spec =
        if isEdgeInvis ea then []
        else
          let
            val d =
              case #dir ea of
                SOME dv => dv
              | NONE => if isDirected then DotAttr.DirForward else DotAttr.DirNone
          in
            case d of
              DotAttr.DirBack => parseArrowOrDefault (#arrowtail ea)
            | DotAttr.DirBoth => parseArrowOrDefault (#arrowtail ea)
            | _ => []
          end

      val d15 =
        GraphViz.withEdgeColor (fn (_, ea : DotAttr.edge_attrs) =>
          if isEdgeInvis ea orelse (case #penwidth ea of SOME pw => pw <= 0.0 | NONE => false) then
            Color.transparent
          else getOpt (#color ea, #edgeStroke theme)) d14
      val d16 =
        GraphViz.withEdgeWidth (fn (_, ea : DotAttr.edge_attrs) =>
          case #penwidth ea of
            SOME pw => if pw > 0.0 then pw else #edgeWidthPt theme
          | NONE =>
              if List.exists (fn s => s = DotAttr.StyleBold) (#style ea) then 2.2
              else #edgeWidthPt theme) d15
      val d17 =
        GraphViz.withEdgeDash (fn (_, ea : DotAttr.edge_attrs) =>
          if List.exists (fn s => s = DotAttr.StyleDashed) (#style ea) then [5.0, 3.0]
          else if List.exists (fn s => s = DotAttr.StyleDotted) (#style ea) then [1.5, 2.5]
          else []) d16
      val d18 = GraphViz.withEdgeLabel edgeLabelText d17
      val d19 = GraphViz.withEdgeLabelPos edgeLabelMode d18
      val d20 = GraphViz.withArrowHead edgeArrowHead d19
      val d21 = GraphViz.withArrowTail edgeArrowTail d20

      (* Cluster callbacks *)
      val d22 =
        if not hasClusters then d21
        else
          let
            val nClus = Vector.length clusterAttrs
            fun clusLabel cid =
              if cid <= 0 orelse cid >= nClus then NONE
              else
                let
                  val ca = Vector.sub (clusterAttrs, cid)
                  val isClusInvis = List.exists (fn s => s = DotAttr.StyleInvis) (#style ca)
                in
                  if isClusInvis then NONE
                  else
                    case #label ca of
                      NONE => NONE
                    | SOME (DotAttr.HtmlLabel h) =>
                        let val t = DotHtml.toPlainText h
                        in if t = "" then NONE else SOME t end
                    | SOME (DotAttr.TextLabel s) =>
                        let
                          val cName =
                            if cid < Vector.length clusterNames then
                              Option.getOpt (Vector.sub (clusterNames, cid), graphName)
                            else graphName
                          val t = expandDotLabel {
                            label = s, nodeName = "", edgeName = "",
                            graphName = cName, tailName = "", headName = ""
                          }
                        in if t = "" then NONE else SOME t end
                end
            fun clusFill cid =
              if cid <= 0 orelse cid >= nClus then #clusterFill theme
              else
                let
                  val ca = Vector.sub (clusterAttrs, cid)
                  val isClusInvis = List.exists (fn s => s = DotAttr.StyleInvis) (#style ca)
                  val isClusFilled = List.exists (fn s => s = DotAttr.StyleFilled) (#style ca)
                in
                  if isClusInvis then Color.transparent
                  else
                    case #bgcolor ca of
                      SOME c => c
                    | NONE =>
                        (case #fillcolor ca of
                           SOME c => c
                         | NONE =>
                             if isClusFilled then getOpt (#color ca, #clusterFill theme)
                             else #clusterFill theme)
                end
          in
            GraphViz.withClusterFill clusFill (GraphViz.withClusterLabel clusLabel d21)
          end
    in
      d22
    end

  fun fromDot (ast : DotAst.graph) : (DotAttr.node_attrs, DotAttr.edge_attrs) GraphViz.diagram =
    fromDotWithBook (FontBook.default ()) ast

  fun renderDotAst (book : FontBook.t) (ast : DotAst.graph) : Draw.scene =
    GraphViz.toDraw book (fromDotWithBook book ast)

  fun renderDot (book : FontBook.t) (src : string) : Draw.scene =
    renderDotAst book (DotParse.parse src)

  fun toPanel (g : DotAst.graph) : VizFigure.panel =
    VizFigure.makePanel {
      sizePt = (320.0, 220.0),
      render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
        let
          val d0 = fromDotWithBook book g
          val d1 =
            case overrideSizePt of
              SOME (w, h) => GraphViz.withSizePt (w, h) d0
            | NONE => d0
          val sc0 = GraphViz.toDraw book d1
          val tagOff = nextTag - 1
          val maxUsedR = ref (nextTag - 1)
          fun shiftNodeTags (n : Draw.node) : Draw.node =
            case n of
              Draw.Tagged {id, role, child} =>
                let
                  val nid = if id > 0 then id + tagOff else id
                  val () = if nid > !maxUsedR then maxUsedR := nid else ()
                in
                  Draw.Tagged {id = nid, role = role, child = shiftNodeTags child}
                end
            | Draw.Group ns => Draw.Group (List.map shiftNodeTags ns)
            | Draw.Transform (m, c) => Draw.Transform (m, shiftNodeTags c)
            | Draw.Clip {contours, rule, child} =>
                Draw.Clip {contours = contours, rule = rule, child = shiftNodeTags child}
            | Draw.Mask {mode, mask, child} =>
                Draw.Mask {mode = mode, mask = shiftNodeTags mask, child = shiftNodeTags child}
            | Draw.Opacity (a, c) => Draw.Opacity (a, shiftNodeTags c)
            | Draw.Blend (b, c) => Draw.Blend (b, shiftNodeTags c)
            | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
                Draw.DropShadow {
                  dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
                  color = color, child = shiftNodeTags child
                }
            | _ => n
          val sc1 =
            if tagOff = 0 then
              (ignore (shiftNodeTags (#root sc0)); sc0)
            else
              {
                widthPt = #widthPt sc0,
                heightPt = #heightPt sc0,
                background = #background sc0,
                root = shiftNodeTags (#root sc0)
              }
        in
          {
            scene = sc1,
            nextTag = !maxUsedR + 1,
            payload = NONE
          }
        end
    }

  (* ---- renderXdot: direct DotXdot -> Draw.scene ---- *)

  val xdotAttrKeys = ["_draw_", "_ldraw_", "_hdraw_", "_tdraw_", "_hldraw_", "_tldraw_", "xdot"]

  fun collectXdotOpsFromGraph (ast : DotAst.graph) : {
        bb : DotAttr.rect option,
        bgcolor : Color.t option,
        colorscheme : string option,
        streams : DotXdot.op_item list list
      } =
    let
      val graphStreams = ref ([] : DotXdot.op_item list list)
      val clusterStreams = ref ([] : DotXdot.op_item list list)
      val edgeStreams = ref ([] : DotXdot.op_item list list)
      val nodeStreams = ref ([] : DotXdot.op_item list list)
      val rootRaw = ref ([] : DotAst.attr list)
      val totalOpsRef = ref 0
      val totalPtsRef = ref 0

      fun countPtsInOp (opItem : DotXdot.op_item) : int =
        case opItem of
          DotXdot.FilledPolygon pts => List.length pts
        | DotXdot.UnfilledPolygon pts => List.length pts
        | DotXdot.Polyline pts => List.length pts
        | DotXdot.UnfilledBezier pts => List.length pts
        | DotXdot.FilledBezier pts => List.length pts
        | _ => 1

      fun parseAttrStreams (attrs : DotAst.attr list) : DotXdot.op_item list list =
        List.mapPartial (fn s =>
          if asciiTrim s = "" then NONE
          else
            let
              val ops = DotXdot.parseWithLimits vizDotLimits s
              val nOps = List.length ops
              val () = totalOpsRef := !totalOpsRef + nOps
              val () = DotLimits.checkXdotOps (vizDotLimits, !totalOpsRef)
              val nPts = List.foldl (fn (opItem, acc) => acc + countPtsInOp opItem) 0 ops
              val () = totalPtsRef := !totalPtsRef + nPts
              val () = DotLimits.checkXdotOps (vizDotLimits, !totalPtsRef)
            in
              SOME ops
            end)
          (findRawAttrs (attrs, xdotAttrKeys))

      fun walkSub (depth : int, DotAst.Subgraph {stmts, ...}) : unit =
        let
          val () = DotLimits.checkSubgraphDepth (vizDotLimits, depth)
          fun walkEp (DotAst.SubgraphEndpoint sg) = walkSub (depth + 1, sg)
            | walkEp (DotAst.NodeEndpoint _) = ()
        in
          List.app (fn st =>
            case st of
              DotAst.GraphAttr a =>
                clusterStreams := List.revAppend (parseAttrStreams [a], !clusterStreams)
            | DotAst.AttrStmt {target = DotAst.GraphTarget, attrs} =>
                clusterStreams := List.revAppend (parseAttrStreams (DotAst.flattenAttrs attrs), !clusterStreams)
            | DotAst.AttrStmt _ => ()
            | DotAst.NodeStmt {attrs, ...} =>
                nodeStreams := List.revAppend (parseAttrStreams (DotAst.flattenAttrs attrs), !nodeStreams)
            | DotAst.EdgeStmt {head, rest, attrs} =>
                (walkEp head;
                 List.app (fn (_, ep) => walkEp ep) rest;
                 edgeStreams := List.revAppend (parseAttrStreams (DotAst.flattenAttrs attrs), !edgeStreams))
            | DotAst.SubgraphStmt sg => walkSub (depth + 1, sg)) stmts
        end

      fun walkTopEp (DotAst.SubgraphEndpoint sg) = walkSub (1, sg)
        | walkTopEp (DotAst.NodeEndpoint _) = ()

      val () = List.app (fn st =>
        case st of
          DotAst.GraphAttr a =>
            (rootRaw := a :: !rootRaw;
             graphStreams := List.revAppend (parseAttrStreams [a], !graphStreams))
        | DotAst.AttrStmt {target = DotAst.GraphTarget, attrs} =>
            let val flat = DotAst.flattenAttrs attrs
            in
              rootRaw := List.revAppend (flat, !rootRaw);
              graphStreams := List.revAppend (parseAttrStreams flat, !graphStreams)
            end
        | DotAst.AttrStmt _ => ()
        | DotAst.NodeStmt {attrs, ...} =>
            nodeStreams := List.revAppend (parseAttrStreams (DotAst.flattenAttrs attrs), !nodeStreams)
        | DotAst.EdgeStmt {head, rest, attrs} =>
            (walkTopEp head;
             List.app (fn (_, ep) => walkTopEp ep) rest;
             edgeStreams := List.revAppend (parseAttrStreams (DotAst.flattenAttrs attrs), !edgeStreams))
        | DotAst.SubgraphStmt sg => walkSub (1, sg)) (#stmts ast)

      val rootRawList = List.rev (!rootRaw)
      val ga = DotAttr.parseGraphAttrs rootRawList
      val () =
        case #bb ga of
          SOME r => ignore (checkRect ("xdot.bb", r))
        | NONE =>
            (case findRawAttr (rootRawList, "bb") of
               SOME rawBb =>
                 if asciiTrim rawBb <> "" then
                   DotError.fail (DotError.AttrError, "invalid xdot bb '" ^ rawBb ^ "'")
                 else ()
             | NONE => ())
      val allStreams =
        List.rev (!graphStreams) @ List.rev (!clusterStreams)
        @ List.rev (!edgeStreams) @ List.rev (!nodeStreams)
    in
      {bb = #bb ga, bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, streams = allStreams}
    end

  fun bezierSegsFromPoints (mapPt : DotAttr.point2 -> G.point) (pts : DotAttr.point2 list)
      : G.segment list =
    let
      val mpts = List.map mapPt pts
      fun build ([], acc) = List.rev acc
        | build ([_], acc) = List.rev acc
        | build ([a, b], acc) = List.rev (G.SegLine (a, b) :: acc)
        | build ([a, b, c], acc) = List.rev (G.SegQuad (a, b, c) :: acc)
        | build (p0 :: p1 :: p2 :: p3 :: rest, acc) =
            build (p3 :: rest, G.SegCubic (p0, p1, p2, p3) :: acc)
    in
      build (mpts, [])
    end

  fun checkXdotCoord (ctx : string, x : real) : real =
    if not (Real.isFinite x) orelse Real.abs x > maxCoordPt then
      DotError.fail (DotError.XdotError, ctx ^ " coordinate out of valid range")
    else x

  fun checkXdotPt (ctx : string, {x, y} : DotAttr.point2) : unit =
    (ignore (checkXdotCoord (ctx ^ ".x", x));
     ignore (checkXdotCoord (ctx ^ ".y", y)))

  fun renderXdot (book : FontBook.t) (ast : DotAst.graph) : Draw.scene =
    let
      val {bb, bgcolor, colorscheme, streams} = collectXdotOpsFromGraph ast
      val minXRef = ref Real.posInf
      val minYRef = ref Real.posInf
      val maxXRef = ref Real.negInf
      val maxYRef = ref Real.negInf
      val anyGeom = ref false

      fun addXY (x : real, y : real) =
        if Real.isFinite x andalso Real.isFinite y then
          (anyGeom := true;
           if x < !minXRef then minXRef := x else ();
           if y < !minYRef then minYRef := y else ();
           if x > !maxXRef then maxXRef := x else ();
           if y > !maxYRef then maxYRef := y else ())
        else ()

      fun validateOp (opItem : DotXdot.op_item) : unit =
        case opItem of
          DotXdot.FilledEllipse {x, y, w, h} =>
            (ignore (checkXdotCoord ("xdot.E.x", x));
             ignore (checkXdotCoord ("xdot.E.y", y));
             ignore (checkXdotCoord ("xdot.E.w", w));
             ignore (checkXdotCoord ("xdot.E.h", h)))
        | DotXdot.UnfilledEllipse {x, y, w, h} =>
            (ignore (checkXdotCoord ("xdot.e.x", x));
             ignore (checkXdotCoord ("xdot.e.y", y));
             ignore (checkXdotCoord ("xdot.e.w", w));
             ignore (checkXdotCoord ("xdot.e.h", h)))
        | DotXdot.FilledPolygon pts => List.app (fn p => checkXdotPt ("xdot.P", p)) pts
        | DotXdot.UnfilledPolygon pts => List.app (fn p => checkXdotPt ("xdot.p", p)) pts
        | DotXdot.Polyline pts => List.app (fn p => checkXdotPt ("xdot.L", p)) pts
        | DotXdot.UnfilledBezier pts => List.app (fn p => checkXdotPt ("xdot.B", p)) pts
        | DotXdot.FilledBezier pts => List.app (fn p => checkXdotPt ("xdot.b", p)) pts
        | DotXdot.Text {x, y, width, ...} =>
            (ignore (checkXdotCoord ("xdot.T.x", x));
             ignore (checkXdotCoord ("xdot.T.y", y));
             ignore (checkXdotCoord ("xdot.T.width", width)))
        | DotXdot.Font {size, ...} =>
            if not (Real.isFinite size) orelse size <= 0.0 orelse size > maxFontSizePt then
              DotError.fail (DotError.XdotError, "xdot font size out of valid range")
            else ()
        | DotXdot.Image {x, y, w, h, ...} =>
            (ignore (checkXdotCoord ("xdot.I.x", x));
             ignore (checkXdotCoord ("xdot.I.y", y));
             ignore (checkXdotCoord ("xdot.I.w", w));
             ignore (checkXdotCoord ("xdot.I.h", h)))
        | _ => ()

      (* Always validate every op coordinate and font size *)
      val () = List.app (List.app validateOp) streams

      (* Honor explicit bb when present; otherwise compute bounds from ops *)
      val () =
        case bb of
          SOME {llx, lly, urx, ury} =>
            (addXY (llx, lly); addXY (urx, ury))
        | NONE =>
            List.app (List.app (fn opItem =>
              case opItem of
                DotXdot.FilledEllipse {x, y, w, h} =>
                  (addXY (x - Real.abs w, y - Real.abs h); addXY (x + Real.abs w, y + Real.abs h))
              | DotXdot.UnfilledEllipse {x, y, w, h} =>
                  (addXY (x - Real.abs w, y - Real.abs h); addXY (x + Real.abs w, y + Real.abs h))
              | DotXdot.FilledPolygon pts => List.app (fn {x, y} => addXY (x, y)) pts
              | DotXdot.UnfilledPolygon pts => List.app (fn {x, y} => addXY (x, y)) pts
              | DotXdot.Polyline pts => List.app (fn {x, y} => addXY (x, y)) pts
              | DotXdot.UnfilledBezier pts => List.app (fn {x, y} => addXY (x, y)) pts
              | DotXdot.FilledBezier pts => List.app (fn {x, y} => addXY (x, y)) pts
              | DotXdot.Text {x, y, align, width, ...} =>
                  let
                    val aw = Real.abs width
                    val (x0, x1) =
                      case align of
                        DotXdot.TextLeft => (x, x + aw)
                      | DotXdot.TextCenter => (x - 0.5 * aw, x + 0.5 * aw)
                      | DotXdot.TextRight => (x - aw, x)
                  in
                    addXY (x0, y - 8.0); addXY (x1, y + 12.0)
                  end
              | DotXdot.Image {x, y, w, h, ...} =>
                  (addXY (x, y); addXY (x + w, y + h))
              | _ => ())) streams

      val bgCol = getOpt (bgcolor, Color.white)
    in
      if not (!anyGeom) then
        {widthPt = 100.0, heightPt = 80.0, background = SOME bgCol, root = Draw.Empty}
      else
        let
          val margin = case bb of SOME _ => 0.0 | NONE => 8.0
          val minX = !minXRef
          val minY = !minYRef
          val maxX = !maxXRef
          val maxY = !maxYRef
          val widthPt = Real.max (1.0, (maxX - minX) + 2.0 * margin)
          val heightPt = Real.max (1.0, (maxY - minY) + 2.0 * margin)

          fun mapPt ({x, y} : DotAttr.point2) : G.point =
            G.pt (x - minX + margin, (maxY - y) + margin)

          fun parseSetLineWidth (st : string) : real option =
            let
              val low = asciiLower (asciiTrim st)
              val prefix = "setlinewidth("
            in
              if startsWith {prefix = prefix, text = low} then
                let
                  val pLen = String.size prefix
                  val n = String.size low
                in
                  if n > pLen andalso String.sub (low, n - 1) = #")" then
                    let val numPart = String.substring (low, pLen, n - pLen - 1)
                    in
                      case parseStrictReal numPart of
                        SOME w =>
                          if w >= 0.0 andalso w <= maxPenWidthPt then SOME w
                          else DotError.fail (DotError.XdotError, "setlinewidth out of valid range")
                      | NONE => DotError.fail (DotError.XdotError, "invalid setlinewidth value '" ^ numPart ^ "'")
                    end
                  else DotError.fail (DotError.XdotError, "malformed setlinewidth syntax")
                end
              else NONE
            end

          fun renderStream (ops : DotXdot.op_item list) : Draw.node list =
            let
              val penRef = ref Color.black
              val fillRef = ref Color.transparent
              val fontSzRef = ref 14.0
              val fontNameRef = ref ""
              val fontFlagsRef = ref 0
              val lwRef = ref 1.0
              val dashRef = ref ([] : real list)
              val visRef = ref true
              val accRev = ref ([] : Draw.node list)

              fun curStyle () : P.stroke_style = {
                widthPt = !lwRef,
                cap = P.CapRound,
                join = P.JoinRound,
                dash = !dashRef,
                dashOffset = 0.0
              }

              fun pushNode (nd : Draw.node) =
                if !visRef then accRev := nd :: !accRev else ()

              val () = List.app (fn opItem =>
                case opItem of
                  DotXdot.PenColor s =>
                    (case DotAttr.resolveColor colorscheme s of
                       SOME c => penRef := c
                     | NONE => ())
                | DotXdot.FillColor s =>
                    (case DotAttr.resolveColor colorscheme s of
                       SOME c => fillRef := c
                     | NONE => ())
                | DotXdot.Font {size, name} =>
                    (fontSzRef := size;
                     fontNameRef := name)
                | DotXdot.FontChar f => fontFlagsRef := f
                | DotXdot.Style st =>
                    List.app (fn tok =>
                      let val low = asciiLower (asciiTrim tok)
                      in
                        case low of
                          "solid" => (dashRef := []; visRef := true)
                        | "dashed" => (dashRef := [5.0, 3.0]; visRef := true)
                        | "dotted" => (dashRef := [1.5, 2.5]; visRef := true)
                        | "bold" => lwRef := Real.max (2.0, !lwRef)
                        | "invis" => visRef := false
                        | _ =>
                            (case parseSetLineWidth low of
                               SOME w => if w > 0.0 then lwRef := w else (visRef := false)
                             | NONE => ())
                      end) (String.tokens (fn c => c = #"," orelse isAsciiSpace c) st)
                | DotXdot.FilledEllipse {x, y, w, h} =>
                    let val cs = P.ellipse (mapPt {x = x, y = y}, Real.max (0.1, Real.abs w), Real.max (0.1, Real.abs h))
                    in
                      if Color.alpha (!fillRef) > 1.0e~6 then
                        pushNode (Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid (!fillRef)})
                      else ()
                    end
                | DotXdot.UnfilledEllipse {x, y, w, h} =>
                    let val cs = P.ellipse (mapPt {x = x, y = y}, Real.max (0.1, Real.abs w), Real.max (0.1, Real.abs h))
                    in
                      if Color.alpha (!penRef) > 1.0e~6 then
                        pushNode (Draw.Stroke {contours = cs, style = curStyle (), paint = Draw.Solid (!penRef)})
                      else ()
                    end
                | DotXdot.FilledPolygon pts =>
                    let val cs = P.polygon (Vector.fromList (List.map mapPt pts))
                    in
                      if not (List.null cs) andalso Color.alpha (!fillRef) > 1.0e~6 then
                        pushNode (Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid (!fillRef)})
                      else ()
                    end
                | DotXdot.UnfilledPolygon pts =>
                    let val cs = P.polygon (Vector.fromList (List.map mapPt pts))
                    in
                      if not (List.null cs) andalso Color.alpha (!penRef) > 1.0e~6 then
                        pushNode (Draw.Stroke {contours = cs, style = curStyle (), paint = Draw.Solid (!penRef)})
                      else ()
                    end
                | DotXdot.Polyline pts =>
                    let val cs = P.polyline (Vector.fromList (List.map mapPt pts))
                    in
                      if not (List.null cs) andalso Color.alpha (!penRef) > 1.0e~6 then
                        pushNode (Draw.Stroke {contours = cs, style = curStyle (), paint = Draw.Solid (!penRef)})
                      else ()
                    end
                | DotXdot.UnfilledBezier pts =>
                    let val segs = bezierSegsFromPoints mapPt pts
                    in
                      if not (List.null segs) andalso Color.alpha (!penRef) > 1.0e~6 then
                        pushNode (Draw.Stroke {contours = [segs], style = curStyle (), paint = Draw.Solid (!penRef)})
                      else ()
                    end
                | DotXdot.FilledBezier pts =>
                    let val segs = bezierSegsFromPoints mapPt pts
                    in
                      if not (List.null segs) andalso Color.alpha (!fillRef) > 1.0e~6 then
                        pushNode (Draw.Fill {contours = [segs], rule = Draw.NonZero, paint = Draw.Solid (!fillRef)})
                      else ()
                    end
                | DotXdot.Text {x, y, align, width = _, text} =>
                    if text <> "" andalso Color.alpha (!penRef) > 1.0e~6 then
                      let
                        val fw = Word.fromInt (!fontFlagsRef)
                        val isBold = Word.andb (fw, 0w1) <> 0w0
                        val isItalic = Word.andb (fw, 0w2) <> 0w0
                        val baseTf = FontBook.latinModernPair
                        val famList =
                          if !fontNameRef = "" then #families (#prose baseTf)
                          else [!fontNameRef, "Latin Modern Roman", "DejaVu Sans"]
                        val tf : FontBook.typeface_pair = {
                          prose = {
                            families = famList,
                            weight = if isBold then 700 else 400,
                            slant = if isItalic then FontBook.Italic else FontBook.Upright,
                            stretch = FontBook.NormalStretch,
                            monospace = false
                          },
                          mathFamily = #mathFamily baseTf,
                          scaleMathToExHeight = #scaleMathToExHeight baseTf
                        }
                        val paraOpts : FontLayout.paragraph_options = {
                          book = book,
                          typeface = tf,
                          sizePt = !fontSzRef,
                          maxWidthPt = NONE,
                          lineHeightFactor = 1.15,
                          baseDir = FontBidi.DirAuto,
                          wrap = FontLayout.NoWrap,
                          align = FontLayout.AlignLeft,
                          tabularNums = true
                        }
                        val para =
                          FontLayout.layoutMixedMath paraOpts text
                          handle _ => FontLayout.layoutParagraph paraOpts text
                        val p = mapPt {x = x, y = y}
                        val ox =
                          case align of
                            DotXdot.TextLeft => #x p
                          | DotXdot.TextCenter => #x p - 0.5 * #widthPt para
                          | DotXdot.TextRight => #x p - #widthPt para
                        val oy = #y p - #firstBaselineYPt para
                      in
                        pushNode (Draw.Paragraph {
                          origin = G.pt (ox, oy),
                          paragraph = para,
                          paint = Draw.Solid (!penRef)
                        })
                      end
                    else ()
                | DotXdot.Image _ => ()
                | DotXdot.Hyperlink _ => ()) ops
            in
              List.rev (!accRev)
            end

          val allNodes = List.concat (List.map renderStream streams)
          val root =
            case allNodes of
              [] => Draw.Empty
            | [one] => one
            | many => Draw.Group many
        in
          {
            widthPt = widthPt,
            heightPt = heightPt,
            background = SOME bgCol,
            root = root
          }
        end
    end

  fun renderXdotString (book : FontBook.t) (src : string) : Draw.scene =
    renderXdot book (DotParse.parse src)

  (* ---- toDotWithLayout: GraphViz.compiled_graph -> DotAst.graph ---- *)

  fun toDotWithLayout (cg : GraphViz.compiled_graph) : DotAst.graph =
    let
      val sc = #scene cg
      val lay = #layout cg
      val W = Real.max (1.0, safeFinite (100.0, #widthPt sc))
      val H = Real.max (1.0, safeFinite (80.0, #heightPt sc))
      fun toDotY (y : real) : real = H - safeFinite (0.0, y)
      fun ptToDot (p : G.point) : DotAttr.point2 = {
        x = safeFinite (0.0, #x p),
        y = toDotY (#y p)
      }
      fun safeBox (b : G.box) : G.box =
        let
          val x0 = safeFinite (0.0, #minX b)
          val y0 = safeFinite (0.0, #minY b)
          val x1 = safeFinite (x0, #maxX b)
          val y1 = safeFinite (y0, #maxY b)
        in
          {minX = Real.min (x0, x1), minY = Real.min (y0, y1),
           maxX = Real.max (x0, x1), maxY = Real.max (y0, y1)}
        end

      val nodesVec = #nodes lay
      val edgesVec = #edges lay
      val clustersVec = #clusters lay
      val labelsVec = #labels lay

      (* Index labels by owner in O(L log L) *)
      val nodeLblMap : GraphGeom.label_geom IntMap.map =
        Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
          case #owner lg of
            GraphGeom.LabelNode u => IntMap.insert (m, u, lg)
          | _ => m) IntMap.empty labelsVec
      val edgeLblMap : GraphGeom.label_geom IntMap.map =
        Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
          case #owner lg of
            GraphGeom.LabelEdge e => IntMap.insert (m, e, lg)
          | _ => m) IntMap.empty labelsVec
      val clusterLblMap : GraphGeom.label_geom IntMap.map =
        Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
          case #owner lg of
            GraphGeom.LabelCluster c => IntMap.insert (m, c, lg)
          | _ => m) IntMap.empty labelsVec

      (* Detect directedness from both head and tail arrow nodes in scene *)
      val hasDirectedArrow =
        let
          fun nonEmpty Draw.Empty = false
            | nonEmpty _ = true
          fun scanNode (Draw.Tagged {role = "edge", child = Draw.Group (_ :: headN :: tailN :: _), ...}) =
                nonEmpty headN orelse nonEmpty tailN
            | scanNode (Draw.Tagged {role = "edge", child = Draw.Group (_ :: headN :: _), ...}) =
                nonEmpty headN
            | scanNode (Draw.Tagged {child, ...}) = scanNode child
            | scanNode (Draw.Group ns) = List.exists scanNode ns
            | scanNode (Draw.Transform (_, c)) = scanNode c
            | scanNode _ = false
        in
          if Vector.length edgesVec = 0 then true
          else scanNode (#root sc)
        end

      val graphKind = if hasDirectedArrow then DotAst.DigraphKind else DotAst.GraphKind
      val edgeOp = if hasDirectedArrow then DotAst.DirectedOp else DotAst.UndirectedOp

      (* Helper: sample contour polygons into DotXdot points *)
      fun sampleSegs (segs : G.segment list) : DotAttr.point2 list =
        let
          val pts = List.concat (List.map (fn s => G.flattenSegment (0.5, s)) segs)
          fun dedup ([], acc) = List.rev acc
            | dedup (p :: ps, []) = dedup (ps, [ptToDot p])
            | dedup (p :: ps, prev :: rest) =
                let val dp = ptToDot p
                in
                  if Real.abs (#x dp - #x prev) < 1.0e~4 andalso Real.abs (#y dp - #y prev) < 1.0e~4 then
                    dedup (ps, prev :: rest)
                  else dedup (ps, dp :: prev :: rest)
                end
        in
          dedup (pts, [])
        end

      fun dotShapeName (s : GraphShape.t) : string =
        case s of
          GraphShape.RoundedBox => "box"
        | GraphShape.CustomDraw _ => "box"
        | GraphShape.CustomContours _ => "polygon"
        | _ => GraphShape.toName s

      fun nodeToDotStmt (ng : GraphGeom.node_geom) : DotAst.stmt =
        let
          val u = #node ng
          val nm = "n" ^ fmtIntAscii u
          val bx = safeBox (#box ng)
          val cx = safeFinite (0.5 * (#minX bx + #maxX bx), #x (#center ng))
          val cy = toDotY (safeFinite (0.5 * (#minY bx + #maxY bx), #y (#center ng)))
          val bw = Real.max (1.0, #maxX bx - #minX bx)
          val bh = Real.max (1.0, #maxY bx - #minY bx)
          val wIn = Real.max (0.05, bw / 72.0)
          val hIn = Real.max (0.05, bh / 72.0)
          val shp = #shape ng
          val shpName = dotShapeName shp
          val styleAttrs =
            case shp of
              GraphShape.RoundedBox => [DotAst.attr ("style", DotAst.Quoted "rounded")]
            | _ => []

          val drawOps =
            case shp of
              GraphShape.Ellipse =>
                [DotXdot.PenColor "#000000",
                 DotXdot.UnfilledEllipse {x = cx, y = cy, w = 0.5 * bw, h = 0.5 * bh}]
            | GraphShape.Circle =>
                let val r = 0.5 * Real.min (bw, bh)
                in [DotXdot.PenColor "#000000", DotXdot.UnfilledEllipse {x = cx, y = cy, w = r, h = r}] end
            | _ =>
                let
                  val cs = GraphShape.outerContours (shp, bx)
                  val pts = case cs of c :: _ => sampleSegs c | [] => []
                in
                  if List.length pts >= 3 then
                    [DotXdot.PenColor "#000000", DotXdot.UnfilledPolygon pts]
                  else
                    [DotXdot.PenColor "#000000",
                     DotXdot.UnfilledPolygon [
                       {x = #minX bx, y = toDotY (#minY bx)},
                       {x = #maxX bx, y = toDotY (#minY bx)},
                       {x = #maxX bx, y = toDotY (#maxY bx)},
                       {x = #minX bx, y = toDotY (#maxY bx)}
                     ]]
                end
          val drawStr = DotXdot.toString drawOps

          val (lblAttrs, ldrawAttrs) =
            case IntMap.find (nodeLblMap, u) of
              NONE => ([], [])
            | SOME lg =>
                let
                  val lbx = safeBox (#box lg)
                  val lStr = DotXdot.toString [
                    DotXdot.Font {size = 10.0, name = "Times-Roman"},
                    DotXdot.PenColor "#000000",
                    DotXdot.Text {
                      x = safeFinite (cx, #x (#anchor lg)),
                      y = toDotY (safeFinite (0.0, #y (#anchor lg))) - 3.0,
                      align = DotXdot.TextCenter,
                      width = Real.max (4.0, #maxX lbx - #minX lbx),
                      text = #text lg
                    }
                  ]
                in
                  ([DotAst.attr ("label", DotPrint.quotedText (#text lg))],
                   [DotAst.attr ("_ldraw_", DotPrint.quotedText lStr)])
                end

          val attrs =
            [
              DotAst.attr ("pos", DotAst.Quoted (fmtPt (cx, cy))),
              DotAst.attr ("width", DotAst.Numeral (fmtReal wIn)),
              DotAst.attr ("height", DotAst.Numeral (fmtReal hIn)),
              DotAst.attr ("shape", DotAst.Ident shpName),
              DotAst.attr ("_draw_", DotPrint.quotedText drawStr)
            ] @ styleAttrs @ lblAttrs @ ldrawAttrs
        in
          DotAst.NodeStmt {node = DotAst.simpleNode nm, attrs = [attrs]}
        end

      (* Build STR R-tree over node boxes for O(log N) closestNode lookup *)
      val nodeRtree =
        Geom2dSpatial.bulkLoadRtree
          (Vector.mapi (fn (i, ng : GraphGeom.node_geom) => (i, safeBox (#box ng))) nodesVec)

      fun distSqToBox (p : G.point, b : G.box) : real =
        let
          val dx =
            if #x p < #minX b then #minX b - #x p
            else if #x p > #maxX b then #x p - #maxX b
            else 0.0
          val dy =
            if #y p < #minY b then #minY b - #y p
            else if #y p > #maxY b then #y p - #maxY b
            else 0.0
        in
          dx * dx + dy * dy
        end

      fun closestNode (rawPt : G.point) : Graph.node_id =
        let
          val n = Vector.length nodesVec
          val p = G.pt (safeFinite (0.0, #x rawPt), safeFinite (0.0, #y rawPt))
          fun pickBest (indices : int list) : Graph.node_id =
            let
              fun step (idx, (bestId, bestBoxD, bestCenD)) =
                let
                  val ng = Vector.sub (nodesVec, idx)
                  val b = safeBox (#box ng)
                  val bd = distSqToBox (p, b)
                  val dx = #x p - safeFinite (0.0, #x (#center ng))
                  val dy = #y p - safeFinite (0.0, #y (#center ng))
                  val cd = dx * dx + dy * dy
                  val better =
                    bd < bestBoxD - 1.0e~6
                    orelse (Real.abs (bd - bestBoxD) <= 1.0e~6 andalso cd < bestCenD)
                in
                  if better then (#node ng, bd, cd)
                  else (bestId, bestBoxD, bestCenD)
                end
              val initId = #node (Vector.sub (nodesVec, 0))
            in
              #1 (List.foldl step (initId, Real.posInf, Real.posInf) indices)
            end
        in
          if n = 0 then 0
          else
            let
              val near = Geom2dSpatial.nearestKRtree (nodeRtree, p, Int.min (8, n))
            in
              case near of
                _ :: _ => pickBest (List.map #1 near)
              | [] =>
                  let
                    fun scan (i, bestId, bestBoxD, bestCenD) =
                      if i >= n then bestId
                      else
                        let
                          val ng = Vector.sub (nodesVec, i)
                          val b = safeBox (#box ng)
                          val bd = distSqToBox (p, b)
                          val dx = #x p - safeFinite (0.0, #x (#center ng))
                          val dy = #y p - safeFinite (0.0, #y (#center ng))
                          val cd = dx * dx + dy * dy
                          val better =
                            bd < bestBoxD - 1.0e~6
                            orelse (Real.abs (bd - bestBoxD) <= 1.0e~6 andalso cd < bestCenD)
                        in
                          if better then scan (i + 1, #node ng, bd, cd)
                          else scan (i + 1, bestId, bestBoxD, bestCenD)
                        end
                  in
                    scan (0, #node (Vector.sub (nodesVec, 0)), Real.posInf, Real.posInf)
                  end
            end
        end

      fun segsToCubicPoints (segs : G.segment list) : DotAttr.point2 list =
        let
          fun oneSeg (s : G.segment) : DotAttr.point2 * DotAttr.point2 * DotAttr.point2 * DotAttr.point2 =
            case s of
              G.SegLine (a, b) =>
                (ptToDot a,
                 ptToDot (G.lerpPt (1.0 / 3.0) (a, b)),
                 ptToDot (G.lerpPt (2.0 / 3.0) (a, b)),
                 ptToDot b)
            | G.SegQuad (a, b, c) =>
                let val (p0, p1, p2, p3) = G.quadToCubic (a, b, c)
                in (ptToDot p0, ptToDot p1, ptToDot p2, ptToDot p3) end
            | G.SegCubic (a, b, c, d) =>
                (ptToDot a, ptToDot b, ptToDot c, ptToDot d)
            | G.SegArc _ =>
                let
                  val a = G.segmentStart s
                  val b = G.evalSegment (s, 1.0 / 3.0)
                  val c = G.evalSegment (s, 2.0 / 3.0)
                  val d = G.segmentEnd s
                in
                  (ptToDot a, ptToDot b, ptToDot c, ptToDot d)
                end
          fun build ([], accRev) = List.rev accRev
            | build (s :: rest, accRev) =
                let val (p0, c1, c2, p3) = oneSeg s
                in
                  case accRev of
                    [] => build (rest, p3 :: c2 :: c1 :: p0 :: [])
                  | _ => build (rest, p3 :: c2 :: c1 :: accRev)
                end
        in
          build (segs, [])
        end

      fun edgeToDotStmt (eg : GraphGeom.edge_geom) : DotAst.stmt option =
        if Vector.length nodesVec = 0 then NONE
        else
          let
            val segs = #segments eg
            val firstNodeId = #node (Vector.sub (nodesVec, 0))
            val (srcId, dstId) =
              case segs of
                [] => (firstNodeId, firstNodeId)
              | s0 :: _ =>
                  (closestNode (G.segmentStart s0),
                   closestNode (G.segmentEnd (List.last segs)))
            val srcName = "n" ^ fmtIntAscii srcId
            val dstName = "n" ^ fmtIntAscii dstId
            val splinePts = segsToCubicPoints segs
            val revSpline = List.rev splinePts
            val posStr =
              case revSpline of
                [] => ""
              | tip :: _ =>
                  let
                    val ptStrs = List.map (fn {x, y} => fmtPt (x, y)) splinePts
                    val prefix =
                      if hasDirectedArrow then ["e," ^ fmtPt (#x tip, #y tip)]
                      else []
                  in
                    String.concatWith " " (prefix @ ptStrs)
                  end

            val drawStr =
              case revSpline of
                _ :: _ :: _ =>
                  DotXdot.toString [DotXdot.PenColor "#000000", DotXdot.UnfilledBezier splinePts]
              | _ => ""

            val hdrawAttrs =
              if hasDirectedArrow then
                case revSpline of
                  tip :: prev :: _ =>
                    let
                      val dx = #x tip - #x prev
                      val dy = #y tip - #y prev
                      val len = Math.sqrt (dx * dx + dy * dy)
                      val (ux, uy) = if len > 1.0e~6 andalso Real.isFinite len then (dx / len, dy / len) else (1.0, 0.0)
                      val nx = ~uy
                      val ny = ux
                      val b = {x = #x tip - 7.0 * ux, y = #y tip - 7.0 * uy}
                      val p1 = {x = #x b + 2.5 * nx, y = #y b + 2.5 * ny}
                      val p2 = {x = #x b - 2.5 * nx, y = #y b - 2.5 * ny}
                      val hdStr = DotXdot.toString [
                        DotXdot.PenColor "#000000",
                        DotXdot.FillColor "#000000",
                        DotXdot.FilledPolygon [tip, p1, p2]
                      ]
                    in
                      [DotAst.attr ("_hdraw_", DotPrint.quotedText hdStr)]
                    end
                | _ => []
              else []

            val (lblAttrs, ldrawAttrs) =
              case IntMap.find (edgeLblMap, #edge eg) of
                NONE => ([], [])
              | SOME lg =>
                  let
                    val lbx = safeBox (#box lg)
                    val lx = safeFinite (0.0, #x (#anchor lg))
                    val ly = toDotY (#y (#anchor lg))
                    val ldStr = DotXdot.toString [
                      DotXdot.Font {size = 9.0, name = "Times-Roman"},
                      DotXdot.PenColor "#000000",
                      DotXdot.Text {
                        x = lx, y = ly - 3.0, align = DotXdot.TextCenter,
                        width = Real.max (4.0, #maxX lbx - #minX lbx),
                        text = #text lg
                      }
                    ]
                  in
                    ([DotAst.attr ("label", DotPrint.quotedText (#text lg)),
                      DotAst.attr ("lp", DotAst.Quoted (fmtPt (lx, ly)))],
                     [DotAst.attr ("_ldraw_", DotPrint.quotedText ldStr)])
                  end

            val portAttrs =
              (case #srcPort eg of SOME p => [DotAst.attr ("tailport", DotPrint.quotedText p)] | NONE => [])
              @ (case #dstPort eg of SOME p => [DotAst.attr ("headport", DotPrint.quotedText p)] | NONE => [])

            val attrs =
              (if posStr = "" then [] else [DotAst.attr ("pos", DotAst.Quoted posStr)])
              @ (if drawStr = "" then [] else [DotAst.attr ("_draw_", DotPrint.quotedText drawStr)])
              @ hdrawAttrs @ lblAttrs @ ldrawAttrs @ portAttrs
          in
            SOME (DotAst.EdgeStmt {
              head = DotAst.NodeEndpoint (DotAst.simpleNode srcName),
              rest = [(edgeOp, DotAst.NodeEndpoint (DotAst.simpleNode dstName))],
              attrs = if List.null attrs then [] else [attrs]
            })
          end

      (* Index clusters in R-tree for O(N log C) node-to-cluster assignment and nested cluster tree *)
      val nClusters = Vector.length clustersVec
      val clusterRtree =
        Geom2dSpatial.bulkLoadRtree
          (Vector.mapi (fn (i, clg : GraphGeom.cluster_geom) => (i, safeBox (#box clg))) clustersVec)

      fun boxArea (b : G.box) : real =
        Real.max (0.0, #maxX b - #minX b) * Real.max (0.0, #maxY b - #minY b)

      val (topNodeStmtsRev, clusterNodesMap) =
        Vector.foldl (fn (ng : GraphGeom.node_geom, (topAcc, clusMap)) =>
          if nClusters = 0 then (nodeToDotStmt ng :: topAcc, clusMap)
          else
            let
              val px = safeFinite (0.0, #x (#center ng))
              val py = safeFinite (0.0, #y (#center ng))
              val ptBox : G.box = {minX = px, minY = py, maxX = px, maxY = py}
              val cands = Geom2dSpatial.queryRtreeBox (clusterRtree, ptBox)
              val best = List.foldl (fn (cIdx, acc) =>
                let
                  val clg = Vector.sub (clustersVec, cIdx)
                  val b = safeBox (#box clg)
                  val inside = px >= #minX b andalso px <= #maxX b andalso py >= #minY b andalso py <= #maxY b
                in
                  if inside then
                    let val area = boxArea b
                    in
                      case acc of
                        NONE => SOME (#cluster clg, area)
                      | SOME (_, bestA) => if area < bestA then SOME (#cluster clg, area) else acc
                    end
                  else acc
                end) NONE cands
            in
              case best of
                NONE => (nodeToDotStmt ng :: topAcc, clusMap)
              | SOME (cid, _) =>
                  let val prev = Option.getOpt (IntMap.find (clusMap, cid), [])
                  in (topAcc, IntMap.insert (clusMap, cid, ng :: prev)) end
            end) ([], IntMap.empty) nodesVec

      val topNodeStmts = List.rev topNodeStmtsRev

      (* Reconstruct nested cluster parent-child relationships from enclosing boxes *)
      val (rootClusterIndices, clusterChildrenMap) =
        let
          fun encloses (outer : G.box, inner : G.box) : bool =
            #minX outer <= #minX inner + 1.0e~6
            andalso #minY outer <= #minY inner + 1.0e~6
            andalso #maxX outer >= #maxX inner - 1.0e~6
            andalso #maxY outer >= #maxY inner - 1.0e~6

          fun step (i, (rootsRev, chMap)) =
            if i >= nClusters then (List.rev rootsRev, chMap)
            else
              let
                val clg = Vector.sub (clustersVec, i)
                val b = safeBox (#box clg)
                val areaI = boxArea b
                val cands = Geom2dSpatial.queryRtreeBox (clusterRtree, b)
                val bestParent = List.foldl (fn (j, acc) =>
                  if j = i then acc
                  else
                    let
                      val clgJ = Vector.sub (clustersVec, j)
                      val bJ = safeBox (#box clgJ)
                      val areaJ = boxArea bJ
                    in
                      if encloses (bJ, b) andalso (areaJ > areaI + 1.0e~6 orelse (Real.abs (areaJ - areaI) <= 1.0e~6 andalso j < i)) then
                        case acc of
                          NONE => SOME (j, areaJ)
                        | SOME (_, bestA) => if areaJ < bestA then SOME (j, areaJ) else acc
                      else acc
                    end) NONE cands
              in
                case bestParent of
                  NONE => step (i + 1, (i :: rootsRev, chMap))
                | SOME (pIdx, _) =>
                    let val prev = Option.getOpt (IntMap.find (chMap, pIdx), [])
                    in step (i + 1, (rootsRev, IntMap.insert (chMap, pIdx, i :: prev))) end
              end
        in
          step (0, ([], IntMap.empty))
        end

      fun emitCluster (depth : int, cIdx : int) : DotAst.stmt =
        let
          val clg = Vector.sub (clustersVec, cIdx)
          val cid = #cluster clg
          val b = safeBox (#box clg)
          val lly = toDotY (#maxY b)
          val ury = toDotY (#minY b)
          val bbStr = fmtReal (#minX b) ^ "," ^ fmtReal lly ^ "," ^ fmtReal (#maxX b) ^ "," ^ fmtReal ury
          val drawStr = DotXdot.toString [
            DotXdot.PenColor "#a5b2c6",
            DotXdot.UnfilledPolygon [
              {x = #minX b, y = lly},
              {x = #minX b, y = ury},
              {x = #maxX b, y = ury},
              {x = #maxX b, y = lly}
            ]
          ]
          val (lblAttrs, ldrawAttrs) =
            case IntMap.find (clusterLblMap, cid) of
              NONE => ([], [])
            | SOME lg =>
                let
                  val lbx = safeBox (#box lg)
                  val lx = safeFinite (0.0, #x (#anchor lg))
                  val ly = toDotY (#y (#anchor lg))
                  val ldStr = DotXdot.toString [
                    DotXdot.Font {size = 10.0, name = "Times-Roman"},
                    DotXdot.PenColor "#000000",
                    DotXdot.Text {
                      x = lx, y = ly - 3.0, align = DotXdot.TextCenter,
                      width = Real.max (4.0, #maxX lbx - #minX lbx),
                      text = #text lg
                    }
                  ]
                in
                  ([DotAst.GraphAttr (DotAst.attr ("label", DotPrint.quotedText (#text lg))),
                    DotAst.GraphAttr (DotAst.attr ("lp", DotAst.Quoted (fmtPt (lx, ly))))],
                   [DotAst.GraphAttr (DotAst.attr ("_ldraw_", DotPrint.quotedText ldStr))])
                end
          val memberNodes =
            List.map nodeToDotStmt (List.rev (Option.getOpt (IntMap.find (clusterNodesMap, cid), [])))
          val childClusStmts =
            if depth >= #maxSubgraphDepth vizDotLimits then []
            else
              List.map (fn k => emitCluster (depth + 1, k))
                (List.rev (Option.getOpt (IntMap.find (clusterChildrenMap, cIdx), [])))
          val subStmts =
            [DotAst.GraphAttr (DotAst.attr ("bb", DotAst.Quoted bbStr)),
             DotAst.GraphAttr (DotAst.attr ("_draw_", DotPrint.quotedText drawStr))]
            @ lblAttrs @ ldrawAttrs @ memberNodes @ childClusStmts
        in
          DotAst.SubgraphStmt (DotAst.Subgraph {
            id = SOME (DotAst.Ident ("cluster_" ^ fmtIntAscii cid)),
            stmts = subStmts
          })
        end

      val clusterStmts = List.map (fn cIdx => emitCluster (1, cIdx)) rootClusterIndices

      val edgeStmts = Vector.foldr (fn (eg, acc) =>
        case edgeToDotStmt eg of SOME st => st :: acc | NONE => acc) [] edgesVec

      val bgHex =
        case #background sc of
          SOME c => Color.toHex c
        | NONE => "#ffffff"
      val rootDrawStr = DotXdot.toString [
        DotXdot.PenColor "#ffffff00",
        DotXdot.FillColor bgHex,
        DotXdot.FilledPolygon [
          {x = 0.0, y = 0.0},
          {x = 0.0, y = H},
          {x = W, y = H},
          {x = W, y = 0.0}
        ]
      ]
      val rootBbStr = "0,0," ^ fmtReal W ^ "," ^ fmtReal H
      val graphAttrStmt = DotAst.AttrStmt {
        target = DotAst.GraphTarget,
        attrs = [[
          DotAst.attr ("bb", DotAst.Quoted rootBbStr),
          DotAst.attr ("xdotversion", DotAst.Quoted "1.7"),
          DotAst.attr ("_draw_", DotPrint.quotedText rootDrawStr)
        ]]
      }
    in
      {
        strict = false,
        kind = graphKind,
        id = SOME (DotAst.Ident "G"),
        stmts = [graphAttrStmt] @ clusterStmts @ topNodeStmts @ edgeStmts
      }
    end
end
