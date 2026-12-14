(* Declarative SVG diagram generator built with XmlBuild combinators and
   formatted cleanly via Xml.pretty (lib/pretty). *)
structure XmlSvg =
struct
  val svg = XmlBuild.ns {prefix = NONE, uri = "http://www.w3.org/2000/svg"}

  fun bar (x : int, h : int, label : string, fill : string) : Xml.node =
    let val y = 120 - h
    in
      #node svg "g" []
        [#node svg "rect"
           [XmlBuild.attr ("x", Int.toString x),
            XmlBuild.attr ("y", Int.toString y),
            XmlBuild.attr ("width", "36"),
            XmlBuild.attr ("height", Int.toString h),
            XmlBuild.attr ("fill", fill)] [],
         #node svg "text"
           [XmlBuild.attr ("x", Int.toString (x + 18)),
            XmlBuild.attr ("y", "136"),
            XmlBuild.attr ("text-anchor", "middle")]
           [XmlBuild.txt label]]
    end

  fun diagram () : Xml.document =
    let
      val root =
        #el svg "svg"
          [#decl svg,
           XmlBuild.attr ("width", "240"),
           XmlBuild.attr ("height", "150"),
           XmlBuild.attr ("viewBox", "0 0 240 150")]
          [#node svg "title" [] [XmlBuild.txt "XML 1.0 & 1.1 Conformance <100%>"],
           bar (20, 80, "UTF-8", "#2b6cb0"),
           bar (76, 95, "NS", "#2f855a"),
           bar (132, 100, "DTD", "#b7791f"),
           bar (188, 100, "C14N", "#805ad5")]
    in
      XmlBuild.doc root
    end

  fun main () =
    let
      val d = diagram ()
      val out = Xml.pretty 72 d
      (* Verify round-trip well-formedness *)
      val _ = Xml.parse out
    in
      print (out ^ "\n")
    end
end

val () = XmlSvg.main ()
