(* OASIS OpenDocument 1.0/1.1/1.2/1.3/1.4 namespace, MIME media-type,
   version, and foreign-extension (`loext:`, `calcext:`) registry.

   Area: Data formats *)
signature ODF_NS =
sig
  (* OpenDocument specification version. *)
  datatype odf_version = V1_0 | V1_1 | V1_2 | V1_3 | V1_4

  (* OpenDocument document class corresponding to its root `mimetype`. *)
  datatype doc_kind =
      Text
    | TextTemplate
    | TextMaster
    | Spreadsheet
    | SpreadsheetTemplate
    | Presentation
    | PresentationTemplate
    | Graphics
    | GraphicsTemplate
    | Formula
    | Chart
    | Image
    | Database
    | OtherOdf of string

  (* `versionToString v` formats `v` as `"1.0"`..`"1.4"`.

     Example: `versionToString V1_3 = "1.3"` *)
  val versionToString : odf_version -> string

  (* `parseVersion s` parses an `office:version` or `manifest:version` string.

     Example: `parseVersion "1.4" = SOME V1_4` *)
  val parseVersion : string -> odf_version option

  (* `mimeTypeOf k` returns the canonical OASIS ODF MIME media type for `k`.

     Example: `mimeTypeOf Text = "application/vnd.oasis.opendocument.text"` *)
  val mimeTypeOf : doc_kind -> string

  (* `kindFromMimeType s` maps an ODF MIME media type string to `doc_kind`.

     Example: `kindFromMimeType "application/vnd.oasis.opendocument.spreadsheet" = Spreadsheet` *)
  val kindFromMimeType : string -> doc_kind

  (* `isTemplateKind k` is `true` for template media types (`.ott`/`.ots`/`.otp`/`.otg`). *)
  val isTemplateKind : doc_kind -> bool

  (* `bodyElementName k` returns the `<office:body>` child local name for `k` (`"text"`, `"spreadsheet"`, `"presentation"`, `"drawing"`, `"chart"`, `"image"`). *)
  val bodyElementName : doc_kind -> string

  (* ---- Standard ODF XML Namespace URIs ---- *)

  (* ODF `office:` namespace URI. *)
  val nsOffice : string
  (* ODF `style:` namespace URI. *)
  val nsStyle : string
  (* ODF `text:` namespace URI. *)
  val nsText : string
  (* ODF `table:` namespace URI. *)
  val nsTable : string
  (* ODF `draw:` namespace URI. *)
  val nsDraw : string
  (* ODF `fo:` (XSL-FO compatible) namespace URI. *)
  val nsFo : string
  (* W3C XLink `xlink:` namespace URI. *)
  val nsXlink : string
  (* Dublin Core `dc:` namespace URI. *)
  val nsDc : string
  (* ODF `meta:` namespace URI. *)
  val nsMeta : string
  (* ODF `number:` data-style namespace URI. *)
  val nsNumber : string
  (* ODF `svg:` (SVG-compatible) namespace URI. *)
  val nsSvg : string
  (* ODF `chart:` namespace URI. *)
  val nsChart : string
  (* ODF `dr3d:` 3D-scene namespace URI. *)
  val nsDr3d : string
  (* W3C MathML `math:` namespace URI. *)
  val nsMath : string
  (* ODF `form:` namespace URI. *)
  val nsForm : string
  (* ODF `script:` namespace URI. *)
  val nsScript : string
  (* ODF `config:` namespace URI. *)
  val nsConfig : string
  (* ODF `anim:` animation namespace URI. *)
  val nsAnim : string
  (* W3C SMIL `smil:` transition namespace URI. *)
  val nsSmil : string
  (* ODF `presentation:` namespace URI. *)
  val nsPresentation : string
  (* ODF `manifest:` package-manifest namespace URI. *)
  val nsManifest : string
  (* ODF `dsig:` document-signature namespace URI. *)
  val nsDsig : string
  (* ODF Part 4 OpenFormula `of:` namespace URI. *)
  val nsOf : string
  (* W3C RDF `rdf:` namespace URI. *)
  val nsRdf : string
  (* ODF package RDF `pkg:` namespace URI. *)
  val nsPkg : string
  (* ODF RDF vocabulary `odf:` namespace URI. *)
  val nsOdfRdf : string
  (* LibreOffice extension `loext:` namespace URI. *)
  val nsLoext : string
  (* LibreOffice Calc extension `calcext:` namespace URI. *)
  val nsCalcext : string
end
