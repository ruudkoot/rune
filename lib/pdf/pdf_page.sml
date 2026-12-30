(* Typed PDF page geometry, content-stream, and annotation representation. *)

structure PdfPageInternal :>
sig
  type box = {llx : real, lly : real, urx : real, ury : real}

  datatype annotation =
      LinkUri of {rect : box, uri : string}
    | LinkPage of {rect : box, targetPage : int, targetY : real option}
    | RawAnnot of PdfCos.obj_ref

  type page

  val a4 : box
  val a3 : box
  val letter : box
  val legal : box

  val make : {
    pageRef : PdfCos.obj_ref,
    mediaBox : box,
    cropBox : box option,
    rotation : int,
    contents : Word8Vector.vector,
    annotations : annotation list,
    inheritedResources : (string * PdfCos.obj) list option
  } -> page

  val mediaBox : page -> box
  val cropBox : page -> box option
  val rotation : page -> int
  val withMediaBox : box -> page -> page
  val withCropBox : box option -> page -> page
  val withRotation : int -> page -> page
  val contentBytes : page -> Word8Vector.vector
  val parseContents : page -> PdfContent.op_code list
  val withContents : PdfContent.op_code list -> page -> page
  val withRawContents : Word8Vector.vector -> page -> page
  val appendOps : PdfContent.op_code list -> page -> page
  val annotations : page -> annotation list
  val withAnnotations : annotation list -> page -> page
  val pageRef : page -> PdfCos.obj_ref
  val inheritedResources : page -> (string * PdfCos.obj) list option

  val isBoxDirty : page -> bool
  val isCropDirty : page -> bool
  val isRotDirty : page -> bool
  val isContentsDirty : page -> bool
  val isAnnotsDirty : page -> bool
  val clearDirty : page -> page

  val boxToObj : box -> PdfCos.obj
  val objToBox : PdfCos.store * PdfCos.obj -> box option
  val objToBoxMax : int * PdfCos.store * PdfCos.obj -> box option
