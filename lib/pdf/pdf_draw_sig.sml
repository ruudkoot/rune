(* Demand-loaded one-way vector Draw.scene -> PDF 2.0 exporter inside lib/pdf
   with subsetted OpenType Unicode font embedding and vector shading
   (lib/pdf -> lib/draw; future PDF rendering adds toDraw / rasterizePage).

   Area: Graphics *)
signature PDF_DRAW =
sig
  (* ---- Types ---- *)

  (* Configuration options controlling PDF version, XMP metadata, and text outline fallback. *)
  type options = {
    version : Pdf.version,
    title : string option,
    author : string option,
    embedOutlineFallback : bool
  }

  (* ---- Defaults and export entry points ---- *)

  (* Default PDF export options: `Pdf.Pdf2_0`, no title or author, `embedOutlineFallback = false`.

     Example: `#version defaultOptions = Pdf.Pdf2_0 andalso not (#embedOutlineFallback defaultOptions)` *)
  val defaultOptions : options

  (* `fromDraw (book, opts) sc` exports 2D vector scene `sc` into a single-page `Pdf.document`.

     Maps top-down point coordinates to PDF bottom-up user space and emits vector paths,
     shadings, extended graphics states, embedded images, and subsetted OpenType Unicode fonts.

     Raises: `PdfCos.PdfError` if scene dimensions are non-finite or non-positive.

     Example: `let val b = FontBook.default () val sc : Draw.scene = {widthPt = 100.0, heightPt = 80.0, background = SOME Color.white, root = Draw.Fill {contours = DrawPath.rect {minX = 10.0, minY = 10.0, maxX = 50.0, maxY = 40.0}, rule = Draw.NonZero, paint = Draw.Solid Color.black}} val d = fromDraw (b, defaultOptions) sc in Pdf.pageCount d = 1 andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 d end` *)
  val fromDraw : FontBook.t * options -> Draw.scene -> Pdf.document

  (* `fromDrawBytes (book, opts) sc` exports `sc` and serializes it to deterministic PDF bytes.

     Honors `#version opts` (`%PDF-2.0` or `%PDF-1.7`).

     Raises: `PdfCos.PdfError` if scene dimensions are non-finite or non-positive.

     Example: `let val b = FontBook.default () val sc : Draw.scene = {widthPt = 64.0, heightPt = 64.0, background = SOME Color.white, root = Draw.Empty} val bytes = fromDrawBytes (b, defaultOptions) sc in Pdf.pageCount (Pdf.parse bytes) = 1 end` *)
  val fromDrawBytes : FontBook.t * options -> Draw.scene -> Word8Vector.vector
end
