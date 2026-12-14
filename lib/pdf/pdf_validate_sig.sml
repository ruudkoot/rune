(* Profile-aware static validation for PDF 1.7, PDF 2.0, and PDF/A-4 documents.

   Checks structural integrity (Catalog, `/Pages` tree count and acyclicity,
   valid `/MediaBox` and `/Rotate`, dangling indirect references), PDF 2.0
   version and deprecation rules, and ISO 19005-4 (PDF/A-4) conformance rules
   (PDF 2.0 version, uncompressed XMP `/Metadata` with `pdfaid:part = 4`, valid
   ICC `/OutputIntents`, full font embedding, device-color intent matching, and
   forbidden filters/encryption).

   Area: Graphics *)
signature PDF_VALIDATE =
sig
  (* ---- Types ---- *)

  (* Target PDF conformance profile for static validation. *)
  datatype profile =
      ProfilePdf1_7 (* PDF 1.7 (ISO 32000-1) structural conformance. *)
    | ProfilePdf2_0 (* PDF 2.0 (ISO 32000-2:2020) structural and deprecation checks. *)
    | ProfilePdfA4  (* PDF/A-4 (ISO 19005-4:2020) archival conformance over PDF 2.0. *)

  (* Severity level of a validation diagnostic finding. *)
  datatype severity =
      SeverityError   (* Conformance violation that causes `isValid` to return `false`. *)
    | SeverityWarning (* Non-fatal deprecation or compatibility notice. *)

  (* A structured validation finding with severity, machine-readable code, optional object reference, and message. *)
  type diagnostic = {
    severity : severity,
    code : string,
    objRef : PdfCos.obj_ref option,
    message : string
  }

  (* ---- Validation entry points ---- *)

  (* `validate prof doc` checks `doc` against `prof` and returns all diagnostics in deterministic order.

     Example: `let val (d, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4) in List.null (validate ProfilePdf2_0 d) end` *)
  val validate : profile -> Pdf.document -> diagnostic list

  (* `isValid prof doc` is `true` iff `validate prof doc` produces zero `SeverityError` diagnostics.

     Example: `let val (d, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4) in isValid ProfilePdf2_0 d andalso not (isValid ProfilePdfA4 d) end` *)
  val isValid : profile -> Pdf.document -> bool
end
