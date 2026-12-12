(* Internal ITU-T X.693 Basic & Canonical XML Encoding Rules (XER/CXER)
   bridged directly to Rune's lib/xml (Xml.document / XmlBuild). *)
structure Asn1CodecXer =
struct
  structure P = Asn1Schema
  structure T = Asn1CodecTypes

  fun fail (code, msg) = T.codecFail (Asn1Pos.Xer, code, msg)

  fun qname localName : XmlName.qname = {prefix = NONE, uri = NONE, localName = localName}

  fun mkElem (name, children) : Xml.element = {
    name = qname name, namespaces = [], attributes = [], children = children
  }

  fun mkTextElem (name, s) : Xml.element =
    mkElem (name, if s = "" then [] else [Xml.Text s])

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
      | P.TString t => Asn1SchemaResolve.stringTagName t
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
    in CharBuf.contents buf end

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
      val bits = CharBuf.contents buf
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
    case T.stripConstraints (schema, ty) of
        P.TTagged {inner, ...} => encodeNodes (canonical, schema, inner, v)
      | P.TBoolean =>
          (case v of T.VBool true => [Xml.Element (mkElem ("true", []))]
                   | T.VBool false => [Xml.Element (mkElem ("false", []))]
                   | _ => fail ("E_XER_TYPE", "expected VBool"))
      | P.TInteger _ =>
          (case v of T.VInt k => [Xml.Text (T.formatInt k)]
                   | _ => fail ("E_XER_TYPE", "expected VInt"))
      | P.TEnumerated {root, extensions, ...} =>
          (case v of
               T.VEnum {name = SOME nm, ...} => [Xml.Element (mkElem (nm, []))]
             | T.VEnum {name = NONE, value} =>
                 (case List.find (fn n => #value n = value) (root @ extensions) of
                      SOME n => [Xml.Element (mkElem (#name n, []))]
                    | NONE => [Xml.Text (T.formatInt value)])
             | _ => fail ("E_XER_TYPE", "expected VEnum"))
      | P.TBitString _ =>
          (case v of
               T.VBitString bs =>
                 let val s = bitStringToBinText bs
                 in if s = "" then [] else [Xml.Text s] end
             | _ => fail ("E_XER_TYPE", "expected VBitString"))
      | P.TOctetString =>
          (case v of
               T.VOctetString bv =>
                 let val h = Hex.encodeBytesUpper bv
                 in if h = "" then [] else [Xml.Text h] end
             | _ => fail ("E_XER_TYPE", "expected VOctetString"))
      | P.TNull => []
      | P.TOid =>
          (case v of T.VOid o' => [Xml.Text (Asn1Oid.toString o')]
                   | _ => fail ("E_XER_TYPE", "expected VOid"))
      | P.TRelOid =>
          (case v of T.VRelOid r => [Xml.Text (Asn1Oid.relToString r)]
                   | _ => fail ("E_XER_TYPE", "expected VRelOid"))
      | P.TReal =>
          (case v of
               T.VReal Asn1.RealPosInf => [Xml.Element (mkElem ("PLUS-INFINITY", []))]
             | T.VReal Asn1.RealNegInf => [Xml.Element (mkElem ("MINUS-INFINITY", []))]
             | T.VReal Asn1.RealNaN => [Xml.Element (mkElem ("NOT-A-NUMBER", []))]
             | T.VReal Asn1.RealZero => [Xml.Text "0"]
             | T.VReal Asn1.RealNegZero => [Xml.Text "-0"]
             | T.VReal (Asn1.RealDecimal s) => [Xml.Text (Ascii.trim s)]
             | T.VReal r =>
                 let val s = Real.toString (Asn1.realToIeee r)
                 in [Xml.Text (String.translate (fn #"~" => "-" | c => str c) s)] end
             | _ => fail ("E_XER_TYPE", "expected VReal"))
      | P.TString _ =>
          (case v of
               T.VString s => if s = "" then [] else [Xml.Text s]
             | T.VRawString bv => let val h = Hex.encodeBytesUpper bv in if h = "" then [] else [Xml.Text h] end
             | _ => fail ("E_XER_TYPE", "expected VString"))
      | P.TUtcTime =>
          (case v of T.VUtcTime u => [Xml.Text (if canonical then Asn1Time.formatUtcTimeDer u else Asn1Time.formatUtcTimeBer u)]
                   | _ => fail ("E_XER_TYPE", "expected VUtcTime"))
      | P.TGeneralizedTime =>
          (case v of T.VGeneralizedTime g => [Xml.Text (if canonical then Asn1Time.formatGeneralizedTimeDer g else Asn1Time.formatGeneralizedTimeBer g)]
                   | _ => fail ("E_XER_TYPE", "expected VGeneralizedTime"))
      | P.TDate => (case v of T.VDate d => [Xml.Text (Asn1Time.formatDate d)] | _ => fail ("E_XER_TYPE", "expected VDate"))
      | P.TTimeOfDay => (case v of T.VTimeOfDay t => [Xml.Text (Asn1Time.formatTimeOfDay t)] | _ => fail ("E_XER_TYPE", "expected VTimeOfDay"))
      | P.TDateTime => (case v of T.VDateTime p => [Xml.Text (Asn1Time.formatDateTime p)] | _ => fail ("E_XER_TYPE", "expected VDateTime"))
      | P.TDuration => (case v of T.VDuration d => [Xml.Text (Asn1Time.formatDuration d)] | _ => fail ("E_XER_TYPE", "expected VDuration"))
      | P.TSequence {components, ...} =>
          (case v of
               T.VSequence {fields, ...} =>
                 List.concat (List.map (fn c =>
                   case List.find (fn (nm, _) => nm = #name c) fields of
                       NONE => []
                     | SOME (_, fv) =>
                         let
                           val omit =
                             canonical andalso
                             (case #defaultVal c of
                                  SOME dv => T.equal (fv, T.schemaDefaultToTyped (schema, #typ c, dv))
                                | NONE => false)
                         in
                           if omit then []
                           else [Xml.Element (mkElem (#name c, encodeNodes (canonical, schema, #typ c, fv)))]
                         end) components)
             | _ => fail ("E_XER_TYPE", "expected VSequence"))
      | P.TSet {components, ...} =>
          (case v of
               T.VSet {fields, ...} =>
                 let
                   val orderedComps =
                     if canonical then
                       ListSort.sort (fn (a, b) =>
                         Asn1Tag.compareCanonical (T.canonicalTagOf (schema, #typ a),
                                                   T.canonicalTagOf (schema, #typ b))) components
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
                                    SOME dv => T.equal (fv, T.schemaDefaultToTyped (schema, #typ c, dv))
                                  | NONE => false)
                           in
                             if omit then []
                             else [Xml.Element (mkElem (#name c, encodeNodes (canonical, schema, #typ c, fv)))]
                           end) orderedComps)
                 end
             | _ => fail ("E_XER_TYPE", "expected VSet"))
      | P.TSequenceOf {elemName, elemType} =>
          (case v of
               T.VSequenceOf xs =>
                 let val en = getOpt (elemName, elemNameForType (schema, elemType))
                 in List.map (fn x => Xml.Element (mkElem (en, encodeNodes (canonical, schema, elemType, x)))) xs end
             | _ => fail ("E_XER_TYPE", "expected VSequenceOf"))
      | P.TSetOf {elemName, elemType} =>
          (case v of
               T.VSetOf xs =>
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
               T.VChoice {alternative, value} =>
                 (case List.find (fn a => #name a = alternative) alternatives of
                      SOME a => [Xml.Element (mkElem (alternative, encodeNodes (canonical, schema, #typ a, value)))]
                    | NONE => fail ("E_XER_CHOICE", "unknown CHOICE alternative '" ^ alternative ^ "'"))
             | _ => fail ("E_XER_TYPE", "expected VChoice"))
      | _ =>
          (case v of
               T.VOpen {raw, ...} => let val h = Hex.encodeBytesUpper raw in if h = "" then [] else [Xml.Text h] end
             | _ => [])

  fun toXml (canonical, target as {schema, typeName} : T.target, v) =
    let
      val rootTy = T.lookupRoot target
      val rootName = stripTypeName typeName
    in
      mkDoc (mkElem (rootName, encodeNodes (canonical, schema, rootTy, v)))
    end

  fun textContent nodes =
    let
      val buf = CharBuf.new 32
      val () = List.app (fn Xml.Text s => CharBuf.pushString (buf, s) | _ => ()) nodes
    in CharBuf.contents buf end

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

  fun decodeNodes (schema, ty, nodes) : T.typed_value =
    case T.stripConstraints (schema, ty) of
        P.TTagged {inner, ...} => decodeNodes (schema, inner, nodes)
      | P.TBoolean =>
          (case childElems nodes of
               [e] =>
                 if #localName (#name e) = "true" then T.VBool true
                 else if #localName (#name e) = "false" then T.VBool false
                 else fail ("E_XER_BOOL", "expected <true/> or <false/>")
             | _ => fail ("E_XER_BOOL", "expected boolean element"))
      | P.TInteger _ => T.VInt (parseIntInfText (textContent nodes))
      | P.TEnumerated {root, extensions, ...} =>
          (case childElems nodes of
               [e] =>
                 let val nm = #localName (#name e)
                 in
                   case List.find (fn n => #name n = nm) (root @ extensions) of
                       SOME n => T.VEnum {name = SOME nm, value = #value n}
                     | NONE => fail ("E_XER_ENUM", "unknown XER ENUMERATED '<" ^ nm ^ "/>'")
                 end
             | _ => T.VEnum {name = NONE, value = parseIntInfText (textContent nodes)})
      | P.TBitString _ => T.VBitString (binTextToBitString (textContent nodes))
      | P.TOctetString =>
          let
            val raw = textContent nodes
            val buf = CharBuf.new (size raw)
            val () = CharVector.app (fn c => if Ascii.isSpace c then () else CharBuf.pushChar (buf, c)) raw
            val h = CharBuf.contents buf
          in
            case Hex.decodeBytes h of
                SOME bv => T.VOctetString bv
              | NONE => fail ("E_XER_HEX", "invalid hex in XER OCTET STRING")
          end
      | P.TNull => T.VNull
      | P.TOid => T.VOid (Asn1Oid.parse (Ascii.trim (textContent nodes)))
      | P.TRelOid => T.VRelOid (Asn1Oid.parseRel (Ascii.trim (textContent nodes)))
      | P.TReal =>
          (case childElems nodes of
               [e] =>
                 (case #localName (#name e) of
                      "PLUS-INFINITY" => T.VReal Asn1.RealPosInf
                    | "MINUS-INFINITY" => T.VReal Asn1.RealNegInf
                    | "NOT-A-NUMBER" => T.VReal Asn1.RealNaN
                    | s => fail ("E_XER_REAL", "unknown special REAL '<" ^ s ^ "/>'"))
             | _ =>
                 let val t = Ascii.trim (textContent nodes)
                 in
                   if t = "0" orelse t = "+0" orelse t = "0.0" then T.VReal Asn1.RealZero
                   else if t = "-0" orelse t = "-0.0" then T.VReal Asn1.RealNegZero
                   else
                     let val sml = String.translate (fn #"-" => "~" | #"+" => "" | c => str c) t
                     in
                       case Real.fromString sml of
                           SOME r => T.VReal (Asn1.realFromIeee r)
                         | NONE => T.VReal (Asn1.RealDecimal t)
                     end
                 end)
      | P.TString _ => T.VString (textContent nodes)
      | P.TUtcTime => T.VUtcTime (Asn1Time.parseUtcTime Asn1Config.ber (Ascii.trim (textContent nodes)))
      | P.TGeneralizedTime => T.VGeneralizedTime (Asn1Time.parseGeneralizedTime Asn1Config.ber (Ascii.trim (textContent nodes)))
      | P.TDate => T.VDate (Asn1Time.parseDate (Ascii.trim (textContent nodes)))
      | P.TTimeOfDay => T.VTimeOfDay (Asn1Time.parseTimeOfDay (Ascii.trim (textContent nodes)))
      | P.TDateTime => T.VDateTime (Asn1Time.parseDateTime (Ascii.trim (textContent nodes)))
      | P.TDuration => T.VDuration (Asn1Time.parseDuration (Ascii.trim (textContent nodes)))
      | P.TSequence {components, ...} =>
          let
            val elems = childElems nodes
            val flds =
              List.foldr (fn (c, acc) =>
                case List.find (fn e => #localName (#name e) = #name c) elems of
                    SOME e => (#name c, decodeNodes (schema, #typ c, #children e)) :: acc
                  | NONE =>
                      (case #defaultVal c of
                           SOME dv => (#name c, T.schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                         | NONE =>
                             if #optional c orelse isSome (#extensionGroup c) then acc
                             else fail ("E_XER_MISSING", "missing XER SEQUENCE component '" ^ #name c ^ "'")))
                [] components
          in T.VSequence {fields = flds, unknownExtensions = []} end
      | P.TSet {components, ...} =>
          let
            val elems = childElems nodes
            val flds =
              List.foldr (fn (c, acc) =>
                case List.find (fn e => #localName (#name e) = #name c) elems of
                    SOME e => (#name c, decodeNodes (schema, #typ c, #children e)) :: acc
                  | NONE =>
                      (case #defaultVal c of
                           SOME dv => (#name c, T.schemaDefaultToTyped (schema, #typ c, dv)) :: acc
                         | NONE =>
                             if #optional c orelse isSome (#extensionGroup c) then acc
                             else fail ("E_XER_MISSING", "missing XER SET component '" ^ #name c ^ "'")))
                [] components
          in T.VSet {fields = flds, unknownExtensions = []} end
      | P.TSequenceOf {elemType, ...} =>
          T.VSequenceOf (List.map (fn e => decodeNodes (schema, elemType, #children e)) (childElems nodes))
      | P.TSetOf {elemType, ...} =>
          T.VSetOf (List.map (fn e => decodeNodes (schema, elemType, #children e)) (childElems nodes))
      | P.TChoice {alternatives, ...} =>
          (case childElems nodes of
               [e] =>
                 let val nm = #localName (#name e)
                 in
                   case List.find (fn a => #name a = nm) alternatives of
                       SOME a => T.VChoice {alternative = nm, value = decodeNodes (schema, #typ a, #children e)}
                     | NONE => fail ("E_XER_CHOICE", "unknown XER CHOICE alternative '<" ^ nm ^ ">'")
                 end
             | _ => fail ("E_XER_CHOICE", "expected single CHOICE element"))
      | _ =>
          let val h = Ascii.trim (textContent nodes)
          in
            case Hex.decodeBytes h of
                SOME bv => T.VOpen {resolved = NONE, raw = bv}
              | NONE => T.VOpen {resolved = NONE, raw = Byte.stringToBytes h}
          end

  fun fromXml (target as {schema, ...} : T.target, doc : Xml.document) =
    let val rootTy = T.lookupRoot target
    in decodeNodes (schema, rootTy, #children (#root doc)) end

  fun encodeBytes (canonical, target, v) =
    Byte.stringToBytes (Xml.toString (toXml (canonical, target, v)))

  fun decodeBytes (target, bytes) =
    let
      val doc =
        (Xml.parseBytes XmlConfig.default bytes)
        handle XmlPos.XmlError {message, ...} => fail ("E_XER_XML", message)
    in fromXml (target, doc) end
end
