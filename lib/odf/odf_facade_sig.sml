(* Unified OASIS OpenDocument Format (`lib/odf`) convenience facade:
   auto-detection, summary inspection, plain-text extraction across `.odt`/
   `.ods`/`.odp`/`.odg` and Flat XML `.fodt`/`.fods`/`.fodp`/`.fodg`,
   Flat XML conversion, and `Pretty.doc` rendering.

   Area: Data formats *)
signature ODF =
sig
  (* High-level summary of an ODF file or package. *)
  type summary = {
    kind : OdfNs.doc_kind,
    version : OdfNs.odf_version,
    mimeType : string,
    isFlatXml : bool,
    isEncrypted : bool,
    entryCount : int,
    title : string option,
    creator : string option
  }

  (* `detectKind bv` inspects bytes `bv` (ZIP or Flat XML) and returns its `OdfNs.doc_kind`. *)
  val detectKind : Word8Vector.vector -> OdfNs.doc_kind option

  (* `summarize pkg` returns a high-level `summary` of `pkg`. *)
  val summarize : OdfPackage.package -> summary

  (* `extractText pkg` dispatches on `OdfPackage.kindOf pkg` and extracts readable plain text. *)
  val extractText : OdfPackage.package -> string

  (* `toFlatXml pkg` converts `pkg` into a single Flat XML ODF document. *)
  val toFlatXml : OdfPackage.package -> Xml.document

  (* `fromFlatXml doc` converts a Flat XML ODF document into an `OdfPackage.package`. *)
  val fromFlatXml : Xml.document -> OdfPackage.package

  (* `toPretty pkg` renders a concise `lib/pretty` summary of `pkg`. *)
  val toPretty : OdfPackage.package -> unit Pretty.doc
end
