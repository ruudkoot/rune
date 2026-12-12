(* Atom 1.0 / RSS 2.0 feed reader and Atom 1.0 generator demonstrating
   Namespaces, xml:base resolution via XmlCursor.baseUri + Uri.resolve,
   XmlCursor navigation and XmlBuild.ns combinators. *)
structure XmlFeed =
struct
  val atomUri = "http://www.w3.org/2005/Atom"
  val dcUri = "http://purl.org/dc/elements/1.1/"

  fun textOf (e : Xml.element) =
    String.concat (List.mapPartial (fn Xml.Text s => SOME s | _ => NONE) (#children e))

  fun attrVal (e : Xml.element, loc : string) =
    Option.map #value
      (List.find (fn a => #uri (#name a) = NONE andalso #localName (#name a) = loc) (#attributes e))

  fun resolveHref (cur : XmlCursor.cursor, href : string) =
    case XmlCursor.baseUri cur of
      NONE => href
    | SOME b =>
        (Uri.toString (Uri.resolve {base = b, reference = Uri.parse (Uri.Rfc3987, href)})
         handle Uri.InvalidUri _ => href)

  fun readAtom (doc : Xml.document) =
    let
      val rootCur = XmlCursor.fromDocument doc
      val entries =
        List.filter
          (fn c => case XmlCursor.currentElement c of
                     SOME e => #uri (#name e) = SOME atomUri andalso #localName (#name e) = "entry"
                   | NONE => false)
          (XmlCursor.childElements rootCur)
      fun showEntry ec =
        let
          val chs = XmlCursor.childElements ec
          val title =
            case List.find (fn c => case XmlCursor.currentElement c of SOME e => #localName (#name e) = "title" | NONE => false) chs of
              SOME c => textOf (valOf (XmlCursor.currentElement c))
            | NONE => "(untitled)"
          val link =
            case List.find (fn c => case XmlCursor.currentElement c of SOME e => #localName (#name e) = "link" | NONE => false) chs of
              SOME c =>
                (case attrVal (valOf (XmlCursor.currentElement c), "href") of
                   SOME h => resolveHref (c, h)
                 | NONE => "")
            | NONE => ""
        in
          print ("entry: " ^ title ^ " -> " ^ link ^ "\n")
        end
    in
      List.app showEntry entries
    end

  fun buildAtomFeed () =
    let
      val atom = XmlBuild.ns {prefix = NONE, uri = atomUri}
      val dc = XmlBuild.ns {prefix = SOME "dc", uri = dcUri}
      val root =
        #el atom "feed" [#decl atom, #decl dc, XmlBuild.xmlBase "https://example.org/blog/"]
          [#node atom "title" [] [XmlBuild.txt "Rune Notes"],
           #node atom "entry" []
             [#node atom "title" [] [XmlBuild.txt "Strict XML 1.0 & 1.1 in SML"],
              #node atom "link" [XmlBuild.attr ("href", "2026/xml.html")] [],
              #node dc "creator" [] [XmlBuild.txt "Rune"]]]
    in
      XmlBuild.doc root
    end

  val sampleAtom =
    "<feed xmlns=\"http://www.w3.org/2005/Atom\" xml:base=\"https://example.org/news/\">\n" ^
    "  <title>Example Feed</title>\n" ^
    "  <entry xml:base=\"2026/\">\n" ^
    "    <title>Release 1.0</title>\n" ^
    "    <link href=\"release.html\"/>\n" ^
    "  </entry>\n" ^
    "</feed>"

  fun main () =
    case CommandLine.arguments () of
      [] =>
        let
          val parsed = Xml.parse sampleAtom
          val () = readAtom parsed
          val generated = buildAtomFeed ()
          val () = print (Xml.pretty 72 generated ^ "\n")
          val () = readAtom (Xml.parse (Xml.toString generated))
        in () end
    | [path] => readAtom (Xml.parseFile XmlConfig.default path)
    | _ => print "usage: feed [ATOM_FILE]\n"
end

val () = XmlFeed.main ()
