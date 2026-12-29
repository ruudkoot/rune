(* libraries: test/unit *)
(* Unit tests for lib/uri MediaType parser, formatter, parameter lookup,
   Accept header parsing, and content negotiation. *)
structure UriMediaTypeTests =
struct
  val check = Expect.that

  fun testParseFormatAndParams () =
    let
      val mt = Option.valOf (MediaType.parse "Text/HTML; Charset=\"UTF-8\"; Boundary=abc_1")
    in
      check ("normalizes type and subtype to lowercase",
             #type_ mt = "text" andalso #subtype mt = "html");
      check ("essence strips parameters",
             MediaType.essence mt = "text/html");
      check ("case-insensitive param lookup",
             MediaType.param (mt, "CHARSET") = SOME "UTF-8"
             andalso MediaType.param (mt, "boundary") = SOME "abc_1"
             andalso MediaType.param (mt, "missing") = NONE);
      check ("canonical toString round-trips",
             case MediaType.parse (MediaType.toString mt) of
               SOME mt2 => MediaType.essence mt2 = "text/html"
                           andalso MediaType.param (mt2, "charset") = SOME "UTF-8"
             | NONE => false);
      check ("quotes parameter values with specials",
             String.isSubstring "p=\"a b\""
               (MediaType.toString {type_ = "application", subtype = "json", params = [("p", "a b")]}));
      check ("rejects malformed media types",
             not (Option.isSome (MediaType.parse ""))
             andalso not (Option.isSome (MediaType.parse "text"))
             andalso not (Option.isSome (MediaType.parse "text/"))
             andalso not (Option.isSome (MediaType.parse "a b/c"))
             andalso not (Option.isSome (MediaType.parse "text/ html"))
             andalso not (Option.isSome (MediaType.parse "text /html"))
             andalso not (Option.isSome (MediaType.parse "text/html; charset = utf-8"))
             andalso not (Option.isSome (MediaType.parse "text/html; charset= utf-8")));
      check ("accepts trailing OWS before semicolon",
             case MediaType.parse "text/html ; charset=utf-8" of
               SOME mt2 => MediaType.essence mt2 = "text/html"
                           andalso MediaType.param (mt2, "charset") = SOME "utf-8"
             | NONE => false)
    end

  fun testAcceptAndNegotiate () =
    let
      val jsonMt = Option.valOf (MediaType.parse "application/json")
      val htmlMt = Option.valOf (MediaType.parse "text/html")
      val xmlMt = Option.valOf (MediaType.parse "application/xml")
      val ranges = MediaType.parseAccept "text/html;q=0.8, application/*;q=0.5, application/json;q=0.9, */*;q=0.1"
      val extRanges = MediaType.parseAccept "text/html; level=1; q=0.5; ext; ext2=foo"
      val quotedQRanges = MediaType.parseAccept "text/html; q=\"0.5\""
      val manyWildParams =
        "*/*" ^ String.concat (List.tabulate (1050, fn i => ";p" ^ Int.toString i ^ "=1"))
      val manyAccept =
        String.concatWith ", "
          (List.tabulate (400, fn i => "application/x-" ^ Int.toString i ^ ";q=0.5"))
      val sortedMany = MediaType.parseAccept manyAccept
    in
      check ("parseAccept sorts by descending q",
             length ranges = 4
             andalso MediaType.essence (#mediaType (hd ranges)) = "application/json");
      check ("parseAccept handles valueless accept-ext after q",
             length extRanges = 1
             andalso Real.== (#q (hd extRanges), 0.5)
             andalso MediaType.param (#mediaType (hd extRanges), "level") = SOME "1");
      check ("parseAccept rejects quoted qvalue per RFC 9110",
             null quotedQRanges);
      check ("wildcard with 1050 params does not outrank specific media type",
             let
               val rs = MediaType.parseAccept (manyWildParams ^ ";q=1.0, text/html;q=1.0")
             in
               length rs = 2
               andalso MediaType.essence (#mediaType (hd rs)) = "text/html"
             end);
      check ("parseAccept handles hundreds of entries stably in O(n log n)",
             length sortedMany = 400
             andalso MediaType.essence (#mediaType (hd sortedMany)) = "application/x-0");
      check ("negotiate picks highest-q match",
             Option.map MediaType.essence
               (MediaType.negotiate {
                 accept = "text/html;q=0.8, application/json;q=0.9",
                 offered = [htmlMt, jsonMt]
               }) = SOME "application/json");
      check ("negotiate respects q=0 exclusion",
             not (Option.isSome (MediaType.negotiate {
               accept = "application/json;q=0",
               offered = [jsonMt]
             })));
      check ("negotiate specific q=0 overrides wildcard q=1",
             not (Option.isSome (MediaType.negotiate {
               accept = "*/*;q=1, application/json;q=0",
               offered = [jsonMt]
             })));
      check ("negotiate specificity breaks ties at equal q",
             Option.map MediaType.essence
               (MediaType.negotiate {
                 accept = "application/*, application/xml",
                 offered = [jsonMt, xmlMt]
               }) = SOME "application/xml")
    end

  val tests =
    Test.describe "uri/media_type"
      [Test.it "parse-format-and-params" testParseFormatAndParams,
       Test.it "accept-and-negotiate" testAcceptAndNegotiate]
end

structure UriMediaTypeMain = Main (struct val name = "uri/media_type" val tests = UriMediaTypeTests.tests end)
val () = UriMediaTypeMain.main ()
