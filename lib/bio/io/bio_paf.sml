(* Pure-SML minimap2 Pairwise mApping Format (PAF) streaming reader/writer,
   SAM-style typed auxiliary tags (`cg`, `tp`, `dv`, `NM`), and `cs` short/long
   difference-string parser and generator. *)

(* Implements: BIO_PAF *)
structure BioPaf :> BIO_PAF =
struct
  datatype cs_op =
      CsMatchLen of int
    | CsMatchSeq of string
    | CsSub of char * char
    | CsIns of string
    | CsDel of string
    | CsIntron of {
        donor : string,
        length : int,
        acceptor : string
      }

  type record = {
    queryName : string,
    queryLength : Int64.int,
    querySpan : BioCoord.span,
    strand : BioCoord.strand,
    targetName : string,
    targetLength : Int64.int,
    targetSpan : BioCoord.span,
    residueMatches : Int64.int,
    alignBlockLen : Int64.int,
    mapq : int,
    tags : BioSam.aux_tag list
  }

  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  type reader = {
    cfg : read_config,
    auto : BioBgzf.auto_reader,
    lineNo : int ref,
    eof : bool ref,
    closed : bool ref
  }

  type writer = {
    sink : ByteSink.sink,
    closed : bool ref
  }

  val defaultReadConfig : read_config = {
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  val zero64 : Int64.int = Int64.fromInt 0

  val hostMaxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt Word8Vector.maxLen

  val int32MinInf : IntInf.int = IntInf.fromLarge (Int32.toLarge (valOf Int32.minInt))
  val int32MaxInf : IntInf.int = IntInf.fromLarge (Int32.toLarge (valOf Int32.maxInt))
  val uint32MaxInf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)

  (* ---- Error & Numeric Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string,
               lineOpt : int option, offOpt : IntInf.int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = lineOpt,
      offset = offOpt
    }

  fun attachLine (lineNo : int) (exn : exn) : 'a =
    case exn of
      BioError.BioError {kind, code, message, source, line = NONE, offset} =>
        BioError.fail {kind = kind, code = code, message = message,
                       source = source, line = SOME lineNo, offset = offset}
    | BioError.BioError _ => raise exn
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" orelse code = "LZMA-DICT-LIMIT" then BioError.LimitExceeded
            else if code = "GZIP-CRC" orelse code = "GZIP-FHCRC"
                    orelse code = "CRC-MISMATCH" orelse code = "ADLER-MISMATCH" then BioError.Checksum
            else BioError.Codec
        in
          failBio (kind, code, message, SOME lineNo, SOME (IntInf.fromInt byteOffset))
        end
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", SOME lineNo, NONE)
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED", "line exceeds maxLineBytes", SOME lineNo, NONE)
    | ByteSink.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "SINK_CAPACITY_EXCEEDED", "sink capacity exceeded", SOME lineNo, NONE)
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, SOME lineNo, NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access while parsing PAF", SOME lineNo, NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow while processing PAF", SOME lineNo, NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds vector size limit", SOME lineNo, NONE)
    | _ => raise exn

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" orelse code = "LZMA-DICT-LIMIT" then BioError.LimitExceeded
            else if code = "GZIP-CRC" orelse code = "GZIP-FHCRC"
                    orelse code = "CRC-MISMATCH" orelse code = "ADLER-MISMATCH" then BioError.Checksum
            else BioError.Codec
        in
          failBio (kind, code, message, NONE, SOME (IntInf.fromInt byteOffset))
        end
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", NONE, NONE)
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED", "line exceeds maxLineBytes", NONE, NONE)
    | ByteSink.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "SINK_CAPACITY_EXCEEDED", "sink capacity exceeded", NONE, NONE)
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, NONE, NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access in PAF", NONE, NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in PAF", NONE, NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds vector size limit", NONE, NONE)
    | _ => raise exn

  fun tildeToMinus (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun fmtInt (n : int) : string = tildeToMinus (Int.toString n)
  fun fmtInt32 (n : Int32.int) : string = tildeToMinus (Int32.toString n)
  fun fmtInt64 (n : Int64.int) : string = tildeToMinus (Int64.toString n)
  fun fmtWord32 (w : Word32.word) : string = Word32.fmt StringCvt.DEC w
  fun fmtReal (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      tildeToMinus (Real.fmt (StringCvt.GEN (SOME 7)) x)

  fun parseSignedInf (s : string, field : string, lineOpt : int option) : IntInf.int =
    let
      val n = String.size s
      val () =
        if n = 0 then
          failBio (BioError.Format, "EMPTY_INTEGER", "empty integer for " ^ field, lineOpt, NONE)
        else ()
      val (neg, start) =
        case String.sub (s, 0) of
          #"-" => (true, 1)
        | #"+" => (false, 1)
        | _ => (false, 0)
      fun checkDigits i =
        if i >= n then ()
        else if Ascii.isDigit (String.sub (s, i)) then checkDigits (i + 1)
        else
          failBio (BioError.Format, "INVALID_INTEGER",
                   "invalid integer for " ^ field ^ ": '" ^ s ^ "'", lineOpt, NONE)
      val () =
        if start >= n then
          failBio (BioError.Format, "INVALID_INTEGER",
                   "invalid integer for " ^ field ^ ": '" ^ s ^ "'", lineOpt, NONE)
        else checkDigits start
      val magStr = String.extract (s, start, NONE)
    in
      case IntInf.fromString magStr of
        SOME mag => if neg then IntInf.~ mag else mag
      | NONE => failBio (BioError.Format, "INVALID_INTEGER",
                         "invalid integer for " ^ field ^ ": '" ^ s ^ "'", lineOpt, NONE)
    end

  fun parseIntRange (s : string, lo : int, hi : int, field : string, lineOpt : int option) : int =
    let
      val v = parseSignedInf (s, field, lineOpt)
    in
      if IntInf.< (v, IntInf.fromInt lo) orelse IntInf.> (v, IntInf.fromInt hi) then
        failBio (BioError.Format, "INT_OUT_OF_RANGE",
                 field ^ " value " ^ IntInf.toString v ^ " outside [" ^
                 fmtInt lo ^ ", " ^ fmtInt hi ^ "]",
                 lineOpt, NONE)
      else
        IntInf.toInt v
    end

  fun parseNonNegInt64 (s : string, field : string, lineOpt : int option) : Int64.int =
    let
      val v = parseSignedInf (s, field, lineOpt)
      val () =
        if IntInf.< (v, IntInf.fromInt 0) then
          failBio (BioError.Coordinate, "NEGATIVE_PAF_COORD",
                   field ^ " must be non-negative, got " ^ IntInf.toString v, lineOpt, NONE)
        else ()
    in
      Int64.fromLarge v
      handle Overflow =>
        failBio (BioError.Coordinate, "INT64_OVERFLOW",
                 field ^ " overflows 64-bit signed integer: '" ^ s ^ "'", lineOpt, NONE)
    end

  fun parseStrictRealOpt (s : string) : real option =
    let
      val n = String.size s
      fun scanDigits i =
        if i < n andalso Ascii.isDigit (String.sub (s, i)) then scanDigits (i + 1) else i
    in
      if n = 0 then NONE
      else
        let
          val (neg, i0) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val i1 = scanDigits i0
          val hasIntDigits = i1 > i0
          val (hasDot, i2, hasFracDigits, i3) =
            if i1 < n andalso String.sub (s, i1) = #"." then
              let val j = scanDigits (i1 + 1) in
                (true, i1 + 1, j > i1 + 1, j)
              end
            else
              (false, i1, false, i1)
        in
          if not hasIntDigits andalso not hasFracDigits then NONE
          else
            let
              val (expOk, expNeg, expStart, expEnd) =
                if i3 < n andalso (String.sub (s, i3) = #"e" orelse String.sub (s, i3) = #"E") then
                  let
                    val (eneg, e0) =
                      if i3 + 1 < n andalso String.sub (s, i3 + 1) = #"-" then (true, i3 + 2)
                      else if i3 + 1 < n andalso String.sub (s, i3 + 1) = #"+" then (false, i3 + 2)
                      else (false, i3 + 1)
                    val e1 = scanDigits e0
                  in
                    (e1 > e0, eneg, e0, e1)
                  end
                else
                  (true, false, i3, i3)
            in
              if not expOk orelse expEnd <> n then NONE
              else
                let
                  val cb = CharBuf.new (n + 4)
                  val () = if neg then CharBuf.pushChar (cb, #"~") else ()
                  val () =
                    if hasIntDigits then
                      CharBuf.pushSubstring (cb, Substring.substring (s, i0, i1 - i0))
                    else
                      CharBuf.pushChar (cb, #"0")
                  val () =
                    if hasDot then
                      (CharBuf.pushChar (cb, #".");
                       if hasFracDigits then
                         CharBuf.pushSubstring (cb, Substring.substring (s, i2, i3 - i2))
                       else
                         CharBuf.pushChar (cb, #"0"))
                    else ()
                  val () =
                    if expEnd > expStart then
                      (CharBuf.pushChar (cb, #"e");
                       if expNeg then CharBuf.pushChar (cb, #"~") else ();
                       CharBuf.pushSubstring (cb, Substring.substring (s, expStart, expEnd - expStart)))
                    else ()
                in
                  case Real.fromString (CharBuf.toString cb) of
                    SOME v => if Real.isFinite v then SOME v else NONE
                  | NONE => NONE
                end
            end
        end
    end

  fun parsePafReal (s : string, field : string, lineOpt : int option) : real =
    if String.size s = 0 then
      failBio (BioError.Format, "EMPTY_FLOAT", "empty float for " ^ field, lineOpt, NONE)
    else
      case parseStrictRealOpt s of
        SOME r => r
      | NONE =>
          failBio (BioError.Format, "INVALID_FLOAT",
                   "invalid or non-finite float for " ^ field ^ ": '" ^ s ^ "'", lineOpt, NONE)

  (* ---- String Splitting & Line Bounded Splitting ---- *)

  fun splitChar (c : char, s : string) : string list =
    let
      val n = String.size s
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          List.rev (String.substring (s, start, n - start) :: acc)
        else if String.sub (s, i) = c then
          loop (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun splitLinesBounded (lim : BioLimits.limits, text : string) : (int * string) list =
    let
      val n = String.size text
      val maxLineOpt = #maxLineBytes lim
      fun checkLen (len : int, lineNo : int) : unit =
        case maxLineOpt of
          NONE => ()
        | SOME m =>
            if len > m then
              failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                       "line length (" ^ fmtInt len ^ ") exceeds maxLineBytes (" ^ fmtInt m ^ ")",
                       SOME lineNo, NONE)
            else ()
      fun stripCr (start : int, endPos : int) : string =
        let
          val e =
            if endPos > start andalso String.sub (text, endPos - 1) = #"\r" then endPos - 1
            else endPos
        in
          String.substring (text, start, e - start)
        end
      fun loop (start : int, i : int, lineNo : int, acc : (int * string) list) =
        if i >= n then
          if start = n then List.rev acc
          else
            let
              val s = stripCr (start, n)
              val () = checkLen (String.size s, lineNo)
            in
              List.rev ((lineNo, s) :: acc)
            end
        else if String.sub (text, i) = #"\n" then
          let
            val s = stripCr (start, i)
            val () = checkLen (String.size s, lineNo)
          in
            loop (i + 1, i + 1, lineNo + 1, (lineNo, s) :: acc)
          end
        else
          loop (start, i + 1, lineNo, acc)
    in
      loop (0, 0, 1, [])
    end

  (* ---- SAM-style Auxiliary Tag Parsing & Formatting ---- *)

  fun isValidTagName (tag : string) : bool =
    String.size tag = 2 andalso
    Ascii.isAlpha (String.sub (tag, 0)) andalso
    Ascii.isAlphaNum (String.sub (tag, 1))

  fun parseAuxArray (valStr : string, lineNo : int) : BioSam.aux_array =
    if String.size valStr = 0 then
      failBio (BioError.Format, "EMPTY_AUX_ARRAY", "empty B: array tag", SOME lineNo, NONE)
    else
      let
        val subType = String.sub (valStr, 0)
        val parts =
          if String.size valStr = 1 then []
          else if String.sub (valStr, 1) <> #"," then
            failBio (BioError.Format, "INVALID_AUX_ARRAY",
                     "expected comma after B:" ^ Char.toString subType, SOME lineNo, NONE)
          else
            splitChar (#",", String.extract (valStr, 2, NONE))
      in
        case subType of
          #"c" =>
            BioSam.ArrI8 (Vector.fromList (List.map (fn x => parseIntRange (x, ~128, 127, "B:c", SOME lineNo)) parts))
        | #"C" =>
            BioSam.ArrU8 (Word8Vector.fromList (List.map (fn x => Word8.fromInt (parseIntRange (x, 0, 255, "B:C", SOME lineNo))) parts))
        | #"s" =>
            BioSam.ArrI16 (Vector.fromList (List.map (fn x => parseIntRange (x, ~32768, 32767, "B:s", SOME lineNo)) parts))
        | #"S" =>
            BioSam.ArrU16 (Vector.fromList (List.map (fn x => parseIntRange (x, 0, 65535, "B:S", SOME lineNo)) parts))
        | #"i" =>
            BioSam.ArrI32 (Vector.fromList (List.map (fn x =>
              let val v = parseSignedInf (x, "B:i", SOME lineNo) in
                if IntInf.< (v, int32MinInf) orelse IntInf.> (v, int32MaxInf) then
                  failBio (BioError.Format, "AUX_INT_OUT_OF_RANGE",
                           "B:i element outside 32-bit signed range: " ^ x, SOME lineNo, NONE)
                else Int32.fromLarge v
              end) parts))
        | #"I" =>
            BioSam.ArrU32 (Vector.fromList (List.map (fn x =>
              let val v = parseSignedInf (x, "B:I", SOME lineNo) in
                if IntInf.< (v, IntInf.fromInt 0) orelse IntInf.> (v, uint32MaxInf) then
                  failBio (BioError.Format, "AUX_INT_OUT_OF_RANGE",
                           "B:I element outside 32-bit unsigned range: " ^ x, SOME lineNo, NONE)
                else Word32.fromLargeInt v
              end) parts))
        | #"f" =>
            BioSam.ArrF32 (Vector.fromList (List.map (fn x => parsePafReal (x, "B:f", SOME lineNo)) parts))
        | _ =>
            failBio (BioError.Format, "INVALID_AUX_ARRAY_TYPE",
                     "unsupported B: array subtype '" ^ Char.toString subType ^ "'", SOME lineNo, NONE)
      end

  fun parseAuxField (field : string, mode : BioError.parse_mode, lineNo : int) : BioSam.aux_tag =
    let
      val n = String.size field
    in
      if n < 5 orelse String.sub (field, 2) <> #":" orelse String.sub (field, 4) <> #":" then
        failBio (BioError.Format, "INVALID_PAF_AUX_TAG",
                 "expected TAG:TYPE:VALUE in PAF auxiliary field '" ^ field ^ "'", SOME lineNo, NONE)
      else
        let
          val tag = String.substring (field, 0, 2)
          val () =
            if mode = BioError.Strict andalso not (isValidTagName tag) then
              failBio (BioError.Format, "INVALID_PAF_AUX_NAME",
                       "invalid PAF auxiliary tag name '" ^ tag ^ "'", SOME lineNo, NONE)
            else ()
          val ty = String.sub (field, 3)
          val valStr = String.extract (field, 5, NONE)
          val value =
            case ty of
              #"A" =>
                if String.size valStr <> 1 then
                  failBio (BioError.Format, "INVALID_AUX_CHAR",
                           "PAF A: tag must have length 1, got '" ^ valStr ^ "'", SOME lineNo, NONE)
                else
                  let
                    val ch = String.sub (valStr, 0)
                    val ord = Char.ord ch
                  in
                    if ord < 33 orelse ord > 126 then
                      failBio (BioError.Format, "INVALID_AUX_CHAR",
                               "PAF A: tag char out of printable ASCII range", SOME lineNo, NONE)
                    else BioSam.AuxChar ch
                  end
            | #"i" =>
                let val v = parseSignedInf (valStr, tag ^ ":i", SOME lineNo) in
                  if mode = BioError.Strict andalso
                     (IntInf.< (v, int32MinInf) orelse IntInf.> (v, uint32MaxInf)) then
                    failBio (BioError.Format, "AUX_INT_OUT_OF_RANGE",
                             "PAF i: tag value " ^ valStr ^ " outside [-2^31, 2^32-1]",
                             SOME lineNo, NONE)
                  else
                    BioSam.AuxInt (Int64.fromLarge v
                                   handle Overflow =>
                                     failBio (BioError.Format, "AUX_INT_OVERFLOW",
                                              "PAF i: tag overflows Int64", SOME lineNo, NONE))
                end
            | #"f" => BioSam.AuxFloat (parsePafReal (valStr, tag ^ ":f", SOME lineNo))
            | #"Z" =>
                if mode = BioError.Strict
                   andalso CharVector.exists (fn c => let val code = Char.ord c in code < 32 orelse code > 126 end) valStr then
                  failBio (BioError.Format, "INVALID_AUX_STRING",
                           "PAF Z: tag contains non-printable character", SOME lineNo, NONE)
                else BioSam.AuxString valStr
            | #"H" =>
                (case Hex.decode valStr of
                   SOME bv => BioSam.AuxHex bv
                 | NONE =>
                     failBio (BioError.Format, "INVALID_AUX_HEX",
                              "malformed hexadecimal string in " ^ tag ^ ":H tag", SOME lineNo, NONE))
            | #"B" => BioSam.AuxArray (parseAuxArray (valStr, lineNo))
            | _ =>
                failBio (BioError.Format, "INVALID_PAF_AUX_TYPE",
                         "unsupported PAF auxiliary tag type '" ^ Char.toString ty ^ "'",
                         SOME lineNo, NONE)
        in
          (tag, value)
        end
    end

  fun pushAuxTag (cb : CharBuf.t, (tag, value) : BioSam.aux_tag) : unit =
    let
      fun pushVec (prefix : string, v : 'a vector, fmt : 'a -> string) : unit =
        let
          val n = Vector.length v
          fun go i =
            if i >= n then ()
            else
              (CharBuf.pushChar (cb, #",");
               CharBuf.pushString (cb, fmt (Vector.sub (v, i)));
               go (i + 1))
        in
          CharBuf.pushString (cb, prefix);
          go 0
        end
    in
      CharBuf.pushString (cb, tag);
      CharBuf.pushChar (cb, #":");
      case value of
        BioSam.AuxChar ch =>
          (CharBuf.pushString (cb, "A:");
           CharBuf.pushChar (cb, ch))
      | BioSam.AuxInt n =>
          (CharBuf.pushString (cb, "i:");
           CharBuf.pushString (cb, fmtInt64 n))
      | BioSam.AuxFloat x =>
          (CharBuf.pushString (cb, "f:");
           CharBuf.pushString (cb, fmtReal x))
      | BioSam.AuxString s =>
          (CharBuf.pushString (cb, "Z:");
           CharBuf.pushString (cb, s))
      | BioSam.AuxHex bv =>
          (CharBuf.pushString (cb, "H:");
           CharBuf.pushString (cb, Hex.encodeUpper bv))
      | BioSam.AuxArray arr =>
          (CharBuf.pushString (cb, "B:");
           case arr of
             BioSam.ArrI8 v => pushVec ("c", v, fmtInt)
           | BioSam.ArrU8 v =>
               let
                 val n = Word8Vector.length v
                 fun go i =
                   if i >= n then ()
                   else
                     (CharBuf.pushChar (cb, #",");
                      CharBuf.pushString (cb, fmtInt (Word8.toInt (Word8Vector.sub (v, i))));
                      go (i + 1))
               in
                 CharBuf.pushChar (cb, #"C");
                 go 0
               end
           | BioSam.ArrI16 v => pushVec ("s", v, fmtInt)
           | BioSam.ArrU16 v => pushVec ("S", v, fmtInt)
           | BioSam.ArrI32 v => pushVec ("i", v, fmtInt32)
           | BioSam.ArrU32 v => pushVec ("I", v, fmtWord32)
           | BioSam.ArrF32 v => pushVec ("f", v, fmtReal))
    end

  (* ---- Record Parsing & Formatting ---- *)

  fun parseStrandField (s : string, mode : BioError.parse_mode, lineNo : int) : BioCoord.strand =
    case (mode, s) of
      (_, "+") => BioCoord.Plus
    | (_, "-") => BioCoord.Minus
    | (BioError.Lenient, ".") => BioCoord.Unstranded
    | _ =>
        failBio (BioError.Format, "INVALID_PAF_STRAND",
                 "PAF strand must be '+' or '-', got '" ^ s ^ "'", SOME lineNo, NONE)

  fun hasWhitespace (s : string) : bool =
    CharVector.exists Ascii.isSpace s

  fun parseLine (cfg : read_config, line : string, lineNo : int) : record =
    let
      val lim = #limits cfg
      val mode = #mode cfg
      val () =
        case #maxRecordBytes lim of
          NONE => ()
        | SOME cap =>
            if IntInf.> (IntInf.fromInt (String.size line), cap) then
              failBio (BioError.LimitExceeded, "RECORD_LIMIT_EXCEEDED",
                       "PAF record line exceeds maxRecordBytes", SOME lineNo, NONE)
            else ()
      val fields = splitChar (#"\t", line)
    in
      case fields of
        qname :: qlenStr :: qstartStr :: qendStr :: strandStr ::
        tname :: tlenStr :: tstartStr :: tendStr :: matchesStr :: blenStr :: mapqStr :: auxFields =>
          let
            val () =
              if qname = "" then
                failBio (BioError.Format, "EMPTY_PAF_QNAME",
                         "PAF query name must not be empty", SOME lineNo, NONE)
              else if mode = BioError.Strict andalso hasWhitespace qname then
                failBio (BioError.Format, "INVALID_PAF_QNAME",
                         "PAF query name contains whitespace: '" ^ qname ^ "'", SOME lineNo, NONE)
              else ()
            val () =
              if tname = "" then
                failBio (BioError.Format, "EMPTY_PAF_TNAME",
                         "PAF target name must not be empty", SOME lineNo, NONE)
              else if mode = BioError.Strict andalso hasWhitespace tname then
                failBio (BioError.Format, "INVALID_PAF_TNAME",
                         "PAF target name contains whitespace: '" ^ tname ^ "'", SOME lineNo, NONE)
              else ()
            val qlen = parseNonNegInt64 (qlenStr, "queryLength", SOME lineNo)
            val qstart = parseNonNegInt64 (qstartStr, "queryStart", SOME lineNo)
            val qend = parseNonNegInt64 (qendStr, "queryEnd", SOME lineNo)
            val () =
              if mode = BioError.Strict andalso Int64.> (qend, qlen) then
                failBio (BioError.Coordinate, "PAF_QUERY_OUT_OF_BOUNDS",
                         "queryEnd (" ^ fmtInt64 qend ^ ") > queryLength (" ^ fmtInt64 qlen ^ ")",
                         SOME lineNo, NONE)
              else ()
            val querySpan = BioCoord.fromZeroHalfOpen {start = qstart, stop = qend}
            val strand = parseStrandField (strandStr, mode, lineNo)
            val tlen = parseNonNegInt64 (tlenStr, "targetLength", SOME lineNo)
            val tstart = parseNonNegInt64 (tstartStr, "targetStart", SOME lineNo)
            val tend = parseNonNegInt64 (tendStr, "targetEnd", SOME lineNo)
            val () =
              if mode = BioError.Strict andalso Int64.> (tend, tlen) then
                failBio (BioError.Coordinate, "PAF_TARGET_OUT_OF_BOUNDS",
                         "targetEnd (" ^ fmtInt64 tend ^ ") > targetLength (" ^ fmtInt64 tlen ^ ")",
                         SOME lineNo, NONE)
              else ()
            val targetSpan = BioCoord.fromZeroHalfOpen {start = tstart, stop = tend}
            val residueMatches = parseNonNegInt64 (matchesStr, "residueMatches", SOME lineNo)
            val alignBlockLen = parseNonNegInt64 (blenStr, "alignBlockLen", SOME lineNo)
            val () =
              if mode = BioError.Strict andalso Int64.> (residueMatches, alignBlockLen) then
                failBio (BioError.Format, "PAF_MATCHES_EXCEED_BLOCK",
                         "residueMatches (" ^ fmtInt64 residueMatches ^
                         ") > alignBlockLen (" ^ fmtInt64 alignBlockLen ^ ")",
                         SOME lineNo, NONE)
              else ()
            val mapq = parseIntRange (mapqStr, 0, 255, "mapq", SOME lineNo)
            fun parseAuxList ([], _, acc) = List.rev acc
              | parseAuxList (f :: fs, cnt, acc) =
                  let
                    val nextCnt = cnt + 1
                    val () =
                      case #maxAuxTags lim of
                        NONE => ()
                      | SOME cap =>
                          if nextCnt > cap then
                            failBio (BioError.LimitExceeded, "AUX_TAG_LIMIT_EXCEEDED",
                                     "PAF auxiliary tag count exceeds maxAuxTags (" ^ fmtInt cap ^ ")",
                                     SOME lineNo, NONE)
                          else ()
                  in
                    parseAuxList (fs, nextCnt, parseAuxField (f, mode, lineNo) :: acc)
                  end
            val tags = parseAuxList (auxFields, 0, [])
          in
            {queryName = qname,
             queryLength = qlen,
             querySpan = querySpan,
             strand = strand,
             targetName = tname,
             targetLength = tlen,
             targetSpan = targetSpan,
             residueMatches = residueMatches,
             alignBlockLen = alignBlockLen,
             mapq = mapq,
             tags = tags}
          end
      | _ =>
          failBio (BioError.Format, "INVALID_PAF_COLUMNS",
                   "expected at least 12 tab-separated PAF columns",
                   SOME lineNo, NONE)
    end
    handle exn => attachLine lineNo exn

  fun pushRecord (cb : CharBuf.t, item : record) : unit =
    let
      val qs = BioCoord.toZeroHalfOpen (#querySpan item)
      val ts = BioCoord.toZeroHalfOpen (#targetSpan item)
    in
      CharBuf.pushString (cb, #queryName item);
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushString (cb, fmtInt64 (#queryLength item));
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushString (cb, fmtInt64 (#start qs));
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushString (cb, fmtInt64 (#stop qs));
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushChar (cb, BioCoord.strandToChar (#strand item));
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushString (cb, #targetName item);
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushString (cb, fmtInt64 (#targetLength item));
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushString (cb, fmtInt64 (#start ts));
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushString (cb, fmtInt64 (#stop ts));
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushString (cb, fmtInt64 (#residueMatches item));
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushString (cb, fmtInt64 (#alignBlockLen item));
      CharBuf.pushChar (cb, #"\t");
      CharBuf.pushString (cb, fmtInt (#mapq item));
      List.app (fn tag => (CharBuf.pushChar (cb, #"\t"); pushAuxTag (cb, tag))) (#tags item);
      CharBuf.pushChar (cb, #"\n")
    end

  fun parse (cfg : read_config) (text : string) : record list =
    let
      val () = BioLimits.validate (#limits cfg)
      val lines = splitLinesBounded (#limits cfg, text)
      val mode = #mode cfg
      fun go ([], acc) = List.rev acc
        | go ((ln, line) :: rest, acc) =
            if line = "" then
              case mode of
                BioError.Lenient => go (rest, acc)
              | BioError.Strict =>
                  failBio (BioError.Format, "EMPTY_PAF_LINE",
                           "unexpected empty line in PAF input", SOME ln, NONE)
            else if String.sub (line, 0) = #"#" andalso mode = BioError.Lenient then
              go (rest, acc)
            else
              go (rest, parseLine (cfg, line, ln) :: acc)
    in
      go (lines, [])
    end
    handle exn => wrapExn exn

  fun format (recs : record list) : string =
    let
      val cb = CharBuf.new 256
      val () = List.app (fn item => pushRecord (cb, item)) recs
    in
      CharBuf.toString cb
    end

  (* ---- Streaming Reader & Writer ---- *)

  fun openReader (cfg : read_config) (src : ByteSource.source) : reader =
    let
      val () = BioLimits.validate (#limits cfg)
      val auto =
        BioBgzf.openAutoReader (#limits cfg) src
        handle exn => wrapExn exn
    in
      {cfg = cfg,
       auto = auto,
       lineNo = ref 0,
       eof = ref false,
       closed = ref false}
    end

  fun nextRecord (r : reader) : record option =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "PAF reader is closed", NONE, NONE)
    else if !(#eof r) then
      NONE
    else
      let
        val cfg = #cfg r
        val mode = #mode cfg
        fun loop () : record option =
          case (BioBgzf.autoReadLine (#auto r)
                handle exn => attachLine (!(#lineNo r) + 1) exn) of
            NONE => (#eof r := true; NONE)
          | SOME line =>
              let
                val ln = !(#lineNo r) + 1
                val () = #lineNo r := ln
              in
                if line = "" then
                  case mode of
                    BioError.Lenient => loop ()
                  | BioError.Strict =>
                      failBio (BioError.Format, "EMPTY_PAF_LINE",
                               "unexpected empty line in PAF input", SOME ln, NONE)
                else if String.sub (line, 0) = #"#" andalso mode = BioError.Lenient then
                  loop ()
                else
                  SOME (parseLine (cfg, line, ln))
              end
      in
        loop ()
      end

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       BioBgzf.autoClose (#auto r)
       handle exn => wrapExn exn)

  fun openWriter (sink : ByteSink.sink) : writer =
    {sink = sink, closed = ref false}

  fun writeRecord (w : writer, item : record) : unit =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "PAF writer is closed", NONE, NONE)
    else
      let
        val cb = CharBuf.new 128
        val () = pushRecord (cb, item)
      in
        ByteSink.writeString (#sink w, CharBuf.toString cb)
        handle exn => wrapExn exn
      end

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      (#closed w := true;
       (ByteSink.flush (#sink w);
        ByteSink.close (#sink w))
       handle exn => wrapExn exn)

  (* ---- cs String Parser & Formatter ---- *)

  fun parseCs (s : string) : cs_op list =
    let
      val n = String.size s
      fun scanAlphaSpan (i : int) : int =
        if i < n andalso Ascii.isAlpha (String.sub (s, i)) then scanAlphaSpan (i + 1)
        else i
      fun scanDigits (i : int, acc : IntInf.int) : int * int =
        if i < n andalso Ascii.isDigit (String.sub (s, i)) then
          let
            val d = Char.ord (String.sub (s, i)) - Char.ord #"0"
            val next = IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt d)
            val () =
              if IntInf.> (next, hostMaxIntInf) then
                failBio (BioError.LimitExceeded, "CS_INT_OVERFLOW",
                         "integer in cs string overflows host Int.int", NONE, NONE)
              else ()
          in
            scanDigits (i + 1, next)
          end
        else
          (IntInf.toInt acc, i)
      fun parseAt (i : int, acc : cs_op list) : cs_op list =
        if i >= n then List.rev acc
        else
          let
            val opCh = String.sub (s, i)
          in
            case opCh of
              #":" =>
                if i + 1 >= n orelse not (Ascii.isDigit (String.sub (s, i + 1))) then
                  failBio (BioError.Format, "INVALID_CS_MATCH_LEN",
                           "expected positive integer after ':' in cs string '" ^ s ^ "'",
                           NONE, NONE)
                else
                  let
                    val (len, nextI) = scanDigits (i + 1, IntInf.fromInt 0)
                    val () =
                      if len <= 0 then
                        failBio (BioError.Format, "NON_POSITIVE_CS_MATCH_LEN",
                                 "':' match length in cs string must be positive, got " ^ fmtInt len,
                                 NONE, NONE)
                      else ()
                  in
                    parseAt (nextI, CsMatchLen len :: acc)
                  end
            | #"=" =>
                let
                  val nextI = scanAlphaSpan (i + 1)
                in
                  if nextI = i + 1 then
                    failBio (BioError.Format, "EMPTY_CS_MATCH_SEQ",
                             "expected sequence bases after '=' in cs string '" ^ s ^ "'",
                             NONE, NONE)
                  else
                    parseAt (nextI, CsMatchSeq (String.substring (s, i + 1, nextI - (i + 1))) :: acc)
                end
            | #"*" =>
                if i + 2 >= n then
                  failBio (BioError.Format, "TRUNCATED_CS_SUB",
                           "truncated '*' substitution in cs string '" ^ s ^ "'",
                           NONE, NONE)
                else
                  let
                    val r = String.sub (s, i + 1)
                    val a = String.sub (s, i + 2)
                  in
                    if not (Ascii.isAlpha r andalso Ascii.isAlpha a) then
                      failBio (BioError.Format, "INVALID_CS_SUB",
                               "invalid characters in '*' substitution in cs string '" ^ s ^ "'",
                               NONE, NONE)
                    else
                      parseAt (i + 3, CsSub (r, a) :: acc)
                  end
            | #"+" =>
                let
                  val nextI = scanAlphaSpan (i + 1)
                in
                  if nextI = i + 1 then
                    failBio (BioError.Format, "EMPTY_CS_INS",
                             "expected inserted bases after '+' in cs string '" ^ s ^ "'",
                             NONE, NONE)
                  else
                    parseAt (nextI, CsIns (String.substring (s, i + 1, nextI - (i + 1))) :: acc)
                end
            | #"-" =>
                let
                  val nextI = scanAlphaSpan (i + 1)
                in
                  if nextI = i + 1 then
                    failBio (BioError.Format, "EMPTY_CS_DEL",
                             "expected deleted bases after '-' in cs string '" ^ s ^ "'",
                             NONE, NONE)
                  else
                    parseAt (nextI, CsDel (String.substring (s, i + 1, nextI - (i + 1))) :: acc)
                end
            | #"~" =>
                if i + 2 >= n then
                  failBio (BioError.Format, "TRUNCATED_CS_INTRON",
                           "truncated '~' intron in cs string '" ^ s ^ "'",
                           NONE, NONE)
                else
                  let
                    val d0 = String.sub (s, i + 1)
                    val d1 = String.sub (s, i + 2)
                    val () =
                      if not (Ascii.isAlpha d0 andalso Ascii.isAlpha d1) then
                        failBio (BioError.Format, "INVALID_CS_INTRON_DONOR",
                                 "expected 2-bp splice donor after '~' in cs string '" ^ s ^ "'",
                                 NONE, NONE)
                      else ()
                    val donor = String.substring (s, i + 1, 2)
                    val () =
                      if i + 3 >= n orelse not (Ascii.isDigit (String.sub (s, i + 3))) then
                        failBio (BioError.Format, "INVALID_CS_INTRON_LEN",
                                 "expected intron length after donor in '~' op of cs string '" ^ s ^ "'",
                                 NONE, NONE)
                      else ()
                    val (intronLen, accStart) = scanDigits (i + 3, IntInf.fromInt 0)
                    val () =
                      if intronLen <= 0 then
                        failBio (BioError.Format, "NON_POSITIVE_CS_INTRON_LEN",
                                 "'~' intron length in cs string must be positive, got " ^ fmtInt intronLen,
                                 NONE, NONE)
                      else ()
                    val () =
                      if accStart + 1 >= n then
                        failBio (BioError.Format, "TRUNCATED_CS_INTRON_ACCEPTOR",
                                 "expected 2-bp splice acceptor in '~' op of cs string '" ^ s ^ "'",
                                 NONE, NONE)
                      else ()
                    val a0 = String.sub (s, accStart)
                    val a1 = String.sub (s, accStart + 1)
                    val () =
                      if not (Ascii.isAlpha a0 andalso Ascii.isAlpha a1) then
                        failBio (BioError.Format, "INVALID_CS_INTRON_ACCEPTOR",
                                 "invalid 2-bp splice acceptor in '~' op of cs string '" ^ s ^ "'",
                                 NONE, NONE)
                      else ()
                    val acceptor = String.substring (s, accStart, 2)
                  in
                    parseAt (accStart + 2,
                             CsIntron {donor = donor, length = intronLen, acceptor = acceptor} :: acc)
                  end
            | _ =>
                failBio (BioError.Format, "INVALID_CS_OP",
                         "unexpected operator '" ^ Char.toString opCh ^ "' in cs string '" ^ s ^ "'",
                         NONE, NONE)
          end
    in
      parseAt (0, [])
    end

  fun formatCs (ops : cs_op list) : string =
    let
      val cb = CharBuf.new 64
      fun emit opVal =
        case opVal of
          CsMatchLen n =>
            (CharBuf.pushChar (cb, #":");
             CharBuf.pushString (cb, fmtInt n))
        | CsMatchSeq s =>
            (CharBuf.pushChar (cb, #"=");
             CharBuf.pushString (cb, s))
        | CsSub (r, a) =>
            (CharBuf.pushChar (cb, #"*");
             CharBuf.pushChar (cb, r);
             CharBuf.pushChar (cb, a))
        | CsIns s =>
            (CharBuf.pushChar (cb, #"+");
             CharBuf.pushString (cb, s))
        | CsDel s =>
            (CharBuf.pushChar (cb, #"-");
             CharBuf.pushString (cb, s))
        | CsIntron {donor, length, acceptor} =>
            (CharBuf.pushChar (cb, #"~");
             CharBuf.pushString (cb, donor);
             CharBuf.pushString (cb, fmtInt length);
             CharBuf.pushString (cb, acceptor))
      val () = List.app emit ops
    in
      CharBuf.toString cb
    end

  (* ---- CIGAR, Region & Identity Helpers ---- *)

  fun cigarOf (item : record) : BioSam.cigar_op list option =
    let
      fun findTag [] = NONE
        | findTag ((k, v) :: rest) =
            if k = "cg" then SOME v else findTag rest
    in
      case findTag (#tags item) of
        NONE => NONE
      | SOME (BioSam.AuxString s) => SOME (BioSam.parseCigar s)
      | SOME _ =>
          failBio (BioError.Format, "INVALID_PAF_CG_TAG",
                   "PAF 'cg' tag must have string type 'Z'", NONE, NONE)
    end

  fun targetRegion (item : record) : BioCoord.region =
    BioCoord.makeRegion {
      chrom = #targetName item,
      span = #targetSpan item,
      strand = #strand item
    }

  fun queryRegion (item : record) : BioCoord.region =
    BioCoord.makeRegion {
      chrom = #queryName item,
      span = #querySpan item,
      strand = BioCoord.Plus
    }

  fun blastIdentity (item : record) : real =
    if #alignBlockLen item = zero64 then 0.0
    else
      Real.fromLargeInt (Int64.toLarge (#residueMatches item)) /
      Real.fromLargeInt (Int64.toLarge (#alignBlockLen item))
end
