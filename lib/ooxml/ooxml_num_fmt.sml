(* SpreadsheetML Excel date serials (1900 incl. Lotus 1900-02-29 bug, 1904)
   and 4-section custom number-format compiler/formatter delegating to
   `FormulaNumFmt` (docs/plans/lib/ooxml.md, M7).

   Implements: OOXML_NUM_FMT *)
structure OoxmlNumFmt :> OOXML_NUM_FMT =
struct
  datatype date_system = datatype FormulaNumFmt.date_system
  type compiled_format = FormulaNumFmt.compiled_format

  val builtinCode = FormulaNumFmt.builtinCode
  val isDateFormat = FormulaNumFmt.isDateFormat
  val compile = FormulaNumFmt.compile
  val formatNumber = FormulaNumFmt.formatReal
  val formatText = FormulaNumFmt.formatText
  val serialToDateTime = FormulaNumFmt.serialToDateTime
  val isLotusLeapBugSerial = FormulaNumFmt.isLotusLeapBugSerial
  val dateTimeToSerial = FormulaNumFmt.dateTimeToSerial
end
