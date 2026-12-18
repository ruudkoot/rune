(* OASIS ODF Part 4 Recalculated Formula (OpenFormula `of:=...`) lexer, parser,
   AST, serializer, relative address shifter, Excel A1 syntax converter, and
   pure-SML evaluator with configurable `<table:null-date>`.

   Area: Data formats *)
signature ODF_FORMULA =
sig
  (* A 1-based cell reference with optional sheet name and absolute flags. *)
  type cell_ref = {
    sheet : string option,
    sheetAbs : bool,
    col : int,
    row : int,
    colAbs : bool,
    rowAbs : bool
  }

  (* Single cell or rectangular range reference. *)
  datatype area_ref =
      SingleCell of cell_ref
    | CellRange of {topLeft : cell_ref, bottomRight : cell_ref}

  (* OpenFormula evaluation error values. *)
  datatype formula_error =
      ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA | ErrNull | ErrCode of int

  (* OpenFormula runtime value. *)
  datatype value =
      VEmpty
    | VNum of real
    | VStr of string
    | VBool of bool
    | VErr of formula_error
    | VArray of value list list

  (* OpenFormula expression AST. *)
  datatype expr =
      ENum of real
    | EStr of string
    | EBool of bool
    | EErr of formula_error
    | ERef of area_ref
    | EName of string
    | EArray of expr list list
    | EUnary of string * expr
    | EBinary of string * expr * expr
    | EPostfix of string * expr
    | ECall of string * expr list
    | EMissingArg

  (* Raised on lexical or syntactic errors in OpenFormula or Excel A1 formulas. *)
  exception FormulaError of {offset : int, message : string}

  (* Evaluation environment with configurable ODF `<table:null-date>` (`1899-12-30` default, no Lotus bug). *)
  type eval_env = {
    currentSheet : string,
    currentCell : {row : int, col : int},
    nullDate : CivilDate.t,
    resolveCell : string * int * int -> value,
    resolveName : string -> expr option
  }

  (* ODF default null-date epoch (`1899-12-30`, no Lotus 1900 leap-year bug).

     Example: `CivilDate.toYmd defaultNullDate = {year = 1899, month = 12, day = 30}` *)
  val defaultNullDate : CivilDate.t

  (* `colToLetters col` converts 1-based column index to A1 letters (`1 -> "A"`, `27 -> "AA"`).

     Example: `colToLetters 1 = "A" andalso colToLetters 27 = "AA"` *)
  val colToLetters : int -> string

  (* `lettersToCol s` parses A1 column letters into a 1-based column index.

     Example: `lettersToCol "AA" = SOME 27` *)
  val lettersToCol : string -> int option

  (* `parse src` parses an OpenFormula string (with optional `of:=` or `=` prefix).

     Example: `case parse "of:=SUM([.A1:.A3])" of ECall ("SUM", [_]) => true | _ => false` *)
  val parse : string -> expr

  (* `toString e` serializes `e` into canonical OpenFormula syntax (`of:=...`).

     Example: `toString (parse "of:=SUM([.A1:.B2])") = "of:=SUM([.A1:.B2])"` *)
  val toString : expr -> string

  (* `toExcelA1 e` converts an OpenFormula AST into Excel A1 formula syntax (without leading `=`).

     Example: `toExcelA1 (parse "of:=SUM([.A1:.A5];10)") = "SUM(A1:A5,10)"` *)
  val toExcelA1 : expr -> string

  (* `fromExcelA1 src` parses an Excel A1 formula (with optional leading `=`) into an OpenFormula AST.

     Example: `toString (fromExcelA1 "SUM(A1:B2, 5)") = "of:=SUM([.A1:.B2];5)"` *)
  val fromExcelA1 : string -> expr

  (* `shift {dRow, dCol} e` shifts all non-absolute cell references in `e` by `(dRow, dCol)`. *)
  val shift : {dRow : int, dCol : int} -> expr -> expr

  (* `eval env e` evaluates OpenFormula expression `e` under `env`.

     Example: `case eval {currentSheet = "Sheet1", currentCell = {row = 1, col = 1}, nullDate = defaultNullDate, resolveCell = fn _ => VEmpty, resolveName = fn _ => NONE} (parse "of:=1+2*3") of VNum r => Real.== (r, 7.0) | _ => false` *)
  val eval : eval_env -> expr -> value

  (* `dateToSerial nullDate d` converts civil date `d` to an ODF day serial relative to `nullDate`. *)
  val dateToSerial : CivilDate.t -> CivilDate.t -> real

  (* `serialToDate nullDate serial` converts an ODF day serial back to a `CivilDate.t`. *)
  val serialToDate : CivilDate.t -> real -> CivilDate.t

  (* `errorToString e` formats a `formula_error` as `#DIV/0!`, `#VALUE!`, etc.

     Example: `errorToString ErrDiv0 = "#DIV/0!"` *)
  val errorToString : formula_error -> string
end
