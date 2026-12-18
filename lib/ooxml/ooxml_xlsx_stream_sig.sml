(* Constant-memory O(1)-per-row streaming SpreadsheetML worksheet reader and
   writer coupling `Opc.streamPart` -> `XmlStream.pushDecoder` on read and
   `XmlStream.writerToByteSink` -> `ZipStream.beginEntry`/`writeChunk` on write.

   Area: Data formats *)
signature OOXML_XLSX_STREAM =
sig
  (* One streamed worksheet row (`rowIndex` is 0-based). *)
  type streamed_row = {
    rowIndex : int,
    cells : OoxmlXlsx.cell list
  }

  (* `foldRows (wb, sheet) f init` streams `sheet` in O(1) memory per row. *)
  val foldRows : OoxmlXlsx.workbook * OoxmlXlsx.sheet_info -> (streamed_row * 'a -> 'a) -> 'a -> 'a

  (* `appRows (wb, sheet) f` streams every row of `sheet` to `f` in O(1) memory. *)
  val appRows : OoxmlXlsx.workbook * OoxmlXlsx.sheet_info -> (streamed_row -> unit) -> unit

  (* Constant-memory streaming `.xlsx` workbook writer. *)
  type writer

  (* Active streaming worksheet handle inside a `writer`. *)
  type sheet_writer

  (* `writeToFile opts path` opens `path` for O(1)-memory streaming `.xlsx` creation. *)
  val writeToFile : {
    conformance : OoxmlNs.conformance,
    dateSystem : OoxmlNumFmt.date_system,
    zipOptions : Zip.write_options
  } -> string -> writer

  (* `writeToBytes opts` creates an in-memory streaming `.xlsx` writer and finalizer. *)
  val writeToBytes : {
    conformance : OoxmlNs.conformance,
    dateSystem : OoxmlNumFmt.date_system,
    zipOptions : Zip.write_options
  } -> writer * (unit -> Word8Vector.vector)

  (* `beginSheet w name` opens a new worksheet stream named `name`. *)
  val beginSheet : writer -> string -> sheet_writer

  (* `writeRow sw {rowIndex, cells}` streams one row (`rowIndex` and column indices 0-based) directly to DEFLATE. *)
  val writeRow : sheet_writer -> {rowIndex : int, cells : (int * OoxmlXlsx.cell_value) list} -> unit

  (* `endSheet sw` closes the active worksheet XML and its ZIP entry. *)
  val endSheet : sheet_writer -> unit

  (* `finishWriter w` emits `xl/workbook.xml`, `xl/styles.xml`, `.rels`, `[Content_Types].xml`, and the ZIP Central Directory. *)
  val finishWriter : writer -> unit
end
