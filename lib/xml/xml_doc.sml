(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
   editing of XML documents. *)

(* Implements: XML_DOC *)
structure XmlDoc :> XML_DOC =
struct
  type path = int list

  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  datatype leaf_kind =
      LeafText
    | LeafCData
    | LeafComment
    | LeafPI
    | LeafFresh

  type cst_attr = {
    rawName : string,
    qname : XmlName.qname,
    value : string,
    quote : char,
    valSpan : (int * int) option,
    fullSpan : (int * int) option,
    isNsDecl : bool
  }

  datatype cst_node =
      CstElem of cst_elem
    | CstLeaf of {
        span : (int * int) option,
        freshText : string option,
        kind : leaf_kind
      }

  withtype cst_elem = {
    origSpan : (int * int) option,
    headSpan : (int * int) option,
    tagPrefixSpan : (int * int) option,
    tailDelimSpan : (int * int) option,
    closeSpan : (int * int) option,
    rawTag : string,
    qname : XmlName.qname,
    attrs : cst_attr list,
    selfClosing : bool,
    openDirty : bool,
    childrenDirty : bool,
    children : cst_node list,
    freshElem : Xml.element option
  }

  type doc = {
    cfg : XmlConfig.config,
    ver : XmlName.version,
    origSource : string,
    prologSpan : int * int,
    epilogSpan : int * int,
    root : cst_elem,
    origBytes : Word8Vector.vector option,
    bom : Encoding.bom option,
    scheme : Encoding.scheme,
    rewritten : int,
    inserted : int,
    deleted : int
  }

  fun docErr (code, msg) =
    raise XmlPos.XmlError {
      category = XmlPos.Serialization,
      code = code,
      message = msg,
      span = XmlPos.emptySpan,
      context = NONE
    }

  (* ---- Small CST source scanner (runs only on already-validated XML) ---- *)

  fun wsStepAt (ver : XmlName.version, s : string, i : int, n : int) : int =
    if i >= n then 0
    else
      let val b = Char.ord (String.sub (s, i))
      in
        if b = 0x20 orelse b = 0x09 orelse b = 0x0A orelse b = 0x0D then 1
        else if ver = XmlName.V1_1 andalso b = 0xC2 andalso i + 1 < n
                andalso Char.ord (String.sub (s, i + 1)) = 0x85 then 2
        else if ver = XmlName.V1_1 andalso b = 0xE2 andalso i + 2 < n
                andalso Char.ord (String.sub (s, i + 1)) = 0x80
                andalso Char.ord (String.sub (s, i + 2)) = 0xA8 then 3
        else 0
      end

  fun skipWs (ver, s, i, n) =
    case wsStepAt (ver, s, i, n) of
      0 => i
    | step => skipWs (ver, s, i + step, n)

  fun isPrefixAt (s, i, pfx) =
    let
      val np = size pfx
      val ns = size s
      fun loop j =
        if j >= np then true
        else String.sub (s, i + j) = String.sub (pfx, j) andalso loop (j + 1)
    in
      i + np <= ns andalso loop 0
    end

  fun findSubFrom (s, i, pat) =
    let
      val ns = size s
      val np = size pat
      fun loop k =
        if k + np > ns then ns
        else if isPrefixAt (s, k, pat) then k
        else loop (k + 1)
    in
      loop i
    end

  fun scanQuoted (s, i, n, q) =
    if i >= n then n
    else if String.sub (s, i) = q then i + 1
    else scanQuoted (s, i + 1, n, q)

  fun scanName (ver, s, i, n) =
    if i >= n then i
    else
      let val c = String.sub (s, i)
      in
        if wsStepAt (ver, s, i, n) > 0 orelse c = #"=" orelse c = #">" orelse c = #"/" then i
        else scanName (ver, s, i + 1, n)
      end

  fun skipDoctype (s, i, n) =
    let
      fun skipSubset (j, depth) =
        if j >= n then n
        else if isPrefixAt (s, j, "<!--") then
          skipSubset (findSubFrom (s, j + 4, "-->") + 3, depth)
        else if isPrefixAt (s, j, "<?") then
          skipSubset (findSubFrom (s, j + 2, "?>") + 2, depth)
        else
          let val c = String.sub (s, j)
          in
            if c = #"\"" orelse c = #"'" then skipSubset (scanQuoted (s, j + 1, n, c), depth)
            else if c = #"[" then skipSubset (j + 1, depth + 1)
            else if c = #"]" then
              if depth <= 1 then j + 1
              else skipSubset (j + 1, depth - 1)
            else skipSubset (j + 1, depth)
          end
      fun outer j =
        if j >= n then n
        else
          let val c = String.sub (s, j)
          in
            if c = #"\"" orelse c = #"'" then outer (scanQuoted (s, j + 1, n, c))
            else if c = #"[" then outer (skipSubset (j + 1, 1))
            else if c = #">" then j + 1
            else outer (j + 1)
          end
    in
      outer (i + 9)
    end

  fun skipProlog (ver : XmlName.version, s : string) : int =
    let
      val n = size s
      fun loop i =
        let val i1 = skipWs (ver, s, i, n)
        in
          if i1 >= n then i1
          else if isPrefixAt (s, i1, "<!--") then
            loop (Int.min (n, findSubFrom (s, i1 + 4, "-->") + 3))
          else if isPrefixAt (s, i1, "<?") then
            loop (Int.min (n, findSubFrom (s, i1 + 2, "?>") + 2))
          else if isPrefixAt (s, i1, "<!DOCTYPE") then
            loop (skipDoctype (s, i1, n))
          else i1
        end
    in
      loop 0
    end

  fun unescapeEntity (ver : XmlName.version, raw : string) : string =
    let
      val n = size raw
      val out = ref ([] : string list)
      fun emit s = out := s :: !out
      fun slice (a, b) = if b > a then emit (String.substring (raw, a, b - a)) else ()
      fun parseCharRef body =
        if size body > 0 andalso String.sub (body, 0) = #"x" then
          let
            val hex = String.extract (body, 1, NONE)
            val cpOpt = StringCvt.scanString (Int.scan StringCvt.HEX) hex
          in
            case cpOpt of SOME cp => Utf8.encode cp | NONE => "&" ^ body ^ ";"
          end
        else
          let val cpOpt = StringCvt.scanString (Int.scan StringCvt.DEC) body
          in case cpOpt of SOME cp => Utf8.encode cp | NONE => "&" ^ body ^ ";" end
      fun loop (i, seg) =
        if i >= n then (slice (seg, n); String.concat (List.rev (!out)))
        else
          let val c = String.sub (raw, i)
          in
            if c = #"\r" then
              let
                val nextI =
                  if i + 1 < n andalso String.sub (raw, i + 1) = #"\n" then i + 2
                  else if ver = XmlName.V1_1 andalso i + 2 < n
                          andalso Char.ord (String.sub (raw, i + 1)) = 0xC2
                          andalso Char.ord (String.sub (raw, i + 2)) = 0x85 then i + 3
                  else i + 1
              in
                slice (seg, i); emit " "; loop (nextI, nextI)
              end
            else if c = #"\n" orelse c = #"\t" then
              (slice (seg, i); emit " "; loop (i + 1, i + 1))
            else if ver = XmlName.V1_1 andalso Char.ord c = 0xC2 andalso i + 1 < n
                    andalso Char.ord (String.sub (raw, i + 1)) = 0x85 then
              (slice (seg, i); emit " "; loop (i + 2, i + 2))
            else if ver = XmlName.V1_1 andalso Char.ord c = 0xE2 andalso i + 2 < n
                    andalso Char.ord (String.sub (raw, i + 1)) = 0x80
                    andalso Char.ord (String.sub (raw, i + 2)) = 0xA8 then
              (slice (seg, i); emit " "; loop (i + 3, i + 3))
            else if c = #"&" then
              let
                fun findSemi k =
                  if k >= n then n
                  else if String.sub (raw, k) = #";" then k
                  else findSemi (k + 1)
                val sc = findSemi (i + 1)
              in
                if sc >= n then loop (i + 1, seg)
                else
                  let
                    val name = String.substring (raw, i + 1, sc - (i + 1))
                    val rep =
                      case name of
                        "lt" => "<"
                      | "gt" => ">"
                      | "amp" => "&"
                      | "apos" => "'"
                      | "quot" => "\""
                      | _ =>
                          if size name > 0 andalso String.sub (name, 0) = #"#" then
                            parseCharRef (String.extract (name, 1, NONE))
                          else "&" ^ name ^ ";"
                  in
                    slice (seg, i);
                    emit rep;
                    loop (sc + 1, sc + 1)
                  end
              end
            else loop (i + 1, seg)
          end
    in
      loop (0, 0)
    end

  fun lookupNs (ns : (string option * string) list, pOpt : string option) : string option =
    let
      fun find [] = NONE
        | find ((p, u) :: rest) = if p = pOpt then SOME u else find rest
    in
      find ns
    end

  fun applyNsDecls (inherited : (string option * string) list, decls : XmlStream.ns_decl list)
      : (string option * string) list =
    let
      val dummy : Xml.element = {
        name = {uri = NONE, localName = "x", prefix = NONE},
        namespaces = decls,
        attributes = [],
        children = []
      }
    in
      Xml.inScopeNamespaces (inherited, dummy)
    end

  fun resolveElemQName (useNs : bool, inScope : (string option * string) list, rawTag : string) : XmlName.qname =
    if not useNs then {uri = NONE, localName = rawTag, prefix = NONE}
    else
      case XmlName.splitQName rawTag of
        SOME (NONE, loc) => {uri = lookupNs (inScope, NONE), localName = loc, prefix = NONE}
      | SOME (SOME "xml", loc) => {uri = SOME XmlName.xmlNamespace, localName = loc, prefix = SOME "xml"}
      | SOME (SOME p, loc) => {uri = lookupNs (inScope, SOME p), localName = loc, prefix = SOME p}
      | NONE => {uri = NONE, localName = rawTag, prefix = NONE}

  fun resolveAttrQName (useNs : bool, inherited : (string option * string) list, rawName : string)
      : bool * XmlName.qname =
    if not useNs then
      (false, {uri = NONE, localName = rawName, prefix = NONE})
    else if rawName = "xmlns" then
      (true, {uri = NONE, localName = "xmlns", prefix = NONE})
    else if isPrefixAt (rawName, 0, "xmlns:") then
      (true, {uri = NONE, localName = String.extract (rawName, 6, NONE), prefix = SOME "xmlns"})
    else
      case XmlName.splitQName rawName of
        SOME (SOME "xml", loc) =>
          (false, {uri = SOME XmlName.xmlNamespace, localName = loc, prefix = SOME "xml"})
      | SOME (SOME p, loc) =>
          (false, {uri = lookupNs (inherited, SOME p), localName = loc, prefix = SOME p})
      | _ =>
          (false, {uri = NONE, localName = rawName, prefix = NONE})

  fun scanCstElem (cfg : XmlConfig.config, ver : XmlName.version, s : string, startIdx : int,
                   xmlElemOpt : Xml.element option,
                   inheritedNs : (string option * string) list) : cst_elem * int =
    let
      val n = size s
      val useNs = XmlConfig.namespacesOf cfg
      (* startIdx points to '<' *)
      val nameStart = startIdx + 1
      val nameEnd = scanName (ver, s, nameStart, n)
      val rawTag = String.substring (s, nameStart, nameEnd - nameStart)

      (* Scan raw attribute tokens first so source-level xmlns declarations are
         known even when entity-expanded siblings shifted xmlElemOpt. *)
      fun scanRawAttrs (i, accRev, nsRev) =
        let
          val wsStart = i
          val j = skipWs (ver, s, i, n)
        in
          if j >= n orelse String.sub (s, j) = #">" orelse isPrefixAt (s, j, "/>") then
            (List.rev accRev, List.rev nsRev, j)
          else
            let
              val aNameEnd = scanName (ver, s, j, n)
              val rawAttr = String.substring (s, j, aNameEnd - j)
              val k = skipWs (ver, s, aNameEnd, n)
              val kEq = if k < n andalso String.sub (s, k) = #"=" then k + 1 else k
              val kQ = skipWs (ver, s, kEq, n)
              val quoteChar = if kQ < n then String.sub (s, kQ) else #"\""
              val vStart = if kQ < n then kQ + 1 else kQ
              val aEnd = scanQuoted (s, vStart, n, quoteChar)
              val vEnd = if aEnd > vStart then aEnd - 1 else vStart
              val rawVal = String.substring (s, vStart, vEnd - vStart)
              val unescVal = unescapeEntity (ver, rawVal)
              val nsRev' =
                if not useNs then nsRev
                else if rawAttr = "xmlns" then {prefix = NONE, uri = unescVal} :: nsRev
                else if isPrefixAt (rawAttr, 0, "xmlns:") then
                  {prefix = SOME (String.extract (rawAttr, 6, NONE)), uri = unescVal} :: nsRev
                else nsRev
            in
              scanRawAttrs (aEnd, (rawAttr, unescVal, quoteChar, (vStart, vEnd), (wsStart, aEnd)) :: accRev, nsRev')
            end
        end

      val (rawAttrList, sourceNsDecls, delimIdx) = scanRawAttrs (nameEnd, [], [])
      val nextNs =
        case xmlElemOpt of
          SOME xe => Xml.inScopeNamespaces (inheritedNs, xe)
        | NONE => applyNsDecls (inheritedNs, sourceNsDecls)
      val elemQName =
        case xmlElemOpt of
          SOME xe => #name xe
        | NONE => resolveElemQName (useNs, nextNs, rawTag)

      val attrs : cst_attr list =
        List.map
          (fn (rawAttr, unescVal, quoteChar, vSpan, fSpan) =>
            let val (isNs, aQName) = resolveAttrQName (useNs, nextNs, rawAttr)
            in
              {rawName = rawAttr, qname = aQName, value = unescVal, quote = quoteChar,
               valSpan = SOME vSpan, fullSpan = SOME fSpan, isNsDecl = isNs}
            end)
          rawAttrList

      val (selfClosing, openEnd) =
        if isPrefixAt (s, delimIdx, "/>") then (true, delimIdx + 2)
        else if delimIdx < n andalso String.sub (s, delimIdx) = #">" then (false, delimIdx + 1)
        else (false, delimIdx)

      val childXmlElems =
        case xmlElemOpt of
          SOME xe => List.mapPartial (fn Xml.Element e => SOME e | _ => NONE) (#children xe)
        | NONE => []

      fun matchChildXml (subRawTag : string, rem : Xml.element list) : Xml.element option * Xml.element list =
        case rem of
          [] => (NONE, [])
        | e :: es =>
            if XmlName.qualifiedName (#name e) = subRawTag then (SOME e, es)
            else matchChildXml (subRawTag, es)

      fun scanChildren (i, remXmlElems, accRev) =
        if selfClosing orelse i >= n then
          (List.rev accRev, NONE, openEnd)
        else if isPrefixAt (s, i, "</") then
          let
            val closeEnd =
              let val gt = findSubFrom (s, i + 2, ">")
              in if gt < n then gt + 1 else n end
          in
            (List.rev accRev, SOME (i, closeEnd), closeEnd)
          end
        else if isPrefixAt (s, i, "<!--") then
          let
            val cEnd = Int.min (n, findSubFrom (s, i + 4, "-->") + 3)
            val leaf = CstLeaf {span = SOME (i, cEnd), freshText = NONE, kind = LeafComment}
          in
            scanChildren (cEnd, remXmlElems, leaf :: accRev)
          end
        else if isPrefixAt (s, i, "<?") then
          let
            val pEnd = Int.min (n, findSubFrom (s, i + 2, "?>") + 2)
            val leaf = CstLeaf {span = SOME (i, pEnd), freshText = NONE, kind = LeafPI}
          in
            scanChildren (pEnd, remXmlElems, leaf :: accRev)
          end
        else if isPrefixAt (s, i, "<![CDATA[") then
          let
            val dEnd = Int.min (n, findSubFrom (s, i + 9, "]]>") + 3)
            val leaf = CstLeaf {span = SOME (i, dEnd), freshText = NONE, kind = LeafCData}
          in
            scanChildren (dEnd, remXmlElems, leaf :: accRev)
          end
        else if String.sub (s, i) = #"<" then
          let
            val subTagEnd = scanName (ver, s, i + 1, n)
            val subRawTag = String.substring (s, i + 1, subTagEnd - (i + 1))
            val (subXmlOpt, restXml) = matchChildXml (subRawTag, remXmlElems)
            val (subCst, subEnd) = scanCstElem (cfg, ver, s, i, subXmlOpt, nextNs)
          in
            scanChildren (subEnd, restXml, CstElem subCst :: accRev)
          end
        else
          let
            fun findLt k =
              if k >= n orelse String.sub (s, k) = #"<" then k else findLt (k + 1)
            val tEnd = findLt i
            val leaf = CstLeaf {span = SOME (i, tEnd), freshText = NONE, kind = LeafText}
          in
            scanChildren (tEnd, remXmlElems, leaf :: accRev)
          end

      val (children, closeSpanOpt, elemEnd) = scanChildren (openEnd, childXmlElems, [])
    in
      ({
         origSpan = SOME (startIdx, elemEnd),
         headSpan = SOME (startIdx, openEnd),
         tagPrefixSpan = SOME (startIdx, nameEnd),
         tailDelimSpan = SOME (delimIdx, openEnd),
         closeSpan = closeSpanOpt,
         rawTag = rawTag,
         qname = elemQName,
         attrs = attrs,
         selfClosing = selfClosing,
         openDirty = false,
         childrenDirty = false,
         children = children,
         freshElem = NONE
       }, elemEnd)
    end

  fun buildDoc (cfg : XmlConfig.config, src : string, xmlDoc : Xml.document,
                origBytes : Word8Vector.vector option, bom : Encoding.bom option, scheme : Encoding.scheme) : doc =
    let
      val ver = #version xmlDoc
      val rootStart = skipProlog (ver, src)
      val (rootCst, rootEnd) = scanCstElem (cfg, ver, src, rootStart, SOME (#root xmlDoc), [])
    in
      {
        cfg = cfg,
        ver = ver,
        origSource = src,
        prologSpan = (0, rootStart),
        epilogSpan = (rootEnd, size src),
        root = rootCst,
        origBytes = origBytes,
        bom = bom,
        scheme = scheme,
        rewritten = 0,
        inserted = 0,
        deleted = 0
      }
    end

  fun parseWith (cfg : XmlConfig.config) (s : string) : doc =
    let
      val xmlDoc = Xml.parseWith cfg s
    in
      buildDoc (cfg, s, xmlDoc, NONE, NONE, Encoding.Utf8)
    end

  fun parse s = parseWith XmlConfig.default s

  fun schemeOfBom b =
    case b of
      Encoding.BomUtf8 => Encoding.Utf8
    | Encoding.BomUtf16BE => Encoding.Utf16BE
    | Encoding.BomUtf16LE => Encoding.Utf16LE
    | Encoding.BomUtf32BE => Encoding.Utf32BE
    | Encoding.BomUtf32LE => Encoding.Utf32LE

  fun parseBytes (cfg : XmlConfig.config) (bytes : Word8Vector.vector) : doc =
    let
      val xmlDoc = Xml.parseBytes cfg bytes
      val sniffAllowed =
        case XmlConfig.encodingOf cfg of
          NONE => true
        | SOME Encoding.Utf8 => true
        | SOME Encoding.Utf16 => true
        | SOME Encoding.Utf16BE => true
        | SOME Encoding.Utf16LE => true
        | SOME Encoding.Utf32 => true
        | SOME Encoding.Utf32BE => true
        | SOME Encoding.Utf32LE => true
        | SOME _ => false
      val (bomOpt, bomLen) =
        if sniffAllowed then
          case Encoding.sniffBom (Word8VectorSlice.full bytes) of
            SOME (b, n) => (SOME b, n)
          | NONE => (NONE, 0)
        else (NONE, 0)
      val encScheme =
        case XmlConfig.encodingOf cfg of
          SOME s => s
        | NONE =>
            (case bomOpt of
               SOME b => schemeOfBom b
             | NONE =>
                 (case #encoding xmlDoc of
                    SOME nm => Option.getOpt (Encoding.fromName nm, Encoding.Utf8)
                  | NONE => Encoding.Utf8))
      val payload =
        if bomLen = 0 then bytes
        else Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, bomLen, NONE))
      val rawText =
        if encScheme = Encoding.Utf8 then Byte.bytesToString payload
        else Encoding.decodeBytes (encScheme, payload)
    in
      buildDoc (cfg, rawText, xmlDoc, SOME bytes, bomOpt, encScheme)
    end

  fun parseFile (cfg : XmlConfig.config) (path : string) : doc =
    let
      val cfg' =
        case XmlConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => XmlConfig.withSourceName (SOME path) cfg
      val bytes =
        (case #maxInputBytes (XmlConfig.limitsOf cfg') of
           SOME lim => FileIo.readBytesBounded (IntInf.fromInt lim, path)
         | NONE => FileIo.readBytes path)
        handle FileIo.FileTooLarge {path = p, limit} =>
          raise XmlPos.XmlError {
            category = XmlPos.Limit,
            code = "LIMIT-INPUT-BYTES",
            message = "XML file '" ^ p ^ "' exceeded maxInputBytes limit of " ^ IntInf.toString limit ^ " bytes",
            span = SourcePos.atByte (SOME p, limit),
            context = NONE
          }
    in
      parseBytes cfg' bytes
    end

  fun fromDocument (wcfg : Xml.write_config) (xmlDoc : Xml.document) : doc =
    parseWith XmlConfig.default (Xml.write wcfg xmlDoc)

  (* ---- Serialization & diff stats ---- *)

  fun sliceSpan (s : string, (lo, hi) : int * int) : string =
    if hi <= lo then "" else String.substring (s, lo, hi - lo)

  fun escapeText (ver : XmlName.version, s : string) : string =
    Xml.writeFragment Xml.defaultWriteConfig ver [Xml.Text s]

  fun escapeAttrVal (ver : XmlName.version, quote : char, v : string) : string =
    let
      val n = size v
      val acc = ref ([] : string list)
      fun emitSlice (a, b) = if b > a then acc := String.substring (v, a, b - a) :: !acc else ()
      fun emit s = acc := s :: !acc
      val qOrd = Char.ord quote
      val qEsc = if quote = #"\"" then "&quot;" else "&apos;"
      fun loop (i, seg) =
        if i >= n then
          if seg = 0 andalso null (!acc) then v
          else (emitSlice (seg, n); String.concat (List.rev (!acc)))
        else
          let val b = Char.ord (String.sub (v, i))
          in
            if b < 0x80 then
              if b >= 0x20 andalso b < 0x7F andalso b <> 0x3C andalso b <> 0x26 andalso b <> qOrd then
                loop (i + 1, seg)
              else if b = 0x3C then (emitSlice (seg, i); emit "&lt;"; loop (i + 1, i + 1))
              else if b = 0x26 then (emitSlice (seg, i); emit "&amp;"; loop (i + 1, i + 1))
              else if b = qOrd then (emitSlice (seg, i); emit qEsc; loop (i + 1, i + 1))
              else if b = 0x09 then (emitSlice (seg, i); emit "&#x9;"; loop (i + 1, i + 1))
              else if b = 0x0A then (emitSlice (seg, i); emit "&#xA;"; loop (i + 1, i + 1))
              else if b = 0x0D then (emitSlice (seg, i); emit "&#xD;"; loop (i + 1, i + 1))
              else if not (XmlName.isChar (ver, b)) then
                raise XmlStreamCore.serError "SER-CHAR" ("illegal XML character U+" ^ Int.fmt StringCvt.HEX b)
              else if XmlStreamCore.isXml11SpecialEscape (ver, b) then
                (emitSlice (seg, i); emit (XmlStreamCore.hexRef b); loop (i + 1, i + 1))
              else
                loop (i + 1, seg)
            else
              case Utf8.decode (v, i) of
                NONE => raise XmlStreamCore.serError "SER-UTF8" "invalid UTF-8 string in attribute"
              | SOME (cp, len) =>
                  if not (XmlName.isChar (ver, cp)) then
                    raise XmlStreamCore.serError "SER-CHAR" ("illegal XML character U+" ^ Int.fmt StringCvt.HEX cp)
                  else if XmlStreamCore.isXml11SpecialEscape (ver, cp) then
                    (emitSlice (seg, i); emit (XmlStreamCore.hexRef cp); loop (i + len, i + len))
                  else
                    loop (i + len, seg)
          end
    in
      loop (0, 0)
    end

  fun trailingBrackets (prevBr : int, s : string) : int =
    let val k = size s
    in
      if k = 0 then prevBr
      else if String.sub (s, k - 1) <> #"]" then 0
      else if k >= 2 then
        if String.sub (s, k - 2) = #"]" then 2 else 1
      else
        if prevBr >= 1 then 2 else 1
    end

  fun nextVerbatimTextPrefix (src : string, rest : cst_node list) : string =
    case rest of
      CstLeaf {span = SOME sp, freshText = NONE, kind = LeafText} :: _ =>
        let
          val (lo, hi) = sp
          val avail = Int.min (2, hi - lo)
        in
          if avail <= 0 then "" else String.substring (src, lo, avail)
        end
    | _ => ""

  fun fixFreshTextBoundary (prevBr : int, nextPfx : string, t : string) : string * int =
    let
      val n = size t
      val t1 =
        if prevBr >= 2 andalso n >= 1 andalso String.sub (t, 0) = #">" then
          "&gt;" ^ String.extract (t, 1, NONE)
        else if prevBr = 1 andalso n >= 2 andalso String.sub (t, 0) = #"]" andalso String.sub (t, 1) = #">" then
          "]&gt;" ^ String.extract (t, 2, NONE)
        else t
      val br1 = trailingBrackets (prevBr, t1)
      val needBreakTail =
        (br1 >= 2 andalso size nextPfx >= 1 andalso String.sub (nextPfx, 0) = #">")
        orelse (br1 = 1 andalso size nextPfx >= 2
                andalso String.sub (nextPfx, 0) = #"]" andalso String.sub (nextPfx, 1) = #">")
      val (t2, br2) =
        if needBreakTail andalso size t1 >= 1 andalso String.sub (t1, size t1 - 1) = #"]" then
          (String.substring (t1, 0, size t1 - 1) ^ "&#x5D;", 0)
        else (t1, br1)
    in
      (t2, br2)
    end

  fun renderElem (ver : XmlName.version, src : string, e : cst_elem, emitVerbatim : string -> unit, emitFresh : string -> unit) : unit =
    case (#openDirty e, #childrenDirty e, #origSpan e) of
      (false, false, SOME sp) => emitVerbatim (sliceSpan (src, sp))
    | _ =>
        let
          val () =
            case #freshElem e of
              SOME xe =>
                emitFresh (Xml.writeFragment Xml.defaultWriteConfig ver [Xml.Element xe])
            | NONE =>
                let
                  val forceOpen = #selfClosing e andalso not (null (#children e))
                  val () =
                    if not (#openDirty e) andalso not forceOpen andalso isSome (#headSpan e) then
                      emitVerbatim (sliceSpan (src, valOf (#headSpan e)))
                    else
                      let
                        val () =
                          case #tagPrefixSpan e of
                            SOME sp => emitVerbatim (sliceSpan (src, sp))
                          | NONE => emitFresh ("<" ^ #rawTag e)
                        fun emitAttr (a : cst_attr) =
                          case (#fullSpan a, #valSpan a) of
                            (SOME fsp, SOME _) => emitVerbatim (sliceSpan (src, fsp))
                          | _ =>
                              let
                                val q = String.str (#quote a)
                              in
                                emitFresh (" " ^ #rawName a ^ "=" ^ q ^ escapeAttrVal (ver, #quote a, #value a) ^ q)
                              end
                        val () = List.app emitAttr (#attrs e)
                      in
                        if forceOpen then
                          emitFresh ">"
                        else if #selfClosing e then
                          (case #tailDelimSpan e of
                             SOME sp => emitVerbatim (sliceSpan (src, sp))
                           | NONE => emitFresh "/>")
                        else
                          (case #tailDelimSpan e of
                             SOME sp => emitVerbatim (sliceSpan (src, sp))
                           | NONE => emitFresh ">")
                      end
                  fun emitChildren ([], _) = ()
                    | emitChildren (ch :: rest, prevBr) =
                        (case ch of
                           CstElem sub =>
                             (renderElem (ver, src, sub, emitVerbatim, emitFresh);
                              emitChildren (rest, 0))
                         | CstLeaf {span = SOME sp, freshText = NONE, kind} =>
                             let
                               val txt = sliceSpan (src, sp)
                               val k = size txt
                               val nextBr =
                                 if kind = LeafText then
                                   if prevBr >= 2 andalso k >= 1 andalso String.sub (txt, 0) = #">" then
                                     (emitFresh "&gt;";
                                      if k > 1 then emitVerbatim (String.extract (txt, 1, NONE)) else ();
                                      trailingBrackets (0, String.extract (txt, 1, NONE)))
                                   else if prevBr = 1 andalso k >= 2
                                           andalso String.sub (txt, 0) = #"]" andalso String.sub (txt, 1) = #">" then
                                     (emitVerbatim "]";
                                      emitFresh "&gt;";
                                      if k > 2 then emitVerbatim (String.extract (txt, 2, NONE)) else ();
                                      trailingBrackets (0, String.extract (txt, 2, NONE)))
                                   else (emitVerbatim txt; trailingBrackets (prevBr, txt))
                                 else (emitVerbatim txt; 0)
                             in
                               emitChildren (rest, nextBr)
                             end
                         | CstLeaf {freshText = SOME t, kind, ...} =>
                             if kind = LeafText then
                               let
                                 val nextPfx = nextVerbatimTextPrefix (src, rest)
                                 val (safeT, nextBr) = fixFreshTextBoundary (prevBr, nextPfx, t)
                               in
                                 emitFresh safeT;
                                 emitChildren (rest, nextBr)
                               end
                             else
                               (emitFresh t; emitChildren (rest, 0))
                         | CstLeaf {span = NONE, freshText = NONE, ...} =>
                             emitChildren (rest, prevBr))
                  val () = emitChildren (#children e, 0)
                in
                  if not (#selfClosing e) then
                    case #closeSpan e of
                      SOME sp => emitVerbatim (sliceSpan (src, sp))
                    | NONE => emitFresh ("</" ^ #rawTag e ^ ">")
                  else if forceOpen then
                    emitFresh ("</" ^ #rawTag e ^ ">")
                  else ()
                end
        in () end

  fun renderWithStats (d : doc) : string * int * int =
    let
      val partsRev = ref ([] : string list)
      val total = ref 0
      val preserved = ref 0
      fun emitVerbatim s =
        let val k = size s
        in if k > 0 then (partsRev := s :: !partsRev; total := !total + k; preserved := !preserved + k) else () end
      fun emitFresh s =
        let val k = size s
        in if k > 0 then (partsRev := s :: !partsRev; total := !total + k) else () end
      val () = emitVerbatim (sliceSpan (#origSource d, #prologSpan d))
      val () = renderElem (#ver d, #origSource d, #root d, emitVerbatim, emitFresh)
      val () = emitVerbatim (sliceSpan (#origSource d, #epilogSpan d))
    in
      (String.concat (List.rev (!partsRev)), !total, !preserved)
    end

  fun toString (d : doc) : string =
    #1 (renderWithStats d)

  fun toBytes (d : doc) : Word8Vector.vector =
    case (#rewritten d = 0 andalso #inserted d = 0 andalso #deleted d = 0, #origBytes d) of
      (true, SOME bv) => bv
    | _ =>
        let
          val text = toString d
          val enc = #scheme d
          val body =
            if enc = Encoding.Utf8 then Byte.stringToBytes text
            else
              let
                val encChunk =
                  case enc of
                    Encoding.Utf16 => Encoding.Utf16BE
                  | Encoding.Utf32 => Encoding.Utf32BE
                  | s => s
              in
                Encoding.encodeString (encChunk, text)
              end
        in
          case #bom d of
            NONE => body
          | SOME b => Word8Vector.concat [Encoding.bomBytes b, body]
        end

  fun diffStats (d : doc) : diff_stats =
    let
      val (_, total, preserved) = renderWithStats d
    in
      {
        totalBytes = total,
        preservedBytes = preserved,
        rewrittenNodes = #rewritten d,
        insertedNodes = #inserted d,
        deletedNodes = #deleted d
      }
    end

  fun toDocument (d : doc) : Xml.document =
    Xml.parseWith (#cfg d) (toString d)

  (* ---- Queries & CST materialization ---- *)

  fun sameQName (a : XmlName.qname, b : XmlName.qname) : bool =
    #uri a = #uri b andalso #localName a = #localName b

  fun rawQNameStr (q : XmlName.qname) : string =
    XmlName.qualifiedName q

  fun cstOfXmlNode (ver : XmlName.version, node : Xml.node) : cst_node =
    case node of
      Xml.Element xe =>
        CstElem {
          origSpan = NONE,
          headSpan = NONE,
          tagPrefixSpan = NONE,
          tailDelimSpan = NONE,
          closeSpan = NONE,
          rawTag = rawQNameStr (#name xe),
          qname = #name xe,
          attrs = [],
          selfClosing = null (#children xe),
          openDirty = true,
          childrenDirty = true,
          children = [],
          freshElem = SOME xe
        }
    | Xml.Text _ =>
        CstLeaf {
          span = NONE,
          freshText = SOME (Xml.writeFragment Xml.defaultWriteConfig ver [node]),
          kind = LeafText
        }
    | Xml.Comment _ =>
        CstLeaf {
          span = NONE,
          freshText = SOME (Xml.writeFragment Xml.defaultWriteConfig ver [node]),
          kind = LeafComment
        }
    | Xml.PI _ =>
        CstLeaf {
          span = NONE,
          freshText = SOME (Xml.writeFragment Xml.defaultWriteConfig ver [node]),
          kind = LeafPI
        }
    | Xml.UnexpandedEntity _ =>
        CstLeaf {
          span = NONE,
          freshText = SOME (Xml.writeFragment Xml.defaultWriteConfig ver [node]),
          kind = LeafFresh
        }

  fun materializeElem (ver : XmlName.version, e : cst_elem) : cst_elem =
    case #freshElem e of
      NONE => e
    | SOME xe =>
        let
          val nsAttrs =
            List.map
              (fn {prefix, uri} =>
                let
                  val rawN = case prefix of NONE => "xmlns" | SOME p => "xmlns:" ^ p
                  val q : XmlName.qname =
                    case prefix of
                      NONE => {uri = NONE, localName = "xmlns", prefix = NONE}
                    | SOME p => {uri = NONE, localName = p, prefix = SOME "xmlns"}
                in
                  {rawName = rawN, qname = q, value = uri, quote = #"\"",
                   valSpan = NONE, fullSpan = NONE, isNsDecl = true}
                end)
              (#namespaces xe)
          val regAttrs =
            List.map
              (fn {name, value, ...} =>
                {rawName = rawQNameStr name, qname = name, value = value, quote = #"\"",
                 valSpan = NONE, fullSpan = NONE, isNsDecl = false})
              (#attributes xe)
        in
          {
            origSpan = NONE,
            headSpan = NONE,
            tagPrefixSpan = NONE,
            tailDelimSpan = NONE,
            closeSpan = NONE,
            rawTag = rawQNameStr (#name xe),
            qname = #name xe,
            attrs = nsAttrs @ regAttrs,
            selfClosing = null (#children xe),
            openDirty = true,
            childrenDirty = true,
            children = List.map (fn ch => cstOfXmlNode (ver, ch)) (#children xe),
            freshElem = NONE
          }
        end

  fun elemHasId (e : cst_elem, target : string) : bool =
    List.exists
      (fn a =>
        not (#isNsDecl a)
        andalso
        let
          val isXmlId =
            #rawName a = "xml:id"
            orelse (#uri (#qname a) = SOME XmlName.xmlNamespace andalso #localName (#qname a) = "id")
          val isPlainId = #localName (#qname a) = "id" andalso #uri (#qname a) = NONE
        in
          if isXmlId then XmlDtdParse.collapseSpaces (#value a) = target
          else isPlainId andalso #value a = target
        end)
      (#attrs e)

  fun findById (d : doc, id : string) : path option =
    let
      val ver = #ver d
      fun search (e0 : cst_elem, revPath : int list) : path option =
        let val e = materializeElem (ver, e0)
        in
          if elemHasId (e, id) then SOME (List.rev revPath)
          else
            let
              fun loop ([], _) = NONE
                | loop (CstElem sub :: rest, idx) =
                    (case search (sub, idx :: revPath) of
                       SOME p => SOME p
                     | NONE => loop (rest, idx + 1))
                | loop (_ :: rest, idx) = loop (rest, idx)
            in
              loop (#children e, 0)
            end
        end
    in
      search (#root d, [])
    end

  fun findElements (d : doc, {uri, localName} : {uri : string option, localName : string}) : path list =
    let
      val ver = #ver d
      val accRev = ref ([] : path list)
      fun walk (e0 : cst_elem, revPath : int list) =
        let
          val e = materializeElem (ver, e0)
          val q = #qname e
          val () =
            if #uri q = uri andalso #localName q = localName then
              accRev := List.rev revPath :: !accRev
            else ()
          fun loop ([], _) = ()
            | loop (CstElem sub :: rest, idx) =
                (walk (sub, idx :: revPath); loop (rest, idx + 1))
            | loop (_ :: rest, idx) = loop (rest, idx)
        in
          loop (#children e, 0)
        end
    in
      walk (#root d, []);
      List.rev (!accRev)
    end

  (* ---- Surgical minimal-diff updates along element path ---- *)

  fun mapAtElem (ver : XmlName.version, e : cst_elem, p : path, f : cst_elem -> cst_elem) : cst_elem =
    case p of
      [] => f e
    | targetIdx :: rest =>
        let
          val e0 = materializeElem (ver, e)
          fun go ([], _) = docErr ("DOC-PATH", "element path index out of range")
            | go (CstElem sub :: tail, idx) =
                if idx = targetIdx then
                  CstElem (mapAtElem (ver, sub, rest, f)) :: tail
                else
                  CstElem sub :: go (tail, idx + 1)
            | go (leaf :: tail, idx) =
                leaf :: go (tail, idx)
          val children' = go (#children e0, 0)
        in
          {
            origSpan = NONE,
            headSpan = #headSpan e0,
            tagPrefixSpan = #tagPrefixSpan e0,
            tailDelimSpan = #tailDelimSpan e0,
            closeSpan = #closeSpan e0,
            rawTag = #rawTag e0,
            qname = #qname e0,
            attrs = #attrs e0,
            selfClosing = #selfClosing e0,
            openDirty = #openDirty e0,
            childrenDirty = true,
            children = children',
            freshElem = NONE
          }
        end

  fun updateParentOf (ver : XmlName.version, e : cst_elem, p : path,
                      f : cst_node list * int -> cst_node list) : cst_elem =
    case p of
      [] => docErr ("DOC-ROOT", "cannot perform sibling operation on root element")
    | [targetIdx] =>
        let
          val e0 = materializeElem (ver, e)
          fun findNth ([], _) = docErr ("DOC-PATH", "element path index out of range")
            | findNth (CstElem _ :: rest, elemIdx) =
                if elemIdx = targetIdx then 0
                else 1 + findNth (rest, elemIdx + 1)
            | findNth (_ :: rest, elemIdx) = 1 + findNth (rest, elemIdx)
          val posInChildren = findNth (#children e0, 0)
          val children' = f (#children e0, posInChildren)
        in
          {
            origSpan = NONE,
            headSpan = #headSpan e0,
            tagPrefixSpan = #tagPrefixSpan e0,
            tailDelimSpan = #tailDelimSpan e0,
            closeSpan = #closeSpan e0,
            rawTag = #rawTag e0,
            qname = #qname e0,
            attrs = #attrs e0,
            selfClosing = #selfClosing e0,
            openDirty = #openDirty e0,
            childrenDirty = true,
            children = children',
            freshElem = NONE
          }
        end
    | idx :: rest =>
        mapAtElem (ver, e, [idx], fn sub => updateParentOf (ver, sub, rest, f))

  fun withEdit (d : doc, root' : cst_elem, dr : int, di : int, dd : int) : doc =
    {
      cfg = #cfg d,
      ver = #ver d,
      origSource = #origSource d,
      prologSpan = #prologSpan d,
      epilogSpan = #epilogSpan d,
      root = root',
      origBytes = NONE,
      bom = #bom d,
      scheme = #scheme d,
      rewritten = #rewritten d + dr,
      inserted = #inserted d + di,
      deleted = #deleted d + dd
    }

  fun setAttr (d : doc, p : path, q : XmlName.qname, v : string) : doc =
    let
      val rawAttrName = XmlStreamCore.validateQName q
      val () =
        if rawAttrName = "xmlns" orelse isPrefixAt (rawAttrName, 0, "xmlns:") orelse #prefix q = SOME "xmlns" then
          docErr ("DOC-ATTR-XMLNS", "cannot set namespace declaration '" ^ rawAttrName ^ "' via setAttr")
        else ()
      val () = XmlStreamCore.validateTextChars (#ver d, v)
      val rewrittenDelta = ref 0
      val insertedDelta = ref 0
      val root' =
        mapAtElem (#ver d, #root d, p, fn e0 =>
          let
            val e = materializeElem (#ver d, e0)
            val found = ref false
            fun upd (a : cst_attr) : cst_attr =
              if not (#isNsDecl a) andalso sameQName (#qname a, q) then
                (found := true;
                 rewrittenDelta := 1;
                 {rawName = #rawName a, qname = #qname a, value = v, quote = #quote a,
                  valSpan = #valSpan a, fullSpan = NONE, isNsDecl = false})
              else a
            val attrs1 = List.map upd (#attrs e)
            val attrs2 =
              if !found then attrs1
              else
                let
                  val () =
                    if List.exists (fn a => #rawName a = rawAttrName) attrs1 then
                      docErr ("DOC-DUP-ATTR", "duplicate attribute name '" ^ rawAttrName ^ "'")
                    else ()
                in
                  insertedDelta := 1;
                  attrs1 @ [{rawName = rawAttrName, qname = q, value = v, quote = #"\"",
                             valSpan = NONE, fullSpan = NONE, isNsDecl = false}]
                end
          in
            {
              origSpan = NONE,
              headSpan = NONE,
              tagPrefixSpan = #tagPrefixSpan e,
              tailDelimSpan = #tailDelimSpan e,
              closeSpan = #closeSpan e,
              rawTag = #rawTag e,
              qname = #qname e,
              attrs = attrs2,
              selfClosing = #selfClosing e,
              openDirty = true,
              childrenDirty = #childrenDirty e,
              children = #children e,
              freshElem = NONE
            }
          end)
    in
      withEdit (d, root', !rewrittenDelta, !insertedDelta, 0)
    end

  fun removeAttr (d : doc, p : path, q : XmlName.qname) : doc =
    let
      val deletedDelta = ref 0
      val root' =
        mapAtElem (#ver d, #root d, p, fn e0 =>
          let
            val e = materializeElem (#ver d, e0)
            val attrs' =
              List.filter
                (fn a =>
                  if not (#isNsDecl a) andalso sameQName (#qname a, q) then
                    (deletedDelta := !deletedDelta + 1; false)
                  else true)
                (#attrs e)
          in
            if !deletedDelta = 0 then e0
            else
              {
                origSpan = NONE,
                headSpan = NONE,
                tagPrefixSpan = #tagPrefixSpan e,
                tailDelimSpan = #tailDelimSpan e,
                closeSpan = #closeSpan e,
                rawTag = #rawTag e,
                qname = #qname e,
                attrs = attrs',
                selfClosing = #selfClosing e,
                openDirty = true,
                childrenDirty = #childrenDirty e,
                children = #children e,
                freshElem = NONE
              }
          end)
    in
      if !deletedDelta = 0 then d
      else withEdit (d, root', 0, 0, !deletedDelta)
    end

  fun setText (d : doc, p : path, text : string) : doc =
    let
      val root' =
        mapAtElem (#ver d, #root d, p, fn e0 =>
          let
            val e = materializeElem (#ver d, e0)
            val escaped = escapeText (#ver d, text)
            val children' =
              if size escaped = 0 then []
              else [CstLeaf {span = NONE, freshText = SOME escaped, kind = LeafText}]
          in
            {
              origSpan = NONE,
              headSpan = #headSpan e,
              tagPrefixSpan = #tagPrefixSpan e,
              tailDelimSpan = #tailDelimSpan e,
              closeSpan = #closeSpan e,
              rawTag = #rawTag e,
              qname = #qname e,
              attrs = #attrs e,
              selfClosing = #selfClosing e,
              openDirty = #openDirty e,
              childrenDirty = true,
              children = children',
              freshElem = NONE
            }
          end)
    in
      withEdit (d, root', 1, 0, 0)
    end

  fun appendChild (d : doc, p : path, node : Xml.node) : doc =
    let
      val child = cstOfXmlNode (#ver d, node)
      val root' =
        mapAtElem (#ver d, #root d, p, fn e0 =>
          let val e = materializeElem (#ver d, e0)
          in
            {
              origSpan = NONE,
              headSpan = #headSpan e,
              tagPrefixSpan = #tagPrefixSpan e,
              tailDelimSpan = #tailDelimSpan e,
              closeSpan = #closeSpan e,
              rawTag = #rawTag e,
              qname = #qname e,
              attrs = #attrs e,
              selfClosing = #selfClosing e,
              openDirty = #openDirty e,
              childrenDirty = true,
              children = #children e @ [child],
              freshElem = NONE
            }
          end)
    in
      withEdit (d, root', 0, 1, 0)
    end

  fun prependChild (d : doc, p : path, node : Xml.node) : doc =
    let
      val child = cstOfXmlNode (#ver d, node)
      val root' =
        mapAtElem (#ver d, #root d, p, fn e0 =>
          let val e = materializeElem (#ver d, e0)
          in
            {
              origSpan = NONE,
              headSpan = #headSpan e,
              tagPrefixSpan = #tagPrefixSpan e,
              tailDelimSpan = #tailDelimSpan e,
              closeSpan = #closeSpan e,
              rawTag = #rawTag e,
              qname = #qname e,
              attrs = #attrs e,
              selfClosing = #selfClosing e,
              openDirty = #openDirty e,
              childrenDirty = true,
              children = child :: #children e,
              freshElem = NONE
            }
          end)
    in
      withEdit (d, root', 0, 1, 0)
    end

  fun listSplitAt (xs : 'a list, idx : int) : 'a list * 'a * 'a list =
    let
      fun loop (k, leftRev, rest) =
        case rest of
          [] => docErr ("DOC-PATH", "element path index out of range")
        | x :: xs =>
            if k = 0 then (List.rev leftRev, x, xs)
            else loop (k - 1, x :: leftRev, xs)
    in
      loop (idx, [], xs)
    end

  fun insertBefore (d : doc, p : path, node : Xml.node) : doc =
    let
      val insertedNode = cstOfXmlNode (#ver d, node)
      val root' =
        updateParentOf (#ver d, #root d, p, fn (children, idx) =>
          let val (l, target, r) = listSplitAt (children, idx)
          in l @ [insertedNode, target] @ r end)
    in
      withEdit (d, root', 0, 1, 0)
    end

  fun insertAfter (d : doc, p : path, node : Xml.node) : doc =
    let
      val insertedNode = cstOfXmlNode (#ver d, node)
      val root' =
        updateParentOf (#ver d, #root d, p, fn (children, idx) =>
          let val (l, target, r) = listSplitAt (children, idx)
          in l @ [target, insertedNode] @ r end)
    in
      withEdit (d, root', 0, 1, 0)
    end

  fun replaceNode (d : doc, p : path, node : Xml.node) : doc =
    case p of
      [] =>
        (case node of
           Xml.Element _ =>
             let
               val newCst =
                 case cstOfXmlNode (#ver d, node) of
                   CstElem e => e
                 | CstLeaf _ => docErr ("DOC-INTERNAL", "expected element")
             in
               withEdit (d, newCst, 1, 0, 0)
             end
         | _ => docErr ("DOC-ROOT", "root node can only be replaced by an Element"))
    | _ =>
        let
          val rep = cstOfXmlNode (#ver d, node)
          val root' =
            updateParentOf (#ver d, #root d, p, fn (children, idx) =>
              let val (l, _, r) = listSplitAt (children, idx)
              in l @ [rep] @ r end)
        in
          withEdit (d, root', 1, 0, 0)
        end

  fun deleteNode (d : doc, p : path) : doc =
    let
      val root' =
        updateParentOf (#ver d, #root d, p, fn (children, idx) =>
          let val (l, _, r) = listSplitAt (children, idx)
          in l @ r end)
    in
      withEdit (d, root', 0, 0, 1)
    end

  (* ---- Atomic file persistence ---- *)

  fun writeFile (path : string) (d : doc) : unit =
    FileIo.writeBytesAtomic (path, toBytes d)

  fun updateFile (cfg : XmlConfig.config) (path : string) (f : doc -> doc) : diff_stats =
    let
      val d0 = parseFile cfg path
      val d1 = f d0
      val st = diffStats d1
    in
      if #rewritten d1 > 0 orelse #inserted d1 > 0 orelse #deleted d1 > 0 then
        writeFile path d1
      else ();
      st
    end
end
