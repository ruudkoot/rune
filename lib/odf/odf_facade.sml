(* Unified OASIS OpenDocument Format (ODF) convenience facade
   (docs/plans/lib/odf.md, M10).

   Implements: ODF *)
structure Odf :> ODF =
struct
  type summary = {
    kind : OdfNs.doc_kind,
    version : OdfNs.odf_version,
    mimeType : string,
    isFlatXml : bool,
    isEncrypted : bool,
    entryCount : int,
    title : string option,
    creator : string option
  }

  fun detectKind (bv : Word8Vector.vector) : OdfNs.doc_kind option =
    let
      val p = OdfPackage.openBytes bv
      val k = (OdfPackage.kindOf p before OdfPackage.close p) handle ex => (OdfPackage.close p; raise ex)
    in SOME k end
    handle _ => NONE

  fun summarize (pkg : OdfPackage.package) : summary =
    let
      val metaOpt = (OdfPackage.metadata pkg) handle _ => NONE
    in
      {
        kind = OdfPackage.kindOf pkg,
        version = OdfPackage.versionOf pkg,
        mimeType = OdfPackage.mimeType pkg,
        isFlatXml = OdfPackage.isFlatXml pkg,
        isEncrypted = OdfPackage.isEncrypted pkg,
        entryCount = length (OdfPackage.listEntries pkg),
        title = Option.mapPartial #title metaOpt,
        creator = Option.mapPartial #creator metaOpt
      }
    end

  fun extractChartText (ch : OdfChart.chart) : string =
    let
      val parts =
        (case #title ch of SOME t => [t] | NONE => [])
        @ (case #subtitle ch of SOME s => [s] | NONE => [])
        @ List.mapPartial #label (#series ch)
        @ (#categories ch)
    in
      String.concatWith "\n" (List.filter (fn s => s <> "") parts)
    end

  fun extractText (pkg : OdfPackage.package) : string =
    case OdfPackage.kindOf pkg of
      OdfNs.Text => OdfOdt.extractText (OdfOdt.fromPackage pkg)
    | OdfNs.TextTemplate => OdfOdt.extractText (OdfOdt.fromPackage pkg)
    | OdfNs.TextMaster => OdfOdt.extractText (OdfOdt.fromPackage pkg)
    | OdfNs.Spreadsheet => OdfOds.extractText (OdfOds.fromPackage pkg)
    | OdfNs.SpreadsheetTemplate => OdfOds.extractText (OdfOds.fromPackage pkg)
    | OdfNs.Presentation => OdfOdp.extractText (OdfOdp.fromPackage pkg)
    | OdfNs.PresentationTemplate => OdfOdp.extractText (OdfOdp.fromPackage pkg)
    | OdfNs.Graphics => OdfOdp.extractText (OdfOdp.fromPackage pkg)
    | OdfNs.GraphicsTemplate => OdfOdp.extractText (OdfOdp.fromPackage pkg)
    | OdfNs.Formula => OdfMath.toPlainText (OdfMath.parseDocument (OdfPackage.readEntryXml (pkg, "content.xml")))
    | OdfNs.Chart => extractChartText (OdfChart.parse (OdfPackage.readEntryXml (pkg, "content.xml")))
    | _ =>
        if OdfPackage.hasEntry (pkg, "content.xml") then
          Xml.textContent (#root (OdfPackage.readEntryXml (pkg, "content.xml")))
        else ""

  val toFlatXml = OdfPackage.toFlatXml
  val fromFlatXml = OdfPackage.fromFlatXml
  val toPretty = OdfPackage.toPretty
end
