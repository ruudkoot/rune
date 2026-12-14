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
      val p = {byteOffset = off, line = line, column = col}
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
      fun b i = Char.ord (String.sub (s, i))
      fun loop (i, line, col) =
        if i >= n then ()
        else
          let
            val c0 = b i
          in
            if c0 < 0x80 then
              if c0 = 0x0A then loop (i + 1, line + 1, 1)
              else loop (i + 1, line, col + 1)
            else if c0 >= 0xC2 andalso c0 <= 0xDF then
              if i + 1 >= n then
                failAt (src, i, line, col, IniPos.Utf8, "U001", "truncated 2-byte UTF-8 sequence")
              else
                let val c1 = b (i + 1)
                in
                  if c1 >= 0x80 andalso c1 <= 0xBF then loop (i + 2, line, col + 1)
                  else failAt (src, i, line, col, IniPos.Utf8, "U002", "invalid UTF-8 continuation byte")
                end
            else if c0 >= 0xE0 andalso c0 <= 0xEF then
              if i + 2 >= n then
                failAt (src, i, line, col, IniPos.Utf8, "U001", "truncated 3-byte UTF-8 sequence")
              else
                let
                  val c1 = b (i + 1)
                  val c2 = b (i + 2)
                  val ok =
                    c2 >= 0x80 andalso c2 <= 0xBF
                    andalso (if c0 = 0xE0 then c1 >= 0xA0 andalso c1 <= 0xBF
                             else if c0 = 0xED then c1 >= 0x80 andalso c1 <= 0x9F
                             else c1 >= 0x80 andalso c1 <= 0xBF)
                in
                  if ok then loop (i + 3, line, col + 1)
                  else failAt (src, i, line, col, IniPos.Utf8, "U003", "invalid 3-byte UTF-8 sequence or surrogate")
                end
            else if c0 >= 0xF0 andalso c0 <= 0xF4 then
              if i + 3 >= n then
                failAt (src, i, line, col, IniPos.Utf8, "U001", "truncated 4-byte UTF-8 sequence")
              else
                let
                  val c1 = b (i + 1)
                  val c2 = b (i + 2)
                  val c3 = b (i + 3)
                  val ok =
                    c2 >= 0x80 andalso c2 <= 0xBF
                    andalso c3 >= 0x80 andalso c3 <= 0xBF
                    andalso (if c0 = 0xF0 then c1 >= 0x90 andalso c1 <= 0xBF
                             else if c0 = 0xF4 then c1 >= 0x80 andalso c1 <= 0x8F
                             else c1 >= 0x80 andalso c1 <= 0xBF)
                in
                  if ok then loop (i + 4, line, col + 1)
                  else failAt (src, i, line, col, IniPos.Utf8, "U004", "invalid 4-byte UTF-8 sequence")
                end
            else
              failAt (src, i, line, col, IniPos.Utf8, "U005", "invalid UTF-8 lead byte")
          end
    in
      loop (0, 1, 1)
    end

  fun bomBytes (scheme : Encoding.scheme) : Word8Vector.vector =
    case scheme of
      Encoding.Utf8 => Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF]
    | Encoding.Utf16 => Word8Vector.fromList [0wxFE, 0wxFF]
    | Encoding.Utf16BE => Word8Vector.fromList [0wxFE, 0wxFF]
    | Encoding.Utf16LE => Word8Vector.fromList [0wxFF, 0wxFE]
    | Encoding.Utf32 => Word8Vector.fromList [0wx00, 0wx00, 0wxFE, 0wxFF]
    | Encoding.Utf32BE => Word8Vector.fromList [0wx00, 0wx00, 0wxFE, 0wxFF]
    | Encoding.Utf32LE => Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wx00]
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
    totalBytes : int,
    phase : phase
  }

  fun newByteDecoder (cfg : IniConfig.config) : byte_decoder = {
    source = IniConfig.sourceNameOf cfg,
    forced = IniConfig.encodingOf cfg,
    allowBom = IniConfig.allowBomOf cfg,
    maxInputBytes = #maxInputBytes (IniConfig.limitsOf cfg),
    totalBytes = 0,
    phase = Sniffing (Word8Vector.fromList [])
  }

  fun checkMaxInput (d : byte_decoder, extra : int) : int =
    let
      val nextTotal = #totalBytes d + extra
    in
      case #maxInputBytes d of
        SOME lim =>
          if nextTotal > lim then
            failAt (#source d, nextTotal, 1, 1, IniPos.Limit, "L001",
                    "input size exceeds maxInputBytes (" ^ Int.toString lim ^ ")")
          else nextTotal
      | NONE => nextTotal
    end

  fun resolveSniff (d : byte_decoder, buf : Word8Vector.vector)
      : string * {encoding : Encoding.scheme, hasBom : bool} * phase =
    let
      val bomOpt = Encoding.sniffBom (Word8VectorSlice.full buf)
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
      val restSlice = Word8VectorSlice.slice (buf, skip, NONE)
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
              val combined = Word8Vector.concat [prev, Word8VectorSlice.vector slice]
            in
              if Word8Vector.length combined < 4 then
                ("", NONE, upd (Sniffing combined))
              else
                let
                  val (text, info, ph) = resolveSniff (d, combined)
                in
                  (text, SOME info, upd ph)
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
                    failAt (#source d, offset, 1, 1, cat, "E003", message)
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
          val (text1, info, ph) = resolveSniff (d, prev)
          val text2 =
            case ph of
              Active {scheme, dec, ...} =>
                (Encoding.finishDecode dec
                 handle Encoding.EncodingError {offset, message, ...} =>
                   let val cat = if scheme = Encoding.Utf8 then IniPos.Utf8 else IniPos.Encoding
                   in failAt (#source d, offset, 1, 1, cat, "E004", message) end)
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
              in failAt (#source d, offset, 1, 1, cat, "E004", message) end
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

  (* ---- Atomic POSIX file I/O helpers ---- *)
  val tmpSeq = ref 0

  fun ioErr (code, msg) =
    raise mkError (IniPos.Io, code, msg, IniPos.emptySpan, NONE)

  fun readFileBytes (path : string) : Word8Vector.vector =
    let
      val ins =
        BinIO.openIn path
        handle IO.Io {name, ...} => ioErr ("IO01", "cannot open file: " ^ name)
      val bytes =
        (BinIO.inputAll ins before BinIO.closeIn ins)
        handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
    in
      bytes
    end

  fun writeAllFd (fd : Posix.IO.file_desc, bytes : Word8Vector.vector) : unit =
    let
      val len = Word8Vector.length bytes
      fun loop off =
        if off >= len then ()
        else
          let
            val slice = Word8VectorSlice.slice (bytes, off, NONE)
            val wrote = Posix.IO.writeVec (fd, slice)
          in
            if wrote <= 0 then ioErr ("IO02", "short write to file")
            else loop (off + wrote)
          end
    in
      loop 0
    end

  fun atomicWriteBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val seq = !tmpSeq
      val () = tmpSeq := seq + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val tmpPath = path ^ ".ini.tmp." ^ Int.toString pid ^ "." ^ Int.toString seq
      val mode = Posix.FileSys.S.flags [
        Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr,
        Posix.FileSys.S.irgrp, Posix.FileSys.S.iroth
      ]
      val fd =
        Posix.FileSys.createf (
          tmpPath,
          Posix.FileSys.O_WRONLY,
          Posix.FileSys.O.flags [Posix.FileSys.O.trunc, Posix.FileSys.O.excl],
          mode
        )
        handle OS.SysErr (msg, _) => ioErr ("IO03", "cannot create temp file " ^ tmpPath ^ ": " ^ msg)
      fun cleanup () =
        (Posix.IO.close fd handle _ => ();
         OS.FileSys.remove tmpPath handle _ => ())
      val () =
        (writeAllFd (fd, bytes);
         Posix.IO.fsync fd;
         Posix.IO.close fd;
         OS.FileSys.rename {old = tmpPath, new = path})
        handle IniPos.IniError e => (cleanup (); raise IniPos.IniError e)
             | OS.SysErr (msg, _) => (cleanup (); ioErr ("IO04", "atomic write failed for " ^ path ^ ": " ^ msg))
             | ex => (cleanup (); raise ex)
    in
      ()
    end
end
