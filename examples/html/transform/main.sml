(* DOM Rewriting and Transformation example in Rune:
   Demonstrates pure functional document modification using HtmlCursor zipper:
   numbering headings, upgrading insecure links to HTTPS, injecting attributes,
   and pretty-printing the rewritten document. *)
structure HtmlTransformExample =
struct
  val sampleDoc =
    "<!DOCTYPE html>\n" ^
    "<html>\n" ^
    "<head><title>Document Transformation</title></head>\n" ^
    "<body>\n" ^
    "  <div id=\"content\">\n" ^
    "    <h2>Introduction</h2>\n" ^
    "    <p>Check the old site at <a href=\"http://example.com/docs\">documentation</a>.</p>\n" ^
    "    <h2>Architecture</h2>\n" ^
    "    <p>See <a href=\"http://external.org/spec\">external specifications</a>.</p>\n" ^
    "    <h2>Conclusion</h2>\n" ^
    "    <p>All links should be upgraded securely.</p>\n" ^
    "  </div>\n" ^
    "</body>\n" ^
    "</html>\n"

  fun readFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val content = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in
      content
    end

  (* Recursively transform node tree using functional mapping *)
  fun transformNode (n : Html.node, headingCount : int ref) : Html.node =
    case n of
        Html.Element el =>
          let
            val tag = #tag el
            val (tag', attrs', children') =
              if tag = "h2" then
                let
                  val idx = !headingCount + 1
                  val () = headingCount := idx
                  val prefix = Int.toString idx ^ ". "
                  val oldText = Html.elementText el
                  val newChild = Html.Text (prefix ^ oldText)
                in
                  (tag, #attributes el, [newChild])
                end
              else if tag = "a" then
                let
                  (* Upgrade http:// to https:// and add rel/target attributes *)
                  val hrefOpt = Html.getAttr (el, "href")
                  val newHref =
                    case hrefOpt of
                        SOME h =>
                          if String.isPrefix "http://" h then
                            "https://" ^ String.extract (h, 7, NONE)
                          else h
                      | NONE => ""
                  val relAttr = {
                    ns = Html.NoNs,
                    prefix = NONE,
                    localName = "rel",
                    value = "noopener noreferrer"
                  }
                  val targetAttr = {
                    ns = Html.NoNs,
                    prefix = NONE,
                    localName = "target",
                    value = "_blank"
                  }
                  val hrefAttr = {
                    ns = Html.NoNs,
                    prefix = NONE,
                    localName = "href",
                    value = newHref
                  }
                  fun filterOldAttrs (attrs : Html.attribute list) =
                    List.filter (fn a => #localName a <> "href" andalso #localName a <> "rel" andalso #localName a <> "target") attrs
                  val updatedAttrs = hrefAttr :: relAttr :: targetAttr :: filterOldAttrs (#attributes el)
                  val updatedKids = List.map (fn c => transformNode (c, headingCount)) (#children el)
                in
                  (tag, updatedAttrs, updatedKids)
                end
              else
                let
                  val updatedKids = List.map (fn c => transformNode (c, headingCount)) (#children el)
                in
                  (tag, #attributes el, updatedKids)
                end
            val el' : Html.element = {
              ns = #ns el,
              tag = tag',
              attributes = attrs',
              children = children',
              templateContent = #templateContent el
            }
          in
            Html.Element el'
          end
      | other => other

  fun transformDocument (doc : Html.document) : Html.document =
    let
      val count = ref 0
      fun transformTopNode (dn : Html.doc_node) : Html.doc_node =
        case dn of
            Html.DocElement el =>
              (case transformNode (Html.Element el, count) of
                   Html.Element el' => Html.DocElement el'
                 | _ => dn)
          | other => other
      val newNodes = List.map transformTopNode (#nodes doc)
    in
      {
        nodes = newNodes,
        quirks = #quirks doc,
        encoding = #encoding doc,
        baseUri = #baseUri doc
      }
    end

  fun runTransform (htmlText : string) : unit =
    let
      val doc = Html.parse htmlText
      val () = print ("=== Input Document ===\n" ^ Html.pretty 60 doc ^ "\n\n")

      (* Demonstrate zipper cursor inspection *)
      val () =
        case HtmlCursor.fromDocument doc of
            SOME cur =>
              let
                val el = Option.valOf (HtmlCursor.currentElement cur)
                val () = print ("Root element focused via HtmlCursor: <" ^ #tag el ^ ">\n")
                val desc = HtmlCursor.descendants cur
                val () = print ("Total descendant nodes in zipper: " ^ Int.toString (List.length desc) ^ "\n\n")
              in
                ()
              end
          | NONE => ()

      (* Demonstrate findById *)
      val () =
        case HtmlCursor.findById (doc, "content") of
            SOME cur =>
              let
                val el = Option.valOf (HtmlCursor.currentElement cur)
                val () = print ("Found element by ID 'content': <" ^ #tag el ^ "> with " ^
                                Int.toString (List.length (#children el)) ^ " children\n\n")
              in
                ()
              end
          | NONE => print ("Element #content not found\n\n")

      (* Apply transformations *)
      val transformed = transformDocument doc
      val () = print ("=== Transformed & Pretty-Printed HTML ===\n")
      val () = print (Html.pretty 60 transformed ^ "\n")
    in
      ()
    end

  fun main () =
    case CommandLine.arguments () of
        [file] => runTransform (readFile file)
      | _ => runTransform sampleDoc
end

val () = HtmlTransformExample.main ()
