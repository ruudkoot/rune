(* Unified ISO/IEC 29500-1 (Strict), ISO/IEC 29500-4 (Transitional), and
   Office 2010-365 namespace, relationship-type, content-type, and ST_Xstring
   (`_xHHHH_`) registry.

   Area: Data formats *)
signature OOXML_NS =
sig
  (* ISO/IEC 29500 conformance class (`Transitional` = Part 4, `Strict` = Part 1). *)
  datatype conformance = Transitional | Strict

  (* Logical OOXML namespace families mapped cleanly across Strict, Transitional,
     and Office 2010-365 extension URIs. *)
  datatype ns_family =
      NsWml          (* WordprocessingML main *)
    | NsSml          (* SpreadsheetML main *)
    | NsPml          (* PresentationML main *)
    | NsDml          (* DrawingML main *)
    | NsDmlChart     (* DrawingML chart *)
    | NsDmlDiagram   (* DrawingML diagram/SmartArt *)
    | NsDmlPic       (* DrawingML picture *)
    | NsDmlWp        (* WordprocessingDrawing *)
    | NsDmlXdr       (* SpreadsheetDrawing *)
    | NsDmlLocked    (* LockedCanvas *)
    | NsMath         (* OMML *)
    | NsRel          (* officeDocument/relationships `r:` *)
    | NsPkgRel       (* package/relationships *)
    | NsMce          (* markup-compatibility *)
    | NsExtProps     (* extended-properties *)
    | NsCustomProps  (* custom-properties *)
    | NsVt           (* docPropsVTypes *)
    | NsVml          (* Part 4 VML `v:` *)
    | NsOffice       (* Part 4 Office `o:` *)
    | NsVmlWord      (* Part 4 `w10:` *)
    | NsVmlExcel     (* Part 4 `x:` *)
    | NsW14 | NsW15 | NsW16Se | NsW16Cid
    | NsX14 | NsX15 | NsXr | NsXltc | NsXlda
    | NsP14 | NsP15 | NsP159
    | NsA14 | NsA16 | NsAsvg | NsChartEx

  (* Logical OPC/OOXML relationship types mapped across Strict and Transitional URIs. *)
  datatype rel_kind =
      RelOfficeDocument
    | RelCoreProperties
    | RelExtendedProperties
    | RelCustomProperties
    | RelThumbnail
    | RelStyles
    | RelNumbering
    | RelSettings
    | RelWebSettings
    | RelFontTable
    | RelFootnotes
    | RelEndnotes
    | RelComments
    | RelCommentsExtended
    | RelHeader
    | RelFooter
    | RelHyperlink
    | RelImage
    | RelChart
    | RelChartEx
    | RelTheme
    | RelWorksheet
    | RelChartsheet
    | RelSharedStrings
    | RelCalcChain
    | RelTable
    | RelPivotTable
    | RelPivotCacheDef
    | RelPivotCacheRecs
    | RelDrawing
    | RelVmlDrawing
    | RelExternalLink
    | RelThreadedComments
    | RelPersons
    | RelMetadata
    | RelSlide
    | RelSlideLayout
    | RelSlideMaster
    | RelNotesSlide
    | RelNotesMaster
    | RelHandoutMaster
    | RelPresProps
    | RelViewProps
    | RelTableStyles
    | RelCommentAuthors
    | RelVbaProject
    | RelCustomXml
    | RelPackage
    | RelOleObject
    | RelAudio
    | RelVideo
    | RelDigitalSignatureOrigin
    | RelDigitalSignature

  (* `nsUri (conf, fam)` returns the canonical namespace URI for `fam` under `conf`.

     Example: `nsUri (Strict, NsWml) = "http://purl.oclc.org/ooxml/wordprocessingml/main"` *)
  val nsUri : conformance * ns_family -> string

  (* `nsPrefix fam` returns the conventional Office XML prefix for `fam`. *)
  val nsPrefix : ns_family -> string

  (* `classifyNs uri` maps any Strict, Transitional, or Office extension URI to its family and optional conformance class. *)
  val classifyNs : string -> (ns_family * conformance option) option

  (* `isFamily fam qn` is `true` iff expanded name `qn` belongs to logical namespace family `fam` (Strict or Transitional). *)
  val isFamily : ns_family -> XmlName.qname -> bool

  (* `isElem (fam, localName) el` is `true` iff `el` matches logical namespace family `fam` and `localName`. *)
  val isElem : ns_family * string -> Xml.element -> bool

  (* `relUri (conf, kind)` returns the canonical relationship Type URI for `kind` under `conf`. *)
  val relUri : conformance * rel_kind -> string

  (* `classifyRel uri` maps any Strict or Transitional relationship Type URI to its `rel_kind`. *)
  val classifyRel : string -> (rel_kind * conformance option) option

  (* `detectConformance pkg` inspects root relationships and main document XML to determine `Strict` vs `Transitional`. *)
  val detectConformance : Opc.package -> conformance

  (* `convertXmlConformance target doc` rewrites all Strict/Transitional namespace URIs in `doc` to `target`. *)
  val convertXmlConformance : conformance -> Xml.document -> Xml.document

  (* `decodeXstring s` decodes ECMA-376 section 22.9.2.19 `_xHHHH_` escapes in `s`.

     Example: `decodeXstring "a_x000D_b" = "a\rb"` *)
  val decodeXstring : string -> string

  (* `encodeXstring s` encodes XML-invalid control characters and literal `_xHHHH_` patterns per ECMA-376 section 22.9.2.19.

     Example: `decodeXstring (encodeXstring "a_x0041_\001b") = "a_x0041_\001b"` *)
  val encodeXstring : string -> string
end