end =
struct
  type box = {llx : real, lly : real, urx : real, ury : real}

  datatype annotation =
      LinkUri of {rect : box, uri : string}
    | LinkPage of {rect : box, targetPage : int, targetY : real option}
    | RawAnnot of PdfCos.obj_ref

  type page = {
    pageRef : PdfCos.obj_ref,
    mediaBox : box,
    cropBox : box option,
    rotation : int,
    contents : Word8Vector.vector,
    annotations : annotation list,
    inheritedResources : (string * PdfCos.obj) list option,
    boxDirty : bool,
    cropDirty : bool,
    rotDirty : bool,
    contentsDirty : bool,
    annotsDirty : bool
  }

  val a4     : box = {llx = 0.0, lly = 0.0, urx = 595.28, ury = 841.89}
  val a3     : box = {llx = 0.0, lly = 0.0, urx = 841.89, ury = 1190.55}
  val letter : box = {llx = 0.0, lly = 0.0, urx = 612.0,  ury = 792.0}
  val legal  : box = {llx = 0.0, lly = 0.0, urx = 612.0,  ury = 1008.0}

  fun normRot (deg : int) : int =
    ((deg mod 360) + 360) mod 360

  fun make {pageRef, mediaBox, cropBox, rotation, contents, annotations, inheritedResources} : page = {
    pageRef = pageRef,
    mediaBox = mediaBox,
    cropBox = cropBox,
    rotation = normRot rotation,
    contents = contents,
    annotations = annotations,
    inheritedResources = inheritedResources,
    boxDirty = false,
    cropDirty = false,
    rotDirty = false,
    contentsDirty = false,
    annotsDirty = false
  }

  fun mediaBox (p : page) = #mediaBox p
  fun cropBox (p : page) = #cropBox p
  fun rotation (p : page) = #rotation p
  fun contentBytes (p : page) = #contents p
  fun annotations (p : page) = #annotations p
  fun pageRef (p : page) = #pageRef p
  fun inheritedResources (p : page) = #inheritedResources p

  fun isBoxDirty (p : page) = #boxDirty p
  fun isCropDirty (p : page) = #cropDirty p
  fun isRotDirty (p : page) = #rotDirty p
  fun isContentsDirty (p : page) = #contentsDirty p
  fun isAnnotsDirty (p : page) = #annotsDirty p

  fun clearDirty (p : page) : page = {
    pageRef = #pageRef p,
    mediaBox = #mediaBox p,
    cropBox = #cropBox p,
    rotation = #rotation p,
    contents = #contents p,
    annotations = #annotations p,
    inheritedResources = #inheritedResources p,
    boxDirty = false,
    cropDirty = false,
    rotDirty = false,
    contentsDirty = false,
    annotsDirty = false
  }

  fun withMediaBox (b : box) (p : page) : page = {
    pageRef = #pageRef p,
    mediaBox = b,
    cropBox = #cropBox p,
    rotation = #rotation p,
    contents = #contents p,
    annotations = #annotations p,
    inheritedResources = #inheritedResources p,
    boxDirty = true,
    cropDirty = #cropDirty p,
    rotDirty = #rotDirty p,
    contentsDirty = #contentsDirty p,
    annotsDirty = #annotsDirty p
  }

  fun withCropBox (cb : box option) (p : page) : page = {
    pageRef = #pageRef p,
    mediaBox = #mediaBox p,
    cropBox = cb,
    rotation = #rotation p,
    contents = #contents p,
    annotations = #annotations p,
    inheritedResources = #inheritedResources p,
    boxDirty = #boxDirty p,
    cropDirty = true,
    rotDirty = #rotDirty p,
    contentsDirty = #contentsDirty p,
    annotsDirty = #annotsDirty p
  }

  fun withRotation (deg : int) (p : page) : page = {
    pageRef = #pageRef p,
    mediaBox = #mediaBox p,
    cropBox = #cropBox p,
    rotation = normRot deg,
    contents = #contents p,
    annotations = #annotations p,
    inheritedResources = #inheritedResources p,
    boxDirty = #boxDirty p,
    cropDirty = #cropDirty p,
    rotDirty = true,
    contentsDirty = #contentsDirty p,
    annotsDirty = #annotsDirty p
  }

  fun parseContents (p : page) : PdfContent.op_code list =
    PdfContent.parse (#contents p)

  fun withRawContents (raw : Word8Vector.vector) (p : page) : page = {
    pageRef = #pageRef p,
    mediaBox = #mediaBox p,
    cropBox = #cropBox p,
    rotation = #rotation p,
    contents = raw,
    annotations = #annotations p,
    inheritedResources = #inheritedResources p,
    boxDirty = #boxDirty p,
    cropDirty = #cropDirty p,
    rotDirty = #rotDirty p,
    contentsDirty = true,
    annotsDirty = #annotsDirty p
  }

  fun withContents (ops : PdfContent.op_code list) (p : page) : page =
    withRawContents (PdfContent.serialize ops) p

  fun appendOps (ops : PdfContent.op_code list) (p : page) : page =
    let
      val addBytes = PdfContent.serialize ops
      val cur = #contents p
      val combined =
        if Word8Vector.length cur = 0 then addBytes
        else if Word8Vector.length addBytes = 0 then cur
        else Word8Vector.concat [cur, Byte.stringToBytes "\n", addBytes]
    in
      withRawContents combined p
    end

  fun withAnnotations (anns : annotation list) (p : page) : page = {
    pageRef = #pageRef p,
    mediaBox = #mediaBox p,
    cropBox = #cropBox p,
    rotation = #rotation p,
    contents = #contents p,
    annotations = anns,
    inheritedResources = #inheritedResources p,
    boxDirty = #boxDirty p,
    cropDirty = #cropDirty p,
    rotDirty = #rotDirty p,
    contentsDirty = #contentsDirty p,
    annotsDirty = true
  }

  fun boxToObj ({llx, lly, urx, ury} : box) : PdfCos.obj =
    PdfCos.Array (Vector.fromList [
      PdfCos.Real llx, PdfCos.Real lly, PdfCos.Real urx, PdfCos.Real ury
    ])

  fun objToBoxMax (maxDepth : int, st : PdfCos.store, ob : PdfCos.obj) : box option =
    case PdfCos.resolveMax maxDepth (st, ob) of
      PdfCos.Array arr =>
        if Vector.length arr = 4 then
          let
            fun numAt i = PdfCos.asReal (PdfCos.resolveMax maxDepth (st, Vector.sub (arr, i)))
          in
            case (numAt 0, numAt 1, numAt 2, numAt 3) of
              (SOME x0, SOME y0, SOME x1, SOME y1) =>
                if Real.isFinite x0 andalso Real.isFinite y0
                   andalso Real.isFinite x1 andalso Real.isFinite y1
                then SOME {llx = x0, lly = y0, urx = x1, ury = y1}
                else NONE
            | _ => NONE
          end
        else NONE
    | _ => NONE

  fun objToBox (st : PdfCos.store, ob : PdfCos.obj) : box option =
    objToBoxMax (64, st, ob)
end

(* Implements: PDF_PAGE *)
structure PdfPage : PDF_PAGE =
struct
  type box = PdfPageInternal.box
  datatype annotation = datatype PdfPageInternal.annotation
  type page = PdfPageInternal.page

  val a4 = PdfPageInternal.a4
  val a3 = PdfPageInternal.a3
  val letter = PdfPageInternal.letter
  val legal = PdfPageInternal.legal

  val mediaBox = PdfPageInternal.mediaBox
  val cropBox = PdfPageInternal.cropBox
  val rotation = PdfPageInternal.rotation
  val withMediaBox = PdfPageInternal.withMediaBox
  val withCropBox = PdfPageInternal.withCropBox
  val withRotation = PdfPageInternal.withRotation
  val contentBytes = PdfPageInternal.contentBytes
  val parseContents = PdfPageInternal.parseContents
  val withContents = PdfPageInternal.withContents
  val appendOps = PdfPageInternal.appendOps
  val annotations = PdfPageInternal.annotations
  val withAnnotations = PdfPageInternal.withAnnotations
  val pageRef = PdfPageInternal.pageRef
end
