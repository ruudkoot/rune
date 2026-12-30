(* Unified ISO/IEC 29500-1 (Strict), ISO/IEC 29500-4 (Transitional), and
   Office 2010-365 namespace, relationship, and ST_Xstring registry
   (docs/plans/lib/ooxml.md, M4).

   Implements: OOXML_NS *)
structure OoxmlNs :> OOXML_NS =
struct
  datatype conformance = Transitional | Strict

  datatype ns_family =
      NsWml | NsSml | NsPml | NsDml | NsDmlChart | NsDmlDiagram | NsDmlPic
    | NsDmlWp | NsDmlXdr | NsDmlLocked | NsMath | NsRel | NsPkgRel | NsMce
    | NsExtProps | NsCustomProps | NsVt | NsVml | NsOffice | NsVmlWord | NsVmlExcel
    | NsW14 | NsW15 | NsW16Se | NsW16Cid
    | NsX14 | NsX15 | NsXr | NsXltc | NsXlda
    | NsP14 | NsP15 | NsP159
    | NsA14 | NsA16 | NsAsvg | NsChartEx

  datatype rel_kind =
      RelOfficeDocument | RelCoreProperties | RelExtendedProperties | RelCustomProperties
    | RelThumbnail | RelStyles | RelNumbering | RelSettings | RelWebSettings | RelFontTable
    | RelFootnotes | RelEndnotes | RelComments | RelCommentsExtended | RelHeader | RelFooter
    | RelHyperlink | RelImage | RelChart | RelChartEx | RelTheme
    | RelWorksheet | RelChartsheet | RelSharedStrings | RelCalcChain | RelTable
    | RelPivotTable | RelPivotCacheDef | RelPivotCacheRecs | RelDrawing | RelVmlDrawing
    | RelExternalLink | RelThreadedComments | RelPersons | RelMetadata
    | RelSlide | RelSlideLayout | RelSlideMaster | RelNotesSlide | RelNotesMaster
    | RelHandoutMaster | RelPresProps | RelViewProps | RelTableStyles | RelCommentAuthors
    | RelVbaProject | RelCustomXml | RelPackage | RelOleObject | RelAudio | RelVideo
    | RelDigitalSignatureOrigin | RelDigitalSignature

  fun nsEntry (fam : ns_family) : string * string * string option =
    case fam of
      NsWml         => ("w",     "http://schemas.openxmlformats.org/wordprocessingml/2006/main",           SOME "http://purl.oclc.org/ooxml/wordprocessingml/main")
    | NsSml         => ("sml",   "http://schemas.openxmlformats.org/spreadsheetml/2006/main",              SOME "http://purl.oclc.org/ooxml/spreadsheetml/main")
    | NsPml         => ("p",     "http://schemas.openxmlformats.org/presentationml/2006/main",             SOME "http://purl.oclc.org/ooxml/presentationml/main")
    | NsDml         => ("a",     "http://schemas.openxmlformats.org/drawingml/2006/main",                  SOME "http://purl.oclc.org/ooxml/drawingml/main")
    | NsDmlChart    => ("c",     "http://schemas.openxmlformats.org/drawingml/2006/chart",                 SOME "http://purl.oclc.org/ooxml/drawingml/chart")
    | NsDmlDiagram  => ("dgm",   "http://schemas.openxmlformats.org/drawingml/2006/diagram",               SOME "http://purl.oclc.org/ooxml/drawingml/diagram")
    | NsDmlPic      => ("pic",   "http://schemas.openxmlformats.org/drawingml/2006/picture",               SOME "http://purl.oclc.org/ooxml/drawingml/picture")
    | NsDmlWp       => ("wp",    "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing", SOME "http://purl.oclc.org/ooxml/drawingml/wordprocessingDrawing")
    | NsDmlXdr      => ("xdr",   "http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing",    SOME "http://purl.oclc.org/ooxml/drawingml/spreadsheetDrawing")
    | NsDmlLocked   => ("lc",    "http://schemas.openxmlformats.org/drawingml/2006/lockedCanvas",          SOME "http://purl.oclc.org/ooxml/drawingml/lockedCanvas")
    | NsMath        => ("m",     "http://schemas.openxmlformats.org/officeDocument/2006/math",             SOME "http://purl.oclc.org/ooxml/officeDocument/math")
    | NsRel         => ("r",     "http://schemas.openxmlformats.org/officeDocument/2006/relationships",    SOME "http://purl.oclc.org/ooxml/officeDocument/relationships")
    | NsPkgRel      => ("pr",    "http://schemas.openxmlformats.org/package/2006/relationships",           NONE)
    | NsMce         => ("mc",    "http://schemas.openxmlformats.org/markup-compatibility/2006",            NONE)
    | NsExtProps    => ("ep",    "http://schemas.openxmlformats.org/officeDocument/2006/extended-properties", SOME "http://purl.oclc.org/ooxml/officeDocument/extendedProperties")
    | NsCustomProps => ("cp",    "http://schemas.openxmlformats.org/officeDocument/2006/custom-properties",   SOME "http://purl.oclc.org/ooxml/officeDocument/customProperties")
    | NsVt          => ("vt",    "http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes",   SOME "http://purl.oclc.org/ooxml/officeDocument/docPropsVTypes")
    | NsVml         => ("v",     "urn:schemas-microsoft-com:vml",                                          NONE)
    | NsOffice      => ("o",     "urn:schemas-microsoft-com:office:office",                                NONE)
    | NsVmlWord     => ("w10",   "urn:schemas-microsoft-com:office:word",                                  NONE)
    | NsVmlExcel    => ("x",     "urn:schemas-microsoft-com:office:excel",                                 NONE)
    | NsW14         => ("w14",   "http://schemas.microsoft.com/office/word/2010/wordml",                   NONE)
    | NsW15         => ("w15",   "http://schemas.microsoft.com/office/word/2012/wordml",                   NONE)
    | NsW16Se       => ("w16se", "http://schemas.microsoft.com/office/word/2015/wordml/symex",             NONE)
    | NsW16Cid      => ("w16cid","http://schemas.microsoft.com/office/word/2016/wordml/cid",               NONE)
    | NsX14         => ("x14",   "http://schemas.microsoft.com/office/spreadsheetml/2009/9/main",          NONE)
    | NsX15         => ("x15",   "http://schemas.microsoft.com/office/spreadsheetml/2010/11/main",         NONE)
    | NsXr          => ("xr",    "http://schemas.microsoft.com/office/spreadsheetml/2014/revision",        NONE)
    | NsXltc        => ("xltc",  "http://schemas.microsoft.com/office/spreadsheetml/2018/threadedcomments",NONE)
    | NsXlda        => ("xlda",  "http://schemas.microsoft.com/office/spreadsheetml/2017/dynamicarray",    NONE)
    | NsP14         => ("p14",   "http://schemas.microsoft.com/office/powerpoint/2010/main",               NONE)
    | NsP15         => ("p15",   "http://schemas.microsoft.com/office/powerpoint/2012/main",               NONE)
    | NsP159        => ("p159",  "http://schemas.microsoft.com/office/powerpoint/2015/09/main",            NONE)
    | NsA14         => ("a14",   "http://schemas.microsoft.com/office/drawing/2010/main",                  NONE)
    | NsA16         => ("a16",   "http://schemas.microsoft.com/office/drawing/2014/main",                  NONE)
    | NsAsvg        => ("asvg",  "http://schemas.microsoft.com/office/drawing/2016/SVG/main",              NONE)
    | NsChartEx     => ("cx",    "http://schemas.microsoft.com/office/drawing/2014/chartex",               NONE)

  val allNsFamilies : ns_family list = [
    NsWml, NsSml, NsPml, NsDml, NsDmlChart, NsDmlDiagram, NsDmlPic,
    NsDmlWp, NsDmlXdr, NsDmlLocked, NsMath, NsRel, NsPkgRel, NsMce,
    NsExtProps, NsCustomProps, NsVt, NsVml, NsOffice, NsVmlWord, NsVmlExcel,
    NsW14, NsW15, NsW16Se, NsW16Cid,
    NsX14, NsX15, NsXr, NsXltc, NsXlda,
    NsP14, NsP15, NsP159,
    NsA14, NsA16, NsAsvg, NsChartEx
  ]

  val nsClassifyMap : (ns_family * conformance option) StringMap.map =
    List.foldl
      (fn (fam, m) =>
        let val (_, trans, strictOpt) = nsEntry fam
        in
          case strictOpt of
            SOME su =>
              StringMap.insert (StringMap.insert (m, trans, (fam, SOME Transitional)), su, (fam, SOME Strict))
          | NONE => StringMap.insert (m, trans, (fam, NONE))
        end)
      StringMap.empty allNsFamilies

  fun nsUri (conf : conformance, fam : ns_family) : string =
    let val (_, trans, strictOpt) = nsEntry fam
    in
      case (conf, strictOpt) of
        (Strict, SOME su) => su
      | _ => trans
    end

  fun nsPrefix (fam : ns_family) : string =
    let val (p, _, _) = nsEntry fam in p end

  fun classifyNs (uri : string) = StringMap.find (nsClassifyMap, uri)

  fun isFamily (fam : ns_family) (qn : XmlName.qname) : bool =
    case #uri qn of
      NONE => false
    | SOME u => (case classifyNs u of SOME (f, _) => f = fam | NONE => false)

  fun isElem (fam : ns_family, loc : string) (el : Xml.element) : bool =
    #localName (#name el) = loc andalso isFamily fam (#name el)

  val relBaseT = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/"
  val relBaseS = "http://purl.oclc.org/ooxml/officeDocument/relationships/"
  val relPkgBase = "http://schemas.openxmlformats.org/package/2006/relationships/"

  fun relEntry (kind : rel_kind) : string * string option =
    case kind of
      RelOfficeDocument         => (relBaseT ^ "officeDocument",           SOME (relBaseS ^ "officeDocument"))
    | RelCoreProperties         => (relPkgBase ^ "metadata/core-properties", NONE)
    | RelExtendedProperties     => (relBaseT ^ "extended-properties",      SOME (relBaseS ^ "extendedProperties"))
    | RelCustomProperties       => (relBaseT ^ "custom-properties",        SOME (relBaseS ^ "customProperties"))
    | RelThumbnail              => (relPkgBase ^ "metadata/thumbnail",     NONE)
    | RelStyles                 => (relBaseT ^ "styles",                   SOME (relBaseS ^ "styles"))
    | RelNumbering              => (relBaseT ^ "numbering",                SOME (relBaseS ^ "numbering"))
    | RelSettings               => (relBaseT ^ "settings",                 SOME (relBaseS ^ "settings"))
    | RelWebSettings            => (relBaseT ^ "webSettings",              SOME (relBaseS ^ "webSettings"))
    | RelFontTable              => (relBaseT ^ "fontTable",                SOME (relBaseS ^ "fontTable"))
    | RelFootnotes              => (relBaseT ^ "footnotes",                SOME (relBaseS ^ "footnotes"))
    | RelEndnotes               => (relBaseT ^ "endnotes",                 SOME (relBaseS ^ "endnotes"))
    | RelComments               => (relBaseT ^ "comments",                 SOME (relBaseS ^ "comments"))
    | RelCommentsExtended       => ("http://schemas.microsoft.com/office/2011/relationships/commentsExtended", NONE)
    | RelHeader                 => (relBaseT ^ "header",                   SOME (relBaseS ^ "header"))
    | RelFooter                 => (relBaseT ^ "footer",                   SOME (relBaseS ^ "footer"))
    | RelHyperlink              => (relBaseT ^ "hyperlink",                SOME (relBaseS ^ "hyperlink"))
    | RelImage                  => (relBaseT ^ "image",                    SOME (relBaseS ^ "image"))
    | RelChart                  => (relBaseT ^ "chart",                    SOME (relBaseS ^ "chart"))
    | RelChartEx                => ("http://schemas.microsoft.com/office/2014/relationships/chartEx", NONE)
    | RelTheme                  => (relBaseT ^ "theme",                    SOME (relBaseS ^ "theme"))
    | RelWorksheet              => (relBaseT ^ "worksheet",                SOME (relBaseS ^ "worksheet"))
    | RelChartsheet             => (relBaseT ^ "chartsheet",               SOME (relBaseS ^ "chartsheet"))
    | RelSharedStrings          => (relBaseT ^ "sharedStrings",            SOME (relBaseS ^ "sharedStrings"))
    | RelCalcChain              => (relBaseT ^ "calcChain",                SOME (relBaseS ^ "calcChain"))
    | RelTable                  => (relBaseT ^ "table",                    SOME (relBaseS ^ "table"))
    | RelPivotTable             => (relBaseT ^ "pivotTable",               SOME (relBaseS ^ "pivotTable"))
    | RelPivotCacheDef          => (relBaseT ^ "pivotCacheDefinition",     SOME (relBaseS ^ "pivotCacheDefinition"))
    | RelPivotCacheRecs         => (relBaseT ^ "pivotCacheRecords",        SOME (relBaseS ^ "pivotCacheRecords"))
    | RelDrawing                => (relBaseT ^ "drawing",                  SOME (relBaseS ^ "drawing"))
    | RelVmlDrawing             => (relBaseT ^ "vmlDrawing",               SOME (relBaseS ^ "vmlDrawing"))
    | RelExternalLink           => (relBaseT ^ "externalLink",             SOME (relBaseS ^ "externalLink"))
    | RelThreadedComments       => ("http://schemas.microsoft.com/office/2017/10/relationships/threadedComment", NONE)
    | RelPersons                => ("http://schemas.microsoft.com/office/2017/10/relationships/person", NONE)
    | RelMetadata               => (relBaseT ^ "sheetMetadata",            SOME (relBaseS ^ "sheetMetadata"))
    | RelSlide                  => (relBaseT ^ "slide",                    SOME (relBaseS ^ "slide"))
    | RelSlideLayout            => (relBaseT ^ "slideLayout",              SOME (relBaseS ^ "slideLayout"))
    | RelSlideMaster            => (relBaseT ^ "slideMaster",              SOME (relBaseS ^ "slideMaster"))
    | RelNotesSlide             => (relBaseT ^ "notesSlide",               SOME (relBaseS ^ "notesSlide"))
    | RelNotesMaster            => (relBaseT ^ "notesMaster",              SOME (relBaseS ^ "notesMaster"))
    | RelHandoutMaster          => (relBaseT ^ "handoutMaster",            SOME (relBaseS ^ "handoutMaster"))
    | RelPresProps              => (relBaseT ^ "presProps",                SOME (relBaseS ^ "presProps"))
    | RelViewProps              => (relBaseT ^ "viewProps",                SOME (relBaseS ^ "viewProps"))
    | RelTableStyles            => (relBaseT ^ "tableStyles",              SOME (relBaseS ^ "tableStyles"))
    | RelCommentAuthors         => (relBaseT ^ "commentAuthors",           SOME (relBaseS ^ "commentAuthors"))
    | RelVbaProject             => ("http://schemas.microsoft.com/office/2006/relationships/vbaProject", NONE)
    | RelCustomXml              => (relBaseT ^ "customXml",                SOME (relBaseS ^ "customXml"))
    | RelPackage                => (relBaseT ^ "package",                  SOME (relBaseS ^ "package"))
    | RelOleObject              => (relBaseT ^ "oleObject",                SOME (relBaseS ^ "oleObject"))
    | RelAudio                  => (relBaseT ^ "audio",                    SOME (relBaseS ^ "audio"))
    | RelVideo                  => (relBaseT ^ "video",                    SOME (relBaseS ^ "video"))
    | RelDigitalSignatureOrigin => (relPkgBase ^ "digital-signature/origin",    NONE)
    | RelDigitalSignature       => (relPkgBase ^ "digital-signature/signature", NONE)

  val allRelKinds : rel_kind list = [
    RelOfficeDocument, RelCoreProperties, RelExtendedProperties, RelCustomProperties,
    RelThumbnail, RelStyles, RelNumbering, RelSettings, RelWebSettings, RelFontTable,
    RelFootnotes, RelEndnotes, RelComments, RelCommentsExtended, RelHeader, RelFooter,
    RelHyperlink, RelImage, RelChart, RelChartEx, RelTheme,
    RelWorksheet, RelChartsheet, RelSharedStrings, RelCalcChain, RelTable,
    RelPivotTable, RelPivotCacheDef, RelPivotCacheRecs, RelDrawing, RelVmlDrawing,
    RelExternalLink, RelThreadedComments, RelPersons, RelMetadata,
    RelSlide, RelSlideLayout, RelSlideMaster, RelNotesSlide, RelNotesMaster,
    RelHandoutMaster, RelPresProps, RelViewProps, RelTableStyles, RelCommentAuthors,
    RelVbaProject, RelCustomXml, RelPackage, RelOleObject, RelAudio, RelVideo,
    RelDigitalSignatureOrigin, RelDigitalSignature
  ]

  val relClassifyMap : (rel_kind * conformance option) StringMap.map =
    List.foldl
      (fn (k, m) =>
        let val (trans, strictOpt) = relEntry k
        in
          case strictOpt of
            SOME su => StringMap.insert (StringMap.insert (m, trans, (k, SOME Transitional)), su, (k, SOME Strict))
          | NONE => StringMap.insert (m, trans, (k, NONE))
        end)
      StringMap.empty allRelKinds

  fun relUri (conf : conformance, kind : rel_kind) : string =
    let val (trans, strictOpt) = relEntry kind
    in
      case (conf, strictOpt) of
        (Strict, SOME su) => su
      | _ => trans
    end

  fun classifyRel (uri : string) = StringMap.find (relClassifyMap, uri)

  fun probePartStrict (pkg : Opc.package, pn : OpcUri.part_name) : bool =
    if not (Opc.hasPart (pkg, pn)) then false
    else
      (let
         val doc = Opc.readPartXml (pkg, pn)
       in
         case #uri (#name (#root doc)) of
           SOME u => (case classifyNs u of SOME (_, SOME Strict) => true | _ => false)
         | NONE => false
       end
       handle _ => false)

  fun detectConformance (pkg : Opc.package) : conformance =
    let
      val rels = (Opc.packageRelationships pkg handle _ => [])
      val mainRelOpt =
        List.find (fn r =>
          case classifyRel (#relType r) of
            SOME (RelOfficeDocument, _) => true
          | _ => false) rels
    in
      case mainRelOpt of
        SOME r =>
          (case classifyRel (#relType r) of
             SOME (RelOfficeDocument, SOME Strict) => Strict
           | SOME (RelOfficeDocument, SOME Transitional) => Transitional
           | _ =>
               (case Opc.resolveRelTarget (pkg, NONE, r) of
                  SOME pn => if probePartStrict (pkg, pn) then Strict else Transitional
                | NONE => Transitional))
      | NONE =>
          let
            val candidates = [
              OpcUri.parse "/word/document.xml",
              OpcUri.parse "/xl/workbook.xml",
              OpcUri.parse "/ppt/presentation.xml"
            ]
          in
            if List.exists (fn pn => probePartStrict (pkg, pn)) candidates then Strict
            else Transitional
          end
    end

  fun mapUri (target : conformance) (uri : string) : string =
    case classifyNs uri of
      SOME (fam, SOME _) => nsUri (target, fam)
    | _ => uri

  fun mapQName (target : conformance) ({uri, localName, prefix} : XmlName.qname) : XmlName.qname =
    {uri = Option.map (mapUri target) uri, localName = localName, prefix = prefix}

  fun convertElemD (depth : int) (target : conformance) (e : Xml.element) : Xml.element =
    if depth <= 0 then e
    else
      let
        val isGraphicData = #localName (#name e) = "graphicData" andalso isFamily NsDml (#name e)
      in
        {
          name = mapQName target (#name e),
          namespaces = List.map (fn {prefix, uri} => {prefix = prefix, uri = mapUri target uri}) (#namespaces e),
          attributes = List.map (fn {name, value, attrType, specified} =>
            let
              val newVal =
                if isGraphicData andalso #localName name = "uri" andalso not (isSome (#uri name)) then
                  mapUri target value
                else value
            in
              {name = mapQName target name, value = newVal, attrType = attrType, specified = specified}
            end) (#attributes e),
          children = List.map (fn Xml.Element ch => Xml.Element (convertElemD (depth - 1) target ch) | other => other) (#children e)
        }
      end

  fun convertXmlConformance (target : conformance) (doc : Xml.document) : Xml.document = {
    version = #version doc, encoding = #encoding doc, standalone = #standalone doc,
    baseUri = #baseUri doc, prolog = #prolog doc, doctype = #doctype doc,
    root = convertElemD 512 target (#root doc), epilog = #epilog doc
  }

  (* ---- ECMA-376 section 22.9.2.19 ST_Xstring `_xHHHH_` codec ---- *)

  fun hexDigit c =
    let val o' = Char.ord c
    in
      if o' >= Char.ord #"0" andalso o' <= Char.ord #"9" then SOME (o' - Char.ord #"0")
      else if o' >= Char.ord #"a" andalso o' <= Char.ord #"f" then SOME (10 + o' - Char.ord #"a")
      else if o' >= Char.ord #"A" andalso o' <= Char.ord #"F" then SOME (10 + o' - Char.ord #"A")
      else NONE
    end

  fun matchXEscape (s : string, i : int) : int option =
    if i + 6 < String.size s
       andalso String.sub (s, i) = #"_"
       andalso (String.sub (s, i + 1) = #"x" orelse String.sub (s, i + 1) = #"X")
       andalso String.sub (s, i + 6) = #"_"
    then
      case (hexDigit (String.sub (s, i + 2)), hexDigit (String.sub (s, i + 3)),
            hexDigit (String.sub (s, i + 4)), hexDigit (String.sub (s, i + 5))) of
        (SOME h0, SOME h1, SOME h2, SOME h3) => SOME (h0 * 4096 + h1 * 256 + h2 * 16 + h3)
      | _ => NONE
    else NONE

  fun decodeXstring (s : string) : string =
    let
      val n = String.size s
      fun findFirst i =
        if i + 6 >= n then ~1
        else if String.sub (s, i) = #"_" andalso isSome (matchXEscape (s, i)) then i
        else findFirst (i + 1)
      val first = findFirst 0
    in
      if first < 0 then s
      else
        let
          val outRev = ref (if first > 0 then [String.substring (s, 0, first)] else ([] : string list))
          fun flushSpan (segStart, segEnd) =
            if segEnd > segStart then outRev := String.substring (s, segStart, segEnd - segStart) :: !outRev
            else ()
          fun lp (segStart, i) =
            if i >= n then flushSpan (segStart, n)
            else if String.sub (s, i) = #"_" then
              (case matchXEscape (s, i) of
                 SOME cp =>
                   if cp >= 0xD800 andalso cp <= 0xDBFF then
                     (case matchXEscape (s, i + 7) of
                        SOME lo =>
                          if lo >= 0xDC00 andalso lo <= 0xDFFF then
                            let val scalar = 0x10000 + (cp - 0xD800) * 1024 + (lo - 0xDC00)
                            in
                              flushSpan (segStart, i);
                              outRev := Utf8.encode scalar :: !outRev;
                              lp (i + 14, i + 14)
                            end
                          else lp (segStart, i + 7)
                      | NONE => lp (segStart, i + 7))
                   else if cp >= 0xDC00 andalso cp <= 0xDFFF then
                     lp (segStart, i + 7)
                   else
                     (flushSpan (segStart, i);
                      outRev := Utf8.encode cp :: !outRev;
                      lp (i + 7, i + 7))
               | NONE => lp (segStart, i + 1))
            else lp (segStart, i + 1)
          val () = lp (first, first)
        in String.concat (List.rev (!outRev)) end
    end

  fun fmtHex4 (n : int) : string =
    let val d = "0123456789ABCDEF"
    in
      String.implode [
        #"_", #"x",
        String.sub (d, (n div 4096) mod 16),
        String.sub (d, (n div 256) mod 16),
        String.sub (d, (n div 16) mod 16),
        String.sub (d, n mod 16),
        #"_"
      ]
    end

  (* Detect XML 1.0 illegal UTF-8 noncharacters U+FFFE (EF BF BE) and U+FFFF (EF BF BF). *)
  fun matchUtf8NonChar (s : string, i : int, n : int) : string option =
    if i + 2 < n
       andalso Char.ord (String.sub (s, i)) = 0xEF
       andalso Char.ord (String.sub (s, i + 1)) = 0xBF
    then
      let val b2 = Char.ord (String.sub (s, i + 2))
      in
        if b2 = 0xBE then SOME "_xFFFE_"
        else if b2 = 0xBF then SOME "_xFFFF_"
        else NONE
      end
    else NONE

  fun needsCtrlEscape (b : int) : bool =
    b < 0x20 andalso b <> 0x09 andalso b <> 0x0A andalso b <> 0x0D

  fun encodeXstring (s : string) : string =
    let
      val n = String.size s
      fun findFirst i =
        if i >= n then ~1
        else
          let val c = String.sub (s, i)
              val b = Char.ord c
          in
            if needsCtrlEscape b then i
            else if c = #"_" andalso isSome (matchXEscape (s, i)) then i
            else if b = 0xEF andalso isSome (matchUtf8NonChar (s, i, n)) then i
            else findFirst (i + 1)
          end
      val first = findFirst 0
    in
      if first < 0 then s
      else
        let
          val outRev = ref (if first > 0 then [String.substring (s, 0, first)] else ([] : string list))
          fun flushSpan (segStart, segEnd) =
            if segEnd > segStart then outRev := String.substring (s, segStart, segEnd - segStart) :: !outRev
            else ()
          fun lp (segStart, i) =
            if i >= n then flushSpan (segStart, n)
            else
              let val c = String.sub (s, i)
                  val b = Char.ord c
              in
                if c = #"_" andalso isSome (matchXEscape (s, i)) then
                  (flushSpan (segStart, i);
                   outRev := "_x005F_" :: !outRev;
                   lp (i + 1, i + 1))
                else if needsCtrlEscape b then
                  (flushSpan (segStart, i);
                   outRev := fmtHex4 b :: !outRev;
                   lp (i + 1, i + 1))
                else if b = 0xEF then
                  (case matchUtf8NonChar (s, i, n) of
                     SOME esc =>
                       (flushSpan (segStart, i);
                        outRev := esc :: !outRev;
                        lp (i + 3, i + 3))
                   | NONE => lp (segStart, i + 1))
                else lp (segStart, i + 1)
              end
          val () = lp (first, first)
        in String.concat (List.rev (!outRev)) end
    end
end
