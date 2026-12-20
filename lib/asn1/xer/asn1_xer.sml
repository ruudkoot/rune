(* ITU-T X.693 Basic & Canonical XML Encoding Rules (XER/CXER)
   bridged directly to Rune's lib/xml (`Xml.document`).

   Implements: ASN1_XER *)
structure Asn1Xer :> ASN1_XER =
struct
  structure P = Asn1Schema
  structure C = Asn1Codec

  fun fail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Xer, code = code, message = msg,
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

  fun bitStringToBinText bs =
    let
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

  fun encodeNodes (canonical, schema, ty, v) : Xml.node list =
    case stripConstraints (schema, ty) of
        P.TTagged {inner, ...} => encodeNodes (canonical, schema, inner, v)
      | P.TBoolean =>
          (case v of C.VBool true => [Xml.Element (mkElem ("true", []))]
                   | C.VBool false => [Xml.Element (mkElem ("false", []))]
                   | _ => fail ("E_XER_TYPE", "expected VBool"))
      | P.TInteger _ =>
          (case v of C.VInt k => [Xml.Text (formatInt k)]
                   | _ => fail ("E_XER_TYPE", "expected VInt"))
      | P.TEnumerated {root, extensions, ...} =>
          (case v of
               C.VEnum {name = SOME nm, ...} => [Xml.Element (mkElem (nm, []))]
             | C.VEnum {name = NONE, value} =>
                 (case List.find (fn n => #value n = value) (root @ extensions) of
                      SOME n => [Xml.Element (mkElem (#name n, []))]
                    | NONE => [Xml.Text (formatInt value)])
             | _ => fail ("E_XER_TYPE", "expected VEnum"))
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
      | P.TNull => []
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
                  let
                    val t1 = String.translate (fn #"~" => "-" | #"," => "." | c => str c) t0
                    val norm = if String.isPrefix "+" t1 then String.extract (t1, 1, NONE) else t1
                  in
                    [Xml.Text norm]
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
              | C.VReal r =>
                  let val x = Asn1.realToIeee r
                  in
                    if Real.isNan x then [Xml.Element (mkElem ("NOT-A-NUMBER", []))]
                    else if not (Real.isFinite x) then
                      if Real.< (x, 0.0) then [Xml.Element (mkElem ("MINUS-INFINITY", []))]
                      else [Xml.Element (mkElem ("PLUS-INFINITY", []))]
                    else if Real.== (x, 0.0) then
                      [Xml.Text (if Real.signBit x then "-0" else "0")]
                    else emitDecimal (Real.toString x)
                  end
              | _ => fail ("E_XER_TYPE", "expected VReal")
          end
      | P.TString _ =>
          (case v of
               C.VString s => if s = "" then [] else [Xml.Text s]
             | C.VRawString bv => let val h = Hex.encodeUpper bv in if h = "" then [] else [Xml.Text h] end
             | _ => fail ("E_XER_TYPE", "expected VString"))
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
                 List.concat (List.map (fn c =>
                   case List.find (fn (nm, _) => nm = #name c) fields of
                       NONE => []
                     | SOME (_, fv) =>
                         let
                           val omit =
                             canonical andalso
                             (case #defaultVal c of
                                  SOME dv => C.equal (fv, schemaDefaultToTyped (schema, #typ c, dv))
                                | NONE => false)
                         in
                           if omit then []
                           else [Xml.Element (mkElem (#name c, encodeNodes (canonical, schema, #typ c, fv)))]
                         end) components)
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
                   List.concat (List.map (fn c =>
                     case List.find (fn (nm, _) => nm = #name c) fields of
                         NONE => []
                       | SOME (_, fv) =>
                           let
                             val omit =
                               canonical andalso
                               (case #defaultVal c of
                                    SOME dv => C.equal (fv, schemaDefaultToTyped (schema, #typ c, dv))
                                  | NONE => false)
                           in
                             if omit then []
                             else [Xml.Element (mkElem (#name c, encodeNodes (canonical, schema, #typ c, fv)))]
                           end) orderedComps)
                 end
             | _ => fail ("E_XER_TYPE", "expected VSet"))
      | P.TSequenceOf {elemName, elemType} =>
          (case v of
               C.VSequenceOf xs =>
                 let val en = getOpt (elemName, elemNameForType (schema, elemType))
                 in List.map (fn x => Xml.Element (mkElem (en, encodeNodes (canonical, schema, elemType, x)))) xs end
             | _ => fail ("E_XER_TYPE", "expected VSequenceOf"))
      | P.TSetOf {elemName, elemType} =>
          (case v of
               C.VSetOf xs =>
                 let
                   val en = getOpt (elemName, elemNameForType (schema, elemType))
                   val elems = List.map (fn x => mkElem (en, encodeNodes (canonical, schema, elemType, x))) xs
                   val sorted =
                     if canonical then
                       let val pairs = List.map (fn e => (e, Xml.toString (mkDoc e))) elems
                       in List.map #1 (ListSort.sort (fn ((_, a), (_, b)) => String.compare (a, b)) pairs) end
                     else elems
                 in List.map Xml.Element sorted end
             | _ => fail ("E_XER_TYPE", "expected VSetOf"))
      | P.TChoice {alternatives, ...} =>
          (case v of
               C.VChoice {alternative, value} =>
                 (case List.find (fn a => #name a = alternative) alternatives of
                      SOME a => [Xml.Element (mkElem (alternative, encodeNodes (canonical, schema, #typ a, value)))]
                    | NONE => fail ("E_XER_CHOICE", "unknown CHOICE alternative '" ^ alternative ^ "'"))
             | _ => fail ("E_XER_TYPE", "expected VChoice"))
      | _ =>
          (case v of
               C.VOpen {raw, ...} => let val h = Hex.encodeUpper raw in if h = "" then [] else [Xml.Text h] end
             | _ => [])

  fun encodeDoc (canonical, target as {schema, typeName} : C.target, v) =
    let
      val rootTy = lookupRoot target
      val rootName = stripTypeName typeName
    in
      mkDoc (mkElem (rootName, encodeNodes (canonical, schema, rootTy, v)))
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

  fun parseIntInfText s =
    let
      val t = Ascii.trim s
      val n = size t
      val () = if n = 0 then fail ("E_XER_INT", "empty XER integer") else ()
      val (neg, startI) =
        if String.sub (t, 0) = #"-" then (true, 1)
        else if String.sub (t, 0) = #"+" then (false, 1)
        else (false, 0)
      fun lp i acc =
        if i >= n then acc
        else
          let val c = String.sub (t, i)
          in
            if Ascii.isDigit c then
              lp (i + 1) (IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (ord c - ord #"0")))
            else fail ("E_XER_INT", "invalid XER integer '" ^ t ^ "'")
          end
      val mag = lp startI (IntInf.fromInt 0)
    in if neg then IntInf.~ mag else mag end

  fun decodeNodes (schema, ty, nodes) : C.typed_value =
    case stripConstraints (schema, ty) of
        P.TTagged {inner, ...} => decodeNodes (schema, inner, nodes)
      | P.TBoolean =>
          (case childElems nodes of
               [e] =>
                 if #localName (#name e) = "true" then C.VBool true
                 else if #localName (#name e) = "false" then C.VBool false
                 else fail ("E_XER_BOOL", "expected <true/> or <false/>")
             | _ => fail ("E_XER_BOOL", "expected boolean element"))
      | P.TInteger _ => C.VInt (parseIntInfText (textContent nodes))
      | P.TEnumerated {root, extensions, ...} =>
          (case childElems nodes of
               [e] =>
                 let val nm = #localName (#name e)
                 in
                   case List.find (fn n => #name n = nm) (root @ extensions) of
                       SOME n => C.VEnum {name = SOME nm, value = #value n}
                     | NONE => fail ("E_XER_ENUM", "unknown XER ENUMERATED '<" ^ nm ^ "/>'")
                 end
             | _ => C.VEnum {name = NONE, value = parseIntInfText (textContent nodes)})
      | P.TBitString _ => C.VBitString (binTextToBitString (textContent nodes))
      | P.TOctetString =>
          let
            val raw = textContent nodes
            val buf = CharBuf.new (size raw)
            val () = CharVector.app (fn c => if Ascii.isSpace c then () else CharBuf.pushChar (buf, c)) raw
            val h = CharBuf.toString buf
          in
            case Hex.decode h of
                SOME bv => C.VOctetString bv
              | NONE => fail ("E_XER_HEX", "invalid hex in XER OCTET STRING")
          end
      | P.TNull => C.VNull
      | P.TOid => C.VOid (Asn1Oid.parse (Ascii.trim (textContent nodes)))
      | P.TRelOid => C.VRelOid (Asn1Oid.parseRel (Ascii.trim (textContent nodes)))
      | P.TReal =>
          (case childElems nodes of
               [e] =>
                 (case #localName (#name e) of
                      "PLUS-INFINITY" => C.VReal Asn1.RealPosInf
                    | "MINUS-INFINITY" => C.VReal Asn1.RealNegInf
                    | "NOT-A-NUMBER" => C.VReal Asn1.RealNaN
                    | s => fail ("E_XER_REAL", "unknown special REAL '<" ^ s ^ "/>'"))
             | _ =>
                 let val t = Ascii.trim (textContent nodes)
                 in
                   if t = "0" orelse t = "+0" orelse t = "0.0" then C.VReal Asn1.RealZero
                   else if t = "-0" orelse t = "-0.0" then C.VReal Asn1.RealNegZero
                   else
                     let val sml = String.translate (fn #"-" => "~" | #"+" => "" | c => str c) t
                     in
                       case Real.fromString sml of
                           SOME r => C.VReal (Asn1.realFromIeee r)
                         | NONE => C.VReal (Asn1.RealDecimal t)
                     end
                 end)
      | P.TString _ => C.VString (textContent nodes)
      | P.TUtcTime => C.VUtcTime (Asn1Time.parseUtcTime Asn1Config.ber (Ascii.trim (textContent nodes)))
      | P.TGeneralizedTime => C.VGeneralizedTime (Asn1Time.parseGeneralizedTime Asn1Config.ber (Ascii.trim (textContent nodes)))
      | P.TDate => C.VDate (Asn1Time.parseDate (Ascii.trim (textContent nodes)))
      | P.TTimeOfDay => C.VTimeOfDay (Asn1Time.parseTimeOfDay (Ascii.trim (textContent nodes)))
      | P.TDateTime => C.VDateTime (Asn1Time.parseDateTime (Ascii.trim (textContent nodes)))
      | P.TDuration => C.VDuration (Asn1Time.parseDuration (Ascii.trim (textContent nodes)))
      | P.TSequence {components, ...} =>
          let
            val elems = childElems nodes
            val flds =
              List.foldr (fn (c, acc) =>
                case List.find (fn e => #localName (#name e) = #name c) elems of
                    SOME e => (#name c, decodeNodes (schema, #typ c, #children e)) :: acc
                  | NONE =>
                      (case #defaultVal c of
                           SOME dv => (#name c, schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                         | NONE =>
                             if #optional c orelse isSome (#extensionGroup c) then acc
                             else fail ("E_XER_MISSING", "missing XER SEQUENCE component '" ^ #name c ^ "'")))
                [] components
          in C.VSequence {fields = flds, unknownExtensions = []} end
      | P.TSet {components, ...} =>
          let
            val elems = childElems nodes
            val flds =
              List.foldr (fn (c, acc) =>
                case List.find (fn e => #localName (#name e) = #name c) elems of
                    SOME e => (#name c, decodeNodes (schema, #typ c, #children e)) :: acc
                  | NONE =>
                      (case #defaultVal c of
                           SOME dv => (#name c, schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                         | NONE =>
                             if #optional c orelse isSome (#extensionGroup c) then acc
                             else fail ("E_XER_MISSING", "missing XER SET component '" ^ #name c ^ "'")))
                [] components
          in C.VSet {fields = flds, unknownExtensions = []} end
      | P.TSequenceOf {elemType, ...} =>
          C.VSequenceOf (List.map (fn e => decodeNodes (schema, elemType, #children e)) (childElems nodes))
      | P.TSetOf {elemType, ...} =>
          C.VSetOf (List.map (fn e => decodeNodes (schema, elemType, #children e)) (childElems nodes))
      | P.TChoice {alternatives, ...} =>
          (case childElems nodes of
               [e] =>
                 let val nm = #localName (#name e)
                 in
                   case List.find (fn a => #name a = nm) alternatives of
                       SOME a => C.VChoice {alternative = nm, value = decodeNodes (schema, #typ a, #children e)}
                     | NONE => fail ("E_XER_CHOICE", "unknown XER CHOICE alternative '<" ^ nm ^ ">'")
                 end
             | _ => fail ("E_XER_CHOICE", "expected single CHOICE element"))
      | _ =>
          let val h = Ascii.trim (textContent nodes)
          in
            case Hex.decode h of
                SOME bv => C.VOpen {resolved = NONE, raw = bv}
              | NONE => C.VOpen {resolved = NONE, raw = Byte.stringToBytes h}
          end

  fun fromXml (target as {schema, ...} : C.target) (doc : Xml.document) =
    let val rootTy = lookupRoot target
    in decodeNodes (schema, rootTy, #children (#root doc)) end

  fun encode target v = Byte.stringToBytes (Xml.toString (toXml target v))
  fun encodeCanonical target v = Byte.stringToBytes (Xml.toString (toCanonicalXml target v))

  fun decode target bytes =
    let
      val doc =
        (Xml.parseBytes XmlConfig.default bytes)
        handle XmlPos.XmlError {message, ...} => fail ("E_XER_XML", message)
    in fromXml target doc end
end
