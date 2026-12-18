(* OASIS OpenDocument 1.0/1.1/1.2/1.3/1.4 namespace and media-type registry
   (docs/plans/lib/odf.md, M2).

   Implements: ODF_NS *)
structure OdfNs :> ODF_NS =
struct
  datatype odf_version = V1_0 | V1_1 | V1_2 | V1_3 | V1_4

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

  fun versionToString V1_0 = "1.0"
    | versionToString V1_1 = "1.1"
    | versionToString V1_2 = "1.2"
    | versionToString V1_3 = "1.3"
    | versionToString V1_4 = "1.4"

  fun parseVersion s =
    case Ascii.trim s of
      "1.0" => SOME V1_0
    | "1.1" => SOME V1_1
    | "1.2" => SOME V1_2
    | "1.3" => SOME V1_3
    | "1.4" => SOME V1_4
    | _ => NONE

  fun mimeTypeOf k =
    case k of
      Text                 => "application/vnd.oasis.opendocument.text"
    | TextTemplate         => "application/vnd.oasis.opendocument.text-template"
    | TextMaster           => "application/vnd.oasis.opendocument.text-master"
    | Spreadsheet          => "application/vnd.oasis.opendocument.spreadsheet"
    | SpreadsheetTemplate  => "application/vnd.oasis.opendocument.spreadsheet-template"
    | Presentation         => "application/vnd.oasis.opendocument.presentation"
    | PresentationTemplate => "application/vnd.oasis.opendocument.presentation-template"
    | Graphics             => "application/vnd.oasis.opendocument.graphics"
    | GraphicsTemplate     => "application/vnd.oasis.opendocument.graphics-template"
    | Formula              => "application/vnd.oasis.opendocument.formula"
    | Chart                => "application/vnd.oasis.opendocument.chart"
    | Image                => "application/vnd.oasis.opendocument.image"
    | Database             => "application/vnd.oasis.opendocument.database"
    | OtherOdf s           => s

  fun kindFromMimeType s =
    case Ascii.trim s of
      "application/vnd.oasis.opendocument.text"                 => Text
    | "application/vnd.oasis.opendocument.text-template"        => TextTemplate
    | "application/vnd.oasis.opendocument.text-master"          => TextMaster
    | "application/vnd.oasis.opendocument.spreadsheet"          => Spreadsheet
    | "application/vnd.oasis.opendocument.spreadsheet-template" => SpreadsheetTemplate
    | "application/vnd.oasis.opendocument.presentation"         => Presentation
    | "application/vnd.oasis.opendocument.presentation-template" => PresentationTemplate
    | "application/vnd.oasis.opendocument.graphics"             => Graphics
    | "application/vnd.oasis.opendocument.graphics-template"    => GraphicsTemplate
    | "application/vnd.oasis.opendocument.formula"              => Formula
    | "application/vnd.oasis.opendocument.chart"                => Chart
    | "application/vnd.oasis.opendocument.image"                => Image
    | "application/vnd.oasis.opendocument.database"             => Database
    | other => OtherOdf other

  fun isTemplateKind k =
    case k of
      TextTemplate => true
    | SpreadsheetTemplate => true
    | PresentationTemplate => true
    | GraphicsTemplate => true
    | _ => false

  fun bodyElementName k =
    case k of
      Text => "text"
    | TextTemplate => "text"
    | TextMaster => "text"
    | Spreadsheet => "spreadsheet"
    | SpreadsheetTemplate => "spreadsheet"
    | Presentation => "presentation"
    | PresentationTemplate => "presentation"
    | Graphics => "drawing"
    | GraphicsTemplate => "drawing"
    | Chart => "chart"
    | Image => "image"
    | _ => "text"

  val nsOffice       = "urn:oasis:names:tc:opendocument:xmlns:office:1.0"
  val nsStyle        = "urn:oasis:names:tc:opendocument:xmlns:style:1.0"
  val nsText         = "urn:oasis:names:tc:opendocument:xmlns:text:1.0"
  val nsTable        = "urn:oasis:names:tc:opendocument:xmlns:table:1.0"
  val nsDraw         = "urn:oasis:names:tc:opendocument:xmlns:drawing:1.0"
  val nsFo           = "urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0"
  val nsXlink        = "http://www.w3.org/1999/xlink"
  val nsDc           = "http://purl.org/dc/elements/1.1/"
  val nsMeta         = "urn:oasis:names:tc:opendocument:xmlns:meta:1.0"
  val nsNumber       = "urn:oasis:names:tc:opendocument:xmlns:datastyle:1.0"
  val nsSvg          = "urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0"
  val nsChart        = "urn:oasis:names:tc:opendocument:xmlns:chart:1.0"
  val nsDr3d         = "urn:oasis:names:tc:opendocument:xmlns:dr3d:1.0"
  val nsMath         = "http://www.w3.org/1998/Math/MathML"
  val nsForm         = "urn:oasis:names:tc:opendocument:xmlns:form:1.0"
  val nsScript       = "urn:oasis:names:tc:opendocument:xmlns:script:1.0"
  val nsConfig       = "urn:oasis:names:tc:opendocument:xmlns:config:1.0"
  val nsAnim         = "urn:oasis:names:tc:opendocument:xmlns:animation:1.0"
  val nsSmil         = "urn:oasis:names:tc:opendocument:xmlns:smil-compatible:1.0"
  val nsPresentation = "urn:oasis:names:tc:opendocument:xmlns:presentation:1.0"
  val nsManifest     = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0"
  val nsDsig         = "urn:oasis:names:tc:opendocument:xmlns:digitalsignature:1.0"
  val nsOf           = "urn:oasis:names:tc:opendocument:xmlns:of:1.2"
  val nsRdf          = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
  val nsPkg          = "http://docs.oasis-open.org/ns/office/1.2/meta/pkg#"
  val nsOdfRdf       = "http://docs.oasis-open.org/ns/office/1.2/meta/odf#"
  val nsLoext        = "urn:org:documentfoundation:names:experimental:office:xmlns:loext:1.0"
  val nsCalcext      = "urn:org:documentfoundation:names:experimental:calc:xmlns:calcext:1.0"
end
