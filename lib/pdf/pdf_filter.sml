(* PDF 1.7 and PDF 2.0 stream filter pipeline implementation
   (ISO 32000-2 section 7.4). *)

(* Implements: PDF_FILTER *)
structure PdfFilter :> PDF_FILTER =
struct
  type limits = {maxOutputBytes : int, maxChainDepth : int}

  val defaultLimits : limits = {
    maxOutputBytes = 64 * 1024 * 1024,
    maxChainDepth = 8
  }

  fun failLimit offOpt msg =
    PdfLex.fail PdfCos.LimitExceeded offOpt msg

  fun failFilter offOpt msg =
    PdfLex.fail PdfCos.InvalidStreamFilter offOpt msg

  fun failEncrypted offOpt msg =
    PdfLex.fail PdfCos.EncryptedDocument offOpt msg

  fun checkMaxOut (maxOut : int option, needed : int, off : int) : unit =
    case maxOut of
      NONE => ()
    | SOME cap =>
        if needed > cap then
          failLimit (SOME off) "stream filter output exceeded maxOutputBytes limit"
        else ()

  fun validateLimitOpt (maxOut : int option) : unit =
    case maxOut of
      NONE => ()
    | SOME cap =>
        if cap < 0 then failLimit NONE "negative maxOutputBytes limit"
        else ()

  (* ---- ASCIIHexDecode / Encode (ISO 32000-2 section 7.4.2) ---- *)

  fun asciiHexEncode (v : Word8Vector.vector) : Word8Vector.vector =
    Byte.stringToBytes (Hex.encodeUpper v ^ ">")

  fun initCapFor (est : int, maxOut : int option) : int =
    let
      val capped = Int.min (65536, Int.max (16, est))
    in
      case maxOut of
        NONE => capped
      | SOME cap => Int.min (capped, Int.max (16, cap))
    end

  fun asciiHexDecode (maxOut : int option) (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val () = validateLimitOpt maxOut
      val n = Word8Vector.length v
      val b = PdfLex.mkBuf (initCapFor (n div 2, maxOut))
      fun pushChecked (byteVal : int, off : int) = (
        checkMaxOut (maxOut, PdfLex.bufLength b + 1, off);
        PdfLex.bufPushIntByte (b, byteVal)
      )
      fun loop (i, pending : int option) =
        if i >= n then
          case pending of
            NONE => ()
          | SOME hi => pushChecked (hi * 16, i)
        else
          let val c = Word8.toInt (Word8Vector.sub (v, i))
          in
            if c = 0x3E (* '>' EOD *) then
              case pending of
                NONE => ()
              | SOME hi => pushChecked (hi * 16, i)
            else if PdfLex.isWhitespaceByte c then
              loop (i + 1, pending)
            else
              case PdfLex.hexDigitVal c of
                SOME d =>
                  (case pending of
                     NONE => loop (i + 1, SOME d)
                   | SOME hi => (
                       pushChecked (hi * 16 + d, i);
                       loop (i + 1, NONE)
                     ))
              | NONE =>
                  failFilter (SOME i) "invalid character in ASCIIHexDecode stream"
          end
    in
      loop (0, NONE);
      PdfLex.bufToVector b
    end

  (* ---- ASCII85Decode / Encode (ISO 32000-2 section 7.4.3) ---- *)

  fun ascii85Encode (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val est = if n > 65536 then 65536 else n + (n div 4) + 8
      val b = PdfLex.mkBuf est
      val w85 = Word32.fromInt 85

      fun emit5 (w : Word32.word, count : int) : unit =
        let
          val d4 = Word32.toInt (Word32.mod (w, w85))
          val w3 = Word32.div (w, w85)
          val d3 = Word32.toInt (Word32.mod (w3, w85))
          val w2 = Word32.div (w3, w85)
          val d2 = Word32.toInt (Word32.mod (w2, w85))
          val w1 = Word32.div (w2, w85)
          val d1 = Word32.toInt (Word32.mod (w1, w85))
          val d0 = Word32.toInt (Word32.div (w1, w85))
        in
          if count >= 1 then PdfLex.bufPushIntByte (b, d0 + 33) else ();
          if count >= 2 then PdfLex.bufPushIntByte (b, d1 + 33) else ();
          if count >= 3 then PdfLex.bufPushIntByte (b, d2 + 33) else ();
          if count >= 4 then PdfLex.bufPushIntByte (b, d3 + 33) else ();
          if count >= 5 then PdfLex.bufPushIntByte (b, d4 + 33) else ()
        end

      fun pack4 (b0, b1, b2, b3) : Word32.word =
        Word32.orb (
          Word32.orb (Word32.<< (Word32.fromInt b0, 0w24),
                      Word32.<< (Word32.fromInt b1, 0w16)),
          Word32.orb (Word32.<< (Word32.fromInt b2, 0w8),
                      Word32.fromInt b3))

      fun byteOr0 i =
        if i < n then Word8.toInt (Word8Vector.sub (v, i)) else 0

      fun loop i =
        if i >= n then ()
        else if i + 4 <= n then
          let
            val w = Binary.getU32BE (v, i)
          in
            if w = 0w0 then PdfLex.bufPushIntByte (b, 0x7A) (* 'z' *)
            else emit5 (w, 5);
            loop (i + 4)
          end
        else
          let
            val rem = n - i
            val w = pack4 (byteOr0 i, byteOr0 (i + 1), byteOr0 (i + 2), byteOr0 (i + 3))
          in
            emit5 (w, rem + 1)
          end
    in
      loop 0;
      PdfLex.bufPushString (b, "~>");
      PdfLex.bufToVector b
    end

  fun ascii85Decode (maxOut : int option) (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val () = validateLimitOpt maxOut
      val n = Word8Vector.length v
      val b = PdfLex.mkBuf (initCapFor (n - (n div 5), maxOut))
      (* 0xFFFFFFFF = 85 * 50529027 + 0; fits safely in 31-bit signed int *)
      val maxAcc3 = 50529027

      fun emitWord (d0, d1, d2, d3, d4, emitBytes : int, off : int) : unit =
        let
          val acc3 = ((d0 * 85 + d1) * 85 + d2) * 85 + d3
          val () =
            if acc3 > maxAcc3 orelse (acc3 = maxAcc3 andalso d4 > 0) then
              failFilter (SOME off) "ASCII85Decode tuple exceeds 2^32 - 1"
            else ()
          val w = Word32.+ (Word32.* (Word32.fromInt acc3, 0w85), Word32.fromInt d4)
          val () = checkMaxOut (maxOut, PdfLex.bufLength b + emitBytes, off)
          fun byteOf sh = Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF))
        in
          if emitBytes >= 1 then PdfLex.bufPushIntByte (b, byteOf 0w24) else ();
          if emitBytes >= 2 then PdfLex.bufPushIntByte (b, byteOf 0w16) else ();
          if emitBytes >= 3 then PdfLex.bufPushIntByte (b, byteOf 0w8) else ();
          if emitBytes >= 4 then PdfLex.bufPushIntByte (b, byteOf 0w0) else ()
        end

      fun finishGroup (cnt, d0, d1, d2, d3, off) =
        case cnt of
          0 => ()
        | 1 => failFilter (SOME off) "truncated 1-character final ASCII85Decode group"
        | 2 => emitWord (d0, d1, 84, 84, 84, 1, off)
        | 3 => emitWord (d0, d1, d2, 84, 84, 2, off)
        | 4 => emitWord (d0, d1, d2, d3, 84, 3, off)
        | _ => ()

      fun loop (i, cnt, d0, d1, d2, d3) =
        if i >= n then
          finishGroup (cnt, d0, d1, d2, d3, i)
        else
          let val c = Word8.toInt (Word8Vector.sub (v, i))
          in
            if PdfLex.isWhitespaceByte c then
              loop (i + 1, cnt, d0, d1, d2, d3)
            else if c = 0x7E (* '~' *) then
              if i + 1 < n andalso Word8.toInt (Word8Vector.sub (v, i + 1)) = 0x3E then
                finishGroup (cnt, d0, d1, d2, d3, i)
              else
                failFilter (SOME i) "expected '>' after '~' in ASCII85Decode EOD"
            else if c = 0x7A (* 'z' *) then
              if cnt <> 0 then
                failFilter (SOME i) "'z' shorthand inside incomplete ASCII85Decode tuple"
              else (
                checkMaxOut (maxOut, PdfLex.bufLength b + 4, i);
                PdfLex.bufPushIntByte (b, 0);
                PdfLex.bufPushIntByte (b, 0);
                PdfLex.bufPushIntByte (b, 0);
                PdfLex.bufPushIntByte (b, 0);
                loop (i + 1, 0, 0, 0, 0, 0)
              )
            else if c >= 0x21 andalso c <= 0x75 then
              let val d = c - 0x21
              in
                case cnt of
                  0 => loop (i + 1, 1, d, 0, 0, 0)
                | 1 => loop (i + 1, 2, d0, d, 0, 0)
                | 2 => loop (i + 1, 3, d0, d1, d, 0)
                | 3 => loop (i + 1, 4, d0, d1, d2, d)
                | _ => (
                    emitWord (d0, d1, d2, d3, d, 4, i);
                    loop (i + 1, 0, 0, 0, 0, 0)
                  )
              end
            else
              failFilter (SOME i) "invalid character in ASCII85Decode stream"
          end
    in
      loop (0, 0, 0, 0, 0, 0);
      PdfLex.bufToVector b
    end

  (* ---- Flate encode ---- *)

  fun mapCompressError (f : unit -> 'a) : 'a =
    f ()
    handle Deflate.CompressError {code, message, byteOffset} =>
      if code = "OUTPUT-LIMIT" then
        failLimit (SOME byteOffset) message
      else
        failFilter (SOME byteOffset) (code ^ ": " ^ message)

  fun flateEncode {level, predictor} (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val prepped =
        case predictor of
          NONE => data
        | SOME p =>
            if #kind p = Predictor.PredNone then data
            else mapCompressError (fn () => Predictor.apply p data)
    in
      Zlib.compress level prepped
    end

  (* ---- Stream filter pipeline decoding ---- *)

  fun resolveDictInt (st : PdfCos.store, d : (string * PdfCos.obj) list, key : string, def : int) : int =
    case PdfCos.dictGet (d, key) of
      NONE => def
    | SOME raw =>
        (case PdfCos.resolve (st, raw) of
           PdfCos.Null => def
         | PdfCos.Int k => k
         | _ => failFilter NONE ("non-integer /" ^ key ^ " in /DecodeParms"))

  fun resolveDictBool (st : PdfCos.store, d : (string * PdfCos.obj) list, key : string, def : bool) : bool =
    case PdfCos.dictGet (d, key) of
      NONE => def
    | SOME raw =>
        (case PdfCos.resolve (st, raw) of
           PdfCos.Null => def
         | PdfCos.Bool b => b
         | _ => failFilter NONE ("non-boolean /" ^ key ^ " in /DecodeParms"))

  fun applyPredictorIfAny (st : PdfCos.store, parmsOpt : (string * PdfCos.obj) list option,
                           data : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length data = 0 then data
    else
      case parmsOpt of
      NONE => data
    | SOME d =>
        let
          val predCode = resolveDictInt (st, d, "Predictor", 1)
        in
          if predCode = 1 then data
          else if predCode <> 2 andalso (predCode < 10 orelse predCode > 15) then
            failFilter NONE ("unsupported /Predictor " ^ PdfLex.formatInt predCode)
          else
            case Predictor.fromPdfCode predCode of
              NONE => failFilter NONE ("unsupported /Predictor " ^ PdfLex.formatInt predCode)
            | SOME kind =>
                let
                  val cols = resolveDictInt (st, d, "Columns", 1)
                  val colors = resolveDictInt (st, d, "Colors", 1)
                  val bpc = resolveDictInt (st, d, "BitsPerComponent", 8)
                  val p : Predictor.params = {
                    kind = kind,
                    columns = cols,
                    colors = colors,
                    bitsPerComponent = bpc
                  }
                in
                  mapCompressError (fn () => Predictor.unapply p data)
                end
        end

  fun decodeFlate (maxOut : int, data : Word8Vector.vector) : Word8Vector.vector =
    Zlib.decompressWithLimit (SOME maxOut) data
    handle Deflate.CompressError {code, message, byteOffset} =>
      if code = "OUTPUT-LIMIT" then
        failLimit (SOME byteOffset) message
      else if code = "ZLIB-HEADER" then
        mapCompressError (fn () => Deflate.decompressWithLimit (SOME maxOut) data)
      else
        failFilter (SOME byteOffset) (code ^ ": " ^ message)

  fun decodeCcitt (st : PdfCos.store, maxOut : int, parmsOpt : (string * PdfCos.obj) list option,
                   data : Word8Vector.vector) : Word8Vector.vector =
    let
      val () = validateLimitOpt (SOME maxOut)
      val d = case parmsOpt of SOME x => x | NONE => []
      val k = resolveDictInt (st, d, "K", 0)
      val mode =
        if k < 0 then Ccitt.Group4
        else if k = 0 then Ccitt.Group3_1D
        else Ccitt.Group3_2D k
      val cols = resolveDictInt (st, d, "Columns", 1728)
      val () =
        if cols <= 0 then failFilter NONE "non-positive /Columns in CCITTFaxDecode"
        else ()
      val rowsRaw = resolveDictInt (st, d, "Rows", 0)
      val rows =
        if rowsRaw < 0 then failFilter NONE "negative /Rows in CCITTFaxDecode"
        else if rowsRaw = 0 then NONE
        else SOME rowsRaw
      val eol = resolveDictBool (st, d, "EndOfLine", false)
      val byteAlign = resolveDictBool (st, d, "EncodedByteAlign", false)
      val eob = resolveDictBool (st, d, "EndOfBlock", true)
      val blackIs1 = resolveDictBool (st, d, "BlackIs1", false)
      val params : Ccitt.params = {
        mode = mode,
        columns = cols,
        rows = rows,
        blackIs1 = blackIs1,
        endOfLine = eol,
        encodedByteAlign = byteAlign,
        endOfBlock = eob,
        lsbFirst = false,
        maxOutput = SOME maxOut
      }
    in
      mapCompressError (fn () => Ccitt.decode params data)
    end

  fun decodeSingleFilter (st : PdfCos.store, maxOut : int,
                          fname : string, parmsOpt : (string * PdfCos.obj) list option,
                          data : Word8Vector.vector) : Word8Vector.vector =
    case fname of
      "FlateDecode" =>
        applyPredictorIfAny (st, parmsOpt, decodeFlate (maxOut, data))
    | "Fl" =>
        applyPredictorIfAny (st, parmsOpt, decodeFlate (maxOut, data))
    | "LZWDecode" =>
        let
          val ec =
            case parmsOpt of
              NONE => 1
            | SOME d => resolveDictInt (st, d, "EarlyChange", 1)
          val () =
            if ec <> 0 andalso ec <> 1 then
              failFilter NONE ("invalid /EarlyChange " ^ PdfLex.formatInt ec ^ " in LZWDecode")
            else ()
          val out =
            mapCompressError (fn () =>
              Lzw.decompress {earlyChange = (ec = 1), maxOutput = SOME maxOut} data)
        in
          applyPredictorIfAny (st, parmsOpt, out)
        end
    | "LZW" =>
        let
          val ec =
            case parmsOpt of
              NONE => 1
            | SOME d => resolveDictInt (st, d, "EarlyChange", 1)
          val () =
            if ec <> 0 andalso ec <> 1 then
              failFilter NONE ("invalid /EarlyChange " ^ PdfLex.formatInt ec ^ " in LZWDecode")
            else ()
          val out =
            mapCompressError (fn () =>
              Lzw.decompress {earlyChange = (ec = 1), maxOutput = SOME maxOut} data)
        in
          applyPredictorIfAny (st, parmsOpt, out)
        end
    | "ASCIIHexDecode" => asciiHexDecode (SOME maxOut) data
    | "AHx" => asciiHexDecode (SOME maxOut) data
    | "ASCII85Decode" => ascii85Decode (SOME maxOut) data
    | "A85" => ascii85Decode (SOME maxOut) data
    | "RunLengthDecode" =>
        mapCompressError (fn () =>
          PackBits.decompressWith {eodOn128 = true, maxOutput = SOME maxOut} data)
    | "RL" =>
        mapCompressError (fn () =>
          PackBits.decompressWith {eodOn128 = true, maxOutput = SOME maxOut} data)
    | "CCITTFaxDecode" => decodeCcitt (st, maxOut, parmsOpt, data)
    | "CCF" => decodeCcitt (st, maxOut, parmsOpt, data)
    | "DCTDecode" => (
        checkMaxOut (SOME maxOut, Word8Vector.length data, 0);
        data
      )
    | "DCT" => (
        checkMaxOut (SOME maxOut, Word8Vector.length data, 0);
        data
      )
    | "Crypt" =>
        let
          val nameOpt =
            case parmsOpt of
              NONE => SOME "Identity"
            | SOME d =>
                (case PdfCos.dictGet (d, "Name") of
                   NONE => SOME "Identity"
                 | SOME raw =>
                     (case PdfCos.resolve (st, raw) of
                        PdfCos.Null => SOME "Identity"
                      | PdfCos.Name s => SOME s
                      | _ => failFilter NONE "non-name /Name in /Crypt /DecodeParms"))
        in
          case nameOpt of
            SOME "Identity" => (
              checkMaxOut (SOME maxOut, Word8Vector.length data, 0);
              data
            )
          | SOME other =>
              failEncrypted NONE ("encrypted stream filter /Crypt /Name /" ^ other)
          | NONE =>
              failEncrypted NONE "encrypted stream filter /Crypt"
        end
    | other =>
        failFilter NONE ("unsupported PDF stream filter /" ^ other)

  fun extractFilters (st : PdfCos.store, dict : (string * PdfCos.obj) list) : string list =
    case PdfCos.dictGet (dict, "Filter") of
      NONE => []
    | SOME raw =>
        (case PdfCos.resolve (st, raw) of
           PdfCos.Null => []
         | PdfCos.Name s => [s]
         | PdfCos.Array arr =>
             Vector.foldr (fn (el, acc) =>
               case PdfCos.resolve (st, el) of
                 PdfCos.Name s => s :: acc
               | _ => failFilter NONE "non-name element inside /Filter array") [] arr
         | _ => failFilter NONE "/Filter entry must be a name or array of names")

  fun extractDecodeParms (st : PdfCos.store, dict : (string * PdfCos.obj) list, nFilters : int)
      : (string * PdfCos.obj) list option list =
    let
      fun noneList k = List.tabulate (k, fn _ => NONE)
    in
      if nFilters = 0 then []
      else
        case PdfCos.dictGet (dict, "DecodeParms") of
          NONE => noneList nFilters
        | SOME raw =>
            (case PdfCos.resolve (st, raw) of
               PdfCos.Null => noneList nFilters
             | PdfCos.Dict d =>
                 if nFilters = 1 then [SOME d]
                 else failFilter NONE "/DecodeParms must be an array when multiple filters are specified"
             | PdfCos.Array arr =>
                 let
                   val m = Vector.length arr
                   val () =
                     if m > nFilters then
                       failFilter NONE "/DecodeParms array has more entries than /Filter"
                     else ()
                   val parsed =
                     List.tabulate (m, fn i =>
                       case PdfCos.resolve (st, Vector.sub (arr, i)) of
                         PdfCos.Null => NONE
                       | PdfCos.Dict d => SOME d
                       | _ => failFilter NONE "non-dict element inside /DecodeParms array")
                 in
                   parsed @ noneList (nFilters - m)
                 end
             | _ => failFilter NONE "/DecodeParms must be a dictionary, array, or null")
    end

  fun decodeStream ({maxOutputBytes, maxChainDepth} : limits)
                   (st : PdfCos.store, dict : (string * PdfCos.obj) list,
                    rawData : Word8Vector.vector) : Word8Vector.vector =
    let
      val () =
        if maxOutputBytes < 0 orelse maxChainDepth < 0 then
          failLimit NONE "negative stream filter limit"
        else ()
      val filters = extractFilters (st, dict)
      val nFilters = List.length filters
      val () =
        if nFilters > maxChainDepth then
          failLimit NONE
            ("filter chain length " ^ PdfLex.formatInt nFilters
             ^ " exceeds maxChainDepth " ^ PdfLex.formatInt maxChainDepth)
        else ()
      val parms = extractDecodeParms (st, dict, nFilters)
      fun run ([], _, cur) = (
            checkMaxOut (SOME maxOutputBytes, Word8Vector.length cur, 0);
            cur
          )
        | run (f :: fs, p :: ps, cur) =
            let val next = decodeSingleFilter (st, maxOutputBytes, f, p, cur)
            in run (fs, ps, next) end
        | run (f :: fs, [], cur) =
            let val next = decodeSingleFilter (st, maxOutputBytes, f, NONE, cur)
            in run (fs, [], next) end
    in
      run (filters, parms, rawData)
    end
end
