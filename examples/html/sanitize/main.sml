(* HTML Sanitizer CLI in Rune:
   Demonstrates DOM-based allowlist XSS sanitization using HtmlSanitize
   with default, strict, and custom policies. *)
structure HtmlSanitizeExample =
struct
  val sampleDirtyHtml =
    "<!DOCTYPE html>\n" ^
    "<html>\n" ^
    "<body>\n" ^
    "  <div class=\"user-comment\">\n" ^
    "    <h3>Safe Header</h3>\n" ^
    "    <p>Welcome to <b>Rune</b>! Here is a <a href=\"https://rune-lang.org\" onclick=\"evil()\">valid link</a>.</p>\n" ^
    "    <p>Try this bad link: <a href=\"javascript:alert('pwned')\">click me</a></p>\n" ^
    "    <script>alert('dangerous inline script');</script>\n" ^
    "    <img src=\"avatar.png\" alt=\"Avatar\" onerror=\"stealCookies()\">\n" ^
    "    <iframe src=\"https://malicious.example.com\"></iframe>\n" ^
    "    <style>body { display: none; }</style>\n" ^
    "    <p>And some <font color=\"red\">legacy formatting</font>.</p>\n" ^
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

  fun runSanitizer (inputHtml : string) : unit =
    let
      val () = print ("=== Original HTML ===\n" ^ inputHtml ^ "\n\n")

      (* 1. Default Policy *)
      val defClean = HtmlSanitize.sanitizeHtml HtmlSanitize.defaultPolicy inputHtml
      val () = print ("=== Sanitized (Default Rich-Text Policy) ===\n" ^ defClean ^ "\n\n")

      (* 2. Strict Policy (minimal text formatting only) *)
      val strictClean = HtmlSanitize.sanitizeHtml HtmlSanitize.strictPolicy inputHtml
      val () = print ("=== Sanitized (Strict Minimal Policy) ===\n" ^ strictClean ^ "\n\n")

      (* 3. Custom Policy: allow basic formatting + secure links *)
      val customPolicy =
        HtmlSanitize.withRelForLinks (SOME "noopener noreferrer")
          (HtmlSanitize.allowUrlSchemes ["https", "mailto"]
            (HtmlSanitize.allowAttributes ("a", ["href", "title"])
              (HtmlSanitize.allowElements ["p", "b", "i", "em", "strong", "a", "h3"]
                HtmlSanitize.emptyPolicy)))

      val customClean = HtmlSanitize.sanitizeHtml customPolicy inputHtml
      val () = print ("=== Sanitized (Custom Policy with forced rel) ===\n" ^ customClean ^ "\n")
    in
      ()
    end

  fun main () =
    case CommandLine.arguments () of
        [file] => runSanitizer (readFile file)
      | _ => runSanitizer sampleDirtyHtml
end

val () = HtmlSanitizeExample.main ()
