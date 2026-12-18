# signature OOXML_XLSX_STREAM

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_XLSX_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_xlsx\_stream\_sig.sml](../../../../lib/ooxml/ooxml_xlsx_stream_sig.sml) |

## Synopsis

```sml
signature OOXML_XLSX_STREAM
structure OoxmlXlsxStream :> OOXML_XLSX_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlXlsxStream`](../str/OoxmlXlsxStream.md) | Constant-memory O(1)-per-row streaming SpreadsheetML worksheet reader and writer (docs/plans/lib/ooxml.md, M8). | [lib/ooxml/ooxml\_xlsx\_stream.sml](../../../../lib/ooxml/ooxml_xlsx_stream.sml) |

Constant-memory O(1)-per-row streaming SpreadsheetML worksheet reader and
writer coupling [`Opc.streamPart`](../../opc/sig/OPC.md#val-streampart) \-\> [`XmlStream.pushDecoder`](../../xml/sig/XML_STREAM.md#val-pushdecoder) on read and
[`XmlStream.writerToByteSink`](../../xml/sig/XML_STREAM.md#val-writertobytesink) \-\> [`ZipStream.beginEntry`](../../zip/sig/ZIP_STREAM.md#val-beginentry)/`writeChunk` on write.

## Interface

<pre>
signature OOXML_XLSX_STREAM =
sig
  type <a href="#type-streamed_row">streamed_row</a> = {
    <a href="#fld-streamed_row.rowindex">rowIndex</a> : int,
    <a href="#fld-streamed_row.cells">cells</a> : OoxmlXlsx.cell list
  }
  val <a href="#val-foldrows">foldRows</a> : OoxmlXlsx.workbook * OoxmlXlsx.sheet_info -&gt; (streamed_row * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-approws">appRows</a> : OoxmlXlsx.workbook * OoxmlXlsx.sheet_info -&gt; (streamed_row -&gt; unit) -&gt; unit
  type <a href="#type-writer">writer</a>
  type <a href="#type-sheet_writer">sheet_writer</a>
  val <a href="#val-writetofile">writeToFile</a> : {
    <a href="#fld-writetofile.conformance">conformance</a> : OoxmlNs.conformance,
    <a href="#fld-writetofile.datesystem">dateSystem</a> : OoxmlNumFmt.date_system,
    <a href="#fld-writetofile.zipoptions">zipOptions</a> : Zip.write_options
  } -&gt; string -&gt; writer
  val <a href="#val-writetobytes">writeToBytes</a> : {
    <a href="#fld-writetobytes.conformance">conformance</a> : OoxmlNs.conformance,
    <a href="#fld-writetobytes.datesystem">dateSystem</a> : OoxmlNumFmt.date_system,
    <a href="#fld-writetobytes.zipoptions">zipOptions</a> : Zip.write_options
  } -&gt; writer * (unit -&gt; Word8Vector.vector)
  val <a href="#val-beginsheet">beginSheet</a> : writer -&gt; string -&gt; sheet_writer
  val <a href="#val-writerow">writeRow</a> : sheet_writer -&gt; {<a href="#fld-writerow.rowindex">rowIndex</a> : int, <a href="#fld-writerow.cells">cells</a> : (int * OoxmlXlsx.cell_value) list} -&gt; unit
  val <a href="#val-endsheet">endSheet</a> : sheet_writer -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-streamed_row"></a>`streamed_row`

```sml
type streamed_row = {
  rowIndex : int,
  cells : OoxmlXlsx.cell list
}
```

One streamed worksheet row (`rowIndex` is 0-based).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streamed_row.rowindex"></a>`rowIndex` | `int` |  |
| <a name="fld-streamed_row.cells"></a>`cells` | `OoxmlXlsx.cell list` |  |

### <a name="val-foldrows"></a>`foldRows`

```sml
val foldRows : OoxmlXlsx.workbook * OoxmlXlsx.sheet_info -> (streamed_row * 'a -> 'a) -> 'a -> 'a
```

`foldRows (wb, sheet) f init` streams `sheet` in O(1) memory per row.

### <a name="val-approws"></a>`appRows`

```sml
val appRows : OoxmlXlsx.workbook * OoxmlXlsx.sheet_info -> (streamed_row -> unit) -> unit
```

`appRows (wb, sheet) f` streams every row of `sheet` to `f` in O(1) memory.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Constant-memory streaming `.xlsx` workbook writer.

### <a name="type-sheet_writer"></a>`sheet_writer`

```sml
type sheet_writer
```

Active streaming worksheet handle inside a [`writer`](#type-writer).

### <a name="val-writetofile"></a>`writeToFile`

```sml
val writeToFile : {
  conformance : OoxmlNs.conformance,
  dateSystem : OoxmlNumFmt.date_system,
  zipOptions : Zip.write_options
} -> string -> writer
```

`writeToFile opts path` opens `path` for O(1)-memory streaming `.xlsx` creation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writetofile.conformance"></a>`conformance` | `OoxmlNs.conformance` |  |
| <a name="fld-writetofile.datesystem"></a>`dateSystem` | `OoxmlNumFmt.date_system` |  |
| <a name="fld-writetofile.zipoptions"></a>`zipOptions` | `Zip.write_options` |  |

### <a name="val-writetobytes"></a>`writeToBytes`

```sml
val writeToBytes : {
  conformance : OoxmlNs.conformance,
  dateSystem : OoxmlNumFmt.date_system,
  zipOptions : Zip.write_options
} -> writer * (unit -> Word8Vector.vector)
```

`writeToBytes opts` creates an in-memory streaming `.xlsx` writer and finalizer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writetobytes.conformance"></a>`conformance` | `OoxmlNs.conformance` |  |
| <a name="fld-writetobytes.datesystem"></a>`dateSystem` | `OoxmlNumFmt.date_system` |  |
| <a name="fld-writetobytes.zipoptions"></a>`zipOptions` | `Zip.write_options` |  |

### <a name="val-beginsheet"></a>`beginSheet`

```sml
val beginSheet : writer -> string -> sheet_writer
```

`beginSheet w name` opens a new worksheet stream named `name`.

### <a name="val-writerow"></a>`writeRow`

```sml
val writeRow : sheet_writer -> {rowIndex : int, cells : (int * OoxmlXlsx.cell_value) list} -> unit
```

`writeRow sw {rowIndex, cells}` streams one row (`rowIndex` and column indices 0-based) directly to DEFLATE.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writerow.rowindex"></a>`rowIndex` | `int` |  |
| <a name="fld-writerow.cells"></a>`cells` | `(int * OoxmlXlsx.cell_value) list` |  |

### <a name="val-endsheet"></a>`endSheet`

```sml
val endSheet : sheet_writer -> unit
```

`endSheet sw` closes the active worksheet XML and its ZIP entry.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` emits `xl/workbook.xml`, `xl/styles.xml`, `.rels`, `[Content_Types].xml`, and the ZIP Central Directory.

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_xlsx\_stream\_sig.sml; do not edit.</sub>
