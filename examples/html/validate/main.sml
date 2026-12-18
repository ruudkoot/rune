(* HTML Living Standard Conformance Validator CLI in Rune:
   Demonstrates static conformance validation using HtmlValidate:
   structure checks, content models, forbidden descendants, duplicate IDs,
   and obsolete HTML features. *)
structure HtmlValidateExample =
struct
  val sampleValidHtml =
    "<!DOCTYPE html>\n" ^
    "<html lang=\"en\">\n" ^
    "<head>\n" ^
    "  <title>Valid HTML Document</title>\n" ^
    "</head>\n" ^
    "<body>\n" ^
    "  <main>\n" ^
    "    <h1>Welcome</h1>\n" ^
    "    <p>This document strictly adheres to WHATWG HTML Living Standard rules.</p>\n" ^
    "    <button type=\"button\">Click Me</button>\n" ^
    "  </main>\n" ^
    "</body>\n" ^
    "</html>\n"

  val sampleInvalidHtml =
    "<html>\n" ^
    "<head>\n" ^
    "  <!-- Missing <!DOCTYPE html> triggers QuirksMode warning -->\n" ^
    "</head>\n" ^
    "<body>\n" ^
    "  <center><h1>Deprecated Center Tag</h1></center>\n" ^
    "  <div id=\"duplicate-id\">First Div</div>\n" ^
    "  <div id=\"duplicate-id\">Second Div with Duplicate ID</div>\n" ^
    "  <button><a href=\"#\">Nested Interactive Link inside Button</a></button>\n" ^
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

  fun categoryToString (cat : HtmlValidate.category) : string =
    case cat of
        HtmlValidate.Structure => "Structure"
      | HtmlValidate.ContentModel => "ContentModel"
      | HtmlValidate.Attribute => "Attribute"
      | HtmlValidate.DuplicateId => "DuplicateId"
      | HtmlValidate.Obsolete => "Obsolete"
      | HtmlValidate.Microsyntax => "Microsyntax"
      | HtmlValidate.QuirksMode => "QuirksMode"

  fun severityToString (sev : HtmlValidate.severity) : string =
    case sev of
        HtmlValidate.Error => "ERROR"
      | HtmlValidate.Warning => "WARN"
      | HtmlValidate.Info => "INFO"

  fun reportDocument (name : string, htmlText : string) : unit =
    let
      val () = print ("=== Validating: " ^ name ^ " ===\n")
      val doc = Html.parse htmlText
      val diagnostics = HtmlValidate.validate doc
      val valid = HtmlValidate.isValid doc

      val () =
        if List.null diagnostics then
          print ("  No diagnostics found. Clean document!\n")
        else
          List.app (fn d =>
            let
              val sev = severityToString (#severity d)
              val cat = categoryToString (#category d)
              val formatted = HtmlValidate.formatDiagnostic d
            in
              print ("  [" ^ sev ^ "] [" ^ cat ^ "] " ^ formatted ^ "\n")
            end) diagnostics

      val verdict = if valid then "VALID" else "INVALID"
      val () = print ("\nVerdict: " ^ verdict ^ " (" ^
                     Int.toString (List.length diagnostics) ^ " diagnostic(s))\n\n")
    in
      ()
    end

  fun main () =
    case CommandLine.arguments () of
        [file] => reportDocument (file, readFile file)
      | _ =>
          (reportDocument ("Sample Valid Document", sampleValidHtml);
           reportDocument ("Sample Invalid Document", sampleInvalidHtml))
end

val () = HtmlValidateExample.main ()
