(* Constant-memory ($O(1)$) streaming `.ods` spreadsheet reader and writer.

   Streams arbitrarily large `.ods` files via 4 KiB chunked `Zip.streamEntry`
   -> `XmlStream.pushDecoder` (never expanding trailing empty repeated rows or
   cells, enforcing `maxExpandedCells` against repetition bombs) and writes
   huge `.ods` workbooks directly via `XmlStream.writerToByteSink` -> `ZipStream`
   with entry-0 `mimetype` at exact byte offset 30.

   Area: Data formats *)
signature ODF_ODS_STREAM =
sig
  (* One streamed spreadsheet cell at 1-based `col`. *)
  type stream_cell = {
    col : int,
    value : OdfOds.cell_value,
    formula : string option,
    displayText : string
  }

  (* One streamed spreadsheet row (1-based `row`). *)
  type stream_row = {
    sheetName : string,
    row : int,
    cells : stream_cell list
  }

  (* Mutable constant-memory streaming `.ods` writer. *)
  type writer

  (* Active streaming worksheet handle inside a `writer`. *)
  type sheet_writer

  (* `foldRows lim pkg f init` streams every non-empty row across all sheets of `pkg` in $O(1)$ memory. *)
  val foldRows : OdfOds.read_limits -> OdfPackage.package -> (stream_row * 'a -> 'a) -> 'a -> 'a

  (* `appRows lim pkg f` streams every non-empty row across all sheets of `pkg` to `f`. *)
  val appRows : OdfOds.read_limits -> OdfPackage.package -> (stream_row -> unit) -> unit

  (* `writeToFile {version, zipOptions} path` opens a constant-memory streaming `.ods` writer to `path`. *)
  val writeToFile : {version : OdfNs.odf_version, zipOptions : Zip.write_options} -> string -> writer

  (* `writeToBytes {version, zipOptions}` creates an in-memory streaming `.ods` writer and finalizer. *)
  val writeToBytes : {version : OdfNs.odf_version, zipOptions : Zip.write_options} -> writer * (unit -> Word8Vector.vector)

  (* `beginSheet w name` opens a new `<table:table>` worksheet in `w` and returns its `sheet_writer`. *)
  val beginSheet : writer -> string -> sheet_writer

  (* `writeRow sw cells` streams one `<table:table-row>` of typed cell values into `sw`. *)
  val writeRow : sheet_writer -> OdfOds.cell_value list -> unit

  (* `endSheet sw` closes the active worksheet. *)
  val endSheet : sheet_writer -> unit

  (* `finishWriter w` closes content.xml, writes `META-INF/manifest.xml`, and finalizes the `.ods` ZIP archive. *)
  val finishWriter : writer -> unit
end
