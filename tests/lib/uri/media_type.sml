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
             andalso not (Option.isSome (MediaType.parse "a b/c")))
    end

  fun testAcceptAndNegotiate () =
    let
      val jsonMt = Option.valOf (MediaType.parse "application/json")
      val htmlMt = Option.valOf (MediaType.parse "text/html")
      val xmlMt = Option.valOf (MediaType.parse "application/xml")
      val ranges = MediaType.parseAccept "text/html;q=0.8, application/*;q=0.5, application/json;q=0.9, */*;q=0.1"
    in
      check ("parseAccept sorts by descending q",
             length ranges = 4
             andalso MediaType.essence (#mediaType (hd ranges)) = "application/json");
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
