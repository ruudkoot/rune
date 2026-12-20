(* Shared ECMA-376 / Excel 4-section `FORMAT_STRING` compiler and formatter
   reused by `lib/ooxml`, `lib/odf`, and `lib/cube`.

   Area: Data formats *)
signature FORMULA_NUM_FMT =
sig
  (* Workbook date epoch for date/time format sections (`Date1900` includes Lotus 1900-02-29 serial 60). *)
  datatype date_system = Date1900 | Date1904

  (* Compiled 4-section format (`pos;neg;zero;text`) with optional condition predicates. *)
  type compiled_format

  (* `builtinCode id` returns the ECMA-376 section 18.8.30 built-in format string for IDs `0..49`.

     Example: `FormulaNumFmt.builtinCode 14 = SOME "mm-dd-yy"` *)
  val builtinCode : int -> string option

  (* `isDateFormat code` reports whether format string `code` formats serial dates or times. *)
  val isDateFormat : string -> bool

  (* `compile code` compiles an Excel 4-section format string. *)
  val compile : string -> compiled_format

  (* `formatReal {dateSystem} fmt v` formats IEEE-754 value `v` under `fmt`.

     Example: `FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} (FormulaNumFmt.compile "#,##0.00") 1234.5 = "1,234.50"` *)
  val formatReal : {dateSystem : date_system} -> compiled_format -> real -> string

  (* `formatDecimal {dateSystem} fmt {sign, mantissa, scale}` formats an exact decimal value (`sign * mantissa * 10^(-scale)`) without binary64 precision loss. *)
  val formatDecimal : {dateSystem : date_system} -> compiled_format -> {sign : int, mantissa : IntInf.int, scale : int} -> string

  (* `formatText fmt s` formats string value `s` under the text section of `fmt`. *)
  val formatText : compiled_format -> string -> string

  (* `serialToDateTime sys serial` converts an Excel serial number to `DateTime.plain`. *)
  val serialToDateTime : date_system -> real -> DateTime.plain option

  (* `dateTimeToSerial sys plain` converts `DateTime.plain` into an Excel serial number. *)
  val dateTimeToSerial : date_system -> DateTime.plain -> real

  (* `isLotusLeapBugSerial sys serial` is `true` iff `sys = Date1900` and `floor serial = 60`. *)
  val isLotusLeapBugSerial : date_system -> real -> bool
end
