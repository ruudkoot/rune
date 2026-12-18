(* ECMA-376 section 18.17 SpreadsheetML formula lexer, parser, AST,
   A1 <-> R1C1 codec, shared-formula shifter, and pure-SML evaluator
   delegating to shared `lib/formula` (`Formula`).

   Implements: OOXML_FORMULA *)
structure OoxmlFormula :> OOXML_FORMULA =
struct
  type cell_ref = Formula.cell_ref

  datatype area_ref =
      SingleCell of {sheet : string option, endSheet : string option, cell : cell_ref}
    | CellRange of {sheet : string option, endSheet : string option, topLeft : cell_ref, bottomRight : cell_ref}
    | ColRange of {sheet : string option, col1 : int, abs1 : bool, col2 : int, abs2 : bool}
    | RowRange of {sheet : string option, row1 : int, abs1 : bool, row2 : int, abs2 : bool}
    | StructRef of {table : string option, spec : string}

  datatype excel_error =
      ErrNull | ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA
    | ErrGettingData | ErrSpill | ErrCalc

  datatype value =
      VEmpty
    | VNum of real
    | VStr of string
    | VBool of bool
    | VErr of excel_error
    | VArray of value list list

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

  exception FormulaError = Formula.FormulaError

  type eval_env = {
    currentSheet : string,
    currentCell : {row : int, col : int},
    dateSystem : OoxmlNumFmt.date_system,
    resolveCell : string * int * int -> value,
    resolveName : string option * string -> expr option,
    resolveStructRef : string option * string -> value option
  }

  val colToLetters = Formula.colToLetters
  val lettersToCol = Formula.lettersToCol
  val parseA1 = Formula.parseA1
  val formatA1 = Formula.formatA1
  val parseR1C1 = Formula.parseR1C1
  val formatR1C1 = Formula.formatR1C1

  fun toFormulaErr e =
    case e of
      ErrNull => Formula.ErrNull | ErrDiv0 => Formula.ErrDiv0
    | ErrValue => Formula.ErrValue | ErrRef => Formula.ErrRef
    | ErrName => Formula.ErrName | ErrNum => Formula.ErrNum
    | ErrNA => Formula.ErrNA | ErrGettingData => Formula.ErrGettingData
    | ErrSpill => Formula.ErrSpill | ErrCalc => Formula.ErrCalc

  fun fromFormulaErr e =
    case e of
      Formula.ErrNull => ErrNull | Formula.ErrDiv0 => ErrDiv0
    | Formula.ErrValue => ErrValue | Formula.ErrRef => ErrRef
    | Formula.ErrName => ErrName | Formula.ErrNum => ErrNum
    | Formula.ErrNA => ErrNA | Formula.ErrGettingData => ErrGettingData
    | Formula.ErrSpill => ErrSpill | Formula.ErrCalc => ErrCalc
    | Formula.ErrCode _ => ErrValue

  fun errorToString e = Formula.errorToString (toFormulaErr e)
  fun parseError s = Option.map fromFormulaErr (Formula.parseError s)

  fun toFormulaArea ar =
    case ar of
      SingleCell {sheet, endSheet, cell} =>
        Formula.SingleCell {sheet = sheet, sheetAbs = false, endSheet = endSheet, cell = cell}
    | CellRange {sheet, endSheet, topLeft, bottomRight} =>
        Formula.CellRange {sheet = sheet, sheetAbs = false, endSheet = endSheet, topLeft = topLeft, bottomRight = bottomRight}
    | ColRange r => Formula.ColRange r
    | RowRange r => Formula.RowRange r
    | StructRef r => Formula.StructRef r

  fun fromFormulaArea ar =
    case ar of
      Formula.SingleCell {sheet, endSheet, cell, ...} =>
        SingleCell {sheet = sheet, endSheet = endSheet, cell = cell}
    | Formula.CellRange {sheet, endSheet, topLeft, bottomRight, ...} =>
        CellRange {sheet = sheet, endSheet = endSheet, topLeft = topLeft, bottomRight = bottomRight}
    | Formula.ColRange r => ColRange r
    | Formula.RowRange r => RowRange r
    | Formula.StructRef r => StructRef r

  fun toFormulaExpr e =
    case e of
      ENum r => Formula.ENum r
    | EStr s => Formula.EStr s
    | EBool b => Formula.EBool b
    | EErr err => Formula.EErr (toFormulaErr err)
    | ERef ar => Formula.ERef (toFormulaArea ar)
    | EName r => Formula.EName r
    | EArray rows => Formula.EArray (List.map (List.map toFormulaExpr) rows)
    | EUnary (opS, a) => Formula.EUnary (opS, toFormulaExpr a)
    | EBinary (opS, a, b) => Formula.EBinary (opS, toFormulaExpr a, toFormulaExpr b)
    | EPostfix (opS, a) => Formula.EPostfix (opS, toFormulaExpr a)
    | ECall (f, args) => Formula.ECall (f, List.map toFormulaExpr args)
    | EMissingArg => Formula.EMissingArg

  fun fromFormulaExpr e =
    case e of
      Formula.ENum r => ENum r
    | Formula.EStr s => EStr s
    | Formula.EBool b => EBool b
    | Formula.EErr err => EErr (fromFormulaErr err)
    | Formula.ERef ar => ERef (fromFormulaArea ar)
    | Formula.EName r => EName r
    | Formula.EArray rows => EArray (List.map (List.map fromFormulaExpr) rows)
    | Formula.EUnary (opS, a) => EUnary (opS, fromFormulaExpr a)
    | Formula.EBinary (opS, a, b) => EBinary (opS, fromFormulaExpr a, fromFormulaExpr b)
    | Formula.EPostfix (opS, a) => EPostfix (opS, fromFormulaExpr a)
    | Formula.ECall (f, args) => ECall (f, List.map fromFormulaExpr args)
    | Formula.EMissingArg => EMissingArg

  fun toFormulaVal v =
    case v of
      VEmpty => Formula.VEmpty
    | VNum r => Formula.VNum r
    | VStr s => Formula.VStr s
    | VBool b => Formula.VBool b
    | VErr err => Formula.VErr (toFormulaErr err)
    | VArray rows => Formula.VArray (List.map (List.map toFormulaVal) rows)

  fun fromFormulaVal v =
    case v of
      Formula.VEmpty => VEmpty
    | Formula.VNum r => VNum r
    | Formula.VStr s => VStr s
    | Formula.VBool b => VBool b
    | Formula.VErr err => VErr (fromFormulaErr err)
    | Formula.VArray rows => VArray (List.map (List.map fromFormulaVal) rows)

  fun parse src = fromFormulaExpr (Formula.parse Formula.ExcelA1 src)
  fun toString e = Formula.toString Formula.ExcelA1 (toFormulaExpr e)
  fun shift d e = fromFormulaExpr (Formula.shift d (toFormulaExpr e))
  fun referencedAreas e = List.map fromFormulaArea (Formula.referencedAreas (toFormulaExpr e))

  fun eval (env : eval_env) (e : expr) : value =
    let
      val epoch =
        case #dateSystem env of
          OoxmlNumFmt.Date1900 => Formula.EpochExcel1900
        | OoxmlNumFmt.Date1904 => Formula.EpochExcel1904
      val fEnv : Formula.eval_env = {
        currentSheet = #currentSheet env,
        currentCell = #currentCell env,
        dateEpoch = epoch,
        resolveCell = fn (sh, r, c) => toFormulaVal (#resolveCell env (sh, r, c)),
        resolveName = fn (shOpt, nm) => Option.map toFormulaExpr (#resolveName env (shOpt, nm)),
        resolveStructRef = fn (tbl, sp) => Option.map toFormulaVal (#resolveStructRef env (tbl, sp))
      }
    in
      fromFormulaVal (Formula.eval fEnv (toFormulaExpr e))
    end
end
