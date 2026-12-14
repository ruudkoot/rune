(* PDF structural modification: merging, splitting, reordering, Form XObject
   imposition/stamping, and unreachable-object garbage collection.

   All structural edits preserve indirect resource sharing cleanly across
   remapped COS object stores without reference collisions, wrap stamped page
   content in balanced graphics-state `q ... Q` frames, and support mark-and-sweep
   garbage collection of unreachable indirect objects.

   Area: Graphics *)
signature PDF_EDIT =
sig
  (* ---- Types ---- *)

  (* Z-order placement for content-stream and Form XObject page stamping. *)
  datatype layer =
      Underlay (* Paint stamped content beneath existing page content. *)
    | Overlay  (* Paint stamped content on top of existing page content. *)

  (* ---- Document merging, splitting, reordering, and rotation ---- *)

  (* `merge docs` merges all pages of `docs` in order into a fresh document with collision-free remapped COS objects.

     Example: `let val (a, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4) val (b, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.letter) in Pdf.pageCount (merge [a, b]) = 2 end` *)
  val merge : Pdf.document list -> Pdf.document

  (* `extractPages (doc, indices)` builds a new document containing the 0-based pages listed in `indices`.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` if any index is out of bounds.

     Example: `let val (d1, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4) val (d2, _) = Pdf.addBlankPage (d1, PdfPage.letter) in Pdf.pageCount (extractPages (d2, [1])) = 1 end` *)
  val extractPages : Pdf.document * int list -> Pdf.document

  (* `reorderPages (doc, order)` permutes the pages of `doc` according to the 0-based permutation `order`.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` on out-of-range indices
     or `PdfCos.SyntaxError` if `order` is not a permutation of `0 .. pageCount doc - 1`. *)
  val reorderPages : Pdf.document * int list -> Pdf.document

  (* `rotatePages (doc, indices, deltaDeg)` adds `deltaDeg` degrees clockwise to each page in `indices`, normalized modulo 360.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` if any index is out of bounds.

     Example: `let val (d, i) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4) val d2 = rotatePages (d, [i], 90) in PdfPage.rotation (Pdf.getPage (d2, i)) = 90 end` *)
  val rotatePages : Pdf.document * int list * int -> Pdf.document

  (* ---- Form XObject imposition, stamping, and garbage collection ---- *)

  (* `pageToFormXObject (targetDoc, sourceDoc, pageIndex)` imports page `pageIndex` of `sourceDoc` into `targetDoc` as a `/Subtype /Form` XObject.

     Deep-copies the source page's effective resources and content stream into
     `targetDoc`, returning the updated document and the Form XObject reference.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` if `pageIndex` is out of bounds. *)
  val pageToFormXObject : Pdf.document * Pdf.document * int -> Pdf.document * PdfCos.obj_ref

  (* `stampPage {doc, pageIndex, layer, ops}` stamps graphics operators `ops` under or over page `pageIndex`.

     Wraps existing page content and stamped operators in balanced `q ... Q`
     graphics-state saves so neither leaks graphics state to the other.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` if `pageIndex` is out of bounds. *)
  val stampPage : {
    doc : Pdf.document,
    pageIndex : int,
    layer : layer,
    ops : PdfContent.op_code list
  } -> Pdf.document

  (* `stampFormXObject {doc, pageIndex, layer, formRef, transform}` paints Form XObject `formRef` onto page `pageIndex` under `transform`.

     Registers a unique `/FmN` XObject resource on the target page and stamps
     `q <transform> cm /FmN Do Q` in the requested `layer`.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` if `pageIndex` is out of bounds or `formRef` is absent. *)
  val stampFormXObject : {
    doc : Pdf.document,
    pageIndex : int,
    layer : layer,
    formRef : PdfCos.obj_ref,
    transform : Geom2d.matrix
  } -> Pdf.document

  (* `gcUnreachable doc` removes all indirect COS objects not reachable from the catalog or trailer `/Info` of `doc`. *)
  val gcUnreachable : Pdf.document -> Pdf.document
end
