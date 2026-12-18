(* ISO/IEC 29500-1 section 19 & Part 4 PresentationML (`.pptx`, `.pptm`,
   `.potx`, `.potm`, `.ppsx`, `.ppsm`) reader with 3-tier Master -> Layout ->
   Slide placeholder inheritance, creator, and lossless surgical updater.

   Area: Data formats *)
signature OOXML_PPTX =
sig
  (* An open PresentationML deck. *)
  type presentation

  (* Mutable lossless surgical presentation editor. *)
  type editor

  (* Placeholder binding (`p:ph`) matching across Slide -> Layout -> Master. *)
  type placeholder_ref = {
    phType : string option,
    idx : int option
  }

  (* One shape on a slide, layout, or master with optional placeholder binding. *)
  type slide_shape = {
    placeholder : placeholder_ref option,
    node : OoxmlDrawing.shape_node
  }

  (* Slide transition (`p:transition`, including Office 365 `p159:morph`). *)
  type slide_transition = {
    kind : string,
    speed : string option,
    advanceOnClick : bool,
    advanceAfterMs : int option,
    raw : Xml.element
  }

  (* Slide comment (`ppt/comments/commentN.xml`). *)
  type slide_comment = {
    authorId : int,
    authorName : string option,
    text : string,
    date : DateTime.instant option
  }

  (* Slide Layout (`ppt/slideLayouts/slideLayoutN.xml`). *)
  type slide_layout = {
    partName : OpcUri.part_name,
    name : string,
    layoutType : string option,
    shapes : slide_shape list
  }

  (* Slide Master (`ppt/slideMasters/slideMasterN.xml`). *)
  type slide_master = {
    partName : OpcUri.part_name,
    theme : OoxmlColor.theme option,
    colorMap : OoxmlColor.color_map,
    layouts : slide_layout list,
    shapes : slide_shape list
  }

  (* One presentation slide (`ppt/slides/slideN.xml`). *)
  type slide = {
    index : int,
    slideId : int,
    partName : OpcUri.part_name,
    layoutPart : OpcUri.part_name option,
    hidden : bool,
    shapes : slide_shape list,
    notesText : string option,
    comments : slide_comment list,
    transition : slide_transition option,
    hasAnimations : bool
  }

  (* Standard widescreen 16:9 slide size (`12192000 x 6858000 EMU` = `13.333 x 7.5 in`). *)
  val size16x9 : {width : OoxmlUnit.emu, height : OoxmlUnit.emu}

  (* Standard 4:3 slide size (`9144000 x 6858000 EMU` = `10 x 7.5 in`). *)
  val size4x3 : {width : OoxmlUnit.emu, height : OoxmlUnit.emu}

  (* ---- Opening & Inspection ---- *)

  (* `fromPackage pkg` wraps an open OPC package as a PresentationML deck. *)
  val fromPackage : Opc.package -> presentation
  (* `openBytes data` opens a `.pptx`/`.pptm` deck from raw ZIP bytes. *)
  val openBytes : Word8Vector.vector -> presentation
  (* `openFile path` opens a `.pptx`/`.pptm` deck from disk. *)
  val openFile : string -> presentation
  (* `close pres` closes any owned underlying package handle. *)
  val close : presentation -> unit
  (* `packageOf pres` returns the underlying `Opc.package`. *)
  val packageOf : presentation -> Opc.package
  (* `conformanceOf pres` returns whether `pres` is `Strict` or `Transitional`. *)
  val conformanceOf : presentation -> OoxmlNs.conformance
  (* `slideSize pres` returns the deck slide dimensions in EMU. *)
  val slideSize : presentation -> {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu}
  (* `hasMacros pres` is `true` iff a VBA macro project part is linked. *)
  val hasMacros : presentation -> bool

  (* `masters pres` returns all slide masters with their themes, color maps, and layouts. *)
  val masters : presentation -> slide_master list
  (* `slides pres` returns all slides in presentation `sldIdLst` order. *)
  val slides : presentation -> slide list

  (* `resolveShapeXfrm (pres, sld, sh)` resolves effective shape geometry via Slide -> Layout -> Master inheritance. *)
  val resolveShapeXfrm : presentation * slide * slide_shape -> OoxmlDrawing.xfrm option
  (* `extractText pres` extracts readable plain text across all slides in presentation order. *)
  val extractText : presentation -> string
  (* `toPretty pres` renders a readable slide-deck overview as a `unit Pretty.doc`. *)
  val toPretty : presentation -> unit Pretty.doc

  (* ---- From-Scratch Creation & Lossless Surgical Editor ---- *)

  (* `createEditor spec` creates a fresh schema-valid PresentationML deck editor. *)
  val createEditor : {conformance : OoxmlNs.conformance, width : OoxmlUnit.emu, height : OoxmlUnit.emu} -> editor
  (* `editPresentation pres` opens a lossless surgical edit session over `pres`. *)
  val editPresentation : presentation -> editor
  (* `editBytes data` opens a lossless surgical edit session from raw `.pptx` bytes. *)
  val editBytes : Word8Vector.vector -> editor
  (* `editFile path` opens a lossless surgical edit session over an on-disk `.pptx` file. *)
  val editFile : string -> editor
  (* `closeEditor ed` releases any owned package handle. *)
  val closeEditor : editor -> unit
  (* `opcEditorOf ed` returns the underlying `Opc.editor`. *)
  val opcEditorOf : editor -> Opc.editor

  (* `addBlankSlide ed` appends a blank slide and returns its 0-based index. *)
  val addBlankSlide : editor -> int
  (* `addTitleAndBodySlide ed {title, body}` appends a title-and-content slide and returns its 0-based index. *)
  val addTitleAndBodySlide : editor -> {title : string, body : string list} -> int
  (* `cloneSlide ed idx` clones slide `idx` with a fresh unique `sldId` and returns the new slide index. *)
  val cloneSlide : editor -> int -> int
  (* `removeSlide ed idx` deletes slide `idx`, returning whether it existed. *)
  val removeSlide : editor -> int -> bool
  (* `reorderSlides ed perm` reorders slides according to 0-based index permutation `perm`. *)
  val reorderSlides : editor -> int list -> unit
  (* `setSlideNotes ed {slideIndex, notes}` creates or replaces the notes slide for `slideIndex`. *)
  val setSlideNotes : editor -> {slideIndex : int, notes : string} -> unit
  (* `replaceText ed {find, replace}` replaces all occurrences of `find` across slides, returning the replacement count. *)
  val replaceText : editor -> {find : string, replace : string} -> int
  (* `replaceSlidePlaceholder ed {slideIndex, phType, text}` replaces the text of placeholder `phType` on `slideIndex`. *)
  val replaceSlidePlaceholder : editor -> {slideIndex : int, phType : string, text : string} -> bool
  (* `addSlideImage ed spec` embeds PNG/JPEG/TIFF bytes into `ppt/media/` and places a picture shape on `slideIndex`. *)
  val addSlideImage : editor -> {slideIndex : int, bytes : Word8Vector.vector, name : string, xfrm : OoxmlDrawing.xfrm} -> unit

  (* `commitToBytes opts ed` writes the updated `.pptx` package to a byte vector. *)
  val commitToBytes : Opc.write_options -> editor -> Word8Vector.vector
  (* `commitToFile opts ed path` writes the updated `.pptx` package to `path`. *)
  val commitToFile : Opc.write_options -> editor -> string -> unit
  (* `commitAtomic opts ed path` atomically replaces `path` with the updated `.pptx` package. *)
  val commitAtomic : Opc.write_options -> editor -> string -> unit
end
