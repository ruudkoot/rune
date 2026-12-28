(* Pure-SML Graphical Fragment Assembly (GFA 1.0, GFA 1.1 pangenome walks,
   and GFA 2.0) reader, writer, validator, and path-sequence reconstructor. *)

(* Implements: BIO_GFA *)
structure BioGfa :> BIO_GFA =
struct
  datatype version =
      Gfa1_0
    | Gfa1_1
    | Gfa2_0

  datatype orient =
      Fwd
    | Rev

  type oriented_seg = string * orient

  type segment = {
    name : string,
    length : Int64.int option,
    seq : BioSeq.seq option,
    tags : BioSam.aux_tag list
  }

  type link = {
    fromSeg : string,
    fromOrient : orient,
    toSeg : string,
    toOrient : orient,
    overlap : BioSam.cigar_op list,
    tags : BioSam.aux_tag list
  }

  type containment = {
    container : string,
    containerOrient : orient,
    contained : string,
    containedOrient : orient,
    pos : Int64.int,
    overlap : BioSam.cigar_op list,
    tags : BioSam.aux_tag list
  }

  type path = {
    name : string,
    segments : oriented_seg list,
    overlaps : BioSam.cigar_op list list
  }

  type walk = {
    sampleId : string,
    hapIndex : int,
    seqId : string,
    seqStart : Int64.int option,
    seqEnd : Int64.int option,
    steps : oriented_seg list
  }

  type gfa2_edge = {
    id : string option,
    sid1 : oriented_seg,
    sid2 : oriented_seg,
    beg1 : Int64.int,
    end1 : Int64.int,
    beg2 : Int64.int,
    end2 : Int64.int,
    alignment : string,
    tags : BioSam.aux_tag list
  }

  type gfa2_gap = {
    id : string option,
    sid1 : oriented_seg,
    sid2 : oriented_seg,
    distance : Int64.int,
    variance : Int64.int option,
    tags : BioSam.aux_tag list
  }

  type graph = {
    version : version,
    headerTags : BioSam.aux_tag list,
    segments : segment vector,
    links : link vector,
    containments : containment vector,
    paths : path vector,
    walks : walk vector,
    edges2 : gfa2_edge vector,
    gaps2 : gfa2_gap vector,
    comments : string list
  }

  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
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

  val hostMaxInt64 : Int64.int =
    case Int.maxInt of
      SOME m => Int64.fromInt m
    | NONE => Int64.fromInt Word8Vector.maxLen

  val vecMaxLen64 : Int64.int = Int64.fromInt Word8Vector.maxLen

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
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", SOME lineNo, NONE)
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED", "line exceeds maxLineBytes", SOME lineNo, NONE)
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, SOME lineNo, NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access while parsing GFA", SOME lineNo, NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow while processing GFA", SOME lineNo, NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds vector size limit", SOME lineNo, NONE)
    | _ => raise exn

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", NONE, NONE)
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED", "line exceeds maxLineBytes", NONE, NONE)
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, NONE, NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access in GFA", NONE, NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in GFA", NONE, NONE)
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

  fun parseNonNegInt (s : string, field : string, lineOpt : int option) : int =
    let
      val v = parseSignedInf (s, field, lineOpt)
      val () =
        if IntInf.< (v, IntInf.fromInt 0) then
          failBio (BioError.Format, "NEGATIVE_INTEGER",
                   field ^ " must be non-negative, got " ^ IntInf.toString v, lineOpt, NONE)
        else if IntInf.> (v, hostMaxIntInf) then
          failBio (BioError.LimitExceeded, "INT_OVERFLOW",
                   field ^ " overflows host Int.int", lineOpt, NONE)
        else ()
    in
      IntInf.toInt v
    end

  fun parseInt64 (s : string, field : string, lineOpt : int option) : Int64.int =
    let
      val v = parseSignedInf (s, field, lineOpt)
    in
      Int64.fromLarge v
      handle Overflow =>
        failBio (BioError.Coordinate, "INT64_OVERFLOW",
                 field ^ " overflows 64-bit signed integer: '" ^ s ^ "'", lineOpt, NONE)
    end

  fun parseNonNegInt64 (s : string, field : string, lineOpt : int option) : Int64.int =
    let
      val v = parseInt64 (s, field, lineOpt)
      val () =
        if Int64.< (v, zero64) then
          failBio (BioError.Coordinate, "NEGATIVE_COORD",
                   field ^ " must be non-negative, got " ^ fmtInt64 v, lineOpt, NONE)
        else ()
    in
      v
    end

  fun parseGfa2Pos (s : string, field : string, lineOpt : int option) : Int64.int =
    let
      val n = String.size s
      val trimmed =
        if n > 1 andalso String.sub (s, n - 1) = #"$" then
          String.substring (s, 0, n - 1)
        else s
    in
      parseNonNegInt64 (trimmed, field, lineOpt)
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

  fun parseGfaReal (s : string, field : string, lineOpt : int option) : real =
    if String.size s = 0 then
      failBio (BioError.Format, "EMPTY_FLOAT", "empty float for " ^ field, lineOpt, NONE)
    else
      case parseStrictRealOpt s of
        SOME r => r
      | NONE =>
          failBio (BioError.Format, "INVALID_FLOAT",
                   "invalid or non-finite float for " ^ field ^ ": '" ^ s ^ "'", lineOpt, NONE)

  (* ---- String Splitting ---- *)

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

  fun looksLikeAuxTag (field : string) : bool =
    String.size field >= 5 andalso
    String.sub (field, 2) = #":" andalso
    String.sub (field, 4) = #":" andalso
    isValidTagName (String.substring (field, 0, 2))

  fun isAllDigits (s : string) : bool =
    let
      val n = String.size s
      fun go i = if i >= n then true else Ascii.isDigit (String.sub (s, i)) andalso go (i + 1)
    in
      n > 0 andalso go 0
    end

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
            BioSam.ArrF32 (Vector.fromList (List.map (fn x => parseGfaReal (x, "B:f", SOME lineNo)) parts))
        | _ =>
            failBio (BioError.Format, "INVALID_AUX_ARRAY_TYPE",
                     "unsupported B: array subtype '" ^ Char.toString subType ^ "'", SOME lineNo, NONE)
      end

  fun parseAuxField (field : string, mode : BioError.parse_mode, lineNo : int) : BioSam.aux_tag =
    let
      val n = String.size field
    in
      if n < 5 orelse String.sub (field, 2) <> #":" orelse String.sub (field, 4) <> #":" then
        failBio (BioError.Format, "INVALID_GFA_AUX_TAG",
                 "expected TAG:TYPE:VALUE in GFA auxiliary field '" ^ field ^ "'", SOME lineNo, NONE)
      else
        let
          val tag = String.substring (field, 0, 2)
          val () =
            if mode = BioError.Strict andalso not (isValidTagName tag) then
              failBio (BioError.Format, "INVALID_GFA_AUX_NAME",
                       "invalid GFA auxiliary tag name '" ^ tag ^ "'", SOME lineNo, NONE)
            else ()
          val ty = String.sub (field, 3)
          val valStr = String.extract (field, 5, NONE)
          val value =
            case ty of
              #"A" =>
                if String.size valStr <> 1 then
                  failBio (BioError.Format, "INVALID_AUX_CHAR",
                           "GFA A: tag must have length 1, got '" ^ valStr ^ "'", SOME lineNo, NONE)
                else
                  let
                    val ch = String.sub (valStr, 0)
                    val ord = Char.ord ch
                  in
                    if ord < 33 orelse ord > 126 then
                      failBio (BioError.Format, "INVALID_AUX_CHAR",
                               "GFA A: tag char out of printable ASCII range", SOME lineNo, NONE)
                    else BioSam.AuxChar ch
                  end
            | #"i" =>
                let val v = parseSignedInf (valStr, tag ^ ":i", SOME lineNo) in
                  if mode = BioError.Strict andalso
                     (IntInf.< (v, int32MinInf) orelse IntInf.> (v, uint32MaxInf)) then
                    failBio (BioError.Format, "AUX_INT_OUT_OF_RANGE",
                             "GFA i: tag value " ^ valStr ^ " outside [-2^31, 2^32-1]",
                             SOME lineNo, NONE)
                  else
                    BioSam.AuxInt (Int64.fromLarge v
                                   handle Overflow =>
                                     failBio (BioError.Format, "AUX_INT_OVERFLOW",
                                              "GFA i: tag overflows Int64", SOME lineNo, NONE))
                end
            | #"f" => BioSam.AuxFloat (parseGfaReal (valStr, tag ^ ":f", SOME lineNo))
            | #"Z" =>
                if mode = BioError.Strict
                   andalso CharVector.exists (fn c => let val code = Char.ord c in code < 32 orelse code > 126 end) valStr then
                  failBio (BioError.Format, "INVALID_AUX_STRING",
                           "GFA Z: tag contains non-printable character", SOME lineNo, NONE)
                else BioSam.AuxString valStr
            | #"H" =>
                (case Hex.decode valStr of
                   SOME bv => BioSam.AuxHex bv
                 | NONE =>
                     failBio (BioError.Format, "INVALID_AUX_HEX",
                              "malformed hexadecimal string in " ^ tag ^ ":H tag", SOME lineNo, NONE))
            | #"B" => BioSam.AuxArray (parseAuxArray (valStr, lineNo))
            | _ =>
                failBio (BioError.Format, "INVALID_GFA_AUX_TYPE",
                         "unsupported GFA auxiliary tag type '" ^ Char.toString ty ^ "'",
                         SOME lineNo, NONE)
        in
          (tag, value)
        end
    end

  fun parseAuxTags (lim : BioLimits.limits, mode : BioError.parse_mode,
                    fields : string list, lineNo : int) : BioSam.aux_tag list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (f :: fs, cnt, acc) =
            let
              val nextCnt = cnt + 1
              val () =
                case #maxAuxTags lim of
                  NONE => ()
                | SOME cap =>
                    if nextCnt > cap then
                      failBio (BioError.LimitExceeded, "AUX_TAG_LIMIT_EXCEEDED",
                               "GFA auxiliary tag count exceeds maxAuxTags (" ^ fmtInt cap ^ ")",
                               SOME lineNo, NONE)
                    else ()
            in
              go (fs, nextCnt, parseAuxField (f, mode, lineNo) :: acc)
            end
    in
      go (fields, 0, [])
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

  (* ---- Orientation & Overlap Helpers ---- *)

  fun orientToChar (ornt : orient) : char =
    case ornt of Fwd => #"+" | Rev => #"-"

  fun flipOrient (ornt : orient) : orient =
    case ornt of Fwd => Rev | Rev => Fwd

  fun parseOrient (s : string, lineOpt : int option) : orient =
    case s of
      "+" => Fwd
    | "-" => Rev
    | _ =>
        failBio (BioError.Format, "INVALID_GFA_ORIENT",
                 "expected '+' or '-' orientation, got '" ^ s ^ "'", lineOpt, NONE)

  fun parseOrientedSeg (s : string, lineOpt : int option) : oriented_seg =
    let
      val n = String.size s
    in
      if n < 2 then
        failBio (BioError.Format, "INVALID_ORIENTED_SEG",
                 "expected '<seg><+|->', got '" ^ s ^ "'", lineOpt, NONE)
      else
        let
          val name = String.substring (s, 0, n - 1)
          val orientCh = String.sub (s, n - 1)
        in
          case orientCh of
            #"+" => (name, Fwd)
          | #"-" => (name, Rev)
          | _ =>
              failBio (BioError.Format, "INVALID_ORIENTED_SEG",
                       "expected trailing '+' or '-' in '" ^ s ^ "'", lineOpt, NONE)
        end
    end

  fun parseOverlapCigar (s : string, lineOpt : int option) : BioSam.cigar_op list =
    if s = "*" orelse s = "0M" then []
    else
      BioSam.parseCigar s
      handle exn =>
        case lineOpt of
          SOME ln => attachLine ln exn
        | NONE => wrapExn exn

  fun parseWalkSteps (s : string, lineOpt : int option) : oriented_seg list =
    if s = "*" then []
    else
      let
        val n = String.size s
        fun scanName (j : int) : int =
          if j >= n then n
          else
            let val c = String.sub (s, j) in
              if c = #">" orelse c = #"<" then j else scanName (j + 1)
            end
        fun parseAt (i : int, acc : oriented_seg list) : oriented_seg list =
          if i >= n then List.rev acc
          else
            let
              val dirCh = String.sub (s, i)
              val ornt =
                case dirCh of
                  #">" => Fwd
                | #"<" => Rev
                | _ =>
                    failBio (BioError.Format, "INVALID_GFA_WALK_STEP",
                             "GFA1.1 walk step must begin with '>' or '<', got '" ^ s ^ "'",
                             lineOpt, NONE)
              val nextPos = scanName (i + 1)
              val segName = String.substring (s, i + 1, nextPos - (i + 1))
              val () =
                if segName = "" then
                  failBio (BioError.Format, "EMPTY_WALK_SEG",
                           "empty segment name in GFA1.1 walk '" ^ s ^ "'", lineOpt, NONE)
                else if CharVector.exists Ascii.isSpace segName then
                  failBio (BioError.Format, "INVALID_WALK_SEG",
                           "segment name in GFA1.1 walk contains whitespace: '" ^ segName ^ "'", lineOpt, NONE)
                else ()
            in
              parseAt (nextPos, (segName, ornt) :: acc)
            end
      in
        if n = 0 then
          failBio (BioError.Format, "EMPTY_GFA_WALK",
                   "empty walk sequence in GFA1.1 W record", lineOpt, NONE)
        else
          parseAt (0, [])
      end

  (* ---- Parsing ---- *)

  fun parse (cfg : read_config) (text : string) : graph =
    let
      val lim = #limits cfg
      val mode = #mode cfg
      val () = BioLimits.validate lim
      val lines = splitLinesBounded (lim, text)

      val versionRef = ref Gfa1_0
      val explicitVerRef = ref false
      val headerTagsRev = ref ([] : BioSam.aux_tag list)
      val segsRev = ref ([] : segment list)
      val linksRev = ref ([] : link list)
      val contsRev = ref ([] : containment list)
      val pathsRev = ref ([] : path list)
      val walksRev = ref ([] : walk list)
      val edges2Rev = ref ([] : gfa2_edge list)
      val gaps2Rev = ref ([] : gfa2_gap list)
      val commentsRev = ref ([] : string list)

      fun checkRecordLimit (line : string, lineNo : int) : unit =
        case #maxRecordBytes lim of
          NONE => ()
        | SOME cap =>
            if IntInf.> (IntInf.fromInt (String.size line), cap) then
              failBio (BioError.LimitExceeded, "RECORD_LIMIT_EXCEEDED",
                       "GFA line exceeds maxRecordBytes", SOME lineNo, NONE)
            else ()

      fun checkSeqLimit (seqStr : string, lineNo : int) : unit =
        case #maxSequenceBytes lim of
          NONE => ()
        | SOME cap =>
            if IntInf.> (IntInf.fromInt (String.size seqStr), cap) then
              failBio (BioError.LimitExceeded, "SEQUENCE_LIMIT_EXCEEDED",
                       "GFA segment sequence exceeds maxSequenceBytes", SOME lineNo, NONE)
            else ()

      fun ensureGfa1Compat (recType : string, lineNo : int) : unit =
        if !explicitVerRef andalso !versionRef = Gfa2_0 then
          case mode of
            BioError.Strict =>
              failBio (BioError.Format, "GFA_VERSION_MISMATCH",
                       "GFA1 record '" ^ recType ^ "' is invalid in GFA 2.0", SOME lineNo, NONE)
          | BioError.Lenient => ()
        else ()

      fun ensureGfa2Compat (recType : string, lineNo : int) : unit =
        if !explicitVerRef andalso !versionRef <> Gfa2_0 then
          case mode of
            BioError.Strict =>
              failBio (BioError.Format, "GFA_VERSION_MISMATCH",
                       "GFA2 record '" ^ recType ^ "' is invalid in declared GFA1", SOME lineNo, NONE)
          | BioError.Lenient => versionRef := Gfa2_0
        else
          versionRef := Gfa2_0

      fun parseSegmentSeq (seqStr : string, lineNo : int) : BioSeq.seq option =
        if seqStr = "*" then NONE
        else if seqStr = "" then
          failBio (BioError.Format, "EMPTY_SEGMENT_SEQ",
                   "GFA segment sequence must not be empty (use '*' for missing)", SOME lineNo, NONE)
        else
          let val () = checkSeqLimit (seqStr, lineNo) in
            SOME (BioSeq.fromString BioSeq.Dna seqStr
                  handle exn => attachLine lineNo exn)
          end

      fun extractLnTag (tags : BioSam.aux_tag list, lineNo : int) : Int64.int option * BioSam.aux_tag list =
        let
          fun go ([], lnOpt, acc) = (lnOpt, List.rev acc)
            | go ((t as (k, v)) :: rest, lnOpt, acc) =
                if k = "LN" then
                  case v of
                    BioSam.AuxInt n =>
                      if Int64.< (n, zero64) then
                        failBio (BioError.Format, "NEGATIVE_SEGMENT_LENGTH",
                                 "GFA LN:i tag must be non-negative", SOME lineNo, NONE)
                      else go (rest, SOME n, acc)
                  | _ =>
                      failBio (BioError.Format, "INVALID_LN_TAG",
                               "GFA LN tag must have integer type 'i'", SOME lineNo, NONE)
                else
                  go (rest, lnOpt, t :: acc)
        in
          go (tags, NONE, [])
        end

      fun processLine (lineNo : int, line : string) : unit =
        if line = "" then
          case mode of
            BioError.Lenient => ()
          | BioError.Strict =>
              failBio (BioError.Format, "EMPTY_GFA_LINE",
                       "unexpected empty line in GFA input", SOME lineNo, NONE)
        else if String.sub (line, 0) = #"#" then
          commentsRev := String.extract (line, 1, NONE) :: !commentsRev
        else
          let
            val () = checkRecordLimit (line, lineNo)
            val fields = splitChar (#"\t", line)
          in
            case fields of
              "H" :: tagFields =>
                let
                  val tags = parseAuxTags (lim, mode, tagFields, lineNo)
                  fun scan [] = ()
                    | scan ((t as (k, v)) :: rest) =
                        (if k = "VN" then
                           case v of
                             BioSam.AuxString vs =>
                               let
                                 val parsedVer =
                                   if vs = "1.0" then Gfa1_0
                                   else if vs = "1.1" then Gfa1_1
                                   else if vs = "2.0" then Gfa2_0
                                   else
                                     case mode of
                                       BioError.Strict =>
                                         failBio (BioError.Unsupported, "UNSUPPORTED_GFA_VERSION",
                                                  "unsupported GFA version '" ^ vs ^ "'", SOME lineNo, NONE)
                                     | BioError.Lenient =>
                                         if Ascii.startsWith {prefix = "2.", text = vs} then Gfa2_0
                                         else if Ascii.startsWith {prefix = "1.1", text = vs} then Gfa1_1
                                         else Gfa1_0
                               in
                                 versionRef := parsedVer;
                                 explicitVerRef := true
                               end
                           | _ =>
                               failBio (BioError.Format, "INVALID_VN_TAG",
                                        "GFA H VN tag must have string type 'Z'", SOME lineNo, NONE)
                         else
                           headerTagsRev := t :: !headerTagsRev;
                         scan rest)
                in
                  scan tags
                end
            | "S" :: name :: rest =>
                let
                  val () =
                    if name = "" then
                      failBio (BioError.Format, "EMPTY_SEGMENT_NAME",
                               "GFA segment name must not be empty", SOME lineNo, NONE)
                    else if mode = BioError.Strict andalso (name = "*" orelse CharVector.exists Ascii.isSpace name) then
                      failBio (BioError.Format, "INVALID_SEGMENT_NAME",
                               "invalid GFA segment name '" ^ name ^ "'", SOME lineNo, NONE)
                    else ()
                  val isGfa2Seg =
                    if !explicitVerRef then !versionRef = Gfa2_0
                    else
                      case rest of
                        lenCand :: seqCand :: _ =>
                          isAllDigits lenCand andalso not (looksLikeAuxTag seqCand)
                      | _ => false
                in
                  if isGfa2Seg then
                    case rest of
                      lenStr :: seqStr :: tagFields =>
                        let
                          val () = ensureGfa2Compat ("S", lineNo)
                          val slen = parseNonNegInt64 (lenStr, "segment length", SOME lineNo)
                          val seqOpt = parseSegmentSeq (seqStr, lineNo)
                          val tags = parseAuxTags (lim, mode, tagFields, lineNo)
                        in
                          segsRev := {name = name, length = SOME slen, seq = seqOpt, tags = tags} :: !segsRev
                        end
                    | _ =>
                        failBio (BioError.Format, "INVALID_GFA2_SEGMENT",
                                 "GFA 2.0 S record requires name, length, and sequence fields",
                                 SOME lineNo, NONE)
                  else
                    case rest of
                      seqStr :: tagFields =>
                        let
                          val seqOpt = parseSegmentSeq (seqStr, lineNo)
                          val rawTags = parseAuxTags (lim, mode, tagFields, lineNo)
                          val (lnOpt, tags) = extractLnTag (rawTags, lineNo)
                        in
                          segsRev := {name = name, length = lnOpt, seq = seqOpt, tags = tags} :: !segsRev
                        end
                    | _ =>
                        failBio (BioError.Format, "INVALID_GFA1_SEGMENT",
                                 "GFA1 S record requires name and sequence fields",
                                 SOME lineNo, NONE)
                end
            | ["L", fromSeg, fromOrStr, toSeg, toOrStr, ovStr] =>
                let
                  val () = ensureGfa1Compat ("L", lineNo)
                  val () =
                    if fromSeg = "" orelse toSeg = "" then
                      failBio (BioError.Format, "EMPTY_LINK_SEGMENT",
                               "GFA L segment name must not be empty", SOME lineNo, NONE)
                    else ()
                  val fromOr = parseOrient (fromOrStr, SOME lineNo)
                  val toOr = parseOrient (toOrStr, SOME lineNo)
                  val ov = parseOverlapCigar (ovStr, SOME lineNo)
                in
                  linksRev := {
                    fromSeg = fromSeg,
                    fromOrient = fromOr,
                    toSeg = toSeg,
                    toOrient = toOr,
                    overlap = ov,
                    tags = []
                  } :: !linksRev
                end
            | "L" :: fromSeg :: fromOrStr :: toSeg :: toOrStr :: ovStr :: tagFields =>
                let
                  val () = ensureGfa1Compat ("L", lineNo)
                  val () =
                    if fromSeg = "" orelse toSeg = "" then
                      failBio (BioError.Format, "EMPTY_LINK_SEGMENT",
                               "GFA L segment name must not be empty", SOME lineNo, NONE)
                    else ()
                  val fromOr = parseOrient (fromOrStr, SOME lineNo)
                  val toOr = parseOrient (toOrStr, SOME lineNo)
                  val ov = parseOverlapCigar (ovStr, SOME lineNo)
                  val tags = parseAuxTags (lim, mode, tagFields, lineNo)
                in
                  linksRev := {
                    fromSeg = fromSeg,
                    fromOrient = fromOr,
                    toSeg = toSeg,
                    toOrient = toOr,
                    overlap = ov,
                    tags = tags
                  } :: !linksRev
                end
            | "L" :: _ =>
                failBio (BioError.Format, "INVALID_GFA_LINK",
                         "GFA L record requires at least 6 tab-separated fields", SOME lineNo, NONE)
            | "C" :: container :: cOrStr :: contained :: dOrStr :: posStr :: ovStr :: tagFields =>
                let
                  val () = ensureGfa1Compat ("C", lineNo)
                  val () =
                    if container = "" orelse contained = "" then
                      failBio (BioError.Format, "EMPTY_CONTAINMENT_SEGMENT",
                               "GFA C segment name must not be empty", SOME lineNo, NONE)
                    else ()
                  val cOr = parseOrient (cOrStr, SOME lineNo)
                  val dOr = parseOrient (dOrStr, SOME lineNo)
                  val pos = parseNonNegInt64 (posStr, "containment pos", SOME lineNo)
                  val ov = parseOverlapCigar (ovStr, SOME lineNo)
                  val tags = parseAuxTags (lim, mode, tagFields, lineNo)
                in
                  contsRev := {
                    container = container,
                    containerOrient = cOr,
                    contained = contained,
                    containedOrient = dOr,
                    pos = pos,
                    overlap = ov,
                    tags = tags
                  } :: !contsRev
                end
            | "C" :: _ =>
                failBio (BioError.Format, "INVALID_GFA_CONTAINMENT",
                         "GFA C record requires at least 7 tab-separated fields", SOME lineNo, NONE)
            | ["P", pName, segsStr, ovsStr] =>
                let
                  val () = ensureGfa1Compat ("P", lineNo)
                  val () =
                    if pName = "" then
                      failBio (BioError.Format, "EMPTY_PATH_NAME",
                               "GFA P path name must not be empty", SOME lineNo, NONE)
                    else ()
                  val segParts = splitChar (#",", segsStr)
                  val segs = List.map (fn s => parseOrientedSeg (s, SOME lineNo)) segParts
                  val overlaps =
                    if ovsStr = "*" then []
                    else
                      List.map (fn s => parseOverlapCigar (s, SOME lineNo)) (splitChar (#",", ovsStr))
                  val expectedOvs = Int.max (0, List.length segs - 1)
                  val () =
                    if mode = BioError.Strict andalso not (List.null overlaps) andalso
                       List.length overlaps <> expectedOvs then
                      failBio (BioError.Format, "INVALID_PATH_OVERLAPS",
                               "GFA P overlaps count (" ^ fmtInt (List.length overlaps) ^
                               ") does not match segments - 1 (" ^ fmtInt expectedOvs ^ ")",
                               SOME lineNo, NONE)
                    else ()
                in
                  pathsRev := {name = pName, segments = segs, overlaps = overlaps} :: !pathsRev
                end
            | "P" :: _ =>
                failBio (BioError.Format, "INVALID_GFA_PATH",
                         "GFA P record requires 4 tab-separated fields", SOME lineNo, NONE)
            | ["W", sampleId, hapStr, seqId, startStr, endStr, walkStr] =>
                let
                  val () =
                    if !versionRef = Gfa2_0 then
                      case mode of
                        BioError.Strict =>
                          failBio (BioError.Format, "GFA_VERSION_MISMATCH",
                                   "GFA 1.1 W record is invalid in GFA 2.0", SOME lineNo, NONE)
                      | BioError.Lenient => ()
                    else if not (!explicitVerRef) andalso !versionRef = Gfa1_0 then
                      versionRef := Gfa1_1
                    else ()
                  val () =
                    if sampleId = "" orelse seqId = "" then
                      failBio (BioError.Format, "EMPTY_WALK_ID",
                               "GFA W sampleId and seqId must not be empty", SOME lineNo, NONE)
                    else ()
                  val hapIndex = parseNonNegInt (hapStr, "hapIndex", SOME lineNo)
                  val seqStart =
                    if startStr = "*" then NONE
                    else SOME (parseNonNegInt64 (startStr, "seqStart", SOME lineNo))
                  val seqEnd =
                    if endStr = "*" then NONE
                    else SOME (parseNonNegInt64 (endStr, "seqEnd", SOME lineNo))
                  val () =
                    case (seqStart, seqEnd) of
                      (SOME s, SOME e) =>
                        if Int64.> (s, e) then
                          failBio (BioError.Coordinate, "INVALID_WALK_SPAN",
                                   "GFA W seqStart (" ^ fmtInt64 s ^ ") > seqEnd (" ^ fmtInt64 e ^ ")",
                                   SOME lineNo, NONE)
                        else ()
                    | (NONE, NONE) => ()
                    | _ =>
                        if mode = BioError.Strict then
                          failBio (BioError.Format, "PARTIAL_WALK_SPAN",
                                   "GFA W seqStart and seqEnd must both be '*' or both be integers",
                                   SOME lineNo, NONE)
                        else ()
                  val steps = parseWalkSteps (walkStr, SOME lineNo)
                in
                  walksRev := {
                    sampleId = sampleId,
                    hapIndex = hapIndex,
                    seqId = seqId,
                    seqStart = seqStart,
                    seqEnd = seqEnd,
                    steps = steps
                  } :: !walksRev
                end
            | "W" :: _ =>
                failBio (BioError.Format, "INVALID_GFA_WALK",
                         "GFA 1.1 W record requires 7 tab-separated fields", SOME lineNo, NONE)
            | "E" :: eidStr :: sid1Str :: sid2Str :: beg1Str :: end1Str :: beg2Str :: end2Str :: alnStr :: tagFields =>
                let
                  val () = ensureGfa2Compat ("E", lineNo)
                  val eid = if eidStr = "*" then NONE else SOME eidStr
                  val sid1 = parseOrientedSeg (sid1Str, SOME lineNo)
                  val sid2 = parseOrientedSeg (sid2Str, SOME lineNo)
                  val beg1 = parseGfa2Pos (beg1Str, "beg1", SOME lineNo)
                  val end1 = parseGfa2Pos (end1Str, "end1", SOME lineNo)
                  val beg2 = parseGfa2Pos (beg2Str, "beg2", SOME lineNo)
                  val end2 = parseGfa2Pos (end2Str, "end2", SOME lineNo)
                  val () =
                    if Int64.> (beg1, end1) orelse Int64.> (beg2, end2) then
                      failBio (BioError.Coordinate, "INVALID_GFA2_EDGE_COORDS",
                               "GFA2 E edge has beg > end", SOME lineNo, NONE)
                    else if alnStr = "" then
                      failBio (BioError.Format, "EMPTY_GFA2_ALIGNMENT",
                               "GFA2 E alignment field must not be empty (use '*')", SOME lineNo, NONE)
                    else ()
                  val tags = parseAuxTags (lim, mode, tagFields, lineNo)
                in
                  edges2Rev := {
                    id = eid,
                    sid1 = sid1,
                    sid2 = sid2,
                    beg1 = beg1,
                    end1 = end1,
                    beg2 = beg2,
                    end2 = end2,
                    alignment = alnStr,
                    tags = tags
                  } :: !edges2Rev
                end
            | "E" :: _ =>
                failBio (BioError.Format, "INVALID_GFA2_EDGE",
                         "GFA 2.0 E record requires at least 9 tab-separated fields", SOME lineNo, NONE)
            | "G" :: gidStr :: sid1Str :: sid2Str :: distStr :: varStr :: tagFields =>
                let
                  val () = ensureGfa2Compat ("G", lineNo)
                  val gid = if gidStr = "*" then NONE else SOME gidStr
                  val sid1 = parseOrientedSeg (sid1Str, SOME lineNo)
                  val sid2 = parseOrientedSeg (sid2Str, SOME lineNo)
                  val dist = parseInt64 (distStr, "gap distance", SOME lineNo)
                  val variance =
                    if varStr = "*" then NONE
                    else SOME (parseNonNegInt64 (varStr, "gap variance", SOME lineNo))
                  val tags = parseAuxTags (lim, mode, tagFields, lineNo)
                in
                  gaps2Rev := {
                    id = gid,
                    sid1 = sid1,
                    sid2 = sid2,
                    distance = dist,
                    variance = variance,
                    tags = tags
                  } :: !gaps2Rev
                end
            | "G" :: _ =>
                failBio (BioError.Format, "INVALID_GFA2_GAP",
                         "GFA 2.0 G record requires at least 6 tab-separated fields", SOME lineNo, NONE)
            | recType :: _ =>
                if mode = BioError.Lenient andalso
                   (recType = "F" orelse recType = "O" orelse recType = "U") then
                  ()
                else
                  failBio (BioError.Format, "UNKNOWN_GFA_RECORD",
                           "unsupported GFA record type '" ^ recType ^ "'", SOME lineNo, NONE)
            | [] =>
                failBio (BioError.Format, "EMPTY_GFA_LINE",
                         "unexpected empty line in GFA input", SOME lineNo, NONE)
          end

      val () = List.app processLine lines
    in
      {version = !versionRef,
       headerTags = List.rev (!headerTagsRev),
       segments = Vector.fromList (List.rev (!segsRev)),
       links = Vector.fromList (List.rev (!linksRev)),
       containments = Vector.fromList (List.rev (!contsRev)),
       paths = Vector.fromList (List.rev (!pathsRev)),
       walks = Vector.fromList (List.rev (!walksRev)),
       edges2 = Vector.fromList (List.rev (!edges2Rev)),
       gaps2 = Vector.fromList (List.rev (!gaps2Rev)),
       comments = List.rev (!commentsRev)}
    end
    handle exn => wrapExn exn

  (* ---- Formatting ---- *)

  fun versionString (v : version) : string =
    case v of
      Gfa1_0 => "1.0"
    | Gfa1_1 => "1.1"
    | Gfa2_0 => "2.0"

  fun hasTag (key : string, tags : BioSam.aux_tag list) : bool =
    List.exists (fn (k, _) => k = key) tags

  fun format (g : graph) : string =
    let
      val cb = CharBuf.new 256
      fun pushTags (tags : BioSam.aux_tag list) : unit =
        List.app (fn t => (CharBuf.pushChar (cb, #"\t"); pushAuxTag (cb, t))) tags
      fun pushOriented ((name, ornt) : oriented_seg) : unit =
        (CharBuf.pushString (cb, name);
         CharBuf.pushChar (cb, orientToChar ornt))

      (* Comments *)
      val () = List.app (fn c =>
        (CharBuf.pushChar (cb, #"#");
         CharBuf.pushString (cb, c);
         CharBuf.pushChar (cb, #"\n"))) (#comments g)

      (* Header *)
      val () =
        (CharBuf.pushString (cb, "H\tVN:Z:");
         CharBuf.pushString (cb, versionString (#version g));
         List.app (fn (t as (k, _)) =>
           if k = "VN" then ()
           else (CharBuf.pushChar (cb, #"\t"); pushAuxTag (cb, t))) (#headerTags g);
         CharBuf.pushChar (cb, #"\n"))

      (* Segments *)
      val () = Vector.app (fn (seg : segment) =>
        let
          val seqStr =
            case #seq seg of
              NONE => "*"
            | SOME s => BioSeq.toString s
        in
          CharBuf.pushString (cb, "S\t");
          CharBuf.pushString (cb, #name seg);
          CharBuf.pushChar (cb, #"\t");
          case #version g of
            Gfa2_0 =>
              let
                val slen =
                  case #length seg of
                    SOME l => l
                  | NONE =>
                      (case #seq seg of
                         SOME s => Int64.fromInt (BioSeq.length s)
                       | NONE => zero64)
              in
                CharBuf.pushString (cb, fmtInt64 slen);
                CharBuf.pushChar (cb, #"\t");
                CharBuf.pushString (cb, seqStr);
                pushTags (#tags seg)
              end
          | _ =>
              (CharBuf.pushString (cb, seqStr);
               (case #length seg of
                  SOME l =>
                    if not (hasTag ("LN", #tags seg)) then
                      (CharBuf.pushString (cb, "\tLN:i:");
                       CharBuf.pushString (cb, fmtInt64 l))
                    else ()
                | NONE => ());
               pushTags (#tags seg));
          CharBuf.pushChar (cb, #"\n")
        end) (#segments g)

      (* Links (GFA1) *)
      val () = Vector.app (fn (l : link) =>
        (CharBuf.pushString (cb, "L\t");
         CharBuf.pushString (cb, #fromSeg l);
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushChar (cb, orientToChar (#fromOrient l));
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, #toSeg l);
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushChar (cb, orientToChar (#toOrient l));
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, BioSam.formatCigar (#overlap l));
         pushTags (#tags l);
         CharBuf.pushChar (cb, #"\n"))) (#links g)

      (* Containments (GFA1) *)
      val () = Vector.app (fn (c : containment) =>
        (CharBuf.pushString (cb, "C\t");
         CharBuf.pushString (cb, #container c);
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushChar (cb, orientToChar (#containerOrient c));
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, #contained c);
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushChar (cb, orientToChar (#containedOrient c));
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, fmtInt64 (#pos c));
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, BioSam.formatCigar (#overlap c));
         pushTags (#tags c);
         CharBuf.pushChar (cb, #"\n"))) (#containments g)

      (* Paths (GFA1) *)
      val () = Vector.app (fn (p : path) =>
        let
          fun pushSegs [] = ()
            | pushSegs [s] = pushOriented s
            | pushSegs (s :: ss) =
                (pushOriented s; CharBuf.pushChar (cb, #","); pushSegs ss)
          fun pushOvs [] = CharBuf.pushChar (cb, #"*")
            | pushOvs [ov] = CharBuf.pushString (cb, BioSam.formatCigar ov)
            | pushOvs (ov :: ovs) =
                (CharBuf.pushString (cb, BioSam.formatCigar ov);
                 CharBuf.pushChar (cb, #",");
                 pushOvs ovs)
        in
          CharBuf.pushString (cb, "P\t");
          CharBuf.pushString (cb, #name p);
          CharBuf.pushChar (cb, #"\t");
          pushSegs (#segments p);
          CharBuf.pushChar (cb, #"\t");
          pushOvs (#overlaps p);
          CharBuf.pushChar (cb, #"\n")
        end) (#paths g)

      (* Walks (GFA 1.1) *)
      val () = Vector.app (fn (w : walk) =>
        (CharBuf.pushString (cb, "W\t");
         CharBuf.pushString (cb, #sampleId w);
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, fmtInt (#hapIndex w));
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, #seqId w);
         CharBuf.pushChar (cb, #"\t");
         (case #seqStart w of
            NONE => CharBuf.pushChar (cb, #"*")
          | SOME s => CharBuf.pushString (cb, fmtInt64 s));
         CharBuf.pushChar (cb, #"\t");
         (case #seqEnd w of
            NONE => CharBuf.pushChar (cb, #"*")
          | SOME e => CharBuf.pushString (cb, fmtInt64 e));
         CharBuf.pushChar (cb, #"\t");
         if List.null (#steps w) then
           CharBuf.pushChar (cb, #"*")
         else
           List.app (fn (segName, ornt) =>
             (CharBuf.pushChar (cb, case ornt of Fwd => #">" | Rev => #"<");
              CharBuf.pushString (cb, segName))) (#steps w);
         CharBuf.pushChar (cb, #"\n"))) (#walks g)

      (* GFA 2.0 Edges *)
      val () = Vector.app (fn (e : gfa2_edge) =>
        (CharBuf.pushString (cb, "E\t");
         (case #id e of
            NONE => CharBuf.pushChar (cb, #"*")
          | SOME eid => CharBuf.pushString (cb, eid));
         CharBuf.pushChar (cb, #"\t");
         pushOriented (#sid1 e);
         CharBuf.pushChar (cb, #"\t");
         pushOriented (#sid2 e);
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, fmtInt64 (#beg1 e));
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, fmtInt64 (#end1 e));
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, fmtInt64 (#beg2 e));
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, fmtInt64 (#end2 e));
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, #alignment e);
         pushTags (#tags e);
         CharBuf.pushChar (cb, #"\n"))) (#edges2 g)

      (* GFA 2.0 Gaps *)
      val () = Vector.app (fn (gp : gfa2_gap) =>
        (CharBuf.pushString (cb, "G\t");
         (case #id gp of
            NONE => CharBuf.pushChar (cb, #"*")
          | SOME gid => CharBuf.pushString (cb, gid));
         CharBuf.pushChar (cb, #"\t");
         pushOriented (#sid1 gp);
         CharBuf.pushChar (cb, #"\t");
         pushOriented (#sid2 gp);
         CharBuf.pushChar (cb, #"\t");
         CharBuf.pushString (cb, fmtInt64 (#distance gp));
         CharBuf.pushChar (cb, #"\t");
         (case #variance gp of
            NONE => CharBuf.pushChar (cb, #"*")
          | SOME v => CharBuf.pushString (cb, fmtInt64 v));
         pushTags (#tags gp);
         CharBuf.pushChar (cb, #"\n"))) (#gaps2 g)
    in
      CharBuf.toString cb
    end

  (* ---- Segment Lookup, Validation & Sequence Reconstruction ---- *)

  fun buildSegMap (g : graph) : segment StringMap.map =
    Vector.foldl (fn (seg, m) =>
      StringMap.insertIfAbsent (m, #name seg, seg)) StringMap.empty (#segments g)

  fun segEffectiveLength (seg : segment) : Int64.int option =
    case #length seg of
      SOME l => SOME l
    | NONE =>
        (case #seq seg of
           SOME s => SOME (Int64.fromInt (BioSeq.length s))
         | NONE => NONE)

  fun findSegment (g : graph, name : string) : segment option =
    let
      val segs = #segments g
      val n = Vector.length segs
      fun go i =
        if i >= n then NONE
        else
          let val seg = Vector.sub (segs, i) in
            if #name seg = name then SOME seg else go (i + 1)
          end
    in
      go 0
    end

  fun validate (g : graph) : unit =
    let
      fun buildCheckedMap (segs : segment vector) : segment StringMap.map =
        Vector.foldl (fn (seg : segment, m) =>
          let
            val nm = #name seg
            val () =
              if nm = "" then
                failBio (BioError.Format, "EMPTY_SEGMENT_NAME",
                         "GFA segment name must not be empty", NONE, NONE)
              else if StringMap.member (m, nm) then
                failBio (BioError.Format, "DUPLICATE_SEGMENT_NAME",
                         "duplicate GFA segment '" ^ nm ^ "'", NONE, NONE)
              else ()
            val () =
              case (#length seg, #seq seg) of
                (SOME ln, SOME sq) =>
                  let val slen = Int64.fromInt (BioSeq.length sq) in
                    if Int64.< (ln, zero64) then
                      failBio (BioError.Format, "NEGATIVE_SEGMENT_LENGTH",
                               "segment '" ^ nm ^ "' has negative length " ^ fmtInt64 ln, NONE, NONE)
                    else if ln <> slen then
                      failBio (BioError.Format, "SEGMENT_LENGTH_MISMATCH",
                               "segment '" ^ nm ^ "' declared length (" ^ fmtInt64 ln ^
                               ") does not match sequence length (" ^ fmtInt64 slen ^ ")",
                               NONE, NONE)
                    else ()
                  end
              | (SOME ln, NONE) =>
                  if Int64.< (ln, zero64) then
                    failBio (BioError.Format, "NEGATIVE_SEGMENT_LENGTH",
                             "segment '" ^ nm ^ "' has negative length " ^ fmtInt64 ln, NONE, NONE)
                  else ()
              | (NONE, SOME _) => ()
              | (NONE, NONE) => ()
          in
            StringMap.insert (m, nm, seg)
          end) StringMap.empty segs

      val segMap = buildCheckedMap (#segments g)

      fun requireSeg (ctx : string, nm : string) : segment =
        case StringMap.find (segMap, nm) of
          SOME s => s
        | NONE =>
            failBio (BioError.Format, "UNKNOWN_GFA_SEGMENT",
                     ctx ^ " references unknown segment '" ^ nm ^ "'", NONE, NONE)

      fun checkOverlap (ctx : string, fromNm : string, toNm : string, ov : BioSam.cigar_op list) : unit =
        let
          val fromSeg = requireSeg (ctx, fromNm)
          val toSeg = requireSeg (ctx, toNm)
          val refLen = BioSam.cigarRefLength ov
          val qryLen = Int64.fromInt (BioSam.cigarQueryLength ov)
          val () =
            case segEffectiveLength fromSeg of
              SOME flen =>
                if Int64.> (refLen, flen) then
                  failBio (BioError.Format, "OVERLAP_EXCEEDS_SEGMENT",
                           ctx ^ " reference overlap (" ^ fmtInt64 refLen ^
                           ") exceeds length of segment '" ^ fromNm ^ "' (" ^ fmtInt64 flen ^ ")",
                           NONE, NONE)
                else ()
            | NONE => ()
          val () =
            case segEffectiveLength toSeg of
              SOME tlen =>
                if Int64.> (qryLen, tlen) then
                  failBio (BioError.Format, "OVERLAP_EXCEEDS_SEGMENT",
                           ctx ^ " query overlap (" ^ fmtInt64 qryLen ^
                           ") exceeds length of segment '" ^ toNm ^ "' (" ^ fmtInt64 tlen ^ ")",
                           NONE, NONE)
                else ()
            | NONE => ()
        in
          ()
        end

      (* Links *)
      val () = Vector.app (fn (l : link) =>
        checkOverlap ("link " ^ #fromSeg l ^ "->" ^ #toSeg l,
                      #fromSeg l, #toSeg l, #overlap l)) (#links g)

      (* Containments *)
      val () = Vector.app (fn (c : containment) =>
        let
          val outerSeg = requireSeg ("containment", #container c)
          val innerSeg = requireSeg ("containment", #contained c)
          val () =
            if Int64.< (#pos c, zero64) then
              failBio (BioError.Format, "NEGATIVE_CONTAINMENT_POS",
                       "containment position must be non-negative", NONE, NONE)
            else ()
          val refLen = BioSam.cigarRefLength (#overlap c)
          val qryLen = Int64.fromInt (BioSam.cigarQueryLength (#overlap c))
          val () =
            case segEffectiveLength outerSeg of
              SOME olen =>
                if Int64.> (#pos c, olen) orelse Int64.> (refLen, Int64.- (olen, #pos c)) then
                  failBio (BioError.Format, "CONTAINMENT_OUT_OF_BOUNDS",
                           "containment end exceeds container segment '" ^ #container c ^ "' length",
                           NONE, NONE)
                else ()
            | NONE => ()
          val () =
            case segEffectiveLength innerSeg of
              SOME ilen =>
                if Int64.> (qryLen, ilen) then
                  failBio (BioError.Format, "CONTAINMENT_OUT_OF_BOUNDS",
                           "containment overlap exceeds contained segment '" ^ #contained c ^ "' length",
                           NONE, NONE)
                else ()
            | NONE => ()
        in
          ()
        end) (#containments g)

      (* Paths *)
      val () = Vector.app (fn (p : path) =>
        let
          val segs = #segments p
          val ovs = #overlaps p
          val () = List.app (fn (nm, _) => ignore (requireSeg ("path '" ^ #name p ^ "'", nm))) segs
          val expected = Int.max (0, List.length segs - 1)
          val () =
            if not (List.null ovs) andalso List.length ovs <> expected then
              failBio (BioError.Format, "INVALID_PATH_OVERLAPS",
                       "path '" ^ #name p ^ "' has " ^ fmtInt (List.length ovs) ^
                       " overlaps for " ^ fmtInt (List.length segs) ^ " segments",
                       NONE, NONE)
            else ()
          fun checkPairs ([], _) = ()
            | checkPairs ([_], _) = ()
            | checkPairs ((n1, _) :: (rest as (n2, _) :: _), ov :: ovRest) =
                (checkOverlap ("path '" ^ #name p ^ "'", n1, n2, ov);
                 checkPairs (rest, ovRest))
            | checkPairs (_, []) = ()
        in
          if List.null ovs then ()
          else checkPairs (segs, ovs)
        end) (#paths g)

      (* Walks *)
      val () = Vector.app (fn (w : walk) =>
        let
          val () = List.app (fn (nm, _) => ignore (requireSeg ("walk '" ^ #seqId w ^ "'", nm))) (#steps w)
        in
          case (#seqStart w, #seqEnd w) of
            (SOME s, SOME e) =>
              if Int64.< (s, zero64) orelse Int64.> (s, e) then
                failBio (BioError.Format, "INVALID_WALK_SPAN",
                         "walk '" ^ #seqId w ^ "' has invalid [seqStart, seqEnd)", NONE, NONE)
              else ()
          | (NONE, NONE) => ()
          | _ =>
              failBio (BioError.Format, "PARTIAL_WALK_SPAN",
                       "walk '" ^ #seqId w ^ "' has partial seqStart/seqEnd", NONE, NONE)
        end) (#walks g)

      (* GFA 2.0 Edges *)
      val () = Vector.app (fn (e : gfa2_edge) =>
        let
          val (n1, _) = #sid1 e
          val (n2, _) = #sid2 e
          val s1 = requireSeg ("GFA2 edge", n1)
          val s2 = requireSeg ("GFA2 edge", n2)
          val () =
            if Int64.< (#beg1 e, zero64) orelse Int64.> (#beg1 e, #end1 e) orelse
               Int64.< (#beg2 e, zero64) orelse Int64.> (#beg2 e, #end2 e) then
              failBio (BioError.Format, "INVALID_GFA2_EDGE_COORDS",
                       "GFA2 edge has invalid [beg, end] coordinates", NONE, NONE)
            else if #alignment e = "" then
              failBio (BioError.Format, "EMPTY_GFA2_ALIGNMENT",
                       "GFA2 edge alignment must not be empty", NONE, NONE)
            else ()
          val () =
            case segEffectiveLength s1 of
              SOME l1 =>
                if Int64.> (#end1 e, l1) then
                  failBio (BioError.Format, "GFA2_EDGE_OUT_OF_BOUNDS",
                           "GFA2 edge end1 exceeds segment '" ^ n1 ^ "' length", NONE, NONE)
                else ()
            | NONE => ()
          val () =
            case segEffectiveLength s2 of
              SOME l2 =>
                if Int64.> (#end2 e, l2) then
                  failBio (BioError.Format, "GFA2_EDGE_OUT_OF_BOUNDS",
                           "GFA2 edge end2 exceeds segment '" ^ n2 ^ "' length", NONE, NONE)
                else ()
            | NONE => ()
        in
          ()
        end) (#edges2 g)

      (* GFA 2.0 Gaps *)
      val () = Vector.app (fn (gp : gfa2_gap) =>
        let
          val (n1, _) = #sid1 gp
          val (n2, _) = #sid2 gp
          val _ = requireSeg ("GFA2 gap", n1)
          val _ = requireSeg ("GFA2 gap", n2)
        in
          case #variance gp of
            SOME v =>
              if Int64.< (v, zero64) then
                failBio (BioError.Format, "NEGATIVE_GFA2_VARIANCE",
                         "GFA2 gap variance must be non-negative", NONE, NONE)
              else ()
          | NONE => ()
        end) (#gaps2 g)
    in
      ()
    end
    handle exn => wrapExn exn

  fun linkKey (s1 : string, o1 : orient, s2 : string, o2 : orient) : string =
    s1 ^ "\000" ^ String.str (orientToChar o1) ^ "\000" ^
    s2 ^ "\000" ^ String.str (orientToChar o2)

  fun buildLinkOverlapMap (g : graph) : (Int64.int * Int64.int) StringMap.map =
    let
      val links = #links g
      val m1 =
        Vector.foldl (fn (l : link, m) =>
          let
            val refLen = BioSam.cigarRefLength (#overlap l)
            val qryLen = Int64.fromInt (BioSam.cigarQueryLength (#overlap l))
            val k = linkKey (#fromSeg l, #fromOrient l, #toSeg l, #toOrient l)
          in
            StringMap.insertIfAbsent (m, k, (refLen, qryLen))
          end) StringMap.empty links
      val m2 =
        Vector.foldl (fn (l : link, m) =>
          let
            val refLen = BioSam.cigarRefLength (#overlap l)
            val qryLen = Int64.fromInt (BioSam.cigarQueryLength (#overlap l))
            val kRev = linkKey (#toSeg l, flipOrient (#toOrient l),
                                #fromSeg l, flipOrient (#fromOrient l))
          in
            StringMap.insertIfAbsent (m, kRev, (qryLen, refLen))
          end) m1 links
    in
      m2
    end

  fun orientedSeqOf (segMap : segment StringMap.map, (nm, ornt) : oriented_seg) : BioSeq.seq =
    case StringMap.find (segMap, nm) of
      NONE =>
        failBio (BioError.Format, "UNKNOWN_GFA_SEGMENT",
                 "path/walk references unknown segment '" ^ nm ^ "'", NONE, NONE)
    | SOME seg =>
        (case #seq seg of
           NONE =>
             failBio (BioError.Format, "MISSING_SEGMENT_SEQ",
                      "cannot reconstruct sequence for segment '" ^ nm ^ "' with '*' sequence",
                      NONE, NONE)
         | SOME sq =>
             case ornt of
               Fwd => sq
             | Rev => BioSeq.reverseComplement sq)

  fun stitchSteps (segMap : segment StringMap.map,
                   steps : oriented_seg list,
                   getOverlap : oriented_seg * oriented_seg * int -> Int64.int * Int64.int) : BioSeq.seq =
    case steps of
      [] => BioSeq.fromString BioSeq.Dna ""
    | [s0] => orientedSeqOf (segMap, s0)
    | s0 :: rest =>
        let
          val seq0 = orientedSeqOf (segMap, s0)
          val alpha = BioSeq.alphabetOf seq0
          fun go (prevStep : oriented_seg, prevSeq : BioSeq.seq,
                  [], _, acc : BioSeq.seq list) : BioSeq.seq =
                BioSeq.concat (alpha, List.rev acc)
            | go (prevStep, prevSeq, curStep :: more, idx : int, acc) : BioSeq.seq =
                let
                  val curSeq = orientedSeqOf (segMap, curStep)
                  val (refConsume, qryConsume) = getOverlap (prevStep, curStep, idx)
                  val prevLen64 = Int64.fromInt (BioSeq.length prevSeq)
                  val curLen = BioSeq.length curSeq
                  val curLen64 = Int64.fromInt curLen
                  val () =
                    if Int64.< (refConsume, zero64) orelse Int64.> (refConsume, prevLen64) then
                      failBio (BioError.Format, "OVERLAP_EXCEEDS_SEGMENT",
                               "overlap reference consumption (" ^ fmtInt64 refConsume ^
                               ") exceeds segment '" ^ #1 prevStep ^ "' length (" ^
                               fmtInt64 prevLen64 ^ ")",
                               NONE, NONE)
                    else if Int64.< (qryConsume, zero64) orelse Int64.> (qryConsume, curLen64) then
                      failBio (BioError.Format, "OVERLAP_EXCEEDS_SEGMENT",
                               "overlap query consumption (" ^ fmtInt64 qryConsume ^
                               ") exceeds segment '" ^ #1 curStep ^ "' length (" ^
                               fmtInt64 curLen64 ^ ")",
                               NONE, NONE)
                    else ()
                  val clip =
                    if Int64.> (qryConsume, hostMaxInt64) orelse Int64.> (qryConsume, vecMaxLen64) then
                      failBio (BioError.LimitExceeded, "OVERLAP_LIMIT_EXCEEDED",
                               "overlap length exceeds host vector limit", NONE, NONE)
                    else
                      Int64.toInt qryConsume
                  val piece = BioSeq.slice (curSeq, clip, curLen - clip)
                in
                  go (curStep, curSeq, more, idx + 1, piece :: acc)
                end
        in
          go (s0, seq0, rest, 0, [seq0])
        end

  fun reconstructPath (g : graph, p : path) : BioSeq.seq =
    let
      val segMap = buildSegMap g
      val segs = #segments p
      val ovs = #overlaps p
      val expected = Int.max (0, List.length segs - 1)
    in
      if List.null ovs then
        let
          val linkMap = buildLinkOverlapMap g
          fun getOv ((n1, o1), (n2, o2), _) =
            case StringMap.find (linkMap, linkKey (n1, o1, n2, o2)) of
              SOME pair => pair
            | NONE => (zero64, zero64)
        in
          stitchSteps (segMap, segs, getOv)
        end
      else if List.length ovs <> expected then
        failBio (BioError.Format, "INVALID_PATH_OVERLAPS",
                 "path '" ^ #name p ^ "' overlap count does not match segments - 1",
                 NONE, NONE)
      else
        let
          val ovVec = Vector.fromList ovs
          fun getOv (_, _, idx) =
            let val ov = Vector.sub (ovVec, idx) in
              (BioSam.cigarRefLength ov, Int64.fromInt (BioSam.cigarQueryLength ov))
            end
        in
          stitchSteps (segMap, segs, getOv)
        end
    end
    handle exn => wrapExn exn

  fun reconstructWalk (g : graph, w : walk) : BioSeq.seq =
    let
      val segMap = buildSegMap g
      val linkMap = buildLinkOverlapMap g
      fun getOv ((n1, o1), (n2, o2), _) =
        case StringMap.find (linkMap, linkKey (n1, o1, n2, o2)) of
          SOME pair => pair
        | NONE => (zero64, zero64)
    in
      stitchSteps (segMap, #steps w, getOv)
    end
    handle exn => wrapExn exn
end
