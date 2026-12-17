(* Example: Build an .odp presentation deck, clone and reorder slides, and
   round-trip to Flat XML (.fodp) and back. *)
structure OdpDeckAndFlatXml =
struct
  fun main () =
    let
      val ed = OdfOdp.createPresentationEditor {version = OdfNs.V1_3}
      val _ = OdfOdp.addTitleAndBodySlide ed {
        name = "Intro", title = "Rune ODF Library",
        bullets = ["ODF 1.2/1.3/1.4", "Pure SML '97"],
        notes = SOME "Opening slide notes"
      }
      val _ = OdfOdp.clonePage ed {pageIdx = 0, newName = "Summary"}
      val bv = OdfOdp.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdp.closeEditor ed

      val deck = OdfOdp.openBytes bv
      val flat = Odf.toFlatXml (OdfOdp.packageOf deck)
      val flatPkg = Odf.fromFlatXml flat
      val cnt = OdfOdp.pageCount (OdfOdp.fromPackage flatPkg)
      val () = OdfOdp.close deck
    in
      print ("slides_after_flat_xml_roundtrip=" ^ Int.toString cnt ^ "\n")
    end
end
val () = OdpDeckAndFlatXml.main ()
