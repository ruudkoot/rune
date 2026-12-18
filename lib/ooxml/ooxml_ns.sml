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

  val nsTable : (ns_family * string * string * string option) list = [
    (NsWml,         "w",     "http://schemas.openxmlformats.org/wordprocessingml/2006/main",           SOME "http://purl.oclc.org/ooxml/wordprocessingml/main"),
    (NsSml,         "sml",   "http://schemas.openxmlformats.org/spreadsheetml/2006/main",              SOME "http://purl.oclc.org/ooxml/spreadsheetml/main"),
    (NsPml,         "p",     "http://schemas.openxmlformats.org/presentationml/2006/main",             SOME "http://purl.oclc.org/ooxml/presentationml/main"),
    (NsDml,         "a",     "http://schemas.openxmlformats.org/drawingml/2006/main",                  SOME "http://purl.oclc.org/ooxml/drawingml/main"),
    (NsDmlChart,    "c",     "http://schemas.openxmlformats.org/drawingml/2006/chart",                 SOME "http://purl.oclc.org/ooxml/drawingml/chart"),
    (NsDmlDiagram,  "dgm",   "http://schemas.openxmlformats.org/drawingml/2006/diagram",               SOME "http://purl.oclc.org/ooxml/drawingml/diagram"),
    (NsDmlPic,      "pic",   "http://schemas.openxmlformats.org/drawingml/2006/picture",               SOME "http://purl.oclc.org/ooxml/drawingml/picture"),
    (NsDmlWp,       "wp",    "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing", SOME "http://purl.oclc.org/ooxml/drawingml/wordprocessingDrawing"),
    (NsDmlXdr,      "xdr",   "http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing",    SOME "http://purl.oclc.org/ooxml/drawingml/spreadsheetDrawing"),
    (NsDmlLocked,   "lc",    "http://schemas.openxmlformats.org/drawingml/2006/lockedCanvas",          SOME "http://purl.oclc.org/ooxml/drawingml/lockedCanvas"),
    (NsMath,        "m",     "http://schemas.openxmlformats.org/officeDocument/2006/math",             SOME "http://purl.oclc.org/ooxml/officeDocument/math"),
    (NsRel,         "r",     "http://schemas.openxmlformats.org/officeDocument/2006/relationships",    SOME "http://purl.oclc.org/ooxml/officeDocument/relationships"),
    (NsPkgRel,      "pr",    "http://schemas.openxmlformats.org/package/2006/relationships",           NONE),
    (NsMce,         "mc",    "http://schemas.openxmlformats.org/markup-compatibility/2006",            NONE),
    (NsExtProps,    "ep",    "http://schemas.openxmlformats.org/officeDocument/2006/extended-properties", SOME "http://purl.oclc.org/ooxml/officeDocument/extendedProperties"),
    (NsCustomProps, "cp",    "http://schemas.openxmlformats.org/officeDocument/2006/custom-properties",   SOME "http://purl.oclc.org/ooxml/officeDocument/customProperties"),
    (NsVt,          "vt",    "http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes",   SOME "http://purl.oclc.org/ooxml/officeDocument/docPropsVTypes"),
    (NsVml,         "v",     "urn:schemas-microsoft-com:vml",                                          NONE),
    (NsOffice,      "o",     "urn:schemas-microsoft-com:office:office",                                NONE),
    (NsVmlWord,     "w10",   "urn:schemas-microsoft-com:office:word",                                  NONE),
    (NsVmlExcel,    "x",     "urn:schemas-microsoft-com:office:excel",                                 NONE),
    (NsW14,         "w14",   "http://schemas.microsoft.com/office/word/2010/wordml",                   NONE),
    (NsW15,         "w15",   "http://schemas.microsoft.com/office/word/2012/wordml",                   NONE),
    (NsW16Se,       "w16se", "http://schemas.microsoft.com/office/word/2015/wordml/symex",             NONE),
    (NsW16Cid,      "w16cid","http://schemas.microsoft.com/office/word/2016/wordml/cid",               NONE),
    (NsX14,         "x14",   "http://schemas.microsoft.com/office/spreadsheetml/2009/9/main",          NONE),
    (NsX15,         "x15",   "http://schemas.microsoft.com/office/spreadsheetml/2010/11/main",         NONE),
    (NsXr,          "xr",    "http://schemas.microsoft.com/office/spreadsheetml/2014/revision",        NONE),
    (NsXltc,        "xltc",  "http://schemas.microsoft.com/office/spreadsheetml/2018/threadedcomments",NONE),
    (NsXlda,        "xlda",  "http://schemas.microsoft.com/office/spreadsheetml/2017/dynamicarray",    NONE),
    (NsP14,         "p14",   "http://schemas.microsoft.com/office/powerpoint/2010/main",               NONE),
    (NsP15,         "p15",   "http://schemas.microsoft.com/office/powerpoint/2012/main",               NONE),
    (NsP159,        "p159",  "http://schemas.microsoft.com/office/powerpoint/2015/09/main",            NONE),
    (NsA14,         "a14",   "http://schemas.microsoft.com/office/drawing/2010/main",                  NONE),
    (NsA16,         "a16",   "http://schemas.microsoft.com/office/drawing/2014/main",                  NONE),
    (NsAsvg,        "asvg",  "http://schemas.microsoft.com/office/drawing/2016/SVG/main",              NONE),
    (NsChartEx,     "cx",    "http://schemas.microsoft.com/office/drawing/2014/chartex",               NONE)
  ]

  val nsClassifyMap : (ns_family * conformance option) StringMap.map =
    List.foldl
      (fn ((fam, _, trans, strictOpt), m) =>
        case strictOpt of
          SOME su =>
            StringMap.insert (StringMap.insert (m, trans, (fam, SOME Transitional)), su, (fam, SOME Strict))
        | NONE => StringMap.insert (m, trans, (fam, NONE)))
      StringMap.empty nsTable

  fun nsUri (conf : conformance, fam : ns_family) : string =
    case List.find (fn (f, _, _, _) => f = fam) nsTable of
      SOME (_, _, trans, strictOpt) =>
        (case (conf, strictOpt) of
           (Strict, SOME su) => su
         | _ => trans)
    | NONE => ""

  fun nsPrefix (fam : ns_family) : string =
    case List.find (fn (f, _, _, _) => f = fam) nsTable of
      SOME (_, p, _, _) => p
    | NONE => ""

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

  val relTable : (rel_kind * string * string option) list = [
    (RelOfficeDocument,         relBaseT ^ "officeDocument",           SOME (relBaseS ^ "officeDocument")),
    (RelCoreProperties,         relPkgBase ^ "metadata/core-properties", NONE),
    (RelExtendedProperties,     relBaseT ^ "extended-properties",      SOME (relBaseS ^ "extendedProperties")),
    (RelCustomProperties,       relBaseT ^ "custom-properties",        SOME (relBaseS ^ "customProperties")),
    (RelThumbnail,              relPkgBase ^ "metadata/thumbnail",     NONE),
    (RelStyles,                 relBaseT ^ "styles",                   SOME (relBaseS ^ "styles")),
    (RelNumbering,              relBaseT ^ "numbering",                SOME (relBaseS ^ "numbering")),
    (RelSettings,               relBaseT ^ "settings",                 SOME (relBaseS ^ "settings")),
    (RelWebSettings,            relBaseT ^ "webSettings",              SOME (relBaseS ^ "webSettings")),
    (RelFontTable,              relBaseT ^ "fontTable",                SOME (relBaseS ^ "fontTable")),
    (RelFootnotes,              relBaseT ^ "footnotes",                SOME (relBaseS ^ "footnotes")),
    (RelEndnotes,               relBaseT ^ "endnotes",                 SOME (relBaseS ^ "endnotes")),
    (RelComments,               relBaseT ^ "comments",                 SOME (relBaseS ^ "comments")),
    (RelCommentsExtended,       "http://schemas.microsoft.com/office/2011/relationships/commentsExtended", NONE),
    (RelHeader,                 relBaseT ^ "header",                   SOME (relBaseS ^ "header")),
    (RelFooter,                 relBaseT ^ "footer",                   SOME (relBaseS ^ "footer")),
    (RelHyperlink,              relBaseT ^ "hyperlink",                SOME (relBaseS ^ "hyperlink")),
    (RelImage,                  relBaseT ^ "image",                    SOME (relBaseS ^ "image")),
    (RelChart,                  relBaseT ^ "chart",                    SOME (relBaseS ^ "chart")),
    (RelChartEx,                "http://schemas.microsoft.com/office/2014/relationships/chartEx", NONE),
    (RelTheme,                  relBaseT ^ "theme",                    SOME (relBaseS ^ "theme")),
    (RelWorksheet,              relBaseT ^ "worksheet",                SOME (relBaseS ^ "worksheet")),
    (RelChartsheet,             relBaseT ^ "chartsheet",               SOME (relBaseS ^ "chartsheet")),
    (RelSharedStrings,          relBaseT ^ "sharedStrings",            SOME (relBaseS ^ "sharedStrings")),
    (RelCalcChain,              relBaseT ^ "calcChain",                SOME (relBaseS ^ "calcChain")),
    (RelTable,                  relBaseT ^ "table",                    SOME (relBaseS ^ "table")),
    (RelPivotTable,             relBaseT ^ "pivotTable",               SOME (relBaseS ^ "pivotTable")),
    (RelPivotCacheDef,          relBaseT ^ "pivotCacheDefinition",     SOME (relBaseS ^ "pivotCacheDefinition")),
    (RelPivotCacheRecs,         relBaseT ^ "pivotCacheRecords",        SOME (relBaseS ^ "pivotCacheRecords")),
    (RelDrawing,                relBaseT ^ "drawing",                  SOME (relBaseS ^ "drawing")),
    (RelVmlDrawing,             relBaseT ^ "vmlDrawing",               SOME (relBaseS ^ "vmlDrawing")),
    (RelExternalLink,           relBaseT ^ "externalLink",             SOME (relBaseS ^ "externalLink")),
    (RelThreadedComments,       "http://schemas.microsoft.com/office/2017/10/relationships/threadedComment", NONE),
    (RelPersons,                "http://schemas.microsoft.com/office/2017/10/relationships/person", NONE),
    (RelMetadata,               relBaseT ^ "sheetMetadata",            SOME (relBaseS ^ "sheetMetadata")),
    (RelSlide,                  relBaseT ^ "slide",                    SOME (relBaseS ^ "slide")),
    (RelSlideLayout,            relBaseT ^ "slideLayout",              SOME (relBaseS ^ "slideLayout")),
    (RelSlideMaster,            relBaseT ^ "slideMaster",              SOME (relBaseS ^ "slideMaster")),
    (RelNotesSlide,             relBaseT ^ "notesSlide",               SOME (relBaseS ^ "notesSlide")),
    (RelNotesMaster,            relBaseT ^ "notesMaster",              SOME (relBaseS ^ "notesMaster")),
    (RelHandoutMaster,          relBaseT ^ "handoutMaster",            SOME (relBaseS ^ "handoutMaster")),
    (RelPresProps,              relBaseT ^ "presProps",                SOME (relBaseS ^ "presProps")),
    (RelViewProps,              relBaseT ^ "viewProps",                SOME (relBaseS ^ "viewProps")),
    (RelTableStyles,            relBaseT ^ "tableStyles",              SOME (relBaseS ^ "tableStyles")),
    (RelCommentAuthors,         relBaseT ^ "commentAuthors",           SOME (relBaseS ^ "commentAuthors")),
    (RelVbaProject,             "http://schemas.microsoft.com/office/2006/relationships/vbaProject", NONE),
    (RelCustomXml,              relBaseT ^ "customXml",                SOME (relBaseS ^ "customXml")),
    (RelPackage,                relBaseT ^ "package",                  SOME (relBaseS ^ "package")),
    (RelOleObject,              relBaseT ^ "oleObject",                SOME (relBaseS ^ "oleObject")),
    (RelAudio,                  relBaseT ^ "audio",                    SOME (relBaseS ^ "audio")),
    (RelVideo,                  relBaseT ^ "video",                    SOME (relBaseS ^ "video")),
    (RelDigitalSignatureOrigin, relPkgBase ^ "digital-signature/origin",    NONE),
    (RelDigitalSignature,       relPkgBase ^ "digital-signature/signature", NONE)
  ]

  val relClassifyMap : (rel_kind * conformance option) StringMap.map =
    List.foldl
      (fn ((k, trans, strictOpt), m) =>
        case strictOpt of
          SOME su => StringMap.insert (StringMap.insert (m, trans, (k, SOME Transitional)), su, (k, SOME Strict))
        | NONE => StringMap.insert (m, trans, (k, NONE)))
      StringMap.empty relTable

  fun relUri (conf : conformance, kind : rel_kind) : string =
    case List.find (fn (k, _, _) => k = kind) relTable of
      SOME (_, trans, strictOpt) =>
        (case (conf, strictOpt) of (Strict, SOME su) => su | _ => trans)
    | NONE => ""

  fun classifyRel (uri : string) = StringMap.find (relClassifyMap, uri)

  fun detectConformance (pkg : Opc.package) : conformance =
    let
      val rels = Opc.packageRelationships pkg
      val isStrictRel =
        List.exists (fn r =>
          case classifyRel (#relType r) of
            SOME (RelOfficeDocument, SOME Strict) => true
          | _ => false) rels
    in
      if isStrictRel then Strict else Transitional
    end

  fun mapUri (target : conformance) (uri : string) : string =
    case classifyNs uri of
      SOME (fam, SOME _) => nsUri (target, fam)
    | _ => uri

  fun mapQName (target : conformance) ({uri, localName, prefix} : XmlName.qname) : XmlName.qname =
    {uri = Option.map (mapUri target) uri, localName = localName, prefix = prefix}

  fun convertElem (target : conformance) (e : Xml.element) : Xml.element = {
    name = mapQName target (#name e),
    namespaces = List.map (fn {prefix, uri} => {prefix = prefix, uri = mapUri target uri}) (#namespaces e),
    attributes = List.map (fn {name, value, attrType, specified} =>
      {name = mapQName target name, value = value, attrType = attrType, specified = specified}) (#attributes e),
    children = List.map (fn Xml.Element ch => Xml.Element (convertElem target ch) | other => other) (#children e)
  }

  fun convertXmlConformance (target : conformance) (doc : Xml.document) : Xml.document = {
    version = #version doc, encoding = #encoding doc, standalone = #standalone doc,
    baseUri = #baseUri doc, prolog = #prolog doc, doctype = #doctype doc,
    root = convertElem target (#root doc), epilog = #epilog doc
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
      val outRev = ref ([] : string list)
      fun lp i =
        if i >= n then ()
        else
          case matchXEscape (s, i) of
            SOME cp =>
              if cp >= 0xD800 andalso cp <= 0xDBFF then
                (* Surrogate pair _xD8xx__xDCxx_ *)
                (case matchXEscape (s, i + 7) of
                   SOME lo =>
                     if lo >= 0xDC00 andalso lo <= 0xDFFF then
                       let val scalar = 0x10000 + (cp - 0xD800) * 1024 + (lo - 0xDC00)
                       in outRev := Utf8.encode scalar :: !outRev; lp (i + 14) end
                     else (outRev := String.substring (s, i, 7) :: !outRev; lp (i + 7))
                 | NONE => (outRev := String.substring (s, i, 7) :: !outRev; lp (i + 7)))
              else if cp >= 0xDC00 andalso cp <= 0xDFFF then
                (outRev := String.substring (s, i, 7) :: !outRev; lp (i + 7))
              else
                (outRev := Utf8.encode cp :: !outRev; lp (i + 7))
          | NONE => (outRev := String.str (String.sub (s, i)) :: !outRev; lp (i + 1))
      val () = lp 0
    in String.concat (List.rev (!outRev)) end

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

  fun encodeXstring (s : string) : string =
    let
      val n = String.size s
      val outRev = ref ([] : string list)
      fun lp i =
        if i >= n then ()
        else if isSome (matchXEscape (s, i)) then
          (* Escape leading '_' as _x005F_ so literal _xHHHH_ round-trips losslessly *)
          (outRev := "_x005F_" :: !outRev; lp (i + 1))
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b < 0x20 andalso b <> 0x09 andalso b <> 0x0A andalso b <> 0x0D then
              (outRev := fmtHex4 b :: !outRev; lp (i + 1))
            else
              (outRev := String.str (String.sub (s, i)) :: !outRev; lp (i + 1))
          end
      val () = lp 0
    in String.concat (List.rev (!outRev)) end
end
