(* Character encoding detection, BOM handling, strict UTF-8 validation,
   case normalization, and atomic POSIX file I/O for lib/ini
   (docs/plans/lib/ini.md, M2). *)
structure IniInput =
struct
  fun mkError (cat, code, msg, span, ctx) =
    IniPos.IniError {
      category = cat,
      code = code,
      message = msg,
      span = span,
      context = ctx
    }

  fun failAt (src, off, line, col, cat, code, msg) =
    let
      val p : IniPos.pos = {byteOffset = IntInf.fromInt off, bitOffset = 0, line = line, column = col}
    in
      raise mkError (cat, code, msg, {source = src, startPos = p, endPos = p}, NONE)
    end

  fun normalizeCase (mode : IniConfig.case_mode, s : string) : string =
    case mode of
      IniConfig.CaseSensitive => s
    | IniConfig.AsciiCaseInsensitive => Ascii.toLower s
    | IniConfig.UnicodeCaseFold => CaseFold.foldString s

  (* Strict UTF-8 validation with ASCII fast path and exact line/col tracking. *)
  fun validateUtf8 (src : string option, s : string) : unit =
    let
      val n = String.size s
      fun loop (i, line, col) =
        if i >= n then ()
        else
          let val c0 = Char.ord (String.sub (s, i)) in
            if c0 < 0x80 then
              if c0 = 0x0A then loop (i + 1, line + 1, 1)
              else if c0 = 0x0D then
                if i + 1 < n andalso Char.ord (String.sub (s, i + 1)) = 0x0A then
                  loop (i + 2, line + 1, 1)
                else loop (i + 1, line + 1, 1)
              else loop (i + 1, line, col + 1)
            else
              case Utf8.decode (s, i) of
                SOME (_, step) => loop (i + step, line, col + 1)
              | NONE => failAt (src, i, line, col, IniPos.Utf8, "U001", "invalid UTF-8 byte sequence")
          end
    in
      loop (0, 1, 1)
    end

  fun bomBytes (scheme : Encoding.scheme) : Word8Vector.vector =
    case scheme of
      Encoding.Utf8 => Encoding.bomBytes Encoding.BomUtf8
    | Encoding.Utf16 => Encoding.bomBytes Encoding.BomUtf16BE
    | Encoding.Utf16BE => Encoding.bomBytes Encoding.BomUtf16BE
    | Encoding.Utf16LE => Encoding.bomBytes Encoding.BomUtf16LE
    | Encoding.Utf32 => Encoding.bomBytes Encoding.BomUtf32BE
    | Encoding.Utf32BE => Encoding.bomBytes Encoding.BomUtf32BE
    | Encoding.Utf32LE => Encoding.bomBytes Encoding.BomUtf32LE
    | _ => Word8Vector.fromList []

  fun bomToScheme (b : Encoding.bom) : Encoding.scheme =
    case b of
      Encoding.BomUtf8 => Encoding.Utf8
    | Encoding.BomUtf16BE => Encoding.Utf16BE
    | Encoding.BomUtf16LE => Encoding.Utf16LE
    | Encoding.BomUtf32BE => Encoding.Utf32BE
    | Encoding.BomUtf32LE => Encoding.Utf32LE

  fun encodeWithBom (scheme : Encoding.scheme, emitBom : bool, utf8Text : string) : Word8Vector.vector =
    let
      val rawScheme =
        case scheme of
          Encoding.Utf16 => Encoding.Utf16BE
        | Encoding.Utf32 => Encoding.Utf32BE
        | s => s
      val payload =
        Encoding.encodeString (rawScheme, utf8Text)
        handle Encoding.EncodingError {offset, message, ...} =>
          failAt (NONE, offset, 1, 1, IniPos.Encoding, "E010", message)
    in
      if emitBom then
        let val bom = bomBytes rawScheme
        in if Word8Vector.length bom = 0 then payload else Word8Vector.concat [bom, payload] end
      else payload
    end

  (* ---- Streaming byte-to-UTF-8 decoder (1-byte chunk invariant) ---- *)
  datatype phase =
      Sniffing of Word8Vector.vector
    | Active of {
        scheme : Encoding.scheme,
        hasBom : bool,
        dec : Encoding.decoder
      }

  type byte_decoder = {
    source : string option,
    forced : Encoding.scheme option,
    allowBom : bool,
    maxInputBytes : int option,
    totalBytes : IntInf.int,
    phase : phase
  }

  fun newByteDecoder (cfg : IniConfig.config) : byte_decoder = {
    source = IniConfig.sourceNameOf cfg,
    forced = IniConfig.encodingOf cfg,
    allowBom = IniConfig.allowBomOf cfg,
    maxInputBytes = #maxInputBytes (IniConfig.limitsOf cfg),
    totalBytes = IntInf.fromInt 0,
    phase = Sniffing (Word8Vector.fromList [])
  }

  fun failAtInf (src, off : IntInf.int, line, col, cat, code, msg) =
    let
      val p : IniPos.pos = {byteOffset = off, bitOffset = 0, line = line, column = col}
    in
      raise mkError (cat, code, msg, {source = src, startPos = p, endPos = p}, NONE)
    end

  fun checkMaxInput (d : byte_decoder, extra : int) : IntInf.int =
    let
      val nextTotal = IntInf.+ (#totalBytes d, IntInf.fromInt extra)
    in
      case #maxInputBytes d of
        SOME lim =>
          if lim < 0 orelse IntInf.> (nextTotal, IntInf.fromInt lim) then
            failAtInf (#source d, nextTotal, 1, 1, IniPos.Limit, "L001",
                       "input size exceeds maxInputBytes (" ^ Int.toString lim ^ ")")
          else nextTotal
      | NONE => nextTotal
    end

  fun resolveSniffSlice (d : byte_decoder, bufSlice : Word8VectorSlice.slice)
      : string * {encoding : Encoding.scheme, hasBom : bool} * phase =
    let
      val bomOpt = Encoding.sniffBom bufSlice
      val (scheme, hasBom, skip) =
        case (bomOpt, #forced d) of
          (SOME (bom, bomLen), NONE) =>
            if #allowBom d then (bomToScheme bom, true, bomLen)
            else failAt (#source d, 0, 1, 1, IniPos.Encoding, "E002", "BOM is not allowed by configuration")
        | (SOME (bom, bomLen), SOME forcedEnc) =>
            let
              val bomScheme = bomToScheme bom
              val matches =
                (bomScheme = forcedEnc)
                orelse (forcedEnc = Encoding.Utf16 andalso (bomScheme = Encoding.Utf16BE orelse bomScheme = Encoding.Utf16LE))
                orelse (forcedEnc = Encoding.Utf32 andalso (bomScheme = Encoding.Utf32BE orelse bomScheme = Encoding.Utf32LE))
            in
              if matches then
                if #allowBom d then (bomScheme, true, bomLen)
                else failAt (#source d, 0, 1, 1, IniPos.Encoding, "E002", "BOM is not allowed by configuration")
              else (forcedEnc, false, 0)
            end
        | (NONE, SOME forcedEnc) =>
            let
              val eff =
                case forcedEnc of
                  Encoding.Utf16 => Encoding.Utf16BE
                | Encoding.Utf32 => Encoding.Utf32BE
                | s => s
            in
              (eff, false, 0)
            end
        | (NONE, NONE) => (Encoding.Utf8, false, 0)
      val dec0 = Encoding.decoder scheme
      val restSlice = Word8VectorSlice.subslice (bufSlice, skip, NONE)
      val (text, dec1) =
        Encoding.decodeChunk (dec0, restSlice)
        handle Encoding.EncodingError {offset, message, ...} =>
          let
            val cat = if scheme = Encoding.Utf8 then IniPos.Utf8 else IniPos.Encoding
          in
            failAt (#source d, offset + skip, 1, 1, cat, "E003", message)
          end
    in
      (text, {encoding = scheme, hasBom = hasBom}, Active {scheme = scheme, hasBom = hasBom, dec = dec1})
    end

  fun feedBytes (d : byte_decoder, slice : Word8VectorSlice.slice)
      : string * {encoding : Encoding.scheme, hasBom : bool} option * byte_decoder =
    let
      val len = Word8VectorSlice.length slice
      val baseBytes = #totalBytes d
      val nextTotal = checkMaxInput (d, len)
      fun upd ph : byte_decoder = {
        source = #source d,
        forced = #forced d,
        allowBom = #allowBom d,
        maxInputBytes = #maxInputBytes d,
        totalBytes = nextTotal,
        phase = ph
      }
    in
      if len = 0 then ("", NONE, upd (#phase d))
      else
        case #phase d of
          Sniffing prev =>
            let
              val prevLen = Word8Vector.length prev
            in
              if prevLen = 0 andalso len >= 4 then
                (* Zero-copy fast path for slices >= 4 bytes *)
                let
                  val (text, info, ph) = resolveSniffSlice (d, slice)
                in
                  (text, SOME info, upd ph)
                end
              else if prevLen + len < 4 then
                let
                  val combined = Word8Vector.concat [prev, Word8VectorSlice.vector slice]
                in
                  ("", NONE, upd (Sniffing combined))
                end
              else
                let
                  val takeFromSlice = Int.min (len, 4 - prevLen)
                  val headPart = Word8VectorSlice.vector (Word8VectorSlice.subslice (slice, 0, SOME takeFromSlice))
                  val headerVec = Word8Vector.concat [prev, headPart]
                  val (text1, info, ph1) = resolveSniffSlice (d, Word8VectorSlice.full headerVec)
                  val remSlice = Word8VectorSlice.subslice (slice, takeFromSlice, NONE)
                in
                  if Word8VectorSlice.length remSlice = 0 then
                    (text1, SOME info, upd ph1)
                  else
                    case ph1 of
                      Active {scheme, hasBom, dec} =>
                        let
                          val (text2, dec2) =
                            Encoding.decodeChunk (dec, remSlice)
                            handle Encoding.EncodingError {offset, message, ...} =>
                              let
                                val cat = if scheme = Encoding.Utf8 then IniPos.Utf8 else IniPos.Encoding
                              in
                                failAtInf (#source d, IntInf.+ (IntInf.fromInt (prevLen + takeFromSlice), IntInf.fromInt offset),
                                           1, 1, cat, "E003", message)
                              end
                        in
                          (text1 ^ text2, SOME info, upd (Active {scheme = scheme, hasBom = hasBom, dec = dec2}))
                        end
                    | Sniffing _ => (text1, SOME info, upd ph1)
                end
            end
        | Active {scheme, hasBom, dec} =>
            let
              val (text, dec1) =
                Encoding.decodeChunk (dec, slice)
                handle Encoding.EncodingError {offset, message, ...} =>
                  let
                    val cat = if scheme = Encoding.Utf8 then IniPos.Utf8 else IniPos.Encoding
                  in
                    failAtInf (#source d, IntInf.+ (baseBytes, IntInf.fromInt offset), 1, 1, cat, "E003", message)
                  end
            in
              (text, NONE, upd (Active {scheme = scheme, hasBom = hasBom, dec = dec1}))
            end
    end

  fun finishBytes (d : byte_decoder)
      : string * {encoding : Encoding.scheme, hasBom : bool} option =
    case #phase d of
      Sniffing prev =>
        let
          val (text1, info, ph) = resolveSniffSlice (d, Word8VectorSlice.full prev)
          val text2 =
            case ph of
              Active {scheme, dec, ...} =>
                (Encoding.finishDecode dec
                 handle Encoding.EncodingError {offset, message, ...} =>
                   let val cat = if scheme = Encoding.Utf8 then IniPos.Utf8 else IniPos.Encoding
                   in failAtInf (#source d, IntInf.+ (#totalBytes d, IntInf.fromInt offset), 1, 1, cat, "E004", message) end)
            | Sniffing _ => ""
        in
          (text1 ^ text2, SOME info)
        end
    | Active {scheme, dec, ...} =>
        let
          val tail =
            Encoding.finishDecode dec
            handle Encoding.EncodingError {offset, message, ...} =>
              let val cat = if scheme = Encoding.Utf8 then IniPos.Utf8 else IniPos.Encoding
              in failAtInf (#source d, IntInf.+ (#totalBytes d, IntInf.fromInt offset), 1, 1, cat, "E004", message) end
        in
          (tail, NONE)
        end

  fun decodeAllBytes (cfg : IniConfig.config, bytes : Word8Vector.vector)
      : string * {encoding : Encoding.scheme, hasBom : bool} =
    let
      val d0 = newByteDecoder cfg
      val (t1, info1, d1) = feedBytes (d0, Word8VectorSlice.full bytes)
      val (t2, info2) = finishBytes d1
      val info =
        case info1 of
          SOME x => x
        | NONE =>
            (case info2 of
               SOME x => x
             | NONE => {encoding = Encoding.Utf8, hasBom = false})
    in
      (t1 ^ t2, info)
    end

  (* ---- Atomic file I/O helpers (via FileIo) ---- *)
  fun ioErr (code, msg) =
    raise mkError (IniPos.Io, code, msg, IniPos.emptySpan, NONE)

  fun readFileBytesBounded (limitOpt : int option, path : string) : Word8Vector.vector =
    (case limitOpt of
       SOME m => FileIo.readBytesBounded (IntInf.fromInt m, path)
     | NONE => FileIo.readBytes path)
    handle FileIo.FileTooLarge {limit, ...} =>
             raise mkError (IniPos.Limit, "L001", "input size exceeds maxInputBytes (" ^ IntInf.toString limit ^ ")", IniPos.emptySpan, SOME path)
         | IO.Io {name, ...} => ioErr ("IO01", "cannot open file: " ^ name)
         | OS.SysErr (msg, _) => ioErr ("IO01", "cannot open file " ^ path ^ ": " ^ msg)

  fun readFileBytes (path : string) : Word8Vector.vector =
    readFileBytesBounded (NONE, path)

  fun atomicWriteBytes (path : string, bytes : Word8Vector.vector) : unit =
    FileIo.writeBytesAtomic (path, bytes)
    handle IO.Io {name, ...} => ioErr ("IO04", "atomic write failed for " ^ name)
         | OS.SysErr (msg, _) => ioErr ("IO04", "atomic write failed for " ^ path ^ ": " ^ msg)
end
