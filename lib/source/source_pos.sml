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
                if i + 1 < n andalso String.sub (src, i + 1) = #"\n" then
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
            val caretOffset = colNo - 1
            val caretLen =
              if #line ePos = lineNo andalso #column ePos > colNo then
                #column ePos - colNo
              else 1
            val spaces = repeatChar (#" ", caretOffset)
            val carets = repeatChar (#"^", caretLen)
          in
            header ^ "\n"
            ^ gutter ^ " | " ^ lineText ^ "\n"
            ^ padGutter ^ " | " ^ spaces ^ carets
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
      val lo = Int.max (0, off - win)
      val hi = Int.min (n, off + win)
      val startRow = (lo div 16) * 16
      val rowOff = (off div 16) * 16
      val rowLimit =
        let
          val rawEnd = ((hi + 15) div 16) * 16
          val end1 = Int.max (rawEnd, rowOff + 16)
          val maxRow = Int.max (rowOff + 16, ((n + 15) div 16) * 16)
        in
          Int.min (maxRow, end1)
        end

      fun emitHexCells r =
        let
          fun cell j =
            let
              val idx = r + j
            in
              if idx < n then
                padHex (2, Word8.toInt (Word8Vector.sub (bytes, idx))) ^ " "
              else "   "
            end
        in
          String.concat (List.tabulate (16, cell))
        end

      fun emitAsciiCells r =
        let
          fun cell j =
            let
              val idx = r + j
            in
              if idx < n then
                let
                  val b = Word8.toInt (Word8Vector.sub (bytes, idx))
                in
                  if b >= 32 andalso b <= 126 then Char.chr b else #"."
                end
              else #" "
            end
        in
          CharVector.tabulate (16, cell)
        end

      fun buildRows (r, acc) =
        if r >= rowLimit then
          String.concatWith "\n" (List.rev acc)
        else
          let
            val line = padHex (8, r) ^ ": " ^ emitHexCells r ^ "|" ^ emitAsciiCells r ^ "|"
            val acc' =
              if off >= r andalso off < r + 16 then
                let
                  val col = 10 + (off - r) * 3
                  val marker = repeatChar (#" ", col) ^ "^^"
                in
                  marker :: line :: acc
                end
              else line :: acc
          in
            buildRows (r + 16, acc')
          end
    in
      buildRows (startRow, [])
    end
end
