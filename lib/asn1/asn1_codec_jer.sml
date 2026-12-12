(* Internal ITU-T X.697 JSON Encoding Rules (JER) bridged directly to
   Rune's lib/json (Json.value). *)
structure Asn1CodecJer =
struct
  structure P = Asn1Schema
  structure T = Asn1CodecTypes

  fun fail (code, msg) = T.codecFail (Asn1Pos.Jer, code, msg)

  fun isFixedBitSize (schema, ty) =
    let val b = Asn1Schema.effectiveBounds (schema, ty)
    in
      case (#lower b, #upper b, #extensible b) of
          (SOME lo, SOME hi, false) => if lo = hi then SOME (IntInf.toInt lo) else NONE
        | _ => NONE
    end

  fun encodeVal (schema, ty, v) : Json.value =
    let
      val ty0 = T.derefType (schema, ty)
    in
      case ty0 of
          P.TConstrained {base, ...} =>
            (case T.stripConstraints (schema, base) of
                 P.TBitString _ => encodeBitString (schema, ty0, v)
               | _ => encodeVal (schema, base, v))
        | P.TTagged {inner, ...} => encodeVal (schema, inner, v)
        | P.TBoolean => (case v of T.VBool b => Json.Bool b | _ => fail ("E_JER_TYPE", "expected VBool"))
        | P.TInteger _ => (case v of T.VInt k => Json.Number (T.formatInt k) | _ => fail ("E_JER_TYPE", "expected VInt"))
        | P.TEnumerated {root, extensions, ...} =>
            (case v of
                 T.VEnum {name = SOME nm, ...} => Json.String nm
               | T.VEnum {name = NONE, value} =>
                   (case List.find (fn n => #value n = value) (root @ extensions) of
                        SOME n => Json.String (#name n)
                      | NONE => Json.Number (T.formatInt value))
               | _ => fail ("E_JER_TYPE", "expected VEnum"))
        | P.TBitString _ => encodeBitString (schema, ty0, v)
        | P.TOctetString =>
            (case v of T.VOctetString bv => Json.String (Hex.encodeBytesUpper bv)
                     | _ => fail ("E_JER_TYPE", "expected VOctetString"))
        | P.TNull => Json.Null
        | P.TOid => (case v of T.VOid o' => Json.String (Asn1Oid.toString o') | _ => fail ("E_JER_TYPE", "expected VOid"))
        | P.TRelOid => (case v of T.VRelOid r => Json.String (Asn1Oid.relToString r) | _ => fail ("E_JER_TYPE", "expected VRelOid"))
        | P.TReal =>
            (case v of
                 T.VReal Asn1.RealZero => Json.Number "0"
               | T.VReal Asn1.RealNegZero => Json.String "-0"
               | T.VReal Asn1.RealPosInf => Json.String "INF"
               | T.VReal Asn1.RealNegInf => Json.String "-INF"
               | T.VReal Asn1.RealNaN => Json.String "NaN"
               | T.VReal (Asn1.RealDecimal s) => Json.Number (Ascii.trim s)
               | T.VReal r =>
                   let val s = String.translate (fn #"~" => "-" | c => str c) (Real.toString (Asn1.realToIeee r))
                   in Json.Number s end
               | _ => fail ("E_JER_TYPE", "expected VReal"))
        | P.TString _ =>
            (case v of
                 T.VString s => Json.String s
               | T.VRawString bv => Json.String (Hex.encodeBytesUpper bv)
               | _ => fail ("E_JER_TYPE", "expected VString"))
        | P.TUtcTime => (case v of T.VUtcTime u => Json.String (Asn1Time.formatUtcTimeDer u) | _ => fail ("E_JER_TYPE", "expected VUtcTime"))
        | P.TGeneralizedTime => (case v of T.VGeneralizedTime g => Json.String (Asn1Time.formatGeneralizedTimeDer g) | _ => fail ("E_JER_TYPE", "expected VGeneralizedTime"))
        | P.TDate => (case v of T.VDate d => Json.String (Asn1Time.formatDate d) | _ => fail ("E_JER_TYPE", "expected VDate"))
        | P.TTimeOfDay => (case v of T.VTimeOfDay t => Json.String (Asn1Time.formatTimeOfDay t) | _ => fail ("E_JER_TYPE", "expected VTimeOfDay"))
        | P.TDateTime => (case v of T.VDateTime p => Json.String (Asn1Time.formatDateTime p) | _ => fail ("E_JER_TYPE", "expected VDateTime"))
        | P.TDuration => (case v of T.VDuration d => Json.String (Asn1Time.formatDuration d) | _ => fail ("E_JER_TYPE", "expected VDuration"))
        | P.TSequence {components, ...} =>
            (case v of
                 T.VSequence {fields, ...} =>
                   Json.Object (List.concat (List.map (fn c =>
                     case List.find (fn (nm, _) => nm = #name c) fields of
                         NONE => []
                       | SOME (_, fv) => [(#name c, encodeVal (schema, #typ c, fv))]) components))
               | _ => fail ("E_JER_TYPE", "expected VSequence"))
        | P.TSet {components, ...} =>
            (case v of
                 T.VSet {fields, ...} =>
                   Json.Object (List.concat (List.map (fn c =>
                     case List.find (fn (nm, _) => nm = #name c) fields of
                         NONE => []
                       | SOME (_, fv) => [(#name c, encodeVal (schema, #typ c, fv))]) components))
               | _ => fail ("E_JER_TYPE", "expected VSet"))
        | P.TSequenceOf {elemType, ...} =>
            (case v of
                 T.VSequenceOf xs => Json.Array (List.map (fn x => encodeVal (schema, elemType, x)) xs)
               | _ => fail ("E_JER_TYPE", "expected VSequenceOf"))
        | P.TSetOf {elemType, ...} =>
            (case v of
                 T.VSetOf xs => Json.Array (List.map (fn x => encodeVal (schema, elemType, x)) xs)
               | _ => fail ("E_JER_TYPE", "expected VSetOf"))
        | P.TChoice {alternatives, ...} =>
            (case v of
                 T.VChoice {alternative, value} =>
                   (case List.find (fn a => #name a = alternative) alternatives of
                        SOME a => Json.Object [(alternative, encodeVal (schema, #typ a, value))]
                      | NONE => fail ("E_JER_CHOICE", "unknown CHOICE alternative '" ^ alternative ^ "'"))
               | _ => fail ("E_JER_TYPE", "expected VChoice"))
        | _ =>
            (case v of
                 T.VOpen {raw, ...} => Json.String (Hex.encodeBytesUpper raw)
               | _ => Json.Null)
    end

  and encodeBitString (schema, ty, v) =
    case v of
        T.VBitString bs =>
          let
            val h = Hex.encodeBytesUpper (#bytes bs)
            val len = Asn1.bitLength bs
          in
            case isFixedBitSize (schema, ty) of
                SOME _ => Json.String h
              | NONE => Json.Object [("value", Json.String h), ("length", Json.Number (Int.toString len))]
          end
      | _ => fail ("E_JER_TYPE", "expected VBitString")

  fun decodeBitString (schema, ty, j) =
    case j of
        Json.String h =>
          (case Hex.decodeBytes h of
               SOME bv =>
                 let
                   val unused =
                     case isFixedBitSize (schema, ty) of
                         SOME bits =>
                           let val cap = Word8Vector.length bv * 8
                           in if cap >= bits andalso cap - bits < 8 then cap - bits
                              else fail ("E_JER_BITSTR", "fixed BIT STRING hex length mismatch") end
                       | NONE => 0
                 in T.VBitString {bytes = bv, unusedBits = unused} end
             | NONE => fail ("E_JER_BITSTR", "invalid hex in JER BIT STRING"))
      | Json.Object kvs =>
          (case (Json.member ("value", j), Json.member ("length", j)) of
               (SOME (Json.String h), SOME (Json.Number ln)) =>
                 (case (Hex.decodeBytes h, Int.fromString ln) of
                      (SOME bv, SOME bits) =>
                        let
                          val cap = Word8Vector.length bv * 8
                          val unused = cap - bits
                        in
                          if bits < 0 orelse unused < 0 orelse unused > 7 then
                            fail ("E_JER_BITSTR", "invalid JER BIT STRING length")
                          else T.VBitString {bytes = bv, unusedBits = unused}
                        end
                    | _ => fail ("E_JER_BITSTR", "malformed JER BIT STRING object"))
             | _ => fail ("E_JER_BITSTR", "JER variable BIT STRING requires {value, length}"))
      | _ => fail ("E_JER_BITSTR", "expected string or object for JER BIT STRING")

  fun decodeVal (schema, ty, j) : T.typed_value =
    let
      val ty0 = T.derefType (schema, ty)
    in
      case ty0 of
          P.TConstrained {base, ...} =>
            (case T.stripConstraints (schema, base) of
                 P.TBitString _ => decodeBitString (schema, ty0, j)
               | _ => decodeVal (schema, base, j))
        | P.TTagged {inner, ...} => decodeVal (schema, inner, j)
        | P.TBoolean => (case j of Json.Bool b => T.VBool b | _ => fail ("E_JER_BOOL", "expected JSON boolean"))
        | P.TInteger _ =>
            (case Json.toIntInf j of
                 SOME k => T.VInt k
               | NONE => fail ("E_JER_INT", "expected JSON integer"))
        | P.TEnumerated {root, extensions, ...} =>
            (case j of
                 Json.String nm =>
                   (case List.find (fn n => #name n = nm) (root @ extensions) of
                        SOME n => T.VEnum {name = SOME nm, value = #value n}
                      | NONE => fail ("E_JER_ENUM", "unknown JER ENUMERATED '" ^ nm ^ "'"))
               | Json.Number _ =>
                   (case Json.toIntInf j of
                        SOME k => T.VEnum {name = NONE, value = k}
                      | NONE => fail ("E_JER_ENUM", "invalid JER ENUMERATED number"))
               | _ => fail ("E_JER_ENUM", "expected string for JER ENUMERATED"))
        | P.TBitString _ => decodeBitString (schema, ty0, j)
        | P.TOctetString =>
            (case j of
                 Json.String h =>
                   (case Hex.decodeBytes h of
                        SOME bv => T.VOctetString bv
                      | NONE => fail ("E_JER_OCTSTR", "invalid hex in JER OCTET STRING"))
               | _ => fail ("E_JER_OCTSTR", "expected hex string for JER OCTET STRING"))
        | P.TNull => (case j of Json.Null => T.VNull | _ => fail ("E_JER_NULL", "expected JSON null"))
        | P.TOid =>
            (case j of Json.String s => T.VOid (Asn1Oid.parse s) | _ => fail ("E_JER_OID", "expected OID string"))
        | P.TRelOid =>
            (case j of Json.String s => T.VRelOid (Asn1Oid.parseRel s) | _ => fail ("E_JER_RELOID", "expected RELATIVE-OID string"))
        | P.TReal =>
            (case j of
                 Json.String "INF" => T.VReal Asn1.RealPosInf
               | Json.String "-INF" => T.VReal Asn1.RealNegInf
               | Json.String "NaN" => T.VReal Asn1.RealNaN
               | Json.String "-0" => T.VReal Asn1.RealNegZero
               | Json.Number s =>
                   if s = "0" orelse s = "0.0" then T.VReal Asn1.RealZero
                   else if s = "-0" orelse s = "-0.0" then T.VReal Asn1.RealNegZero
                   else
                     let val sml = String.translate (fn #"-" => "~" | #"+" => "" | c => str c) s
                     in
                       case Real.fromString sml of
                           SOME r => T.VReal (Asn1.realFromIeee r)
                         | NONE => T.VReal (Asn1.RealDecimal s)
                     end
               | _ => fail ("E_JER_REAL", "expected JSON number or special REAL string"))
        | P.TString _ =>
            (case j of Json.String s => T.VString s | _ => fail ("E_JER_STR", "expected JSON string"))
        | P.TUtcTime =>
            (case j of Json.String s => T.VUtcTime (Asn1Time.parseUtcTime Asn1Config.ber s)
                     | _ => fail ("E_JER_TIME", "expected UTCTime string"))
        | P.TGeneralizedTime =>
            (case j of Json.String s => T.VGeneralizedTime (Asn1Time.parseGeneralizedTime Asn1Config.ber s)
                     | _ => fail ("E_JER_TIME", "expected GeneralizedTime string"))
        | P.TDate => (case j of Json.String s => T.VDate (Asn1Time.parseDate s) | _ => fail ("E_JER_TIME", "expected DATE string"))
        | P.TTimeOfDay => (case j of Json.String s => T.VTimeOfDay (Asn1Time.parseTimeOfDay s) | _ => fail ("E_JER_TIME", "expected TIME-OF-DAY string"))
        | P.TDateTime => (case j of Json.String s => T.VDateTime (Asn1Time.parseDateTime s) | _ => fail ("E_JER_TIME", "expected DATE-TIME string"))
        | P.TDuration => (case j of Json.String s => T.VDuration (Asn1Time.parseDuration s) | _ => fail ("E_JER_TIME", "expected DURATION string"))
        | P.TSequence {components, ...} =>
            (case j of
                 Json.Object _ =>
                   let
                     val flds =
                       List.foldr (fn (c, acc) =>
                         case Json.member (#name c, j) of
                             SOME fv => (#name c, decodeVal (schema, #typ c, fv)) :: acc
                           | NONE =>
                               (case #defaultVal c of
                                    SOME dv => (#name c, T.schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                                  | NONE =>
                                      if #optional c orelse isSome (#extensionGroup c) then acc
                                      else fail ("E_JER_MISSING", "missing JER SEQUENCE field '" ^ #name c ^ "'")))
                         [] components
                   in T.VSequence {fields = flds, unknownExtensions = []} end
               | _ => fail ("E_JER_SEQ", "expected JSON object for SEQUENCE"))
        | P.TSet {components, ...} =>
            (case j of
                 Json.Object _ =>
                   let
                     val flds =
                       List.foldr (fn (c, acc) =>
                         case Json.member (#name c, j) of
                             SOME fv => (#name c, decodeVal (schema, #typ c, fv)) :: acc
                           | NONE =>
                               (case #defaultVal c of
                                    SOME dv => (#name c, T.schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                                  | NONE =>
                                      if #optional c orelse isSome (#extensionGroup c) then acc
                                      else fail ("E_JER_MISSING", "missing JER SET field '" ^ #name c ^ "'")))
                         [] components
                   in T.VSet {fields = flds, unknownExtensions = []} end
               | _ => fail ("E_JER_SET", "expected JSON object for SET"))
        | P.TSequenceOf {elemType, ...} =>
            (case j of
                 Json.Array xs => T.VSequenceOf (List.map (fn x => decodeVal (schema, elemType, x)) xs)
               | _ => fail ("E_JER_SEQOF", "expected JSON array for SEQUENCE OF"))
        | P.TSetOf {elemType, ...} =>
            (case j of
                 Json.Array xs => T.VSetOf (List.map (fn x => decodeVal (schema, elemType, x)) xs)
               | _ => fail ("E_JER_SETOF", "expected JSON array for SET OF"))
        | P.TChoice {alternatives, ...} =>
            (case j of
                 Json.Object [(altName, altVal)] =>
                   (case List.find (fn a => #name a = altName) alternatives of
                        SOME a => T.VChoice {alternative = altName, value = decodeVal (schema, #typ a, altVal)}
                      | NONE => fail ("E_JER_CHOICE", "unknown JER CHOICE alternative '" ^ altName ^ "'"))
               | _ => fail ("E_JER_CHOICE", "JER CHOICE must be a single-member JSON object"))
        | _ =>
            (case j of
                 Json.String h =>
                   (case Hex.decodeBytes h of
                        SOME bv => T.VOpen {resolved = NONE, raw = bv}
                      | NONE => T.VOpen {resolved = NONE, raw = Byte.stringToBytes h})
               | _ => fail ("E_JER_OPEN", "expected hex string for JER open type"))
    end

  fun toJson (target as {schema, ...} : T.target, v) =
    encodeVal (schema, T.lookupRoot target, v)

  fun fromJson (target as {schema, ...} : T.target, j) =
    decodeVal (schema, T.lookupRoot target, j)

  fun encodeBytes (target, v) = Byte.stringToBytes (Json.encode (toJson (target, v)))

  fun decodeBytes (target, bytes) =
    let
      val j =
        (Json.parseBytes JsonConfig.rfc8259 bytes)
        handle JsonPos.JsonError {message, ...} => fail ("E_JER_JSON", message)
    in fromJson (target, j) end
end
