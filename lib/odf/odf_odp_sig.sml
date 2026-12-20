(* OASIS ODF Part 3 Presentations (`.odp`, `.otp`, `.fodp`) and Drawings
   (`.odg`, `.otg`, `.fodg`): `<draw:page>` reader, Master Pages, vector shapes
   via `OdfDraw`/`lib/svg`, speaker notes, SMIL transitions, RELAX-NG-valid
   creation, and lossless surgical editor.

   Area: Data formats *)
signature ODF_ODP =
sig
  (* An opened ODF presentation or drawing document. *)
  type deck

  (* A mutable surgical lossless edit session over an `.odp` or `.odg` document. *)
  type editor

  (* One parsed `<draw:page>` slide or drawing page. *)
  type page = {
    index : int,
    name : string,
    masterPageName : string option,
    layoutName : string option,
    shapes : OdfDraw.shape list,
    notes : string option,
    transition : string option
  }

  (* ---- Reading & Inspection ---- *)

  (* `fromPackage pkg` wraps an opened `OdfPackage.package` as a presentation/drawing deck. *)
  val fromPackage : OdfPackage.package -> deck

  (* `openBytes bv` opens an `.odp`/`.odg`/`.fodp`/`.fodg` deck from `bv`. *)
  val openBytes : Word8Vector.vector -> deck

  (* `openFile path` opens an `.odp`/`.odg`/`.fodp`/`.fodg` deck from `path`. *)
  val openFile : string -> deck

  (* `close d` closes the underlying package. *)
  val close : deck -> unit

  (* `packageOf d` returns the underlying `OdfPackage.package`. *)
  val packageOf : deck -> OdfPackage.package

  (* `isDrawing d` is `true` for `.odg`/`.fodg` graphics documents and `false` for `.odp`/`.fodp` presentations. *)
  val isDrawing : deck -> bool

  (* `styleSheet d` returns the combined `OdfStyle.style_sheet`. *)
  val styleSheet : deck -> OdfStyle.style_sheet

  (* `pages d` returns all `<draw:page>` slides or drawing pages in order. *)
  val pages : deck -> page list

  (* `pageCount d` returns the number of pages/slides. *)
  val pageCount : deck -> int

  (* `extractText d` extracts plain text across all pages/slides and speaker notes. *)
  val extractText : deck -> string

  (* `toPretty d` renders a readable deck summary as a `unit Pretty.doc`. *)
  val toPretty : deck -> unit Pretty.doc

  (* ---- Creation & Lossless Surgical Editor ---- *)

  (* `createPresentationEditor {version}` creates a new RELAX-NG-valid `.odp` presentation editor. *)
  val createPresentationEditor : {version : OdfNs.odf_version} -> editor

  (* `createDrawingEditor {version}` creates a new RELAX-NG-valid `.odg` drawing editor. *)
  val createDrawingEditor : {version : OdfNs.odf_version} -> editor

  (* `editDeck d` opens a lossless surgical editor over `d`. *)
  val editDeck : deck -> editor

  (* `editBytes bv` opens a surgical editor over raw `.odp`/`.odg` bytes `bv`. *)
  val editBytes : Word8Vector.vector -> editor

  (* `editFile path` opens a surgical editor over `.odp`/`.odg` file `path`. *)
  val editFile : string -> editor

  (* `closeEditor ed` closes the editor. *)
  val closeEditor : editor -> unit

  (* `packageEditor ed` returns the underlying `OdfPackage.editor`. *)
  val packageEditor : editor -> OdfPackage.editor

  (* `addBlankPage ed name` appends an empty `<draw:page>` and returns its 0-based index. *)
  val addBlankPage : editor -> string -> int

  (* `addTitleAndBodySlide ed {name, title, bullets, notes}` appends a title+body presentation slide and returns its 0-based index. *)
  val addTitleAndBodySlide : editor -> {name : string, title : string, bullets : string list, notes : string option} -> int

  (* `clonePage ed {pageIdx, newName}` clones 0-based page `pageIdx` and appends it as `newName`. *)
  val clonePage : editor -> {pageIdx : int, newName : string} -> int

  (* `removePage ed pageIdx` removes 0-based page `pageIdx`. *)
  val removePage : editor -> int -> bool

  (* `reorderPages ed newOrder` reorders pages by 0-based index permutation `newOrder`. *)
  val reorderPages : editor -> int list -> unit

  (* `setSlideNotes ed {pageIdx, notes}` sets speaker notes on 0-based slide `pageIdx`. *)
  val setSlideNotes : editor -> {pageIdx : int, notes : string} -> bool

  (* `replaceText ed {find, replace}` replaces all occurrences of `find` with `replace` across all pages. *)
  val replaceText : editor -> {find : string, replace : string} -> int

  (* `addRectShape ed {pageIdx, name, box, text}` appends a `<draw:rect>` shape onto `pageIdx`. *)
  val addRectShape : editor -> {pageIdx : int, name : string, box : OdfDraw.box_mm, text : string option} -> bool

  (* `addPathShape ed {pageIdx, name, box, viewBox, svgD}` appends a `<draw:path>` with `svg:d` onto `pageIdx`. *)
  val addPathShape : editor -> {pageIdx : int, name : string, box : OdfDraw.box_mm, viewBox : string, svgD : string} -> bool

  (* `addImage ed {pageIdx, box, bytes}` embeds PNG/JPEG/TIFF bytes under `Pictures/` and appends a `<draw:frame>` onto `pageIdx`. *)
  val addImage : editor -> {pageIdx : int, box : OdfDraw.box_mm, bytes : Word8Vector.vector} -> string option

  (* `commitToBytes opts ed` commits `ed` to `.odp`/`.odg` ZIP bytes. *)
  val commitToBytes : OdfPackage.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed path` writes `ed` to `path`. *)
  val commitToFile : OdfPackage.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed path` atomically replaces `path`. *)
  val commitAtomic : OdfPackage.write_options -> editor -> string -> unit

  (* `commitToFlatXml ed` serializes `ed` as Flat XML `.fodp`/`.fodg`. *)
  val commitToFlatXml : editor -> Xml.document
end
