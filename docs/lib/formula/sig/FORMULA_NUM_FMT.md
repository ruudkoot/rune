# signature FORMULA_NUM_FMT

[Spreadsheet Formulas](../README.md) &rsaquo; Data formats &rsaquo; **FORMULA_NUM_FMT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/formula/formula\_num\_fmt\_sig.sml](../../../../lib/formula/formula_num_fmt_sig.sml) |

## Synopsis

```sml
signature FORMULA_NUM_FMT
structure FormulaNumFmt :> FORMULA_NUM_FMT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FormulaNumFmt`](../str/FormulaNumFmt.md) | Shared ECMA-376 / Excel 4-section `FORMAT_STRING` compiler and formatter with exact `IntInf` decimal formatting and Lotus 1900 serial dates. | [lib/formula/formula\_num\_fmt.sml](../../../../lib/formula/formula_num_fmt.sml) |

Shared ECMA-376 / Excel 4-section `FORMAT_STRING` compiler and formatter
reused by `lib/ooxml`, `lib/odf`, and `lib/cube`.

## Interface

<pre>
signature FORMULA_NUM_FMT =
sig
  datatype <a href="#type-date_system">date_system</a> = <a href="#con-date1900">Date1900</a> | <a href="#con-date1904">Date1904</a>
  type <a href="#type-compiled_format">compiled_format</a>
  val <a href="#val-builtincode">builtinCode</a> : int -&gt; string option
  val <a href="#val-isdateformat">isDateFormat</a> : string -&gt; bool
  val <a href="#val-compile">compile</a> : string -&gt; compiled_format
  val <a href="#val-formatreal">formatReal</a> : {<a href="#fld-formatreal.datesystem">dateSystem</a> : date_system} -&gt; compiled_format -&gt; real -&gt; string
  val <a href="#val-formatdecimal">formatDecimal</a> : {<a href="#fld-formatdecimal.datesystem">dateSystem</a> : date_system} -&gt; compiled_format -&gt; {sign : int, mantissa : IntInf.int, scale : int} -&gt; string
  val <a href="#val-formattext">formatText</a> : compiled_format -&gt; string -&gt; string
  val <a href="#val-serialtodatetime">serialToDateTime</a> : date_system -&gt; real -&gt; DateTime.plain option
  val <a href="#val-datetimetoserial">dateTimeToSerial</a> : date_system -&gt; DateTime.plain -&gt; real
  val <a href="#val-islotusleapbugserial">isLotusLeapBugSerial</a> : date_system -&gt; real -&gt; bool
end
</pre>

### <a name="type-date_system"></a>`date_system`

```sml
datatype date_system = Date1900 | Date1904
```

Workbook date epoch for date/time format sections ([`Date1900`](#con-date1900) includes Lotus 1900-02-29 serial 60).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-date1900"></a>`Date1900` |  |  |
| <a name="con-date1904"></a>`Date1904` |  |  |

### <a name="type-compiled_format"></a>`compiled_format`

```sml
type compiled_format
```

Compiled 4-section format (`pos;neg;zero;text`) with optional condition predicates.

### <a name="val-builtincode"></a>`builtinCode`

```sml
val builtinCode : int -> string option
```

`builtinCode id` returns the ECMA-376 section 18.8.30 built-in format string for IDs `0..49`.

**Example** `FormulaNumFmt.builtinCode 14 = SOME "mm-dd-yy"`

### <a name="val-isdateformat"></a>`isDateFormat`

```sml
val isDateFormat : string -> bool
```

`isDateFormat code` reports whether format string `code` formats serial dates or times.

### <a name="val-compile"></a>`compile`

```sml
val compile : string -> compiled_format
```

`compile code` compiles an Excel 4-section format string.

### <a name="val-formatreal"></a>`formatReal`

```sml
val formatReal : {dateSystem : date_system} -> compiled_format -> real -> string
```

`formatReal {dateSystem} fmt v` formats IEEE-754 value `v` under `fmt`.

**Example** `FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} (FormulaNumFmt.compile "#,##0.00") 1234.5 = "1,234.50"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatreal.datesystem"></a>`dateSystem` | `date_system` |  |

### <a name="val-formatdecimal"></a>`formatDecimal`

```sml
val formatDecimal : {dateSystem : date_system} -> compiled_format -> {sign : int, mantissa : IntInf.int, scale : int} -> string
```

`formatDecimal {dateSystem} fmt {sign, mantissa, scale}` formats an exact decimal value (`sign * mantissa * 10^(-scale)`) without binary64 precision loss.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatdecimal.datesystem"></a>`dateSystem` | `date_system` |  |

### <a name="val-formattext"></a>`formatText`

```sml
val formatText : compiled_format -> string -> string
```

`formatText fmt s` formats string value `s` under the text section of `fmt`.

### <a name="val-serialtodatetime"></a>`serialToDateTime`

```sml
val serialToDateTime : date_system -> real -> DateTime.plain option
```

`serialToDateTime sys serial` converts an Excel serial number to [`DateTime.plain`](../../calendar/sig/DATE_TIME.md#type-plain).

### <a name="val-datetimetoserial"></a>`dateTimeToSerial`

```sml
val dateTimeToSerial : date_system -> DateTime.plain -> real
```

`dateTimeToSerial sys plain` converts [`DateTime.plain`](../../calendar/sig/DATE_TIME.md#type-plain) into an Excel serial number.

### <a name="val-islotusleapbugserial"></a>`isLotusLeapBugSerial`

```sml
val isLotusLeapBugSerial : date_system -> real -> bool
```

`isLotusLeapBugSerial sys serial` is `true` iff `sys = Date1900` and `floor serial = 60`.

---

<sub>Generated by runedoc from lib/formula/formula\_num\_fmt\_sig.sml; do not edit.</sub>
