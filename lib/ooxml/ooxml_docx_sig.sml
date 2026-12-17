(* ISO/IEC 29500-1 section 17 & Part 4 WordprocessingML (`.docx`, `.docm`,
   `.dotx`, `.dotm`) reader, style/numbering cascade resolver, creator, and
   lossless surgical updater (`editor`).

   Area: Data formats *)
signature OOXML_DOCX =
sig
  (* An open WordprocessingML document. *)
  type document

  (* Mutable lossless surgical editor for creating or updating `.docx`/`.docm` files. *)
  type editor

  (* Run formatting properties (`w:rPr`). *)
  type run_props = {
    styleId : string option,
    bold : bool option,
    italic : bool option,
    underline : string option,
    strike : bool option,
    smallCaps : bool option,
    allCaps : bool option,
    vanish : bool option,
    fontAscii : string option,
    fontHAnsi : string option,
    fontEastAsia : string option,
    fontCs : string option,
    sizeHalfPt : int option,
    color : string option,
    highlight : string option,
    vertAlign : string option,
    lang : string option,
    rtl : bool option,
    raw : Xml.element option
  }

  (* Default empty `run_props` record with all fields `NONE`. *)
  val emptyRunProps : run_props

  (* One child item inside a WordprocessingML run (`w:r`). *)
  datatype run_item =
      RText of string
    | RTab
    | RBreak of string
    | RCr
    | RSoftHyphen
    | RNoBreakHyphen
    | RSym of {font : string, charHex : string}
    | RDrawing of OoxmlDrawing.word_drawing
    | RPict of OoxmlDrawing.vml_shape
    | RFootnoteRef of int
    | REndnoteRef of int
    | RCommentRef of int
    | RFldChar of {kind : string, dirty : bool}
    | RInstrText of string
    | RDelText of string
    | RPageNum
    | RRaw of Xml.element

  (* A WordprocessingML run (`w:r`). *)
  type run = {
    props : run_props,
    items : run_item list,
    raw : Xml.element option
  }

  (* Inline child inside a WordprocessingML paragraph (`w:p`). *)
  datatype inline_node =
      IRun of run
    | IHyperlink of {relId : string option, anchor : string option, tooltip : string option, children : inline_node list, raw : Xml.element option}
    | ISimpleField of {instr : string, children : inline_node list, raw : Xml.element option}
    | IMath of OoxmlMath.math_expr
    | IBookmarkStart of {id : int, name : string}
    | IBookmarkEnd of int
    | ICommentRangeStart of int
    | ICommentRangeEnd of int
    | IIns of {id : int, author : string, date : string option, children : inline_node list}
    | IDel of {id : int, author : string, date : string option, children : inline_node list}
    | ISdtInline of {tag : string option, alias : string option, xpathBinding : string option, children : inline_node list, raw : Xml.element option}
    | IRaw of Xml.element

  (* Paragraph formatting properties (`w:pPr`). *)
  type para_props = {
    styleId : string option,
    align : string option,
    outlineLvl : int option,
    numId : int option,
    ilvl : int option,
    spaceBeforeTwip : int option,
    spaceAfterTwip : int option,
    lineSpacingTwip : int option,
    indentLeftTwip : int option,
    indentRightTwip : int option,
    indentFirstLineTwip : int option,
    keepNext : bool option,
    keepLines : bool option,
    pageBreakBefore : bool option,
    bidi : bool option,
    raw : Xml.element option
  }

  (* Default empty `para_props` record with all fields `NONE`. *)
  val emptyParaProps : para_props

  (* A WordprocessingML paragraph (`w:p`). *)
  type paragraph = {
    props : para_props,
    inlines : inline_node list,
    raw : Xml.element option
  }

  (* Parameterized table cell record (`SML '97` forbids `withtype` inside signatures). *)
  type 'b table_cell_data = {
    gridSpan : int,
    vMerge : string option,
    widthTwip : int option,
    blocks : 'b list,
    raw : Xml.element option
  }

  (* Parameterized table row record. *)
  type 'b table_row_data = {
    isHeader : bool,
    cantSplit : bool,
    cells : 'b table_cell_data list,
    raw : Xml.element option
  }

  (* Parameterized table record. *)
  type 'b table_data = {
    styleId : string option,
    gridColsTwip : int list,
    rows : 'b table_row_data list,
    raw : Xml.element option
  }

  (* Block-level element inside a WordprocessingML body, table cell, header, footer, or note. *)
  datatype block =
      BParagraph of paragraph
    | BTable of block table_data
    | BSdtBlock of {tag : string option, alias : string option, xpathBinding : string option, blocks : block list, raw : Xml.element option}
    | BRaw of Xml.element

  (* A WordprocessingML table cell (`w:tc`). *)
  type table_cell = block table_cell_data
  (* A WordprocessingML table row (`w:tr`). *)
  type table_row = block table_row_data
  (* A WordprocessingML table (`w:tbl`). *)
  type table = block table_data

  (* Page section properties (`w:sectPr`). *)
  type section_props = {
    pageWidthTwip : int,
    pageHeightTwip : int,
    landscape : bool,
    marginTopTwip : int,
    marginBottomTwip : int,
    marginLeftTwip : int,
    marginRightTwip : int,
    differentFirstPage : bool,
    headerRels : (string * string) list,
    footerRels : (string * string) list,
    raw : Xml.element option
  }

  (* Comment or Office 365 threaded comment (`word/comments.xml` and extended comments). *)
  type comment = {
    id : int,
    author : string,
    initials : string option,
    date : DateTime.instant option,
    paraId : string option,
    parentParaId : string option,
    resolved : bool,
    blocks : block list
  }

  (* Footnote or endnote (`word/footnotes.xml` / `word/endnotes.xml`). *)
  type note = {id : int, noteType : string option, blocks : block list}

  (* Style definition from `word/styles.xml`. *)
  type style_def = {
    id : string,
    kind : string,
    name : string option,
    basedOn : string option,
    isDefault : bool,
    pPr : para_props option,
    rPr : run_props option
  }

  (* ---- Opening & Inspection ---- *)

  (* `fromPackage pkg` wraps an open OPC package as a WordprocessingML document. *)
  val fromPackage : Opc.package -> document
  (* `openBytes data` opens a `.docx`/`.docm` document from raw ZIP bytes. *)
  val openBytes : Word8Vector.vector -> document
  (* `openFile path` opens a `.docx`/`.docm` document from disk. *)
  val openFile : string -> document
  (* `close doc` closes any owned underlying package handle. *)
  val close : document -> unit
  (* `packageOf doc` returns the underlying `Opc.package`. *)
  val packageOf : document -> Opc.package
  (* `conformanceOf doc` returns whether `doc` is `Strict` or `Transitional`. *)
  val conformanceOf : document -> OoxmlNs.conformance

  (* `bodyBlocks doc` returns all top-level block elements in `w:body`. *)
  val bodyBlocks : document -> block list
  (* `finalSection doc` returns the trailing document `w:sectPr` page layout. *)
  val finalSection : document -> section_props
  (* `styles doc` returns all style definitions parsed from `word/styles.xml`. *)
  val styles : document -> style_def list
  (* `resolveParaProps doc p` resolves effective paragraph properties through the style cascade. *)
  val resolveParaProps : document -> paragraph -> para_props
  (* `resolveRunProps doc (p, r)` resolves effective run properties through character, paragraph, and default styles. *)
  val resolveRunProps : document -> paragraph * run -> run_props
  (* `resolveNumberLabel doc spec` formats the list counter label for `numId`/`ilvl`. *)
  val resolveNumberLabel : document -> {numId : int, ilvl : int, counters : int list} -> string option
  (* `headers doc` returns all linked `(kind, blocks)` headers for the final section. *)
  val headers : document -> (string * block list) list
  (* `footers doc` returns all linked `(kind, blocks)` footers for the final section. *)
  val footers : document -> (string * block list) list
  (* `footnotes doc` returns all footnotes from `word/footnotes.xml`. *)
  val footnotes : document -> note list
  (* `endnotes doc` returns all endnotes from `word/endnotes.xml`. *)
  val endnotes : document -> note list
  (* `comments doc` returns all comments and Office 365 threaded comments. *)
  val comments : document -> comment list
  (* `theme doc` parses the document theme if present. *)
  val theme : document -> OoxmlColor.theme option
  (* `charts doc` returns all DrawingML charts linked from the main document part. *)
  val charts : document -> (OpcUri.part_name * OoxmlChart.chart) list
  (* `hasMacros doc` is `true` iff a VBA macro project part is linked. *)
  val hasMacros : document -> bool

  (* `extractText doc` extracts readable plain text from all body paragraphs, tables, and math. *)
  val extractText : document -> string
  (* `toPretty doc` renders a human-readable document summary as a `unit Pretty.doc`. *)
  val toPretty : document -> unit Pretty.doc

  (* `simpleParagraph s` builds a plain unstyled paragraph containing text `s`. *)
  val simpleParagraph : string -> paragraph
  (* `styledParagraph spec` builds a paragraph with optional `styleId` and explicit `runs`. *)
  val styledParagraph : {styleId : string option, runs : run list} -> paragraph
  (* `simpleRun s` builds a plain unstyled text run containing `s`. *)
  val simpleRun : string -> run
  (* `simpleTable rows` builds a simple bordered table from string rows. *)
  val simpleTable : string list list -> table

  (* ---- From-Scratch Creation & Lossless Surgical Editor ---- *)

  (* `createEditor {conformance}` creates a fresh schema-valid WordprocessingML editor. *)
  val createEditor : {conformance : OoxmlNs.conformance} -> editor
  (* `editDocument doc` opens a lossless surgical edit session over `doc`. *)
  val editDocument : document -> editor
  (* `editBytes data` opens a lossless surgical edit session from raw `.docx` bytes. *)
  val editBytes : Word8Vector.vector -> editor
  (* `editFile path` opens a lossless surgical edit session over an on-disk `.docx` file. *)
  val editFile : string -> editor
  (* `closeEditor ed` releases any owned package handle. *)
  val closeEditor : editor -> unit
  (* `opcEditorOf ed` returns the underlying `Opc.editor` for properties, signing, or custom parts. *)
  val opcEditorOf : editor -> Opc.editor

  (* `appendParagraph ed p` appends `p` before the trailing `w:sectPr`. *)
  val appendParagraph : editor -> paragraph -> unit
  (* `insertParagraphAt ed (idx, p)` inserts `p` at 0-based body index `idx`. *)
  val insertParagraphAt : editor -> int * paragraph -> unit
  (* `appendTable ed t` appends table `t` before the trailing `w:sectPr`. *)
  val appendTable : editor -> table -> unit
  (* `setTableCellText ed spec` replaces the text of `(row, col)` in table `tableIndex`. *)
  val setTableCellText : editor -> {tableIndex : int, row : int, col : int, text : string} -> unit
  (* `replaceText ed {find, replace}` replaces all occurrences of `find` in text runs, returning the replacement count. *)
  val replaceText : editor -> {find : string, replace : string} -> int
  (* `fillMergeFields ed bindings` populates `MERGEFIELD` fields matching `bindings`, returning the count filled. *)
  val fillMergeFields : editor -> (string * string) list -> int
  (* `setSdtTextByTag ed {tag, text}` updates content controls tagged `tag`, returning the count updated. *)
  val setSdtTextByTag : editor -> {tag : string, text : string} -> int
  (* `addImage ed spec` embeds PNG/JPEG/TIFF bytes into `word/media/` and returns an inline `word_drawing`. *)
  val addImage : editor -> {bytes : Word8Vector.vector, name : string, descr : string, cx : OoxmlUnit.emu option, cy : OoxmlUnit.emu option} -> OoxmlDrawing.word_drawing
  (* `addComment ed spec` adds a comment to `word/comments.xml` and returns its allocated ID. *)
  val addComment : editor -> {author : string, initials : string option, date : DateTime.instant option, text : string} -> int
  (* `addFootnote ed text` adds a footnote to `word/footnotes.xml` and returns its allocated ID. *)
  val addFootnote : editor -> string -> int
  (* `setHeader ed {kind, blocks}` writes and links a section header (`"default"`, `"first"`, or `"even"`). *)
  val setHeader : editor -> {kind : string, blocks : block list} -> unit
  (* `setFooter ed {kind, blocks}` writes and links a section footer (`"default"`, `"first"`, or `"even"`). *)
  val setFooter : editor -> {kind : string, blocks : block list} -> unit
  (* `acceptAllRevisions ed` unwraps all `w:ins` and deletes all `w:del` tracked changes, returning the count. *)
  val acceptAllRevisions : editor -> int
  (* `rejectAllRevisions ed` deletes all `w:ins` and restores all `w:del` tracked changes, returning the count. *)
  val rejectAllRevisions : editor -> int

  (* `commitToBytes opts ed` writes the updated `.docx` package to a byte vector. *)
  val commitToBytes : Opc.write_options -> editor -> Word8Vector.vector
  (* `commitToFile opts ed path` writes the updated `.docx` package to `path`. *)
  val commitToFile : Opc.write_options -> editor -> string -> unit
  (* `commitAtomic opts ed path` atomically replaces `path` with the updated `.docx` package. *)
  val commitAtomic : Opc.write_options -> editor -> string -> unit
end
