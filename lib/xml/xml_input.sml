(* Internal XML Appendix F byte sniffer, XMLDecl / TextDecl parser, and
   streaming section 2.11 EOL normalizer for lib/xml (docs/plans/lib/xml.md,
   M4). Private to lib/xml via library.build exports. *)
structure XmlInput =
struct
  datatype decl_kind = DocDecl | ExtDecl

  type decl_info = {
    hasDecl : bool,
    version : XmlName.version,
    encoding : string option,
    standalone : bool option
  }

  fun contextOf stack =
    case stack of
      [] => NONE
    | xs => SOME ("in entity " ^ String.concatWith " -> " xs)

  fun mkError (cat, code, msg, source, pos, stack) =
    XmlPos.XmlError {
      category = cat,
      code = code,
      message = msg,
      span = SourcePos.spanAt (source, pos),
      context = contextOf stack
    }

  (* Validate XML [81] EncName ::= [A-Za-z] ([A-Za-z0-9._] | '-')* *)
  fun isValidEncName s =
    let
      val n = size s
      fun isStart c =
        (c >= #"A" andalso c <= #"Z") orelse (c >= #"a" andalso c <= #"z")
      fun isCont c =
        isStart c orelse (c >= #"0" andalso c <= #"9")
        orelse c = #"." orelse c = #"_" orelse c = #"-"
      fun loop i =
        if i >= n then true
        else isCont (String.sub (s, i)) andalso loop (i + 1)
    in
      n > 0 andalso isStart (String.sub (s, 0)) andalso loop 1
    end

  val isAsciiDigit = Ascii.isDigit

  fun isValidVersionNum s =
    let
      val n = size s
      fun digits i =
        if i >= n then true
        else isAsciiDigit (String.sub (s, i)) andalso digits (i + 1)
    in
      n >= 3 andalso String.sub (s, 0) = #"1" andalso String.sub (s, 1) = #"."
      andalso digits 2
    end

  fun resolveVersion (vmode, vstr, source, pos, stack) =
    if not (isValidVersionNum vstr) then
      raise mkError (XmlPos.WellFormedness, "WFC-VERSION",
        "invalid XML version number '" ^ vstr ^ "'", source, pos, stack)
    else
      case vmode of
        XmlConfig.Auto =>
          if vstr = "1.0" then XmlName.V1_0
          else if vstr = "1.1" then XmlName.V1_1
          else
            raise mkError (XmlPos.WellFormedness, "WFC-VERSION",
              "unsupported XML version '" ^ vstr ^ "' (expected 1.0 or 1.1)",
              source, pos, stack)
      | XmlConfig.Strict1_0_5e => XmlName.V1_0
      | XmlConfig.Force1_0 =>
          if vstr = "1.0" then XmlName.V1_0
          else
            raise mkError (XmlPos.WellFormedness, "WFC-VERSION",
              "XML version '" ^ vstr ^ "' rejected under Force1_0",
              source, pos, stack)
      | XmlConfig.Force1_1 =>
          if vstr = "1.1" then XmlName.V1_1
          else
            raise mkError (XmlPos.WellFormedness, "WFC-VERSION",
              "XML version '" ^ vstr ^ "' rejected under Force1_1",
              source, pos, stack)

  fun defaultVersion (vmode, kind, source, pos, stack) =
    case (vmode, kind) of
      (XmlConfig.Force1_1, DocDecl) =>
        raise mkError (XmlPos.WellFormedness, "WFC-XMLDECL-1.1",
          "XML 1.1 document requires an XML declaration", source, pos, stack)
    | _ => XmlName.V1_0

  (* Parse strict XMLDecl ([23]) or TextDecl ([77]) from the ASCII/UTF-8 string
     starting right at "<?xml" and ending at "?>". Returns (decl_info, endIdx)
     where endIdx is the index right after "?>". *)
  fun parseDeclString (s : string, kind : decl_kind, vmode : XmlConfig.version_mode,
                       source : string option, pos : XmlPos.pos, stack : string list)
      : decl_info * int =
    let
      val n = size s
      fun fail code msg = raise mkError (XmlPos.WellFormedness, code, msg, source, pos, stack)
      fun isS c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun skipS i =
        if i < n andalso isS (String.sub (s, i)) then skipS (i + 1) else i
      fun startsAt (i, lit) =
        let val m = size lit
        in i + m <= n andalso String.substring (s, i, m) = lit end
      fun readEq i =
        let val i1 = skipS i
        in
          if i1 < n andalso String.sub (s, i1) = #"=" then skipS (i1 + 1)
          else fail "WFC-XMLDECL" "expected '=' in XML/text declaration"
        end
      fun readQuoted i =
        if i >= n then fail "WFC-XMLDECL" "expected quote in XML/text declaration"
        else
          let
            val q = String.sub (s, i)
            val () =
              if q <> #"\"" andalso q <> #"'" then
                fail "WFC-XMLDECL" "expected '\"' or ''' in XML/text declaration"
              else ()
            fun scan j =
              if j >= n then fail "WFC-XMLDECL" "unterminated value in XML/text declaration"
              else if String.sub (s, j) = q then (String.substring (s, i + 1, j - (i + 1)), j + 1)
              else scan (j + 1)
          in
            scan (i + 1)
          end

      (* Caller ensures s starts with "<?xml" followed by S. *)
      val i0 = skipS 5

      (* Optional or required VersionInfo *)
      val (verOpt, i1) =
        if startsAt (i0, "version") then
          let
            val iEq = readEq (i0 + 7)
            val (vstr, iAfter) = readQuoted iEq
            val v = resolveVersion (vmode, vstr, source, pos, stack)
          in
            (SOME v, iAfter)
          end
        else
          case kind of
            DocDecl => fail "WFC-XMLDECL" "XML declaration requires 'version'"
          | ExtDecl => (NONE, i0)

      (* Require whitespace before next pseudo-attribute if present *)
      fun nextAttr (prevIdx, hadPrev) =
        let val iSp = skipS prevIdx
        in (iSp, not hadPrev orelse iSp > prevIdx) end

      (* Optional (DocDecl) or required (ExtDecl) EncodingDecl *)
      val (i2cand, okSp1) = nextAttr (i1, isSome verOpt)
      val (encOpt, i2) =
        if startsAt (i2cand, "encoding") then
          if not okSp1 then
            fail "WFC-XMLDECL" "missing whitespace before 'encoding' in declaration"
          else
            let
              val iEq = readEq (i2cand + 8)
              val (estr, iAfter) = readQuoted iEq
            in
              if not (isValidEncName estr) then
                raise mkError (XmlPos.Encoding, "ENC-NAME",
                  "invalid XML encoding name '" ^ estr ^ "'", source, pos, stack)
              else
                (SOME estr, iAfter)
            end
        else
          case kind of
            DocDecl => (NONE, i1)
          | ExtDecl => fail "WFC-TEXTDECL" "text declaration requires 'encoding'"

      (* Optional SDDecl (DocDecl ONLY) *)
      val (i3cand, okSp2) = nextAttr (i2, isSome verOpt orelse isSome encOpt)
      val (sdOpt, i3) =
        if startsAt (i3cand, "standalone") then
          case kind of
            ExtDecl => fail "WFC-TEXTDECL" "'standalone' is forbidden in an external text declaration"
          | DocDecl =>
              if not okSp2 then
                fail "WFC-XMLDECL" "missing whitespace before 'standalone' in XML declaration"
              else
                let
                  val iEq = readEq (i3cand + 10)
                  val (sdstr, iAfter) = readQuoted iEq
                in
                  if sdstr = "yes" then (SOME true, iAfter)
                  else if sdstr = "no" then (SOME false, iAfter)
                  else fail "WFC-XMLDECL" "standalone value must be 'yes' or 'no'"
                end
        else
          (NONE, i2)

      val iEnd = skipS i3
      val () =
        if not (startsAt (iEnd, "?>")) then
          fail "WFC-XMLDECL" "malformed XML/text declaration (expected '?>')"
        else ()

      val finalVer =
        case verOpt of
          SOME v => v
        | NONE => XmlName.V1_0
    in
      ({hasDecl = true, version = finalVer, encoding = encOpt, standalone = sdOpt}, iEnd + 2)
    end

  (* Advance position across an ASCII declaration string (with XML 1.0 EOLs). *)
  fun advancePosDecl (pos : XmlPos.pos, s : string, startByteLen : int) : XmlPos.pos =
    let
      val n = size s
      fun loop (i, line, col) =
        if i >= n then
          {byteOffset = IntInf.+ (#byteOffset pos, IntInf.fromInt startByteLen),
           bitOffset = 0, line = line, column = col}
        else
          let val c = String.sub (s, i)
          in
            if c = #"\r" then
              if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then
                loop (i + 2, line + 1, 1)
              else
                loop (i + 1, line + 1, 1)
            else if c = #"\n" then
              loop (i + 1, line + 1, 1)
            else
              loop (i + 1, line, col + 1)
          end
    in
      loop (0, #line pos, #column pos)
    end

  (* Normalize EOLs (XML section 2.11) and verify every Unicode scalar value
     satisfies [2] Char and is not a [2a] RestrictedChar (in XML 1.1).
     Returns (normalizedUtf8, nextPendingCR, nextPos). *)
  fun normalizeAndValidateChunk (ver : XmlName.version, pendingCR : bool, s : string,
                                 source : string option, pos : XmlPos.pos, stack : string list)
      : string * bool * XmlPos.pos =
    let
      val n = size s

      (* Ultra-fast scan: check if chunk is pure valid ASCII with no \r and
         no pendingCR, in which case we return s directly with zero allocation. *)
      fun fastScan (i, line, col) =
        if i >= n then SOME (line, col)
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if (b >= 0x20 andalso b <= 0x7E) orelse b = 0x09 then
              fastScan (i + 1, line, col + 1)
            else if b = 0x0A then
              fastScan (i + 1, line + 1, 1)
            else NONE
          end
    in
      case (pendingCR, fastScan (0, #line pos, #column pos)) of
        (false, SOME (endLine, endCol)) =>
          (s, false, {byteOffset = IntInf.+ (#byteOffset pos, IntInf.fromInt n),
                      bitOffset = 0, line = endLine, column = endCol})
      | _ =>
        let
          val chunksRev = ref ([] : string list)
          fun emitSlice (a, b) =
            if b > a then chunksRev := String.substring (s, a, b - a) :: !chunksRev else ()
          fun emitStr t = chunksRev := t :: !chunksRev

          fun checkCp (cp, curOff, curLine, curCol) =
            if not (XmlName.isChar (ver, cp)) then
              raise mkError (XmlPos.WellFormedness, "WFC-CHAR",
                "illegal XML character U+" ^ Int.fmt StringCvt.HEX cp,
                source, {byteOffset = IntInf.+ (#byteOffset pos, IntInf.fromInt curOff),
                         bitOffset = 0, line = curLine, column = curCol}, stack)
            else if XmlName.isRestrictedChar (ver, cp) then
              raise mkError (XmlPos.WellFormedness, "WFC-RESTRICTED-CHAR",
                "XML 1.1 RestrictedChar U+" ^ Int.fmt StringCvt.HEX cp ^
                " may appear only as a character reference",
                source, {byteOffset = IntInf.+ (#byteOffset pos, IntInf.fromInt curOff),
                         bitOffset = 0, line = curLine, column = curCol}, stack)
            else ()

          fun loop (i, segStart, pendCR, line, col) =
            if i >= n then
              (emitSlice (segStart, n);
               (String.concat (List.rev (!chunksRev)), pendCR,
                {byteOffset = IntInf.+ (#byteOffset pos, IntInf.fromInt n),
                 bitOffset = 0, line = line, column = col}))
            else
              let val b = Char.ord (String.sub (s, i))
              in
                if pendCR then
                  (* Previous byte was \r (already emitted as \n). *)
                  if b = 0x0A then
                    (* Absorb \n after \r *)
                    loop (i + 1, i + 1, false, line, col)
                  else if ver = XmlName.V1_1 andalso b = 0xC2 andalso i + 1 < n
                          andalso Char.ord (String.sub (s, i + 1)) = 0x85 then
                    (* Absorb U+0085 NEL after \r in XML 1.1 *)
                    loop (i + 2, i + 2, false, line, col)
                  else
                    loop (i, segStart, false, line, col)
                else if b < 0x80 then
                  if b = 0x0D then
                    (emitSlice (segStart, i);
                     emitStr "\n";
                     loop (i + 1, i + 1, true, line + 1, 1))
                  else if b = 0x0A then
                    loop (i + 1, segStart, false, line + 1, 1)
                  else if (b >= 0x20 andalso b <= 0x7E) orelse b = 0x09 then
                    loop (i + 1, segStart, false, line, col + 1)
                  else
                    (checkCp (b, i, line, col);
                     loop (i + 1, segStart, false, line, col + 1))
                else
                  case Utf8.decode (s, i) of
                    NONE =>
                      raise mkError (XmlPos.Encoding, "ENC-UTF8",
                        "invalid UTF-8 byte sequence in XML input",
                        source, {byteOffset = IntInf.+ (#byteOffset pos, IntInf.fromInt i),
                                 bitOffset = 0, line = line, column = col}, stack)
                  | SOME (cp, len) =>
                      if ver = XmlName.V1_1 andalso (cp = 0x85 orelse cp = 0x2028) then
                        (emitSlice (segStart, i);
                         emitStr "\n";
                         loop (i + len, i + len, false, line + 1, 1))
                      else
                        (checkCp (cp, i, line, col);
                         loop (i + len, segStart, false, line, col + 1))
              end
        in
          loop (0, 0, pendingCR, #line pos, #column pos)
        end
    end

  (* Pure streaming byte-to-UTF-8-normalized input stage implementing XML
     Appendix F autodetection, RFC 7303 transport override, XMLDecl/TextDecl
     parsing and section 2.11 EOL normalization. *)
  datatype stage =
      Sniffing of Word8Vector.vector
    | Ready of {
        dec : Encoding.decoder,
        decl : decl_info,
        pendingCR : bool,
        version : XmlName.version,
        pos : XmlPos.pos
      }

  type stream = {
    kind : decl_kind,
    vmode : XmlConfig.version_mode,
    extDocVer : XmlName.version option,
    transportEnc : Encoding.scheme option,
    source : string option,
    stack : string list,
    maxInputBytes : IntInf.int option,
    inputBytes : IntInf.int,
    stage : stage
  }

  fun init {kind, vmode, transportEnc, source, stack, maxInputBytes} : stream =
    {kind = kind, vmode = vmode, extDocVer = NONE, transportEnc = transportEnc,
     source = source, stack = stack, maxInputBytes = maxInputBytes,
     inputBytes = IntInf.fromInt 0, stage = Sniffing (Word8Vector.fromList [])}

  fun concatBytes (a : Word8Vector.vector, b : Word8VectorSlice.slice) : Word8Vector.vector =
    if Word8Vector.length a = 0 then Word8VectorSlice.vector b
    else if Word8VectorSlice.length b = 0 then a
    else Word8Vector.concat [a, Word8VectorSlice.vector b]

  fun byteAt (v, i) = Word8.toInt (Word8Vector.sub (v, i))

  fun isXmlSpaceByte b = b = 0x20 orelse b = 0x09 orelse b = 0x0D orelse b = 0x0A

  (* Check whether raw bytes at offset `off` with unit width `w` (1, 2 BE/LE, 4 BE/LE)
     start with "<?xml" followed by XML whitespace. *)
  datatype width_kind = W1 | W2BE | W2LE | W4BE | W4LE

  fun unitWidth W1 = 1
    | unitWidth W2BE = 2
    | unitWidth W2LE = 2
    | unitWidth W4BE = 4
    | unitWidth W4LE = 4

  fun readAsciiUnit (v, off, wk) : int option =
    let val len = Word8Vector.length v
    in
      case wk of
        W1 => if off < len then SOME (byteAt (v, off)) else NONE
      | W2BE =>
          if off + 1 < len then
            let val b0 = byteAt (v, off) val b1 = byteAt (v, off + 1)
            in if b0 = 0 then SOME b1 else SOME 0x100 end
          else NONE
      | W2LE =>
          if off + 1 < len then
            let val b0 = byteAt (v, off) val b1 = byteAt (v, off + 1)
            in if b1 = 0 then SOME b0 else SOME 0x100 end
          else NONE
      | W4BE =>
          if off + 3 < len then
            let val b0 = byteAt (v, off) val b1 = byteAt (v, off + 1)
                val b2 = byteAt (v, off + 2) val b3 = byteAt (v, off + 3)
            in if b0 = 0 andalso b1 = 0 andalso b2 = 0 then SOME b3 else SOME 0x100 end
          else NONE
      | W4LE =>
          if off + 3 < len then
            let val b0 = byteAt (v, off) val b1 = byteAt (v, off + 1)
                val b2 = byteAt (v, off + 2) val b3 = byteAt (v, off + 3)
            in if b1 = 0 andalso b2 = 0 andalso b3 = 0 then SOME b0 else SOME 0x100 end
          else NONE
    end

  fun checkDeclCompatible (bomOpt : Encoding.bom option, wk : width_kind,
                           transportEnc : Encoding.scheme option,
                           declEncName : string option,
                           source, stack) : Encoding.scheme =
    let
      fun failEnc msg = raise mkError (XmlPos.Encoding, "ENC-MISMATCH", msg, source, XmlPos.start, stack)

      val declSchemeOpt =
        case declEncName of
          NONE => NONE
        | SOME ename =>
            (case Encoding.fromName ename of
               SOME s => SOME s
             | NONE =>
                 raise mkError (XmlPos.Encoding, "ENC-UNSUPPORTED",
                   "unsupported XML character encoding '" ^ ename ^ "'",
                   source, XmlPos.start, stack))

      (* If transport encoding is provided (RFC 7303), it determines the
         decoding scheme, subject to BOM consistency. *)
      val transportResolved =
        case transportEnc of
          SOME Encoding.Utf16 =>
            (case bomOpt of
               SOME Encoding.BomUtf16BE => SOME Encoding.Utf16BE
             | SOME Encoding.BomUtf16LE => SOME Encoding.Utf16LE
             | _ => failEnc "UTF-16 transport encoding requires a UTF-16 BOM")
        | SOME Encoding.Utf32 =>
            (case bomOpt of
               SOME Encoding.BomUtf32BE => SOME Encoding.Utf32BE
             | SOME Encoding.BomUtf32LE => SOME Encoding.Utf32LE
             | _ => failEnc "UTF-32 transport encoding requires a UTF-32 BOM")
        | SOME s => SOME s
        | NONE => NONE
    in
      case transportResolved of
        SOME s => s
      | NONE =>
          (case bomOpt of
             SOME Encoding.BomUtf8 =>
               (case declSchemeOpt of
                  NONE => Encoding.Utf8
                | SOME Encoding.Utf8 => Encoding.Utf8
                | SOME _ => failEnc "UTF-8 BOM conflicts with declared encoding")
           | SOME Encoding.BomUtf16BE =>
               (case declSchemeOpt of
                  NONE => Encoding.Utf16BE
                | SOME Encoding.Utf16 => Encoding.Utf16BE
                | SOME Encoding.Utf16BE => Encoding.Utf16BE
                | SOME _ => failEnc "UTF-16BE BOM conflicts with declared encoding")
           | SOME Encoding.BomUtf16LE =>
               (case declSchemeOpt of
                  NONE => Encoding.Utf16LE
                | SOME Encoding.Utf16 => Encoding.Utf16LE
                | SOME Encoding.Utf16LE => Encoding.Utf16LE
                | SOME _ => failEnc "UTF-16LE BOM conflicts with declared encoding")
           | SOME Encoding.BomUtf32BE =>
               (case declSchemeOpt of
                  NONE => Encoding.Utf32BE
                | SOME Encoding.Utf32 => Encoding.Utf32BE
                | SOME Encoding.Utf32BE => Encoding.Utf32BE
                | SOME _ => failEnc "UTF-32BE BOM conflicts with declared encoding")
           | SOME Encoding.BomUtf32LE =>
               (case declSchemeOpt of
                  NONE => Encoding.Utf32LE
                | SOME Encoding.Utf32 => Encoding.Utf32LE
                | SOME Encoding.Utf32LE => Encoding.Utf32LE
                | SOME _ => failEnc "UTF-32LE BOM conflicts with declared encoding")
           | NONE =>
               (case wk of
                  W1 =>
                    (case declSchemeOpt of
                       NONE => Encoding.Utf8
                     | SOME Encoding.Utf16 => failEnc "UTF-16 encoding requires a BOM"
                     | SOME Encoding.Utf16BE => failEnc "UTF-16BE declared on 1-byte ASCII stream"
                     | SOME Encoding.Utf16LE => failEnc "UTF-16LE declared on 1-byte ASCII stream"
                     | SOME Encoding.Utf32 => failEnc "UTF-32 encoding requires a BOM"
                     | SOME Encoding.Utf32BE => failEnc "UTF-32BE declared on 1-byte ASCII stream"
                     | SOME Encoding.Utf32LE => failEnc "UTF-32LE declared on 1-byte ASCII stream"
                     | SOME s => s)
                | W2BE =>
                    (case declSchemeOpt of
                       SOME Encoding.Utf16BE => Encoding.Utf16BE
                     | _ => failEnc "UTF-16BE stream without BOM must declare encoding=\"UTF-16BE\"")
                | W2LE =>
                    (case declSchemeOpt of
                       SOME Encoding.Utf16LE => Encoding.Utf16LE
                     | _ => failEnc "UTF-16LE stream without BOM must declare encoding=\"UTF-16LE\"")
                | W4BE =>
                    (case declSchemeOpt of
                       SOME Encoding.Utf32BE => Encoding.Utf32BE
                     | _ => failEnc "UTF-32BE stream without BOM must declare encoding=\"UTF-32BE\"")
                | W4LE =>
                    (case declSchemeOpt of
                       SOME Encoding.Utf32LE => Encoding.Utf32LE
                     | _ => failEnc "UTF-32LE stream without BOM must declare encoding=\"UTF-32LE\"")))
    end

  fun schemeToWidth s =
    case s of
      Encoding.Utf16BE => W2BE
    | Encoding.Utf16LE => W2LE
    | Encoding.Utf32BE => W4BE
    | Encoding.Utf32LE => W4LE
    | _ => W1

  fun decodeSliceSafe (dec, slice, source, stack) =
    Encoding.decodeChunk (dec, slice)
    handle Encoding.EncodingError {offset, message, ...} =>
      raise mkError (XmlPos.Encoding, "ENC-DECODE", message, source,
        {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, stack)

  fun finishDecodeSafe (dec, source, stack) =
    Encoding.finishDecode dec
    handle Encoding.EncodingError {offset, message, ...} =>
      raise mkError (XmlPos.Encoding, "ENC-DECODE", message, source,
        {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, stack)

  (* Feed raw bytes into the input stream. Returns:
       (SOME (decl, bodyText, declStartPos), updatedStream) once header is decided
       (NONE, updatedStream) if still sniffing the header (need more bytes).
     On subsequent calls after Ready, returns (SOME (decl, chunkText, pos0), updatedStream). *)
  datatype feed_out =
      NeedMore of stream
    | HeaderAndText of {
        decl : decl_info,
        bodyStartPos : XmlPos.pos,
        text : string,
        stream : stream
      }
    | MoreText of {
        text : string,
        stream : stream
      }

  fun trySniff (st : stream, buf : Word8Vector.vector, isEof : bool) : feed_out =
    let
      val len = Word8Vector.length buf
      val source = #source st
      val stack = #stack st
      val vmode = #vmode st
      val kind = #kind st
      val extDocVer = #extDocVer st
      val transportEnc = #transportEnc st

      fun effectiveVer (parsedVer : XmlName.version) : XmlName.version =
        case extDocVer of
          NONE => parsedVer
        | SOME XmlName.V1_0 =>
            if parsedVer = XmlName.V1_1 then
              raise mkError (XmlPos.WellFormedness, "WFC-ENTITY-VERSION",
                "XML 1.0 document cannot include an XML 1.1 external entity",
                source, XmlPos.start, stack)
            else XmlName.V1_0
        | SOME XmlName.V1_1 => XmlName.V1_1
    in
      if not isEof andalso len < 4 then
        NeedMore {kind = kind, vmode = vmode, extDocVer = extDocVer, transportEnc = transportEnc,
                  source = source, stack = stack, maxInputBytes = #maxInputBytes st,
                  inputBytes = #inputBytes st, stage = Sniffing buf}
      else
        let
          val shouldSniffBom =
            case transportEnc of
              NONE => true
            | SOME Encoding.Utf8 => true
            | SOME Encoding.Utf16 => true
            | SOME Encoding.Utf16BE => true
            | SOME Encoding.Utf16LE => true
            | SOME Encoding.Utf32 => true
            | SOME Encoding.Utf32BE => true
            | SOME Encoding.Utf32LE => true
            | SOME Encoding.Ascii => kind = DocDecl
            | SOME Encoding.Iso8859_1 => kind = DocDecl
            | SOME _ => false

          val bomInfo =
            if shouldSniffBom then Encoding.sniffBom (Word8VectorSlice.full buf)
            else NONE
          val (bomOpt, bomLen) =
            case bomInfo of
              SOME (b, n) => (SOME b, n)
            | NONE => (NONE, 0)

          (* Check BOM against explicit transport override if any *)
          val () =
            case (transportEnc, bomOpt) of
              (SOME Encoding.Utf8, SOME Encoding.BomUtf8) => ()
            | (SOME Encoding.Utf8, SOME _) =>
                raise mkError (XmlPos.Encoding, "ENC-BOM",
                  "non-UTF-8 BOM conflicts with UTF-8 transport encoding",
                  source, XmlPos.start, stack)
            | (SOME Encoding.Utf16BE, SOME Encoding.BomUtf16BE) => ()
            | (SOME Encoding.Utf16BE, SOME _) =>
                raise mkError (XmlPos.Encoding, "ENC-BOM",
                  "BOM conflicts with UTF-16BE transport encoding",
                  source, XmlPos.start, stack)
            | (SOME Encoding.Utf16LE, SOME Encoding.BomUtf16LE) => ()
            | (SOME Encoding.Utf16LE, SOME _) =>
                raise mkError (XmlPos.Encoding, "ENC-BOM",
                  "BOM conflicts with UTF-16LE transport encoding",
                  source, XmlPos.start, stack)
            | (SOME Encoding.Utf32BE, SOME Encoding.BomUtf32BE) => ()
            | (SOME Encoding.Utf32BE, SOME _) =>
                raise mkError (XmlPos.Encoding, "ENC-BOM",
                  "BOM conflicts with UTF-32BE transport encoding",
                  source, XmlPos.start, stack)
            | (SOME Encoding.Utf32LE, SOME Encoding.BomUtf32LE) => ()
            | (SOME Encoding.Utf32LE, SOME _) =>
                raise mkError (XmlPos.Encoding, "ENC-BOM",
                  "BOM conflicts with UTF-32LE transport encoding",
                  source, XmlPos.start, stack)
            | (SOME Encoding.Ascii, SOME _) =>
                raise mkError (XmlPos.Encoding, "ENC-BOM",
                  "BOM is illegal in US-ASCII encoding",
                  source, XmlPos.start, stack)
            | (SOME Encoding.Iso8859_1, SOME _) =>
                raise mkError (XmlPos.Encoding, "ENC-BOM",
                  "BOM is illegal in ISO-8859-1 encoding",
                  source, XmlPos.start, stack)
            | _ => ()

          val wk =
            case bomOpt of
              SOME Encoding.BomUtf32BE => W4BE
            | SOME Encoding.BomUtf32LE => W4LE
            | SOME Encoding.BomUtf16BE => W2BE
            | SOME Encoding.BomUtf16LE => W2LE
            | SOME Encoding.BomUtf8 => W1
            | NONE =>
                (case transportEnc of
                   SOME s => schemeToWidth s
                 | NONE =>
                     if len >= 4 then
                       let
                         val b0 = byteAt (buf, 0) val b1 = byteAt (buf, 1)
                         val b2 = byteAt (buf, 2) val b3 = byteAt (buf, 3)
                       in
                         if b0 = 0 andalso b1 = 0 andalso b2 = 0 andalso b3 = 0x3C then W4BE
                         else if b0 = 0x3C andalso b1 = 0 andalso b2 = 0 andalso b3 = 0 then W4LE
                         else if b0 = 0 andalso b1 = 0x3C andalso b2 = 0 andalso b3 = 0x3F then W2BE
                         else if b0 = 0x3C andalso b1 = 0 andalso b2 = 0x3F andalso b3 = 0 then W2LE
                         else W1
                       end
                     else W1)

          val uw = unitWidth wk
          val needPrefixBytes = bomLen + 6 * uw
        in
          if not isEof andalso len < needPrefixBytes then
            (* Wait up to 6 code units to distinguish "<?xml " from "<?xml-..." or "<root>" *)
            let
              (* Quick exit if first available code unit isn't '<' *)
              val firstUnit = readAsciiUnit (buf, bomLen, wk)
            in
              case firstUnit of
                SOME 0x3C =>
                  NeedMore {kind = kind, vmode = vmode, extDocVer = extDocVer, transportEnc = transportEnc,
                            source = source, stack = stack, maxInputBytes = #maxInputBytes st,
                            inputBytes = #inputBytes st, stage = Sniffing buf}
              | _ =>
                  (* Definitely not an XMLDecl/TextDecl; proceed immediately! *)
                  let
                    val scheme = checkDeclCompatible (bomOpt, wk, transportEnc, NONE, source, stack)
                    val ver = effectiveVer (defaultVersion (vmode, kind, source, XmlPos.start, stack))
                    val decl = {hasDecl = false, version = ver, encoding = NONE, standalone = NONE}
                    val dec0 = Encoding.decoder scheme
                    val slice = Word8VectorSlice.slice (buf, bomLen, NONE)
                    val (rawText, dec1) = decodeSliceSafe (dec0, slice, source, stack)
                    val (rawText2, dec2) =
                      if isEof then (rawText ^ finishDecodeSafe (dec1, source, stack), dec1)
                      else (rawText, dec1)
                    val bodyPos = {byteOffset = IntInf.fromInt bomLen, bitOffset = 0, line = 1, column = 1}
                    val (normText, pendCR, nextPos) =
                      normalizeAndValidateChunk (ver, false, rawText2, source, bodyPos, stack)
                    val st' = {kind = kind, vmode = vmode, extDocVer = extDocVer, transportEnc = transportEnc,
                               source = source, stack = stack, maxInputBytes = #maxInputBytes st,
                               inputBytes = #inputBytes st,
                               stage = Ready {dec = dec2, decl = decl, pendingCR = pendCR, version = ver, pos = nextPos}}
                  in
                    HeaderAndText {decl = decl, bodyStartPos = bodyPos, text = normText, stream = st'}
                  end
            end
          else
            let
              fun unitEq (idx, ch) =
                case readAsciiUnit (buf, bomLen + idx * uw, wk) of
                  SOME c => c = ch
                | NONE => false
              val isXmlPrefix =
                unitEq (0, 0x3C) andalso unitEq (1, 0x3F)
                andalso unitEq (2, 0x78) andalso unitEq (3, 0x6D)
                andalso unitEq (4, 0x6C)
                andalso (case readAsciiUnit (buf, bomLen + 5 * uw, wk) of
                           SOME c => isXmlSpaceByte c
                         | NONE => false)
            in
              if not isXmlPrefix then
                let
                  val scheme = checkDeclCompatible (bomOpt, wk, transportEnc, NONE, source, stack)
                  val ver = effectiveVer (defaultVersion (vmode, kind, source, XmlPos.start, stack))
                  val decl = {hasDecl = false, version = ver, encoding = NONE, standalone = NONE}
                  val dec0 = Encoding.decoder scheme
                  val slice = Word8VectorSlice.slice (buf, bomLen, NONE)
                  val (rawText, dec1) = decodeSliceSafe (dec0, slice, source, stack)
                  val rawText2 =
                    if isEof then rawText ^ finishDecodeSafe (dec1, source, stack)
                    else rawText
                  val bodyPos = {byteOffset = IntInf.fromInt bomLen, bitOffset = 0, line = 1, column = 1}
                  val (normText, pendCR, nextPos) =
                    normalizeAndValidateChunk (ver, false, rawText2, source, bodyPos, stack)
                  val st' = {kind = kind, vmode = vmode, extDocVer = extDocVer, transportEnc = transportEnc,
                             source = source, stack = stack, maxInputBytes = #maxInputBytes st,
                             inputBytes = #inputBytes st,
                             stage = Ready {dec = dec1, decl = decl, pendingCR = pendCR, version = ver, pos = nextPos}}
                in
                  HeaderAndText {decl = decl, bodyStartPos = bodyPos, text = normText, stream = st'}
                end
              else
                (* Scan ASCII code units from bomLen until "?>" (capped at 16384 units) *)
                let
                  val maxUnits = 16384
                  fun findEnd (uIdx, acc) =
                    if uIdx >= maxUnits then
                      raise mkError (XmlPos.WellFormedness, "WFC-XMLDECL",
                        "unterminated XML/text declaration", source, XmlPos.start, stack)
                    else
                      case readAsciiUnit (buf, bomLen + uIdx * uw, wk) of
                        NONE => NONE
                      | SOME c =>
                          if c > 0x7F orelse c = 0 then
                            raise mkError (XmlPos.WellFormedness, "WFC-XMLDECL",
                              "non-ASCII character inside XML/text declaration",
                              source, XmlPos.start, stack)
                          else if c = 0x3F then (* '?' *)
                            (case readAsciiUnit (buf, bomLen + (uIdx + 1) * uw, wk) of
                               NONE => NONE
                             | SOME 0x3E => (* '>' *)
                                 SOME (String.implode (List.rev (#">" :: #"?" :: acc)), uIdx + 2)
                             | SOME _ => findEnd (uIdx + 1, #"?" :: acc))
                          else
                            findEnd (uIdx + 1, Char.chr c :: acc)
                in
                  case findEnd (0, []) of
                    NONE =>
                      if isEof then
                        raise mkError (XmlPos.WellFormedness, "WFC-XMLDECL",
                          "unterminated XML/text declaration at EOF", source, XmlPos.start, stack)
                      else
                        NeedMore {kind = kind, vmode = vmode, extDocVer = extDocVer, transportEnc = transportEnc,
                                  source = source, stack = stack, maxInputBytes = #maxInputBytes st,
                                  inputBytes = #inputBytes st, stage = Sniffing buf}
                  | SOME (declStr, declUnits) =>
                      let
                        val (declInfo0, consumed) =
                          parseDeclString (declStr, kind, vmode, source, XmlPos.start, stack)
                        val () =
                          if consumed <> size declStr then
                            raise mkError (XmlPos.WellFormedness, "WFC-XMLDECL",
                              "unexpected trailing characters in XML/text declaration",
                              source, XmlPos.start, stack)
                          else ()
                        val scheme =
                          checkDeclCompatible (bomOpt, wk, transportEnc, #encoding declInfo0, source, stack)
                        val declByteLen = declUnits * uw
                        val bodyOffset = bomLen + declByteLen
                        val ver = effectiveVer (#version declInfo0)
                        val declInfo : decl_info = {
                          hasDecl = #hasDecl declInfo0, version = ver,
                          encoding = #encoding declInfo0, standalone = #standalone declInfo0
                        }
                        val dec0 = Encoding.decoder scheme
                        val restSlice = Word8VectorSlice.slice (buf, bodyOffset, NONE)
                        val (rawText, dec1) = decodeSliceSafe (dec0, restSlice, source, stack)
                        val rawText2 =
                          if isEof then rawText ^ finishDecodeSafe (dec1, source, stack)
                          else rawText
                        val bodyPos =
                          advancePosDecl ({byteOffset = IntInf.fromInt bomLen, bitOffset = 0, line = 1, column = 1},
                                          declStr, declByteLen)
                        val (normText, pendCR, nextPos) =
                          normalizeAndValidateChunk (ver, false, rawText2, source, bodyPos, stack)
                        val st' = {kind = kind, vmode = vmode, extDocVer = extDocVer, transportEnc = transportEnc,
                                   source = source, stack = stack, maxInputBytes = #maxInputBytes st,
                                   inputBytes = #inputBytes st,
                                   stage = Ready {dec = dec1, decl = declInfo, pendingCR = pendCR, version = ver, pos = nextPos}}
                      in
                        HeaderAndText {decl = declInfo, bodyStartPos = bodyPos, text = normText, stream = st'}
                      end
                end
            end
        end
    end

  fun feed (st0 : stream, slice : Word8VectorSlice.slice) : feed_out =
    let
      val nextTotal = IntInf.+ (#inputBytes st0, IntInf.fromInt (Word8VectorSlice.length slice))
      val () =
        case #maxInputBytes st0 of
          SOME lim =>
            if IntInf.> (nextTotal, lim) then
              raise mkError (XmlPos.Limit, "LIMIT-INPUT-BYTES",
                "XML input length exceeded maxInputBytes limit",
                #source st0, {byteOffset = nextTotal, bitOffset = 0, line = 0, column = 0}, #stack st0)
            else ()
        | NONE => ()
      val st : stream = {
        kind = #kind st0, vmode = #vmode st0, extDocVer = #extDocVer st0,
        transportEnc = #transportEnc st0, source = #source st0, stack = #stack st0,
        maxInputBytes = #maxInputBytes st0, inputBytes = nextTotal, stage = #stage st0
      }
    in
      case #stage st of
        Sniffing buf => trySniff (st, concatBytes (buf, slice), false)
      | Ready {dec, decl, pendingCR, version, pos} =>
          let
            val (rawText, dec1) = decodeSliceSafe (dec, slice, #source st, #stack st)
            val (normText, pendCR1, nextPos) =
              normalizeAndValidateChunk (version, pendingCR, rawText, #source st, pos, #stack st)
            val st' = {kind = #kind st, vmode = #vmode st, extDocVer = #extDocVer st, transportEnc = #transportEnc st,
                       source = #source st, stack = #stack st, maxInputBytes = #maxInputBytes st,
                       inputBytes = nextTotal,
                       stage = Ready {dec = dec1, decl = decl, pendingCR = pendCR1, version = version, pos = nextPos}}
          in
            MoreText {text = normText, stream = st'}
          end
    end

  fun finish (st : stream) : feed_out =
    case #stage st of
      Sniffing buf => trySniff (st, buf, true)
    | Ready {dec, decl, pendingCR, version, pos} =>
        let
          val tailRaw = finishDecodeSafe (dec, #source st, #stack st)
          val (normText, _, nextPos) =
            normalizeAndValidateChunk (version, pendingCR, tailRaw, #source st, pos, #stack st)
          val st' = {kind = #kind st, vmode = #vmode st, extDocVer = #extDocVer st, transportEnc = #transportEnc st,
                     source = #source st, stack = #stack st, maxInputBytes = #maxInputBytes st,
                     inputBytes = #inputBytes st,
                     stage = Ready {dec = dec, decl = decl, pendingCR = false, version = version, pos = nextPos}}
        in
          MoreText {text = normText, stream = st'}
        end

  (* Whole-buffer helper for external entities & external DTD subsets.
     Enforces XML 1.1 section 4.3.4 directly during initial normalization so
     multi-char EOL sequences like CR+NEL are normalized once, not twice. *)
  fun decodeExternalBytes {bytes : Word8Vector.vector, transportEnc : Encoding.scheme option,
                           vmode : XmlConfig.version_mode, docVer : XmlName.version,
                           maxInputBytes : IntInf.int option,
                           source : string option, stack : string list} : decl_info * string =
    let
      val nBytes = IntInf.fromInt (Word8Vector.length bytes)
      val () =
        case maxInputBytes of
          SOME lim =>
            if IntInf.> (nBytes, lim) then
              raise mkError (XmlPos.Limit, "LIMIT-INPUT-BYTES",
                "XML external entity exceeded maxInputBytes limit",
                source, {byteOffset = nBytes, bitOffset = 0, line = 0, column = 0}, stack)
            else ()
        | NONE => ()
      (* XML 1.1 section 4.3.4 permits XML 1.0 external entities inside an XML 1.1
         document even when Force1_1 is selected for the document entity. *)
      val effVmode =
        case (docVer, vmode) of
          (XmlName.V1_1, XmlConfig.Force1_1) => XmlConfig.Auto
        | _ => vmode
      val st0 : stream = {
        kind = ExtDecl, vmode = effVmode, extDocVer = SOME docVer,
        transportEnc = transportEnc, source = source, stack = stack,
        maxInputBytes = maxInputBytes, inputBytes = nBytes,
        stage = Sniffing (Word8Vector.fromList [])
      }
    in
      case trySniff (st0, bytes, true) of
        HeaderAndText {decl, text, ...} => (decl, text)
      | _ =>
          raise mkError (XmlPos.Encoding, "ENC-INTERNAL",
            "unexpected incomplete external entity sniff", source, XmlPos.start, stack)
    end

  fun readAllBinStream (ins : BinIO.instream, closeAfter : bool, maxOpt : IntInf.int option,
                        source : string option, stack : string list) : Word8Vector.vector =
    let
      val pb = PullBuf.fromInstream {instream = ins, chunkSize = 16384, maxBytes = maxOpt}
      fun loop acc =
        let
          val v = PullBuf.takeUpTo (pb, 16384)
            handle PullBuf.StreamLimitExceeded {limit} =>
              raise mkError (XmlPos.Limit, "LIMIT-INPUT-BYTES",
                "XML external entity exceeded maxInputBytes limit of " ^ IntInf.toString limit ^ " bytes",
                source, {byteOffset = limit, bitOffset = 0, line = 0, column = 0}, stack)
        in
          if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc)
          else loop (v :: acc)
        end
      val res = loop []
        handle ex => (if closeAfter then BinIO.closeIn ins else (); raise ex)
      val () = if closeAfter then BinIO.closeIn ins else ()
    in
      res
    end
end
