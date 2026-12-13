(* ECMA-376 section 18.17 SpreadsheetML formula lexer, parser, AST,
   A1 <-> R1C1 reference codec, shared-formula relative shifter, dependency
   extractor, and pure-SML evaluator over `calendar`, `math`, and `finance`.

   Area: Data formats *)
signature OOXML_FORMULA =
sig
  (* A single worksheet cell coordinate (`col` 0-based `A=0..XFD=16383`, `row` 0-based `1=0..1048575`). *)
  type cell_ref = {
    col : int,
    row : int,
    colAbs : bool,
    rowAbs : bool
  }

  (* Worksheet cell, range, 3D sheet range, full row/column, or structured table reference. *)
  datatype area_ref =
      SingleCell of {sheet : string option, endSheet : string option, cell : cell_ref}
    | CellRange of {sheet : string option, endSheet : string option, topLeft : cell_ref, bottomRight : cell_ref}
    | ColRange of {sheet : string option, col1 : int, abs1 : bool, col2 : int, abs2 : bool}
    | RowRange of {sheet : string option, row1 : int, abs1 : bool, row2 : int, abs2 : bool}
    | StructRef of {table : string option, spec : string}

  (* Standard Excel / OOXML error literals. *)
  datatype excel_error =
      ErrNull | ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA
    | ErrGettingData | ErrSpill | ErrCalc

  (* Runtime value produced by formula evaluation. *)
  datatype value =
      VEmpty
    | VNum of real
    | VStr of string
    | VBool of bool
    | VErr of excel_error
    | VArray of value list list

  (* ECMA-376 section 18.17 formula abstract syntax tree. *)
  datatype expr =
      ENum of real
    | EStr of string
    | EBool of bool
    | EErr of excel_error
    | ERef of area_ref
    | EName of {sheet : string option, name : string}
    | EArray of expr list list
    | EUnary of string * expr
    | EBinary of string * expr * expr
    | EPostfix of string * expr
    | ECall of string * expr list
    | EMissingArg

  (* Raised on formula syntax errors. *)
  exception FormulaError of {offset : int, message : string}

  (* `colToLetters col` converts 0-based column index `col` to Excel letters (`0 -> "A"`, `26 -> "AA"`, `16383 -> "XFD"`).

     Example: `colToLetters 0 = "A" andalso colToLetters 26 = "AA" andalso colToLetters 16383 = "XFD"` *)
  val colToLetters : int -> string

  (* `lettersToCol s` parses Excel column letters to a 0-based column index.

     Example: `lettersToCol "XFD" = SOME 16383` *)
  val lettersToCol : string -> int option

  (* `parseA1 s` parses an A1 cell reference such as `"$B$12"` or `"AA1"`. *)
  val parseA1 : string -> cell_ref option

  (* `formatA1 ref` formats `ref` in A1 notation. *)
  val formatA1 : cell_ref -> string

  (* `parseR1C1 {baseRow, baseCol} s` resolves an R1C1 reference relative to `(baseRow, baseCol)`. *)
  val parseR1C1 : {baseRow : int, baseCol : int} -> string -> cell_ref option

  (* `formatR1C1 {baseRow, baseCol} ref` formats `ref` in R1C1 notation relative to `(baseRow, baseCol)`. *)
  val formatR1C1 : {baseRow : int, baseCol : int} -> cell_ref -> string

  (* `parse s` parses an ECMA-376 formula string (with or without leading `'='`) into `expr`.

     Example: `toString (parse "SUM(A1:A10) + 1") = "SUM(A1:A10)+1"` *)
  val parse : string -> expr

  (* `toString e` serializes `e` into a canonical Excel formula string (without leading `'='`). *)
  val toString : expr -> string

  (* `shift {dRow, dCol} e` translates all relative cell references in `e` by `(dRow, dCol)` (shared-formula expansion). *)
  val shift : {dRow : int, dCol : int} -> expr -> expr

  (* `referencedAreas e` returns all `area_ref`s referenced inside `e`. *)
  val referencedAreas : expr -> area_ref list

  (* Pure evaluation context for `eval`. *)
  type eval_env = {
    currentSheet : string,
    currentCell : {row : int, col : int},
    dateSystem : OoxmlNumFmt.date_system,
    resolveCell : string * int * int -> value,
    resolveName : string option * string -> expr option,
    resolveStructRef : string option * string -> value option
  }

  (* `eval env e` evaluates `e` under `env`. *)
  val eval : eval_env -> expr -> value

  (* `errorToString err` returns the Excel literal (`"#DIV/0!"`, `"#N/A"`, etc.). *)
  val errorToString : excel_error -> string

  (* `parseError s` parses an Excel error literal. *)
  val parseError : string -> excel_error option
end
