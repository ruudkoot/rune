(* Shared spreadsheet formula lexer, parser, AST, dialect converter, relative
   address shifter, dependency extractor, and pure-SML evaluator for both
   ECMA-376 SpreadsheetML (`ExcelA1`) and OASIS OpenFormula (`OpenFormula`).

   Cell coordinates use canonical 0-based indices (`col = 0` is `"A"`,
   `row = 0` is row `1`), eliminating the 0-based vs 1-based drift between
   `lib/ooxml` and `lib/odf`.

   Area: Data formats *)
signature FORMULA =
sig
  (* Concrete formula syntax dialect. *)
  datatype dialect = ExcelA1 | OpenFormula

  (* Spreadsheet date-serial epoch convention. *)
  datatype date_epoch =
      EpochExcel1900       (* 1899-12-31 with Lotus 1900-02-29 leap-year bug *)
    | EpochExcel1904       (* 1904-01-01 *)
    | EpochNullDate of CivilDate.t  (* ODF `<table:null-date>`, e.g. 1899-12-30 *)

  (* A canonical 0-based worksheet cell coordinate (`col >= 0`, `row >= 0`). *)
  type cell_ref = {
    col : int,
    row : int,
    colAbs : bool,
    rowAbs : bool
  }

  (* Worksheet cell, range, 3D sheet range, full row/column, or structured table reference. *)
  datatype area_ref =
      SingleCell of {sheet : string option, sheetAbs : bool, endSheet : string option, cell : cell_ref}
    | CellRange of {sheet : string option, sheetAbs : bool, endSheet : string option, topLeft : cell_ref, bottomRight : cell_ref}
    | ColRange of {sheet : string option, col1 : int, abs1 : bool, col2 : int, abs2 : bool}
    | RowRange of {sheet : string option, row1 : int, abs1 : bool, row2 : int, abs2 : bool}
    | StructRef of {table : string option, spec : string}

  (* Standard spreadsheet evaluation errors. *)
  datatype formula_error =
      ErrNull | ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA
    | ErrGettingData | ErrSpill | ErrCalc | ErrCode of int

  (* Runtime value produced by formula evaluation. *)
  datatype value =
      VEmpty
    | VNum of real
    | VStr of string
    | VBool of bool
    | VErr of formula_error
    | VArray of value list list

  (* Dialect-independent spreadsheet formula abstract syntax tree. *)
  datatype expr =
      ENum of real
    | EStr of string
    | EBool of bool
    | EErr of formula_error
    | ERef of area_ref
    | EName of {sheet : string option, name : string}
    | EArray of expr list list
    | EUnary of string * expr
    | EBinary of string * expr * expr
    | EPostfix of string * expr
    | ECall of string * expr list
    | EMissingArg

  (* Raised on lexical or syntactic formula errors. *)
  exception FormulaError of {offset : int, message : string}

  (* Pure evaluation context for `eval`. *)
  type eval_env = {
    currentSheet : string,
    currentCell : {row : int, col : int},
    dateEpoch : date_epoch,
    resolveCell : string * int * int -> value,
    resolveName : string option * string -> expr option,
    resolveStructRef : string option * string -> value option
  }

  (* Standard ODF default null-date epoch (`1899-12-30`, no Lotus 1900 bug). *)
  val odfDefaultEpoch : date_epoch

  (* `colToLetters col` converts 0-based column index `col` to letters (`0 -> "A"`, `26 -> "AA"`).

     Example: `Formula.colToLetters 0 = "A" andalso Formula.colToLetters 26 = "AA"` *)
  val colToLetters : int -> string

  (* `lettersToCol s` parses column letters into a 0-based column index.

     Example: `Formula.lettersToCol "AA" = SOME 26` *)
  val lettersToCol : string -> int option

  (* `parseA1 s` parses an A1 cell reference into a 0-based `cell_ref`. *)
  val parseA1 : string -> cell_ref option

  (* `formatA1 ref` formats a 0-based `cell_ref` in A1 notation. *)
  val formatA1 : cell_ref -> string

  (* `parseR1C1 {baseRow, baseCol} s` resolves an R1C1 reference relative to `(baseRow, baseCol)`. *)
  val parseR1C1 : {baseRow : int, baseCol : int} -> string -> cell_ref option

  (* `formatR1C1 {baseRow, baseCol} ref` formats `ref` in R1C1 notation. *)
  val formatR1C1 : {baseRow : int, baseCol : int} -> cell_ref -> string

  (* `parse dialect src` parses a formula in `dialect` (`ExcelA1` or `OpenFormula`).

     Example: `Formula.toString Formula.ExcelA1 (Formula.parse Formula.ExcelA1 "SUM(A1:A10) + 1") = "SUM(A1:A10)+1"` *)
  val parse : dialect -> string -> expr

  (* `toString dialect e` serializes `e` into canonical `dialect` syntax. *)
  val toString : dialect -> expr -> string

  (* `shift {dRow, dCol} e` translates all non-absolute cell references in `e` by `(dRow, dCol)`. *)
  val shift : {dRow : int, dCol : int} -> expr -> expr

  (* `referencedAreas e` returns all `area_ref`s referenced in `e`. *)
  val referencedAreas : expr -> area_ref list

  (* `dateToSerial epoch d` converts civil date `d` to a spreadsheet day serial under `epoch`. *)
  val dateToSerial : date_epoch -> CivilDate.t -> real

  (* `serialToDate epoch serial` converts a spreadsheet day serial back to a civil date. *)
  val serialToDate : date_epoch -> real -> CivilDate.t

  (* `eval env e` evaluates `e` under `env`. *)
  val eval : eval_env -> expr -> value

  (* `errorToString err` formats `err` as `"#DIV/0!"`, `"#N/A"`, etc.

     Example: `Formula.errorToString Formula.ErrDiv0 = "#DIV/0!"` *)
  val errorToString : formula_error -> string

  (* `parseError s` parses a spreadsheet error literal. *)
  val parseError : string -> formula_error option
end
