(* OASIS ODF Part 3 Text Documents (`.odt`, `.ott`, `.fodt`, `.odm`):
   exact section 6.1.2 `<text:s>`/`<text:tab/>`/`<text:line-break/>` whitespace
   codec, rich block reader, RELAX-NG-valid creator, and preservation-first
   lossless surgical editor over `OdfPackage.editor`.

   Area: Data formats *)
signature ODF_ODT =
sig
  (* An opened ODF text document. *)
  type document

  (* A mutable surgical lossless edit session over an ODF text document. *)
  type editor

  (* One cell inside an ODF `<table:table>`. *)
  type table_cell = {
    text : string,
    colSpan : int,
    rowSpan : int,
    styleName : string option
  }

  (* Top-level block inside `<office:text>`. *)
  datatype block =
      Heading of {level : int, text : string, styleName : string option}
    | Paragraph of {text : string, styleName : string option}
    | ListBlock of {items : string list, styleName : string option}
    | TableBlock of {name : string option, rows : table_cell list list}
    | SectionBlock of {name : string, blocks : block list}
    | OtherBlock of Xml.element

  (* A parsed `<text:note>` footnote or endnote. *)
  type note = {
    id : string option,
    isEndnote : bool,
    citation : string option,
    text : string
  }

  (* A parsed `<office:annotation>` comment. *)
  type annotation = {
    creator : string option,
    date : string option,
    text : string
  }

  (* A parsed `<text:changed-region>` tracked change. *)
  type tracked_change = {
    id : string,
    kind : string,
    creator : string option,
    date : string option
  }

  (* `decodeWhitespaceNodes nodes` decodes ODF section 6.1.2 text nodes,
     `<text:s>`, `<text:tab/>`, and `<text:line-break/>` into plain text.

     Example: `decodeWhitespaceNodes (encodeWhitespaceNodes "a   b\tc\nd") = "a   b\tc\nd"` *)
  val decodeWhitespaceNodes : Xml.node list -> string

  (* `encodeWhitespaceNodes s` encodes plain text `s` into ODF section 6.1.2
     XML nodes using `<text:s text:c="..."/>`, `<text:tab/>`, and `<text:line-break/>`. *)
  val encodeWhitespaceNodes : string -> Xml.node list

  (* ---- Reading & Inspection ---- *)

  (* `fromPackage pkg` wraps an opened `OdfPackage.package` as a text document. *)
  val fromPackage : OdfPackage.package -> document

  (* `openBytes bv` opens an `.odt` or `.fodt` document from `bv`. *)
  val openBytes : Word8Vector.vector -> document

  (* `openFile path` opens an `.odt` or `.fodt` document from `path`. *)
  val openFile : string -> document

  (* `close doc` closes the underlying package. *)
  val close : document -> unit

  (* `packageOf doc` returns the underlying `OdfPackage.package`. *)
  val packageOf : document -> OdfPackage.package

  (* `styleSheet doc` returns the combined `OdfStyle.style_sheet`. *)
  val styleSheet : document -> OdfStyle.style_sheet

  (* `bodyBlocks doc` returns all top-level blocks in `<office:text>`. *)
  val bodyBlocks : document -> block list

  (* `headers doc` extracts plain text of master-page headers from styles.xml. *)
  val headers : document -> string list

  (* `footers doc` extracts plain text of master-page footers from styles.xml. *)
  val footers : document -> string list

  (* `notes doc` extracts all footnotes and endnotes in content.xml. *)
  val notes : document -> note list

  (* `annotations doc` extracts all `<office:annotation>` comments. *)
  val annotations : document -> annotation list

  (* `trackedChanges doc` extracts all `<text:changed-region>` records. *)
  val trackedChanges : document -> tracked_change list

  (* `userFields doc` returns all `(name, value)` pairs from `<text:user-field-decls>`. *)
  val userFields : document -> (string * string) list

  (* `extractText doc` extracts full document plain text in reading order. *)
  val extractText : document -> string

  (* `toPretty doc` renders a readable document summary as a `unit Pretty.doc`. *)
  val toPretty : document -> unit Pretty.doc

  (* ---- Creation & Lossless Surgical Editor ---- *)

  (* `createEditor {version}` creates a new RELAX-NG-valid ODF text document editor. *)
  val createEditor : {version : OdfNs.odf_version} -> editor

  (* `editDocument doc` opens a lossless surgical editor over `doc`. *)
  val editDocument : document -> editor

  (* `editBytes bv` opens a lossless surgical editor over raw `.odt`/`.fodt` bytes `bv`. *)
  val editBytes : Word8Vector.vector -> editor

  (* `editFile path` opens a lossless surgical editor over `.odt`/`.fodt` file `path`. *)
  val editFile : string -> editor

  (* `closeEditor ed` closes the editor. *)
  val closeEditor : editor -> unit

  (* `packageEditor ed` exposes the underlying `OdfPackage.editor` for metadata/signing/encryption. *)
  val packageEditor : editor -> OdfPackage.editor

  (* `appendHeading ed {level, text, styleName}` appends `<text:h>` to `<office:text>`. *)
  val appendHeading : editor -> {level : int, text : string, styleName : string option} -> unit

  (* `appendParagraph ed {text, styleName}` appends `<text:p>` with section 6.1.2 whitespace encoding. *)
  val appendParagraph : editor -> {text : string, styleName : string option} -> unit

  (* `appendList ed {items, styleName}` appends a `<text:list>` block. *)
  val appendList : editor -> {items : string list, styleName : string option} -> unit

  (* `appendTable ed {name, rows}` appends a `<table:table>` block. *)
  val appendTable : editor -> {name : string, rows : string list list} -> unit

  (* `setTableCellText ed {tableIdx, row, col, text}` surgically updates one cell (0-based) inside a table. *)
  val setTableCellText : editor -> {tableIdx : int, row : int, col : int, text : string} -> bool

  (* `replaceText ed {find, replace}` replaces all occurrences of `find` with `replace` across body paragraphs/headings/tables, returning replacement count. *)
  val replaceText : editor -> {find : string, replace : string} -> int

  (* `setUserField ed {name, value}` sets or adds a `<text:user-field-decl>` and updates matching `<text:user-field-get>` elements. *)
  val setUserField : editor -> {name : string, value : string} -> unit

  (* `addImage ed {bytes, widthMm, heightMm, caption}` embeds a PNG/JPEG/TIFF image under `Pictures/` and appends a `<draw:frame>` paragraph. *)
  val addImage : editor -> {bytes : Word8Vector.vector, widthMm : real option, heightMm : real option, caption : string option} -> string

  (* `addMath ed {formula, widthMm, heightMm}` embeds a MathML formula subdocument (`Object N/content.xml`) and appends a `<draw:frame>` paragraph. *)
  val addMath : editor -> {formula : OdfMath.mathml, widthMm : real, heightMm : real} -> string

  (* `addComment ed {creator, date, text}` appends an `<office:annotation>` comment paragraph. *)
  val addComment : editor -> {creator : string, date : string option, text : string} -> unit

  (* `addFootnote ed {id, citation, text}` appends a footnote inside a paragraph. *)
  val addFootnote : editor -> {id : string, citation : string, text : string} -> unit

  (* `setHeader ed text` sets the default master-page header text in styles.xml. *)
  val setHeader : editor -> string -> unit

  (* `setFooter ed text` sets the default master-page footer text in styles.xml. *)
  val setFooter : editor -> string -> unit

  (* `acceptAllRevisions ed` accepts all tracked insertions and removes tracked deletions, returning the count resolved. *)
  val acceptAllRevisions : editor -> int

  (* `rejectAllRevisions ed` removes tracked insertions and restores tracked deletions, returning the count resolved. *)
  val rejectAllRevisions : editor -> int

  (* `commitToBytes opts ed` commits `ed` to ODF `.odt` bytes. *)
  val commitToBytes : OdfPackage.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed path` writes `ed` to `path`. *)
  val commitToFile : OdfPackage.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed path` atomically replaces `path`. *)
  val commitAtomic : OdfPackage.write_options -> editor -> string -> unit

  (* `commitToFlatXml ed` serializes `ed` as Flat XML `.fodt`. *)
  val commitToFlatXml : editor -> Xml.document
end
