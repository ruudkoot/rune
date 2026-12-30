(* Input decoding, CHARSET/SHUNCHAR checks, external entity fetching, and
   atomic POSIX file persistence for lib/sgml. *)
structure SgmlInput =
struct
  fun contextOf entStack =
    case entStack of
      [] => NONE
    | xs => SOME ("entities: " ^ String.concatWith " -> " xs)

  fun mkError (cat, code, msg, srcOpt, pos, entStack) =
    SgmlPos.SgmlError {
      category = cat,
      code = code,
      message = msg,
      span = SgmlPos.spanAt (srcOpt, pos),
      context = contextOf entStack
    }

  (* Decode raw bytes with BOM sniffing or explicit Encoding.scheme.
     Returns (decodedUtf8Text, detectedScheme, hadBom). *)
  fun decodeBytesWithMeta (encOpt : Encoding.scheme option, srcOpt : string option, bv : Word8Vector.vector)
      : string * Encoding.scheme * bool =
    let
      val slice = Word8VectorSlice.full bv
      val bomOpt = Encoding.sniffBom slice
      val (scheme, hadBom, payload) =
        case encOpt of
          SOME s =>
            (case bomOpt of
               SOME (Encoding.BomUtf8, n) =>
                 if s = Encoding.Utf8 then (s, true, Word8VectorSlice.subslice (slice, n, NONE))
                 else (s, false, slice)
             | SOME (Encoding.BomUtf16BE, n) =>
                 if s = Encoding.Utf16 then (s, true, slice)
                 else if s = Encoding.Utf16BE then (s, true, Word8VectorSlice.subslice (slice, n, NONE))
                 else (s, false, slice)
             | SOME (Encoding.BomUtf16LE, n) =>
                 if s = Encoding.Utf16 orelse s = Encoding.Utf16LE then
                   (Encoding.Utf16LE, true, Word8VectorSlice.subslice (slice, n, NONE))
                 else (s, false, slice)
             | SOME (Encoding.BomUtf32BE, n) =>
                 if s = Encoding.Utf32 then (s, true, slice)
                 else if s = Encoding.Utf32BE then (s, true, Word8VectorSlice.subslice (slice, n, NONE))
                 else (s, false, slice)
             | SOME (Encoding.BomUtf32LE, n) =>
                 if s = Encoding.Utf32 orelse s = Encoding.Utf32LE then
                   (Encoding.Utf32LE, true, Word8VectorSlice.subslice (slice, n, NONE))
                 else (s, false, slice)
             | NONE => (s, false, slice))
        | NONE =>
            (case bomOpt of
               SOME (Encoding.BomUtf8, n) => (Encoding.Utf8, true, Word8VectorSlice.subslice (slice, n, NONE))
             | SOME (Encoding.BomUtf16BE, _) => (Encoding.Utf16, true, slice)
             | SOME (Encoding.BomUtf16LE, n) => (Encoding.Utf16LE, true, Word8VectorSlice.subslice (slice, n, NONE))
             | SOME (Encoding.BomUtf32BE, _) => (Encoding.Utf32, true, slice)
             | SOME (Encoding.BomUtf32LE, n) => (Encoding.Utf32LE, true, Word8VectorSlice.subslice (slice, n, NONE))
             | NONE => (Encoding.Utf8, false, slice))
      val vec = Word8VectorSlice.vector payload
      val text =
        Encoding.decodeBytes (scheme, vec)
        handle Encoding.EncodingError {offset, message, ...} =>
          raise mkError (SgmlPos.Encoding, "ENCODING", message, srcOpt,
                         {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, [])
    in
      (text, scheme, hadBom)
    end

  fun encodeBytesWithMeta (scheme : Encoding.scheme, hadBom : bool, text : string) : Word8Vector.vector =
    let
      val body =
        Encoding.encodeString (scheme, text)
        handle Encoding.EncodingError {offset, message, ...} =>
          raise mkError (SgmlPos.Encoding, "ENCODE", message, NONE,
                         {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}, [])
    in
      if not hadBom then body
      else
        case scheme of
          Encoding.Utf8 =>
            Word8Vector.concat [Encoding.bomBytes Encoding.BomUtf8, body]
        | Encoding.Utf16LE =>
            Word8Vector.concat [Encoding.bomBytes Encoding.BomUtf16LE, body]
        | Encoding.Utf16BE =>
            Word8Vector.concat [Encoding.bomBytes Encoding.BomUtf16BE, body]
        | Encoding.Utf32LE =>
            Word8Vector.concat [Encoding.bomBytes Encoding.BomUtf32LE, body]
        | Encoding.Utf32BE =>
            Word8Vector.concat [Encoding.bomBytes Encoding.BomUtf32BE, body]
        | _ => body
    end

  fun validateUtf8 (srcOpt : string option, text : string) : unit =
    if Utf8.isValid text then ()
    else
      raise mkError (SgmlPos.Encoding, "UTF8", "invalid UTF-8 byte sequence in SGML input",
                     srcOpt, SgmlPos.start, [])

  (* Check whether code point `cp` is declared UNUSED in the document CHARSET. *)
  fun isUnusedInCharset (cs : SgmlDecl.charset, cp : int) : bool =
    let
      fun checkBlocks [] = false
        | checkBlocks ({ranges, ...} :: rest) =
            let
              fun checkRanges [] = checkBlocks rest
                | checkRanges ({first, count, target} :: rrest) =
                    if count > 0 andalso cp >= first andalso cp - first < count then
                      (case target of SgmlDecl.Unused => true | _ => false)
                    else checkRanges rrest
            in checkRanges ranges
            end
    in
      checkBlocks cs
    end

  (* Check whether a character code is non-SGML / forbidden control. *)
  fun isNonSgmlChar (decl : SgmlDecl.decl, cp : int) : bool =
    if cp < 0 orelse cp > 0x10FFFF then true
    else if cp >= 0xD800 andalso cp <= 0xDFFF then true
    else isUnusedInCharset (SgmlDecl.charsetOf decl, cp)

  fun readAllBytes (maxOpt : IntInf.int option, path : string) : Word8Vector.vector option =
    (case maxOpt of
       SOME lim => SOME (FileIo.readBytesBounded (lim, path))
     | NONE => SOME (FileIo.readBytes path))
    handle IO.Io _ => NONE
         | FileIo.FileTooLarge {path = p, limit} =>
             raise mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
               "SGML external entity '" ^ p ^ "' exceeded maxInputBytes limit of " ^ IntInf.toString limit ^ " bytes",
               SOME p, {byteOffset = limit, bitOffset = 0, line = 0, column = 0}, [])

  fun resolveSystemPath (baseUriOpt : string option, sysId : string) : string =
    if String.size sysId > 0 andalso String.sub (sysId, 0) = #"/" then sysId
    else
      case baseUriOpt of
        NONE => sysId
      | SOME base =>
          let
            val {dir, ...} = OS.Path.splitDirFile base
            val d = if dir = "" then "." else dir
          in OS.Path.mkCanonical (OS.Path.concat (d, sysId))
          end

  (* Build an SGML entity declaration file from an offline `Entities.set`
     (for offline ISO 8879 entity set resolution via `lib/entities`). *)
  fun synthesizeIsoEntitySet (s : Entities.set) : string =
    let
      val entries = Entities.setEntries s
      val buf = CharBuf.new (Vector.length entries * 32)
      fun emitOne (name, repl) =
        (CharBuf.pushString (buf, "<!ENTITY ");
         CharBuf.pushString (buf, name);
         CharBuf.pushString (buf, " CDATA \"");
         let
           val n = String.size repl
           fun esc i =
             if i >= n then ()
             else
               let val c = String.sub (repl, i)
               in
                 if c = #"\"" then CharBuf.pushString (buf, "&#34;")
                 else if c = #"&" then CharBuf.pushString (buf, "&#38;")
                 else if c = #"%" then CharBuf.pushString (buf, "&#37;")
                 else CharBuf.pushChar (buf, c);
                 esc (i + 1)
               end
         in esc 0
         end;
         CharBuf.pushString (buf, "\">\n"))
      val () = Vector.app emitOne entries
    in
      CharBuf.toString buf
    end

  fun decodeExternalBytes (encOpt : Encoding.scheme option, pathOpt : string option, bv : Word8Vector.vector)
      : string * Encoding.scheme option =
    let
      val (t, s, _) = decodeBytesWithMeta (encOpt, pathOpt, bv)
    in (t, SOME s)
    end
    handle SgmlPos.SgmlError _ =>
      (* Legacy SGML DTD/entity files on disk (e.g. DocBook/ISO 8859-1) may
         contain ISO-8859-1 comments when no encoding was forced. *)
      (case encOpt of
         NONE => (Encoding.decodeBytes (Encoding.Iso8859_1, bv), SOME Encoding.Iso8859_1)
       | SOME _ =>
           raise mkError (SgmlPos.Encoding, "ENCODING", "failed to decode external entity",
                          pathOpt, SgmlPos.start, []))

  (* Fetch an external entity according to `SgmlConfig.resolverOf cfg`.
     Returns `SOME (text, encodingOpt, resolvedSystemIdOpt)` or `NONE`. *)
  fun fetchExternal (cfg : SgmlConfig.config, req : SgmlConfig.external_request)
      : (string * Encoding.scheme option * string option) option =
    let
      fun lookupAssoc (_, []) = NONE
        | lookupAssoc (k, (k0, v) :: rest) = if k = k0 then SOME v else lookupAssoc (k, rest)
    in
      case SgmlConfig.resolverOf cfg of
        SgmlConfig.Deny => NONE
      | SgmlConfig.InMemory {byPublic, bySystem, byEntity} =>
          let
            val r1 =
              case #publicId req of
                SOME p => lookupAssoc (SgmlCatalog.normalizePublicId p, byPublic)
              | NONE => NONE
            val r2 =
              case r1 of
                SOME _ => r1
              | NONE =>
                  (case #systemId req of
                     SOME s => lookupAssoc (s, bySystem)
                   | NONE => NONE)
            val r3 =
              case r2 of
                SOME _ => r2
              | NONE =>
                  (case #name req of
                     SOME n => lookupAssoc (n, byEntity)
                   | NONE => NONE)
          in
            Option.map (fn t => (t, SOME Encoding.Utf8, #systemId req)) r3
          end
      | SgmlConfig.Catalog {catalog, allowFilesystem, offlineIsoEntities} =>
          let
            val lkind =
              case #kind req of
                SgmlConfig.DtdEntity =>
                  (case #name req of
                     SOME n => SgmlCatalog.LookupDoctype n
                   | NONE => SgmlCatalog.LookupPublic (Option.getOpt (#publicId req, "")))
              | SgmlConfig.LpdEntity =>
                  SgmlCatalog.LookupLinktype (Option.getOpt (#name req, ""))
              | SgmlConfig.ParameterEntity =>
                  (case #publicId req of
                     SOME p => SgmlCatalog.LookupPublic p
                   | NONE => SgmlCatalog.LookupEntity ("%" ^ Option.getOpt (#name req, "")))
              | SgmlConfig.GeneralEntity =>
                  (case #publicId req of
                     SOME p => SgmlCatalog.LookupPublic p
                   | NONE => SgmlCatalog.LookupEntity (Option.getOpt (#name req, "")))
              | _ =>
                  (case #publicId req of
                     SOME p => SgmlCatalog.LookupPublic p
                   | NONE => SgmlCatalog.LookupSystem (Option.getOpt (#systemId req, "")))

            fun isSafeFsPath (p : string) : bool =
              String.size p > 0
              andalso not (CharVector.exists (fn c => c = #"\000") p)
              andalso not ((Uri.hasScheme (Uri.parse (Uri.Rfc3986, p))) handle Uri.InvalidUri _ => false)

            val resolvedPathOpt =
              case SgmlCatalog.resolve catalog {
                     publicId = #publicId req,
                     systemId = #systemId req,
                     kind = lkind
                   } of
                SOME p => if isSafeFsPath p then SOME p else NONE
              | NONE =>
                  (case #systemId req of
                     SOME s =>
                       if isSafeFsPath s then SOME (resolveSystemPath (#baseUri req, s))
                       else NONE
                   | NONE => NONE)

            fun tryFs () =
              if not allowFilesystem then NONE
              else
                case resolvedPathOpt of
                  NONE => NONE
                | SOME path =>
                    let
                      val maxOpt = Option.map IntInf.fromInt (#maxInputBytes (SgmlConfig.limitsOf cfg))
                    in
                      case readAllBytes (maxOpt, path) of
                        SOME bv =>
                          let val (txt, enc) = decodeExternalBytes (SgmlConfig.encodingOf cfg, SOME path, bv)
                          in SOME (txt, enc, SOME path)
                          end
                      | NONE => NONE
                    end
          in
            case tryFs () of
              SOME r => SOME r
            | NONE =>
                if offlineIsoEntities then
                  (case #publicId req of
                     SOME p =>
                       (case SgmlCatalog.resolveIsoEntities p of
                          SOME eset => SOME (synthesizeIsoEntitySet eset, SOME Encoding.Utf8, SOME p)
                        | NONE => NONE)
                   | NONE => NONE)
                else NONE
          end
      | SgmlConfig.Custom f =>
          (case f req of
             NONE => NONE
           | SOME (SgmlConfig.Text {text, systemId}) => SOME (text, SOME Encoding.Utf8, systemId)
           | SOME (SgmlConfig.Bytes {bytes, encoding, systemId}) =>
               let val (txt, enc) = decodeExternalBytes (encoding, systemId, bytes)
               in SOME (txt, enc, systemId)
               end
           | SOME (SgmlConfig.Stream {stream, close, encoding, systemId}) =>
               let
                 val maxOpt = Option.map IntInf.fromInt (#maxInputBytes (SgmlConfig.limitsOf cfg))
                 val pb = PullBuf.fromInstream {instream = stream, chunkSize = 16384, maxBytes = maxOpt}
                 fun loop acc =
                   let
                     val v = PullBuf.takeUpTo (pb, 16384)
                       handle PullBuf.StreamLimitExceeded {limit} =>
                         raise mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
                           "SGML external stream exceeded maxInputBytes limit of " ^ IntInf.toString limit ^ " bytes",
                           systemId, {byteOffset = limit, bitOffset = 0, line = 0, column = 0}, [])
                   in
                     if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc)
                     else loop (v :: acc)
                   end
                 val bv = loop []
                   handle ex => (if close then BinIO.closeIn stream else (); raise ex)
                 val () = if close then BinIO.closeIn stream else ()
                 val (txt, enc) = decodeExternalBytes (encoding, systemId, bv)
               in SOME (txt, enc, systemId)
               end)
    end

  (* Crash-atomic file replacement via `lib/io` (`FileIo`). *)
  val writeBytesAtomic : string * Word8Vector.vector -> unit =
    FileIo.writeBytesAtomic
end
