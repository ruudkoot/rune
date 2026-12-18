(* ISO/IEC 29500-1 section 18 & Part 4 SpreadsheetML (`.xlsx`, `.xlsm`,
   `.xltx`, `.xltm`) random-access reader, style/formula resolver, creator,
   and lossless surgical updater (`editor`).

   Area: Data formats *)
signature OOXML_XLSX =
sig
  (* An open SpreadsheetML workbook. *)
  type workbook

  (* Mutable lossless surgical workbook editor. *)
  type editor

  (* Worksheet visibility state (`sheet/@state`). *)
  datatype sheet_state = Visible | Hidden | VeryHidden

  (* Typed cell value. *)
  datatype cell_value =
      CEmpty
    | CNumber of real
    | CString of string
    | CBool of bool
    | CError of OoxmlFormula.excel_error
    | CDate of DateTime.plain

  (* Formula kind on `<c><f ...>`. *)
  datatype formula_kind =
      FNormal
    | FArray of string
    | FSharedMaster of {si : int, refRange : string}
    | FSharedRef of int
    | FDataTable of string

  (* Formula attached to a cell. *)
  type cell_formula = {
    text : string,
    kind : formula_kind
  }

  (* One worksheet cell (`row` and `col` are 0-based). *)
  type cell = {
    row : int,
    col : int,
    value : cell_value,
    styleIdx : int option,
    formula : cell_formula option,
    raw : Xml.element option
  }

  (* Metadata for one sheet or chartsheet in `xl/workbook.xml`. *)
  type sheet_info = {
    name : string,
    sheetId : int,
    relId : string,
    partName : OpcUri.part_name,
    state : sheet_state,
    isChartsheet : bool
  }

  (* Workbook- or sheet-scoped defined name (`definedName`). *)
  type defined_name = {
    name : string,
    formula : string,
    localSheetId : int option,
    hidden : bool
  }

  (* Structured Table / ListObject (`xl/tables/tableN.xml`). *)
  type table_def = {
    id : int,
    name : string,
    displayName : string,
    refRange : string,
    columns : string list,
    totalsRowShown : bool,
    styleName : string option
  }

  (* Legacy or Office 365 threaded worksheet comment. *)
  type comment_entry = {
    cellRef : string,
    author : string,
    text : string,
    isThreaded : bool,
    parentId : string option
  }

  (* Resolved cell style summary from `xl/styles.xml`. *)
  type cell_style = {
    numFmtId : int,
    numFmtCode : string option,
    fontName : string option,
    fontSizePt : real option,
    bold : bool,
    italic : bool,
    fontColor : OoxmlColor.color_spec option,
    fillColor : OoxmlColor.color_spec option,
    hAlign : string option,
    vAlign : string option,
    wrapText : bool
  }

  (* Default unstyled `cell_style`. *)
  val defaultCellStyle : cell_style

  (* ---- Opening & Inspection ---- *)

  (* `fromPackage pkg` wraps an open OPC package as a SpreadsheetML workbook. *)
  val fromPackage : Opc.package -> workbook
  (* `openBytes data` opens a `.xlsx`/`.xlsm` workbook from raw ZIP bytes. *)
  val openBytes : Word8Vector.vector -> workbook
  (* `openFile path` opens a `.xlsx`/`.xlsm` workbook from disk. *)
  val openFile : string -> workbook
  (* `close wb` closes any owned underlying package handle. *)
  val close : workbook -> unit
  (* `packageOf wb` returns the underlying `Opc.package`. *)
  val packageOf : workbook -> Opc.package
  (* `conformanceOf wb` returns whether `wb` is `Strict` or `Transitional`. *)
  val conformanceOf : workbook -> OoxmlNs.conformance
  (* `dateSystemOf wb` returns whether `wb` uses the 1900 or 1904 date system. *)
  val dateSystemOf : workbook -> OoxmlNumFmt.date_system
  (* `hasMacros wb` is `true` iff a VBA macro project part is linked. *)
  val hasMacros : workbook -> bool

  (* `sheets wb` returns all worksheets and chartsheets in workbook order. *)
  val sheets : workbook -> sheet_info list
  (* `findSheet (wb, name)` locates a sheet case-insensitively by `name`. *)
  val findSheet : workbook * string -> sheet_info option
  (* `definedNames wb` returns all workbook- and sheet-scoped defined names. *)
  val definedNames : workbook -> defined_name list
  (* `sharedStrings wb` returns the decoded `xl/sharedStrings.xml` table. *)
  val sharedStrings : workbook -> string vector
  (* `styleOf (wb, idx)` returns the resolved `cell_style` at `cellXfs` index `idx`. *)
  val styleOf : workbook * int -> cell_style option
  (* `theme wb` parses the workbook theme if present. *)
  val theme : workbook -> OoxmlColor.theme option

  (* `readSheetCells (wb, sh)` reads all cells of `sh`, expanding shared formulas. *)
  val readSheetCells : workbook * sheet_info -> cell list
  (* `readCell (wb, sh, pos)` reads the cell at 0-based `(row, col)` if present. *)
  val readCell : workbook * sheet_info * {row : int, col : int} -> cell option
  (* `formatCell wb c` formats cell `c` according to its number format and workbook date system. *)
  val formatCell : workbook -> cell -> string
  (* `mergedRanges (wb, sh)` returns all merged range references on `sh`. *)
  val mergedRanges : workbook * sheet_info -> string list
  (* `sheetTables (wb, sh)` returns all ListObject table definitions linked from `sh`. *)
  val sheetTables : workbook * sheet_info -> table_def list
  (* `sheetComments (wb, sh)` returns all legacy and threaded comments on `sh`. *)
  val sheetComments : workbook * sheet_info -> comment_entry list
  (* `sheetDrawings (wb, sh)` returns all DrawingML anchors linked from `sh`. *)
  val sheetDrawings : workbook * sheet_info -> OoxmlDrawing.sheet_anchor list
  (* `sheetCharts (wb, sh)` returns all DrawingML charts linked via drawings on `sh`. *)
  val sheetCharts : workbook * sheet_info -> (OpcUri.part_name * OoxmlChart.chart) list
  (* `pivotTableParts (wb, sh)` returns the OPC part names of any PivotTables linked from `sh`. *)
  val pivotTableParts : workbook * sheet_info -> OpcUri.part_name list

  (* `evaluateCell (wb, sheet, pos)` evaluates `(row, col)` on `sheet` via `OoxmlFormula` with cycle detection. *)
  val evaluateCell : workbook * string * {row : int, col : int} -> OoxmlFormula.value
  (* `toPretty wb` renders a readable workbook summary as a `unit Pretty.doc`. *)
  val toPretty : workbook -> unit Pretty.doc

  (* ---- From-Scratch Creation & Lossless Surgical Editor ---- *)

  (* `createEditor spec` creates a fresh schema-valid SpreadsheetML editor. *)
  val createEditor : {conformance : OoxmlNs.conformance, dateSystem : OoxmlNumFmt.date_system} -> editor
  (* `editWorkbook wb` opens a lossless surgical edit session over `wb`. *)
  val editWorkbook : workbook -> editor
  (* `editBytes data` opens a lossless surgical edit session from raw `.xlsx` bytes. *)
  val editBytes : Word8Vector.vector -> editor
  (* `editFile path` opens a lossless surgical edit session over an on-disk `.xlsx` file. *)
  val editFile : string -> editor
  (* `closeEditor ed` releases any owned package handle. *)
  val closeEditor : editor -> unit
  (* `opcEditorOf ed` returns the underlying `Opc.editor`. *)
  val opcEditorOf : editor -> Opc.editor

  (* `addSheet ed name` adds a new empty worksheet named `name`. *)
  val addSheet : editor -> string -> unit
  (* `renameSheet ed {from, to}` renames worksheet `from` to `to`. *)
  val renameSheet : editor -> {from : string, to : string} -> unit
  (* `removeSheet ed name` deletes worksheet `name`, returning whether it existed. *)
  val removeSheet : editor -> string -> bool
  (* `setCell ed spec` sets a cell value and optional style index on `sheet`. *)
  val setCell : editor -> {sheet : string, row : int, col : int, value : cell_value, styleIdx : int option} -> unit
  (* `setFormula ed spec` sets a cell formula with optional cached value and style index. *)
  val setFormula : editor -> {sheet : string, row : int, col : int, formula : string, cachedValue : cell_value option, styleIdx : int option} -> unit
  (* `clearCell ed spec` removes the cell at `(row, col)` on `sheet`. *)
  val clearCell : editor -> {sheet : string, row : int, col : int} -> unit
  (* `mergeCells ed {sheet, refRange}` appends a `<mergeCell>` range to `sheet`. *)
  val mergeCells : editor -> {sheet : string, refRange : string} -> unit
  (* `setDefinedName ed dn` inserts or replaces a defined name in `xl/workbook.xml`. *)
  val setDefinedName : editor -> defined_name -> unit
  (* `addStyle ed st` appends a cell style to `xl/styles.xml` and returns its `cellXfs` index. *)
  val addStyle : editor -> cell_style -> int
  (* `addComment ed spec` adds a worksheet comment part and relationship for `cellRef`. *)
  val addComment : editor -> {sheet : string, cellRef : string, author : string, text : string} -> unit
  (* `recalculate ed` evaluates all formulas via `OoxmlFormula` and updates their cached `<v>` values. *)
  val recalculate : editor -> unit

  (* `commitToBytes opts ed` writes the updated `.xlsx` package to a byte vector, invalidating any stale calculation chain. *)
  val commitToBytes : Opc.write_options -> editor -> Word8Vector.vector
  (* `commitToFile opts ed path` writes the updated `.xlsx` package to `path`. *)
  val commitToFile : Opc.write_options -> editor -> string -> unit
  (* `commitAtomic opts ed path` atomically replaces `path` with the updated `.xlsx` package. *)
  val commitAtomic : Opc.write_options -> editor -> string -> unit
end
