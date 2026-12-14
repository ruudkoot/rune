(* Implements: ASN1_POS *)
structure Asn1Pos :> ASN1_POS =
struct
  type pos = {
    byteOffset : int,
    bitOffset : int,
    line : int,
    column : int
  }

  type span = {
    source : string option,
    startPos : pos,
    endPos : pos
  }

  datatype error_category =
      Lexical
    | Tag
    | Length
    | Content
    | Canonical
    | Indefinite
    | Pem
    | Schema
    | Constraint
    | Per
    | Oer
    | Xer
    | Jer
    | Path
    | Limit
    | Serialization
    | Io

  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  exception Asn1Error of error

  val start : pos = {byteOffset = 0, bitOffset = 0, line = 1, column = 1}

  val emptySpan : span = {source = NONE, startPos = start, endPos = start}

  fun byteSpan (src, offset, len) : span =
    let
      val off = Int.max (0, offset)
      val endOff = off + Int.max (0, len)
    in
      {source = src,
       startPos = {byteOffset = off, bitOffset = 0, line = 0, column = 0},
       endPos = {byteOffset = endOff, bitOffset = 0, line = 0, column = 0}}
    end

  fun bitSpan (src, byteOff, bitOff) : span =
    let
      val bo = Int.max (0, byteOff)
      val bi = Int.max (0, Int.min (7, bitOff))
      val p = {byteOffset = bo, bitOffset = bi, line = 0, column = 0}
    in
      {source = src, startPos = p, endPos = p}
    end

  fun hexDigit n =
    if n < 10 then chr (ord #"0" + n) else chr (ord #"A" + n - 10)

  fun intToHex n =
    if n <= 0 then "0"
    else
      let
        fun loop k acc =
          if k = 0 then String.implode acc
          else loop (k div 16) (hexDigit (k mod 16) :: acc)
      in
        loop n []
      end

  fun padHex (width, n) =
    let
      val s = intToHex (Int.max (0, n))
      val pad = width - size s
    in
      if pad <= 0 then s else CharVector.tabulate (pad, fn _ => #"0") ^ s
    end

  fun formatPos (p : pos) =
    if #line p > 0 then
      Int.toString (#line p) ^ ":" ^ Int.toString (#column p)
    else
      let
        val base = "@0x" ^ intToHex (#byteOffset p)
      in
        if #bitOffset p > 0 then base ^ ":" ^ Int.toString (#bitOffset p)
        else base
      end

  fun categoryName c =
    case c of
        Lexical => "Lexical"
      | Tag => "Tag"
      | Length => "Length"
      | Content => "Content"
      | Canonical => "Canonical"
      | Indefinite => "Indefinite"
      | Pem => "Pem"
      | Schema => "Schema"
      | Constraint => "Constraint"
      | Per => "Per"
      | Oer => "Oer"
      | Xer => "Xer"
      | Jer => "Jer"
      | Path => "Path"
      | Limit => "Limit"
      | Serialization => "Serialization"
      | Io => "Io"

  fun formatError (e : error) =
    let
      val loc =
        case #source (#span e) of
            SOME s => s ^ ":" ^ formatPos (#startPos (#span e))
          | NONE => formatPos (#startPos (#span e))
      val head = loc ^ ": [" ^ categoryName (#category e) ^ "/" ^ #code e ^ "] " ^ #message e
    in
      case #context e of
          SOME ctx => head ^ " (" ^ ctx ^ ")"
        | NONE => head
    end

  fun getLine (src, targetLine) =
    let
      val n = size src
      fun scan i cur lineStart =
        if i >= n then
          if cur = targetLine then SOME (String.substring (src, lineStart, n - lineStart))
          else NONE
        else
          let val c = String.sub (src, i)
          in
            if c = #"\n" then
              if cur = targetLine then
                let val len = if i > lineStart andalso String.sub (src, i - 1) = #"\r"
                              then i - 1 - lineStart else i - lineStart
                in SOME (String.substring (src, lineStart, len)) end
              else scan (i + 1) (cur + 1) (i + 1)
            else scan (i + 1) cur lineStart
          end
    in
      if targetLine <= 0 then NONE else scan 0 1 0
    end

  fun formatErrorWithSource (src, e : error) =
    let
      val header = formatError e
      val sp = #startPos (#span e)
      val ep = #endPos (#span e)
    in
      case getLine (src, #line sp) of
          NONE => header
        | SOME lineText =>
            let
              val col = Int.max (1, #column sp)
              val spanLen =
                if #line ep = #line sp andalso #column ep > #column sp
                then Int.max (1, #column ep - #column sp)
                else 1
              val indent = CharVector.tabulate (col - 1, fn _ => #" ")
              val carets = CharVector.tabulate (spanLen, fn _ => #"^")
              val lnStr = Int.toString (#line sp)
              val gutter = CharVector.tabulate (size lnStr, fn _ => #" ")
            in
              header ^ "\n" ^ lnStr ^ " | " ^ lineText ^ "\n" ^ gutter ^ " | " ^ indent ^ carets
            end
    end

  fun formatHexDump (bytes, e : error) =
    let
      val header = formatError e
      val n = Word8Vector.length bytes
      val off = Int.max (0, Int.min (n, #byteOffset (#startPos (#span e))))
      val rowStart = (off div 16) * 16
      val startRow = Int.max (0, rowStart - 16)
      val endRow = Int.min (n, rowStart + 32)
      val buf = CharBuf.new 256
      fun emitRow r =
        if r >= endRow andalso not (r = rowStart andalso n = 0) then ()
        else
          let
            val () = CharBuf.pushString (buf, "\n" ^ padHex (8, r) ^ ": ")
            fun emitHex j =
              if j >= 16 then ()
              else
                let
                  val idx = r + j
                  val () =
                    if idx < n then
                      let val b = Word8.toInt (Word8Vector.sub (bytes, idx))
                      in CharBuf.pushString (buf, padHex (2, b) ^ " ") end
                    else CharBuf.pushString (buf, "   ")
                in
                  emitHex (j + 1)
                end
            val () = emitHex 0
            val () = CharBuf.pushString (buf, "|")
            fun emitAscii j =
              if j >= 16 then ()
              else
                let
                  val idx = r + j
                  val () =
                    if idx < n then
                      let val b = Word8.toInt (Word8Vector.sub (bytes, idx))
                      in CharBuf.pushChar (buf, if b >= 32 andalso b <= 126 then chr b else #".") end
                    else CharBuf.pushChar (buf, #" ")
                in
                  emitAscii (j + 1)
                end
            val () = emitAscii 0
            val () = CharBuf.pushChar (buf, #"|")
            val () =
              if off >= r andalso off < r + 16 then
                let
                  val col = 10 + (off - r) * 3
                in
                  CharBuf.pushChar (buf, #"\n");
                  CharBuf.pushString (buf, CharVector.tabulate (col, fn _ => #" "));
                  CharBuf.pushString (buf, "^^")
                end
              else ()
          in
            if r + 16 < endRow then emitRow (r + 16) else ()
          end
      val () = CharBuf.pushString (buf, header)
      val () = emitRow startRow
    in
      CharBuf.contents buf
    end
end
