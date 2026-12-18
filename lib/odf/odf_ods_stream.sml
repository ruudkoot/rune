(* O(1)-memory streaming .ods spreadsheet reader (Zip.streamEntry ->
   XmlStream.pushDecoder) and writer (XmlStream.writerToByteSink -> ZipStream
   with entry-0 mimetype at offset 30) (docs/plans/lib/odf.md, M8).

   Implements: ODF_ODS_STREAM *)
structure OdfOdsStream :> ODF_ODS_STREAM =
struct
  type stream_cell = {
    col : int,
    value : OdfOds.cell_value,
    formula : string option,
    displayText : string
  }

  type stream_row = {
    sheetName : string,
    row : int,
    cells : stream_cell list
  }

  fun parseRealAscii s =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (Ascii.trim s))

  fun findAttrQ (attrs : XmlStream.raw_attr list, ns : string, loc : string) : string option =
    case List.find (fn a => #uri (#name a) = SOME ns andalso #localName (#name a) = loc) attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun foldRows (lim : OdfOds.read_limits) (pkg : OdfPackage.package) (f : stream_row * 'a -> 'a) (init : 'a) : 'a =
    let
      val accRef = ref init
      val decRef = ref (XmlStream.pushDecoder XmlConfig.default)
      val sheetNameRef = ref ""
      val curRowRef = ref 1
      val rowRepRef = ref 1
      val inRowRef = ref false
      val curColRef = ref 1
      val inCellRef = ref false
      val cellRepRef = ref 1
      val cellVtRef = ref (NONE : string option)
      val cellValStrRef = ref (NONE : string option)
      val cellCurStrRef = ref (NONE : string option)
      val cellDateStrRef = ref (NONE : string option)
      val cellTimeStrRef = ref (NONE : string option)
      val cellBoolStrRef = ref (NONE : string option)
      val cellStrAttrRef = ref (NONE : string option)
      val cellFormulaRef = ref (NONE : string option)
      val inTextPRef = ref false
      val textBuf = CharBuf.new 64
      val rowCellsRev = ref ([] : (int * int * OdfOds.cell_value * string option * string) list)
      val expandedCells = ref 0
      val expandedRows = ref 0

      fun decodeCurCell () : OdfOds.cell_value * string =
        let
          val disp = CharBuf.toString textBuf
          val v =
            case !cellVtRef of
              NONE => if disp = "" then OdfOds.CellEmpty else OdfOds.CellString disp
            | SOME "float" =>
                (case Option.mapPartial parseRealAscii (!cellValStrRef) of
                   SOME r => OdfOds.CellFloat r | NONE => OdfOds.CellEmpty)
            | SOME "percentage" =>
                (case Option.mapPartial parseRealAscii (!cellValStrRef) of
                   SOME r => OdfOds.CellPercentage r | NONE => OdfOds.CellEmpty)
            | SOME "currency" =>
                OdfOds.CellCurrency {
                  amount = Option.getOpt (Option.mapPartial parseRealAscii (!cellValStrRef), 0.0),
                  currency = Option.getOpt (!cellCurStrRef, "USD")
                }
            | SOME "date" => OdfOds.CellDate (Option.getOpt (!cellDateStrRef, disp))
            | SOME "time" =>
                (case Option.mapPartial OdfUnit.parseIsoDuration (!cellTimeStrRef) of
                   SOME d => OdfOds.CellTime d | NONE => OdfOds.CellEmpty)
            | SOME "boolean" => OdfOds.CellBool (!cellBoolStrRef = SOME "true")
            | SOME "string" => OdfOds.CellString (Option.getOpt (!cellStrAttrRef, disp))
            | SOME _ => OdfOds.CellEmpty
        in (v, disp) end

      fun handleEvent (ev : XmlStream.event) =
        case ev of
          XmlStream.StartElement {name, attributes, ...} =>
            let val uri = Option.getOpt (#uri name, "") val loc = #localName name
            in
              if uri = OdfNs.nsTable andalso loc = "table" then
                (sheetNameRef := Option.getOpt (findAttrQ (attributes, OdfNs.nsTable, "name"), "Sheet1");
                 curRowRef := 1)
              else if uri = OdfNs.nsTable andalso loc = "table-row" then
                (inRowRef := true;
                 rowRepRef := Int.max (1, Option.getOpt (Option.mapPartial Int.fromString (findAttrQ (attributes, OdfNs.nsTable, "number-rows-repeated")), 1));
                 curColRef := 1;
                 rowCellsRev := [])
              else if !inRowRef andalso uri = OdfNs.nsTable andalso loc = "covered-table-cell" then
                let val rep = Int.max (1, Option.getOpt (Option.mapPartial Int.fromString (findAttrQ (attributes, OdfNs.nsTable, "number-columns-repeated")), 1))
                in curColRef := !curColRef + rep end
              else if !inRowRef andalso uri = OdfNs.nsTable andalso loc = "table-cell" then
                (inCellRef := true;
                 cellRepRef := Int.max (1, Option.getOpt (Option.mapPartial Int.fromString (findAttrQ (attributes, OdfNs.nsTable, "number-columns-repeated")), 1));
                 cellVtRef := findAttrQ (attributes, OdfNs.nsOffice, "value-type");
                 cellValStrRef := findAttrQ (attributes, OdfNs.nsOffice, "value");
                 cellCurStrRef := findAttrQ (attributes, OdfNs.nsOffice, "currency");
                 cellDateStrRef := findAttrQ (attributes, OdfNs.nsOffice, "date-value");
                 cellTimeStrRef := findAttrQ (attributes, OdfNs.nsOffice, "time-value");
                 cellBoolStrRef := findAttrQ (attributes, OdfNs.nsOffice, "boolean-value");
                 cellStrAttrRef := findAttrQ (attributes, OdfNs.nsOffice, "string-value");
                 cellFormulaRef := findAttrQ (attributes, OdfNs.nsTable, "formula");
                 CharBuf.clear textBuf;
                 inTextPRef := false)
              else if !inCellRef andalso uri = OdfNs.nsText andalso loc = "p" then
                (if CharBuf.length textBuf > 0 then CharBuf.pushChar (textBuf, #"\n") else ();
                 inTextPRef := true)
              else if !inTextPRef andalso uri = OdfNs.nsText andalso loc = "s" then
                let val cnt = Int.min (4096, Int.max (0, Option.getOpt (Option.mapPartial Int.fromString (findAttrQ (attributes, OdfNs.nsText, "c")), 1)))
                in CharBuf.pushString (textBuf, CharVector.tabulate (cnt, fn _ => #" ")) end
              else if !inTextPRef andalso uri = OdfNs.nsText andalso loc = "tab" then
                CharBuf.pushChar (textBuf, #"\t")
              else if !inTextPRef andalso uri = OdfNs.nsText andalso loc = "line-break" then
                CharBuf.pushChar (textBuf, #"\n")
              else ()
            end
        | XmlStream.Characters {text, ...} =>
            if !inTextPRef then CharBuf.pushString (textBuf, text) else ()
        | XmlStream.EndElement name =>
            let val uri = Option.getOpt (#uri name, "") val loc = #localName name
            in
              if uri = OdfNs.nsText andalso loc = "p" then inTextPRef := false
              else if !inCellRef andalso uri = OdfNs.nsTable andalso loc = "table-cell" then
                let
                  val (v, disp) = decodeCurCell ()
                  val col0 = !curColRef
                  val rep = !cellRepRef
                  val () = inCellRef := false
                  val () = curColRef := col0 + rep
                  val nonEmptyVal = case v of OdfOds.CellEmpty => false | _ => true
                in
                  if nonEmptyVal orelse isSome (!cellFormulaRef) then
                    rowCellsRev := (col0, rep, v, !cellFormulaRef, disp) :: !rowCellsRev
                  else ()
                end
              else if !inRowRef andalso uri = OdfNs.nsTable andalso loc = "table-row" then
                let
                  val () = inRowRef := false
                  val r0 = !curRowRef
                  val rRep = !rowRepRef
                  val nonEmpty = List.rev (!rowCellsRev)
                  val () = rowCellsRev := []
                  val () = curRowRef := r0 + rRep
                in
                  if null nonEmpty then ()
                  else
                    let
                      val cellsPerRow = List.foldl (fn ((_, cRep, _, _, _), s) => s + cRep) 0 nonEmpty
                      val newRows = !expandedRows + rRep
                      val newCells = !expandedCells + rRep * cellsPerRow
                      val () =
                        if newRows > #maxExpandedRows lim orelse newCells > #maxExpandedCells lim then
                          raise OdfPackage.OdfError {
                            kind = OdfPackage.SecurityLimitExceeded,
                            entry = SOME "content.xml",
                            message = "ODF streaming spreadsheet repetition bomb exceeded limit"
                          }
                        else (expandedRows := newRows; expandedCells := newCells)
                      val expandedRowCells =
                        List.concat (List.map (fn (c0, cRep, v, fOpt, d) =>
                          List.tabulate (cRep, fn dc => {col = c0 + dc, value = v, formula = fOpt, displayText = d})) nonEmpty)
                      fun emit dr =
                        if dr >= rRep then ()
                        else
                          (accRef := f ({sheetName = !sheetNameRef, row = r0 + dr, cells = expandedRowCells}, !accRef);
                           emit (dr + 1))
                    in emit 0 end
                end
              else ()
            end
        | _ => ()

      fun feedSlice (sl : Word8VectorSlice.slice) : unit =
        let
          val n = Word8VectorSlice.length sl
          val chunkSz = 4096
          fun lp off =
            if off >= n then ()
            else
              let
                val take = Int.min (chunkSz, n - off)
                val sub = Word8VectorSlice.subslice (sl, off, SOME take)
                val (evs, dec') = XmlStream.feed (!decRef, sub)
                val () = decRef := dec'
                val () = List.app (fn (ev, _) => handleEvent ev) evs
              in
                lp (off + take)
              end
        in
          lp 0
        end
        handle XmlPos.XmlError e =>
          raise OdfPackage.OdfError {kind = OdfPackage.XmlError e, entry = SOME "content.xml", message = XmlPos.formatError e}

      val () = OdfPackage.streamEntry (pkg, "content.xml", feedSlice)
      val tailEvs = XmlStream.finishPush (!decRef)
        handle XmlPos.XmlError e =>
          raise OdfPackage.OdfError {kind = OdfPackage.XmlError e, entry = SOME "content.xml", message = XmlPos.formatError e}
      val () = List.app (fn (ev, _) => handleEvent ev) tailEvs
    in
      !accRef
    end

  fun appRows lim pkg f = foldRows lim pkg (fn (r, ()) => f r) ()

  (* ---- O(1)-Memory Streaming .ods Writer ---- *)

  type writer = {
    version : OdfNs.odf_version,
    zipWriter : ZipStream.writer,
    entryWriter : ZipStream.entry_writer,
    xmlWriter : XmlStream.writer,
    inSheet : bool ref,
    finished : bool ref
  }

  type sheet_writer = writer

  fun qn (ns, pref, loc) : XmlName.qname = {uri = SOME ns, prefix = SOME pref, localName = loc}
  fun rawA (ns, pref, loc, v) : XmlStream.raw_attr =
    {name = qn (ns, pref, loc), value = v, attrType = XmlDtd.CData, specified = true}

  fun initWriter (ver : OdfNs.odf_version, zw : ZipStream.writer) : writer =
    let
      val mime = OdfNs.mimeTypeOf OdfNs.Spreadsheet
      (* Entry 0: uncompressed mimetype at exact byte offset 30, zero extra fields! *)
      val () = ZipStream.addStoredRaw zw {name = "mimetype", data = Byte.stringToBytes mime, dosTime = NONE}
      val ew = ZipStream.beginEntry zw (Zip.makeEntryHeader "content.xml")
      val xw = XmlStream.writerToByteSink XmlStream.defaultWriteOptions
                 (fn sl => ZipStream.writeChunk (ew, sl))
      val () = XmlStream.writeEvent (xw, XmlStream.XmlDecl {version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE})
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qn (OdfNs.nsOffice, "office", "document-content"),
        namespaces = [
          {prefix = SOME "office", uri = OdfNs.nsOffice},
          {prefix = SOME "table", uri = OdfNs.nsTable},
          {prefix = SOME "text", uri = OdfNs.nsText}
        ],
        attributes = [rawA (OdfNs.nsOffice, "office", "version", OdfNs.versionToString ver)],
        empty = false
      })
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qn (OdfNs.nsOffice, "office", "body"), namespaces = [], attributes = [], empty = false
      })
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qn (OdfNs.nsOffice, "office", "spreadsheet"), namespaces = [], attributes = [], empty = false
      })
    in
      {version = ver, zipWriter = zw, entryWriter = ew, xmlWriter = xw,
       inSheet = ref false, finished = ref false}
    end

  fun writeToFile {version, zipOptions} path =
    initWriter (version, ZipStream.writeToFile zipOptions path)

  fun writeToBytes {version, zipOptions} =
    let val (zw, done) = ZipStream.writeToBytes zipOptions
    in (initWriter (version, zw), done) end

  fun closeActiveSheet (w : writer) : unit =
    if !(#inSheet w) then
      (#inSheet w := false;
       XmlStream.writeEvent (#xmlWriter w, XmlStream.EndElement (qn (OdfNs.nsTable, "table", "table"))))
    else ()

  fun endSheet (sw : sheet_writer) : unit = closeActiveSheet sw

  fun beginSheet (w : writer) (name : string) : sheet_writer =
    let
      val () = closeActiveSheet w
      val xw = #xmlWriter w
    in
      #inSheet w := true;
      XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qn (OdfNs.nsTable, "table", "table"),
        namespaces = [],
        attributes = [rawA (OdfNs.nsTable, "table", "name", name)],
        empty = false
      });
      XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qn (OdfNs.nsTable, "table", "table-column"),
        namespaces = [], attributes = [], empty = true
      });
      XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsTable, "table", "table-column")));
      w
    end

  fun writeRow (sw : sheet_writer) (cells : OdfOds.cell_value list) : unit =
    let
      val xw = #xmlWriter sw
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qn (OdfNs.nsTable, "table", "table-row"), namespaces = [], attributes = [], empty = false
      })
      fun writeCell (cv : OdfOds.cell_value) =
        let
          val (attrs, dispOpt) =
            case cv of
              OdfOds.CellEmpty => ([], NONE)
            | OdfOds.CellFloat r =>
                let val s = OdfUnit.formatReal r
                in ([rawA (OdfNs.nsOffice, "office", "value-type", "float"), rawA (OdfNs.nsOffice, "office", "value", s)], SOME s) end
            | OdfOds.CellPercentage r =>
                let val s = OdfUnit.formatReal r
                in ([rawA (OdfNs.nsOffice, "office", "value-type", "percentage"), rawA (OdfNs.nsOffice, "office", "value", s)], SOME (OdfUnit.formatReal (r * 100.0) ^ "%")) end
            | OdfOds.CellCurrency {amount, currency} =>
                let val s = OdfUnit.formatReal amount
                in ([rawA (OdfNs.nsOffice, "office", "value-type", "currency"), rawA (OdfNs.nsOffice, "office", "value", s), rawA (OdfNs.nsOffice, "office", "currency", currency)], SOME (currency ^ " " ^ s)) end
            | OdfOds.CellDate ds => ([rawA (OdfNs.nsOffice, "office", "value-type", "date"), rawA (OdfNs.nsOffice, "office", "date-value", ds)], SOME ds)
            | OdfOds.CellTime dur =>
                let val s = OdfUnit.formatIsoDuration dur
                in ([rawA (OdfNs.nsOffice, "office", "value-type", "time"), rawA (OdfNs.nsOffice, "office", "time-value", s)], SOME s) end
            | OdfOds.CellBool b =>
                let val s = if b then "true" else "false"
                in ([rawA (OdfNs.nsOffice, "office", "value-type", "boolean"), rawA (OdfNs.nsOffice, "office", "boolean-value", s)], SOME (if b then "TRUE" else "FALSE")) end
            | OdfOds.CellString s => ([rawA (OdfNs.nsOffice, "office", "value-type", "string")], SOME s)
        in
          case dispOpt of
            NONE =>
              (XmlStream.writeEvent (xw, XmlStream.StartElement {
                 name = qn (OdfNs.nsTable, "table", "table-cell"), namespaces = [], attributes = [], empty = true
               });
               XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsTable, "table", "table-cell"))))
          | SOME txt =>
              (XmlStream.writeEvent (xw, XmlStream.StartElement {
                 name = qn (OdfNs.nsTable, "table", "table-cell"), namespaces = [], attributes = attrs, empty = false
               });
               XmlStream.writeEvent (xw, XmlStream.StartElement {
                 name = qn (OdfNs.nsText, "text", "p"), namespaces = [], attributes = [], empty = false
               });
               XmlStream.writeEvent (xw, XmlStream.Characters {text = txt, ignorable = false, cdata = false});
               XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsText, "text", "p")));
               XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsTable, "table", "table-cell"))))
        end
      val () = List.app writeCell cells
    in
      XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsTable, "table", "table-row")))
    end

  fun finishWriter (w : writer) : unit =
    if !(#finished w) then ()
    else
      let
        val () = #finished w := true
        val () = closeActiveSheet w
        val xw = #xmlWriter w
        val () = XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsOffice, "office", "spreadsheet")))
        val () = XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsOffice, "office", "body")))
        val () = XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsOffice, "office", "document-content")))
        val () = XmlStream.finishWriter xw
        val () = ZipStream.endEntry (#entryWriter w)
        val verStr = OdfNs.versionToString (#version w)
        val mfStr =
          "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ^
          "<manifest:manifest xmlns:manifest=\"" ^ OdfNs.nsManifest ^ "\" manifest:version=\"" ^ verStr ^ "\">" ^
          "<manifest:file-entry manifest:full-path=\"/\" manifest:version=\"" ^ verStr ^ "\" manifest:media-type=\"" ^ OdfNs.mimeTypeOf OdfNs.Spreadsheet ^ "\"/>" ^
          "<manifest:file-entry manifest:full-path=\"content.xml\" manifest:media-type=\"text/xml\"/>" ^
          "</manifest:manifest>"
        val () = ZipStream.addEntry (#zipWriter w) (Zip.makeEntryHeader "META-INF/manifest.xml", Byte.stringToBytes mfStr)
      in
        ZipStream.finishWriter (#zipWriter w)
      end
end
