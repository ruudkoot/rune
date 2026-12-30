(* ITU-T X.693 Basic & Canonical XML Encoding Rules (XER/CXER)
   bridged directly to Rune's lib/xml (`Xml.document`).

   Implements: ASN1_XER *)
structure Asn1Xer :> ASN1_XER =
struct
  structure P = Asn1Schema
  structure C = Asn1Codec

  val maxDepth = 512
  val maxIntDigits = 1048576

  fun fail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Xer, code = code, message = msg,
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
      limitFail ("E_XER_DEPTH", "XER nesting depth exceeded maximum of " ^ Int.toString maxDepth)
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

  fun baseUniversalTag ty =
    case ty of
        P.TBoolean => SOME Asn1Tag.boolTag
      | P.TInteger _ => SOME Asn1Tag.integerTag
      | P.TEnumerated _ => SOME Asn1Tag.enumeratedTag
      | P.TBitString _ => SOME Asn1Tag.bitStringTag
      | P.TOctetString => SOME Asn1Tag.octetStringTag
      | P.TNull => SOME Asn1Tag.nullTag
      | P.TOid => SOME Asn1Tag.oidTag
      | P.TRelOid => SOME Asn1Tag.relOidTag
      | P.TReal => SOME Asn1Tag.realTag
      | P.TString t => SOME t
      | P.TUtcTime => SOME Asn1Tag.utcTimeTag
      | P.TGeneralizedTime => SOME Asn1Tag.generalizedTimeTag
      | P.TTime => SOME Asn1Tag.timeTag
      | P.TDate => SOME Asn1Tag.dateTag
      | P.TTimeOfDay => SOME Asn1Tag.timeOfDayTag
      | P.TDateTime => SOME Asn1Tag.dateTimeTag
      | P.TDuration => SOME Asn1Tag.durationTag
      | P.TSequence _ => SOME Asn1Tag.sequenceTag
      | P.TSequenceOf _ => SOME Asn1Tag.sequenceTag
      | P.TSet _ => SOME Asn1Tag.setTag
      | P.TSetOf _ => SOME Asn1Tag.setTag
      | _ => NONE

  fun expectedTagsOf (schema, ty) : Asn1Tag.tag list option =
    let
      fun go (t, fuel) =
        if fuel <= 0 then NONE
        else
          case derefType (schema, t) of
              P.TConstrained {base, ...} => go (base, fuel - 1)
            | P.TTagged {tagClass, number, ...} =>
                SOME [{tagClass = tagClass, constructed = false, number = number}]
            | P.TChoice {alternatives, extensible} =>
                if extensible then NONE
                else
                  let
                    fun collect [] acc = SOME acc
                      | collect (a :: rest) acc =
                          (case go (#typ a, fuel - 1) of
                               NONE => NONE
                             | SOME ts => collect rest (acc @ ts))
                  in collect alternatives [] end
            | P.TAny _ => NONE
            | P.TOpenType _ => NONE
            | other =>
                (case baseUniversalTag other of
                     SOME tg => SOME [tg]
                   | NONE => NONE)
    in
      go (ty, 32)
    end

  fun canonicalTagOf (schema, ty) : Asn1Tag.tag =
    case expectedTagsOf (schema, ty) of
        SOME (t :: ts) =>
          List.foldl (fn (x, best) =>
            case Asn1Tag.compareCanonical (x, best) of LESS => x | _ => best) t ts
      | _ => Asn1Tag.make (Asn1Tag.Private, false, 0)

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

  fun stringTagName (t : Asn1Tag.tag) =
    if IntInf.< (#number t, IntInf.fromInt 0) orelse IntInf.> (#number t, IntInf.fromInt 30) then
      "UTF8String"
    else
      case IntInf.toInt (#number t) of
          12 => "UTF8String" | 18 => "NumericString" | 19 => "PrintableString"
        | 20 => "TeletexString" | 21 => "VideotexString" | 22 => "IA5String"
        | 25 => "GraphicString" | 26 => "VisibleString" | 27 => "GeneralString"
        | 28 => "UniversalString" | 30 => "BMPString" | 7 => "ObjectDescriptor"
        | _ => "UTF8String"

  fun qname localName : XmlName.qname = {prefix = NONE, uri = NONE, localName = localName}

  fun mkElem (name, children) : Xml.element = {
    name = qname name, namespaces = [], attributes = [], children = children
  }

  fun mkDoc root : Xml.document = {
    version = XmlName.V1_0, encoding = NONE, standalone = NONE,
    baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
  }

  fun stripTypeName name =
    let
      val n = size name
      fun findDot i =
        if i >= n then NONE
        else if String.sub (name, i) = #"." then SOME i
        else findDot (i + 1)
    in
      case findDot 0 of
          SOME i => String.substring (name, i + 1, n - i - 1)
        | NONE => name
    end

  fun elemNameForType (schema, ty) =
    case ty of
        P.TRef {typeName, ...} => typeName
      | P.TConstrained {base, ...} => elemNameForType (schema, base)
      | P.TTagged {inner, ...} => elemNameForType (schema, inner)
      | P.TSelection _ => elemNameForType (schema, derefType (schema, ty))
      | P.TBoolean => "BOOLEAN"
      | P.TInteger _ => "INTEGER"
      | P.TEnumerated _ => "ENUMERATED"
      | P.TBitString _ => "BIT_STRING"
      | P.TOctetString => "OCTET_STRING"
      | P.TNull => "NULL"
      | P.TOid => "OBJECT_IDENTIFIER"
      | P.TRelOid => "RELATIVE-OID"
      | P.TReal => "REAL"
      | P.TString t => stringTagName t
      | P.TUtcTime => "UTCTime"
      | P.TGeneralizedTime => "GeneralizedTime"
      | P.TTime => "TIME"
      | P.TDate => "DATE"
      | P.TTimeOfDay => "TIME-OF-DAY"
      | P.TDateTime => "DATE-TIME"
      | P.TDuration => "DURATION"
      | P.TSequence _ => "SEQUENCE"
      | P.TSet _ => "SET"
      | P.TSequenceOf _ => "SEQUENCE_OF"
      | P.TSetOf _ => "SET_OF"
      | P.TChoice _ => "CHOICE"
      | _ => "VALUE"

  fun validateBitString ({bytes, unusedBits} : Asn1.bit_string) =
    let
      val n = Word8Vector.length bytes
    in
      if unusedBits < 0 orelse unusedBits > 7 then
        fail ("E_XER_BITSTR", "BIT STRING unusedBits must be in 0..7")
      else if n = 0 andalso unusedBits <> 0 then
        fail ("E_XER_BITSTR", "empty BIT STRING must have 0 unusedBits")
      else if unusedBits > 0 then
        let
          val last = Word8Vector.sub (bytes, n - 1)
          val mask = Word8.- (Word8.<< (0wx01, Word.fromInt unusedBits), 0wx01)
        in
          if Word8.andb (last, mask) <> 0wx00 then
            fail ("E_XER_BITSTR", "BIT STRING trailing unused bits must be zero")
          else ()
        end
      else ()
    end

  fun bitStringToBinText bs =
    let
      val () = validateBitString bs
      val tot = Asn1.bitLength bs
      val buf = CharBuf.new tot
      fun lp i = if i >= tot then () else (CharBuf.pushChar (buf, if Asn1.getBit (bs, i) then #"1" else #"0"); lp (i + 1))
      val () = lp 0
    in CharBuf.toString buf end

  fun binTextToBitString s =
    let
      val n = size s
      val buf = CharBuf.new n
      fun filt i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"0" orelse c = #"1" then (CharBuf.pushChar (buf, c); filt (i + 1))
            else if Ascii.isSpace c then filt (i + 1)
            else fail ("E_XER_BITSTR", "illegal character in XER BIT STRING")
          end
      val () = filt 0
      val bits = CharBuf.toString buf
      val nb = size bits
      val nBytes = (nb + 7) div 8
      val unused = if nb = 0 then 0 else nBytes * 8 - nb
      val arr = Word8Array.array (nBytes, 0wx00)
      fun fill i =
        if i >= nb then ()
        else
          (if String.sub (bits, i) = #"1" then
             let val bi = i div 8
                 val mask = Word8.<< (0wx01, Word.fromInt (7 - (i mod 8)))
             in Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask)) end
           else ();
           fill (i + 1))
      val () = fill 0
    in {bytes = Word8Array.vector arr, unusedBits = unused} end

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

  fun pow10 0 = IntInf.fromInt 1
    | pow10 n =
        let
          val half = pow10 (n div 2)
          val sq = IntInf.* (half, half)
        in
          if n mod 2 = 0 then sq else IntInf.* (sq, IntInf.fromInt 10)
        end

  fun parseUnsignedDigits (code, s, startIdx, len) : IntInf.int =
    let
      val () =
        if len <= 0 then fail (code, "expected at least one digit")
        else if len > maxIntDigits then
          limitFail ("E_XER_LIMIT", "integer exceeds maximum digit count")
        else ()
      fun checkAll i =
        if i >= startIdx + len then ()
        else if Ascii.isDigit (String.sub (s, i)) then checkAll (i + 1)
        else fail (code, "invalid digit in XER numeric literal")
      val () = checkAll startIdx
      fun go (i, n) =
        if n <= 9 then
          let
            fun lp (j, acc) =
              if j >= i + n then IntInf.fromInt acc
              else lp (j + 1, acc * 10 + (ord (String.sub (s, j)) - ord #"0"))
          in lp (i, 0) end
        else
          let
            val mid = n div 2
            val hi = go (i, mid)
            val lo = go (i + mid, n - mid)
          in IntInf.+ (IntInf.* (hi, pow10 (n - mid)), lo) end
    in
      go (startIdx, len)
    end

  fun parseDecimalLiteral (allowTildeAndComma, raw) =
    let
      val t0 = Ascii.trim raw
      val () = if size t0 = 0 then fail ("E_XER_REAL", "empty REAL literal") else ()
      val t1 =
        if allowTildeAndComma then
          String.translate (fn #"~" => "-" | #"," => "." | c => str c) t0
        else t0
      val (neg, body) =
        if String.isPrefix "-" t1 then (true, String.extract (t1, 1, NONE))
        else if String.isPrefix "+" t1 then (false, String.extract (t1, 1, NONE))
        else (false, t1)
      val (mant, expOpt) = splitAt (fn c => c = #"e" orelse c = #"E") body
      val (int0, fracOpt) = splitAt (fn c => c = #".") mant
      val hasInt = int0 <> ""
      val hasFrac = case fracOpt of SOME f => f <> "" | NONE => false
      val () =
        if not hasInt andalso not hasFrac then
          fail ("E_XER_REAL", "REAL literal has no digits: " ^ raw)
        else ()
      val intDigits =
        if int0 = "" then "0"
        else if onlyDigits int0 then int0
        else fail ("E_XER_REAL", "invalid REAL integer part: " ^ raw)
      val fracDigits =
        case fracOpt of
            NONE => ""
          | SOME "" => ""
          | SOME f =>
              if onlyDigits f then f
              else fail ("E_XER_REAL", "invalid REAL fraction part: " ^ raw)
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
                else fail ("E_XER_REAL", "invalid REAL exponent: " ^ raw)
              end
    in
      {neg = neg, intDigits = intDigits, fracDigits = fracDigits, expInfo = expInfo}
    end

  fun formatCxerFinite {neg, intDigits, fracDigits, expInfo} =
    if isAllZero intDigits andalso isAllZero fracDigits then
      if neg then "-0" else "0"
    else
      let
        val allDigits = intDigits ^ fracDigits
        val n = size allDigits
        fun findFirst i =
          if i >= n then n
          else if String.sub (allDigits, i) <> #"0" then i
          else findFirst (i + 1)
        fun findLast i =
          if i <= 0 then 0
          else if String.sub (allDigits, i) <> #"0" then i
          else findLast (i - 1)
        val fnz = findFirst 0
        val lnz = findLast (n - 1)
        val sigDigits = String.substring (allDigits, fnz, lnz - fnz + 1)
        val exp10 =
          case expInfo of
              NONE => IntInf.fromInt 0
            | SOME (eNeg, eDigits) =>
                let val mag = parseUnsignedDigits ("E_XER_REAL", eDigits, 0, size eDigits)
                in if eNeg then IntInf.~ mag else mag end
        val shift = IntInf.fromInt (size intDigits - 1 - fnz)
        val normExp = IntInf.+ (exp10, shift)
        val sign = if neg then "-" else ""
        val firstChar = String.substring (sigDigits, 0, 1)
        val restFrac =
          if size sigDigits > 1 then String.substring (sigDigits, 1, size sigDigits - 1)
          else "0"
      in
        sign ^ firstChar ^ "." ^ restFrac ^ "E" ^ formatInt normExp
      end

  fun formatBasicFinite {neg, intDigits, fracDigits, expInfo} =
    if isAllZero intDigits andalso isAllZero fracDigits then
      if neg then "-0" else "0"
    else
      let
        val sign = if neg then "-" else ""
        val ip = stripLeadZeros intDigits
        val fp = if fracDigits = "" then "" else "." ^ fracDigits
        val ep =
          case expInfo of
              NONE => ""
            | SOME (eNeg, eDigits) =>
                "E" ^ (if eNeg then "-" else "") ^ stripLeadZeros eDigits
      in
        sign ^ ip ^ fp ^ ep
      end

  fun checkNoDuplicateFields (code, fields : (string * 'a) list) =
    let
      fun lp [] = ()
        | lp ((k, _) :: rest) =
            if List.exists (fn (k2, _) => k = k2) rest then
              fail (code, "duplicate component '" ^ k ^ "'")
            else lp rest
    in lp fields end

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

  fun encodeNodes (depth, canonical, schema, ty, v) : Xml.node list =
    let
      val () = checkDepth depth
    in
      case stripConstraintsAndTags (schema, ty) of
          P.TBoolean =>
            (case v of C.VBool true => [Xml.Element (mkElem ("true", []))]
                     | C.VBool false => [Xml.Element (mkElem ("false", []))]
                     | _ => fail ("E_XER_TYPE", "expected VBool"))
        | P.TInteger _ =>
            (case v of C.VInt k => [Xml.Text (formatInt k)]
                     | _ => fail ("E_XER_TYPE", "expected VInt"))
        | P.TEnumerated {root, extensible, extensions} =>
            let val allEnums = root @ extensions
            in
              case v of
                  C.VEnum {name = SOME nm, value} =>
                    (case List.find (fn n => #name n = nm) allEnums of
                         SOME n =>
                           if #value n = value then [Xml.Element (mkElem (nm, []))]
                           else fail ("E_XER_ENUM", "ENUMERATED name/value mismatch for '" ^ nm ^ "'")
                       | NONE => fail ("E_XER_ENUM", "unknown ENUMERATED identifier '" ^ nm ^ "'"))
                | C.VEnum {name = NONE, value} =>
                    (case List.find (fn n => #value n = value) allEnums of
                         SOME n => [Xml.Element (mkElem (#name n, []))]
                       | NONE =>
                           if extensible then [Xml.Text (formatInt value)]
                           else fail ("E_XER_ENUM", "unknown non-extensible ENUMERATED value " ^ formatInt value))
                | _ => fail ("E_XER_TYPE", "expected VEnum")
            end
        | P.TBitString _ =>
            (case v of
                 C.VBitString bs =>
                   let val s = bitStringToBinText bs
                   in if s = "" then [] else [Xml.Text s] end
               | _ => fail ("E_XER_TYPE", "expected VBitString"))
        | P.TOctetString =>
            (case v of
                 C.VOctetString bv =>
                   let val h = Hex.encodeUpper bv
                   in if h = "" then [] else [Xml.Text h] end
               | _ => fail ("E_XER_TYPE", "expected VOctetString"))
        | P.TNull =>
            (case v of C.VNull => [] | _ => fail ("E_XER_TYPE", "expected VNull"))
        | P.TOid =>
            (case v of C.VOid o' => [Xml.Text (Asn1Oid.toString o')]
                     | _ => fail ("E_XER_TYPE", "expected VOid"))
        | P.TRelOid =>
            (case v of C.VRelOid r => [Xml.Text (Asn1Oid.relToString r)]
                     | _ => fail ("E_XER_TYPE", "expected VRelOid"))
        | P.TReal =>
            let
              fun emitDecimal raw =
                let
                  val t0 = Ascii.trim raw
                  val low = String.map Char.toLower t0
                in
                  if low = "inf" orelse low = "+inf" orelse low = "plus-infinity" then
                    [Xml.Element (mkElem ("PLUS-INFINITY", []))]
                  else if low = "-inf" orelse low = "~inf" orelse low = "minus-infinity" then
                    [Xml.Element (mkElem ("MINUS-INFINITY", []))]
                  else if low = "nan" orelse low = "not-a-number" then
                    [Xml.Element (mkElem ("NOT-A-NUMBER", []))]
                  else
                    let val parts = parseDecimalLiteral (true, t0)
                    in
                      [Xml.Text (if canonical then formatCxerFinite parts else formatBasicFinite parts)]
                    end
                end
            in
              case v of
                  C.VReal Asn1.RealPosInf => [Xml.Element (mkElem ("PLUS-INFINITY", []))]
                | C.VReal Asn1.RealNegInf => [Xml.Element (mkElem ("MINUS-INFINITY", []))]
                | C.VReal Asn1.RealNaN => [Xml.Element (mkElem ("NOT-A-NUMBER", []))]
                | C.VReal Asn1.RealZero => [Xml.Text "0"]
                | C.VReal Asn1.RealNegZero => [Xml.Text "-0"]
                | C.VReal (Asn1.RealDecimal s) => emitDecimal s
                | C.VReal (r as Asn1.RealBinary {mantissa, ...}) =>
                    if mantissa = IntInf.fromInt 0 then [Xml.Text "0"]
                    else
                      let val x = Asn1.realToIeee r
                      in
                        if not (Real.isFinite x) orelse Real.== (x, 0.0) then
                          fail ("E_XER_REAL", "binary REAL value overflows or underflows IEEE-754 range")
                        else emitDecimal (Real.toString x)
                      end
                | _ => fail ("E_XER_TYPE", "expected VReal")
            end
        | P.TString _ =>
            (case v of
                 C.VString s => if s = "" then [] else [Xml.Text s]
               | C.VRawString bv => let val h = Hex.encodeUpper bv in if h = "" then [] else [Xml.Text h] end
               | _ => fail ("E_XER_TYPE", "expected VString"))
        | P.TTime =>
            (case v of
                 C.VString s => if s = "" then [] else [Xml.Text s]
               | _ => fail ("E_XER_TYPE", "expected VString for TIME"))
        | P.TUtcTime =>
            (case v of C.VUtcTime u => [Xml.Text (if canonical then Asn1Time.formatUtcTimeDer u else Asn1Time.formatUtcTimeBer u)]
                     | _ => fail ("E_XER_TYPE", "expected VUtcTime"))
        | P.TGeneralizedTime =>
            (case v of C.VGeneralizedTime g => [Xml.Text (if canonical then Asn1Time.formatGeneralizedTimeDer g else Asn1Time.formatGeneralizedTimeBer g)]
                     | _ => fail ("E_XER_TYPE", "expected VGeneralizedTime"))
        | P.TDate => (case v of C.VDate d => [Xml.Text (Asn1Time.formatDate d)] | _ => fail ("E_XER_TYPE", "expected VDate"))
        | P.TTimeOfDay => (case v of C.VTimeOfDay t => [Xml.Text (Asn1Time.formatTimeOfDay t)] | _ => fail ("E_XER_TYPE", "expected VTimeOfDay"))
        | P.TDateTime => (case v of C.VDateTime p => [Xml.Text (Asn1Time.formatDateTime p)] | _ => fail ("E_XER_TYPE", "expected VDateTime"))
        | P.TDuration => (case v of C.VDuration d => [Xml.Text (Asn1Time.formatDuration d)] | _ => fail ("E_XER_TYPE", "expected VDuration"))
        | P.TSequence {components, ...} =>
            (case v of
                 C.VSequence {fields, ...} =>
                   encodeComposite (depth, canonical, schema, components, components, fields)
               | _ => fail ("E_XER_TYPE", "expected VSequence"))
        | P.TSet {components, ...} =>
            (case v of
                 C.VSet {fields, ...} =>
                   let
                     val orderedComps =
                       if canonical then
                         ListSort.sort (fn (a, b) =>
                           Asn1Tag.compareCanonical (canonicalTagOf (schema, #typ a),
                                                     canonicalTagOf (schema, #typ b))) components
                       else components
                   in
                     encodeComposite (depth, canonical, schema, components, orderedComps, fields)
                   end
               | _ => fail ("E_XER_TYPE", "expected VSet"))
        | P.TSequenceOf {elemName, elemType} =>
            (case v of
                 C.VSequenceOf xs =>
                   let val en = getOpt (elemName, elemNameForType (schema, elemType))
                   in List.map (fn x => Xml.Element (mkElem (en, encodeNodes (depth + 1, canonical, schema, elemType, x)))) xs end
               | _ => fail ("E_XER_TYPE", "expected VSequenceOf"))
        | P.TSetOf {elemName, elemType} =>
            (case v of
                 C.VSetOf xs =>
                   let
                     val en = getOpt (elemName, elemNameForType (schema, elemType))
                     val elems = List.map (fn x => mkElem (en, encodeNodes (depth + 1, canonical, schema, elemType, x))) xs
                     val sorted =
                       if canonical then
                         let
                           val pairs =
                             List.map (fn e =>
                               (e, (Xml.toString (mkDoc e))
                                   handle XmlPos.XmlError {message, ...} => fail ("E_XER_XML", message))) elems
                         in List.map #1 (ListSort.sort (fn ((_, a), (_, b)) => String.compare (a, b)) pairs) end
                       else elems
                   in List.map Xml.Element sorted end
               | _ => fail ("E_XER_TYPE", "expected VSetOf"))
        | P.TChoice {alternatives, ...} =>
            (case v of
                 C.VChoice {alternative, value} =>
                   (case List.find (fn a => #name a = alternative) alternatives of
                        SOME a => [Xml.Element (mkElem (alternative, encodeNodes (depth + 1, canonical, schema, #typ a, value)))]
                      | NONE => fail ("E_XER_CHOICE", "unknown CHOICE alternative '" ^ alternative ^ "'"))
               | _ => fail ("E_XER_TYPE", "expected VChoice"))
        | P.TAny _ =>
            (case v of
                 C.VOpen {raw, ...} => let val h = Hex.encodeUpper raw in if h = "" then [] else [Xml.Text h] end
               | _ => fail ("E_XER_TYPE", "expected VOpen for ANY"))
        | P.TOpenType _ =>
            (case v of
                 C.VOpen {raw, ...} => let val h = Hex.encodeUpper raw in if h = "" then [] else [Xml.Text h] end
               | _ => fail ("E_XER_TYPE", "expected VOpen for open type"))
        | _ => fail ("E_XER_TYPE", "unsupported schema type in XER encoder")
    end

  and encodeComposite (depth, canonical, schema, allComponents, orderedComps, fields) =
    let
      val () = checkNoDuplicateFields ("E_XER_DUP_FIELD", fields)
      val () = List.app (fn (nm, _) =>
        if List.exists (fn c => #name c = nm) allComponents then ()
        else fail ("E_XER_UNKNOWN_FIELD", "unknown component '" ^ nm ^ "'")) fields
      val active = activeExtGroups (allComponents, List.map #1 fields)
    in
      List.concat (List.map (fn c =>
        case List.find (fn (nm, _) => nm = #name c) fields of
            SOME (_, fv) =>
              let
                val omit =
                  canonical andalso
                  (case #defaultVal c of
                       SOME dv => C.equal (fv, schemaDefaultToTyped (schema, #typ c, dv))
                     | NONE => false)
              in
                if omit then []
                else [Xml.Element (mkElem (#name c, encodeNodes (depth + 1, canonical, schema, #typ c, fv)))]
              end
          | NONE =>
              if #optional c orelse isSome (#defaultVal c) then []
              else
                (case #extensionGroup c of
                     NONE => fail ("E_XER_MISSING", "missing mandatory component '" ^ #name c ^ "'")
                   | SOME g =>
                       if isGroupActive (active, g) then
                         fail ("E_XER_MISSING", "missing mandatory extension-group component '" ^ #name c ^ "'")
                       else [])) orderedComps)
    end

  fun encodeDoc (canonical, target as {schema, typeName} : C.target, v) =
    let
      val rootTy = lookupRoot target
      val rootName = stripTypeName typeName
    in
      mkDoc (mkElem (rootName, encodeNodes (0, canonical, schema, rootTy, v)))
    end

  fun toXml target v = encodeDoc (false, target, v)
  fun toCanonicalXml target v = encodeDoc (true, target, v)

  fun textContent nodes =
    let
      val buf = CharBuf.new 32
      val () = List.app (fn Xml.Text s => CharBuf.pushString (buf, s) | _ => ()) nodes
    in CharBuf.toString buf end

  fun childElems nodes =
    List.mapPartial (fn Xml.Element e => SOME e | _ => NONE) nodes

  fun requireNoChildElems (code, nodes) =
    case childElems nodes of
        [] => ()
      | _ => fail (code, "unexpected child element inside simple XER value")

  fun requireNoNonWsText (code, nodes) =
    List.app (fn Xml.Text s =>
        if Ascii.trim s = "" then ()
        else fail (code, "unexpected character data in element-only XER content")
      | _ => ()) nodes

  fun requireEmptyElem (code, e : Xml.element) =
    let
      val () = requireNoChildElems (code, #children e)
      val () = requireNoNonWsText (code, #children e)
    in () end

  fun parseIntInfText s =
    let
      val t = Ascii.trim s
      val n = size t
      val () = if n = 0 then fail ("E_XER_INT", "empty XER integer") else ()
      val (neg, startI) =
        if String.sub (t, 0) = #"-" then (true, 1)
        else if String.sub (t, 0) = #"+" then (false, 1)
        else (false, 0)
      val mag = parseUnsignedDigits ("E_XER_INT", t, startI, n - startI)
    in if neg then IntInf.~ mag else mag end

  fun decodeNodes (depth, schema, ty, nodes) : C.typed_value =
    let
      val () = checkDepth depth
    in
      case stripConstraintsAndTags (schema, ty) of
          P.TBoolean =>
            let
              val () = requireNoNonWsText ("E_XER_BOOL", nodes)
            in
              case childElems nodes of
                  [e] =>
                    let val () = requireEmptyElem ("E_XER_BOOL", e)
                    in
                      if #localName (#name e) = "true" then C.VBool true
                      else if #localName (#name e) = "false" then C.VBool false
                      else fail ("E_XER_BOOL", "expected <true/> or <false/>")
                    end
                | _ => fail ("E_XER_BOOL", "expected single boolean element")
            end
        | P.TInteger _ =>
            let val () = requireNoChildElems ("E_XER_INT", nodes)
            in C.VInt (parseIntInfText (textContent nodes)) end
        | P.TEnumerated {root, extensible, extensions} =>
            let val allEnums = root @ extensions
            in
              case childElems nodes of
                  [e] =>
                    let
                      val () = requireNoNonWsText ("E_XER_ENUM", nodes)
                      val () = requireEmptyElem ("E_XER_ENUM", e)
                      val nm = #localName (#name e)
                    in
                      case List.find (fn n => #name n = nm) allEnums of
                          SOME n => C.VEnum {name = SOME nm, value = #value n}
                        | NONE => fail ("E_XER_ENUM", "unknown XER ENUMERATED '<" ^ nm ^ "/>'")
                    end
                | [] =>
                    if not extensible then
                      fail ("E_XER_ENUM", "expected identifier element for non-extensible XER ENUMERATED")
                    else
                      let val k = parseIntInfText (textContent nodes)
                      in
                        case List.find (fn n => #value n = k) allEnums of
                            SOME n => fail ("E_XER_ENUM", "known ENUMERATED '<" ^ #name n ^ "/>' must use element form")
                          | NONE => C.VEnum {name = NONE, value = k}
                      end
                | _ => fail ("E_XER_ENUM", "expected single ENUMERATED element")
            end
        | P.TBitString _ =>
            let val () = requireNoChildElems ("E_XER_BITSTR", nodes)
            in C.VBitString (binTextToBitString (textContent nodes)) end
        | P.TOctetString =>
            let
              val () = requireNoChildElems ("E_XER_HEX", nodes)
              val raw = textContent nodes
              val buf = CharBuf.new (size raw)
              val () = CharVector.app (fn c => if Ascii.isSpace c then () else CharBuf.pushChar (buf, c)) raw
              val h = CharBuf.toString buf
            in
              case Hex.decode h of
                  SOME bv => C.VOctetString bv
                | NONE => fail ("E_XER_HEX", "invalid hex in XER OCTET STRING")
            end
        | P.TNull =>
            let
              val () = requireNoChildElems ("E_XER_NULL", nodes)
              val () = requireNoNonWsText ("E_XER_NULL", nodes)
            in C.VNull end
        | P.TOid =>
            let val () = requireNoChildElems ("E_XER_OID", nodes)
            in C.VOid (Asn1Oid.parse (Ascii.trim (textContent nodes))) end
        | P.TRelOid =>
            let val () = requireNoChildElems ("E_XER_RELOID", nodes)
            in C.VRelOid (Asn1Oid.parseRel (Ascii.trim (textContent nodes))) end
        | P.TReal =>
            (case childElems nodes of
                 [e] =>
                   let
                     val () = requireNoNonWsText ("E_XER_REAL", nodes)
                     val () = requireEmptyElem ("E_XER_REAL", e)
                   in
                     case #localName (#name e) of
                         "PLUS-INFINITY" => C.VReal Asn1.RealPosInf
                       | "MINUS-INFINITY" => C.VReal Asn1.RealNegInf
                       | "NOT-A-NUMBER" => C.VReal Asn1.RealNaN
                       | s => fail ("E_XER_REAL", "unknown special REAL '<" ^ s ^ "/>'")
                   end
               | [] =>
                   let
                     val t = Ascii.trim (textContent nodes)
                     val {neg, intDigits, fracDigits, expInfo} = parseDecimalLiteral (false, t)
                   in
                     if isAllZero intDigits andalso isAllZero fracDigits then
                       C.VReal (if neg then Asn1.RealNegZero else Asn1.RealZero)
                     else
                       let
                         val smlSign = if neg then "~" else ""
                         val smlFrac = if fracDigits = "" then "" else "." ^ fracDigits
                         val smlExp =
                           case expInfo of
                               NONE => ""
                             | SOME (eNeg, eDigits) => "e" ^ (if eNeg then "~" else "") ^ eDigits
                         val sml = smlSign ^ intDigits ^ smlFrac ^ smlExp
                       in
                         case Real.fromString sml of
                             SOME r =>
                               if Real.isFinite r andalso not (Real.== (r, 0.0)) then
                                 C.VReal (Asn1.realFromIeee r)
                               else
                                 C.VReal (Asn1.RealDecimal t)
                           | NONE => C.VReal (Asn1.RealDecimal t)
                       end
                   end
               | _ => fail ("E_XER_REAL", "expected single special REAL element or decimal text"))
        | P.TString _ =>
            let val () = requireNoChildElems ("E_XER_STR", nodes)
            in C.VString (textContent nodes) end
        | P.TTime =>
            let val () = requireNoChildElems ("E_XER_TIME", nodes)
            in C.VString (textContent nodes) end
        | P.TUtcTime =>
            let val () = requireNoChildElems ("E_XER_TIME", nodes)
            in C.VUtcTime (Asn1Time.parseUtcTime Asn1Config.ber (Ascii.trim (textContent nodes))) end
        | P.TGeneralizedTime =>
            let val () = requireNoChildElems ("E_XER_TIME", nodes)
            in C.VGeneralizedTime (Asn1Time.parseGeneralizedTime Asn1Config.ber (Ascii.trim (textContent nodes))) end
        | P.TDate =>
            let val () = requireNoChildElems ("E_XER_TIME", nodes)
            in C.VDate (Asn1Time.parseDate (Ascii.trim (textContent nodes))) end
        | P.TTimeOfDay =>
            let val () = requireNoChildElems ("E_XER_TIME", nodes)
            in C.VTimeOfDay (Asn1Time.parseTimeOfDay (Ascii.trim (textContent nodes))) end
        | P.TDateTime =>
            let val () = requireNoChildElems ("E_XER_TIME", nodes)
            in C.VDateTime (Asn1Time.parseDateTime (Ascii.trim (textContent nodes))) end
        | P.TDuration =>
            let val () = requireNoChildElems ("E_XER_TIME", nodes)
            in C.VDuration (Asn1Time.parseDuration (Ascii.trim (textContent nodes))) end
        | P.TSequence {components, extensible} =>
            C.VSequence {
              fields = decodeComposite (depth, schema, true, components, extensible, nodes),
              unknownExtensions = []
            }
        | P.TSet {components, extensible} =>
            C.VSet {
              fields = decodeComposite (depth, schema, false, components, extensible, nodes),
              unknownExtensions = []
            }
        | P.TSequenceOf {elemName, elemType} =>
            C.VSequenceOf (decodeList (depth, schema, elemName, elemType, nodes))
        | P.TSetOf {elemName, elemType} =>
            C.VSetOf (decodeList (depth, schema, elemName, elemType, nodes))
        | P.TChoice {alternatives, ...} =>
            let
              val () = requireNoNonWsText ("E_XER_CHOICE", nodes)
            in
              case childElems nodes of
                  [e] =>
                    let val nm = #localName (#name e)
                    in
                      case List.find (fn a => #name a = nm) alternatives of
                          SOME a => C.VChoice {alternative = nm, value = decodeNodes (depth + 1, schema, #typ a, #children e)}
                        | NONE => fail ("E_XER_CHOICE", "unknown XER CHOICE alternative '<" ^ nm ^ ">'")
                    end
                | _ => fail ("E_XER_CHOICE", "expected single CHOICE element")
            end
        | P.TAny _ => decodeOpen nodes
        | P.TOpenType _ => decodeOpen nodes
        | _ => fail ("E_XER_TYPE", "unsupported schema type in XER decoder")
    end

  and decodeOpen nodes =
    let
      val () = requireNoChildElems ("E_XER_OPEN", nodes)
      val raw = textContent nodes
      val buf = CharBuf.new (size raw)
      val () = CharVector.app (fn c => if Ascii.isSpace c then () else CharBuf.pushChar (buf, c)) raw
      val h = CharBuf.toString buf
    in
      case Hex.decode h of
          SOME bv => C.VOpen {resolved = NONE, raw = bv}
        | NONE => fail ("E_XER_OPEN", "invalid hex in XER open type")
    end

  and decodeList (depth, schema, elemName, elemType, nodes) =
    let
      val () = requireNoNonWsText ("E_XER_LIST", nodes)
      val elems = childElems nodes
      val checkNameOpt =
        case elemName of
            SOME en => SOME en
          | NONE =>
              (case stripConstraintsAndTags (schema, elemType) of
                   P.TAny _ => NONE
                 | P.TOpenType _ => NONE
                 | _ => SOME (elemNameForType (schema, elemType)))
    in
      List.map (fn e =>
        let
          val () =
            case checkNameOpt of
                SOME expected =>
                  if #localName (#name e) = expected then ()
                  else fail ("E_XER_ELEM", "expected element '<" ^ expected ^ ">', found '<" ^ #localName (#name e) ^ ">'")
              | NONE => ()
        in
          decodeNodes (depth + 1, schema, elemType, #children e)
        end) elems
    end

  and decodeComposite (depth, schema, isSeq, components, extensible, nodes) =
    let
      val () = requireNoNonWsText ("E_XER_COMP", nodes)
      val elems = childElems nodes
      val pairs = List.map (fn e => (#localName (#name e), e)) elems
      val () = checkNoDuplicateFields ("E_XER_DUP_ELEM", pairs)
      fun indexOfComp nm =
        let
          fun lp ([], _) = NONE
            | lp (c :: cs, i) = if #name c = nm then SOME i else lp (cs, i + 1)
        in lp (components, 0) end
      val () =
        let
          fun checkElems ([], _) = ()
            | checkElems ((nm, _) :: rest, prevIdx) =
                (case indexOfComp nm of
                     SOME idx =>
                       if isSeq andalso idx <= prevIdx then
                         fail ("E_XER_ORDER", "out-of-order XER SEQUENCE component '<" ^ nm ^ ">'")
                       else checkElems (rest, idx)
                   | NONE =>
                       if extensible then checkElems (rest, prevIdx)
                       else fail ("E_XER_UNKNOWN_ELEM", "unknown XER component '<" ^ nm ^ ">'"))
        in checkElems (pairs, ~1) end
      val active = activeExtGroups (components, List.map #1 pairs)
      fun findElem nm =
        case List.find (fn (k, _) => k = nm) pairs of
            SOME (_, e) => SOME e
          | NONE => NONE
    in
      List.foldr (fn (c, acc) =>
        case findElem (#name c) of
            SOME e => (#name c, decodeNodes (depth + 1, schema, #typ c, #children e)) :: acc
          | NONE =>
              (case #defaultVal c of
                   SOME dv => (#name c, schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                 | NONE =>
                     if #optional c then acc
                     else
                       (case #extensionGroup c of
                            NONE => fail ("E_XER_MISSING", "missing XER component '" ^ #name c ^ "'")
                          | SOME g =>
                              if isGroupActive (active, g) then
                                fail ("E_XER_MISSING", "missing mandatory XER extension-group component '" ^ #name c ^ "'")
                              else acc)))
        [] components
    end

  fun fromXml (target as {schema, typeName} : C.target) (doc : Xml.document) =
    let
      val () =
        case #doctype doc of
            SOME _ => fail ("E_XER_XML", "DOCTYPE declaration is not permitted in XER")
          | NONE => ()
      val rootTy = lookupRoot target
      val expectedRoot = stripTypeName typeName
      val actualRoot = #localName (#name (#root doc))
      val () =
        if actualRoot = expectedRoot then ()
        else fail ("E_XER_ROOT", "expected XER root element '<" ^ expectedRoot ^ ">', found '<" ^ actualRoot ^ ">'")
    in
      decodeNodes (0, schema, rootTy, #children (#root doc))
    end

  fun encode target v =
    let
      val s =
        (Xml.toString (toXml target v))
        handle XmlPos.XmlError {message, ...} => fail ("E_XER_XML", message)
    in Byte.stringToBytes s end

  fun encodeCanonical target v =
    let
      val s =
        (Xml.toString (toCanonicalXml target v))
        handle XmlPos.XmlError {message, ...} => fail ("E_XER_XML", message)
    in Byte.stringToBytes s end

  fun decode target bytes =
    let
      val doc =
        (Xml.parseBytes XmlConfig.default bytes)
        handle XmlPos.XmlError {message, ...} => fail ("E_XER_XML", message)
    in fromXml target doc end
end
