(* YAML 1.2.2 section 5.2 byte-stream encoding detection (BOM & BOM-less) and
   streaming UTF-8 decoding over lib/encoding (docs/plans/lib/yaml.md, M2). *)
structure YamlInput =
struct
  fun encError (src : string option, offset : int, code : string, msg : string) =
    let
      val p : YamlPos.pos = {byteOffset = IntInf.fromInt offset, bitOffset = 0, line = 1, column = 1}
    in
      raise YamlPos.YamlError {
        category = YamlPos.Encoding,
        code = code,
        message = msg,
        span = {source = src, startPos = p, endPos = p},
        context = NONE
      }
    end

  (* YAML 1.2.2 section 5.2 Table 5.1 encoding & BOM detection from leading bytes.
     Returns (scheme, bomBytesToSkip). *)
  fun detectEncoding (bytes : Word8Vector.vector) : Encoding.scheme * int =
    case Encoding.sniffBom (Word8VectorSlice.full bytes) of
      SOME (Encoding.BomUtf32BE, len) => (Encoding.Utf32BE, len)
    | SOME (Encoding.BomUtf32LE, len) => (Encoding.Utf32LE, len)
    | SOME (Encoding.BomUtf16BE, len) => (Encoding.Utf16BE, len)
    | SOME (Encoding.BomUtf16LE, len) => (Encoding.Utf16LE, len)
    | SOME (Encoding.BomUtf8, len) => (Encoding.Utf8, len)
    | NONE =>
        let
          val n = Word8Vector.length bytes
          fun b i = Word8.toInt (Word8Vector.sub (bytes, i))
        in
          if n >= 4 andalso b 0 = 0x00 andalso b 1 = 0x00 andalso b 2 = 0x00 andalso b 3 <> 0x00 then
            (Encoding.Utf32BE, 0)
          else if n >= 4 andalso b 0 <> 0x00 andalso b 1 = 0x00 andalso b 2 = 0x00 andalso b 3 = 0x00 then
            (Encoding.Utf32LE, 0)
          else if n >= 2 andalso b 0 = 0x00 andalso b 1 <> 0x00 then
            (Encoding.Utf16BE, 0)
          else if n >= 2 andalso b 0 <> 0x00 andalso b 1 = 0x00 then
            (Encoding.Utf16LE, 0)
          else
            (Encoding.Utf8, 0)
        end

  fun isSupportedYamlEncoding enc =
    case enc of
      Encoding.Utf8 => true
    | Encoding.Utf16 => true
    | Encoding.Utf16BE => true
    | Encoding.Utf16LE => true
    | Encoding.Utf32 => true
    | Encoding.Utf32BE => true
    | Encoding.Utf32LE => true
    | Encoding.Ascii => true
    | _ => false

  (* Streaming stateful byte-to-UTF-8 decoder that buffers up to 4 initial bytes
     to auto-detect encoding cleanly across arbitrary 1-byte chunk splits. *)
  datatype dec_phase =
      Sniffing of Word8Vector.vector
    | Active of {scheme : Encoding.scheme, dec : Encoding.decoder}

  type decoder = {
    source : string option,
    forced : Encoding.scheme option,
    phase : dec_phase,
    totalBytes : int,
    maxInputBytes : int option
  }

  fun newDecoder (cfg : YamlConfig.config) : decoder =
    let
      val src = YamlConfig.sourceNameOf cfg
      val forced = YamlConfig.encodingOf cfg
      val maxBytes = #maxInputBytes (YamlConfig.limitsOf cfg)
      val () =
        case forced of
          SOME enc =>
            if isSupportedYamlEncoding enc then ()
            else encError (src, 0, "E001", "unsupported YAML encoding: " ^ Encoding.name enc)
        | NONE => ()
    in
      {
        source = src,
        forced = forced,
        phase = Sniffing (Word8Vector.fromList []),
        totalBytes = 0,
        maxInputBytes = maxBytes
      }
    end

  fun checkInputLimit (d : decoder, extra : int) : int =
    let
      val nextTotal = #totalBytes d + extra
    in
      case #maxInputBytes d of
        SOME lim =>
          if nextTotal > lim then
            raise YamlPos.YamlError {
              category = YamlPos.Limit,
              code = "L001",
              message = "input exceeds maxInputBytes limit (" ^ Int.toString lim ^ ")",
              span = {source = #source d, startPos = {byteOffset = IntInf.fromInt nextTotal, bitOffset = 0, line = 1, column = 1},
                      endPos = {byteOffset = IntInf.fromInt nextTotal, bitOffset = 0, line = 1, column = 1}},
              context = NONE
            }
          else nextTotal
      | NONE => nextTotal
    end

  fun wrapDecode (src : string option) (f : unit -> 'a) : 'a =
    f ()
    handle Encoding.EncodingError {offset, scheme, message} =>
      encError (src, offset, "E002", Encoding.name scheme ^ ": " ^ message)

  fun startActive (d : decoder, buf : Word8Vector.vector) : string * Encoding.scheme * decoder =
    let
      val (scheme, skip) =
        case #forced d of
          SOME enc =>
            (* Strip matching leading BOM if present for forced UTF encodings *)
            let val (det, detSkip) = detectEncoding buf in
              if enc = Encoding.Utf8 andalso det = Encoding.Utf8 andalso detSkip = 3 then
                (Encoding.Utf8, 3)
              else if enc = Encoding.Utf16 andalso (det = Encoding.Utf16BE orelse det = Encoding.Utf16LE) then
                (det, detSkip)
              else if enc = Encoding.Utf16BE andalso det = Encoding.Utf16BE andalso detSkip = 2 then
                (Encoding.Utf16BE, 2)
              else if enc = Encoding.Utf16LE andalso det = Encoding.Utf16LE andalso detSkip = 2 then
                (Encoding.Utf16LE, 2)
              else if enc = Encoding.Utf32 andalso (det = Encoding.Utf32BE orelse det = Encoding.Utf32LE) then
                (det, detSkip)
              else if enc = Encoding.Utf32BE andalso det = Encoding.Utf32BE andalso detSkip = 4 then
                (Encoding.Utf32BE, 4)
              else if enc = Encoding.Utf32LE andalso det = Encoding.Utf32LE andalso detSkip = 4 then
                (Encoding.Utf32LE, 4)
              else (enc, 0)
            end
        | NONE => detectEncoding buf
      val dec0 = Encoding.decoder scheme
      val slice = Word8VectorSlice.slice (buf, skip, NONE)
      val (txt, dec1) = wrapDecode (#source d) (fn () => Encoding.decodeChunk (dec0, slice))
      val d' : decoder = {
        source = #source d,
        forced = #forced d,
        phase = Active {scheme = scheme, dec = dec1},
        totalBytes = #totalBytes d,
        maxInputBytes = #maxInputBytes d
      }
    in
      (txt, scheme, d')
    end

  fun feedBytes (d : decoder, slice : Word8VectorSlice.slice) : string * Encoding.scheme option * decoder =
    let
      val len = Word8VectorSlice.length slice
      val nextTotal = checkInputLimit (d, len)
      val d1 : decoder = {
        source = #source d,
        forced = #forced d,
        phase = #phase d,
        totalBytes = nextTotal,
        maxInputBytes = #maxInputBytes d
      }
    in
      if len = 0 then
        let
          val sch = case #phase d1 of Active {scheme, ...} => SOME scheme | Sniffing _ => NONE
        in
          ("", sch, d1)
        end
      else
        case #phase d1 of
          Sniffing acc =>
            let
              val combined = Word8Vector.concat [acc, Word8VectorSlice.vector slice]
            in
              if Word8Vector.length combined < 4 then
                ("", NONE, {
                  source = #source d1,
                  forced = #forced d1,
                  phase = Sniffing combined,
                  totalBytes = #totalBytes d1,
                  maxInputBytes = #maxInputBytes d1
                })
              else
                let val (txt, sch, d2) = startActive (d1, combined) in
                  (txt, SOME sch, d2)
                end
            end
        | Active {scheme, dec} =>
            let
              val (txt, dec') = wrapDecode (#source d1) (fn () => Encoding.decodeChunk (dec, slice))
            in
              (txt, SOME scheme, {
                source = #source d1,
                forced = #forced d1,
                phase = Active {scheme = scheme, dec = dec'},
                totalBytes = #totalBytes d1,
                maxInputBytes = #maxInputBytes d1
              })
            end
    end

  fun finishBytes (d : decoder) : string * Encoding.scheme =
    case #phase d of
      Sniffing acc =>
        let
          val (txt1, scheme, d') = startActive (d, acc)
          val txt2 =
            case #phase d' of
              Active {dec, ...} => wrapDecode (#source d') (fn () => Encoding.finishDecode dec)
            | Sniffing _ => ""
        in
          (txt1 ^ txt2, scheme)
        end
    | Active {scheme, dec} =>
        let
          val txt = wrapDecode (#source d) (fn () => Encoding.finishDecode dec)
        in
          (txt, scheme)
        end

  fun decodeAllBytes (cfg : YamlConfig.config, bytes : Word8Vector.vector) : string * Encoding.scheme * Encoding.bom option =
    let
      val bomOpt =
        case Encoding.sniffBom (Word8VectorSlice.full bytes) of
          SOME (b, _) => SOME b
        | NONE => NONE
      val d0 = newDecoder cfg
      val (t1, _, d1) = feedBytes (d0, Word8VectorSlice.full bytes)
      val (t2, scheme) = finishBytes d1
    in
      (t1 ^ t2, scheme, bomOpt)
    end

  fun validateUtf8 (src : string option, s : string) : unit =
    let
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let val b = Char.ord (String.sub (s, i)) in
            if b < 0x80 then loop (i + 1)
            else
              case Utf8.decode (s, i) of
                SOME (_, len) => loop (i + len)
              | NONE => encError (src, i, "E003", "ill-formed UTF-8 byte sequence")
          end
    in
      loop 0
    end

  fun checkStringConfig (cfg : YamlConfig.config, s : string) : unit =
    let
      val src = YamlConfig.sourceNameOf cfg
      val () =
        case YamlConfig.encodingOf cfg of
          SOME enc =>
            if isSupportedYamlEncoding enc then ()
            else encError (src, 0, "E001", "unsupported YAML encoding: " ^ Encoding.name enc)
        | NONE => ()
      val () =
        case #maxInputBytes (YamlConfig.limitsOf cfg) of
          SOME lim =>
            let val sz = String.size s in
              if sz > lim then
                let val p : YamlPos.pos = {byteOffset = IntInf.fromInt sz, bitOffset = 0, line = 1, column = 1} in
                  raise YamlPos.YamlError {
                    category = YamlPos.Limit,
                    code = "L001",
                    message = "input exceeds maxInputBytes limit (" ^ Int.toString lim ^ ")",
                    span = {source = src, startPos = p, endPos = p},
                    context = NONE
                  }
                end
              else ()
            end
        | NONE => ()
    in
      validateUtf8 (src, s)
    end

  (* YAML 1.2.2 section 5.1 [1] c-printable *)
  fun isPrintable (cp : int) : bool =
    cp = 0x09 orelse cp = 0x0A orelse cp = 0x0D
    orelse (cp >= 0x20 andalso cp <= 0x7E)
    orelse cp = 0x85
    orelse (cp >= 0xA0 andalso cp <= 0xD7FF)
    orelse (cp >= 0xE000 andalso cp <= 0xFFFD)
    orelse (cp >= 0x10000 andalso cp <= 0x10FFFF)
end
