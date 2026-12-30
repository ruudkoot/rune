(* ITU-T X.697 JSON Encoding Rules (JER) bridged directly to
   Rune's lib/json (`Json.value`).

   Implements: ASN1_JER *)
structure Asn1Jer :> ASN1_JER =
struct
  structure P = Asn1Schema
  structure C = Asn1Codec

  val maxDepth = 512

  fun fail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Jer, code = code, message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  fun limitFail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Limit, code = code, message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  fun schemaFail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Schema, code = code, message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  fun checkDepth depth =
    if depth > maxDepth then
      limitFail ("E_JER_DEPTH", "JER nesting depth exceeded maximum of " ^ Int.toString maxDepth)
    else ()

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
        | loop (P.TSelection {fieldName, choiceType}, fuel) =
            if fuel <= 0 then schemaFail ("E_TYPE_CYCLE", "cyclic selection type '" ^ fieldName ^ "'")
            else
              (case loop (choiceType, fuel - 1) of
                   P.TChoice {alternatives, ...} =>
                     (case List.find (fn a => #name a = fieldName) alternatives of
                          SOME a => loop (#typ a, fuel - 1)
                        | NONE => schemaFail ("E_UNKNOWN_TYPE", "unknown CHOICE selection '" ^ fieldName ^ "'"))
                 | P.TConstrained {base, ...} => loop (P.TSelection {fieldName = fieldName, choiceType = base}, fuel - 1)
                 | P.TTagged {inner, ...} => loop (P.TSelection {fieldName = fieldName, choiceType = inner}, fuel - 1)
                 | _ => schemaFail ("E_SCHEMA", "selection type base is not a CHOICE"))
        | loop (t, _) = t
    in
      loop (ty, 64)
    end

  fun stripConstraintsAndTags (schema, ty) =
    case derefType (schema, ty) of
        P.TConstrained {base, ...} => stripConstraintsAndTags (schema, base)
      | P.TTagged {inner, ...} => stripConstraintsAndTags (schema, inner)
      | t => t

  fun schemaDefaultToTyped (schema, ty, v) =
    let
      val base = stripConstraintsAndTags (schema, ty)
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
                             | _ => schemaFail ("E_DEFAULT_REF", "unresolved INTEGER default reference '" ^ nm ^ "'")))
               | NONE => schemaFail ("E_DEFAULT_TYPE", "invalid INTEGER default value"))
        | (P.TEnumerated {root, extensions, ...}, Asn1.Utf8String s) =>
            (case resolveRefName s of
                 SOME nm =>
                   (case List.find (fn n => #name n = nm) (root @ extensions) of
                        SOME n => C.VEnum {name = SOME (#name n), value = #value n}
                      | NONE => schemaFail ("E_DEFAULT_REF", "unresolved ENUMERATED default '" ^ nm ^ "'"))
               | NONE => schemaFail ("E_DEFAULT_TYPE", "invalid ENUMERATED default value"))
        | (P.TEnumerated {root, extensions, ...}, Asn1.Integer k) =>
            (case List.find (fn n => #value n = k) (root @ extensions) of
                 SOME n => C.VEnum {name = SOME (#name n), value = k}
               | NONE => C.VEnum {name = NONE, value = k})
        | (P.TEnumerated {root, extensions, ...}, Asn1.Enumerated k) =>
            (case List.find (fn n => #value n = k) (root @ extensions) of
                 SOME n => C.VEnum {name = SOME (#name n), value = k}
               | NONE => C.VEnum {name = NONE, value = k})
        | (P.TBitString _, Asn1.BitString bs) => C.VBitString bs
        | (P.TBitString _, Asn1.Sequence []) => C.VBitString {bytes = Word8Vector.fromList [], unusedBits = 0}
        | (P.TOctetString, Asn1.OctetString bv) => C.VOctetString bv
        | (P.TNull, Asn1.Null) => C.VNull
        | (P.TOid, Asn1.Oid o') => C.VOid o'
        | (P.TRelOid, Asn1.RelOid r) => C.VRelOid r
        | (P.TReal, Asn1.Real r) => C.VReal r
        | (P.TString _, Asn1.Utf8String s) => C.VString s
        | (P.TString _, Asn1.NumericString s) => C.VString s
        | (P.TString _, Asn1.PrintableString s) => C.VString s
        | (P.TString _, Asn1.IA5String s) => C.VString s
        | (P.TString _, Asn1.VisibleString s) => C.VString s
        | (P.TString _, Asn1.UniversalString s) => C.VString s
        | (P.TString _, Asn1.BmpString s) => C.VString s
        | (P.TString _, Asn1.ObjectDescriptor s) => C.VString s
        | (P.TTime, Asn1.Time s) => C.VString s
        | (P.TTime, Asn1.Utf8String s) => C.VString s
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
               | Asn1.NumericString s => C.VString s
               | Asn1.PrintableString s => C.VString s
               | Asn1.IA5String s => C.VString s
               | Asn1.VisibleString s => C.VString s
               | Asn1.UniversalString s => C.VString s
               | Asn1.BmpString s => C.VString s
               | Asn1.ObjectDescriptor s => C.VString s
               | Asn1.Time s => C.VString s
               | Asn1.UtcTime u => C.VUtcTime u
               | Asn1.GeneralizedTime g => C.VGeneralizedTime g
               | Asn1.Date d => C.VDate d
               | Asn1.TimeOfDay t => C.VTimeOfDay t
               | Asn1.DateTime p => C.VDateTime p
               | Asn1.Duration d => C.VDuration d
               | _ => schemaFail ("E_DEFAULT_TYPE", "unsupported ASN.1 DEFAULT value"))
    end

  fun formatInt k =
    if IntInf.< (k, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ k)
    else IntInf.toString k

  fun validateBitString ({bytes, unusedBits} : Asn1.bit_string) =
    let
      val n = Word8Vector.length bytes
    in
      if unusedBits < 0 orelse unusedBits > 7 then
        fail ("E_JER_BITSTR", "BIT STRING unusedBits must be in 0..7")
      else if n = 0 andalso unusedBits <> 0 then
        fail ("E_JER_BITSTR", "empty BIT STRING must have 0 unusedBits")
      else if unusedBits > 0 then
        let
          val last = Word8Vector.sub (bytes, n - 1)
          val mask = Word8.- (Word8.<< (0wx01, Word.fromInt unusedBits), 0wx01)
        in
          if Word8.andb (last, mask) <> 0wx00 then
            fail ("E_JER_BITSTR", "BIT STRING trailing unused bits must be zero")
          else ()
        end
      else ()
    end

  fun isFixedBitSize (schema, ty) : IntInf.int option =
    let val b = Asn1Schema.effectiveBounds (schema, ty)
    in
      case (#lower b, #upper b, #extensible b) of
          (SOME lo, SOME hi, false) =>
            if lo = hi andalso IntInf.>= (lo, IntInf.fromInt 0) then SOME lo
            else NONE
        | _ => NONE
    end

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

  (* Validate strict RFC 8259 JSON number grammar and split into parts. *)
  fun parseStrictJsonNumber raw =
    let
      val n = size raw
      val () = if n = 0 then fail ("E_JER_REAL", "empty JSON number") else ()
      val (neg, body) =
        if String.sub (raw, 0) = #"-" then (true, String.extract (raw, 1, NONE))
        else (false, raw)
      val (mant, expOpt) = splitAt (fn c => c = #"e" orelse c = #"E") body
      val (intPart, fracOpt) = splitAt (fn c => c = #".") mant
      val () =
        if not (onlyDigits intPart) then
          fail ("E_JER_REAL", "invalid JSON number integer part: " ^ raw)
        else if size intPart > 1 andalso String.sub (intPart, 0) = #"0" then
          fail ("E_JER_REAL", "leading zero in JSON number: " ^ raw)
        else ()
      val fracPart =
        case fracOpt of
            NONE => ""
          | SOME f =>
              if onlyDigits f then f
              else fail ("E_JER_REAL", "invalid JSON number fraction part: " ^ raw)
      val expInfo =
        case expOpt of
            NONE => NONE
          | SOME eRaw =>
              let
                val (eNeg, eDigits) =
                  if String.isPrefix "-" eRaw then (true, String.extract (eRaw, 1, NONE))
                  else if String.isPrefix "+" eRaw then (false, String.extract (eRaw, 1, NONE))
                  else (false, eRaw)
              in
                if onlyDigits eDigits then SOME (eNeg, eDigits)
                else fail ("E_JER_REAL", "invalid JSON number exponent: " ^ raw)
              end
    in
      {neg = neg, intPart = intPart, fracPart = fracPart, expInfo = expInfo}
    end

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
          val hasIntDigits = int0 <> ""
          val hasFracDigits = case fracOpt of SOME f => f <> "" | NONE => false
          val () =
            if not hasIntDigits andalso not hasFracDigits then
              fail ("E_JER_REAL", "REAL literal has no digits: " ^ raw)
            else ()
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

  fun checkNoDuplicateKeys (code, pairs : (string * 'a) list) =
    let
      fun lp [] = ()
        | lp ((k, _) :: rest) =
            if List.exists (fn (k2, _) => k = k2) rest then
              fail (code, "duplicate member '" ^ k ^ "'")
            else lp rest
    in lp pairs end

  fun activeExtGroups (components : P.component list, presentNames : string list) : int list =
    List.foldl (fn (c, acc) =>
      case #extensionGroup c of
          SOME g =>
            if List.exists (fn nm => nm = #name c) presentNames
               andalso not (List.exists (fn x => x = g) acc)
            then g :: acc
            else acc
        | NONE => acc) [] components

  fun isGroupActive (active : int list, g : int) =
    List.exists (fn x => x = g) active

  fun encodeVal (depth, schema, ty, v) : Json.value =
    let
      val () = checkDepth depth
      val ty0 = derefType (schema, ty)
    in
      case stripConstraintsAndTags (schema, ty0) of
          P.TBitString _ => encodeBitString (schema, ty0, v)
        | _ =>
            (case ty0 of
                 P.TConstrained {base, ...} => encodeVal (depth, schema, base, v)
               | P.TTagged {inner, ...} => encodeVal (depth, schema, inner, v)
               | P.TBoolean =>
                   (case v of C.VBool b => Json.Bool b | _ => fail ("E_JER_TYPE", "expected VBool"))
               | P.TInteger _ =>
                   (case v of C.VInt k => Json.Number (formatInt k) | _ => fail ("E_JER_TYPE", "expected VInt"))
               | P.TEnumerated {root, extensible, extensions} =>
                   let val allEnums = root @ extensions
                   in
                     case v of
                         C.VEnum {name = SOME nm, value} =>
                           (case List.find (fn n => #name n = nm) allEnums of
                                SOME n =>
                                  if #value n = value then Json.String nm
                                  else fail ("E_JER_ENUM", "ENUMERATED name/value mismatch for '" ^ nm ^ "'")
                              | NONE => fail ("E_JER_ENUM", "unknown ENUMERATED identifier '" ^ nm ^ "'"))
                       | C.VEnum {name = NONE, value} =>
                           (case List.find (fn n => #value n = value) allEnums of
                                SOME n => Json.String (#name n)
                              | NONE =>
                                  if extensible then Json.Number (formatInt value)
                                  else fail ("E_JER_ENUM", "unknown non-extensible ENUMERATED value " ^ formatInt value))
                       | _ => fail ("E_JER_TYPE", "expected VEnum")
                   end
               | P.TOctetString =>
                   (case v of C.VOctetString bv => Json.String (Hex.encodeUpper bv)
                            | _ => fail ("E_JER_TYPE", "expected VOctetString"))
               | P.TNull =>
                   (case v of C.VNull => Json.Null | _ => fail ("E_JER_TYPE", "expected VNull"))
               | P.TOid =>
                   (case v of C.VOid o' => Json.String (Asn1Oid.toString o') | _ => fail ("E_JER_TYPE", "expected VOid"))
               | P.TRelOid =>
                   (case v of C.VRelOid r => Json.String (Asn1Oid.relToString r) | _ => fail ("E_JER_TYPE", "expected VRelOid"))
               | P.TReal =>
                   (case v of
                        C.VReal Asn1.RealZero => Json.Number "0"
                      | C.VReal Asn1.RealNegZero => Json.String "-0"
                      | C.VReal Asn1.RealPosInf => Json.String "INF"
                      | C.VReal Asn1.RealNegInf => Json.String "-INF"
                      | C.VReal Asn1.RealNaN => Json.String "NaN"
                      | C.VReal (Asn1.RealDecimal s) => formatDecimalJson s
                      | C.VReal (r as Asn1.RealBinary {mantissa, ...}) =>
                          if mantissa = IntInf.fromInt 0 then Json.Number "0"
                          else
                            let val x = Asn1.realToIeee r
                            in
                              if not (Real.isFinite x) orelse Real.== (x, 0.0) then
                                fail ("E_JER_REAL", "binary REAL value overflows or underflows IEEE-754 range")
                              else formatDecimalJson (Real.toString x)
                            end
                      | _ => fail ("E_JER_TYPE", "expected VReal"))
               | P.TString _ =>
                   (case v of
                        C.VString s => Json.String s
                      | C.VRawString bv => Json.String (Hex.encodeUpper bv)
                      | _ => fail ("E_JER_TYPE", "expected VString"))
               | P.TTime =>
                   (case v of C.VString s => Json.String s | _ => fail ("E_JER_TYPE", "expected VString for TIME"))
               | P.TUtcTime =>
                   (case v of C.VUtcTime u => Json.String (Asn1Time.formatUtcTimeBer u) | _ => fail ("E_JER_TYPE", "expected VUtcTime"))
               | P.TGeneralizedTime =>
                   (case v of C.VGeneralizedTime g => Json.String (Asn1Time.formatGeneralizedTimeBer g) | _ => fail ("E_JER_TYPE", "expected VGeneralizedTime"))
               | P.TDate => (case v of C.VDate d => Json.String (Asn1Time.formatDate d) | _ => fail ("E_JER_TYPE", "expected VDate"))
               | P.TTimeOfDay => (case v of C.VTimeOfDay t => Json.String (Asn1Time.formatTimeOfDay t) | _ => fail ("E_JER_TYPE", "expected VTimeOfDay"))
               | P.TDateTime => (case v of C.VDateTime p => Json.String (Asn1Time.formatDateTime p) | _ => fail ("E_JER_TYPE", "expected VDateTime"))
               | P.TDuration => (case v of C.VDuration d => Json.String (Asn1Time.formatDuration d) | _ => fail ("E_JER_TYPE", "expected VDuration"))
               | P.TSequence {components, ...} =>
                   (case v of
                        C.VSequence {fields, ...} =>
                          encodeComposite (depth, schema, components, fields)
                      | _ => fail ("E_JER_TYPE", "expected VSequence"))
               | P.TSet {components, ...} =>
                   (case v of
                        C.VSet {fields, ...} =>
                          encodeComposite (depth, schema, components, fields)
                      | _ => fail ("E_JER_TYPE", "expected VSet"))
               | P.TSequenceOf {elemType, ...} =>
                   (case v of
                        C.VSequenceOf xs => Json.Array (List.map (fn x => encodeVal (depth + 1, schema, elemType, x)) xs)
                      | _ => fail ("E_JER_TYPE", "expected VSequenceOf"))
               | P.TSetOf {elemType, ...} =>
                   (case v of
                        C.VSetOf xs => Json.Array (List.map (fn x => encodeVal (depth + 1, schema, elemType, x)) xs)
                      | _ => fail ("E_JER_TYPE", "expected VSetOf"))
               | P.TChoice {alternatives, ...} =>
                   (case v of
                        C.VChoice {alternative, value} =>
                          (case List.find (fn a => #name a = alternative) alternatives of
                               SOME a => Json.Object [(alternative, encodeVal (depth + 1, schema, #typ a, value))]
                             | NONE => fail ("E_JER_CHOICE", "unknown CHOICE alternative '" ^ alternative ^ "'"))
                      | _ => fail ("E_JER_TYPE", "expected VChoice"))
               | P.TAny _ =>
                   (case v of
                        C.VOpen {raw, ...} => Json.String (Hex.encodeUpper raw)
                      | _ => fail ("E_JER_TYPE", "expected VOpen for ANY"))
               | P.TOpenType _ =>
                   (case v of
                        C.VOpen {raw, ...} => Json.String (Hex.encodeUpper raw)
                      | _ => fail ("E_JER_TYPE", "expected VOpen for open type"))
               | _ => fail ("E_JER_TYPE", "unsupported schema type in JER encoder"))
    end

  and encodeComposite (depth, schema, components, fields) =
    let
      val () = checkNoDuplicateKeys ("E_JER_DUP_FIELD", fields)
      val () = List.app (fn (nm, _) =>
        if List.exists (fn c => #name c = nm) components then ()
        else fail ("E_JER_UNKNOWN_FIELD", "unknown component '" ^ nm ^ "'")) fields
      val active = activeExtGroups (components, List.map #1 fields)
      val pairs =
        List.concat (List.map (fn c =>
          case List.find (fn (nm, _) => nm = #name c) fields of
              SOME (_, fv) => [(#name c, encodeVal (depth + 1, schema, #typ c, fv))]
            | NONE =>
                if #optional c orelse isSome (#defaultVal c) then []
                else
                  (case #extensionGroup c of
                       NONE => fail ("E_JER_MISSING", "missing mandatory component '" ^ #name c ^ "'")
                     | SOME g =>
                         if isGroupActive (active, g) then
                           fail ("E_JER_MISSING", "missing mandatory extension-group component '" ^ #name c ^ "'")
                         else [])) components)
    in
      Json.Object pairs
    end

  and encodeBitString (schema, ty, v) =
    case v of
        C.VBitString bs =>
          let
            val () = validateBitString bs
            val h = Hex.encodeUpper (#bytes bs)
            val len = IntInf.fromInt (Asn1.bitLength bs)
          in
            case isFixedBitSize (schema, ty) of
                SOME fixedBits =>
                  if len = fixedBits then Json.String h
                  else fail ("E_JER_BITSTR", "fixed BIT STRING length mismatch: expected " ^
                                             IntInf.toString fixedBits ^ " bits, got " ^ IntInf.toString len)
              | NONE => Json.Object [("value", Json.String h), ("length", Json.Number (IntInf.toString len))]
          end
      | _ => fail ("E_JER_TYPE", "expected VBitString")

  fun decodeBitString (schema, ty, j) =
    case isFixedBitSize (schema, ty) of
        SOME bits =>
          (case j of
               Json.String h =>
                 (case Hex.decode h of
                      SOME bv =>
                        let
                          val cap = IntInf.* (IntInf.fromInt (Word8Vector.length bv), IntInf.fromInt 8)
                          val diff = IntInf.- (cap, bits)
                        in
                          if IntInf.< (diff, IntInf.fromInt 0) orelse IntInf.> (diff, IntInf.fromInt 7) then
                            fail ("E_JER_BITSTR", "fixed BIT STRING hex length mismatch")
                          else
                            let
                              val bs = {bytes = bv, unusedBits = IntInf.toInt diff}
                              val () = validateBitString bs
                            in C.VBitString bs end
                        end
                    | NONE => fail ("E_JER_BITSTR", "invalid hex in JER fixed BIT STRING"))
             | _ => fail ("E_JER_BITSTR", "expected hex string for JER fixed-size BIT STRING"))
      | NONE =>
          (case j of
               Json.Object ms =>
                 let
                   val () = checkNoDuplicateKeys ("E_JER_BITSTR", ms)
                   val () =
                     if length ms <> 2 then
                       fail ("E_JER_BITSTR", "JER variable BIT STRING object must have exactly 'value' and 'length'")
                     else ()
                 in
                   case (Json.member ("value", j), Json.member ("length", j)) of
                       (SOME (Json.String h), SOME lenVal) =>
                         (case (Hex.decode h, Json.toIntInf lenVal) of
                              (SOME bv, SOME bits) =>
                                let
                                  val cap = IntInf.* (IntInf.fromInt (Word8Vector.length bv), IntInf.fromInt 8)
                                  val diff = IntInf.- (cap, bits)
                                in
                                  if IntInf.< (bits, IntInf.fromInt 0)
                                     orelse IntInf.< (diff, IntInf.fromInt 0)
                                     orelse IntInf.> (diff, IntInf.fromInt 7)
                                  then fail ("E_JER_BITSTR", "invalid JER BIT STRING length")
                                  else
                                    let
                                      val bs = {bytes = bv, unusedBits = IntInf.toInt diff}
                                      val () = validateBitString bs
                                    in C.VBitString bs end
                                end
                            | _ => fail ("E_JER_BITSTR", "malformed JER BIT STRING object"))
                     | _ => fail ("E_JER_BITSTR", "JER variable BIT STRING requires {value, length}")
                 end
             | _ => fail ("E_JER_BITSTR", "expected {value, length} object for JER variable-size BIT STRING"))

  fun decodeVal (depth, schema, ty, j) : C.typed_value =
    let
      val () = checkDepth depth
      val ty0 = derefType (schema, ty)
    in
      case stripConstraintsAndTags (schema, ty0) of
          P.TBitString _ => decodeBitString (schema, ty0, j)
        | _ =>
            (case ty0 of
                 P.TConstrained {base, ...} => decodeVal (depth, schema, base, j)
               | P.TTagged {inner, ...} => decodeVal (depth, schema, inner, j)
               | P.TBoolean =>
                   (case j of Json.Bool b => C.VBool b | _ => fail ("E_JER_BOOL", "expected JSON boolean"))
               | P.TInteger _ =>
                   (case Json.toIntInf j of
                        SOME k => C.VInt k
                      | NONE => fail ("E_JER_INT", "expected integer JSON number"))
               | P.TEnumerated {root, extensible, extensions} =>
                   let val allEnums = root @ extensions
                   in
                     case j of
                         Json.String nm =>
                           (case List.find (fn n => #name n = nm) allEnums of
                                SOME n => C.VEnum {name = SOME nm, value = #value n}
                              | NONE => fail ("E_JER_ENUM", "unknown JER ENUMERATED '" ^ nm ^ "'"))
                       | Json.Number _ =>
                           if not extensible then
                             fail ("E_JER_ENUM", "expected string identifier for non-extensible JER ENUMERATED")
                           else
                             (case Json.toIntInf j of
                                  SOME k =>
                                    (case List.find (fn n => #value n = k) allEnums of
                                         SOME n => fail ("E_JER_ENUM", "known ENUMERATED '" ^ #name n ^ "' must be encoded as string")
                                       | NONE => C.VEnum {name = NONE, value = k})
                                | NONE => fail ("E_JER_ENUM", "invalid numeric JER ENUMERATED"))
                       | _ => fail ("E_JER_ENUM", "expected string for JER ENUMERATED")
                   end
               | P.TOctetString =>
                   (case j of
                        Json.String h =>
                          (case Hex.decode h of
                               SOME bv => C.VOctetString bv
                             | NONE => fail ("E_JER_HEX", "invalid hex in JER OCTET STRING"))
                      | _ => fail ("E_JER_HEX", "expected hex string for JER OCTET STRING"))
               | P.TNull =>
                   (case j of Json.Null => C.VNull | _ => fail ("E_JER_NULL", "expected JSON null"))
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
                          let
                            val {neg, intPart, fracPart, expInfo} = parseStrictJsonNumber s
                          in
                            if isAllZero intPart andalso isAllZero fracPart then
                              C.VReal (if neg then Asn1.RealNegZero else Asn1.RealZero)
                            else
                              let
                                val smlSign = if neg then "~" else ""
                                val smlFrac = if fracPart = "" then "" else "." ^ fracPart
                                val smlExp =
                                  case expInfo of
                                      NONE => ""
                                    | SOME (eNeg, eDigits) => "e" ^ (if eNeg then "~" else "") ^ eDigits
                                val sml = smlSign ^ intPart ^ smlFrac ^ smlExp
                              in
                                case Real.fromString sml of
                                    SOME r =>
                                      if Real.isFinite r andalso not (Real.== (r, 0.0)) then
                                        C.VReal (Asn1.realFromIeee r)
                                      else
                                        C.VReal (Asn1.RealDecimal s)
                                  | NONE => C.VReal (Asn1.RealDecimal s)
                              end
                          end
                      | _ => fail ("E_JER_REAL", "expected JSON number or special REAL string"))
               | P.TString _ =>
                   (case j of Json.String s => C.VString s | _ => fail ("E_JER_STR", "expected JSON string"))
               | P.TTime =>
                   (case j of Json.String s => C.VString s | _ => fail ("E_JER_TIME", "expected TIME string"))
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
               | P.TSequence {components, extensible} =>
                   (case j of
                        Json.Object ms =>
                          C.VSequence {
                            fields = decodeComposite (depth, schema, components, extensible, ms),
                            unknownExtensions = []
                          }
                      | _ => fail ("E_JER_SEQ", "expected JSON object for JER SEQUENCE"))
               | P.TSet {components, extensible} =>
                   (case j of
                        Json.Object ms =>
                          C.VSet {
                            fields = decodeComposite (depth, schema, components, extensible, ms),
                            unknownExtensions = []
                          }
                      | _ => fail ("E_JER_SET", "expected JSON object for JER SET"))
               | P.TSequenceOf {elemType, ...} =>
                   (case j of
                        Json.Array xs => C.VSequenceOf (List.map (fn x => decodeVal (depth + 1, schema, elemType, x)) xs)
                      | _ => fail ("E_JER_ARR", "expected JSON array for JER SEQUENCE OF"))
               | P.TSetOf {elemType, ...} =>
                   (case j of
                        Json.Array xs => C.VSetOf (List.map (fn x => decodeVal (depth + 1, schema, elemType, x)) xs)
                      | _ => fail ("E_JER_ARR", "expected JSON array for JER SET OF"))
               | P.TChoice {alternatives, ...} =>
                   (case j of
                        Json.Object [(altName, altVal)] =>
                          (case List.find (fn a => #name a = altName) alternatives of
                               SOME a => C.VChoice {alternative = altName, value = decodeVal (depth + 1, schema, #typ a, altVal)}
                             | NONE => fail ("E_JER_CHOICE", "unknown JER CHOICE alternative '" ^ altName ^ "'"))
                      | _ => fail ("E_JER_CHOICE", "JER CHOICE must be a single-member JSON object"))
               | P.TAny _ => decodeOpen j
               | P.TOpenType _ => decodeOpen j
               | _ => fail ("E_JER_TYPE", "unsupported schema type in JER decoder"))
    end

  and decodeOpen j =
    case j of
        Json.String h =>
          (case Hex.decode h of
               SOME bv => C.VOpen {resolved = NONE, raw = bv}
             | NONE => fail ("E_JER_OPEN", "invalid hex in JER open type"))
      | _ => fail ("E_JER_OPEN", "expected hex string for JER open type")

  and decodeComposite (depth, schema, components, extensible, ms) =
    let
      val () = checkNoDuplicateKeys ("E_JER_DUP_KEY", ms)
      val () =
        if not extensible then
          List.app (fn (k, _) =>
            if List.exists (fn c => #name c = k) components then ()
            else fail ("E_JER_UNKNOWN_MEMBER", "unknown JER member '" ^ k ^ "'")) ms
        else ()
      val active = activeExtGroups (components, List.map #1 ms)
      fun findMember nm =
        case List.find (fn (k, _) => k = nm) ms of
            SOME (_, v) => SOME v
          | NONE => NONE
    in
      List.foldr (fn (c, acc) =>
        case findMember (#name c) of
            SOME fv => (#name c, decodeVal (depth + 1, schema, #typ c, fv)) :: acc
          | NONE =>
              (case #defaultVal c of
                   SOME dv => (#name c, schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                 | NONE =>
                     if #optional c then acc
                     else
                       (case #extensionGroup c of
                            NONE => fail ("E_JER_MISSING", "missing JER member '" ^ #name c ^ "'")
                          | SOME g =>
                              if isGroupActive (active, g) then
                                fail ("E_JER_MISSING", "missing mandatory JER extension-group member '" ^ #name c ^ "'")
                              else acc)))
        [] components
    end

  fun toJson (target as {schema, ...} : C.target) v =
    encodeVal (0, schema, lookupRoot target, v)

  fun fromJson (target as {schema, ...} : C.target) j =
    decodeVal (0, schema, lookupRoot target, j)

  fun encode target v =
    let
      val s =
        (Json.encode (toJson target v))
        handle JsonPos.JsonError {message, ...} => fail ("E_JER_JSON", message)
    in Byte.stringToBytes s end

  val decodeJsonCfg = JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate JsonConfig.rfc8259

  fun decode target bytes =
    let
      val j =
        (Json.parseBytes decodeJsonCfg bytes)
        handle JsonPos.JsonError {message, ...} => fail ("E_JER_JSON", message)
    in fromJson target j end
end
