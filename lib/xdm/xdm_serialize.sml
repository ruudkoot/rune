(* XSLT and XQuery Serialization 3.1 implementation across all six standard
   output methods (docs/plans/lib/xml-part2.md, M5). *)

(* Implements: XDM_SERIALIZE *)
structure XdmSerialize :> XDM_SERIALIZE =
struct
  datatype method = Xml | Xhtml | Html | Text | Json | Adaptive

  type params = {
    method : method,
    version : string,
    htmlVersion : string option,
    encoding : Encoding.scheme,
    indent : bool,
    omitXmlDecl : bool,
    standalone : bool option,
    doctype : {publicId : string option, systemId : string option} option,
    cdataElements : XmlName.qname list,
    suppressIndentation : XmlName.qname list,
    characterMap : (int * string) list,
    itemSeparator : string option,
    allowDuplicateNames : bool,
    normalizationForm : string option,
    byteOrderMark : bool,
    undeclarePrefixes : bool,
    includeContentType : bool,
    jsonNodeOutputMethod : method
  }

  exception SerializationError of {code : string, message : string}

  fun fail (code : string, msg : string) =
    raise SerializationError {code = code, message = msg}

  val default : params = {
    method = Xml,
    version = "1.0",
    htmlVersion = NONE,
    encoding = Encoding.Utf8,
    indent = false,
    omitXmlDecl = false,
    standalone = NONE,
    doctype = NONE,
    cdataElements = [],
    suppressIndentation = [],
    characterMap = [],
    itemSeparator = NONE,
    allowDuplicateNames = false,
    normalizationForm = NONE,
    byteOrderMark = false,
    undeclarePrefixes = false,
    includeContentType = true,
    jsonNodeOutputMethod = Xml
  }

  fun withMethod m (p : params) : params =
    {method = m, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withVersion v (p : params) : params =
    {method = #method p, version = v, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withHtmlVersion v (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = SOME v,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withEncoding e (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = e, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withIndent b (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = b, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withOmitXmlDecl b (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = b,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withStandalone s (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = s, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withDoctype d (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = d, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withCdataElements qs (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = qs,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withSuppressIndentation qs (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = qs, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withCharacterMap cm (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = cm,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withItemSeparator sep (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = sep, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withAllowDuplicateNames b (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = b,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withNormalizationForm nf (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = nf, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withByteOrderMark b (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = b,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withUndeclarePrefixes b (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = b, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withIncludeContentType b (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = b,
     jsonNodeOutputMethod = #jsonNodeOutputMethod p}

  fun withJsonNodeOutputMethod m (p : params) : params =
    {method = #method p, version = #version p, htmlVersion = #htmlVersion p,
     encoding = #encoding p, indent = #indent p, omitXmlDecl = #omitXmlDecl p,
     standalone = #standalone p, doctype = #doctype p, cdataElements = #cdataElements p,
     suppressIndentation = #suppressIndentation p, characterMap = #characterMap p,
     itemSeparator = #itemSeparator p, allowDuplicateNames = #allowDuplicateNames p,
     normalizationForm = #normalizationForm p, byteOrderMark = #byteOrderMark p,
     undeclarePrefixes = #undeclarePrefixes p, includeContentType = #includeContentType p,
     jsonNodeOutputMethod = m}

  (* ---- Common string, encoding, normalization and character-map helpers ---- *)

  val toLowerAscii = Ascii.toLower

  fun methodFromString (s : string) : method option =
    case Ascii.toLower (Ascii.trim s) of
      "xml" => SOME Xml
    | "xhtml" => SOME Xhtml
    | "html" => SOME Html
    | "text" => SOME Text
    | "json" => SOME Json
    | "adaptive" => SOME Adaptive
    | _ => NONE

  fun parseBoolParam (name : string, s : string) : bool =
    case Ascii.toLower (Ascii.trim s) of
      "yes" => true
    | "true" => true
    | "1" => true
    | "no" => false
    | "false" => false
    | "0" => false
    | _ => fail ("SEPM0016", "Invalid boolean serialization parameter '" ^ name ^ "': '" ^ s ^ "'")

  fun parseQNameTok (tok : string) : XmlName.qname =
    let
      val n = size tok
      fun findClose i =
        if i >= n then ~1
        else if String.sub (tok, i) = #"}" then i
        else findClose (i + 1)
    in
      if n >= 3 andalso String.sub (tok, 0) = #"Q" andalso String.sub (tok, 1) = #"{" then
        let val ci = findClose 2
        in
          if ci < 0 then {uri = NONE, localName = tok, prefix = NONE}
          else
            let
              val u = Ascii.trim (String.substring (tok, 2, ci - 2))
              val loc = String.extract (tok, ci + 1, NONE)
            in
              {uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE}
            end
        end
      else if n >= 2 andalso String.sub (tok, 0) = #"{" then
        let val ci = findClose 1
        in
          if ci < 0 then {uri = NONE, localName = tok, prefix = NONE}
          else
            let
              val u = Ascii.trim (String.substring (tok, 1, ci - 1))
              val loc = String.extract (tok, ci + 1, NONE)
            in
              {uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE}
            end
        end
      else
        {uri = NONE, localName = tok, prefix = NONE}
    end

  fun parseQNameList (s : string) : XmlName.qname list =
    List.map parseQNameTok (String.tokens Ascii.isSpace s)

  fun applyParam ((key : string, value : string), p : params) : params =
    case key of
      "method" =>
        (case methodFromString value of
           SOME m => withMethod m p
         | NONE => fail ("SEPM0016", "Unknown serialization method '" ^ value ^ "'"))
    | "version" => withVersion (Ascii.trim value) p
    | "html-version" => withHtmlVersion (Ascii.trim value) p
    | "encoding" =>
        (case Encoding.fromName (Ascii.trim value) of
           SOME enc => withEncoding enc p
         | NONE => fail ("SESU0007", "Unsupported serialization encoding '" ^ value ^ "'"))
    | "indent" => withIndent (parseBoolParam ("indent", value)) p
    | "omit-xml-declaration" => withOmitXmlDecl (parseBoolParam ("omit-xml-declaration", value)) p
    | "standalone" =>
        if Ascii.eqIgnoreCase (Ascii.trim value, "omit") then withStandalone NONE p
        else withStandalone (SOME (parseBoolParam ("standalone", value))) p
    | "doctype-public" =>
        let val sys = case #doctype p of SOME {systemId, ...} => systemId | NONE => NONE
        in withDoctype (SOME {publicId = SOME value, systemId = sys}) p end
    | "doctype-system" =>
        let val pub = case #doctype p of SOME {publicId, ...} => publicId | NONE => NONE
        in withDoctype (SOME {publicId = pub, systemId = SOME value}) p end
    | "cdata-section-elements" =>
        withCdataElements (#cdataElements p @ parseQNameList value) p
    | "suppress-indentation" =>
        withSuppressIndentation (#suppressIndentation p @ parseQNameList value) p
    | "item-separator" =>
        if value = "#absent" then withItemSeparator NONE p
        else withItemSeparator (SOME value) p
    | "allow-duplicate-names" =>
        withAllowDuplicateNames (parseBoolParam ("allow-duplicate-names", value)) p
    | "normalization-form" =>
        let val nf = Ascii.trim value
        in
          if Ascii.eqIgnoreCase (nf, "none") then withNormalizationForm NONE p
          else withNormalizationForm (SOME nf) p
        end
    | "byte-order-mark" => withByteOrderMark (parseBoolParam ("byte-order-mark", value)) p
    | "undeclare-prefixes" => withUndeclarePrefixes (parseBoolParam ("undeclare-prefixes", value)) p
    | "include-content-type" => withIncludeContentType (parseBoolParam ("include-content-type", value)) p
    | "json-node-output-method" =>
        (case methodFromString value of
           SOME m => withJsonNodeOutputMethod m p
         | NONE => fail ("SEPM0016", "Unknown json-node-output-method '" ^ value ^ "'"))
    | "media-type" => p
    | _ => p

  fun fromPairs (pairs : (string * string) list) : params =
    List.foldl applyParam default pairs

  fun hexOfInt (cp : int) : string =
    Int.fmt StringCvt.HEX cp

  fun hex4 (n : int) : string =
    StringCvt.padLeft #"0" 4 (Int.fmt StringCvt.HEX n)

  fun canEncode (scheme : Encoding.scheme, cp : int) : bool =
    case scheme of
      Encoding.Utf8 => true
    | Encoding.Utf16 => true
    | Encoding.Utf16BE => true
    | Encoding.Utf16LE => true
    | Encoding.Utf32 => true
    | Encoding.Utf32BE => true
    | Encoding.Utf32LE => true
    | Encoding.Ascii => cp <= 0x7F
    | Encoding.Iso8859_1 => cp <= 0xFF
    | Encoding.Iso8859_15 =>
        (cp <= 0xFF andalso cp <> 0xA4 andalso cp <> 0xA6 andalso cp <> 0xA8 andalso
         cp <> 0xB4 andalso cp <> 0xB8 andalso cp <> 0xBC andalso cp <> 0xBD andalso cp <> 0xBE)
        orelse cp = 0x20AC orelse cp = 0x0160 orelse cp = 0x0161 orelse cp = 0x017D
        orelse cp = 0x017E orelse cp = 0x0152 orelse cp = 0x0153 orelse cp = 0x0178
    | Encoding.Windows1252 =>
        cp <= 0x7F orelse (cp >= 0xA0 andalso cp <= 0xFF) orelse
        cp = 0x20AC orelse cp = 0x201A orelse cp = 0x0192 orelse cp = 0x201E orelse
        cp = 0x2026 orelse cp = 0x2020 orelse cp = 0x2021 orelse cp = 0x02C6 orelse
        cp = 0x2030 orelse cp = 0x0160 orelse cp = 0x2039 orelse cp = 0x0152 orelse
        cp = 0x017D orelse cp = 0x2018 orelse cp = 0x2019 orelse cp = 0x201C orelse
        cp = 0x201D orelse cp = 0x2022 orelse cp = 0x2013 orelse cp = 0x2014 orelse
        cp = 0x02DC orelse cp = 0x2122 orelse cp = 0x0161 orelse cp = 0x203A orelse
        cp = 0x0153 orelse cp = 0x017E orelse cp = 0x0178
    | Encoding.MacRoman =>
        cp <= 0x7F orelse
        ((ignore (Encoding.encodeString (Encoding.MacRoman, Utf8.encode cp)); true)
         handle Encoding.EncodingError _ => false)
    | Encoding.Cp437 =>
        cp <= 0x7F orelse
        ((ignore (Encoding.encodeString (Encoding.Cp437, Utf8.encode cp)); true)
         handle Encoding.EncodingError _ => false)
    | Encoding.ShiftJis =>
        cp <= 0x7F orelse
        ((ignore (Encoding.encodeString (Encoding.ShiftJis, Utf8.encode cp)); true)
         handle Encoding.EncodingError _ => false)
    | s =>
        cp <= 0x7F orelse
        ((ignore (Encoding.encodeString (s, Utf8.encode cp)); true)
         handle Encoding.EncodingError _ => false)

  fun applyNormForm (nfOpt : string option, s : string) : string =
    case nfOpt of
      NONE => s
    | SOME nf =>
        let val low = toLowerAscii nf
        in
          if low = "none" orelse low = "" then s
          else if low = "nfc" then Normalize.nfc s
          else if low = "nfd" then Normalize.nfd s
          else if low = "nfkc" then Normalize.nfkc s
          else if low = "nfkd" then Normalize.nfkd s
          else if low = "fully-normalized" then
            let val nfcStr = Normalize.nfc s
            in
              if size nfcStr > 0 then
                let val (cp, _) = Utf8.next (nfcStr, 0)
                in
                  if Normalize.combiningClass cp <> 0 then
                    fail ("SERE0012", "string starts with combining character under fully-normalized")
                  else nfcStr
                end
              else nfcStr
            end
          else fail ("SESU0011", "unsupported normalization-form: " ^ nf)
        end

  type char_map_tbl = string IntMap.map option

  fun buildCharMapTbl (cm : (int * string) list) : char_map_tbl =
    if null cm then NONE
    else
      SOME (List.foldl
              (fn ((k, v), acc) => IntMap.insertIfAbsent (acc, k, v))
              IntMap.empty cm)

  fun lookupCharMapTbl (tbl : char_map_tbl, cp : int) : string option =
    case tbl of
      NONE => NONE
    | SOME m => IntMap.find (m, cp)

  fun applyCharMapOnly (p : params, cmTbl : char_map_tbl, s : string) : string =
    let
      val s1 = applyNormForm (#normalizationForm p, s)
    in
      case cmTbl of
        NONE => s1
      | SOME _ =>
          let
            val n = size s1
            fun loop (i, acc) =
              if i >= n then String.concat (List.rev acc)
              else
                let val (cp, len) = Utf8.next (s1, i)
                in
                  case lookupCharMapTbl (cmTbl, cp) of
                    SOME rep => loop (i + len, rep :: acc)
                  | NONE => loop (i + len, String.substring (s1, i, len) :: acc)
                end
          in
            loop (0, [])
          end
    end

  (* ---- Sequence normalization (Serialization 3.1 section 2) ---- *)

  datatype norm_item =
      NNode of Xdm.node
    | NText of string

  fun flattenItems (seq : Xdm.seq) : Xdm.item list =
    let
      fun go ([], acc) = List.rev acc
        | go (s :: restWork, acc) =
            (case Xdm.uncons s of
               NONE => go (restWork, acc)
             | SOME (Xdm.Array a, tail) =>
                 go (Xdm.arrayToList a @ (tail :: restWork), acc)
             | SOME (it, tail) =>
                 go (tail :: restWork, it :: acc))
    in
      go ([seq], [])
    end

  fun coalesceNorm (items : norm_item list) : norm_item list =
    let
      fun loop ([], textRev, acc) =
            let val acc1 = flushText (textRev, acc)
            in List.rev acc1 end
        | loop (NText s :: rest, textRev, acc) =
            if size s = 0 then loop (rest, textRev, acc)
            else loop (rest, s :: textRev, acc)
        | loop (NNode n :: rest, textRev, acc) =
            (case Xdm.nodeKind n of
               Xdm.TextNode =>
                 let val s = Xdm.stringValue n
                 in
                   if size s = 0 then loop (rest, textRev, acc)
                   else loop (rest, s :: textRev, acc)
                 end
             | _ =>
                 let val acc1 = flushText (textRev, acc)
                 in loop (rest, [], NNode n :: acc1) end)
      and flushText ([], acc) = acc
        | flushText (parts, acc) =
            let val s = String.concat (List.rev parts)
            in if size s = 0 then acc else NText s :: acc end
    in
      loop (items, [], [])
    end

  fun normalizeSequence (p : params, seq : Xdm.seq) : norm_item list =
    let
      val flat = flattenItems seq
      fun checkItem it =
        case it of
          Xdm.Map _ => fail ("SENR0001", "cannot serialize map under this output method")
        | Xdm.Func _ => fail ("SENR0001", "cannot serialize function item under this output method")
        | Xdm.Node n =>
            (case Xdm.nodeKind n of
               Xdm.AttributeNode => fail ("SENR0001", "cannot serialize standalone attribute node")
             | Xdm.NamespaceNode => fail ("SENR0001", "cannot serialize standalone namespace node")
             | _ => ())
        | _ => ()
      val () = List.app checkItem flat
      fun expandNode n =
        case Xdm.nodeKind n of
          Xdm.DocumentNode => List.map NNode (Xdm.children n)
        | Xdm.TextNode => [NText (Xdm.stringValue n)]
        | _ => [NNode n]
    in
      case #itemSeparator p of
        NONE =>
          (* Adjacent atomics separated by single space; nodes expanded directly *)
          let
            fun step ([], prevAtomic, acc) = List.rev acc
              | step (Xdm.Atomic a :: rest, prevAtomic, acc) =
                  let
                    val s = XdmAtomic.canonicalString a
                    val acc1 = if prevAtomic then NText s :: NText " " :: acc else NText s :: acc
                  in
                    step (rest, true, acc1)
                  end
              | step (Xdm.Node n :: rest, _, acc) =
                  let val ns = expandNode n
                  in step (rest, false, List.revAppend (ns, acc)) end
              | step (_ :: rest, _, acc) = step (rest, false, acc)
          in
            coalesceNorm (step (flat, false, []))
          end
      | SOME sep =>
          let
            fun step ([], _, acc) = List.rev acc
              | step (it :: rest, isFirst, acc) =
                  let
                    val acc0 = if isFirst then acc else NText sep :: acc
                    val acc1 =
                      case it of
                        Xdm.Atomic a => NText (XdmAtomic.canonicalString a) :: acc0
                      | Xdm.Node n => List.revAppend (expandNode n, acc0)
                      | _ => acc0
                  in
                    step (rest, false, acc1)
                  end
          in
            coalesceNorm (step (flat, true, []))
          end
    end

  (* ---- XML / XHTML / HTML escaping & serialization helpers ---- *)

  val xhtmlNamespace = "http://www.w3.org/1999/xhtml"

  val htmlVoidElements = [
    "area", "base", "basefont", "br", "col", "embed", "frame", "hr",
    "img", "input", "isindex", "keygen", "link", "meta", "param",
    "source", "track", "wbr"
  ]

  val htmlRawTextElements = ["script", "style"]

  val htmlBoolAttrs = [
    "allowfullscreen", "async", "autofocus", "autoplay", "checked",
    "compact", "controls", "declare", "default", "defer", "disabled",
    "formnovalidate", "hidden", "ismap", "itemscope", "loop", "multiple",
    "muted", "nohref", "noresize", "noshade", "novalidate", "nowrap",
    "open", "readonly", "required", "reversed", "scoped", "seamless",
    "selected", "typemustmatch"
  ]

  val htmlInlineOrPre = [
    "pre", "script", "style", "textarea", "code"
  ]

  fun memberStr (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun qnameInList (q : XmlName.qname, qs : XmlName.qname list) : bool =
    List.exists (fn q2 => XmlName.equalExpanded (q, q2)) qs

  fun xmlVersionOf (p : params) : XmlName.version =
    if #version p = "1.0" then XmlName.V1_0
    else if #version p = "1.1" then XmlName.V1_1
    else fail ("SESU0013", "unsupported XML version: " ^ #version p)

  fun checkXmlChars (ver : XmlName.version, s : string) : unit =
    let
      val n = size s
      fun loop i =
        if i >= n then ()
        else
          let val (cp, len) = Utf8.next (s, i)
          in
            if XmlName.isChar (ver, cp) then loop (i + len)
            else fail ("SERE0003", "character U+" ^ hexOfInt cp ^ " is not a valid XML character")
          end
    in
      loop 0
    end

  fun escapeXmlText (p : params, cmTbl : char_map_tbl, ver : XmlName.version, isHtml : bool, s : string) : string =
    let
      val s1 = applyNormForm (#normalizationForm p, s)
      val enc = #encoding p
      val n = size s1
      fun loop (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let val (cp, len) = Utf8.next (s1, i)
          in
            case lookupCharMapTbl (cmTbl, cp) of
              SOME rep => loop (i + len, rep :: acc)
            | NONE =>
                let
                  val () =
                    if not isHtml andalso not (XmlName.isChar (ver, cp)) then
                      fail ("SERE0003", "character U+" ^ hexOfInt cp ^ " is not a valid XML character")
                    else ()
                  val chunk =
                    if cp = 0x26 then "&amp;"
                    else if cp = 0x3C then "&lt;"
                    else if cp = 0x3E then "&gt;"
                    else if cp = 0x0D then "&#xD;"
                    else if ver = XmlName.V1_1 andalso (XmlName.isRestrictedChar (ver, cp) orelse cp = 0x85 orelse cp = 0x2028) then
                      "&#x" ^ hexOfInt cp ^ ";"
                    else if not (canEncode (enc, cp)) then
                      "&#x" ^ hexOfInt cp ^ ";"
                    else String.substring (s1, i, len)
                in
                  loop (i + len, chunk :: acc)
                end
          end
    in
      loop (0, [])
    end

  fun escapeXmlAttr (p : params, cmTbl : char_map_tbl, ver : XmlName.version, isHtml : bool, s : string) : string =
    let
      val s1 = applyNormForm (#normalizationForm p, s)
      val enc = #encoding p
      val n = size s1
      fun loop (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let val (cp, len) = Utf8.next (s1, i)
          in
            case lookupCharMapTbl (cmTbl, cp) of
              SOME rep => loop (i + len, rep :: acc)
            | NONE =>
                let
                  val () =
                    if not isHtml andalso not (XmlName.isChar (ver, cp)) then
                      fail ("SERE0003", "character U+" ^ hexOfInt cp ^ " is not a valid XML character")
                    else ()
                  val chunk =
                    if cp = 0x26 then "&amp;"
                    else if cp = 0x22 then "&quot;"
                    else if not isHtml andalso cp = 0x3C then "&lt;"
                    else if not isHtml andalso cp = 0x3E then "&gt;"
                    else if not isHtml andalso cp = 0x09 then "&#x9;"
                    else if not isHtml andalso cp = 0x0A then "&#xA;"
                    else if not isHtml andalso cp = 0x0D then "&#xD;"
                    else if not isHtml andalso ver = XmlName.V1_1 andalso
                            (XmlName.isRestrictedChar (ver, cp) orelse cp = 0x85 orelse cp = 0x2028) then
                      "&#x" ^ hexOfInt cp ^ ";"
                    else if not (canEncode (enc, cp)) then
                      "&#x" ^ hexOfInt cp ^ ";"
                    else String.substring (s1, i, len)
                in
                  loop (i + len, chunk :: acc)
                end
          end
    in
      loop (0, [])
    end

  fun escapeCdata (p : params, cmTbl : char_map_tbl, ver : XmlName.version, s : string) : string =
    let
      val s1 = applyNormForm (#normalizationForm p, s)
      val enc = #encoding p
      val n = size s1
      fun finishCdata (cRev, acc) =
        case cRev of
          [] => acc
        | _ => ("]]>" :: (String.concat (List.rev cRev)) :: "<![CDATA[" :: acc)
      fun loop (i, cRev, acc) =
        if i >= n then String.concat (List.rev (finishCdata (cRev, acc)))
        else if i + 2 < n andalso String.sub (s1, i) = #"]" andalso
                String.sub (s1, i + 1) = #"]" andalso String.sub (s1, i + 2) = #">" then
          let val acc1 = finishCdata ("]]" :: cRev, acc)
          in loop (i + 3, [">"], acc1) end
        else
          let val (cp, len) = Utf8.next (s1, i)
          in
            case lookupCharMapTbl (cmTbl, cp) of
              SOME rep =>
                let val acc1 = finishCdata (cRev, acc)
                in loop (i + len, [], rep :: acc1) end
            | NONE =>
                let
                  val () =
                    if not (XmlName.isChar (ver, cp)) then
                      fail ("SERE0003", "character U+" ^ hexOfInt cp ^ " is not a valid XML character")
                    else ()
                  val mustEscape =
                    cp = 0x0D
                    orelse not (canEncode (enc, cp))
                    orelse (ver = XmlName.V1_1 andalso
                            (XmlName.isRestrictedChar (ver, cp) orelse cp = 0x85 orelse cp = 0x2028))
                in
                  if mustEscape then
                    let val acc1 = finishCdata (cRev, acc)
                    in loop (i + len, [], ("&#x" ^ hexOfInt cp ^ ";") :: acc1) end
                  else
                    loop (i + len, String.substring (s1, i, len) :: cRev, acc)
                end
          end
    in
      if size s1 = 0 then "" else loop (0, [], [])
    end

  fun checkCommentBody (body : string) : unit =
    let
      val n = size body
      fun hasDoubleDash i =
        if i + 1 >= n then false
        else if String.sub (body, i) = #"-" andalso String.sub (body, i + 1) = #"-" then true
        else hasDoubleDash (i + 1)
    in
      if hasDoubleDash 0 orelse (n > 0 andalso String.sub (body, n - 1) = #"-") then
        fail ("SERE0006", "comment contains '--' or ends with '-'")
      else ()
    end

  fun checkPi (target : string, data : string) : unit =
    if String.isSubstring "?>" data then
      fail ("SERE0006", "processing instruction data contains '?>'")
    else if size target = 0 then
      fail ("SERE0003", "empty processing instruction target")
    else ()

  fun spaces (n : int) : string =
    if n <= 0 then ""
    else String.implode (List.tabulate (n, fn _ => #" "))

  fun lookupNs (pref : string option, scope : (string option * string) list) : string option =
    case scope of
      [] => NONE
    | (p, u) :: rest => if p = pref then SOME u else lookupNs (pref, rest)

  fun ensureBound (pref : string option, uriOpt : string option, scope : (string option * string) list)
      : (string option * string) list =
    case uriOpt of
      NONE => scope
    | SOME u =>
        if size u = 0 orelse pref = SOME "xml" then scope
        else if lookupNs (pref, scope) = SOME u then scope
        else (pref, u) :: List.filter (fn (p, _) => p <> pref) scope

  fun effectiveNsForElement (n : Xdm.node) : (string option * string) list =
    let
      val sc0 = Xdm.namespaces n
      val sc1 =
        case Xdm.nodeName n of
          SOME {prefix, uri, ...} => ensureBound (prefix, uri, sc0)
        | NONE => sc0
      val sc2 =
        List.foldl
          (fn (a, sc) =>
            case Xdm.nodeName a of
              SOME {prefix = SOME p, uri, ...} => ensureBound (SOME p, uri, sc)
            | _ => sc)
          sc1 (Xdm.attributes n)
    in
      sc2
    end

  datatype markup_step =
      VisitMarkup of {
        depth : int,
        parScope : (string option * string) list,
        preserveSpace : bool,
        suppressIndent : bool,
        node : Xdm.node
      }
    | EmitEscText of string
    | EmitEscCdata of string
    | EmitRawText of string
    | EmitLit of string

  fun serializeMarkup (p : params, cmTbl : char_map_tbl, mode : method, items : norm_item list) : string =
    let
      val isHtml = (mode = Html)
      val isXhtml = (mode = Xhtml)
      val ver =
        if isHtml then XmlName.V1_0
        else xmlVersionOf p
      val () =
        if not isHtml then
          (if #omitXmlDecl p andalso isSome (#standalone p) then
             fail ("SEPM0009", "omit-xml-declaration=true conflicts with standalone")
           else ();
           if #omitXmlDecl p andalso #version p = "1.1" andalso isSome (#doctype p) then
             fail ("SEPM0009", "omit-xml-declaration=true conflicts with XML 1.1 doctype")
           else ();
           if #undeclarePrefixes p andalso #version p = "1.0" then
             fail ("SEPM0010", "undeclare-prefixes=true requires XML 1.1")
           else ())
        else ()

      val isHtml5 =
        case #htmlVersion p of
          SOME v => String.isPrefix "5" v
        | NONE =>
            if isHtml then not (String.isPrefix "4" (#version p))
            else false

      val encName = Encoding.name (#encoding p)
      val outRev = ref ([] : string list)
      fun emit s = if size s = 0 then () else outRev := s :: !outRev

      (* Find first element child for DOCTYPE name *)
      val firstElemOpt =
        List.find
          (fn NNode n => Xdm.nodeKind n = Xdm.ElementNode | _ => false)
          items
      val firstElemNameOpt =
        case firstElemOpt of
          SOME (NNode n) => Option.map XmlName.qualifiedName (Xdm.nodeName n)
        | _ => NONE

      (* XML declaration *)
      val () =
        if not isHtml andalso not (#omitXmlDecl p) then
          let
            val stStr =
              case #standalone p of
                NONE => ""
              | SOME true => " standalone=\"yes\""
              | SOME false => " standalone=\"no\""
          in
            emit ("<?xml version=\"" ^ #version p ^ "\" encoding=\"" ^ encName ^ "\"" ^ stStr ^ "?>");
            if #indent p then emit "\n" else ()
          end
        else ()

      (* DOCTYPE declaration *)
      val () =
        case (#doctype p, firstElemNameOpt) of
          (SOME {publicId = SOME pub, systemId = SOME sys}, SOME rootNm) =>
            (emit ("<!DOCTYPE " ^ rootNm ^ " PUBLIC \"" ^ pub ^ "\" \"" ^ sys ^ "\">");
             if #indent p then emit "\n" else ())
        | (SOME {publicId = NONE, systemId = SOME sys}, SOME rootNm) =>
            (emit ("<!DOCTYPE " ^ rootNm ^ " SYSTEM \"" ^ sys ^ "\">");
             if #indent p then emit "\n" else ())
        | (SOME {publicId = SOME pub, systemId = NONE}, SOME rootNm) =>
            if isHtml then
              (emit ("<!DOCTYPE " ^ rootNm ^ " PUBLIC \"" ^ pub ^ "\">");
               if #indent p then emit "\n" else ())
            else ()
        | (NONE, SOME rootNm) =>
            if isHtml5 andalso toLowerAscii rootNm = "html" then
              (emit "<!DOCTYPE html>";
               if #indent p then emit "\n" else ())
            else ()
        | _ => ()

      fun isHtmlElemName (q : XmlName.qname) : bool =
        case #uri q of
          NONE => isHtml orelse (isXhtml andalso isHtml5)
        | SOME u => u = xhtmlNamespace

      fun hasContentTypeMeta (chs : Xdm.node list) : bool =
        List.exists
          (fn ch =>
            case (Xdm.nodeKind ch, Xdm.nodeName ch) of
              (Xdm.ElementNode, SOME q) =>
                toLowerAscii (#localName q) = "meta" andalso
                List.exists
                  (fn a =>
                    case Xdm.nodeName a of
                      SOME aq =>
                        let val ln = toLowerAscii (#localName aq)
                        in
                          ln = "charset" orelse
                          (ln = "http-equiv" andalso toLowerAscii (Xdm.stringValue a) = "content-type")
                        end
                    | NONE => false)
                  (Xdm.attributes ch)
            | _ => false)
          chs

      fun runWork [] = ()
        | runWork (EmitLit s :: rest) = (emit s; runWork rest)
        | runWork (EmitEscText s :: rest) =
            (emit (escapeXmlText (p, cmTbl, ver, isHtml, s)); runWork rest)
        | runWork (EmitEscCdata s :: rest) =
            (emit (escapeCdata (p, cmTbl, ver, s)); runWork rest)
        | runWork (EmitRawText s :: rest) =
            (emit (applyCharMapOnly (p, cmTbl, s)); runWork rest)
        | runWork (VisitMarkup {depth, parScope, preserveSpace, suppressIndent, node = n} :: rest) =
            (case Xdm.nodeKind n of
               Xdm.TextNode =>
                 (emit (escapeXmlText (p, cmTbl, ver, isHtml, Xdm.stringValue n)); runWork rest)
             | Xdm.CommentNode =>
                 let val body = applyNormForm (#normalizationForm p, Xdm.stringValue n)
                 in
                   if not isHtml then (checkCommentBody body; checkXmlChars (ver, body)) else ();
                   emit ("<!--" ^ body ^ "-->");
                   runWork rest
                 end
             | Xdm.PINode =>
                 let
                   val tgt = valOf (Xdm.piTarget n)
                   val dat = applyNormForm (#normalizationForm p, Xdm.stringValue n)
                 in
                   if isHtml then
                     if size dat = 0 then emit ("<?" ^ tgt ^ ">")
                     else emit ("<?" ^ tgt ^ " " ^ dat ^ ">")
                   else
                     (checkPi (tgt, dat);
                      checkXmlChars (ver, tgt);
                      checkXmlChars (ver, dat);
                      if size dat = 0 then emit ("<?" ^ tgt ^ "?>")
                      else emit ("<?" ^ tgt ^ " " ^ dat ^ "?>"));
                   runWork rest
                 end
             | Xdm.ElementNode =>
                 let
                   val qn = valOf (Xdm.nodeName n)
                   val tagName = XmlName.qualifiedName qn
                   val locLow = toLowerAscii (#localName qn)
                   val inHtmlNs = isHtmlElemName qn
                   val isVoid = inHtmlNs andalso memberStr (locLow, htmlVoidElements)
                   val isRawText = isHtml andalso inHtmlNs andalso memberStr (locLow, htmlRawTextElements)
                   val isCdataParent = (not isHtml) andalso qnameInList (qn, #cdataElements p)

                   val attrs = Xdm.attributes n
                   val effPreserve =
                     let
                       fun findSpace [] = preserveSpace
                         | findSpace (a :: arest) =
                             case Xdm.nodeName a of
                               SOME {uri = SOME u, localName = "space", ...} =>
                                 if u = XmlName.xmlNamespace then Xdm.stringValue a = "preserve"
                                 else findSpace arest
                             | _ => findSpace arest
                     in
                       findSpace attrs
                     end
                   val effSuppress =
                     suppressIndent orelse
                     qnameInList (qn, #suppressIndentation p) orelse
                     ((isHtml orelse isXhtml) andalso inHtmlNs andalso memberStr (locLow, htmlInlineOrPre))

                   val elScope = effectiveNsForElement n
                   val childParScope =
                     if not isHtml andalso ver = XmlName.V1_1 andalso #undeclarePrefixes p then elScope
                     else
                       let
                         val keptFromParent =
                           List.filter
                             (fn (SOME pr, _) => pr <> "xml" andalso not (isSome (lookupNs (SOME pr, elScope)))
                               | (NONE, _) => false)
                             parScope
                       in
                         elScope @ keptFromParent
                       end

                   val () = emit ("<" ^ tagName)

                   val () =
                     if not isHtml orelse (isSome (#uri qn) andalso #uri qn <> SOME xhtmlNamespace) then
                       let
                         val () =
                           List.app
                             (fn (pref, uri) =>
                               if pref = SOME "xml" then ()
                               else if lookupNs (pref, parScope) = SOME uri then ()
                               else
                                 case pref of
                                   NONE => emit (" xmlns=\"" ^ escapeXmlAttr (p, cmTbl, ver, isHtml, uri) ^ "\"")
                                 | SOME pr => emit (" xmlns:" ^ pr ^ "=\"" ^ escapeXmlAttr (p, cmTbl, ver, isHtml, uri) ^ "\""))
                             elScope
                         val () =
                           case (lookupNs (NONE, parScope), lookupNs (NONE, elScope)) of
                             (SOME _, NONE) => emit " xmlns=\"\""
                           | _ => ()
                         val () =
                           if not isHtml andalso ver = XmlName.V1_1 andalso #undeclarePrefixes p then
                             List.app
                               (fn (SOME pr, _) =>
                                     if pr <> "xml" andalso not (isSome (lookupNs (SOME pr, elScope))) then
                                       emit (" xmlns:" ^ pr ^ "=\"\"")
                                     else ()
                                 | (NONE, _) => ())
                               parScope
                           else ()
                       in
                         ()
                       end
                     else ()

                   val () =
                     List.app
                       (fn a =>
                         let
                           val aq = valOf (Xdm.nodeName a)
                           val aName = XmlName.qualifiedName aq
                           val aVal = Xdm.stringValue a
                           val isBoolMin =
                             isHtml andalso inHtmlNs andalso not (isSome (#uri aq)) andalso
                             memberStr (toLowerAscii (#localName aq), htmlBoolAttrs) andalso
                             (toLowerAscii aVal = toLowerAscii (#localName aq) orelse size aVal = 0)
                         in
                           if isBoolMin then emit (" " ^ aName)
                           else emit (" " ^ aName ^ "=\"" ^ escapeXmlAttr (p, cmTbl, ver, isHtml, aVal) ^ "\"")
                         end)
                       attrs

                   val chs = Xdm.children n
                   val needMeta =
                     #includeContentType p andalso (isHtml orelse isXhtml) andalso inHtmlNs andalso
                     locLow = "head" andalso not (hasContentTypeMeta chs)
                 in
                   if null chs andalso not needMeta then
                     (if isHtml then
                        if isVoid then emit ">" else emit ("></" ^ tagName ^ ">")
                      else if isXhtml then
                        if isVoid then emit " />" else emit ("></" ^ tagName ^ ">")
                      else
                        emit "/>";
                      runWork rest)
                   else
                     let
                       val () = emit ">"
                       val hasTextChild =
                         List.exists (fn c => Xdm.nodeKind c = Xdm.TextNode) chs
                       val hasElemChild =
                         needMeta orelse List.exists (fn c => Xdm.nodeKind c = Xdm.ElementNode) chs
                       val doIndent =
                         #indent p andalso not effPreserve andalso not effSuppress andalso
                         hasElemChild andalso not hasTextChild
                       val childIndentStr = if doIndent then "\n" ^ spaces ((depth + 1) * 2) else ""
                       val steps0 = EmitLit ("</" ^ tagName ^ ">") :: rest
                       val steps1 =
                         if doIndent then EmitLit ("\n" ^ spaces (depth * 2)) :: steps0
                         else steps0
                       fun prependChild (ch, acc) =
                         let
                           val chStep =
                             case Xdm.nodeKind ch of
                               Xdm.TextNode =>
                                 let val t = Xdm.stringValue ch
                                 in
                                   if isRawText then EmitRawText t
                                   else if isCdataParent then EmitEscCdata t
                                   else EmitEscText t
                                 end
                             | _ =>
                                 VisitMarkup {
                                   depth = depth + 1,
                                   parScope = childParScope,
                                   preserveSpace = effPreserve,
                                   suppressIndent = effSuppress,
                                   node = ch
                                 }
                         in
                           if doIndent then EmitLit childIndentStr :: chStep :: acc
                           else chStep :: acc
                         end
                       val steps2 = List.foldl prependChild steps1 (List.rev chs)
                       val steps3 =
                         if needMeta then
                           let
                             val metaTag =
                               if isHtml then
                                 "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=" ^ encName ^ "\">"
                               else if isHtml5 then
                                 "<meta charset=\"" ^ encName ^ "\" />"
                               else
                                 "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=" ^ encName ^ "\" />"
                           in
                             if doIndent then EmitLit childIndentStr :: EmitLit metaTag :: steps2
                             else EmitLit metaTag :: steps2
                           end
                         else steps2
                     in
                       runWork steps3
                     end
                 end
             | _ => runWork rest)

      val initScope = [(SOME "xml", XmlName.xmlNamespace)]
      val initWork =
        List.map
          (fn NText s => EmitEscText s
            | NNode n =>
                VisitMarkup {
                  depth = 0,
                  parScope = initScope,
                  preserveSpace = false,
                  suppressIndent = false,
                  node = n
                })
          items
      val () = runWork initWork
    in
      String.concat (List.rev (!outRev))
    end

  (* ---- Text method (Serialization 3.1 section 8) ---- *)

  fun serializeText (p : params, cmTbl : char_map_tbl, items : norm_item list) : string =
    let
      val parts =
        List.map
          (fn NText s => applyCharMapOnly (p, cmTbl, s)
            | NNode n =>
                (case Xdm.nodeKind n of
                   Xdm.CommentNode => ""
                 | Xdm.PINode => ""
                 | _ => applyCharMapOnly (p, cmTbl, Xdm.stringValue n)))
          items
    in
      String.concat parts
    end

  (* ---- JSON method (Serialization 3.1 section 9) ---- *)

  fun escapeJsonString (p : params, cmTbl : char_map_tbl, s : string) : string =
    let
      val s1 = applyNormForm (#normalizationForm p, s)
      val enc = #encoding p
      val n = size s1
      val buf = CharBuf.new (n + 8)
      val () = CharBuf.pushChar (buf, #"\"")
      fun pushCodeUnit cp =
        if cp <= 0xFFFF then
          CharBuf.pushString (buf, "\\u" ^ hex4 cp)
        else
          let
            val u = cp - 0x10000
            val hi = 0xD800 + (u div 0x400)
            val lo = 0xDC00 + (u mod 0x400)
          in
            CharBuf.pushString (buf, "\\u" ^ hex4 hi ^ "\\u" ^ hex4 lo)
          end
      fun loop i =
        if i >= n then
          (CharBuf.pushChar (buf, #"\""); CharBuf.toString buf)
        else
          let val (cp, len) = Utf8.next (s1, i)
          in
            case lookupCharMapTbl (cmTbl, cp) of
              SOME rep => (CharBuf.pushString (buf, rep); loop (i + len))
            | NONE =>
                (if cp = 0x22 then CharBuf.pushString (buf, "\\\"")
                 else if cp = 0x5C then CharBuf.pushString (buf, "\\\\")
                 else if cp = 0x08 then CharBuf.pushString (buf, "\\b")
                 else if cp = 0x0C then CharBuf.pushString (buf, "\\f")
                 else if cp = 0x0A then CharBuf.pushString (buf, "\\n")
                 else if cp = 0x0D then CharBuf.pushString (buf, "\\r")
                 else if cp = 0x09 then CharBuf.pushString (buf, "\\t")
                 else if cp < 0x20 orelse (cp >= 0x7F andalso cp <= 0x9F) then
                   CharBuf.pushString (buf, "\\u" ^ hex4 cp)
                 else if not (canEncode (enc, cp)) then
                   pushCodeUnit cp
                 else
                   CharBuf.pushSubstring (buf, Substring.substring (s1, i, len));
                 loop (i + len))
          end
    in
      loop 0
    end

  datatype json_step =
      JSeq of int * Xdm.seq
    | JItem of int * Xdm.item
    | JLit of string

  fun serializeJson (p : params, cmTbl : char_map_tbl, seq : Xdm.seq) : string =
    let
      val indent = #indent p
      val nodeParams =
        withOmitXmlDecl true (withMethod (#jsonNodeOutputMethod p) p)
      val outRev = ref ([] : string list)
      fun emit s = if size s = 0 then () else outRev := s :: !outRev

      fun run [] = String.concat (List.rev (!outRev))
        | run (JLit s :: rest) = (emit s; run rest)
        | run (JSeq (depth, s) :: rest) =
            (case Xdm.uncons s of
               NONE => (emit "null"; run rest)
             | SOME (it, tail) =>
                 (case Xdm.uncons tail of
                    NONE => run (JItem (depth, it) :: rest)
                  | SOME _ => fail ("SERE0023", "cannot serialize sequence of length > 1 as JSON value")))
        | run (JItem (depth, it) :: rest) =
            (case it of
               Xdm.Func _ => fail ("SERE0021", "cannot serialize function item in JSON method")
             | Xdm.Node n =>
                 let
                   val nodeStr =
                     case #jsonNodeOutputMethod p of
                       Json => fail ("SEPM0016", "json-node-output-method cannot be json")
                     | Adaptive => serializeAdaptive (nodeParams, cmTbl, Xdm.singleton (Xdm.Node n))
                     | Text => serializeText (nodeParams, cmTbl, normalizeSequence (nodeParams, Xdm.singleton (Xdm.Node n)))
                     | m => serializeMarkup (nodeParams, cmTbl, m, normalizeSequence (nodeParams, Xdm.singleton (Xdm.Node n)))
                 in
                   emit (escapeJsonString (p, cmTbl, nodeStr));
                   run rest
                 end
             | Xdm.Atomic a =>
                 let
                   val rendered =
                     case #value a of
                       XdmAtomic.ABool true => "true"
                     | XdmAtomic.ABool false => "false"
                     | XdmAtomic.AInteger _ => XdmAtomic.canonicalString a
                     | XdmAtomic.ADecimal _ => XdmAtomic.canonicalString a
                     | XdmAtomic.AFloat f =>
                         if not (Real32.isFinite f) then
                           fail ("SERE0020", "cannot serialize NaN or INF xs:float as JSON number")
                         else XdmAtomic.canonicalString a
                     | XdmAtomic.ADouble d =>
                         if not (Real.isFinite d) then
                           fail ("SERE0020", "cannot serialize NaN or INF xs:double as JSON number")
                         else XdmAtomic.canonicalString a
                     | _ => escapeJsonString (p, cmTbl, XdmAtomic.canonicalString a)
                 in
                   emit rendered;
                   run rest
                 end
             | Xdm.Array arr =>
                 let val members = Xdm.arrayToList arr
                 in
                   if null members then (emit "[]"; run rest)
                   else
                     let
                       val pad = if indent then spaces ((depth + 1) * 2) else ""
                       val closeTok = if indent then "\n" ^ spaces (depth * 2) ^ "]" else "]"
                       val openTok = if indent then "[\n" else "["
                       val sepTok = if indent then ",\n" else ","
                       fun buildSteps ([], _, acc) = acc
                         | buildSteps (m :: ms, isLast, acc) =
                             let
                               val acc1 = if isLast then acc else JLit sepTok :: acc
                               val acc2 = JSeq (depth + 1, m) :: acc1
                               val acc3 = if indent then JLit pad :: acc2 else acc2
                             in
                               buildSteps (ms, false, acc3)
                             end
                       val nextWork = buildSteps (List.rev members, true, JLit closeTok :: rest)
                     in
                       emit openTok;
                       run nextWork
                     end
                 end
             | Xdm.Map mp =>
                 let
                   val entries = Xdm.mapEntries mp
                 in
                   if null entries then (emit "{}"; run rest)
                   else
                     let
                       (* Validate duplicate keys in O(n log n) with StringSet *)
                       fun prepEntries ([], _, accRev) = accRev
                         | prepEntries ((k, v) :: more, seen, accRev) =
                             let
                               val kStr = XdmAtomic.canonicalString k
                               val seen' =
                                 if #allowDuplicateNames p then seen
                                 else if StringSet.member (seen, kStr) then
                                   fail ("SERE0022", "duplicate JSON object key: " ^ kStr)
                                 else StringSet.add (seen, kStr)
                               val kJson = escapeJsonString (p, cmTbl, kStr)
                             in
                               prepEntries (more, seen', (kJson, v) :: accRev)
                             end
                       val preppedRev = prepEntries (entries, StringSet.empty, [])
                       val pad = if indent then spaces ((depth + 1) * 2) else ""
                       val openTok = if indent then "{\n" else "{"
                       val closeTok = if indent then "\n" ^ spaces (depth * 2) ^ "}" else "}"
                       val sepTok = if indent then ",\n" else ","
                       val colonTok = if indent then ": " else ":"
                       fun buildSteps ([], _, acc) = acc
                         | buildSteps ((kJson, v) :: more, isLast, acc) =
                             let
                               val acc1 = if isLast then acc else JLit sepTok :: acc
                               val acc2 = JLit (pad ^ kJson ^ colonTok) :: JSeq (depth + 1, v) :: acc1
                             in
                               buildSteps (more, false, acc2)
                             end
                       val nextWork = buildSteps (preppedRev, true, JLit closeTok :: rest)
                     in
                       emit openTok;
                       run nextWork
                     end
                 end)
    in
      run [JSeq (0, seq)]
    end

  (* ---- Adaptive method (Serialization 3.1 section 10) ---- *)

  and quoteAdaptiveString (s : string) : string =
    let
      val n = size s
      fun loop (i, acc) =
        if i >= n then "\"" ^ String.concat (List.rev acc) ^ "\""
        else if String.sub (s, i) = #"\"" then loop (i + 1, "\"\"" :: acc)
        else loop (i + 1, String.substring (s, i, 1) :: acc)
    in
      loop (0, [])
    end

  and formatAdaptiveDouble (r : real) : string =
    if Real.isNan r then "NaN"
    else if not (Real.isFinite r) then if Real.signBit r then "-INF" else "INF"
    else if Real.== (r, 0.0) then if Real.signBit r then "-0.0e0" else "0.0e0"
    else
      let
        val {sign, digits, exp, ...} = Real.toDecimal r
        fun digitChar d = Char.chr (Char.ord #"0" + d)
        val ds = String.implode (List.map digitChar digits)
        val len = size ds
      in
        if len = 0 then if sign then "-0.0e0" else "0.0e0"
        else
          let
            val signStr = if sign then "-" else ""
            val headStr = String.substring (ds, 0, 1)
            val tailStr = if len > 1 then "." ^ String.extract (ds, 1, NONE) else ".0"
            val sciExp = exp - 1
            val expStr = if sciExp < 0 then "-" ^ Int.toString (~sciExp) else Int.toString sciExp
          in
            signStr ^ headStr ^ tailStr ^ "e" ^ expStr
          end
      end

  and formatAdaptiveQName (q : XmlName.qname) : string =
    case #uri q of
      SOME u => "Q{" ^ u ^ "}" ^ #localName q
    | NONE => #localName q

  and serializeAdaptive (p : params, cmTbl : char_map_tbl, seq : Xdm.seq) : string =
    let
      datatype ad_step =
          AdSeqNested of Xdm.seq
        | AdItem of Xdm.item
        | AdLit of string

      val sep = Option.getOpt (#itemSeparator p, "\n")
      val xmlParams = withOmitXmlDecl true (withMethod Xml p)
      val outRev = ref ([] : string list)
      fun emit s = if size s = 0 then () else outRev := s :: !outRev

      fun joinSteps ([], _, acc) = acc
        | joinSteps (st :: revRest, sepStr, acc) =
            let
              fun go ([], a) = a
                | go (x :: xs, a) = go (xs, x :: AdLit sepStr :: a)
            in
              go (revRest, st :: acc)
            end

      fun run [] = String.concat (List.rev (!outRev))
        | run (AdLit s :: rest) = (emit s; run rest)
        | run (AdSeqNested s :: rest) =
            (case Xdm.toList s of
               [] => (emit "()"; run rest)
             | [it] => run (AdItem it :: rest)
             | xs =>
                 let
                   val revSteps = List.rev (List.map AdItem xs)
                   val inner = joinSteps (revSteps, ",", AdLit ")" :: rest)
                 in
                   emit "(";
                   run inner
                 end)
        | run (AdItem it :: rest) =
            (case it of
               Xdm.Node n =>
                 let
                   val s =
                     case Xdm.nodeKind n of
                       Xdm.AttributeNode =>
                         let
                           val nm = XmlName.qualifiedName (valOf (Xdm.nodeName n))
                           val v = Xdm.stringValue n
                         in
                           nm ^ "=" ^ quoteAdaptiveString v
                         end
                     | Xdm.NamespaceNode =>
                         let val u = Option.getOpt (Xdm.nsUri n, "")
                         in
                           case Xdm.nsPrefix n of
                             NONE => "xmlns=" ^ quoteAdaptiveString u
                           | SOME pr => "xmlns:" ^ pr ^ "=" ^ quoteAdaptiveString u
                         end
                     | _ =>
                         serializeMarkup (xmlParams, cmTbl, Xml,
                           normalizeSequence (xmlParams, Xdm.singleton (Xdm.Node n)))
                 in
                   emit s;
                   run rest
                 end
             | Xdm.Atomic a =>
                 let
                   val s =
                     case #value a of
                       XdmAtomic.AUntyped s => quoteAdaptiveString s
                     | XdmAtomic.AString s => quoteAdaptiveString s
                     | XdmAtomic.AAnyURI s => quoteAdaptiveString s
                     | XdmAtomic.ABool true => "true()"
                     | XdmAtomic.ABool false => "false()"
                     | XdmAtomic.AInteger _ => XdmAtomic.canonicalString a
                     | XdmAtomic.ADecimal _ => XdmAtomic.canonicalString a
                     | XdmAtomic.ADouble d => formatAdaptiveDouble d
                     | XdmAtomic.AFloat _ =>
                         "xs:float(" ^ quoteAdaptiveString (XdmAtomic.canonicalString a) ^ ")"
                     | XdmAtomic.AQName q => formatAdaptiveQName q
                     | _ =>
                         let val tn = XdmAtomic.builtinName (#builtin a)
                         in "xs:" ^ tn ^ "(" ^ quoteAdaptiveString (XdmAtomic.canonicalString a) ^ ")" end
                 in
                   emit s;
                   run rest
                 end
             | Xdm.Array arr =>
                 let val members = Xdm.arrayToList arr
                 in
                   if null members then (emit "[]"; run rest)
                   else
                     let
                       val revSteps = List.rev (List.map AdSeqNested members)
                       val inner = joinSteps (revSteps, ",", AdLit "]" :: rest)
                     in
                       emit "[";
                       run inner
                     end
                 end
             | Xdm.Map mp =>
                 let val entries = Xdm.mapEntries mp
                 in
                   if null entries then (emit "map{}"; run rest)
                   else
                     let
                       fun buildEntries ([], _, acc) = acc
                         | buildEntries ((k, v) :: more, isLast, acc) =
                             let
                               val acc1 = if isLast then acc else AdLit "," :: acc
                               val acc2 = AdItem (Xdm.Atomic k) :: AdLit ":" :: AdSeqNested v :: acc1
                             in
                               buildEntries (more, false, acc2)
                             end
                       val inner = buildEntries (List.rev entries, true, AdLit "}" :: rest)
                     in
                       emit "map{";
                       run inner
                     end
                 end
             | Xdm.Func f =>
                 let
                   val ar = Int.toString (Xdm.funcArity f)
                   val s =
                     case Xdm.funcName f of
                       NONE => "(anonymous-function)#" ^ ar
                     | SOME q => formatAdaptiveQName q ^ "#" ^ ar
                 in
                   emit s;
                   run rest
                 end)

      val items = Xdm.toList seq
      val initWork =
        if null items then []
        else joinSteps (List.rev (List.map AdItem items), sep, [])
    in
      run initWork
    end

  (* ---- Public entry points ---- *)

  fun validateNormForm (nfOpt : string option) : unit =
    case nfOpt of
      NONE => ()
    | SOME nf =>
        let val low = toLowerAscii nf
        in
          if low = "none" orelse low = "" orelse low = "nfc" orelse
             low = "nfd" orelse low = "nfkc" orelse low = "nfkd" orelse
             low = "fully-normalized"
          then ()
          else fail ("SESU0011", "unsupported normalization-form: " ^ nf)
        end

  fun serializeString (p : params) (seq : Xdm.seq) : string =
    let
      val () = validateNormForm (#normalizationForm p)
      val cmTbl = buildCharMapTbl (#characterMap p)
    in
      case #method p of
        Xml => serializeMarkup (p, cmTbl, Xml, normalizeSequence (p, seq))
      | Xhtml => serializeMarkup (p, cmTbl, Xhtml, normalizeSequence (p, seq))
      | Html => serializeMarkup (p, cmTbl, Html, normalizeSequence (p, seq))
      | Text => serializeText (p, cmTbl, normalizeSequence (p, seq))
      | Json => serializeJson (p, cmTbl, seq)
      | Adaptive => serializeAdaptive (p, cmTbl, seq)
    end

  fun bomPrefix (scheme : Encoding.scheme) : Word8Vector.vector =
    case scheme of
      Encoding.Utf8 => Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF]
    | Encoding.Utf16BE => Word8Vector.fromList [0wxFE, 0wxFF]
    | Encoding.Utf16LE => Word8Vector.fromList [0wxFF, 0wxFE]
    | Encoding.Utf32BE => Word8Vector.fromList [0wx00, 0wx00, 0wxFE, 0wxFF]
    | Encoding.Utf32LE => Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wx00]
    (* Encoding.Utf16 and Encoding.Utf32 already emit a big-endian BOM. *)
    | _ => Word8Vector.fromList []

  fun serializeBytes (p : params) (seq : Xdm.seq) : Word8Vector.vector =
    let
      val text = serializeString p seq
      val enc = #encoding p
      val encoded =
        Encoding.encodeString (enc, text)
        handle Encoding.EncodingError {message, ...} =>
          fail ("SERE0008", "character cannot be represented in target encoding: " ^ message)
    in
      if #byteOrderMark p then
        let val bom = bomPrefix enc
        in
          if Word8Vector.length bom = 0 then encoded
          else Word8Vector.concat [bom, encoded]
        end
      else encoded
    end

  fun serializeToStream (p : params, outs : BinIO.outstream, seq : Xdm.seq) : unit =
    BinIO.output (outs, serializeBytes p seq)
end
