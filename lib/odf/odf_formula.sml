(* OASIS ODF Part 4 OpenFormula (of:=...) lexer, parser, AST, serializer,
   relative shifter, Excel A1 bridge, and pure-SML evaluator delegating to
   shared `lib/formula` (`Formula`).

   Implements: ODF_FORMULA *)
structure OdfFormula :> ODF_FORMULA =
struct
  type cell_ref = {
    sheet : string option,
    sheetAbs : bool,
    col : int,
    row : int,
    colAbs : bool,
    rowAbs : bool
  }

  datatype area_ref =
      SingleCell of cell_ref
    | CellRange of {topLeft : cell_ref, bottomRight : cell_ref}

  datatype formula_error =
      ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA | ErrNull | ErrCode of int

  datatype value =
      VEmpty
    | VNum of real
    | VStr of string
    | VBool of bool
    | VErr of formula_error
    | VArray of value list list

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

  exception FormulaError = Formula.FormulaError

  type eval_env = {
    currentSheet : string,
    currentCell : {row : int, col : int},
    nullDate : CivilDate.t,
    resolveCell : string * int * int -> value,
    resolveName : string -> expr option
  }

  val defaultNullDate : CivilDate.t = CivilDate.fromYmd {year = 1899, month = 12, day = 30}

  fun colToLetters col =
    if col <= 0 then "A" else Formula.colToLetters (col - 1)

  fun lettersToCol s =
    Option.map (fn c => c + 1) (Formula.lettersToCol s)

  fun toFormulaErr e =
    case e of
      ErrDiv0 => Formula.ErrDiv0 | ErrValue => Formula.ErrValue
    | ErrRef => Formula.ErrRef | ErrName => Formula.ErrName
    | ErrNum => Formula.ErrNum | ErrNA => Formula.ErrNA
    | ErrNull => Formula.ErrNull | ErrCode c => Formula.ErrCode c

  fun fromFormulaErr e =
    case e of
      Formula.ErrDiv0 => ErrDiv0 | Formula.ErrValue => ErrValue
    | Formula.ErrRef => ErrRef | Formula.ErrName => ErrName
    | Formula.ErrNum => ErrNum | Formula.ErrNA => ErrNA
    | Formula.ErrNull => ErrNull | Formula.ErrCode c => ErrCode c
    | _ => ErrValue

  fun errorToString e = Formula.errorToString (toFormulaErr e)

  fun toFormulaCell (c : cell_ref) : Formula.cell_ref = {
    col = #col c - 1,
    row = #row c - 1,
    colAbs = #colAbs c,
    rowAbs = #rowAbs c
  }

  fun fromFormulaCell (sh : string option, shAbs : bool, c : Formula.cell_ref) : cell_ref = {
    sheet = sh,
    sheetAbs = shAbs,
    col = #col c + 1,
    row = #row c + 1,
    colAbs = #colAbs c,
    rowAbs = #rowAbs c
  }

  fun toFormulaArea ar =
    case ar of
      SingleCell c =>
        Formula.SingleCell {sheet = #sheet c, sheetAbs = #sheetAbs c, endSheet = NONE, cell = toFormulaCell c}
    | CellRange {topLeft, bottomRight} =>
        let
          val sh2 =
            case #sheet bottomRight of
              SOME s => if SOME s = #sheet topLeft then NONE else SOME s
            | NONE => NONE
        in
          Formula.CellRange {
            sheet = #sheet topLeft,
            sheetAbs = #sheetAbs topLeft,
            endSheet = sh2,
            topLeft = toFormulaCell topLeft,
            bottomRight = toFormulaCell bottomRight
          }
        end

  fun fromFormulaArea ar =
    case ar of
      Formula.SingleCell {sheet, sheetAbs, cell, ...} =>
        SingleCell (fromFormulaCell (sheet, sheetAbs, cell))
    | Formula.CellRange {sheet, sheetAbs, endSheet, topLeft, bottomRight} =>
        let
          val sh2 = case endSheet of SOME s => SOME s | NONE => sheet
        in
          CellRange {
            topLeft = fromFormulaCell (sheet, sheetAbs, topLeft),
            bottomRight = fromFormulaCell (sh2, false, bottomRight)
          }
        end
    | Formula.ColRange {sheet, col1, abs1, col2, abs2} =>
        CellRange {
          topLeft = {sheet = sheet, sheetAbs = false, col = col1 + 1, row = 1, colAbs = abs1, rowAbs = false},
          bottomRight = {sheet = sheet, sheetAbs = false, col = col2 + 1, row = 1048576, colAbs = abs2, rowAbs = false}
        }
    | Formula.RowRange {sheet, row1, abs1, row2, abs2} =>
        CellRange {
          topLeft = {sheet = sheet, sheetAbs = false, col = 1, row = row1 + 1, colAbs = false, rowAbs = abs1},
          bottomRight = {sheet = sheet, sheetAbs = false, col = 16384, row = row2 + 1, colAbs = false, rowAbs = abs2}
        }
    | Formula.StructRef _ =>
        SingleCell {sheet = NONE, sheetAbs = false, col = 1, row = 1, colAbs = false, rowAbs = false}

  fun toFormulaExpr e =
    case e of
      ENum r => Formula.ENum r
    | EStr s => Formula.EStr s
    | EBool b => Formula.EBool b
    | EErr err => Formula.EErr (toFormulaErr err)
    | ERef ar => Formula.ERef (toFormulaArea ar)
    | EName nm => Formula.EName {sheet = NONE, name = nm}
    | EArray rows => Formula.EArray (List.map (List.map toFormulaExpr) rows)
    | EUnary (opS, a) => Formula.EUnary (opS, toFormulaExpr a)
    | EBinary (opS, a, b) => Formula.EBinary (opS, toFormulaExpr a, toFormulaExpr b)
    | EPostfix (opS, a) => Formula.EPostfix (opS, toFormulaExpr a)
    | ECall (nm, args) => Formula.ECall (nm, List.map toFormulaExpr args)
    | EMissingArg => Formula.EMissingArg

  fun fromFormulaExpr e =
    case e of
      Formula.ENum r => ENum r
    | Formula.EStr s => EStr s
    | Formula.EBool b => EBool b
    | Formula.EErr err => EErr (fromFormulaErr err)
    | Formula.ERef ar => ERef (fromFormulaArea ar)
    | Formula.EName {name, ...} => EName name
    | Formula.EArray rows => EArray (List.map (List.map fromFormulaExpr) rows)
    | Formula.EUnary (opS, a) => EUnary (opS, fromFormulaExpr a)
    | Formula.EBinary (opS, a, b) => EBinary (opS, fromFormulaExpr a, fromFormulaExpr b)
    | Formula.EPostfix (opS, a) => EPostfix (opS, fromFormulaExpr a)
    | Formula.ECall (nm, args) => ECall (nm, List.map fromFormulaExpr args)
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

  fun parse src = fromFormulaExpr (Formula.parse Formula.OpenFormula src)
  fun fromExcelA1 src = fromFormulaExpr (Formula.parse Formula.ExcelA1 src)
  fun toString e = Formula.toString Formula.OpenFormula (toFormulaExpr e)
  fun toExcelA1 e = Formula.toString Formula.ExcelA1 (toFormulaExpr e)
  fun shift delta e = fromFormulaExpr (Formula.shift delta (toFormulaExpr e))

  fun dateToSerial nullDate d = Formula.dateToSerial (Formula.EpochNullDate nullDate) d
  fun serialToDate nullDate s = Formula.serialToDate (Formula.EpochNullDate nullDate) s

  fun eval (env : eval_env) (e : expr) : value =
    let
      val fEnv : Formula.eval_env = {
        currentSheet = #currentSheet env,
        currentCell = {row = #row (#currentCell env) - 1, col = #col (#currentCell env) - 1},
        dateEpoch = Formula.EpochNullDate (#nullDate env),
        resolveCell = fn (sh, r0, c0) => toFormulaVal (#resolveCell env (sh, r0 + 1, c0 + 1)),
        resolveName = fn (_, nm) => Option.map toFormulaExpr (#resolveName env nm),
        resolveStructRef = fn _ => NONE
      }
    in
      fromFormulaVal (Formula.eval fEnv (toFormulaExpr e))
    end
end
