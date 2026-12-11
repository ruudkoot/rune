(* Web scraping example in Rune:
   Extracts page title, metadata, headings, and links with base URL resolution
   using Html, HtmlSelect, and HtmlCursor. *)
structure HtmlScrapeExample =
struct
  val sampleHtml =
    "<!DOCTYPE html>\n" ^
    "<html lang=\"en\">\n" ^
    "<head>\n" ^
    "  <meta charset=\"UTF-8\">\n" ^
    "  <base href=\"https://rune-lang.org/articles/\">\n" ^
    "  <title>Standard ML Web Processing with Rune</title>\n" ^
    "  <meta name=\"author\" content=\"Rune Team\">\n" ^
    "  <meta name=\"description\" content=\"Fast, streaming, standards-compliant HTML5 processing in SML\">\n" ^
    "  <meta name=\"keywords\" content=\"sml, html5, compiler, performance\">\n" ^
    "</head>\n" ^
    "<body>\n" ^
    "  <header id=\"page-header\">\n" ^
    "    <h1>Rune HTML5 Library Showcase</h1>\n" ^
    "    <nav>\n" ^
    "      <ul>\n" ^
    "        <li><a href=\"index.html\">Home</a></li>\n" ^
    "        <li><a href=\"intro.html\">Getting Started</a></li>\n" ^
    "        <li><a href=\"/docs/api.html\">API Reference</a></li>\n" ^
    "        <li><a href=\"https://github.com/rune-lang/rune\">GitHub</a></li>\n" ^
    "      </ul>\n" ^
    "    </nav>\n" ^
    "  </header>\n" ^
    "  <main>\n" ^
    "    <article class=\"post\">\n" ^
    "      <h2>High-Performance DOM &amp; Streaming</h2>\n" ^
    "      <p>Rune provides full WHATWG HTML Living Standard conformance.</p>\n" ^
    "      <a href=\"benchmarks.html\" class=\"read-more\">View Benchmarks &rarr;</a>\n" ^
    "    </article>\n" ^
    "    <article class=\"post\">\n" ^
    "      <h2>CSS Selectors Level 3 &amp; 4</h2>\n" ^
    "      <p>Query DOM nodes with standard selector syntax.</p>\n" ^
    "      <a href=\"selectors.html\" class=\"read-more\">Learn Selectors &rarr;</a>\n" ^
    "    </article>\n" ^
    "  </main>\n" ^
    "  <footer>\n" ^
    "    <p>&copy; 2026 Rune Project. <a href=\"mailto:team@rune-lang.org\">Contact Us</a></p>\n" ^
    "  </footer>\n" ^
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

  fun scrape (htmlText : string) : unit =
    let
      val doc = Html.parse htmlText
      val title = getOpt (Html.titleText doc, "(untitled)")
      val () = print ("Page Title: " ^ title ^ "\n\n")

      (* Extract metadata *)
      val () = print ("--- Metadata ---\n")
      val metas = HtmlSelect.select "meta[name]" doc
      val () = List.app (fn cur =>
        case HtmlCursor.currentElement cur of
            SOME el =>
              let
                val name = getOpt (Html.getAttr (el, "name"), "")
                val content = getOpt (Html.getAttr (el, "content"), "")
              in
                if name <> "" then
                  print ("  " ^ name ^ ": " ^ content ^ "\n")
                else ()
              end
          | NONE => ()) metas

      (* Extract headings *)
      val () = print ("\n--- Headings ---\n")
      val headings = HtmlSelect.select "h1, h2, h3" doc
      val () = List.app (fn cur =>
        case HtmlCursor.currentElement cur of
            SOME el =>
              let
                val tag = String.map Char.toUpper (#tag el)
                val text = Html.elementText el
              in
                print ("  [" ^ tag ^ "] " ^ text ^ "\n")
              end
          | NONE => ()) headings

      (* Extract links and resolve with base URI *)
      val () = print ("\n--- Links & Resolved URLs ---\n")
      val links = HtmlSelect.select "a[href]" doc
      val () = List.app (fn cur =>
        case HtmlCursor.currentElement cur of
            SOME el =>
              let
                val href = getOpt (Html.getAttr (el, "href"), "")
                val text = Html.elementText el
                val resolvedUri = HtmlCursor.resolveHref (cur, href)
                val resolvedStr = case resolvedUri of
                                      SOME u => Uri.toString u
                                    | NONE => "(unresolved)"
              in
                print ("  Link: \"" ^ text ^ "\"\n");
                print ("    Raw:      " ^ href ^ "\n");
                print ("    Resolved: " ^ resolvedStr ^ "\n")
              end
          | NONE => ()) links
    in
      ()
    end

  fun main () =
    case CommandLine.arguments () of
        [file] => scrape (readFile file)
      | _ => scrape sampleHtml
end

val () = HtmlScrapeExample.main ()
