(* Implements: ASN1 *)
structure Asn1 :> ASN1 =
struct
  datatype real_val = datatype Asn1ValNot.real_val
  type bit_string = Asn1ValNot.bit_string
  datatype tlv = datatype Asn1ValNot.tlv
  datatype value = datatype Asn1ValNot.value
  type pem_block = Pem.block
  datatype role = datatype Asn1ValNot.role

  fun fail (cat, code, msg, span) =
    raise Asn1Pos.Asn1Error {
      category = cat, code = code, message = msg, span = span, context = NONE
    }

  fun isDer cfg = Asn1Config.ruleOf cfg = Asn1Config.Der
  fun isCer cfg = Asn1Config.ruleOf cfg = Asn1Config.Cer

  (* ---- TLV Parsing via Asn1Stream ---- *)

  fun parseTlvWith cfg bytes =
    let
      val r = Asn1Stream.fromBytes cfg bytes
      fun collectPrim (tag, firstChunk) =
        let
          fun loop acc =
            case Asn1Stream.next r of
                SOME (Asn1Stream.PrimitiveChunk {bytes = b, final = true, ...}, _) =>
                  TlvPrimitive {tag = tag, bytes = Word8Vector.concat (List.rev (b :: acc))}
              | SOME (Asn1Stream.PrimitiveChunk {bytes = b, final = false, ...}, _) =>
                  loop (b :: acc)
              | _ => fail (Asn1Pos.Content, "E_STREAM_STATE", "expected continuation PrimitiveChunk", Asn1Pos.emptySpan)
        in
          loop [firstChunk]
        end
      (* Iterative explicit-stack tree builder: O(depth) heap, zero call-stack recursion. *)
      fun build stack =
        case Asn1Stream.next r of
            NONE =>
              (case stack of
                   [] => fail (Asn1Pos.Content, "E_EMPTY_INPUT", "empty ASN.1 input", Asn1Pos.emptySpan)
                 | _ => fail (Asn1Pos.Content, "E_UNCLOSED", "unexpected EOF inside constructed TLV", Asn1Pos.emptySpan))
          | SOME (Asn1Stream.StartConstructed {tag, ...}, _) =>
              build ((tag, []) :: stack)
          | SOME (Asn1Stream.EndConstructed _, span) =>
              (case stack of
                   [] => fail (Asn1Pos.Content, "E_UNEXPECTED_END", "unexpected EndConstructed", span)
                 | (tag, kidsRev) :: [] =>
                     TlvConstructed {tag = tag, children = List.rev kidsRev}
                 | (tag, kidsRev) :: (ptag, pkids) :: rest =>
                     let val done = TlvConstructed {tag = tag, children = List.rev kidsRev}
                     in build ((ptag, done :: pkids) :: rest) end)
          | SOME (Asn1Stream.Primitive {tag, bytes = b}, _) =>
              let val nd = TlvPrimitive {tag = tag, bytes = b}
              in
                case stack of
                    [] => nd
                  | (ptag, pkids) :: rest => build ((ptag, nd :: pkids) :: rest)
              end
          | SOME (Asn1Stream.PrimitiveChunk {tag, bytes = b, final = true, ...}, _) =>
              let val nd = TlvPrimitive {tag = tag, bytes = b}
              in
                case stack of
                    [] => nd
                  | (ptag, pkids) :: rest => build ((ptag, nd :: pkids) :: rest)
              end
          | SOME (Asn1Stream.PrimitiveChunk {tag, bytes = b, final = false, ...}, _) =>
              let val nd = collectPrim (tag, b)
              in
                case stack of
                    [] => nd
                  | (ptag, pkids) :: rest => build ((ptag, nd :: pkids) :: rest)
              end
          | SOME _ => build stack
      val node = build []
      val () =
        if Asn1Config.trailingOf cfg = Asn1Config.RejectTrailing then
          case Asn1Stream.next r of
              NONE => ()
            | SOME _ => fail (Asn1Pos.Content, "E_TRAILING_BYTES", "trailing bytes after ASN.1 value", Asn1Pos.emptySpan)
        else ()
    in
      node
    end

  fun parseTlvDer bytes = parseTlvWith Asn1Config.der bytes
  fun parseTlvBer bytes = parseTlvWith Asn1Config.ber bytes
  fun parseTlvCer bytes = parseTlvWith Asn1Config.cer bytes

  fun encodeTlvWith cfg t =
    let
      val chunks = ref []
      val w = Asn1Stream.writerToSink cfg (fn bv => chunks := bv :: !chunks)
      fun emit node =
        case node of
            TlvPrimitive {tag, bytes} =>
              Asn1Stream.writeEvent (w, Asn1Stream.Primitive {tag = tag, bytes = bytes})
          | TlvConstructed {tag, children} =>
              (Asn1Stream.writeEvent (w, Asn1Stream.StartConstructed {
                 tag = tag,
                 length = if isCer cfg then Asn1Stream.Indefinite else Asn1Stream.Definite 0
               });
               List.app emit children;
               Asn1Stream.writeEvent (w, Asn1Stream.EndConstructed {tag = tag}))
      val () = emit t
      val () = Asn1Stream.finishWriter w
    in
      Word8Vector.concat (List.rev (!chunks))
    end

  fun encodeTlvDer t = encodeTlvWith Asn1Config.der t

  (* ---- Constructed String Reassembly (BER / CER) ---- *)

  fun collectOctetSegments (cfg, expectedTag, children) =
    let
      val () =
        if isDer cfg then
          fail (Asn1Pos.Canonical, "E_DER_CONSTRUCTED_STR",
                "DER forbids constructed encoding for " ^ Asn1Tag.toString expectedTag, Asn1Pos.emptySpan)
        else ()
      val maxFrags = #maxFragments (Asn1Config.limitsOf cfg)
      fun checkFrags cnt =
        case maxFrags of
            SOME lim =>
              if cnt > lim then
                fail (Asn1Pos.Limit, "E_MAX_FRAGMENTS", "constructed string segments exceed maxFragments", Asn1Pos.emptySpan)
              else ()
          | NONE => ()
      fun gather ([], accRev, cnt) = (accRev, cnt)
        | gather (TlvPrimitive {tag, bytes} :: rest, accRev, cnt) =
            if Asn1Tag.sameIdentity (tag, expectedTag) then
              let val c' = cnt + 1
              in checkFrags c'; gather (rest, bytes :: accRev, c') end
            else fail (Asn1Pos.Tag, "E_CONSTR_STR_TAG",
                       "mismatched segment tag inside constructed string", Asn1Pos.emptySpan)
        | gather (TlvConstructed {tag, children = cs} :: rest, accRev, cnt) =
            if isCer cfg then
              fail (Asn1Pos.Canonical, "E_CER_NESTED_STR",
                    "CER forbids nested constructed string segments", Asn1Pos.emptySpan)
            else if Asn1Tag.sameIdentity (tag, expectedTag) then
              let val (acc1, c1) = gather (cs, accRev, cnt)
              in gather (rest, acc1, c1) end
            else fail (Asn1Pos.Tag, "E_CONSTR_STR_TAG",
                       "mismatched nested segment tag inside constructed string", Asn1Pos.emptySpan)
      val (segsRev, _) = gather (children, [], 0)
      val segs = List.rev segsRev
      val () =
        if isCer cfg then
          let
            val total = List.foldl (fn (v, s) => s + Word8Vector.length v) 0 segs
            val () =
              if total <= 1000 then
                fail (Asn1Pos.Canonical, "E_CER_SHORT_CONSTR",
                      "CER requires primitive encoding for strings <= 1000 octets", Asn1Pos.emptySpan)
              else ()
            fun checkChunks [] = ()
              | checkChunks [last] =
                  let val l = Word8Vector.length last
                  in
                    if l = 0 orelse l > 1000 then
                      fail (Asn1Pos.Canonical, "E_CER_CHUNK_LEN",
                            "CER final string chunk must be 1..1000 octets", Asn1Pos.emptySpan)
                    else ()
                  end
              | checkChunks (c :: cs) =
                  if Word8Vector.length c <> 1000 then
                    fail (Asn1Pos.Canonical, "E_CER_CHUNK_LEN",
                          "CER non-final string chunk must be exactly 1000 octets", Asn1Pos.emptySpan)
                  else checkChunks cs
          in checkChunks segs end
        else ()
    in
      Word8Vector.concat segs
    end

  fun validateBitStringPrim (cfg, bytes, span) =
    let
      val n = Word8Vector.length bytes
      val () = if n = 0 then fail (Asn1Pos.Content, "E_BITSTR_EMPTY", "empty BIT STRING content", span) else ()
      val unused = Word8.toInt (Word8Vector.sub (bytes, 0))
      val () =
        if unused > 7 then
          fail (Asn1Pos.Content, "E_BITSTR_UNUSED", "BIT STRING unused bits must be 0..7", span)
        else if n = 1 andalso unused <> 0 then
          fail (Asn1Pos.Content, "E_BITSTR_UNUSED_EMPTY", "empty BIT STRING must have 0 unused bits", span)
        else ()
      val payload = Asn1Util.sliceBytes (bytes, 1, n - 1)
      val () =
        if (isDer cfg orelse isCer cfg) andalso unused > 0 then
          let
            val last = Word8Vector.sub (payload, n - 2)
            val mask = Word8.- (Word8.<< (0wx01, Word.fromInt unused), 0wx01)
          in
            if Word8.andb (last, mask) <> 0wx00 then
              fail (Asn1Pos.Canonical, "E_BITSTR_PADBITS",
                    "DER/CER BIT STRING trailing unused bits must be zero", span)
            else ()
          end
        else ()
    in
      {bytes = payload, unusedBits = unused}
    end

  fun collectBitStringSegments (cfg, children) =
    let
      val () =
        if isDer cfg then
          fail (Asn1Pos.Canonical, "E_DER_CONSTR_BITSTR", "DER forbids constructed BIT STRING", Asn1Pos.emptySpan)
        else ()
      val maxFrags = #maxFragments (Asn1Config.limitsOf cfg)
      fun checkFrags cnt =
        case maxFrags of
            SOME lim =>
              if cnt > lim then
                fail (Asn1Pos.Limit, "E_MAX_FRAGMENTS", "constructed BIT STRING segments exceed maxFragments", Asn1Pos.emptySpan)
              else ()
          | NONE => ()
      fun gather ([], accRev, cnt) = (accRev, cnt)
        | gather (TlvPrimitive {tag, bytes} :: rest, accRev, cnt) =
            if Asn1Tag.sameIdentity (tag, Asn1Tag.bitStringTag) then
              let val c' = cnt + 1
              in
                checkFrags c';
                gather (rest, (validateBitStringPrim (cfg, bytes, Asn1Pos.emptySpan), Word8Vector.length bytes) :: accRev, c')
              end
            else fail (Asn1Pos.Tag, "E_BITSTR_SEG_TAG", "unexpected segment tag inside constructed BIT STRING", Asn1Pos.emptySpan)
        | gather (TlvConstructed {tag, children = cs} :: rest, accRev, cnt) =
            if isCer cfg then
              fail (Asn1Pos.Canonical, "E_CER_NESTED_BITSTR", "CER forbids nested constructed BIT STRING", Asn1Pos.emptySpan)
            else if Asn1Tag.sameIdentity (tag, Asn1Tag.bitStringTag) then
              let val (acc1, c1) = gather (cs, accRev, cnt)
              in gather (rest, acc1, c1) end
            else fail (Asn1Pos.Tag, "E_BITSTR_SEG_TAG", "unexpected nested tag inside constructed BIT STRING", Asn1Pos.emptySpan)
      val (segsRev, _) = gather (children, [], 0)
      val segs = List.rev segsRev
      val () =
        if isCer cfg then
          let
            val total = List.foldl (fn ((_, rawLen), s) => s + rawLen) 0 segs
            val () =
              if total <= 1000 then
                fail (Asn1Pos.Canonical, "E_CER_SHORT_BITSTR",
                      "CER requires primitive BIT STRING when <= 1000 octets", Asn1Pos.emptySpan)
              else ()
            fun chk [] = ()
              | chk [(_, l)] =
                  if l <= 1 orelse l > 1000 then
                    fail (Asn1Pos.Canonical, "E_CER_CHUNK_LEN", "CER final BIT STRING chunk invalid length", Asn1Pos.emptySpan)
                  else ()
              | chk ((_, l) :: rest) =
                  if l <> 1000 then
                    fail (Asn1Pos.Canonical, "E_CER_CHUNK_LEN", "CER non-final BIT STRING chunk must be 1000 octets", Asn1Pos.emptySpan)
                  else chk rest
          in chk segs end
        else ()
      fun validateMid [] = (0, [])
        | validateMid [(bs, _)] = (#unusedBits bs, [#bytes bs])
        | validateMid ((bs, _) :: rest) =
            if #unusedBits bs <> 0 then
              fail (Asn1Pos.Content, "E_BITSTR_MID_UNUSED",
                    "non-final segment of constructed BIT STRING has non-zero unused bits", Asn1Pos.emptySpan)
            else
              let
                fun collect ([(lastBs, _)], acc) = (#unusedBits lastBs, List.rev (#bytes lastBs :: acc))
                  | collect ((curBs, _) :: more, acc) =
                      if #unusedBits curBs <> 0 then
                        fail (Asn1Pos.Content, "E_BITSTR_MID_UNUSED",
                              "non-final segment of constructed BIT STRING has non-zero unused bits", Asn1Pos.emptySpan)
                      else collect (more, #bytes curBs :: acc)
                  | collect ([], acc) = (0, List.rev acc)
              in collect (rest, [#bytes bs]) end
      val (finalUnused, chunks) = validateMid segs
    in
      {bytes = Word8Vector.concat chunks, unusedBits = finalUnused}
    end

  fun tagOfTlv (TlvPrimitive {tag, ...}) = tag
    | tagOfTlv (TlvConstructed {tag, ...}) = tag

  fun verifyDerSetOrder (cfg, children) =
    if not (isDer cfg orelse isCer cfg) then ()
    else
      let
        fun loop ([], _) = ()
          | loop ([_], _) = ()
          | loop (a :: (rest as b :: _), prevEncOpt) =
              let
                val ta = tagOfTlv a
                val tb = tagOfTlv b
              in
                case Asn1Tag.compareCanonical (ta, tb) of
                    LESS => loop (rest, NONE)
                  | GREATER =>
                      fail (Asn1Pos.Canonical, "E_DER_SET_ORDER",
                            "DER/CER SET elements are not in canonical tag order", Asn1Pos.emptySpan)
                  | EQUAL =>
                      if isDer cfg then
                        let
                          val ea = case prevEncOpt of SOME enc => enc | NONE => encodeTlvDer a
                          val eb = encodeTlvDer b
                        in
                          case Asn1Util.compareBytes (ea, eb) of
                              GREATER =>
                                fail (Asn1Pos.Canonical, "E_DER_SETOF_ORDER",
                                      "DER SET OF elements are not in canonical byte order", Asn1Pos.emptySpan)
                            | _ => loop (rest, SOME eb)
                        end
                      else loop (rest, NONE)
              end
      in
        loop (children, NONE)
      end

  fun decodeStringBytes (cfg, tagNum, bytes, span) =
    let
      val strict = Asn1Config.strictStringsOf cfg
      val s = Byte.bytesToString bytes
    in
      case tagNum of
          12 => Utf8String (if strict then Asn1Strings.validateUtf8 (s, span) else s)
        | 18 => NumericString (if strict then Asn1Strings.validateNumeric (s, span) else s)
        | 19 => PrintableString (if strict then Asn1Strings.validatePrintable (s, span) else s)
        | 20 => TeletexString bytes
        | 21 => VideotexString bytes
        | 22 => IA5String (if strict then Asn1Strings.validateIA5 (s, span) else s)
        | 25 => GraphicString bytes
        | 26 => VisibleString (if strict then Asn1Strings.validateVisible (s, span) else s)
        | 27 => GeneralString bytes
        | 28 => UniversalString (Asn1Strings.decodeUniversal (bytes, span))
        | 30 => BmpString (Asn1Strings.decodeBmp (bytes, span))
        | 7 => ObjectDescriptor (if strict then Asn1Strings.validateVisible (s, span) else s)
        | _ => OctetString bytes
    end

  fun fromTlv cfg t =
    let
      val sp = Asn1Pos.emptySpan
    in
      case t of
          TlvPrimitive {tag, bytes} =>
            if #tagClass tag <> Asn1Tag.Universal then
              Tagged {tag = tag, explicit = false, inner = OctetString bytes}
            else if IntInf.> (#number tag, IntInf.fromInt 34) then
              RawTlv t
            else
              let
                val num = IntInf.toInt (#number tag)
                val () =
                  if isCer cfg andalso Word8Vector.length bytes > 1000
                     andalso (num = 3 orelse num = 4 orelse num = 7 orelse num = 12 orelse num = 18
                              orelse num = 19 orelse num = 20 orelse num = 21 orelse num = 22
                              orelse num = 25 orelse num = 26 orelse num = 27 orelse num = 28 orelse num = 30)
                  then fail (Asn1Pos.Canonical, "E_CER_LONG_PRIM",
                             "CER requires constructed 1000-octet chunking for strings > 1000 octets", sp)
                  else ()
              in
                case num of
                    0 => fail (Asn1Pos.Tag, "E_TAG_ZERO", "UNIVERSAL 0 is reserved for EOC", sp)
                  | 1 =>
                      if Word8Vector.length bytes <> 1 then
                        fail (Asn1Pos.Content, "E_BOOL_LEN", "BOOLEAN must have length 1", sp)
                      else
                        let val b = Word8Vector.sub (bytes, 0)
                        in
                          if b = 0wx00 then Bool false
                          else if b = 0wxFF then Bool true
                          else if isDer cfg orelse isCer cfg then
                            fail (Asn1Pos.Canonical, "E_BOOL_DER", "DER/CER BOOLEAN TRUE must be 0xFF", sp)
                          else Bool true
                        end
                  | 2 => Integer (Asn1Util.decodeIntInfTwos (bytes, sp))
                  | 3 => BitString (validateBitStringPrim (cfg, bytes, sp))
                  | 4 => OctetString bytes
                  | 5 =>
                      if Word8Vector.length bytes <> 0 then
                        fail (Asn1Pos.Content, "E_NULL_LEN", "NULL must have length 0", sp)
                      else Null
                  | 6 => Oid (Asn1Oid.decodeContentWith cfg bytes)
                  | 7 => decodeStringBytes (cfg, 7, bytes, sp)
                  | 8 => fail (Asn1Pos.Tag, "E_CONSTR_ONLY", "EXTERNAL must be constructed", sp)
                  | 9 => Real (Asn1Real.decode (cfg, bytes, sp))
                  | 10 => Enumerated (Asn1Util.decodeIntInfTwos (bytes, sp))
                  | 11 => fail (Asn1Pos.Tag, "E_CONSTR_ONLY", "EMBEDDED PDV must be constructed", sp)
                  | 12 => decodeStringBytes (cfg, 12, bytes, sp)
                  | 13 => RelOid (Asn1Oid.decodeRelContentWith cfg bytes)
                  | 14 => Time (Byte.bytesToString bytes)
                  | 16 => fail (Asn1Pos.Tag, "E_SEQ_PRIM", "SEQUENCE must be constructed", sp)
                  | 17 => fail (Asn1Pos.Tag, "E_SET_PRIM", "SET must be constructed", sp)
                  | 18 => decodeStringBytes (cfg, 18, bytes, sp)
                  | 19 => decodeStringBytes (cfg, 19, bytes, sp)
                  | 20 => decodeStringBytes (cfg, 20, bytes, sp)
                  | 21 => decodeStringBytes (cfg, 21, bytes, sp)
                  | 22 => decodeStringBytes (cfg, 22, bytes, sp)
                  | 23 => UtcTime (Asn1Time.parseUtcTime cfg (Byte.bytesToString bytes))
                  | 24 => GeneralizedTime (Asn1Time.parseGeneralizedTime cfg (Byte.bytesToString bytes))
                  | 25 => decodeStringBytes (cfg, 25, bytes, sp)
                  | 26 => decodeStringBytes (cfg, 26, bytes, sp)
                  | 27 => decodeStringBytes (cfg, 27, bytes, sp)
                  | 28 => decodeStringBytes (cfg, 28, bytes, sp)
                  | 29 => fail (Asn1Pos.Tag, "E_CONSTR_ONLY", "CHARACTER STRING must be constructed", sp)
                  | 30 => decodeStringBytes (cfg, 30, bytes, sp)
                  | 31 => Date (Asn1Time.parseDate (Byte.bytesToString bytes))
                  | 32 => TimeOfDay (Asn1Time.parseTimeOfDay (Byte.bytesToString bytes))
                  | 33 => DateTime (Asn1Time.parseDateTime (Byte.bytesToString bytes))
                  | 34 => Duration (Asn1Time.parseDuration (Byte.bytesToString bytes))
                  | _ => RawTlv t
              end
        | TlvConstructed {tag, children} =>
            if #tagClass tag <> Asn1Tag.Universal then
              case children of
                  [only] => Tagged {tag = tag, explicit = true, inner = fromTlv cfg only}
                | _ => Tagged {tag = tag, explicit = false, inner = Sequence (List.map (fromTlv cfg) children)}
            else if IntInf.> (#number tag, IntInf.fromInt 34) then
              RawTlv t
            else
              let val num = IntInf.toInt (#number tag)
              in
                case num of
                    0 => fail (Asn1Pos.Tag, "E_TAG_ZERO", "UNIVERSAL 0 is reserved for EOC", sp)
                  | 3 => BitString (collectBitStringSegments (cfg, children))
                  | 4 => OctetString (collectOctetSegments (cfg, Asn1Tag.octetStringTag, children))
                  | 12 => decodeStringBytes (cfg, 12, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 16 => Sequence (List.map (fromTlv cfg) children)
                  | 17 => (verifyDerSetOrder (cfg, children); Set (List.map (fromTlv cfg) children))
                  | 18 => decodeStringBytes (cfg, 18, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 19 => decodeStringBytes (cfg, 19, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 20 => decodeStringBytes (cfg, 20, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 21 => decodeStringBytes (cfg, 21, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 22 => decodeStringBytes (cfg, 22, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 23 =>
                      if isDer cfg orelse isCer cfg then
                        fail (Asn1Pos.Canonical, "E_DER_CONSTRUCTED_STR", "DER/CER UTCTime must be primitive", sp)
                      else UtcTime (Asn1Time.parseUtcTime cfg (Byte.bytesToString (collectOctetSegments (cfg, Asn1Tag.octetStringTag, children))))
                  | 24 =>
                      if isDer cfg orelse isCer cfg then
                        fail (Asn1Pos.Canonical, "E_DER_CONSTRUCTED_STR", "DER/CER GeneralizedTime must be primitive", sp)
                      else GeneralizedTime (Asn1Time.parseGeneralizedTime cfg (Byte.bytesToString (collectOctetSegments (cfg, Asn1Tag.octetStringTag, children))))
                  | 25 => decodeStringBytes (cfg, 25, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 26 => decodeStringBytes (cfg, 26, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 27 => decodeStringBytes (cfg, 27, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 28 => decodeStringBytes (cfg, 28, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 30 => decodeStringBytes (cfg, 30, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 7 => decodeStringBytes (cfg, 7, collectOctetSegments (cfg, Asn1Tag.octetStringTag, children), sp)
                  | 1 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "BOOLEAN must be primitive", sp)
                  | 2 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "INTEGER must be primitive", sp)
                  | 5 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "NULL must be primitive", sp)
                  | 6 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "OBJECT IDENTIFIER must be primitive", sp)
                  | 9 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "REAL must be primitive", sp)
                  | 10 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "ENUMERATED must be primitive", sp)
                  | 13 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "RELATIVE-OID must be primitive", sp)
                  | 14 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "TIME must be primitive", sp)
                  | 31 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "DATE must be primitive", sp)
                  | 32 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "TIME-OF-DAY must be primitive", sp)
                  | 33 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "DATE-TIME must be primitive", sp)
                  | 34 => fail (Asn1Pos.Tag, "E_PRIM_CONSTR", "DURATION must be primitive", sp)
                  | _ => RawTlv t
              end
    end

  fun encodeBitStringContent ({bytes, unusedBits} : bit_string) =
    let
      val n = Word8Vector.length bytes
      val () =
        if unusedBits < 0 orelse unusedBits > 7 then
          fail (Asn1Pos.Serialization, "E_BITSTR_UNUSED", "BIT STRING unusedBits must be 0..7", Asn1Pos.emptySpan)
        else if n = 0 andalso unusedBits <> 0 then
          fail (Asn1Pos.Serialization, "E_BITSTR_UNUSED", "empty BIT STRING must have 0 unusedBits", Asn1Pos.emptySpan)
        else ()
      val buf = ByteBuf.new (n + 1)
      val () = ByteBuf.pushIntByte (buf, unusedBits)
      val () =
        if n > 0 andalso unusedBits > 0 then
          let
            val mask = Word8.notb (Word8.- (Word8.<< (0wx01, Word.fromInt unusedBits), 0wx01))
            val last = Word8.andb (Word8Vector.sub (bytes, n - 1), mask)
          in
            if n > 1 then ByteBuf.pushSlice (buf, Word8VectorSlice.slice (bytes, 0, SOME (n - 1))) else ();
            ByteBuf.pushByte (buf, last)
          end
        else ByteBuf.pushBytes (buf, bytes)
    in
      ByteBuf.toVector buf
    end

  fun toTlv cfg v =
    let
      val sp = Asn1Pos.emptySpan
      val strict = Asn1Config.strictStringsOf cfg
    in
      case v of
          Bool b => TlvPrimitive {tag = Asn1Tag.boolTag, bytes = Word8Vector.fromList [if b then 0wxFF else 0wx00]}
        | Integer n => TlvPrimitive {tag = Asn1Tag.integerTag, bytes = Asn1Util.encodeIntInfTwos n}
        | Enumerated n => TlvPrimitive {tag = Asn1Tag.enumeratedTag, bytes = Asn1Util.encodeIntInfTwos n}
        | BitString bs => TlvPrimitive {tag = Asn1Tag.bitStringTag, bytes = encodeBitStringContent bs}
        | OctetString bv => TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = bv}
        | Null => TlvPrimitive {tag = Asn1Tag.nullTag, bytes = Word8Vector.fromList []}
        | Oid o' => TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent o'}
        | RelOid r => TlvPrimitive {tag = Asn1Tag.relOidTag, bytes = Asn1Oid.encodeRelContent r}
        | Real r => TlvPrimitive {tag = Asn1Tag.realTag, bytes = Asn1Real.encodeDer r}
        | Utf8String s =>
            let val s' = if strict then Asn1Strings.validateUtf8 (s, sp) else s
            in TlvPrimitive {tag = Asn1Tag.utf8StringTag, bytes = Byte.stringToBytes s'} end
        | NumericString s =>
            let val s' = if strict then Asn1Strings.validateNumeric (s, sp) else s
            in TlvPrimitive {tag = Asn1Tag.numericStringTag, bytes = Byte.stringToBytes s'} end
        | PrintableString s =>
            let val s' = if strict then Asn1Strings.validatePrintable (s, sp) else s
            in TlvPrimitive {tag = Asn1Tag.printableStringTag, bytes = Byte.stringToBytes s'} end
        | TeletexString bv => TlvPrimitive {tag = Asn1Tag.teletexStringTag, bytes = bv}
        | VideotexString bv => TlvPrimitive {tag = Asn1Tag.videotexStringTag, bytes = bv}
        | IA5String s =>
            let val s' = if strict then Asn1Strings.validateIA5 (s, sp) else s
            in TlvPrimitive {tag = Asn1Tag.ia5StringTag, bytes = Byte.stringToBytes s'} end
        | GraphicString bv => TlvPrimitive {tag = Asn1Tag.graphicStringTag, bytes = bv}
        | VisibleString s =>
            let val s' = if strict then Asn1Strings.validateVisible (s, sp) else s
            in TlvPrimitive {tag = Asn1Tag.visibleStringTag, bytes = Byte.stringToBytes s'} end
        | GeneralString bv => TlvPrimitive {tag = Asn1Tag.generalStringTag, bytes = bv}
        | UniversalString s => TlvPrimitive {tag = Asn1Tag.universalStringTag, bytes = Asn1Strings.encodeUniversal (s, sp)}
        | BmpString s => TlvPrimitive {tag = Asn1Tag.bmpStringTag, bytes = Asn1Strings.encodeBmp (s, sp)}
        | ObjectDescriptor s =>
            let val s' = if strict then Asn1Strings.validateVisible (s, sp) else s
            in TlvPrimitive {tag = Asn1Tag.objectDescriptorTag, bytes = Byte.stringToBytes s'} end
        | UtcTime u =>
            let val s = if isDer cfg orelse isCer cfg then Asn1Time.formatUtcTimeDer u else Asn1Time.formatUtcTimeBer u
            in TlvPrimitive {tag = Asn1Tag.utcTimeTag, bytes = Byte.stringToBytes s} end
        | GeneralizedTime g =>
            let val s = if isDer cfg orelse isCer cfg then Asn1Time.formatGeneralizedTimeDer g else Asn1Time.formatGeneralizedTimeBer g
            in TlvPrimitive {tag = Asn1Tag.generalizedTimeTag, bytes = Byte.stringToBytes s} end
        | Time s => TlvPrimitive {tag = Asn1Tag.timeTag, bytes = Byte.stringToBytes s}
        | Date d => TlvPrimitive {tag = Asn1Tag.dateTag, bytes = Byte.stringToBytes (Asn1Time.formatDate d)}
        | TimeOfDay t => TlvPrimitive {tag = Asn1Tag.timeOfDayTag, bytes = Byte.stringToBytes (Asn1Time.formatTimeOfDay t)}
        | DateTime p => TlvPrimitive {tag = Asn1Tag.dateTimeTag, bytes = Byte.stringToBytes (Asn1Time.formatDateTime p)}
        | Duration d => TlvPrimitive {tag = Asn1Tag.durationTag, bytes = Byte.stringToBytes (Asn1Time.formatDuration d)}
        | Sequence vs => TlvConstructed {tag = Asn1Tag.sequenceTag, children = List.map (toTlv cfg) vs}
        | Set vs =>
            let
              val childTlvs = List.map (toTlv cfg) vs
              val ordered =
                if isDer cfg orelse isCer cfg then
                  let
                    val pairs = List.map (fn t => (t, encodeTlvDer t)) childTlvs
                    fun cmp ((t1, b1), (t2, b2)) =
                      case Asn1Tag.compareCanonical (tagOfTlv t1, tagOfTlv t2) of
                          EQUAL => Asn1Util.compareBytes (b1, b2)
                        | ord => ord
                  in
                    List.map #1 (ListSort.sort cmp pairs)
                  end
                else childTlvs
            in
              TlvConstructed {tag = Asn1Tag.setTag, children = ordered}
            end
        | Tagged {tag, explicit, inner} =>
            let val innerTlv = toTlv cfg inner
            in
              if explicit then
                let val cTag : Asn1Tag.tag = {tagClass = #tagClass tag, constructed = true, number = #number tag}
                in TlvConstructed {tag = cTag, children = [innerTlv]} end
              else
                case innerTlv of
                    TlvPrimitive {bytes, ...} =>
                      TlvPrimitive {tag = {tagClass = #tagClass tag, constructed = false, number = #number tag}, bytes = bytes}
                  | TlvConstructed {children, ...} =>
                      TlvConstructed {tag = {tagClass = #tagClass tag, constructed = true, number = #number tag}, children = children}
            end
        | RawTlv t => t
    end

  fun parseWith cfg bytes = fromTlv cfg (parseTlvWith cfg bytes)
  fun parseDer bytes = parseWith Asn1Config.der bytes
  fun parseBer bytes = parseWith Asn1Config.ber bytes
  fun parseCer bytes = parseWith Asn1Config.cer bytes
  fun parseFile cfg path = parseWith (Asn1Config.withSourceName (SOME path) cfg) (Asn1Util.readAllBytes path)

  fun encodeWith cfg v = encodeTlvWith cfg (toTlv cfg v)
  fun encodeDer v = encodeWith Asn1Config.der v
  fun encodeBer v = encodeWith Asn1Config.ber v
  fun encodeCer v = encodeWith Asn1Config.cer v

  fun writeFile (path, bytes) = Asn1Util.writeBytesAtomic (path, bytes)

  (* ---- PEM ---- *)

  fun parsePemWith cfg text = Asn1Util.pemParseOne (cfg, text)
  fun parsePem text = parsePemWith Asn1Config.der text
  fun parsePemAll cfg text = Asn1Util.pemParseAll (cfg, text)
  fun parsePemFile cfg path = parsePemAll (Asn1Config.withSourceName (SOME path) cfg) (Asn1Util.readAllText path)
  fun encodePemWith emit blk = Asn1Util.pemEncodeBlock (emit, blk)
  fun encodePem blk = encodePemWith Asn1Config.defaultEmit blk
  fun encodePemAll emit blocks = Asn1Util.pemEncodeAll (emit, blocks)
  fun writePemFile (path, emit, blocks) = Asn1Util.writeTextAtomic (path, encodePemAll emit blocks)

  (* ---- Value Notation & Pretty ---- *)

  val parseValueNotation = Asn1ValNot.parseValueNotation
  val toDoc = Asn1ValNot.toDoc
  val tlvToDoc = Asn1ValNot.tlvToDoc
  fun prettyWith emit v = Pretty.render (#width emit) (toDoc emit v)
  fun pretty width v = Pretty.render width (toDoc Asn1Config.defaultEmit v)

  (* ---- REAL, BitString, Equality, Ordering, Accessors ---- *)

  val realFromIeee = Asn1Real.realFromIeee
  val realToIeee = Asn1Real.realToIeee

  fun bitLength ({bytes, unusedBits} : bit_string) =
    Int.max (0, Word8Vector.length bytes * 8 - unusedBits)

  fun getBit (bs as {bytes, ...} : bit_string, i) =
    if i < 0 orelse i >= bitLength bs then
      fail (Asn1Pos.Content, "E_BIT_RANGE", "bit index out of range", Asn1Pos.emptySpan)
    else
      let
        val b = Word8Vector.sub (bytes, i div 8)
        val shift = Word.fromInt (7 - (i mod 8))
      in
        Word8.andb (Word8.>> (b, shift), 0wx01) <> 0wx00
      end

  fun compareList cmp ([], []) = EQUAL
    | compareList _ ([], _ :: _) = LESS
    | compareList _ (_ :: _, []) = GREATER
    | compareList cmp (x :: xs, y :: ys) =
        (case cmp (x, y) of EQUAL => compareList cmp (xs, ys) | ord => ord)

  fun compareTlv (TlvPrimitive a, TlvPrimitive b) =
        (case Asn1Tag.compareCanonical (#tag a, #tag b) of
             EQUAL => Asn1Util.compareBytes (#bytes a, #bytes b)
           | ord => ord)
    | compareTlv (TlvConstructed a, TlvConstructed b) =
        (case Asn1Tag.compareCanonical (#tag a, #tag b) of
             EQUAL => compareList compareTlv (#children a, #children b)
           | ord => ord)
    | compareTlv (TlvPrimitive _, TlvConstructed _) = LESS
    | compareTlv (TlvConstructed _, TlvPrimitive _) = GREATER

  fun equalTlv (a, b) = compareTlv (a, b) = EQUAL

  fun rankVal v =
    case v of
        Bool _ => 0 | Integer _ => 1 | Enumerated _ => 2 | BitString _ => 3
      | OctetString _ => 4 | Null => 5 | Oid _ => 6 | RelOid _ => 7
      | Real _ => 8 | Utf8String _ => 9 | NumericString _ => 10 | PrintableString _ => 11
      | TeletexString _ => 12 | VideotexString _ => 13 | IA5String _ => 14
      | GraphicString _ => 15 | VisibleString _ => 16 | GeneralString _ => 17
      | UniversalString _ => 18 | BmpString _ => 19 | ObjectDescriptor _ => 20
      | UtcTime _ => 21 | GeneralizedTime _ => 22 | Time _ => 23 | Date _ => 24
      | TimeOfDay _ => 25 | DateTime _ => 26 | Duration _ => 27 | Sequence _ => 28
      | Set _ => 29 | Tagged _ => 30 | RawTlv _ => 31

  fun compareBool (false, true) = LESS
    | compareBool (true, false) = GREATER
    | compareBool _ = EQUAL

  fun compare (a, b) =
    case (a, b) of
        (Bool x, Bool y) => compareBool (x, y)
      | (Integer x, Integer y) => IntInf.compare (x, y)
      | (Enumerated x, Enumerated y) => IntInf.compare (x, y)
      | (BitString x, BitString y) =>
          (case Int.compare (#unusedBits x, #unusedBits y) of
               EQUAL => Asn1Util.compareBytes (#bytes x, #bytes y)
             | ord => ord)
      | (OctetString x, OctetString y) => Asn1Util.compareBytes (x, y)
      | (Null, Null) => EQUAL
      | (Oid x, Oid y) => Asn1Oid.compare (x, y)
      | (RelOid x, RelOid y) => Asn1Oid.compareRel (x, y)
      | (Real x, Real y) => Asn1Real.compare (x, y)
      | (Utf8String x, Utf8String y) => String.compare (x, y)
      | (NumericString x, NumericString y) => String.compare (x, y)
      | (PrintableString x, PrintableString y) => String.compare (x, y)
      | (TeletexString x, TeletexString y) => Asn1Util.compareBytes (x, y)
      | (VideotexString x, VideotexString y) => Asn1Util.compareBytes (x, y)
      | (IA5String x, IA5String y) => String.compare (x, y)
      | (GraphicString x, GraphicString y) => Asn1Util.compareBytes (x, y)
      | (VisibleString x, VisibleString y) => String.compare (x, y)
      | (GeneralString x, GeneralString y) => Asn1Util.compareBytes (x, y)
      | (UniversalString x, UniversalString y) => String.compare (x, y)
      | (BmpString x, BmpString y) => String.compare (x, y)
      | (ObjectDescriptor x, ObjectDescriptor y) => String.compare (x, y)
      | (UtcTime x, UtcTime y) => Asn1Time.compareUtcTime (x, y)
      | (GeneralizedTime x, GeneralizedTime y) => Asn1Time.compareGeneralizedTime (x, y)
      | (Time x, Time y) => String.compare (x, y)
      | (Date x, Date y) => CivilDate.compare (x, y)
      | (TimeOfDay x, TimeOfDay y) => TimeOfDay.compare (x, y)
      | (DateTime x, DateTime y) => DateTime.comparePlain (x, y)
      | (Duration x, Duration y) => DateTime.compareDuration (x, y)
      | (Sequence xs, Sequence ys) => compareList compare (xs, ys)
      | (Set xs, Set ys) => compareList compare (xs, ys)
      | (Tagged x, Tagged y) =>
          (case Asn1Tag.compareCanonical (#tag x, #tag y) of
               EQUAL =>
                 (case compareBool (#constructed (#tag x), #constructed (#tag y)) of
                      EQUAL =>
                        (case compareBool (#explicit x, #explicit y) of
                             EQUAL => compare (#inner x, #inner y)
                           | ord => ord)
                    | ord => ord)
             | ord => ord)
      | (RawTlv x, RawTlv y) => compareTlv (x, y)
      | _ => Int.compare (rankVal a, rankVal b)

  fun equal (a, b) = compare (a, b) = EQUAL

  fun toBool (Bool b) = SOME b | toBool _ = NONE
  fun toIntInf (Integer i) = SOME i | toIntInf _ = NONE
  fun toInt (Integer i) = ((SOME (IntInf.toInt i)) handle Overflow => NONE) | toInt _ = NONE
  fun toBitString (BitString bs) = SOME bs | toBitString _ = NONE
  fun toOctetString (OctetString bv) = SOME bv | toOctetString _ = NONE
  fun toOid (Oid o') = SOME o' | toOid _ = NONE
  fun toStringVal v =
    case v of
        Utf8String s => SOME s | NumericString s => SOME s | PrintableString s => SOME s
      | IA5String s => SOME s | VisibleString s => SOME s | UniversalString s => SOME s
      | BmpString s => SOME s | ObjectDescriptor s => SOME s | _ => NONE
  fun toSequence (Sequence vs) = SOME vs | toSequence _ = NONE
  fun toSet (Set vs) = SOME vs | toSet _ = NONE
end
