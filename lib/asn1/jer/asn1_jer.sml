(* ITU-T X.697 JSON Encoding Rules (JER) bridged directly to
   Rune's lib/json (`Json.value`).

   Implements: ASN1_JER *)
structure Asn1Jer :> ASN1_JER =
struct
  structure P = Asn1Schema
  structure C = Asn1Codec

  fun fail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Jer, code = code, message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  fun schemaFail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Schema, code = code, message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  fun lookupRoot ({schema, typeName} : C.target) =
    case Asn1Schema.lookupType (schema, typeName) of
        SOME ty => ty
      | NONE => schemaFail ("E_UNKNOWN_TYPE", "unknown schema type '" ^ typeName ^ "'")

  fun derefType (schema, ty) =
    let
      fun loop (P.TRef {moduleName, typeName, ...}, fuel) =
            if fuel <= 0 then schemaFail ("E_TYPE_CYCLE", "cyclic type reference '" ^ typeName ^ "'")
            else
              let val q = case moduleName of SOME m => m ^ "." ^ typeName | NONE => typeName
              in
                case Asn1Schema.lookupType (schema, q) of
                    SOME t2 => loop (t2, fuel - 1)
                  | NONE => schemaFail ("E_UNKNOWN_TYPE", "unresolved schema type '" ^ q ^ "'")
              end
        | loop (t, _) = t
    in
      loop (ty, 64)
    end

  fun stripConstraints (schema, ty) =
    case derefType (schema, ty) of
        P.TConstrained {base, ...} => stripConstraints (schema, base)
      | t => t

  fun schemaDefaultToTyped (schema, ty, v) =
    let
      val base =
        case stripConstraints (schema, ty) of
            P.TTagged {inner, ...} => stripConstraints (schema, inner)
          | t => t
      fun resolveRefName s =
        if Ascii.startsWith {prefix = "$REF:", text = s} then SOME (String.substring (s, 5, size s - 5))
        else NONE
    in
      case (base, v) of
          (P.TBoolean, Asn1.Bool b) => C.VBool b
        | (P.TInteger _, Asn1.Integer k) => C.VInt k
        | (P.TInteger {named}, Asn1.Utf8String s) =>
            (case resolveRefName s of
                 SOME nm =>
                   (case List.find (fn n => #name n = nm) named of
                        SOME n => C.VInt (#value n)
                      | NONE =>
                          (case Asn1Schema.lookupValue (schema, nm) of
                               SOME (Asn1.Integer k) => C.VInt k
                             | _ => C.VInt (IntInf.fromInt 0)))
               | NONE => C.VInt (IntInf.fromInt 0))
        | (P.TEnumerated {root, extensions, ...}, Asn1.Utf8String s) =>
            (case resolveRefName s of
                 SOME nm =>
                   (case List.find (fn n => #name n = nm) (root @ extensions) of
                        SOME n => C.VEnum {name = SOME (#name n), value = #value n}
                      | NONE => C.VEnum {name = SOME nm, value = IntInf.fromInt 0})
               | NONE => C.VEnum {name = NONE, value = IntInf.fromInt 0})
        | (P.TEnumerated _, Asn1.Integer k) => C.VEnum {name = NONE, value = k}
        | (P.TBitString _, Asn1.BitString bs) => C.VBitString bs
        | (P.TBitString _, Asn1.Sequence []) => C.VBitString {bytes = Word8Vector.fromList [], unusedBits = 0}
        | (P.TOctetString, Asn1.OctetString bv) => C.VOctetString bv
        | (P.TNull, Asn1.Null) => C.VNull
        | (P.TOid, Asn1.Oid o') => C.VOid o'
        | (P.TString _, Asn1.Utf8String s) => C.VString s
        | _ =>
            (case v of
                 Asn1.Bool b => C.VBool b
               | Asn1.Integer k => C.VInt k
               | Asn1.Enumerated k => C.VEnum {name = NONE, value = k}
               | Asn1.BitString bs => C.VBitString bs
               | Asn1.OctetString bv => C.VOctetString bv
               | Asn1.Null => C.VNull
               | Asn1.Oid o' => C.VOid o'
               | Asn1.RelOid r => C.VRelOid r
               | Asn1.Real r => C.VReal r
               | Asn1.Utf8String s => C.VString s
               | _ => C.VNull)
    end

  fun formatInt k =
    if IntInf.< (k, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ k)
    else IntInf.toString k

  fun isFixedBitSize (schema, ty) =
    let val b = Asn1Schema.effectiveBounds (schema, ty)
    in
      case (#lower b, #upper b, #extensible b) of
          (SOME lo, SOME hi, false) =>
            let
              val fits =
                IntInf.>= (lo, IntInf.fromInt 0)
                andalso (case Int.maxInt of
                           NONE => true
                         | SOME m => IntInf.<= (lo, IntInf.fromInt m))
            in
              if lo = hi andalso fits then SOME (IntInf.toInt lo) else NONE
            end
        | _ => NONE
    end

  fun encodeVal (schema, ty, v) : Json.value =
    let
      val ty0 = derefType (schema, ty)
    in
      case ty0 of
          P.TConstrained {base, ...} =>
            (case stripConstraints (schema, base) of
                 P.TBitString _ => encodeBitString (schema, ty0, v)
               | _ => encodeVal (schema, base, v))
        | P.TTagged {inner, ...} => encodeVal (schema, inner, v)
        | P.TBoolean => (case v of C.VBool b => Json.Bool b | _ => fail ("E_JER_TYPE", "expected VBool"))
        | P.TInteger _ => (case v of C.VInt k => Json.Number (formatInt k) | _ => fail ("E_JER_TYPE", "expected VInt"))
        | P.TEnumerated {root, extensions, ...} =>
            (case v of
                 C.VEnum {name = SOME nm, ...} => Json.String nm
               | C.VEnum {name = NONE, value} =>
                   (case List.find (fn n => #value n = value) (root @ extensions) of
                        SOME n => Json.String (#name n)
                      | NONE => Json.Number (formatInt value))
               | _ => fail ("E_JER_TYPE", "expected VEnum"))
        | P.TBitString _ => encodeBitString (schema, ty0, v)
        | P.TOctetString =>
            (case v of C.VOctetString bv => Json.String (Hex.encodeUpper bv)
                     | _ => fail ("E_JER_TYPE", "expected VOctetString"))
        | P.TNull => Json.Null
        | P.TOid => (case v of C.VOid o' => Json.String (Asn1Oid.toString o') | _ => fail ("E_JER_TYPE", "expected VOid"))
        | P.TRelOid => (case v of C.VRelOid r => Json.String (Asn1Oid.relToString r) | _ => fail ("E_JER_TYPE", "expected VRelOid"))
        | P.TReal =>
            let
              fun isAllZero s =
                let
                  val n = size s
                  fun lp i = if i >= n then true else (String.sub (s, i) = #"0") andalso lp (i + 1)
                in lp 0 end
              fun onlyDigits s =
                let
                  val n = size s
                  fun lp i = if i >= n then n > 0 else Ascii.isDigit (String.sub (s, i)) andalso lp (i + 1)
                in lp 0 end
              fun stripLeadZeros s =
                let
                  val n = size s
                  fun lp i =
                    if i + 1 < n andalso String.sub (s, i) = #"0" then lp (i + 1)
                    else if i >= n then "0"
                    else String.substring (s, i, n - i)
                in
                  if n = 0 then "0" else lp 0
                end
              fun splitAt pred s =
                let
                  val n = size s
                  fun lp i =
                    if i >= n then (s, NONE)
                    else if pred (String.sub (s, i)) then
                      (String.substring (s, 0, i), SOME (String.substring (s, i + 1, n - i - 1)))
                    else lp (i + 1)
                in lp 0 end
              fun formatDecimalJson raw =
                let
                  val t0 = Ascii.trim raw
                  val low = String.map Char.toLower t0
                in
                  if low = "inf" orelse low = "+inf" orelse low = "plus-infinity" then Json.String "INF"
                  else if low = "-inf" orelse low = "~inf" orelse low = "minus-infinity" then Json.String "-INF"
                  else if low = "nan" orelse low = "not-a-number" then Json.String "NaN"
                  else
                    let
                      val t1 = String.translate (fn #"~" => "-" | #"," => "." | c => str c) t0
                      val (neg, body) =
                        if String.isPrefix "-" t1 then (true, String.extract (t1, 1, NONE))
                        else if String.isPrefix "+" t1 then (false, String.extract (t1, 1, NONE))
                        else (false, t1)
                      val (mant, expOpt) = splitAt (fn c => c = #"e" orelse c = #"E") body
                      val (int0, fracOpt) = splitAt (fn c => c = #".") mant
                      val intPart =
                        if int0 = "" then "0"
                        else if onlyDigits int0 then stripLeadZeros int0
                        else fail ("E_JER_REAL", "invalid REAL integer part: " ^ raw)
                      val (fracStr, fracZero) =
                        case fracOpt of
                            NONE => ("", true)
                          | SOME "" => ("", true)
                          | SOME f =>
                              if onlyDigits f then ("." ^ f, isAllZero f)
                              else fail ("E_JER_REAL", "invalid REAL fractional part: " ^ raw)
                      val expStr =
                        case expOpt of
                            NONE => ""
                          | SOME eRaw =>
                              let
                                val (eSign, eDigits) =
                                  if String.isPrefix "-" eRaw then ("-", String.extract (eRaw, 1, NONE))
                                  else if String.isPrefix "+" eRaw then ("", String.extract (eRaw, 1, NONE))
                                  else ("", eRaw)
                              in
                                if onlyDigits eDigits then "e" ^ eSign ^ stripLeadZeros eDigits
                                else fail ("E_JER_REAL", "invalid REAL exponent: " ^ raw)
                              end
                    in
                      if intPart = "0" andalso fracZero then
                        if neg then Json.String "-0" else Json.Number "0"
                      else
                        Json.Number ((if neg then "-" else "") ^ intPart ^ fracStr ^ expStr)
                    end
                end
            in
              case v of
                  C.VReal Asn1.RealZero => Json.Number "0"
                | C.VReal Asn1.RealNegZero => Json.String "-0"
                | C.VReal Asn1.RealPosInf => Json.String "INF"
                | C.VReal Asn1.RealNegInf => Json.String "-INF"
                | C.VReal Asn1.RealNaN => Json.String "NaN"
                | C.VReal (Asn1.RealDecimal s) => formatDecimalJson s
                | C.VReal r =>
                    let val x = Asn1.realToIeee r
                    in
                      if Real.isNan x then Json.String "NaN"
                      else if not (Real.isFinite x) then
                        if Real.< (x, 0.0) then Json.String "-INF" else Json.String "INF"
                      else if Real.== (x, 0.0) then
                        if Real.signBit x then Json.String "-0" else Json.Number "0"
                      else formatDecimalJson (Real.toString x)
                    end
                | _ => fail ("E_JER_TYPE", "expected VReal")
            end
        | P.TString _ =>
            (case v of
                 C.VString s => Json.String s
               | C.VRawString bv => Json.String (Hex.encodeUpper bv)
               | _ => fail ("E_JER_TYPE", "expected VString"))
        | P.TUtcTime => (case v of C.VUtcTime u => Json.String (Asn1Time.formatUtcTimeDer u) | _ => fail ("E_JER_TYPE", "expected VUtcTime"))
        | P.TGeneralizedTime => (case v of C.VGeneralizedTime g => Json.String (Asn1Time.formatGeneralizedTimeDer g) | _ => fail ("E_JER_TYPE", "expected VGeneralizedTime"))
        | P.TDate => (case v of C.VDate d => Json.String (Asn1Time.formatDate d) | _ => fail ("E_JER_TYPE", "expected VDate"))
        | P.TTimeOfDay => (case v of C.VTimeOfDay t => Json.String (Asn1Time.formatTimeOfDay t) | _ => fail ("E_JER_TYPE", "expected VTimeOfDay"))
        | P.TDateTime => (case v of C.VDateTime p => Json.String (Asn1Time.formatDateTime p) | _ => fail ("E_JER_TYPE", "expected VDateTime"))
        | P.TDuration => (case v of C.VDuration d => Json.String (Asn1Time.formatDuration d) | _ => fail ("E_JER_TYPE", "expected VDuration"))
        | P.TSequence {components, ...} =>
            (case v of
                 C.VSequence {fields, ...} =>
                   Json.Object (List.concat (List.map (fn c =>
                     case List.find (fn (nm, _) => nm = #name c) fields of
                         NONE => []
                       | SOME (_, fv) => [(#name c, encodeVal (schema, #typ c, fv))]) components))
               | _ => fail ("E_JER_TYPE", "expected VSequence"))
        | P.TSet {components, ...} =>
            (case v of
                 C.VSet {fields, ...} =>
                   Json.Object (List.concat (List.map (fn c =>
                     case List.find (fn (nm, _) => nm = #name c) fields of
                         NONE => []
                       | SOME (_, fv) => [(#name c, encodeVal (schema, #typ c, fv))]) components))
               | _ => fail ("E_JER_TYPE", "expected VSet"))
        | P.TSequenceOf {elemType, ...} =>
            (case v of
                 C.VSequenceOf xs => Json.Array (List.map (fn x => encodeVal (schema, elemType, x)) xs)
               | _ => fail ("E_JER_TYPE", "expected VSequenceOf"))
        | P.TSetOf {elemType, ...} =>
            (case v of
                 C.VSetOf xs => Json.Array (List.map (fn x => encodeVal (schema, elemType, x)) xs)
               | _ => fail ("E_JER_TYPE", "expected VSetOf"))
        | P.TChoice {alternatives, ...} =>
            (case v of
                 C.VChoice {alternative, value} =>
                   (case List.find (fn a => #name a = alternative) alternatives of
                        SOME a => Json.Object [(alternative, encodeVal (schema, #typ a, value))]
                      | NONE => fail ("E_JER_CHOICE", "unknown CHOICE alternative '" ^ alternative ^ "'"))
               | _ => fail ("E_JER_TYPE", "expected VChoice"))
        | _ =>
            (case v of
                 C.VOpen {raw, ...} => Json.String (Hex.encodeUpper raw)
               | _ => Json.Null)
    end

  and encodeBitString (schema, ty, v) =
    case v of
        C.VBitString bs =>
          let
            val h = Hex.encodeUpper (#bytes bs)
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
          (case Hex.decode h of
               SOME bv =>
                 let
                   val unused =
                     case isFixedBitSize (schema, ty) of
                         SOME bits =>
                           let val cap = Word8Vector.length bv * 8
                           in if cap >= bits andalso cap - bits < 8 then cap - bits
                              else fail ("E_JER_BITSTR", "fixed BIT STRING hex length mismatch") end
                       | NONE => 0
                 in C.VBitString {bytes = bv, unusedBits = unused} end
             | NONE => fail ("E_JER_BITSTR", "invalid hex in JER BIT STRING"))
      | Json.Object _ =>
          (case (Json.member ("value", j), Json.member ("length", j)) of
               (SOME (Json.String h), SOME (Json.Number ln)) =>
                 (case (Hex.decode h, Int.fromString ln) of
                      (SOME bv, SOME bits) =>
                        let
                          val cap = Word8Vector.length bv * 8
                          val unused = cap - bits
                        in
                          if bits < 0 orelse unused < 0 orelse unused > 7 then
                            fail ("E_JER_BITSTR", "invalid JER BIT STRING length")
                          else C.VBitString {bytes = bv, unusedBits = unused}
                        end
                    | _ => fail ("E_JER_BITSTR", "malformed JER BIT STRING object"))
             | _ => fail ("E_JER_BITSTR", "JER variable BIT STRING requires {value, length}"))
      | _ => fail ("E_JER_BITSTR", "expected string or object for JER BIT STRING")

  fun decodeVal (schema, ty, j) : C.typed_value =
    let
      val ty0 = derefType (schema, ty)
    in
      case ty0 of
          P.TConstrained {base, ...} =>
            (case stripConstraints (schema, base) of
                 P.TBitString _ => decodeBitString (schema, ty0, j)
               | _ => decodeVal (schema, base, j))
        | P.TTagged {inner, ...} => decodeVal (schema, inner, j)
        | P.TBoolean => (case j of Json.Bool b => C.VBool b | _ => fail ("E_JER_BOOL", "expected JSON boolean"))
        | P.TInteger _ =>
            (case Json.toIntInf j of
                 SOME k => C.VInt k
               | NONE => fail ("E_JER_INT", "expected integer JSON number"))
        | P.TEnumerated {root, extensions, ...} =>
            (case j of
                 Json.String nm =>
                   (case List.find (fn n => #name n = nm) (root @ extensions) of
                        SOME n => C.VEnum {name = SOME nm, value = #value n}
                      | NONE => fail ("E_JER_ENUM", "unknown JER ENUMERATED '" ^ nm ^ "'"))
               | Json.Number _ =>
                   (case Json.toIntInf j of
                        SOME k => C.VEnum {name = NONE, value = k}
                      | NONE => fail ("E_JER_ENUM", "invalid numeric JER ENUMERATED"))
               | _ => fail ("E_JER_ENUM", "expected string or integer for JER ENUMERATED"))
        | P.TBitString _ => decodeBitString (schema, ty0, j)
        | P.TOctetString =>
            (case j of
                 Json.String h =>
                   (case Hex.decode h of
                        SOME bv => C.VOctetString bv
                      | NONE => fail ("E_JER_HEX", "invalid hex in JER OCTET STRING"))
               | _ => fail ("E_JER_HEX", "expected hex string for JER OCTET STRING"))
        | P.TNull => (case j of Json.Null => C.VNull | _ => fail ("E_JER_NULL", "expected JSON null"))
        | P.TOid =>
            (case j of Json.String s => C.VOid (Asn1Oid.parse s) | _ => fail ("E_JER_OID", "expected OID string"))
        | P.TRelOid =>
            (case j of Json.String s => C.VRelOid (Asn1Oid.parseRel s) | _ => fail ("E_JER_RELOID", "expected RELATIVE-OID string"))
        | P.TReal =>
            (case j of
                 Json.String "INF" => C.VReal Asn1.RealPosInf
               | Json.String "-INF" => C.VReal Asn1.RealNegInf
               | Json.String "NaN" => C.VReal Asn1.RealNaN
               | Json.String "-0" => C.VReal Asn1.RealNegZero
               | Json.Number s =>
                   if s = "0" orelse s = "0.0" then C.VReal Asn1.RealZero
                   else if s = "-0" orelse s = "-0.0" then C.VReal Asn1.RealNegZero
                   else
                     let val sml = String.translate (fn #"-" => "~" | #"+" => "" | c => str c) s
                     in
                       case Real.fromString sml of
                           SOME r => C.VReal (Asn1.realFromIeee r)
                         | NONE => C.VReal (Asn1.RealDecimal s)
                     end
               | _ => fail ("E_JER_REAL", "expected JSON number or special REAL string"))
        | P.TString _ =>
            (case j of Json.String s => C.VString s | _ => fail ("E_JER_STR", "expected JSON string"))
        | P.TUtcTime =>
            (case j of Json.String s => C.VUtcTime (Asn1Time.parseUtcTime Asn1Config.ber s)
                     | _ => fail ("E_JER_TIME", "expected UTCTime string"))
        | P.TGeneralizedTime =>
            (case j of Json.String s => C.VGeneralizedTime (Asn1Time.parseGeneralizedTime Asn1Config.ber s)
                     | _ => fail ("E_JER_TIME", "expected GeneralizedTime string"))
        | P.TDate => (case j of Json.String s => C.VDate (Asn1Time.parseDate s) | _ => fail ("E_JER_TIME", "expected DATE string"))
        | P.TTimeOfDay => (case j of Json.String s => C.VTimeOfDay (Asn1Time.parseTimeOfDay s) | _ => fail ("E_JER_TIME", "expected TIME-OF-DAY string"))
        | P.TDateTime => (case j of Json.String s => C.VDateTime (Asn1Time.parseDateTime s) | _ => fail ("E_JER_TIME", "expected DATE-TIME string"))
        | P.TDuration => (case j of Json.String s => C.VDuration (Asn1Time.parseDuration s) | _ => fail ("E_JER_TIME", "expected DURATION string"))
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
                                    SOME dv => (#name c, schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                                  | NONE =>
                                      if #optional c orelse isSome (#extensionGroup c) then acc
                                      else fail ("E_JER_MISSING", "missing JER SEQUENCE member '" ^ #name c ^ "'")))
                         [] components
                   in C.VSequence {fields = flds, unknownExtensions = []} end
               | _ => fail ("E_JER_SEQ", "expected JSON object for JER SEQUENCE"))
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
                                    SOME dv => (#name c, schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                                  | NONE =>
                                      if #optional c orelse isSome (#extensionGroup c) then acc
                                      else fail ("E_JER_MISSING", "missing JER SET member '" ^ #name c ^ "'")))
                         [] components
                   in C.VSet {fields = flds, unknownExtensions = []} end
               | _ => fail ("E_JER_SET", "expected JSON object for JER SET"))
        | P.TSequenceOf {elemType, ...} =>
            (case j of
                 Json.Array xs => C.VSequenceOf (List.map (fn x => decodeVal (schema, elemType, x)) xs)
               | _ => fail ("E_JER_ARR", "expected JSON array for JER SEQUENCE OF"))
        | P.TSetOf {elemType, ...} =>
            (case j of
                 Json.Array xs => C.VSetOf (List.map (fn x => decodeVal (schema, elemType, x)) xs)
               | _ => fail ("E_JER_ARR", "expected JSON array for JER SET OF"))
        | P.TChoice {alternatives, ...} =>
            (case j of
                 Json.Object [(altName, altVal)] =>
                   (case List.find (fn a => #name a = altName) alternatives of
                        SOME a => C.VChoice {alternative = altName, value = decodeVal (schema, #typ a, altVal)}
                      | NONE => fail ("E_JER_CHOICE", "unknown JER CHOICE alternative '" ^ altName ^ "'"))
               | _ => fail ("E_JER_CHOICE", "JER CHOICE must be a single-member JSON object"))
        | _ =>
            (case j of
                 Json.String h =>
                   (case Hex.decode h of
                        SOME bv => C.VOpen {resolved = NONE, raw = bv}
                      | NONE => C.VOpen {resolved = NONE, raw = Byte.stringToBytes h})
               | _ => fail ("E_JER_OPEN", "expected hex string for JER open type"))
    end

  fun toJson (target as {schema, ...} : C.target) v =
    encodeVal (schema, lookupRoot target, v)

  fun fromJson (target as {schema, ...} : C.target) j =
    decodeVal (schema, lookupRoot target, j)

  fun encode target v = Byte.stringToBytes (Json.encode (toJson target v))

  fun decode target bytes =
    let
      val j =
        (Json.parseBytes JsonConfig.rfc8259 bytes)
        handle JsonPos.JsonError {message, ...} => fail ("E_JER_JSON", message)
    in fromJson target j end
end
