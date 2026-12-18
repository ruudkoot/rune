(* Constant-memory O(1)-per-row streaming SpreadsheetML worksheet reader and
   writer (docs/plans/lib/ooxml.md, M8).

   Implements: OOXML_XLSX_STREAM *)
structure OoxmlXlsxStream :> OOXML_XLSX_STREAM =
struct
  type streamed_row = {
    rowIndex : int,
    cells : OoxmlXlsx.cell list
  }

  fun rawAttr (attrs : XmlStream.raw_attr list, loc : string) : string option =
    case List.find (fn a => #localName (#name a) = loc) attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun parseIntA s = Int.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim s))
  fun parseRealA s = Real.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim s))
  fun fmtRealA r = String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 15)) r)

  (* ---- O(1)-memory streaming pull reader via Opc.streamPart -> XmlStream.pushDecoder ---- *)

  fun foldRows (wb : OoxmlXlsx.workbook, sh : OoxmlXlsx.sheet_info) (f : streamed_row * 'a -> 'a) (init : 'a) : 'a =
    if #isChartsheet sh orelse not (Opc.hasPart (OoxmlXlsx.packageOf wb, #partName sh)) then init
    else
      let
        val sst = OoxmlXlsx.sharedStrings wb
        val accRef = ref init
        val decRef = ref (XmlStream.pushDecoder XmlConfig.default)
        val inRow = ref false
        val curRowIdx = ref 0
        val nextAutoRow = ref 0
        val nextAutoCol = ref 0
        val rowCellsRev = ref ([] : OoxmlXlsx.cell list)
        val inCell = ref false
        val cRow = ref 0
        val cCol = ref 0
        val cType = ref "n"
        val cStyle = ref (NONE : int option)
        val inV = ref false
        val inF = ref false
        val inIsT = ref false
        val inRPh = ref false
        val vBufRev = ref ([] : string list)
        val fBufRev = ref ([] : string list)
        val isBufRev = ref ([] : string list)

        fun onEvent (ev, _) =
          case ev of
            XmlStream.StartElement {name, attributes, ...} =>
              (case #localName name of
                 "row" =>
                   let
                     val rIdx =
                       case Option.mapPartial parseIntA (rawAttr (attributes, "r")) of
                         SOME r1 => (nextAutoRow := r1; r1 - 1)
                       | NONE => let val r = !nextAutoRow in nextAutoRow := r + 1; r end
                   in
                     inRow := true; curRowIdx := rIdx; nextAutoCol := 0; rowCellsRev := []
                   end
               | "c" =>
                   if !inRow then
                     let
                       val (r, c) =
                         case Option.mapPartial OoxmlFormula.parseA1 (rawAttr (attributes, "r")) of
                           SOME cr => (nextAutoCol := #col cr + 1; (#row cr, #col cr))
                         | NONE => let val col = !nextAutoCol in nextAutoCol := col + 1; (!curRowIdx, col) end
                     in
                       inCell := true; cRow := r; cCol := c;
                       cType := Option.getOpt (rawAttr (attributes, "t"), "n");
                       cStyle := Option.mapPartial parseIntA (rawAttr (attributes, "s"));
                       vBufRev := []; fBufRev := []; isBufRev := []
                     end
                   else ()
               | "v" => if !inCell then inV := true else ()
               | "f" => if !inCell then inF := true else ()
               | "rPh" => if !inCell then inRPh := true else ()
               | "t" => if !inCell andalso not (!inRPh) then inIsT := true else ()
               | _ => ())
          | XmlStream.Characters {text, ...} =>
              if !inV then vBufRev := text :: !vBufRev
              else if !inF then fBufRev := text :: !fBufRev
              else if !inIsT then isBufRev := text :: !isBufRev
              else ()
          | XmlStream.EndElement name =>
              (case #localName name of
                 "v" => inV := false
               | "f" => inF := false
               | "rPh" => inRPh := false
               | "t" => inIsT := false
               | "c" =>
                   if !inCell then
                     let
                       val vTxt = String.concat (List.rev (!vBufRev))
                       val isTxt = OoxmlNs.decodeXstring (String.concat (List.rev (!isBufRev)))
                       val fTxt = String.concat (List.rev (!fBufRev))
                       val value =
                         case !cType of
                           "s" =>
                             (case parseIntA vTxt of
                                SOME idx => if idx >= 0 andalso idx < Vector.length sst then OoxmlXlsx.CString (Vector.sub (sst, idx)) else OoxmlXlsx.CEmpty
                              | NONE => OoxmlXlsx.CEmpty)
                         | "inlineStr" => OoxmlXlsx.CString isTxt
                         | "str" => OoxmlXlsx.CString (OoxmlNs.decodeXstring vTxt)
                         | "b" => OoxmlXlsx.CBool (Option.getOpt (OoxmlUnit.parseOnOff vTxt, false))
                         | "e" => OoxmlXlsx.CError (Option.getOpt (OoxmlFormula.parseError vTxt, OoxmlFormula.ErrValue))
                         | "d" =>
                             (OoxmlXlsx.CDate (CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond (Ascii.trim vTxt))
                              handle _ => OoxmlXlsx.CString vTxt)
                         | _ => (case parseRealA vTxt of SOME r => OoxmlXlsx.CNumber r | NONE => OoxmlXlsx.CEmpty)
                       val fOpt = if size fTxt > 0 then SOME {text = fTxt, kind = OoxmlXlsx.FNormal} else NONE
                       val cell : OoxmlXlsx.cell = {
                         row = !cRow, col = !cCol, value = value,
                         styleIdx = !cStyle, formula = fOpt, raw = NONE
                       }
                     in
                       rowCellsRev := cell :: !rowCellsRev;
                       inCell := false
                     end
                   else ()
               | "row" =>
                   if !inRow then
                     (inRow := false;
                      accRef := f ({rowIndex = !curRowIdx, cells = List.rev (!rowCellsRev)}, !accRef);
                      rowCellsRev := [])
                   else ()
               | _ => ())
          | _ => ()

        val () =
          Opc.streamPart (OoxmlXlsx.packageOf wb, #partName sh, fn sl =>
            let
              val (bv, base, len) = Word8VectorSlice.base sl
              fun feedChunks off =
                if off >= len then ()
                else
                  let
                    val take = Int.min (4096, len - off)
                    val subSl = Word8VectorSlice.slice (bv, base + off, SOME take)
                    val (evs, dec') = XmlStream.feed (!decRef, subSl)
                  in
                    decRef := dec';
                    List.app onEvent evs;
                    feedChunks (off + take)
                  end
            in feedChunks 0 end)
        val tailEvs = XmlStream.finishPush (!decRef)
        val () = List.app onEvent tailEvs
      in !accRef end

  fun appRows pair f = foldRows pair (fn (row, ()) => f row) ()

  (* ---- O(1)-memory streaming writer via XmlStream.writerToByteSink -> ZipStream ---- *)

  type writer = {
    conf : OoxmlNs.conformance,
    dateSys : OoxmlNumFmt.date_system,
    zWriter : ZipStream.writer,
    sheetsRev : (int * string) list ref,
    nextIdx : int ref,
    activeSheet : bool ref
  }

  type sheet_writer = {
    parent : writer,
    ew : ZipStream.entry_writer,
    xw : XmlStream.writer,
    nsUri : string,
    closed : bool ref
  }

  fun writeToFile {conformance, dateSystem, zipOptions} path : writer = {
    conf = conformance, dateSys = dateSystem,
    zWriter = ZipStream.writeToFile zipOptions path,
    sheetsRev = ref [], nextIdx = ref 1, activeSheet = ref false
  }

  fun writeToBytes {conformance, dateSystem, zipOptions} : writer * (unit -> Word8Vector.vector) =
    let val (zw, done) = ZipStream.writeToBytes zipOptions
    in
      ({conf = conformance, dateSys = dateSystem, zWriter = zw,
        sheetsRev = ref [], nextIdx = ref 1, activeSheet = ref false},
       done)
    end

  fun qSml (nsUri, loc) : XmlName.qname = {uri = SOME nsUri, prefix = NONE, localName = loc}
  fun rawAttrOf (k, v) : XmlStream.raw_attr = {name = XmlBuild.uname k, value = v, attrType = XmlDtd.CData, specified = true}

  fun beginSheet (w : writer) (name : string) : sheet_writer =
    let
      val () = if !(#activeSheet w) then raise Fail "OoxmlXlsxStream: close previous sheet before beginSheet" else ()
      val idx = !(#nextIdx w)
      val () = #nextIdx w := idx + 1
      val () = #sheetsRev w := (idx, name) :: !(#sheetsRev w)
      val () = #activeSheet w := true
      val entryName = "xl/worksheets/sheet" ^ Int.toString idx ^ ".xml"
      val ew = ZipStream.beginEntry (#zWriter w) (Zip.makeEntryHeader entryName)
      val xw = XmlStream.writerToByteSink
                 {version = XmlName.V1_0, writeXmlDecl = true, encoding = Encoding.Utf8, emptyElementSyntax = true}
                 (fn sl => ZipStream.writeChunk (ew, sl))
      val nsUri = OoxmlNs.nsUri (#conf w, OoxmlNs.NsSml)
      val rUri = OoxmlNs.nsUri (#conf w, OoxmlNs.NsRel)
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qSml (nsUri, "worksheet"),
        namespaces = [{prefix = NONE, uri = nsUri}, {prefix = SOME "r", uri = rUri}],
        attributes = [], empty = false
      })
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qSml (nsUri, "sheetData"), namespaces = [], attributes = [], empty = false
      })
    in
      {parent = w, ew = ew, xw = xw, nsUri = nsUri, closed = ref false}
    end

  fun writeRow (sw : sheet_writer) {rowIndex : int, cells : (int * OoxmlXlsx.cell_value) list} =
    let
      val xw = #xw sw
      val ns = #nsUri sw
      val r1 = rowIndex + 1
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qSml (ns, "row"), namespaces = [],
        attributes = [rawAttrOf ("r", Int.toString r1)], empty = false
      })
      fun emitCell (col, cv) =
        let
          val a1 = OoxmlFormula.formatA1 {row = rowIndex, col = col, rowAbs = false, colAbs = false}
          fun emitV (tOpt, txt) =
            let
              val attrs = rawAttrOf ("r", a1) :: (case tOpt of SOME t => [rawAttrOf ("t", t)] | NONE => [])
            in
              XmlStream.writeEvent (xw, XmlStream.StartElement {name = qSml (ns, "c"), namespaces = [], attributes = attrs, empty = false});
              XmlStream.writeEvent (xw, XmlStream.StartElement {name = qSml (ns, "v"), namespaces = [], attributes = [], empty = false});
              XmlStream.writeEvent (xw, XmlStream.Characters {text = txt, ignorable = false, cdata = false});
              XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "v")));
              XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "c")))
            end
        in
          case cv of
            OoxmlXlsx.CEmpty => ()
          | OoxmlXlsx.CNumber r => emitV (NONE, fmtRealA r)
          | OoxmlXlsx.CBool b => emitV (SOME "b", if b then "1" else "0")
          | OoxmlXlsx.CError e => emitV (SOME "e", OoxmlFormula.errorToString e)
          | OoxmlXlsx.CDate pl =>
              (case #conf (#parent sw) of
                 OoxmlNs.Strict => emitV (SOME "d", CalendarFormat.toIsoPlain pl)
               | OoxmlNs.Transitional => emitV (NONE, fmtRealA (OoxmlNumFmt.dateTimeToSerial (#dateSys (#parent sw)) pl)))
          | OoxmlXlsx.CString str =>
              let
                val enc = OoxmlNs.encodeXstring str
                val spAttr =
                  if size enc > 0 andalso (String.sub (enc, 0) = #" " orelse String.sub (enc, size enc - 1) = #" ")
                  then [{name = {uri = SOME XmlName.xmlNamespace, prefix = SOME "xml", localName = "space"}, value = "preserve", attrType = XmlDtd.CData, specified = true}]
                  else []
              in
                XmlStream.writeEvent (xw, XmlStream.StartElement {
                  name = qSml (ns, "c"), namespaces = [],
                  attributes = [rawAttrOf ("r", a1), rawAttrOf ("t", "inlineStr")], empty = false
                });
                XmlStream.writeEvent (xw, XmlStream.StartElement {name = qSml (ns, "is"), namespaces = [], attributes = [], empty = false});
                XmlStream.writeEvent (xw, XmlStream.StartElement {name = qSml (ns, "t"), namespaces = [], attributes = spAttr, empty = false});
                XmlStream.writeEvent (xw, XmlStream.Characters {text = enc, ignorable = false, cdata = false});
                XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "t")));
                XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "is")));
                XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "c")))
              end
        end
      val () = List.app emitCell cells
      val () = XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "row")))
    in () end

  fun endSheet (sw : sheet_writer) =
    if !(#closed sw) then ()
    else
      let
        val xw = #xw sw
        val ns = #nsUri sw
      in
        #closed sw := true;
        XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "sheetData")));
        XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "worksheet")));
        XmlStream.finishWriter xw;
        ZipStream.endEntry (#ew sw);
        #activeSheet (#parent sw) := false
      end

  fun finishWriter (w : writer) =
    let
      val () = if !(#activeSheet w) then raise Fail "OoxmlXlsxStream: active sheet not closed before finishWriter" else ()
      val conf = #conf w
      val zw = #zWriter w
      val sheets = List.rev (!(#sheetsRev w))
      val xmlCfg : Xml.write_config = {writeXmlDecl = true, emptyElementSyntax = true, escapeNonAscii = false}
      fun emitDoc (entryName, root) =
        let
          val doc : Xml.document = {
            version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
            baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
          }
        in ZipStream.addEntry zw (Zip.makeEntryHeader entryName, Byte.stringToBytes (Xml.write xmlCfg doc)) end

      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (conf, OoxmlNs.NsSml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsRel)}
      val pr = XmlBuild.ns {prefix = NONE, uri = "http://schemas.openxmlformats.org/package/2006/relationships"}
      val ct = XmlBuild.ns {prefix = NONE, uri = "http://schemas.openxmlformats.org/package/2006/content-types"}

      val sheetNodes =
        List.map (fn (idx, nm) =>
          #node s "sheet" [XmlBuild.attr ("name", nm), XmlBuild.attr ("sheetId", Int.toString idx),
                           #attr r ("id", "rId" ^ Int.toString idx)] []) sheets
      val wbPrAttrs =
        case #dateSys w of
          OoxmlNumFmt.Date1904 => [XmlBuild.attr ("date1904", OoxmlUnit.formatOnOff conf true)]
        | OoxmlNumFmt.Date1900 => []
      val () = emitDoc ("xl/workbook.xml", #el s "workbook" [#decl s, #decl r] [
        #node s "workbookPr" wbPrAttrs [],
        #node s "sheets" [] sheetNodes
      ])
      val wbRelNodes =
        List.map (fn (idx, _) =>
          #node pr "Relationship" [
            XmlBuild.attr ("Id", "rId" ^ Int.toString idx),
            XmlBuild.attr ("Type", OoxmlNs.relUri (conf, OoxmlNs.RelWorksheet)),
            XmlBuild.attr ("Target", "worksheets/sheet" ^ Int.toString idx ^ ".xml")
          ] []) sheets
        @ [#node pr "Relationship" [
            XmlBuild.attr ("Id", "rId" ^ Int.toString (length sheets + 1)),
            XmlBuild.attr ("Type", OoxmlNs.relUri (conf, OoxmlNs.RelStyles)),
            XmlBuild.attr ("Target", "styles.xml")
          ] []]
      val () = emitDoc ("xl/_rels/workbook.xml.rels", #el pr "Relationships" [#decl pr] wbRelNodes)
      val () = emitDoc ("_rels/.rels", #el pr "Relationships" [#decl pr] [
        #node pr "Relationship" [
          XmlBuild.attr ("Id", "rId1"),
          XmlBuild.attr ("Type", OoxmlNs.relUri (conf, OoxmlNs.RelOfficeDocument)),
          XmlBuild.attr ("Target", "xl/workbook.xml")
        ] []
      ])
      val () = emitDoc ("xl/styles.xml", #el s "styleSheet" [#decl s] [
        #node s "fonts" [XmlBuild.attr ("count", "1")] [#node s "font" [] [#node s "sz" [XmlBuild.attr ("val", "11")] [], #node s "name" [XmlBuild.attr ("val", "Calibri")] []]],
        #node s "fills" [XmlBuild.attr ("count", "2")] [
          #node s "fill" [] [#node s "patternFill" [XmlBuild.attr ("patternType", "none")] []],
          #node s "fill" [] [#node s "patternFill" [XmlBuild.attr ("patternType", "gray125")] []]
        ],
        #node s "borders" [XmlBuild.attr ("count", "1")] [#node s "border" [] [#node s "left" [] [], #node s "right" [] [], #node s "top" [] [], #node s "bottom" [] [], #node s "diagonal" [] []]],
        #node s "cellStyleXfs" [XmlBuild.attr ("count", "1")] [#node s "xf" [XmlBuild.attr ("numFmtId", "0"), XmlBuild.attr ("fontId", "0"), XmlBuild.attr ("fillId", "0"), XmlBuild.attr ("borderId", "0")] []],
        #node s "cellXfs" [XmlBuild.attr ("count", "1")] [#node s "xf" [XmlBuild.attr ("numFmtId", "0"), XmlBuild.attr ("fontId", "0"), XmlBuild.attr ("fillId", "0"), XmlBuild.attr ("borderId", "0"), XmlBuild.attr ("xfId", "0")] []]
      ])
      val sheetOverrides =
        List.map (fn (idx, _) =>
          #node ct "Override" [
            XmlBuild.attr ("PartName", "/xl/worksheets/sheet" ^ Int.toString idx ^ ".xml"),
            XmlBuild.attr ("ContentType", "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
          ] []) sheets
      val () = emitDoc ("[Content_Types].xml", #el ct "Types" [#decl ct] (
        [#node ct "Default" [XmlBuild.attr ("Extension", "rels"), XmlBuild.attr ("ContentType", "application/vnd.openxmlformats-package.relationships+xml")] [],
         #node ct "Default" [XmlBuild.attr ("Extension", "xml"), XmlBuild.attr ("ContentType", "application/xml")] [],
         #node ct "Override" [XmlBuild.attr ("PartName", "/xl/workbook.xml"), XmlBuild.attr ("ContentType", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")] [],
         #node ct "Override" [XmlBuild.attr ("PartName", "/xl/styles.xml"), XmlBuild.attr ("ContentType", "application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml")] []]
        @ sheetOverrides
      ))
      val () = ZipStream.finishWriter zw
    in () end
end
