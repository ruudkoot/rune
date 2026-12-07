(* Internal PDF COS (ISO 32000-2 sections 7.2-7.3) lexer, parser, serializer,
   non-exponential real formatter, and growable byte buffer. *)
structure PdfLex =
struct
  type obj_ref = {objNum : int, gen : int}

  datatype obj =
      Null
    | Bool of bool
    | Int of int
    | Real of real
    | Str of Word8Vector.vector
    | Name of string
    | Array of obj vector
    | Dict of (string * obj) list
    | Stream of {dict : (string * obj) list, rawData : Word8Vector.vector}
    | Ref of obj_ref

  datatype error_code =
      SyntaxError
    | InvalidHeader
    | InvalidXref
    | InvalidObjectStream
    | CyclicReference
    | MissingObject
    | InvalidStreamFilter
    | EncryptedDocument
    | LimitExceeded
    | TruncatedData

  exception PdfError of {code : error_code, offset : int option, message : string}

  fun fail (code : error_code) (offOpt : int option) (msg : string) : 'a =
    raise PdfError {code = code, offset = offOpt, message = msg}

  (* ---- Growable byte buffer ---- *)

  type buf = {arr : Word8Array.array ref, len : int ref}

  fun mkBuf (cap : int) : buf =
    let
      val c = if cap < 64 then 64 else cap
    in
      {arr = ref (Word8Array.array (c, 0w0)), len = ref 0}
    end

  fun bufEnsure ({arr, len} : buf, extra : int) : unit =
    let
      val cur = !arr
      val need = !len + extra
      val cap = Word8Array.length cur
    in
      if need <= cap then ()
      else
        let
          fun grow c = if c >= need then c else grow (c * 2)
          val newCap = grow (if cap < 64 then 64 else cap)
          val next = Word8Array.array (newCap, 0w0)
          val () =
            Word8Array.copy {
              src = cur,
              dst = next,
              di = 0
            }
        in
          arr := next
        end
    end

  fun bufPushByte (b as {arr, len} : buf, w : Word8.word) : unit =
    let
      val n = !len
      val () = bufEnsure (b, 1)
    in
      Word8Array.update (!arr, n, w);
      len := n + 1
    end

  fun bufPushIntByte (b : buf, x : int) : unit =
    bufPushByte (b, Word8.fromInt (x mod 256))

  fun bufPushString (b as {arr, len} : buf, s : string) : unit =
    let
      val m = String.size s
      val () = if m = 0 then () else bufEnsure (b, m)
      val base = !len
      val a = !arr
      fun loop i =
        if i >= m then ()
        else (
          Word8Array.update (a, base + i, Word8.fromInt (Char.ord (String.sub (s, i))));
          loop (i + 1)
        )
    in
      loop 0;
      len := base + m
    end

  fun bufPushVec (b as {arr, len} : buf, v : Word8Vector.vector) : unit =
    let
      val m = Word8Vector.length v
      val () = if m = 0 then () else bufEnsure (b, m)
      val base = !len
    in
      if m = 0 then ()
      else (
        Word8Array.copyVec {src = v, dst = !arr, di = base};
        len := base + m
      )
    end

  fun bufLength ({len, ...} : buf) : int = !len

  fun bufToVector ({arr, len} : buf) : Word8Vector.vector =
    Word8ArraySlice.vector (Word8ArraySlice.slice (!arr, 0, SOME (!len)))

  (* ---- Dictionary helpers ---- *)

  fun dictGet ([] : (string * obj) list, _ : string) : obj option = NONE
    | dictGet ((k, v) :: rest, key) =
        if k = key then SOME v else dictGet (rest, key)

  fun dictSet (entries : (string * obj) list, key : string, value : obj) : (string * obj) list =
    let
      fun go ([], acc, replaced) =
            if replaced then List.rev acc
            else List.rev ((key, value) :: acc)
        | go ((k, v) :: rest, acc, replaced) =
            if k = key then
              if replaced then go (rest, acc, true)
              else go (rest, (key, value) :: acc, true)
            else
              go (rest, (k, v) :: acc, replaced)
    in
      go (entries, [], false)
    end

  fun dictRemove (entries : (string * obj) list, key : string) : (string * obj) list =
    List.filter (fn (k, _) => k <> key) entries

  (* ---- Character classification (ISO 32000-2 section 7.2.3) ---- *)

  fun isWhitespaceByte (b : int) : bool =
    b = 0x00 orelse b = 0x09 orelse b = 0x0A orelse b = 0x0C orelse b = 0x0D orelse b = 0x20

  fun isDelimiterByte (b : int) : bool =
    b = 0x28 (* '(' *) orelse b = 0x29 (* ')' *)
    orelse b = 0x3C (* '<' *) orelse b = 0x3E (* '>' *)
    orelse b = 0x5B (* '[' *) orelse b = 0x5D (* ']' *)
    orelse b = 0x7B (* '{' *) orelse b = 0x7D (* '}' *)
    orelse b = 0x2F (* '/' *) orelse b = 0x25 (* '%' *)

  fun isRegularByte (b : int) : bool =
    not (isWhitespaceByte b) andalso not (isDelimiterByte b)

  fun byteAt (v : Word8Vector.vector, i : int) : int =
    Word8.toInt (Word8Vector.sub (v, i))

  fun hexDigitVal (b : int) : int option =
    if b >= 0x30 andalso b <= 0x39 then SOME (b - 0x30)
    else if b >= 0x41 andalso b <= 0x46 then SOME (b - 0x41 + 10)
    else if b >= 0x61 andalso b <= 0x66 then SOME (b - 0x61 + 10)
    else NONE

  fun hexCharUpper (n : int) : char =
    if n < 10 then Char.chr (0x30 + n)
    else Char.chr (0x41 + (n - 10))

  (* ---- Number formatting (ISO 32000-2 section 7.3.3) ---- *)

  fun formatInt (n : int) : string =
    if n < 0 then
      let
        val q = Int.quot (n, 10)
        val r = Int.~ (Int.rem (n, 10))
      in
        if q = 0 then "-" ^ Int.toString r
        else "-" ^ Int.toString (Int.~ q) ^ Int.toString r
      end
    else
      Int.toString n

  fun trimFracZeros (s : string) : string =
    let
      val n = String.size s
      fun findDot i =
        if i >= n then NONE
        else if String.sub (s, i) = #"." then SOME i
        else findDot (i + 1)
    in
      case findDot 0 of
        NONE => s
      | SOME dotPos =>
          let
            fun strip i =
              if i <= dotPos then dotPos
              else if String.sub (s, i) = #"0" then strip (i - 1)
              else i + 1
            val endPos = strip (n - 1)
          in
            String.substring (s, 0, endPos)
          end
    end

  fun formatReal (x : real) : string =
    if not (Real.isFinite x) then
      fail SyntaxError NONE "non-finite real number cannot be serialized in PDF"
    else
      let
        val ax = Real.abs x
      in
        if ax < 1.0e~9 then "0"
        else
          let
            val raw =
              if ax >= 1.0e15 then Real.fmt (StringCvt.FIX (SOME 0)) ax
              else Real.fmt (StringCvt.FIX (SOME 6)) ax
            val clean =
              if String.size raw > 0 andalso String.sub (raw, 0) = #"~" then
                String.extract (raw, 1, NONE)
              else raw
            val trimmed = trimFracZeros clean
          in
            if trimmed = "" orelse trimmed = "0" then "0"
            else if x < 0.0 then "-" ^ trimmed
            else trimmed
          end
      end

  (* ---- Name and string serialization ---- *)

  fun encodeNameToBuf (b : buf, s : string) : unit =
    let
      val n = String.size s
      val () = bufPushIntByte (b, 0x2F) (* '/' *)
      fun loop i =
        if i >= n then ()
        else
          let
            val c = Char.ord (String.sub (s, i))
          in
            if c < 0x21 orelse c > 0x7E orelse c = 0x23 orelse isDelimiterByte c then (
              bufPushIntByte (b, 0x23); (* '#' *)
              bufPushIntByte (b, Char.ord (hexCharUpper (c div 16)));
              bufPushIntByte (b, Char.ord (hexCharUpper (c mod 16)))
            ) else
              bufPushIntByte (b, c);
            loop (i + 1)
          end
    in
      loop 0
    end

  fun encodeName (s : string) : string =
    let
      val b = mkBuf (String.size s + 8)
      val () = encodeNameToBuf (b, s)
    in
      Byte.bytesToString (bufToVector b)
    end

  fun encodeLiteralStringToBuf (b : buf, v : Word8Vector.vector) : unit =
    let
      val n = Word8Vector.length v
      val () = bufPushIntByte (b, 0x28) (* '(' *)
      fun loop i =
        if i >= n then ()
        else
          let
            val c = byteAt (v, i)
          in
            if c = 0x0A then bufPushString (b, "\\n")
            else if c = 0x0D then bufPushString (b, "\\r")
            else if c = 0x09 then bufPushString (b, "\\t")
            else if c = 0x08 then bufPushString (b, "\\b")
            else if c = 0x0C then bufPushString (b, "\\f")
            else if c = 0x28 then bufPushString (b, "\\(")
            else if c = 0x29 then bufPushString (b, "\\)")
            else if c = 0x5C then bufPushString (b, "\\\\")
            else if c >= 0x20 andalso c <= 0x7E then bufPushIntByte (b, c)
            else (
              bufPushIntByte (b, 0x5C);
              bufPushIntByte (b, 0x30 + (c div 64));
              bufPushIntByte (b, 0x30 + ((c div 8) mod 8));
              bufPushIntByte (b, 0x30 + (c mod 8))
            );
            loop (i + 1)
          end
    in
      loop 0;
      bufPushIntByte (b, 0x29) (* ')' *)
    end

  fun encodeHexStringToBuf (b : buf, v : Word8Vector.vector) : unit =
    let
      val n = Word8Vector.length v
      val () = bufPushIntByte (b, 0x3C) (* '<' *)
      fun loop i =
        if i >= n then ()
        else
          let
            val c = byteAt (v, i)
          in
            bufPushIntByte (b, Char.ord (hexCharUpper (c div 16)));
            bufPushIntByte (b, Char.ord (hexCharUpper (c mod 16)));
            loop (i + 1)
          end
    in
      loop 0;
      bufPushIntByte (b, 0x3E) (* '>' *)
    end

  fun serializeDictToBuf (b : buf, entries : (string * obj) list) : unit =
    case entries of
      [] => bufPushString (b, "<<>>")
    | _ =>
        let
          fun loop [] = ()
            | loop ((k, v) :: rest) = (
                bufPushIntByte (b, 0x20);
                encodeNameToBuf (b, k);
                bufPushIntByte (b, 0x20);
                serializeObjToBuf (b, v);
                loop rest
              )
        in
          bufPushString (b, "<<");
          loop entries;
          bufPushString (b, " >>")
        end

  and serializeObjToBuf (b : buf, ob : obj) : unit =
    case ob of
      Null => bufPushString (b, "null")
    | Bool true => bufPushString (b, "true")
    | Bool false => bufPushString (b, "false")
    | Int n => bufPushString (b, formatInt n)
    | Real r => bufPushString (b, formatReal r)
    | Str v => encodeLiteralStringToBuf (b, v)
    | Name s => encodeNameToBuf (b, s)
    | Array arr =>
        let
          val n = Vector.length arr
          fun loop i =
            if i >= n then ()
            else (
              if i > 0 then bufPushIntByte (b, 0x20) else ();
              serializeObjToBuf (b, Vector.sub (arr, i));
              loop (i + 1)
            )
        in
          bufPushIntByte (b, 0x5B); (* '[' *)
          loop 0;
          bufPushIntByte (b, 0x5D)  (* ']' *)
        end
    | Dict entries => serializeDictToBuf (b, entries)
    | Stream {dict, rawData} =>
        let
          val d = dictSet (dict, "Length", Int (Word8Vector.length rawData))
        in
          serializeDictToBuf (b, d);
          bufPushString (b, "\nstream\n");
          bufPushVec (b, rawData);
          bufPushString (b, "\nendstream")
        end
    | Ref {objNum, gen} => (
        bufPushString (b, formatInt objNum);
        bufPushIntByte (b, 0x20);
        bufPushString (b, formatInt gen);
        bufPushString (b, " R")
      )

  fun serializeObject (ob : obj) : Word8Vector.vector =
    let
      val b = mkBuf 64
      val () = serializeObjToBuf (b, ob)
    in
      bufToVector b
    end

  (* ---- Lexing primitives ---- *)

  fun skipComment (v : Word8Vector.vector, i : int) : int =
    let
      val n = Word8Vector.length v
      fun loop p =
        if p >= n then p
        else
          let val c = byteAt (v, p)
          in
            if c = 0x0A then p + 1
            else if c = 0x0D then
              if p + 1 < n andalso byteAt (v, p + 1) = 0x0A then p + 2
              else p + 1
            else loop (p + 1)
          end
    in
      loop (i + 1)
    end

  fun skipWsAndComments (v : Word8Vector.vector, i : int) : int =
    let
      val n = Word8Vector.length v
      fun loop p =
        if p >= n then p
        else
          let val c = byteAt (v, p)
          in
            if isWhitespaceByte c then loop (p + 1)
            else if c = 0x25 (* '%' *) then loop (skipComment (v, p))
            else p
          end
    in
      loop i
    end

  fun readRegularToken (v : Word8Vector.vector, start : int) : string * int =
    let
      val n = Word8Vector.length v
      fun scan p =
        if p >= n then p
        else if isRegularByte (byteAt (v, p)) then scan (p + 1)
        else p
      val stop = scan start
      val slice = Word8VectorSlice.slice (v, start, SOME (stop - start))
    in
      (Byte.unpackStringVec slice, stop)
    end

  fun matchKeywordAt (v : Word8Vector.vector, pos : int, kw : string) : int option =
    let
      val n = Word8Vector.length v
      val m = String.size kw
    in
      if pos + m > n then NONE
      else
        let
          fun cmp i =
            if i >= m then true
            else if byteAt (v, pos + i) = Char.ord (String.sub (kw, i)) then cmp (i + 1)
            else false
        in
          if cmp 0 then
            let val after = pos + m
            in
              if after >= n orelse not (isRegularByte (byteAt (v, after))) then SOME after
              else NONE
            end
          else NONE
        end
    end

  fun parseNonNegIntToken (tok : string) : int option =
    let
      val m = String.size tok
      fun allDigits i =
        if i >= m then true
        else
          let val c = Char.ord (String.sub (tok, i))
          in c >= 0x30 andalso c <= 0x39 andalso allDigits (i + 1) end
    in
      if m = 0 orelse not (allDigits 0) then NONE
      else (Int.fromString tok handle Overflow => NONE)
    end

  fun parsePdfNumber (tok : string, off : int) : obj option =
    let
      val m = String.size tok
    in
      if m = 0 then NONE
      else
        let
          val c0 = String.sub (tok, 0)
          val (neg, startIdx) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
          fun scan (i, sawDot, intDigits, fracDigits) =
            if i >= m then SOME (sawDot, intDigits, fracDigits)
            else
              let val ch = String.sub (tok, i)
              in
                if ch >= #"0" andalso ch <= #"9" then
                  if sawDot then scan (i + 1, true, intDigits, fracDigits + 1)
                  else scan (i + 1, false, intDigits + 1, fracDigits)
                else if ch = #"." andalso not sawDot then
                  scan (i + 1, true, intDigits, fracDigits)
                else NONE
              end
        in
          case scan (startIdx, false, 0, 0) of
            NONE => NONE
          | SOME (sawDot, intDigits, fracDigits) =>
              if intDigits + fracDigits = 0 then NONE
              else if not sawDot then
                let
                  val digits = String.extract (tok, startIdx, NONE)
                  val smlStr = if neg then "~" ^ digits else digits
                in
                  (case Int.fromString smlStr of
                     SOME n => SOME (Int n)
                   | NONE => NONE)
                  handle Overflow =>
                    (case Real.fromString (smlStr ^ ".0") of
                       SOME r =>
                         if Real.isFinite r then SOME (Real r)
                         else fail SyntaxError (SOME off) ("numeric overflow: " ^ tok)
                     | NONE => fail SyntaxError (SOME off) ("invalid integer: " ^ tok))
                end
              else
                let
                  val body = String.extract (tok, startIdx, NONE)
                  val fixedHead = if intDigits = 0 then "0" ^ body else body
                  val fixedBoth = if fracDigits = 0 then fixedHead ^ "0" else fixedHead
                  val smlStr = if neg then "~" ^ fixedBoth else fixedBoth
                in
                  case Real.fromString smlStr of
                    SOME r =>
                      if Real.isFinite r then SOME (Real r)
                      else fail SyntaxError (SOME off) ("real overflow: " ^ tok)
                  | NONE => fail SyntaxError (SOME off) ("invalid real number: " ^ tok)
                end
        end
    end

  fun parseNameAt (v : Word8Vector.vector, slashPos : int) : string * int =
    let
      val n = Word8Vector.length v
      val b = mkBuf 32
      fun loop p =
        if p >= n then p
        else
          let val c = byteAt (v, p)
          in
            if not (isRegularByte c) then p
            else if c = 0x23 (* '#' *) then
              if p + 2 >= n then
                fail SyntaxError (SOME p) "truncated #XX escape in PDF name"
              else
                (case (hexDigitVal (byteAt (v, p + 1)), hexDigitVal (byteAt (v, p + 2))) of
                   (SOME hi, SOME lo) => (
                     bufPushIntByte (b, hi * 16 + lo);
                     loop (p + 3)
                   )
                 | _ => fail SyntaxError (SOME p) "invalid hex digit in PDF name escape")
            else (
              bufPushIntByte (b, c);
              loop (p + 1)
            )
          end
      val endPos = loop (slashPos + 1)
    in
      (Byte.bytesToString (bufToVector b), endPos)
    end

  fun parseLiteralStringAt (v : Word8Vector.vector, openPos : int) : Word8Vector.vector * int =
    let
      val n = Word8Vector.length v
      val b = mkBuf 32
      fun isOctal c = c >= 0x30 andalso c <= 0x37
      fun loop (p, depth) =
        if p >= n then
          fail TruncatedData (SOME openPos) "unterminated PDF literal string"
        else
          let val c = byteAt (v, p)
          in
            if c = 0x28 (* '(' *) then (
              bufPushIntByte (b, c);
              loop (p + 1, depth + 1)
            ) else if c = 0x29 (* ')' *) then
              if depth = 1 then p + 1
              else (
                bufPushIntByte (b, c);
                loop (p + 1, depth - 1)
              )
            else if c = 0x0D (* CR -> normalized LF *) then (
              bufPushIntByte (b, 0x0A);
              if p + 1 < n andalso byteAt (v, p + 1) = 0x0A then loop (p + 2, depth)
              else loop (p + 1, depth)
            ) else if c = 0x5C (* '\\' *) then
              if p + 1 >= n then
                fail TruncatedData (SOME p) "unterminated escape in PDF literal string"
              else
                let val e = byteAt (v, p + 1)
                in
                  if e = 0x6E (* 'n' *) then (bufPushIntByte (b, 0x0A); loop (p + 2, depth))
                  else if e = 0x72 (* 'r' *) then (bufPushIntByte (b, 0x0D); loop (p + 2, depth))
                  else if e = 0x74 (* 't' *) then (bufPushIntByte (b, 0x09); loop (p + 2, depth))
                  else if e = 0x62 (* 'b' *) then (bufPushIntByte (b, 0x08); loop (p + 2, depth))
                  else if e = 0x66 (* 'f' *) then (bufPushIntByte (b, 0x0C); loop (p + 2, depth))
                  else if e = 0x28 orelse e = 0x29 orelse e = 0x5C then (
                    bufPushIntByte (b, e);
                    loop (p + 2, depth)
                  ) else if e = 0x0A then
                    loop (p + 2, depth)
                  else if e = 0x0D then
                    if p + 2 < n andalso byteAt (v, p + 2) = 0x0A then loop (p + 3, depth)
                    else loop (p + 2, depth)
                  else if isOctal e then
                    let
                      val d1 = e - 0x30
                      val (valOct, nextP) =
                        if p + 2 < n andalso isOctal (byteAt (v, p + 2)) then
                          let val d2 = byteAt (v, p + 2) - 0x30
                          in
                            if p + 3 < n andalso isOctal (byteAt (v, p + 3)) then
                              let val d3 = byteAt (v, p + 3) - 0x30
                              in ((d1 * 64 + d2 * 8 + d3) mod 256, p + 4) end
                            else
                              (d1 * 8 + d2, p + 3)
                          end
                        else
                          (d1, p + 2)
                    in
                      bufPushIntByte (b, valOct);
                      loop (nextP, depth)
                    end
                  else (
                    (* Per ISO 32000-2 section 7.3.4.2, ignore backslash before other chars *)
                    bufPushIntByte (b, e);
                    loop (p + 2, depth)
                  )
                end
            else (
              bufPushIntByte (b, c);
              loop (p + 1, depth)
            )
          end
      val endPos = loop (openPos + 1, 1)
    in
      (bufToVector b, endPos)
    end

  fun parseHexStringAt (v : Word8Vector.vector, openPos : int) : Word8Vector.vector * int =
    let
      val n = Word8Vector.length v
      val b = mkBuf 32
      fun loop (p, pending : int option) =
        if p >= n then
          fail TruncatedData (SOME openPos) "unterminated PDF hex string"
        else
          let val c = byteAt (v, p)
          in
            if c = 0x3E (* '>' *) then (
              case pending of
                SOME hi => bufPushIntByte (b, hi * 16)
              | NONE => ();
              p + 1
            ) else if isWhitespaceByte c then
              loop (p + 1, pending)
            else
              case hexDigitVal c of
                SOME d =>
                  (case pending of
                     NONE => loop (p + 1, SOME d)
                   | SOME hi => (
                       bufPushIntByte (b, hi * 16 + d);
                       loop (p + 1, NONE)
                     ))
              | NONE =>
                  fail SyntaxError (SOME p) "invalid character in PDF hex string"
          end
      val endPos = loop (openPos + 1, NONE)
    in
      (bufToVector b, endPos)
    end

  (* ---- Object parser ---- *)

  val maxNestingDepth = 128

  fun parseObjectWith
      {allowRefs : bool, allowStream : bool, resolveLength : obj -> int option}
      (v : Word8Vector.vector, startPos : int) : obj * int =
    let
      val n = Word8Vector.length v

      fun parseAt (depth : int, pos0 : int, streamOk : bool) : obj * int =
        let
          val () =
            if depth > maxNestingDepth then
              fail LimitExceeded (SOME pos0) "PDF object nesting depth exceeded"
            else ()
          val p = skipWsAndComments (v, pos0)
        in
          if p >= n then
            fail TruncatedData (SOME p) "unexpected end of input while parsing PDF object"
          else
            let val c = byteAt (v, p)
            in
              if c = 0x28 (* '(' *) then
                let val (s, p') = parseLiteralStringAt (v, p)
                in (Str s, p') end
              else if c = 0x2F (* '/' *) then
                let val (nm, p') = parseNameAt (v, p)
                in (Name nm, p') end
              else if c = 0x5B (* '[' *) then
                parseArray (depth + 1, p + 1, [])
              else if c = 0x3C (* '<' *) then
                if p + 1 < n andalso byteAt (v, p + 1) = 0x3C then
                  let
                    val (entries, pDictEnd) = parseDict (depth + 1, p + 2, [])
                  in
                    if streamOk then maybeParseStream (entries, pDictEnd)
                    else (Dict entries, pDictEnd)
                  end
                else
                  let val (s, p') = parseHexStringAt (v, p)
                  in (Str s, p') end
              else if isDelimiterByte c then
                fail SyntaxError (SOME p) ("unexpected delimiter '" ^ String.str (Char.chr c) ^ "'")
              else
                let
                  val (tok, p1) = readRegularToken (v, p)
                in
                  if tok = "null" then (Null, p1)
                  else if tok = "true" then (Bool true, p1)
                  else if tok = "false" then (Bool false, p1)
                  else
                    case parsePdfNumber (tok, p) of
                      NONE => fail SyntaxError (SOME p) ("unexpected PDF token: " ^ tok)
                    | SOME (Int objNum) =>
                        if allowRefs then
                          (case parseNonNegIntToken tok of
                             SOME num =>
                               let
                                 val p2 = skipWsAndComments (v, p1)
                               in
                                 if p2 < n andalso isRegularByte (byteAt (v, p2)) then
                                   let val (tok2, p3) = readRegularToken (v, p2)
                                   in
                                     case parseNonNegIntToken tok2 of
                                       SOME gen =>
                                         let val p4 = skipWsAndComments (v, p3)
                                         in
                                           case matchKeywordAt (v, p4, "R") of
                                             SOME p5 => (Ref {objNum = num, gen = gen}, p5)
                                           | NONE => (Int objNum, p1)
                                         end
                                     | NONE => (Int objNum, p1)
                                   end
                                 else (Int objNum, p1)
                               end
                           | NONE => (Int objNum, p1))
                        else (Int objNum, p1)
                    | SOME numObj => (numObj, p1)
                end
            end
        end

      and parseArray (depth : int, pos0 : int, acc : obj list) : obj * int =
        let val p = skipWsAndComments (v, pos0)
        in
          if p >= n then
            fail TruncatedData (SOME p) "unterminated PDF array"
          else if byteAt (v, p) = 0x5D (* ']' *) then
            (Array (Vector.fromList (List.rev acc)), p + 1)
          else
            let val (elem, p') = parseAt (depth, p, false)
            in parseArray (depth, p', elem :: acc) end
        end

      and parseDict (depth : int, pos0 : int, acc : (string * obj) list)
          : (string * obj) list * int =
        let val p = skipWsAndComments (v, pos0)
        in
          if p >= n then
            fail TruncatedData (SOME p) "unterminated PDF dictionary"
          else if byteAt (v, p) = 0x3E (* '>' *) then
            if p + 1 < n andalso byteAt (v, p + 1) = 0x3E then
              (List.rev acc, p + 2)
            else
              fail SyntaxError (SOME p) "expected '>>' to close PDF dictionary"
          else if byteAt (v, p) <> 0x2F (* '/' *) then
            fail SyntaxError (SOME p) "expected PDF name key in dictionary"
          else
            let
              val (key, p1) = parseNameAt (v, p)
              val (value, p2) = parseAt (depth, p1, false)
              val acc' =
                if List.exists (fn (k, _) => k = key) acc then
                  (key, value) :: List.filter (fn (k, _) => k <> key) acc
                else
                  (key, value) :: acc
            in
              parseDict (depth, p2, acc')
            end
        end

      and maybeParseStream (entries : (string * obj) list, pDictEnd : int) : obj * int =
        let val p1 = skipWsAndComments (v, pDictEnd)
        in
          case matchKeywordAt (v, p1, "stream") of
            NONE => (Dict entries, pDictEnd)
          | SOME pAfterKw =>
              let
                (* ISO 32000-2 section 7.3.8.1: stream followed by CRLF or LF (not bare CR) *)
                val dataStart =
                  if pAfterKw + 1 < n
                     andalso byteAt (v, pAfterKw) = 0x0D
                     andalso byteAt (v, pAfterKw + 1) = 0x0A
                  then pAfterKw + 2
                  else if pAfterKw < n andalso byteAt (v, pAfterKw) = 0x0A then
                    pAfterKw + 1
                  else
                    fail SyntaxError (SOME pAfterKw) "expected LF or CRLF after 'stream' keyword"
                val lenVal =
                  case dictGet (entries, "Length") of
                    NONE =>
                      fail SyntaxError (SOME p1) "stream dictionary missing /Length"
                  | SOME (Int k) => k
                  | SOME (r as Ref _) =>
                      (case resolveLength r of
                         SOME k => k
                       | NONE => fail SyntaxError (SOME p1) "unable to resolve indirect stream /Length")
                  | SOME _ =>
                      fail SyntaxError (SOME p1) "stream /Length is not an integer"
                val () =
                  if lenVal < 0 then
                    fail SyntaxError (SOME p1) "negative stream /Length"
                  else if dataStart + lenVal > n then
                    fail TruncatedData (SOME dataStart) "stream data truncated before /Length"
                  else ()
                val rawData =
                  Word8VectorSlice.vector (Word8VectorSlice.slice (v, dataStart, SOME lenVal))
                val pAfterData = dataStart + lenVal
                val pEndKw = skipWsAndComments (v, pAfterData)
              in
                case matchKeywordAt (v, pEndKw, "endstream") of
                  SOME pAfterEnd => (Stream {dict = entries, rawData = rawData}, pAfterEnd)
                | NONE =>
                    fail SyntaxError (SOME pEndKw) "expected 'endstream' after stream data"
              end
        end
    in
      parseAt (0, startPos, allowStream)
    end

  fun parseObjectAt (v : Word8Vector.vector, pos : int) : obj * int =
    parseObjectWith {allowRefs = true, allowStream = false, resolveLength = fn _ => NONE} (v, pos)

  fun parseSingleObject (v : Word8Vector.vector) : obj =
    let
      val (ob, p1) =
        parseObjectWith {allowRefs = true, allowStream = true, resolveLength = fn _ => NONE} (v, 0)
      val p2 = skipWsAndComments (v, p1)
    in
      if p2 < Word8Vector.length v then
        fail SyntaxError (SOME p2) "unexpected trailing data after PDF object"
      else ob
    end

  fun parseIndirectDefAt
      (v : Word8Vector.vector, startPos : int, resolveLength : obj -> int option)
      : obj_ref * obj * int =
    let
      val n = Word8Vector.length v
      val p0 = skipWsAndComments (v, startPos)
      val () =
        if p0 >= n orelse not (isRegularByte (byteAt (v, p0))) then
          fail SyntaxError (SOME p0) "expected object number at indirect object definition"
        else ()
      val (tokNum, p1) = readRegularToken (v, p0)
      val objNum =
        case parseNonNegIntToken tokNum of
          SOME k => k
        | NONE => fail SyntaxError (SOME p0) ("invalid indirect object number: " ^ tokNum)
      val p2 = skipWsAndComments (v, p1)
      val () =
        if p2 >= n orelse not (isRegularByte (byteAt (v, p2))) then
          fail SyntaxError (SOME p2) "expected generation number at indirect object definition"
        else ()
      val (tokGen, p3) = readRegularToken (v, p2)
      val gen =
        case parseNonNegIntToken tokGen of
          SOME k => k
        | NONE => fail SyntaxError (SOME p2) ("invalid generation number: " ^ tokGen)
      val p4 = skipWsAndComments (v, p3)
      val p5 =
        case matchKeywordAt (v, p4, "obj") of
          SOME p' => p'
        | NONE => fail SyntaxError (SOME p4) "expected 'obj' keyword in indirect object definition"
      val p6 = skipWsAndComments (v, p5)
      (* An empty indirect object `n g obj endobj` evaluates to Null per ISO 32000-2 *)
      val (ob, p7) =
        case matchKeywordAt (v, p6, "endobj") of
          SOME pEnd => (Null, pEnd)
        | NONE =>
            let
              val (ob', pAfterObj) =
                parseObjectWith {allowRefs = true, allowStream = true, resolveLength = resolveLength}
                                (v, p6)
              val pEnd = skipWsAndComments (v, pAfterObj)
            in
              case matchKeywordAt (v, pEnd, "endobj") of
                SOME pAfterEnd => (ob', pAfterEnd)
              | NONE => fail SyntaxError (SOME pEnd) "expected 'endobj' after indirect object"
            end
    in
      ({objNum = objNum, gen = gen}, ob, p7)
    end
end
