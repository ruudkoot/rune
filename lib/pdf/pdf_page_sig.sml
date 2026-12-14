(* Typed PDF page geometry, resources, annotations, and content-stream access.

   Provides standard ISO/US page boxes (`a4`, `a3`, `letter`, `legal`),
   immutable page geometry and rotation modifiers, parsed and raw content-stream
   access, and typed link annotations (`LinkUri`, `LinkPage`, and `RawAnnot`).

   Area: Graphics *)
signature PDF_PAGE =
sig
  (* ---- Types ---- *)

  (* Axis-aligned PDF rectangle `[llx lly urx ury]` in default user-space points (`1/72` inch). *)
  type box = {llx : real, lly : real, urx : real, ury : real}

  (* A PDF page annotation, representing URI links, internal page links, or preserved raw COS annotations. *)
  datatype annotation =
      LinkUri of {rect : box, uri : string} (* External hyperlink annotation pointing to a URI string. *)
    | LinkPage of {rect : box, targetPage : int, targetY : real option} (* Internal document link to 0-based `targetPage` and optional Y coordinate. *)
    | RawAnnot of PdfCos.obj_ref (* Preserved indirect COS annotation dictionary reference. *)

  (* An immutable view of a single PDF page and its pending updates. *)
  type page

  (* ---- Standard page boxes ---- *)

  (* ISO 216 A4 portrait page box (`595.28 x 841.89` pt).

     Example: `Real.== (#urx a4, 595.28) andalso Real.== (#ury a4, 841.89)` *)
  val a4 : box

  (* ISO 216 A3 portrait page box (`841.89 x 1190.55` pt).

     Example: `Real.== (#urx a3, 841.89) andalso Real.== (#ury a3, 1190.55)` *)
  val a3 : box

  (* US Letter portrait page box (`612 x 792` pt).

     Example: `Real.== (#urx letter, 612.0) andalso Real.== (#ury letter, 792.0)` *)
  val letter : box

  (* US Legal portrait page box (`612 x 1008` pt).

     Example: `Real.== (#urx legal, 612.0) andalso Real.== (#ury legal, 1008.0)` *)
  val legal : box

  (* ---- Geometry, content streams, and annotations ---- *)

  (* `mediaBox p` returns the `/MediaBox` of page `p`. *)
  val mediaBox : page -> box

  (* `cropBox p` returns the `/CropBox` of page `p`, or `NONE` if unspecified. *)
  val cropBox : page -> box option

  (* `rotation p` returns the clockwise page rotation in degrees (`0`, `90`, `180`, or `270`). *)
  val rotation : page -> int

  (* `withMediaBox b p` returns a page copy with `/MediaBox` set to `b`. *)
  val withMediaBox : box -> page -> page

  (* `withCropBox cb p` returns a page copy with `/CropBox` set to `cb`. *)
  val withCropBox : box option -> page -> page

  (* `withRotation deg p` returns a page copy with `/Rotate` set to `deg` normalized modulo 360. *)
  val withRotation : int -> page -> page

  (* `contentBytes p` returns the decoded graphics content-stream bytes of page `p`. *)
  val contentBytes : page -> Word8Vector.vector

  (* `parseContents p` parses the content stream of page `p` into a `PdfContent.op_code` list.

     Raises: `PdfCos.PdfError` if the page content stream contains malformed syntax. *)
  val parseContents : page -> PdfContent.op_code list

  (* `withContents ops p` replaces the content stream of page `p` with serialized `ops`. *)
  val withContents : PdfContent.op_code list -> page -> page

  (* `appendOps ops p` appends serialized `ops` to the existing content stream of page `p`. *)
  val appendOps : PdfContent.op_code list -> page -> page

  (* `annotations p` returns the list of annotations attached to page `p`. *)
  val annotations : page -> annotation list

  (* `withAnnotations anns p` replaces the annotation list of page `p` with `anns`. *)
  val withAnnotations : annotation list -> page -> page

  (* `pageRef p` returns the indirect COS object reference of page `p` in its document store. *)
  val pageRef : page -> PdfCos.obj_ref
end
