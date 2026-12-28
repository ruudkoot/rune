(* Pure-SML GFF3 (Sequence Ontology) and GTF (GFF2) streaming and Tabix-indexed
   reader/writer, cycle-safe ID/Parent gene-transcript-exon-CDS hierarchy
   assembler, and spliced transcript / CDS sequence extractor over BioFasta. *)

(* Implements: BIO_GFF *)
structure BioGff :> BIO_GFF =
struct
  datatype dialect =
      Gff3
    | Gtf

  type record = {
    region : BioCoord.region,
    source : string,
    featureType : string,
    score : real option,
    phase : int option,
    attributes : (string * string list) list
  }

  datatype directive =
      GffVersion of string
    | SequenceRegion of {chrom : string, span : BioCoord.span}
    | SyncMarker
    | OtherDirective of string * string

  type transcript = {
    id : string,
    parentGeneId : string option,
    feature : record,
    exons : record list,
    cds : record list,
    utr5 : record list,
    utr3 : record list
  }

  type gene_model = {
    id : string,
    name : string option,
    feature : record,
    transcripts : transcript list
  }

  type read_config = {
    dialect : dialect,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  type reader = {
    cfg : read_config,
    ar : BioBgzf.auto_reader,
    lineNo : int ref,
    atFasta : bool ref,
    closed : bool ref
  }

  type writer = {
    dialect : dialect,
    sink : ByteSink.sink,
    closed : bool ref
  }

  val defaultGff3Config : read_config = {
    dialect = Gff3,
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  val defaultGtfConfig : read_config = {
    dialect = Gtf,
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  (* ---- Error & Numeric Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string, lineOpt : int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = lineOpt,
      offset = NONE
    }

  fun failFormat (code : string, msg : string, lineOpt : int option) : 'a =
    failBio (BioError.Format, code, msg, lineOpt)

  fun failLimit (code : string, msg : string, lineOpt : int option) : 'a =
    failBio (BioError.LimitExceeded, code, msg, lineOpt)

  fun failCoord (code : string, msg : string, lineOpt : int option) : 'a =
    failBio (BioError.Coordinate, code, msg, lineOpt)

  fun attachLine (lineNo : int) (exn : exn) : 'a =
    case exn of
      BioError.BioError {kind, code, message, source, line = NONE, offset} =>
        BioError.fail {kind = kind, code = code, message = message, source = source, line = SOME lineNo, offset = offset}
    | BioError.BioError _ => raise exn
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" orelse code = "LZMA-DICT-LIMIT" then BioError.LimitExceeded
            else if code = "GZIP-CRC" orelse code = "GZIP-FHCRC"
                    orelse code = "CRC-MISMATCH" orelse code = "ADLER-MISMATCH" then BioError.Checksum
            else BioError.Codec
        in
          BioError.fail {kind = kind, code = code, message = message, source = NONE,
                         line = SOME lineNo, offset = SOME (IntInf.fromInt byteOffset)}
        end
    | ByteBuf.CapacityExceeded => failLimit ("CAPACITY_EXCEEDED", "buffer capacity exceeded", SOME lineNo)
    | CharBuf.CapacityExceeded => failLimit ("LINE_LIMIT_EXCEEDED", "line buffer capacity exceeded", SOME lineNo)
    | ByteSink.CapacityExceeded => failLimit ("SINK_CAPACITY_EXCEEDED", "output sink capacity exceeded", SOME lineNo)
    | IO.Io {name, function, ...} =>
        BioError.fail {kind = BioError.Io, code = "IO_ERROR",
                       message = "I/O failure in " ^ function ^ " on " ^ name,
                       source = SOME name, line = SOME lineNo, offset = NONE}
    | Subscript => failFormat ("SUBSCRIPT", "out-of-bounds read while parsing GFF/GTF", SOME lineNo)
    | Overflow => failCoord ("OVERFLOW", "integer overflow while processing GFF/GTF", SOME lineNo)
    | Size => failLimit ("SIZE_EXCEEDED", "vector or string size limit exceeded", SOME lineNo)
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
          BioError.fail {kind = kind, code = code, message = message, source = NONE,
                         line = NONE, offset = SOME (IntInf.fromInt byteOffset)}
        end
    | ByteBuf.CapacityExceeded => failLimit ("CAPACITY_EXCEEDED", "buffer capacity exceeded", NONE)
    | CharBuf.CapacityExceeded => failLimit ("LINE_LIMIT_EXCEEDED", "line buffer capacity exceeded", NONE)
    | ByteSink.CapacityExceeded => failLimit ("SINK_CAPACITY_EXCEEDED", "output sink capacity exceeded", NONE)
    | IO.Io {name, function, ...} =>
        BioError.fail {kind = BioError.Io, code = "IO_ERROR",
                       message = "I/O failure in " ^ function ^ " on " ^ name,
                       source = SOME name, line = NONE, offset = NONE}
    | Subscript => failFormat ("SUBSCRIPT", "out-of-bounds read in GFF/GTF", NONE)
    | Overflow => failCoord ("OVERFLOW", "integer overflow in GFF/GTF", NONE)
    | Size => failLimit ("SIZE_EXCEEDED", "vector or string size limit exceeded", NONE)
    | _ => raise exn

  fun tildeToMinus (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun formatInt (n : int) : string = tildeToMinus (Int.toString n)
  fun formatInt64 (n : Int64.int) : string = tildeToMinus (Int64.toString n)

  fun formatReal (x : real) : string =
    if Real.== (x, 0.0) then "0"
    else tildeToMinus (Real.toString x)

  (* ---- Attribute Helpers ---- *)

  fun attrValues (item : record, key : string) : string list =
    let
      fun loop [] = []
        | loop ((k, vs) :: rest) =
            if k = key then vs @ loop rest
            else loop rest
    in
      loop (#attributes item)
    end

  fun attrFirst (item : record, key : string) : string option =
    case attrValues (item, key) of
      v :: _ => SOME v
    | [] => NONE

  (* ---- RFC 3986 Percent-Encoding / Decoding ---- *)

  fun hexCharUpper (n : int) : char =
    if n < 10 then Char.chr (Char.ord #"0" + n)
    else Char.chr (Char.ord #"A" + (n - 10))

  fun encodeGff3Value (s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new n
      fun needsEscape (c : char) : bool =
        let val code = Char.ord c in
          code < 32 orelse code >= 127
          orelse c = #"%" orelse c = #";" orelse c = #"="
          orelse c = #"&" orelse c = #","
        end
      fun pushEsc (c : char) : unit =
        let val code = Char.ord c in
          CharBuf.pushChar (cb, #"%");
          CharBuf.pushChar (cb, hexCharUpper (code div 16));
          CharBuf.pushChar (cb, hexCharUpper (code mod 16))
        end
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i) in
            if needsEscape c then pushEsc c else CharBuf.pushChar (cb, c);
            loop (i + 1)
          end
    in
      loop 0;
      CharBuf.toString cb
    end

  fun decodeGff3Pct (mode : BioError.parse_mode, s : string, lineNo : int) : string =
    let
      val n = String.size s
      val cb = CharBuf.new n
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i) in
            if c = #"%" then
              if i + 2 < n then
                (case (Ascii.hexVal (String.sub (s, i + 1)), Ascii.hexVal (String.sub (s, i + 2))) of
                   (SOME hi, SOME lo) =>
                     (CharBuf.pushChar (cb, Char.chr (hi * 16 + lo));
                      loop (i + 3))
                 | _ =>
                     (case mode of
                        BioError.Strict =>
                          failFormat ("INVALID_PERCENT_ESCAPE",
                                      "invalid percent escape in GFF3 attribute: '" ^ s ^ "'",
                                      SOME lineNo)
                      | BioError.Lenient =>
                          (CharBuf.pushChar (cb, c); loop (i + 1))))
              else
                case mode of
                  BioError.Strict =>
                    failFormat ("INVALID_PERCENT_ESCAPE",
                                "invalid percent escape in GFF3 attribute: '" ^ s ^ "'",
                                SOME lineNo)
                | BioError.Lenient =>
                    (CharBuf.pushChar (cb, c); loop (i + 1))
            else
              (CharBuf.pushChar (cb, c); loop (i + 1))
          end
    in
      loop 0;
      CharBuf.toString cb
    end

  (* ---- Line & Token Parsing Helpers ---- *)

  fun splitLinesBounded (lim : BioLimits.limits, text : string) : (int * string) list =
    let
      val n = String.size text
      val maxLineOpt = #maxLineBytes lim
      fun checkLen (len : int, lineNo : int) : unit =
        case maxLineOpt of
          NONE => ()
        | SOME m =>
            if len > m then
              failLimit ("LINE_LIMIT_EXCEEDED",
                         "line length (" ^ Int.toString len ^
                         ") exceeds maxLineBytes (" ^ Int.toString m ^ ")",
                         SOME lineNo)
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

  fun checkRecordBytes (lim : BioLimits.limits, line : string, lineNo : int) : unit =
    case #maxRecordBytes lim of
      NONE => ()
    | SOME m =>
        if IntInf.> (IntInf.fromInt (String.size line), m) then
          failLimit ("RECORD_LIMIT_EXCEEDED", "GFF/GTF record exceeds maxRecordBytes", SOME lineNo)
        else ()

  fun splitOnChar (sep : char, s : string) : string list =
    let
      val n = String.size s
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          List.rev (String.substring (s, start, n - start) :: acc)
        else if String.sub (s, i) = sep then
          loop (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun splitWhitespace (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i = if i < n andalso Ascii.isSpace (String.sub (s, i)) then skipWs (i + 1) else i
      fun findWs i = if i < n andalso not (Ascii.isSpace (String.sub (s, i))) then findWs (i + 1) else i
      fun loop (i : int, acc : string list) =
        let val st = skipWs i in
          if st >= n then List.rev acc
          else
            let val en = findWs st in
              loop (en, String.substring (s, st, en - st) :: acc)
            end
        end
    in
      loop (0, [])
    end

  (* Split first 8 whitespace-separated columns and keep remainder as column 9 (for lenient GTF). *)
  fun splitLenientCols (line : string) : string list =
    if CharVector.exists (fn c => c = #"\t") line then splitOnChar (#"\t", line)
    else
      let
        val n = String.size line
        fun skipWs i = if i < n andalso Ascii.isSpace (String.sub (line, i)) then skipWs (i + 1) else i
        fun findWs i = if i < n andalso not (Ascii.isSpace (String.sub (line, i))) then findWs (i + 1) else i
        fun loop (col : int, i : int, acc : string list) =
          let val st = skipWs i in
            if st >= n then List.rev acc
            else if col = 8 then
              List.rev (Ascii.trimRight (String.extract (line, st, NONE)) :: acc)
            else
              let val en = findWs st in
                loop (col + 1, en, String.substring (line, st, en - st) :: acc)
              end
          end
      in
        loop (0, 0, [])
      end

  fun parseSignedDigits (s : string) : bool * string =
    let val n = String.size s in
      if n > 0 andalso String.sub (s, 0) = #"-" then
        (true, String.extract (s, 1, NONE))
      else if n > 0 andalso String.sub (s, 0) = #"+" then
        (false, String.extract (s, 1, NONE))
      else
        (false, s)
    end

  fun allDigits (s : string) : bool =
    let
      val n = String.size s
      fun go i = if i >= n then true else Ascii.isDigit (String.sub (s, i)) andalso go (i + 1)
    in
      n > 0 andalso go 0
    end

  fun parseInt64Strict (raw : string, field : string, lineNo : int) : Int64.int =
    let
      val s = Ascii.trim raw
      val (neg, magStr) = parseSignedDigits s
    in
      if not (allDigits magStr) then
        failFormat ("INVALID_INT64", "invalid integer for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo)
      else
        let
          val norm = if neg then "~" ^ magStr else magStr
        in
          (case Int64.fromString norm of
             SOME v => v
           | NONE => failFormat ("INVALID_INT64", "invalid Int64 for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo))
          handle Overflow =>
            failCoord ("COORD_OVERFLOW", "64-bit integer overflow for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo)
        end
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

  fun parseRealStrict (raw : string, field : string, lineNo : int) : real =
    let
      val s = Ascii.trim raw
    in
      if String.size s = 0 then
        failFormat ("INVALID_REAL", "empty real for " ^ field, SOME lineNo)
      else
        case parseStrictRealOpt s of
          SOME v => v
        | NONE =>
            failFormat ("INVALID_REAL", "invalid or non-finite real for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo)
    end

  fun parseOneClosedSpan (startStr : string, endStr : string, lineNo : int) : BioCoord.span =
    let
      val s = parseInt64Strict (startStr, "start", lineNo)
      val e = parseInt64Strict (endStr, "end", lineNo)
    in
      BioCoord.fromOneClosed {start = s, stop = e}
      handle exn => attachLine lineNo exn
    end

  fun parseStrandStrict (s : string, lineNo : int) : BioCoord.strand =
    if String.size s <> 1 then
      failCoord ("INVALID_STRAND", "expected '+', '-', or '.' for strand, got '" ^ s ^ "'", SOME lineNo)
    else
      BioCoord.strandFromChar (String.sub (s, 0))
      handle exn => attachLine lineNo exn

  (* ---- Attribute Parsing & Formatting ---- *)

  type attr_acc = string list * string list StringMap.map

  val emptyAttrAcc : attr_acc = ([], StringMap.empty)

  fun addAttrGrouped ((orderRev, m) : attr_acc, key : string, vals : string list) : attr_acc =
    let
      fun pushRev ([], acc) = acc
        | pushRev (v :: vs, acc) = pushRev (vs, v :: acc)
    in
      case StringMap.find (m, key) of
        NONE => (key :: orderRev, StringMap.insert (m, key, pushRev (vals, [])))
      | SOME prevRev => (orderRev, StringMap.insert (m, key, pushRev (vals, prevRev)))
    end

  fun finishAttrAcc ((orderRev, m) : attr_acc) : (string * string list) list =
    List.map (fn k => (k, List.rev (valOf (StringMap.find (m, k))))) (List.rev orderRev)

  fun parseGff3Attrs (mode : BioError.parse_mode, raw : string, lineNo : int)
      : (string * string list) list =
    let
      val trimmed = Ascii.trim raw
    in
      if trimmed = "" orelse trimmed = "." then []
      else
        let
          val parts = splitOnChar (#";", raw)
          fun step (part : string, acc : attr_acc) : attr_acc =
            let
              val p = Ascii.trim part
            in
              if p = "" then acc
              else
                let
                  val pn = String.size p
                  fun findEq i =
                    if i >= pn then NONE
                    else if String.sub (p, i) = #"=" then SOME i
                    else findEq (i + 1)
                in
                  case findEq 0 of
                    NONE =>
                      (case mode of
                         BioError.Strict =>
                           failFormat ("MALFORMED_GFF3_ATTR",
                                       "GFF3 attribute missing '=': '" ^ p ^ "'", SOME lineNo)
                       | BioError.Lenient =>
                           addAttrGrouped (acc, decodeGff3Pct (mode, p, lineNo), [""]))
                  | SOME eqIdx =>
                      let
                        val kRaw = Ascii.trim (String.substring (p, 0, eqIdx))
                        val vRaw = Ascii.trim (String.extract (p, eqIdx + 1, NONE))
                        val () =
                          if kRaw = "" then
                            failFormat ("EMPTY_GFF3_ATTR_KEY", "empty GFF3 attribute key", SOME lineNo)
                          else if mode = BioError.Strict andalso vRaw = "" then
                            failFormat ("EMPTY_GFF3_ATTR_VAL",
                                        "empty GFF3 attribute value for '" ^ kRaw ^ "'", SOME lineNo)
                          else ()
                        val k = decodeGff3Pct (mode, kRaw, lineNo)
                        val rawVals = splitOnChar (#",", vRaw)
                        val vals = List.map (fn v => decodeGff3Pct (mode, v, lineNo)) rawVals
                      in
                        addAttrGrouped (acc, k, vals)
                      end
                end
            end
        in
          finishAttrAcc (List.foldl step emptyAttrAcc parts)
        end
    end

  fun parseGtfAttrs (mode : BioError.parse_mode, raw : string, lineNo : int)
      : (string * string list) list =
    let
      val n = String.size raw
      fun skipWs i = if i < n andalso Ascii.isSpace (String.sub (raw, i)) then skipWs (i + 1) else i
      fun readIdent i =
        let
          fun go j =
            if j < n andalso not (Ascii.isSpace (String.sub (raw, j)))
               andalso String.sub (raw, j) <> #";"
               andalso String.sub (raw, j) <> #"\"" then
              go (j + 1)
            else j
          val e = go i
        in
          (String.substring (raw, i, e - i), e)
        end
      fun readQuoted (i : int) : string * int =
        let
          val cb = CharBuf.new 32
          fun loop j =
            if j >= n then
              failFormat ("UNTERMINATED_GTF_STRING", "unterminated quoted GTF attribute value", SOME lineNo)
            else
              let val c = String.sub (raw, j) in
                if c = #"\"" then (CharBuf.toString cb, j + 1)
                else if c = #"\\" andalso j + 1 < n then
                  (CharBuf.pushChar (cb, String.sub (raw, j + 1)); loop (j + 2))
                else
                  (CharBuf.pushChar (cb, c); loop (j + 1))
              end
        in
          loop (i + 1)
        end
      fun readUnquoted (i : int) : string * int =
        let
          fun go j =
            if j < n andalso String.sub (raw, j) <> #";" andalso not (Ascii.isSpace (String.sub (raw, j))) then
              go (j + 1)
            else j
          val e = go i
        in
          (String.substring (raw, i, e - i), e)
        end
      fun loop (i : int, acc : attr_acc) : attr_acc =
        let val st = skipWs i in
          if st >= n then acc
          else if String.sub (raw, st) = #";" then loop (st + 1, acc)
          else if String.sub (raw, st) = #"#" then acc
          else
            let
              val (k, i1) = readIdent st
              val () =
                if k = "" then
                  failFormat ("INVALID_GTF_ATTR", "expected GTF attribute key", SOME lineNo)
                else ()
              val i2 = skipWs i1
              val (v, i3) =
                if i2 >= n then
                  failFormat ("TRUNCATED_GTF_ATTR", "missing value for GTF attribute '" ^ k ^ "'", SOME lineNo)
                else if String.sub (raw, i2) = #"\"" then
                  readQuoted i2
                else
                  readUnquoted i2
              val i4 = skipWs i3
              val i5 =
                if i4 < n andalso String.sub (raw, i4) = #";" then i4 + 1
                else if i4 >= n then
                  (case mode of
                     BioError.Strict =>
                       failFormat ("MISSING_GTF_SEMICOLON",
                                   "GTF attribute '" ^ k ^ "' missing trailing ';'", SOME lineNo)
                   | BioError.Lenient => i4)
                else
                  failFormat ("MALFORMED_GTF_ATTR",
                              "expected ';' after GTF attribute '" ^ k ^ "'", SOME lineNo)
            in
              loop (i5, addAttrGrouped (acc, k, [v]))
            end
        end
      val trimmed = Ascii.trim raw
    in
      if trimmed = "" orelse trimmed = "." then []
      else finishAttrAcc (loop (0, emptyAttrAcc))
    end

  fun escapeGtfString (s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new n
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i) in
            if c = #"\"" orelse c = #"\\" then
              (CharBuf.pushChar (cb, #"\\"); CharBuf.pushChar (cb, c))
            else
              CharBuf.pushChar (cb, c);
            loop (i + 1)
          end
    in
      loop 0;
      CharBuf.toString cb
    end

  fun formatAttrs (d : dialect, attrs : (string * string list) list) : string =
    case attrs of
      [] => "."
    | _ =>
        (case d of
           Gff3 =>
             let
               fun fmtOne (k, vs) =
                 encodeGff3Value k ^ "=" ^ String.concatWith "," (List.map encodeGff3Value vs)
             in
               String.concatWith ";" (List.map fmtOne attrs)
             end
         | Gtf =>
             let
               val parts =
                 List.concat (List.map (fn (k, vs) =>
                   List.map (fn v => k ^ " \"" ^ escapeGtfString v ^ "\";") vs) attrs)
             in
               if null parts then "." else String.concatWith " " parts
             end)

  (* ---- Directive & Feature Line Parsing ---- *)

  fun isFastaDirective (mode : BioError.parse_mode, line : string) : bool =
    let val t = Ascii.trimRight line in
      t = "##FASTA" orelse Ascii.startsWith {prefix = "##FASTA ", text = t}
      orelse Ascii.startsWith {prefix = "##FASTA\t", text = t}
      orelse (mode = BioError.Lenient andalso String.size t > 0 andalso String.sub (t, 0) = #">")
    end

  fun parseDirectiveLine (line : string, lineNo : int) : directive =
    let
      val t = Ascii.trimRight line
    in
      if t = "###" then SyncMarker
      else
        let
          val body = String.extract (t, 2, NONE)
          val toks = splitWhitespace body
        in
          case toks of
            ["gff-version", ver] => GffVersion ver
          | ["sequence-region", chrom, startStr, endStr] =>
              let
                val () =
                  if chrom = "" then
                    failCoord ("EMPTY_CHROM", "empty sequence-region chrom", SOME lineNo)
                  else ()
                val sp = parseOneClosedSpan (startStr, endStr, lineNo)
              in
                SequenceRegion {chrom = chrom, span = sp}
              end
          | key :: rest =>
              OtherDirective (key, String.concatWith " " rest)
          | [] => OtherDirective ("", "")
        end
    end

  fun parseRecordLine (cfg : read_config, line : string, lineNo : int) : record =
    let
      val () = checkRecordBytes (#limits cfg, line, lineNo)
      val cols =
        case #mode cfg of
          BioError.Strict => splitOnChar (#"\t", line)
        | BioError.Lenient => splitLenientCols line
    in
      case cols of
        [seqid, source, ftype, startStr, endStr, scoreStr, strandStr, phaseStr, attrsStr] =>
          let
            val () =
              if seqid = "" then
                failCoord ("EMPTY_CHROM", "GFF/GTF seqid must not be empty", SOME lineNo)
              else if #mode cfg = BioError.Strict andalso CharVector.exists Ascii.isSpace seqid then
                failCoord ("INVALID_CHROM", "GFF/GTF seqid must not contain whitespace: '" ^ seqid ^ "'", SOME lineNo)
              else if #mode cfg = BioError.Strict andalso source = "" then
                failFormat ("EMPTY_GFF_SOURCE", "GFF/GTF source column must not be empty (use '.')", SOME lineNo)
              else if ftype = "" then
                failFormat ("EMPTY_FEATURE_TYPE", "GFF/GTF feature type must not be empty", SOME lineNo)
              else ()
            val span = parseOneClosedSpan (startStr, endStr, lineNo)
            val score =
              if scoreStr = "." then NONE
              else SOME (parseRealStrict (scoreStr, "score", lineNo))
            val strand = parseStrandStrict (strandStr, lineNo)
            val phase =
              if phaseStr = "." then NONE
              else if phaseStr = "0" then SOME 0
              else if phaseStr = "1" then SOME 1
              else if phaseStr = "2" then SOME 2
              else
                failFormat ("INVALID_GFF_PHASE",
                            "GFF/GTF phase must be 0, 1, 2, or '.', got '" ^ phaseStr ^ "'",
                            SOME lineNo)
            val attrs =
              case #dialect cfg of
                Gff3 => parseGff3Attrs (#mode cfg, attrsStr, lineNo)
              | Gtf => parseGtfAttrs (#mode cfg, attrsStr, lineNo)
            val region = BioCoord.makeRegion {chrom = seqid, span = span, strand = strand}
          in
            {region = region,
             source = source,
             featureType = ftype,
             score = score,
             phase = phase,
             attributes = attrs}
          end
      | _ =>
          failFormat ("INVALID_GFF_COLUMNS",
                      "GFF/GTF record requires 9 columns, got " ^ Int.toString (List.length cols),
                      SOME lineNo)
    end

  (* ---- Whole-Buffer Parse & Format ---- *)

  fun parse (cfg : read_config) (text : string) : {directives : directive list, records : record list} =
    let
      val () = BioLimits.validate (#limits cfg)
      val lines = splitLinesBounded (#limits cfg, text)
      fun loop ([], dirs, recs) = {directives = List.rev dirs, records = List.rev recs}
        | loop ((lineNo, line) :: rest, dirs, recs) =
            let val trimmed = Ascii.trim line in
              if trimmed = "" then
                (case #mode cfg of
                   BioError.Lenient => loop (rest, dirs, recs)
                 | BioError.Strict => loop (rest, dirs, recs))
              else if isFastaDirective (#mode cfg, line) then
                {directives = List.rev dirs, records = List.rev recs}
              else if Ascii.startsWith {prefix = "##", text = line} then
                loop (rest, parseDirectiveLine (line, lineNo) :: dirs, recs)
              else if String.sub (line, 0) = #"#" then
                loop (rest, dirs, recs)
              else
                loop (rest, dirs, parseRecordLine (cfg, line, lineNo) :: recs)
            end
    in
      loop (lines, [], [])
    end

  fun formatDirective (d : directive) : string =
    case d of
      GffVersion ver => "##gff-version " ^ ver ^ "\n"
    | SequenceRegion {chrom, span} =>
        (case BioCoord.toOneClosed span of
           SOME {start, stop} =>
             "##sequence-region " ^ chrom ^ " " ^ formatInt64 start ^ " " ^ formatInt64 stop ^ "\n"
         | NONE =>
             let val p = BioCoord.posToOne (BioCoord.posFromZero (#start (BioCoord.toZeroHalfOpen span))) in
               "##sequence-region " ^ chrom ^ " " ^ formatInt64 p ^ " " ^ formatInt64 p ^ "\n"
             end)
    | SyncMarker => "###\n"
    | OtherDirective (k, v) =>
        if v = "" then "##" ^ k ^ "\n"
        else "##" ^ k ^ " " ^ v ^ "\n"

  fun formatRecordLine (d : dialect, item : record) : string =
    let
      val reg = #region item
      val chrom = BioCoord.regionChrom reg
      val span = BioCoord.regionSpan reg
      val {start = s1, stop = e1} =
        case BioCoord.toOneClosed span of
          SOME x => x
        | NONE =>
            failCoord ("ZERO_LENGTH_GFF_SPAN",
                       "cannot represent zero-length span in 1-based closed GFF/GTF coordinates",
                       NONE)
      val scoreStr = case #score item of SOME sc => formatReal sc | NONE => "."
      val strandStr = Char.toString (BioCoord.strandToChar (BioCoord.regionStrand reg))
      val phaseStr =
        case #phase item of
          NONE => "."
        | SOME p =>
            if p >= 0 andalso p <= 2 then Int.toString p
            else failFormat ("INVALID_GFF_PHASE", "GFF phase must be 0, 1, or 2", NONE)
      val attrStr = formatAttrs (d, #attributes item)
    in
      String.concatWith "\t" [
        chrom, #source item, #featureType item,
        formatInt64 s1, formatInt64 e1,
        scoreStr, strandStr, phaseStr, attrStr
      ] ^ "\n"
    end

  fun format (d : dialect) {directives : directive list, records : record list} : string =
    let
      val cb = CharBuf.new (List.length records * 64)
      val hasVer = List.exists (fn GffVersion _ => true | _ => false) directives
      val () =
        case (d, hasVer) of
          (Gff3, false) => CharBuf.pushString (cb, "##gff-version 3\n")
        | _ => ()
    in
      List.app (fn dir => CharBuf.pushString (cb, formatDirective dir)) directives;
      List.app (fn r => CharBuf.pushString (cb, formatRecordLine (d, r))) records;
      CharBuf.toString cb
    end

  (* ---- Streaming Reader & Writer ---- *)

  fun openReader (cfg : read_config) (src : ByteSource.source) : reader =
    let
      val () = BioLimits.validate (#limits cfg)
      val ar = BioBgzf.openAutoReader (#limits cfg) src
    in
      {cfg = cfg,
       ar = ar,
       lineNo = ref 0,
       atFasta = ref false,
       closed = ref false}
    end
    handle exn => wrapExn exn

  fun nextRecord (r : reader) : record option =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "GFF/GTF reader is closed", NONE)
    else if !(#atFasta r) then
      NONE
    else
      let
        fun loop () =
          case BioBgzf.autoReadLine (#ar r) of
            NONE => NONE
          | SOME line =>
              let
                val () = #lineNo r := !(#lineNo r) + 1
                val ln = !(#lineNo r)
                val trimmed = Ascii.trim line
              in
                if trimmed = "" then loop ()
                else if isFastaDirective (#mode (#cfg r), line) then (#atFasta r := true; NONE)
                else if String.sub (line, 0) = #"#" then loop ()
                else SOME (parseRecordLine (#cfg r, line, ln))
              end
      in
        loop ()
      end
      handle exn => wrapExn exn

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       BioBgzf.autoClose (#ar r))
      handle exn => wrapExn exn

  fun openWriter (d : dialect) (sink : ByteSink.sink) : writer =
    {dialect = d, sink = sink, closed = ref false}

  fun writeRecord (w : writer, item : record) : unit =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "GFF/GTF writer is closed", NONE)
    else
      (ByteSink.writeString (#sink w, formatRecordLine (#dialect w, item))
       handle exn => wrapExn exn)

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      (#closed w := true;
       ByteSink.flush (#sink w);
       ByteSink.close (#sink w))
      handle exn => wrapExn exn

  (* ---- Gene Hierarchy Builder (GFF3 ID/Parent + GTF gene_id/transcript_id) ---- *)

  fun cmpRecRegion (a : record, b : record) : order =
    BioCoord.compareRegion (#region a, #region b)

  fun isGeneType (ft : string) : bool =
    let val lc = Ascii.toLower ft in
      lc = "gene" orelse lc = "pseudogene" orelse lc = "ncrna_gene"
      orelse lc = "transposable_element_gene"
    end

  fun isTranscriptType (ft : string) : bool =
    let val lc = Ascii.toLower ft in
      lc = "mrna" orelse lc = "transcript" orelse lc = "lnc_rna" orelse lc = "ncrna"
      orelse lc = "rrna" orelse lc = "trna" orelse lc = "mirna" orelse lc = "snrna"
      orelse lc = "snorna" orelse lc = "primary_transcript" orelse lc = "pseudogenic_transcript"
    end

  fun isExonType (ft : string) : bool = Ascii.toLower ft = "exon"
  fun isCdsType (ft : string) : bool = Ascii.toLower ft = "cds"

  fun isUtr5Type (ft : string) : bool =
    let val lc = Ascii.toLower ft in
      lc = "five_prime_utr" orelse lc = "5utr" orelse lc = "5_prime_utr"
    end

  fun isUtr3Type (ft : string) : bool =
    let val lc = Ascii.toLower ft in
      lc = "three_prime_utr" orelse lc = "3utr" orelse lc = "3_prime_utr"
    end

  fun featureNameOpt (r : record) : string option =
    case attrFirst (r, "Name") of
      SOME n => SOME n
    | NONE =>
        (case attrFirst (r, "gene_name") of
           SOME n => SOME n
         | NONE => attrFirst (r, "gene"))

  fun unionSpanOfRecords (recs : record list) : BioCoord.region =
    case recs of
      [] => failFormat ("EMPTY_GENE_GROUP", "cannot synthesize region from empty record list", NONE)
    | first :: rest =>
        let
          val chrom = BioCoord.regionChrom (#region first)
          val strand = BioCoord.regionStrand (#region first)
          val {start = s0, stop = e0} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region first))
          fun foldRec (r : record, (mn, mx)) =
            let val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region r)) in
              (Int64.min (mn, start), Int64.max (mx, stop))
            end
          val (mn, mx) = List.foldl foldRec (s0, e0) rest
          val sp = BioCoord.fromZeroHalfOpen {start = mn, stop = mx}
        in
          BioCoord.makeRegion {chrom = chrom, span = sp, strand = strand}
        end

  fun buildGtfModels (lim : BioLimits.limits, recs : record list) : gene_model list =
    let
      fun checkDepth (d : int) : unit =
        case #maxTreeDepth lim of
          NONE => ()
        | SOME maxD =>
            if d > maxD then
              failLimit ("TREE_DEPTH_EXCEEDED",
                         "GTF hierarchy depth (" ^ Int.toString d ^
                         ") exceeds maxTreeDepth (" ^ Int.toString maxD ^ ")",
                         NONE)
            else ()
      (* Group by gene_id, preserving encounter order *)
      val geneOrder = ref ([] : string list)
      val geneFeatMap = ref (StringMap.empty : record StringMap.map)
      val geneRecsMap = ref (StringMap.empty : record list StringMap.map)
      val txOrderByGene = ref (StringMap.empty : string list StringMap.map)
      val txFeatMap = ref (StringMap.empty : record StringMap.map)
      val txChildrenMap = ref (StringMap.empty : record list StringMap.map)

      fun addGeneSeen gid =
        if StringMap.member (!geneRecsMap, gid) then ()
        else
          (geneOrder := gid :: !geneOrder;
           geneRecsMap := StringMap.insert (!geneRecsMap, gid, []);
           txOrderByGene := StringMap.insert (!txOrderByGene, gid, []))

      fun addTxSeen (gid, tid) =
        let
          val existing = case StringMap.find (!txOrderByGene, gid) of SOME xs => xs | NONE => []
        in
          if StringMap.member (!txChildrenMap, tid) then ()
          else
            (txOrderByGene := StringMap.insert (!txOrderByGene, gid, tid :: existing);
             txChildrenMap := StringMap.insert (!txChildrenMap, tid, []))
        end

      fun processRec (r : record) : unit =
        let
          val gidOpt = attrFirst (r, "gene_id")
          val tidOpt = attrFirst (r, "transcript_id")
        in
          case gidOpt of
            NONE => ()
          | SOME gid =>
              let
                val () = addGeneSeen gid
                val prevG = case StringMap.find (!geneRecsMap, gid) of SOME xs => xs | NONE => []
                val () = geneRecsMap := StringMap.insert (!geneRecsMap, gid, r :: prevG)
              in
                if isGeneType (#featureType r) then
                  (case StringMap.find (!geneFeatMap, gid) of
                     NONE => geneFeatMap := StringMap.insert (!geneFeatMap, gid, r)
                   | SOME _ => ())
                else
                  case tidOpt of
                    NONE => ()
                  | SOME tid =>
                      let
                        val () = addTxSeen (gid, tid)
                      in
                        if isTranscriptType (#featureType r) then
                          (case StringMap.find (!txFeatMap, tid) of
                             NONE => txFeatMap := StringMap.insert (!txFeatMap, tid, r)
                           | SOME _ => ())
                        else
                          let
                            val prevT = case StringMap.find (!txChildrenMap, tid) of SOME xs => xs | NONE => []
                          in
                            txChildrenMap := StringMap.insert (!txChildrenMap, tid, r :: prevT)
                          end
                      end
              end
        end

      val () = List.app processRec recs

      fun buildTx (gid : string) (tid : string) : transcript =
        let
          val children = List.rev (case StringMap.find (!txChildrenMap, tid) of SOME xs => xs | NONE => [])
          val txFeat =
            case StringMap.find (!txFeatMap, tid) of
              SOME f => f
            | NONE =>
                {region = unionSpanOfRecords children,
                 source = case children of c :: _ => #source c | [] => "GTF",
                 featureType = "transcript",
                 score = NONE,
                 phase = NONE,
                 attributes = [("gene_id", [gid]), ("transcript_id", [tid])]}
          val exons = VectorSort.sort cmpRecRegion (Vector.fromList (List.filter (fn c => isExonType (#featureType c)) children))
          val cds = VectorSort.sort cmpRecRegion (Vector.fromList (List.filter (fn c => isCdsType (#featureType c)) children))
          val utr5 = VectorSort.sort cmpRecRegion (Vector.fromList (List.filter (fn c => isUtr5Type (#featureType c)) children))
          val utr3 = VectorSort.sort cmpRecRegion (Vector.fromList (List.filter (fn c => isUtr3Type (#featureType c)) children))
          fun vecToList v = Vector.foldr (op ::) [] v
        in
          {id = tid,
           parentGeneId = SOME gid,
           feature = txFeat,
           exons = vecToList exons,
           cds = vecToList cds,
           utr5 = vecToList utr5,
           utr3 = vecToList utr3}
        end

      fun buildGene (gid : string) : gene_model =
        let
          val () = checkDepth 1
          val allRecs = List.rev (case StringMap.find (!geneRecsMap, gid) of SOME xs => xs | NONE => [])
          val gFeat =
            case StringMap.find (!geneFeatMap, gid) of
              SOME f => f
            | NONE =>
                {region = unionSpanOfRecords allRecs,
                 source = case allRecs of c :: _ => #source c | [] => "GTF",
                 featureType = "gene",
                 score = NONE,
                 phase = NONE,
                 attributes = [("gene_id", [gid])]}
          val tids = List.rev (case StringMap.find (!txOrderByGene, gid) of SOME xs => xs | NONE => [])
          val () = if null tids then () else checkDepth 2
          val txs = List.map (fn tid =>
            let val tx = buildTx gid tid in
              if null (#exons tx) andalso null (#cds tx) andalso null (#utr5 tx) andalso null (#utr3 tx) then ()
              else checkDepth 3;
              tx
            end) tids
        in
          {id = gid,
           name = featureNameOpt gFeat,
           feature = gFeat,
           transcripts = txs}
        end
    in
      List.map buildGene (List.rev (!geneOrder))
    end

  fun buildGff3Models (lim : BioLimits.limits, recs : record list) : gene_model list =
    let
      val n = List.length recs
      val recVec = Vector.fromList recs

      (* Map ID -> list of record indices (usually 1, though discontinuous features share ID) *)
      val idToIndices = ref (StringMap.empty : int list StringMap.map)
      val () =
        let
          fun reg (i : int) =
            if i >= n then ()
            else
              let
                val r = Vector.sub (recVec, i)
                val () =
                  case attrFirst (r, "ID") of
                    NONE => ()
                  | SOME id =>
                      let
                        val prev = case StringMap.find (!idToIndices, id) of SOME xs => xs | NONE => []
                      in
                        idToIndices := StringMap.insert (!idToIndices, id, i :: prev)
                      end
              in
                reg (i + 1)
              end
        in
          reg 0
        end

      (* Cycle detection and hierarchy depth check across ALL Parent edges *)
      (* color: 0 = unvisited, 1 = visiting, 2 = visited; depthArr stores max upward chain length *)
      val color = Array.array (n, 0)
      val depthArr = Array.array (n, 1)
      val maxDepthOpt = #maxTreeDepth lim

      fun checkDepth (d : int) : unit =
        case maxDepthOpt of
          NONE => ()
        | SOME maxD =>
            if d > maxD then
              failLimit ("TREE_DEPTH_EXCEEDED",
                         "GFF3 hierarchy depth (" ^ Int.toString d ^
                         ") exceeds maxTreeDepth (" ^ Int.toString maxD ^ ")",
                         NONE)
            else ()

      datatype dfs_frame =
          DfsEnter of int * int
        | DfsExit of int * int list

      fun runDfsFrom (startIdx : int) : unit =
        let
          fun loop ([] : dfs_frame list) : unit = ()
            | loop (DfsEnter (idx, stackDepth) :: rest) =
                let
                  val () = checkDepth stackDepth
                  val c = Array.sub (color, idx)
                in
                  if c = 1 then
                    failFormat ("CYCLIC_GFF_PARENT",
                                "cyclic Parent relationship detected in GFF3 features",
                                NONE)
                  else if c = 2 then
                    (checkDepth (stackDepth + Array.sub (depthArr, idx) - 1);
                     loop rest)
                  else
                    let
                      val () = Array.update (color, idx, 1)
                      val r = Vector.sub (recVec, idx)
                      val parents = attrValues (r, "Parent")
                      val pIdxs =
                        List.foldl (fn (pid, acc) =>
                          case StringMap.find (!idToIndices, pid) of
                            NONE => acc
                          | SOME xs => List.foldl (fn (p, a) => p :: a) acc xs) [] parents
                      val nextStack =
                        List.foldr (fn (pIdx, acc) => DfsEnter (pIdx, stackDepth + 1) :: acc)
                                   (DfsExit (idx, pIdxs) :: rest) pIdxs
                    in
                      loop nextStack
                    end
                end
            | loop (DfsExit (idx, pIdxs) :: rest) =
                let
                  val maxParentDepth =
                    List.foldl (fn (pIdx, m) => Int.max (m, Array.sub (depthArr, pIdx))) 0 pIdxs
                  val myDepth = 1 + maxParentDepth
                  val () = checkDepth myDepth
                  val () = Array.update (depthArr, idx, myDepth)
                  val () = Array.update (color, idx, 2)
                in
                  loop rest
                end
        in
          loop [DfsEnter (startIdx, 1)]
        end

      val () =
        let
          fun loop i =
            if i >= n then ()
            else
              (if Array.sub (color, i) = 0 then runDfsFrom i else ();
               loop (i + 1))
        in
          loop 0
        end

      (* Classify genes, transcripts, and child exon/CDS/UTR records *)
      val geneOrder = ref ([] : string list)
      val geneRecMap = ref (StringMap.empty : record StringMap.map)
      val txOrder = ref ([] : string list)
      val txRecMap = ref (StringMap.empty : record StringMap.map)
      val txParentMap = ref (StringMap.empty : string StringMap.map)
      val txChildren = ref (StringMap.empty : record list StringMap.map)
      val geneChildrenTx = ref (StringMap.empty : string list StringMap.map)

      fun addGene (gid : string, r : record) : unit =
        if StringMap.member (!geneRecMap, gid) then ()
        else
          (geneOrder := gid :: !geneOrder;
           geneRecMap := StringMap.insert (!geneRecMap, gid, r);
           geneChildrenTx := StringMap.insert (!geneChildrenTx, gid, []))

      fun addTx (tid : string, r : record, pgidOpt : string option) : unit =
        (if StringMap.member (!txRecMap, tid) then ()
         else
           (txOrder := tid :: !txOrder;
            txRecMap := StringMap.insert (!txRecMap, tid, r);
            txChildren := StringMap.insert (!txChildren, tid, []));
         case pgidOpt of
           NONE => ()
         | SOME gid =>
             if StringMap.member (!txParentMap, tid) then ()
             else
               (txParentMap := StringMap.insert (!txParentMap, tid, gid);
                if StringMap.member (!geneChildrenTx, gid) then
                  let val prev = case StringMap.find (!geneChildrenTx, gid) of SOME xs => xs | NONE => [] in
                    geneChildrenTx := StringMap.insert (!geneChildrenTx, gid, tid :: prev)
                  end
                else ()))

      (* Pass 1: register explicit genes *)
      val () =
        Vector.app (fn r =>
          if isGeneType (#featureType r) then
            case attrFirst (r, "ID") of
              SOME gid => addGene (gid, r)
            | NONE => ()
          else ()) recVec

      (* Iterative helper: find ancestor gene ID if any (stack-safe on deep hierarchies) *)
      fun findFirstAncestorGene (initialPids : string list, initialSeen : StringSet.set) : string option =
        let
          fun loop ([] : string list, _ : StringSet.set) : string option = NONE
            | loop (pid :: rest, seen) =
                if StringMap.member (!geneRecMap, pid) then SOME pid
                else if StringSet.member (seen, pid) then loop (rest, seen)
                else
                  let val seen' = StringSet.add (seen, pid) in
                    case StringMap.find (!idToIndices, pid) of
                      SOME (idx :: _) =>
                        let
                          val r = Vector.sub (recVec, idx)
                          val nextWork = List.foldr (op ::) rest (attrValues (r, "Parent"))
                        in
                          loop (nextWork, seen')
                        end
                    | _ => loop (rest, seen')
                  end
        in
          loop (initialPids, initialSeen)
        end

      (* Pass 2: register explicit transcripts *)
      val () =
        Vector.app (fn r =>
          let
            val ft = #featureType r
            val parents = attrValues (r, "Parent")
          in
            if not (isGeneType ft)
               andalso (isTranscriptType ft
                        orelse (not (isExonType ft) andalso not (isCdsType ft)
                                andalso not (isUtr5Type ft) andalso not (isUtr3Type ft)
                                andalso List.exists (fn p => StringMap.member (!geneRecMap, p)) parents)) then
              case attrFirst (r, "ID") of
                SOME tid =>
                  let val pgid = findFirstAncestorGene (parents, StringSet.empty) in
                    addTx (tid, r, pgid)
                  end
              | NONE => ()
            else ()
          end) recVec

      (* Pass 3: attach exon/CDS/UTR children to parent transcripts (or synthetic transcript/gene) *)
      val () =
        Vector.app (fn r =>
          let
            val ft = #featureType r
          in
            if isExonType ft orelse isCdsType ft orelse isUtr5Type ft orelse isUtr3Type ft then
              let
                val parents = attrValues (r, "Parent")
                fun attachToPid pid =
                  if StringMap.member (!txRecMap, pid) then
                    let val prev = case StringMap.find (!txChildren, pid) of SOME xs => xs | NONE => [] in
                      txChildren := StringMap.insert (!txChildren, pid, r :: prev)
                    end
                  else if StringMap.member (!geneRecMap, pid) then
                    let
                      val synTid = pid ^ ":tx"
                      val gRec = valOf (StringMap.find (!geneRecMap, pid))
                      val () =
                        if not (StringMap.member (!txRecMap, synTid)) then
                          addTx (synTid,
                                 {region = #region gRec, source = #source r, featureType = "transcript",
                                  score = NONE, phase = NONE,
                                  attributes = [("ID", [synTid]), ("Parent", [pid])]},
                                 SOME pid)
                        else ()
                      val prev = case StringMap.find (!txChildren, synTid) of SOME xs => xs | NONE => []
                    in
                      txChildren := StringMap.insert (!txChildren, synTid, r :: prev)
                    end
                  else
                    (case StringMap.find (!idToIndices, pid) of
                       SOME (idx :: _) =>
                         let
                           val pRec = Vector.sub (recVec, idx)
                           val pgid = findFirstAncestorGene (attrValues (pRec, "Parent"), StringSet.empty)
                         in
                           addTx (pid, pRec, pgid);
                           let val prev = case StringMap.find (!txChildren, pid) of SOME xs => xs | NONE => [] in
                             txChildren := StringMap.insert (!txChildren, pid, r :: prev)
                           end
                         end
                     | _ => ())
              in
                List.app attachToPid parents
              end
            else ()
          end) recVec

      fun vecToList v = Vector.foldr (op ::) [] v

      fun makeTx (tid : string) : transcript =
        let
          val tFeat = valOf (StringMap.find (!txRecMap, tid))
          val pgid = StringMap.find (!txParentMap, tid)
          val children = List.rev (case StringMap.find (!txChildren, tid) of SOME xs => xs | NONE => [])
          val exons = vecToList (VectorSort.sort cmpRecRegion (Vector.fromList (List.filter (fn c => isExonType (#featureType c)) children)))
          val cds = vecToList (VectorSort.sort cmpRecRegion (Vector.fromList (List.filter (fn c => isCdsType (#featureType c)) children)))
          val utr5 = vecToList (VectorSort.sort cmpRecRegion (Vector.fromList (List.filter (fn c => isUtr5Type (#featureType c)) children)))
          val utr3 = vecToList (VectorSort.sort cmpRecRegion (Vector.fromList (List.filter (fn c => isUtr3Type (#featureType c)) children)))
        in
          {id = tid,
           parentGeneId = pgid,
           feature = tFeat,
           exons = exons,
           cds = cds,
           utr5 = utr5,
           utr3 = utr3}
        end

      val explicitGenes =
        List.map (fn gid =>
          let
            val gFeat = valOf (StringMap.find (!geneRecMap, gid))
            val tids = List.rev (case StringMap.find (!geneChildrenTx, gid) of SOME xs => xs | NONE => [])
          in
            {id = gid,
             name = featureNameOpt gFeat,
             feature = gFeat,
             transcripts = List.map makeTx tids}
          end) (List.rev (!geneOrder))

      (* Include orphan transcripts that had no parent gene by wrapping in synthetic gene_model *)
      val orphanTids =
        List.filter (fn tid =>
          case StringMap.find (!txParentMap, tid) of
            NONE => true
          | SOME gid => not (StringMap.member (!geneRecMap, gid))) (List.rev (!txOrder))

      val orphanGenes =
        List.map (fn tid =>
          let
            val tx = makeTx tid
            val synGid =
              case #parentGeneId tx of
                SOME gid => gid
              | NONE => tid
            val tFeat = #feature tx
            val gFeat = {
              region = #region tFeat,
              source = #source tFeat,
              featureType = "gene",
              score = NONE,
              phase = NONE,
              attributes = [("ID", [synGid])]
            }
          in
            {id = synGid,
             name = featureNameOpt tFeat,
             feature = gFeat,
             transcripts = [tx]}
          end) orphanTids
    in
      explicitGenes @ orphanGenes
    end

  fun buildGeneModels (lim : BioLimits.limits) (recs : record list) : gene_model list =
    let
      val () = BioLimits.validate lim
      val hasGff3 =
        List.exists (fn r =>
          Option.isSome (attrFirst (r, "ID")) orelse Option.isSome (attrFirst (r, "Parent"))) recs
      val hasGtf =
        List.exists (fn r =>
          Option.isSome (attrFirst (r, "gene_id")) orelse Option.isSome (attrFirst (r, "transcript_id"))) recs
    in
      if hasGff3 then buildGff3Models (lim, recs)
      else if hasGtf then buildGtfModels (lim, recs)
      else buildGff3Models (lim, recs)
    end

  (* ---- Transcript & CDS Sequence Extraction ---- *)

  fun resolveStrand (tx : transcript, segs : record list) : BioCoord.strand =
    case BioCoord.regionStrand (#region (#feature tx)) of
      BioCoord.Plus => BioCoord.Plus
    | BioCoord.Minus => BioCoord.Minus
    | BioCoord.Unstranded =>
        (case segs of
           s :: _ =>
             (case BioCoord.regionStrand (#region s) of
                BioCoord.Minus => BioCoord.Minus
              | _ => BioCoord.Plus)
         | [] => BioCoord.Plus)

  fun fetchForwardSegment (fasta : BioFasta.indexed, r : record) : BioSeq.seq =
    let
      val reg = #region r
      val fwdReg = BioCoord.makeRegion {
        chrom = BioCoord.regionChrom reg,
        span = BioCoord.regionSpan reg,
        strand = BioCoord.Plus
      }
    in
      BioFasta.fetch (fasta, fwdReg)
    end

  fun extractTranscriptSeq (fasta : BioFasta.indexed, tx : transcript) : BioSeq.seq =
    let
      val sorted = Vector.foldr (op ::) [] (VectorSort.sort cmpRecRegion (Vector.fromList (#exons tx)))
      val strand = resolveStrand (tx, sorted)
    in
      case sorted of
        [] => BioSeq.fromString BioSeq.Dna ""
      | _ =>
          let
            val parts = List.map (fn r => fetchForwardSegment (fasta, r)) sorted
            val alpha = BioSeq.alphabetOf (hd parts)
            val joined = BioSeq.concat (alpha, parts)
          in
            case strand of
              BioCoord.Minus => BioSeq.reverseComplement joined
            | _ => joined
          end
    end

  fun extractCdsSeq (fasta : BioFasta.indexed, tx : transcript) : BioSeq.seq =
    let
      val sorted = Vector.foldr (op ::) [] (VectorSort.sort cmpRecRegion (Vector.fromList (#cds tx)))
      val strand = resolveStrand (tx, sorted)
    in
      case sorted of
        [] => BioSeq.fromString BioSeq.Dna ""
      | _ =>
          let
            val ordered =
              case strand of
                BioCoord.Minus => List.rev sorted
              | _ => sorted
            val firstPhase =
              case #phase (hd ordered) of
                NONE => 0
              | SOME p =>
                  if p >= 0 andalso p <= 2 then p
                  else failFormat ("INVALID_GFF_PHASE", "CDS phase must be 0, 1, or 2", NONE)
            val parts = List.map (fn r => fetchForwardSegment (fasta, r)) sorted
            val alpha = BioSeq.alphabetOf (hd parts)
            val joined = BioSeq.concat (alpha, parts)
            val oriented =
              case strand of
                BioCoord.Minus => BioSeq.reverseComplement joined
              | _ => joined
            val len = BioSeq.length oriented
          in
            if firstPhase = 0 then oriented
            else if firstPhase > len then
              failCoord ("PHASE_EXCEEDS_CDS_LEN",
                         "initial CDS phase (" ^ Int.toString firstPhase ^
                         ") exceeds spliced CDS length (" ^ Int.toString len ^ ")",
                         NONE)
            else
              BioSeq.slice (oriented, firstPhase, len - firstPhase)
          end
    end

  (* ---- BioInterval & Tabix Bridges ---- *)

  fun toEntries (recs : record list) : record BioInterval.entry list =
    List.map (fn r => {region = #region r, data = r}) recs

  fun queryTabix (cfg : read_config)
                 {source : ByteSource.source, index : BioIndex.tbi, region : BioCoord.region}
      : record list =
    let
      val () = BioLimits.validate (#limits cfg)
      val chrom = BioCoord.regionChrom region
      val span = BioCoord.regionSpan region
      val chunks = BioIndex.queryTbi (index, chrom, span)
    in
      if null chunks then []
      else
        let
          val bgzf = BioBgzf.openReader (#limits cfg) source
          val metaCh = #metaChar index
          val acc = ref ([] : record list)
          val lineNo = ref 0
          val hitFasta = ref false
          fun readChunk ({start, stop} : BioIndex.chunk) : unit =
            if !hitFasta then ()
            else
              let
                val () = BioBgzf.seekVoffset (bgzf, start)
                fun loop () =
                  if !hitFasta then ()
                  else if BioBgzf.compareVoffset (BioBgzf.currentVoffset bgzf, stop) <> LESS then ()
                  else
                    case BioBgzf.readLine bgzf of
                      NONE => ()
                    | SOME line =>
                        let
                          val () = lineNo := !lineNo + 1
                          val trimmed = Ascii.trim line
                        in
                          if trimmed = "" then loop ()
                          else if isFastaDirective (#mode cfg, line) then hitFasta := true
                          else if String.sub (line, 0) = #"#" orelse String.sub (line, 0) = metaCh then loop ()
                          else
                            let
                              val recItem = parseRecordLine (cfg, line, !lineNo)
                            in
                              if BioCoord.regionOverlaps {strandAware = false} (#region recItem, region) then
                                acc := recItem :: !acc
                              else ();
                              loop ()
                            end
                        end
              in
                loop ()
              end
        in
          (List.app readChunk chunks;
           BioBgzf.closeReader bgzf;
           List.rev (!acc))
          handle exn => (BioBgzf.closeReader bgzf handle _ => (); raise exn)
        end
    end
    handle exn => wrapExn exn
end
