(* Portable source positions, byte/bit spans, and caret-underlined diagnostic
   rendering. *)

(* Implements: SOURCE_POS *)
structure SourcePos :> SOURCE_POS =
struct
  type pos = {
    byteOffset : IntInf.int,
    bitOffset : int,
    line : int,
    column : int
  }

  type span = {
    source : string option,
    startPos : pos,
    endPos : pos
  }

  type 'cat diagnostic = {
    category : 'cat,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  val zeroInf : IntInf.int = IntInf.fromInt 0
  val inf15 : IntInf.int = IntInf.fromInt 15
  val inf16 : IntInf.int = IntInf.fromInt 16

  val start : pos = {
    byteOffset = zeroInf,
    bitOffset = 0,
    line = 1,
    column = 1
  }

  val emptySpan : span = {
    source = NONE,
    startPos = start,
    endPos = start
  }

  fun clampNonNegInf (x : IntInf.int) : IntInf.int =
    if IntInf.< (x, zeroInf) then zeroInf else x

  fun atByte (source : string option, offset : IntInf.int) : span =
    let
      val p = {
        byteOffset = clampNonNegInf offset,
        bitOffset = 0,
        line = 0,
        column = 0
      }
    in
      {source = source, startPos = p, endPos = p}
    end

  fun byteRange (source : string option, lo : IntInf.int, hi : IntInf.int) : span =
    let
      val lo' = clampNonNegInf lo
      val hi' = if IntInf.< (hi, lo') then lo' else hi
    in
      {source = source,
       startPos = {byteOffset = lo', bitOffset = 0, line = 0, column = 0},
       endPos = {byteOffset = hi', bitOffset = 0, line = 0, column = 0}}
    end

  fun spanAt (source : string option, p : pos) : span =
    {source = source, startPos = p, endPos = p}

  fun spanBetween (a : span, b : span) : span =
    let
      val src =
        case #source a of
          SOME _ => #source a
        | NONE => #source b
    in
      {source = src, startPos = #startPos a, endPos = #endPos b}
    end

  fun formatPos (p : pos) : string =
    if #line p > 0 then
      Int.toString (#line p) ^ ":" ^ Int.toString (#column p)
    else
      let
        val base = "byte " ^ IntInf.toString (clampNonNegInf (#byteOffset p))
      in
        if #bitOffset p > 0 then base ^ ":" ^ Int.toString (#bitOffset p)
        else base
      end

  fun formatSpan (sp : span) : string =
    case #source sp of
      SOME name => name ^ ":" ^ formatPos (#startPos sp)
    | NONE => formatPos (#startPos sp)

  fun extractLine (src : string, lineNum : int) : string option =
    if lineNum < 1 then NONE
    else
      let
        val n = String.size src
        fun findStart (i, ln) =
          if ln = lineNum then SOME i
          else if i >= n then NONE
          else
            let
              val c = String.sub (src, i)
            in
              if c = #"\n" then findStart (i + 1, ln + 1)
              else if c = #"\r" then
                if i < n - 1 andalso String.sub (src, i + 1) = #"\n" then
                  findStart (i + 2, ln + 1)
                else
                  findStart (i + 1, ln + 1)
              else findStart (i + 1, ln)
            end
        fun findEnd i =
          if i >= n then n
          else
            let
              val c = String.sub (src, i)
            in
              if c = #"\n" orelse c = #"\r" then i else findEnd (i + 1)
            end
      in
        case findStart (0, 1) of
          NONE => NONE
        | SOME st => SOME (String.substring (src, st, findEnd st - st))
      end

  fun formatDiagnostic (categoryToString : 'cat -> string) (d : 'cat diagnostic) : string =
    let
      val loc = formatSpan (#span d)
      val ctx =
        case #context d of
          SOME c => " (" ^ c ^ ")"
        | NONE => ""
    in
      loc ^ ": [" ^ categoryToString (#category d) ^ "/" ^ #code d ^ "] " ^ #message d ^ ctx
    end

  fun repeatChar (c : char, count : int) : string =
    if count <= 0 then ""
    else CharVector.tabulate (count, fn _ => c)

  fun caretLine (lineText : string, startCol : int, endColOpt : int option) : string =
    let
      val n = String.size lineText
      val sCol = Int.max (1, startCol)
      fun scan (byteIdx : int, scalarCol : int, prefAcc : string list, carets : int) : string =
        if byteIdx >= n then
          String.concat (List.rev prefAcc) ^ repeatChar (#"^", Int.max (1, carets))
        else
          let
            val (cp, w) = Utf8.next (lineText, byteIdx)
            val nextByte = byteIdx + w
          in
            if scalarCol < sCol then
              let
                val pad =
                  if cp = 9 then "\t"
                  else repeatChar (#" ", DisplayWidth.codePoint cp)
              in
                scan (nextByte, scalarCol + 1, pad :: prefAcc, carets)
              end
            else
              case endColOpt of
                NONE => String.concat (List.rev prefAcc) ^ "^"
              | SOME eCol =>
                  if scalarCol < eCol then
                    let
                      val cw = if cp = 9 then 1 else DisplayWidth.codePoint cp
                    in
                      scan (nextByte, scalarCol + 1, prefAcc, carets + cw)
                    end
                  else
                    String.concat (List.rev prefAcc) ^ repeatChar (#"^", Int.max (1, carets))
          end
    in
      scan (0, 1, [], 0)
    end

  fun formatDiagnosticWithSource
        (categoryToString : 'cat -> string)
        (src : string, d : 'cat diagnostic) : string =
    let
      val header = formatDiagnostic categoryToString d
      val sp = #span d
      val sPos = #startPos sp
      val ePos = #endPos sp
      val lineNo = #line sPos
    in
      case extractLine (src, lineNo) of
        NONE => header
      | SOME lineText =>
          let
            val colNo = Int.max (1, #column sPos)
            val gutter = Int.toString lineNo
            val padGutter = repeatChar (#" ", String.size gutter)
            val endColOpt =
              if #line ePos = lineNo andalso #column ePos > colNo then SOME (#column ePos)
              else NONE
            val underline = caretLine (lineText, colNo, endColOpt)
          in
            header ^ "\n"
            ^ gutter ^ " | " ^ lineText ^ "\n"
            ^ padGutter ^ " | " ^ underline
          end
    end

  fun hexDigit (n : int) : char =
    if n < 10 then Char.chr (Char.ord #"0" + n)
    else Char.chr (Char.ord #"A" + n - 10)

  fun padHex (width : int, n : int) : string =
    let
      fun loop (k, acc) =
        if k = 0 then acc
        else loop (k div 16, hexDigit (k mod 16) :: acc)
      val digits = if n <= 0 then [#"0"] else loop (n, [])
      val s = String.implode digits
      val pad = width - String.size s
    in
      if pad <= 0 then s else repeatChar (#"0", pad) ^ s
    end

  fun padHexInf (width : int, n : IntInf.int) : string =
    let
      fun loop (k, acc) =
        if IntInf.<= (k, zeroInf) then acc
        else
          let
            val d = IntInf.toInt (IntInf.mod (k, inf16))
          in
            loop (IntInf.div (k, inf16), hexDigit d :: acc)
          end
      val digits = if IntInf.<= (n, zeroInf) then [#"0"] else loop (n, [])
      val s = String.implode digits
      val pad = width - String.size s
    in
      if pad <= 0 then s else repeatChar (#"0", pad) ^ s
    end

  fun formatHexDump (bytes : Word8Vector.vector, offset : IntInf.int, window : int) : string =
    let
      val n = Word8Vector.length bytes
      val nInf = IntInf.fromInt n
      val offInf =
        if IntInf.< (offset, zeroInf) then zeroInf
        else if IntInf.> (offset, nInf) then nInf
        else offset
      val off = IntInf.toInt offInf
      val win = if window <= 0 then 16 else window
      val lo = if win >= off then 0 else off - win
      val hi = if win >= n - off then n else off + win
      val loInf = IntInf.fromInt lo
      val hiInf = IntInf.fromInt hi
      val startRow = IntInf.* (IntInf.div (loInf, inf16), inf16)
      val rowOff = IntInf.* (IntInf.div (offInf, inf16), inf16)
      val rowOffNext = IntInf.+ (rowOff, inf16)
      val rowLimit =
        let
          val rawEnd = IntInf.* (IntInf.div (IntInf.+ (hiInf, inf15), inf16), inf16)
          val end1 = IntInf.max (rawEnd, rowOffNext)
          val maxRow = IntInf.max (rowOffNext, IntInf.* (IntInf.div (IntInf.+ (nInf, inf15), inf16), inf16))
        in
          IntInf.min (maxRow, end1)
        end

      fun emitHexCells (r : IntInf.int) : string =
        let
          fun cell j =
            let
              val idxInf = IntInf.+ (r, IntInf.fromInt j)
            in
              if IntInf.< (idxInf, nInf) then
                padHex (2, Word8.toInt (Word8Vector.sub (bytes, IntInf.toInt idxInf))) ^ " "
              else "   "
            end
        in
          String.concat (List.tabulate (16, cell))
        end

      fun emitAsciiCells (r : IntInf.int) : string =
        let
          fun cell j =
            let
              val idxInf = IntInf.+ (r, IntInf.fromInt j)
            in
              if IntInf.< (idxInf, nInf) then
                let
                  val b = Word8.toInt (Word8Vector.sub (bytes, IntInf.toInt idxInf))
                in
                  if b >= 32 andalso b <= 126 then Char.chr b else #"."
                end
              else #" "
            end
        in
          CharVector.tabulate (16, cell)
        end

      fun buildRows (r : IntInf.int, acc : string list) : string =
        if IntInf.>= (r, rowLimit) then
          String.concatWith "\n" (List.rev acc)
        else
          let
            val line = padHexInf (8, r) ^ ": " ^ emitHexCells r ^ "|" ^ emitAsciiCells r ^ "|"
            val rNext = IntInf.+ (r, inf16)
            val acc' =
              if IntInf.>= (offInf, r) andalso IntInf.< (offInf, rNext) then
                let
                  val col = 10 + IntInf.toInt (IntInf.- (offInf, r)) * 3
                  val marker = repeatChar (#" ", col) ^ "^^"
                in
                  marker :: line :: acc
                end
              else line :: acc
          in
            buildRows (rNext, acc')
          end
    in
      buildRows (startRow, [])
    end
end
