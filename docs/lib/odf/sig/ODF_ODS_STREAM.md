# signature ODF_ODS_STREAM

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; **ODF_ODS_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/odf/odf\_ods\_stream\_sig.sml](../../../../lib/odf/odf_ods_stream_sig.sml) |

## Synopsis

```sml
signature ODF_ODS_STREAM
structure OdfOdsStream :> ODF_ODS_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfOdsStream`](../str/OdfOdsStream.md) | O(1)-memory streaming .ods spreadsheet reader (Zip.streamEntry -\> XmlStream.pushDecoder) and writer (XmlStream.writerToByteSink -\> ZipStream with entry-0 mimetype at offset 30) (docs/plans/lib/odf.md, M8). | [lib/odf/odf\_ods\_stream.sml](../../../../lib/odf/odf_ods_stream.sml) |

Constant-memory (\$O(1)\$) streaming `.ods` spreadsheet reader and writer.

Streams arbitrarily large `.ods` files via 4 KiB chunked [`Zip.streamEntry`](../../zip/sig/ZIP.md#val-streamentry)
\-\> [`XmlStream.pushDecoder`](../../xml/sig/XML_STREAM.md#val-pushdecoder) (never expanding trailing empty repeated rows or
cells, enforcing `maxExpandedCells` against repetition bombs) and writes
huge `.ods` workbooks directly via [`XmlStream.writerToByteSink`](../../xml/sig/XML_STREAM.md#val-writertobytesink) \-\> [`ZipStream`](../../zip/str/ZipStream.md)
with entry-0 `mimetype` at exact byte offset 30.

## Interface

<pre>
signature ODF_ODS_STREAM =
sig
  type <a href="#type-stream_cell">stream_cell</a> = {
    <a href="#fld-stream_cell.col">col</a> : int,
    <a href="#fld-stream_cell.value">value</a> : OdfOds.cell_value,
    <a href="#fld-stream_cell.formula">formula</a> : string option,
    <a href="#fld-stream_cell.displaytext">displayText</a> : string
  }
  type <a href="#type-stream_row">stream_row</a> = {
    <a href="#fld-stream_row.sheetname">sheetName</a> : string,
    <a href="#fld-stream_row.row">row</a> : int,
    <a href="#fld-stream_row.cells">cells</a> : stream_cell list
  }
  type <a href="#type-writer">writer</a>
  type <a href="#type-sheet_writer">sheet_writer</a>
  val <a href="#val-foldrows">foldRows</a> : OdfOds.read_limits -&gt; OdfPackage.package -&gt; (stream_row * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-approws">appRows</a> : OdfOds.read_limits -&gt; OdfPackage.package -&gt; (stream_row -&gt; unit) -&gt; unit
  val <a href="#val-writetofile">writeToFile</a> : {<a href="#fld-writetofile.version">version</a> : OdfNs.odf_version, <a href="#fld-writetofile.zipoptions">zipOptions</a> : Zip.write_options} -&gt; string -&gt; writer
  val <a href="#val-writetobytes">writeToBytes</a> : {<a href="#fld-writetobytes.version">version</a> : OdfNs.odf_version, <a href="#fld-writetobytes.zipoptions">zipOptions</a> : Zip.write_options} -&gt; writer * (unit -&gt; Word8Vector.vector)
  val <a href="#val-beginsheet">beginSheet</a> : writer -&gt; string -&gt; sheet_writer
  val <a href="#val-writerow">writeRow</a> : sheet_writer -&gt; OdfOds.cell_value list -&gt; unit
  val <a href="#val-endsheet">endSheet</a> : sheet_writer -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-stream_cell"></a>`stream_cell`

```sml
type stream_cell = {
  col : int,
  value : OdfOds.cell_value,
  formula : string option,
  displayText : string
}
```

One streamed spreadsheet cell at 1-based `col`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_cell.col"></a>`col` | `int` |  |
| <a name="fld-stream_cell.value"></a>`value` | `OdfOds.cell_value` |  |
| <a name="fld-stream_cell.formula"></a>`formula` | `string option` |  |
| <a name="fld-stream_cell.displaytext"></a>`displayText` | `string` |  |

### <a name="type-stream_row"></a>`stream_row`

```sml
type stream_row = {
  sheetName : string,
  row : int,
  cells : stream_cell list
}
```

One streamed spreadsheet row (1-based `row`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_row.sheetname"></a>`sheetName` | `string` |  |
| <a name="fld-stream_row.row"></a>`row` | `int` |  |
| <a name="fld-stream_row.cells"></a>`cells` | `stream_cell list` |  |

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable constant-memory streaming `.ods` writer.

### <a name="type-sheet_writer"></a>`sheet_writer`

```sml
type sheet_writer
```

Active streaming worksheet handle inside a [`writer`](#type-writer).

### <a name="val-foldrows"></a>`foldRows`

```sml
val foldRows : OdfOds.read_limits -> OdfPackage.package -> (stream_row * 'a -> 'a) -> 'a -> 'a
```

`foldRows lim pkg f init` streams every non-empty row across all sheets of `pkg` in \$O(1)\$ memory.

### <a name="val-approws"></a>`appRows`

```sml
val appRows : OdfOds.read_limits -> OdfPackage.package -> (stream_row -> unit) -> unit
```

`appRows lim pkg f` streams every non-empty row across all sheets of `pkg` to `f`.

### <a name="val-writetofile"></a>`writeToFile`

```sml
val writeToFile : {version : OdfNs.odf_version, zipOptions : Zip.write_options} -> string -> writer
```

`writeToFile {version, zipOptions} path` opens a constant-memory streaming `.ods` writer to `path`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writetofile.version"></a>`version` | `OdfNs.odf_version` |  |
| <a name="fld-writetofile.zipoptions"></a>`zipOptions` | `Zip.write_options` |  |

### <a name="val-writetobytes"></a>`writeToBytes`

```sml
val writeToBytes : {version : OdfNs.odf_version, zipOptions : Zip.write_options} -> writer * (unit -> Word8Vector.vector)
```

`writeToBytes {version, zipOptions}` creates an in-memory streaming `.ods` writer and finalizer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writetobytes.version"></a>`version` | `OdfNs.odf_version` |  |
| <a name="fld-writetobytes.zipoptions"></a>`zipOptions` | `Zip.write_options` |  |

### <a name="val-beginsheet"></a>`beginSheet`

```sml
val beginSheet : writer -> string -> sheet_writer
```

`beginSheet w name` opens a new `<table:table>` worksheet in `w` and returns its [`sheet_writer`](#type-sheet_writer).

### <a name="val-writerow"></a>`writeRow`

```sml
val writeRow : sheet_writer -> OdfOds.cell_value list -> unit
```

`writeRow sw cells` streams one `<table:table-row>` of typed cell values into `sw`.

### <a name="val-endsheet"></a>`endSheet`

```sml
val endSheet : sheet_writer -> unit
```

`endSheet sw` closes the active worksheet.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` closes content.xml, writes `META-INF/manifest.xml`, and finalizes the `.ods` ZIP archive.

---

<sub>Generated by runedoc from lib/odf/odf\_ods\_stream\_sig.sml; do not edit.</sub>
