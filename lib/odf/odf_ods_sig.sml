(* OASIS ODF Part 3 Spreadsheets (`.ods`, `.ots`, `.fods`): all 8
   `office:value-type`s, bounded repetition defense, `<table:null-date>`,
   named expressions, OpenFormula evaluation with cycle detection,
   RELAX-NG-valid creation, and lossless surgical updating with automatic
   `table:number-rows-repeated` / `table:number-columns-repeated` splitting.

   Area: Data formats *)
signature ODF_ODS =
sig
  (* An opened ODF spreadsheet workbook. *)
  type workbook

  (* A mutable lossless surgical edit session over an ODF spreadsheet. *)
  type editor

  (* Typed ODF cell value covering all 8 `office:value-type` kinds. *)
  datatype cell_value =
      CellEmpty
    | CellFloat of real
    | CellPercentage of real
    | CellCurrency of {amount : real, currency : string}
    | CellDate of string
    | CellTime of DateTime.duration
    | CellBool of bool
    | CellString of string

  (* One parsed spreadsheet cell at 1-based `(row, col)`. *)
  type cell = {
    row : int,
    col : int,
    value : cell_value,
    formula : string option,
    displayText : string,
    styleName : string option,
    colSpan : int,
    rowSpan : int,
    annotation : string option
  }

  (* Sheet metadata summary. *)
  type sheet_info = {
    index : int,
    name : string,
    protected : bool
  }

  (* Named expression or named range (`<table:named-expressions>`). *)
  type named_expr = {
    name : string,
    expression : string,
    baseCell : string option
  }

  (* Limits protecting against 17-billion-cell repetition bombs. *)
  type read_limits = {
    maxExpandedCells : int,
    maxExpandedRows : int
  }

  (* Default safe spreadsheet expansion limits.

     Example: `#maxExpandedCells defaultReadLimits > 0` *)
  val defaultReadLimits : read_limits

  (* ---- Reading & Evaluation ---- *)

  (* `fromPackage pkg` wraps an opened `OdfPackage.package` as a workbook. *)
  val fromPackage : OdfPackage.package -> workbook

  (* `openBytes bv` opens an `.ods` or `.fods` workbook from `bv`. *)
  val openBytes : Word8Vector.vector -> workbook

  (* `openFile path` opens an `.ods` or `.fods` workbook from `path`. *)
  val openFile : string -> workbook

  (* `close wb` closes the underlying package. *)
  val close : workbook -> unit

  (* `packageOf wb` returns the underlying `OdfPackage.package`. *)
  val packageOf : workbook -> OdfPackage.package

  (* `nullDateOf wb` returns the workbook's `<table:null-date>` epoch (default `1899-12-30`). *)
  val nullDateOf : workbook -> CivilDate.t

  (* `sheets wb` returns metadata for all worksheets in order. *)
  val sheets : workbook -> sheet_info list

  (* `sheetNames wb` returns worksheet names in order. *)
  val sheetNames : workbook -> string list

  (* `namedExpressions wb` returns all workbook-level `<table:named-range>` and `<table:named-expression>` entries. *)
  val namedExpressions : workbook -> named_expr list

  (* `styleSheet wb` returns the combined `OdfStyle.style_sheet`. *)
  val styleSheet : workbook -> OdfStyle.style_sheet

  (* `dataStyles wb` returns the compiled `OdfDataStyle.registry`. *)
  val dataStyles : workbook -> OdfDataStyle.registry

  (* `readSheetCellsWith limits (wb, sheetName)` reads all non-empty cells of `sheetName` safely under `limits`. *)
  val readSheetCellsWith : read_limits -> workbook * string -> cell list

  (* `readSheetCells (wb, sheetName)` reads all non-empty cells of `sheetName` under `defaultReadLimits`. *)
  val readSheetCells : workbook * string -> cell list

  (* `readCell (wb, sheetName, row, col)` reads the cell at 1-based `(row, col)` (returning `NONE` if empty). *)
  val readCell : workbook * string * int * int -> cell option

  (* `evaluateCell (wb, sheetName, row, col)` evaluates the cell's OpenFormula (or returns its literal value) with cycle detection. *)
  val evaluateCell : workbook * string * int * int -> Formula.value

  (* `extractText wb` extracts tab/newline-separated plain text of all sheets. *)
  val extractText : workbook -> string

  (* `toPretty wb` renders a readable workbook summary as a `unit Pretty.doc`. *)
  val toPretty : workbook -> unit Pretty.doc

  (* ---- Creation & Lossless Surgical Editor ---- *)

  (* `createEditor {version}` creates a new RELAX-NG-valid ODF spreadsheet editor. *)
  val createEditor : {version : OdfNs.odf_version} -> editor

  (* `editWorkbook wb` opens a lossless surgical editor over `wb`. *)
  val editWorkbook : workbook -> editor

  (* `editBytes bv` opens a surgical editor over `.ods`/`.fods` bytes `bv`. *)
  val editBytes : Word8Vector.vector -> editor

  (* `editFile path` opens a surgical editor over `.ods`/`.fods` file `path`. *)
  val editFile : string -> editor

  (* `closeEditor ed` closes the editor. *)
  val closeEditor : editor -> unit

  (* `packageEditor ed` returns the underlying `OdfPackage.editor`. *)
  val packageEditor : editor -> OdfPackage.editor

  (* `addSheet ed name` appends a new empty worksheet named `name`. *)
  val addSheet : editor -> string -> unit

  (* `renameSheet ed {from, to}` renames worksheet `from` to `to`. *)
  val renameSheet : editor -> {from : string, to : string} -> bool

  (* `removeSheet ed name` deletes worksheet `name`. *)
  val removeSheet : editor -> string -> bool

  (* `setCell ed {sheet, row, col, value}` sets 1-based `(row, col)` to `value`, automatically splitting any repeated rows or columns. *)
  val setCell : editor -> {sheet : string, row : int, col : int, value : cell_value} -> unit

  (* `setFormula ed {sheet, row, col, formula, cachedValue}` sets an OpenFormula (`of:=...`) and optional cached value at `(row, col)`. *)
  val setFormula : editor -> {sheet : string, row : int, col : int, formula : string, cachedValue : cell_value option} -> unit

  (* `clearCell ed {sheet, row, col}` clears `(row, col)` to empty. *)
  val clearCell : editor -> {sheet : string, row : int, col : int} -> unit

  (* `addComment ed {sheet, row, col, creator, text}` attaches an `<office:annotation>` comment to `(row, col)`. *)
  val addComment : editor -> {sheet : string, row : int, col : int, creator : string, text : string} -> unit

  (* `setNamedRange ed {name, range, baseCell}` adds or updates a `<table:named-range>` entry. *)
  val setNamedRange : editor -> {name : string, range : string, baseCell : string} -> unit

  (* `recalculate ed` evaluates all OpenFormula cells across all sheets and refreshes their cached values and display text. *)
  val recalculate : editor -> int

  (* `commitToBytes opts ed` commits `ed` to ODF `.ods` bytes. *)
  val commitToBytes : OdfPackage.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed path` writes `ed` to `path`. *)
  val commitToFile : OdfPackage.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed path` atomically replaces `path`. *)
  val commitAtomic : OdfPackage.write_options -> editor -> string -> unit

  (* `commitToFlatXml ed` serializes `ed` as Flat XML `.fods`. *)
  val commitToFlatXml : editor -> Xml.document
end
