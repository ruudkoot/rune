(* SpreadsheetML Excel date serials (1900 with Lotus 1900-02-29 bug, and 1904)
   bridged to `lib/calendar`, plus full 4-section Excel custom number-format
   compiler and formatter (built-in IDs 0..49 and custom format strings).

   Area: Data formats *)
signature OOXML_NUM_FMT =
sig
  (* Workbook date system (`workbookPr/@date1904`), unified with `FormulaNumFmt.date_system`. *)
  datatype date_system = datatype FormulaNumFmt.date_system

  (* Compiled 4-section Excel number format (`pos;neg;zero;text`). *)
  type compiled_format

  (* `builtinCode id` returns the ECMA-376 section 18.8.30 built-in format code for IDs `0..49`.

     Example: `builtinCode 14 = SOME "mm-dd-yy"` *)
  val builtinCode : int -> string option

  (* `isDateFormat code` heuristically detects whether Excel format string `code` displays dates or times.

     Example: `isDateFormat "yyyy-mm-dd" andalso not (isDateFormat "#,##0.00")` *)
  val isDateFormat : string -> bool

  (* `compile code` compiles an Excel 4-section format string (`pos;neg;zero;text`). *)
  val compile : string -> compiled_format

  (* `formatNumber {dateSystem} fmt v` formats numeric value `v` under `fmt` and `dateSystem`.

     Example: `formatNumber {dateSystem = Date1900} (compile "#,##0.00") 1234.5 = "1,234.50"` *)
  val formatNumber : {dateSystem : date_system} -> compiled_format -> real -> string

  (* `formatText fmt s` formats text value `s` under `fmt`. *)
  val formatText : compiled_format -> string -> string

  (* `serialToDateTime sys serial` converts an Excel serial number to `DateTime.plain`.

     Returns `NONE` for negative serials or the fictional Lotus 1900-02-29 serial `60` in `Date1900`. *)
  val serialToDateTime : date_system -> real -> DateTime.plain option

  (* `isLotusLeapBugSerial sys serial` is `true` iff `sys = Date1900` and `floor serial = 60` (`1900-02-29`).

     Example: `isLotusLeapBugSerial Date1900 60.5 andalso not (isLotusLeapBugSerial Date1904 60.5)` *)
  val isLotusLeapBugSerial : date_system -> real -> bool

  (* `dateTimeToSerial sys plain` converts `DateTime.plain` into an Excel serial number. *)
  val dateTimeToSerial : date_system -> DateTime.plain -> real
end
