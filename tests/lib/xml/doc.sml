(* libraries: test/unit encoding xml *)
(* Lossless minimal-diff CST updating (`XmlDoc`), encoding/BOM/CRLF
   preservation, `findById`/`findElements`, surgical edits, and atomic file I/O. *)
structure XmlDocTests =
struct
  val check = Expect.that

  fun testZeroEditAndMinimalDiff () =
    let
      val src =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\r\n" ^
        "<!-- Header comment -->\r\n" ^
        "<catalog xml:lang='en'>\r\n" ^
        "  <!-- keep item 1 -->\r\n" ^
        "  <item id='i1' status='draft'>First</item>\r\n" ^
        "  <item xml:id=\"i2\" empty=\"1\"/>\r\n" ^
        "</catalog>\r\n"
      val d0 = XmlDoc.parse src
      val st0 = XmlDoc.diffStats d0
      val () = check ("zero-edit toString verbatim", XmlDoc.toString d0 = src)
      val () = check ("zero-edit 100% preserved",
        #preservedBytes st0 = #totalBytes st0
        andalso #rewrittenNodes st0 = 0
        andalso #insertedNodes st0 = 0
        andalso #deletedNodes st0 = 0)

      val p1 = valOf (XmlDoc.findById (d0, "i1"))
      val p2 = valOf (XmlDoc.findById (d0, "i2"))
      val items = XmlDoc.findElements (d0, {uri = NONE, localName = "item"})
      val () = check ("findById and findElements",
        p1 = [0] andalso p2 = [1] andalso items = [[0], [1]])

      (* Surgical attribute update preserves single quotes and header/comments *)
      val d1 = XmlDoc.setAttr (d0, p1, XmlBuild.uname "status", "final")
      val s1 = XmlDoc.toString d1
      val st1 = XmlDoc.diffStats d1
      val () = check ("setAttr preserves single quotes and comments",
        String.isSubstring "status='final'" s1
        andalso String.isSubstring "<!-- Header comment -->\r\n" s1
        andalso String.isSubstring "<!-- keep item 1 -->\r\n" s1)
      val () = check ("setAttr diffStats preserves majority",
        #preservedBytes st1 * 2 > #totalBytes st1 andalso #rewrittenNodes st1 = 1)

      (* setText, removeAttr, appendChild, prependChild, insertBefore, insertAfter, replaceNode, deleteNode *)
      val d2 = XmlDoc.setText (d1, p1, "Updated & safe")
      val () = check ("setText escapes ampersand",
        String.isSubstring ">Updated &amp; safe<" (XmlDoc.toString d2))
      val d3 = XmlDoc.removeAttr (d2, p1, XmlBuild.uname "status")
      val () = check ("removeAttr removes status",
        not (String.isSubstring "status=" (XmlDoc.toString d3)))
      val d4 = XmlDoc.appendChild (d0, p2, Xml.Text "body")
      val () = check ("appendChild materializes empty element",
        String.isSubstring ">body</item>" (XmlDoc.toString d4))
      val d5 = XmlDoc.prependChild (d4, p2, Xml.Element (XmlBuild.el "tag" [] []))
      val () = check ("prependChild places tag before text",
        String.isSubstring "<tag/>body</item>" (XmlDoc.toString d5))
      val d6 = XmlDoc.insertBefore (d0, p2, Xml.Element (XmlBuild.el "before" [] []))
      val d7 = XmlDoc.insertAfter (d6, p1, Xml.Element (XmlBuild.el "after" [] []))
      val () = check ("insertBefore and insertAfter",
        String.isSubstring "<after/>" (XmlDoc.toString d7)
        andalso String.isSubstring "<before/>" (XmlDoc.toString d7))
      val d8 = XmlDoc.replaceNode (d0, p1, Xml.Element (XmlBuild.el "replaced" [] [Xml.Text "ok"]))
      val () = check ("replaceNode swaps element",
        String.isSubstring "<replaced>ok</replaced>" (XmlDoc.toString d8))
      val d9 = XmlDoc.deleteNode (d0, p1)
      val () = check ("deleteNode removes first item",
        length (XmlDoc.findElements (d9, {uri = NONE, localName = "item"})) = 1)

      (* Negative: delete root raises XmlError *)
      val rootDelErr =
        (ignore (XmlDoc.deleteNode (d0, [])); false)
        handle XmlPos.XmlError _ => true
      val () = check ("deleteNode at root raises XmlError", rootDelErr)
    in ()
    end

  fun testCstEdgeCases () =
    let
      fun expectSer (label, f) =
        Expect.raises (label, fn XmlPos.XmlError e => #category e = XmlPos.Serialization | _ => false, f)

      (* findById and findElements must inspect newly inserted freshElem subtrees *)
      val d0 = XmlDoc.parse "<root><a/></root>"
      val inserted = XmlBuild.node (XmlBuild.el "wrap" [XmlBuild.xmlId "w1"] [XmlBuild.node (XmlBuild.el "inner" [XmlBuild.attr ("id", "in1")] [])])
      val d1 = XmlDoc.appendChild (d0, [], inserted)
      val () = check ("findById finds freshElem id", XmlDoc.findById (d1, "w1") = SOME [1])
      val () = check ("findById finds descendant inside freshElem", XmlDoc.findById (d1, "in1") = SOME [1, 0])
      val () = check ("findElements finds descendant inside freshElem",
        XmlDoc.findElements (d1, {uri = NONE, localName = "inner"}) = [[1, 0]])

      (* setAttr validates QName, rejects xmlns, and rejects illegal chars immediately *)
      val () = expectSer ("setAttr rejects invalid QName",
        fn () => XmlDoc.setAttr (d0, [], {uri = NONE, prefix = NONE, localName = "123 bad"}, "v"))
      val () = expectSer ("setAttr rejects xmlns",
        fn () => XmlDoc.setAttr (d0, [], {uri = NONE, prefix = NONE, localName = "xmlns"}, "urn:x"))
      val () = expectSer ("setAttr rejects NUL in value",
        fn () => XmlDoc.setAttr (d0, [], XmlBuild.uname "k", "bad\000v"))

      (* XML 1.1 NEL/LS whitespace and RestrictedChar escaping in setAttr *)
      val src11 = "<?xml version=\"1.1\"?>\194\133<r\194\133a='1'/>"
      val d11 = XmlDoc.parse src11
      val () = check ("XML 1.1 NEL whitespace zero-edit verbatim", XmlDoc.toString d11 = src11)
      val d11Edit = XmlDoc.setAttr (d11, [], XmlBuild.uname "a", "\001\127\194\133\226\128\168")
      val () = check ("XML 1.1 setAttr RestrictedChar round-trips",
        Xml.attrVal (#root (XmlDoc.toDocument d11Edit), "a") = SOME "\001\127\194\133\226\128\168")

      (* Entity expanding to sibling element must not desynchronize CST qnames *)
      val dEnt = XmlDoc.parse "<!DOCTYPE r [<!ENTITY ch \"<b/>\">]><r xmlns=\"urn:u\">&ch;<c xml:id=\"  c1  \"/></r>"
      val () = check ("CST findById with entity sibling & xml:id whitespace",
        XmlDoc.findById (dEnt, "c1") = SOME [0])
      val () = check ("CST findElements with entity sibling",
        XmlDoc.findElements (dEnt, {uri = SOME "urn:u", localName = "c"}) = [[0]])

      (* ]]+> boundary safety across appendChild, prependChild, and deleteNode *)
      val dBr1 = XmlDoc.appendChild (XmlDoc.parse "<a>]]</a>", [], Xml.Text ">")
      val dBr2 = XmlDoc.prependChild (XmlDoc.parse "<a>></a>", [], Xml.Text "]]")
      val dBr3 = XmlDoc.deleteNode (XmlDoc.parse "<a>]]<b/>></a>", [0])
      val () = check ("appendChild ]]+> stays well-formed", Xml.textContent (#root (XmlDoc.toDocument dBr1)) = "]]>")
      val () = check ("prependChild ]]+> stays well-formed", Xml.textContent (#root (XmlDoc.toDocument dBr2)) = "]]>")
      val () = check ("deleteNode bridging ]]+> stays well-formed", Xml.textContent (#root (XmlDoc.toDocument dBr3)) = "]]>")
    in () end

  fun testEncodingBomAndAtomicFile () =
    let
      val src = "<note><msg>Caf\195\169</msg></note>\n"
      val utf16Bytes =
        Word8Vector.concat [
          Word8Vector.fromList [0wxFF, 0wxFE],
          Encoding.encodeString (Encoding.Utf16LE, src)
        ]
      val d0 = XmlDoc.parseBytes XmlConfig.default utf16Bytes
      val () = check ("UTF-16LE BOM zero-edit toBytes verbatim",
        XmlDoc.toBytes d0 = utf16Bytes)
      val d1 = XmlDoc.setText (d0, [0], "Th\195\169")
      val reparsed = XmlDoc.parseBytes XmlConfig.default (XmlDoc.toBytes d1)
      val () = check ("UTF-16LE edited toBytes round-trips",
        Xml.textContent (hd (Xml.childElements (#root (XmlDoc.toDocument reparsed)))) = "Th\195\169")

      val tmpPath = OS.FileSys.tmpName ()
      val () = XmlDoc.writeFile tmpPath d0
      val stats = XmlDoc.updateFile XmlConfig.default tmpPath
                    (fn d => XmlDoc.setText (d, [0], "Atomic"))
      val () = check ("updateFile recorded 1 rewrite", #rewrittenNodes stats = 1)
      val reloaded = XmlDoc.parseFile XmlConfig.default tmpPath
      val () = check ("updateFile persisted",
        Xml.textContent (hd (Xml.childElements (#root (XmlDoc.toDocument reloaded)))) = "Atomic")
      val tmpXml = OS.FileSys.tmpName ()
      val () = Xml.writeFile Xml.defaultWriteConfig tmpXml (XmlDoc.toDocument reloaded)
      val reloaded2 = Xml.parseFile XmlConfig.default tmpXml
      val () = check ("Xml.writeFile round-trips",
        Xml.textContent (hd (Xml.childElements (#root reloaded2))) = "Atomic")
      val () = OS.FileSys.remove tmpPath handle _ => ()
      val () = OS.FileSys.remove tmpXml handle _ => ()
    in ()
    end

  val tests =
    Test.describe "xml/doc"
      [Test.it "zero-edit-and-minimal-diff" testZeroEditAndMinimalDiff,
       Test.it "cst-edge-cases" testCstEdgeCases,
       Test.it "encoding-bom-and-atomic-file" testEncodingBomAndAtomicFile]
end

structure XmlDocTestsMain = Main (struct val name = "xml/doc" val tests = XmlDocTests.tests end)
val () = XmlDocTestsMain.main ()
