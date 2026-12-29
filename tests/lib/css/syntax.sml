(* libraries: test/unit unicode uri pretty color xml *)
(* M4 tests for CssSyntax: CSS Syntax Level 3 preprocessing, all token kinds,
   hex escape decoding, error-recovering parsing, !important tolerance, and
   lossless/minified/pretty serialization. *)
structure CssSyntaxTests =
struct
  val check = Expect.that

  fun toksOf s = List.map #token (CssSyntax.tokenize s)

  fun tokenEq (a : CssSyntax.token, b : CssSyntax.token) : bool =
    case (a, b) of
      (CssSyntax.Ident x, CssSyntax.Ident y) => x = y
    | (CssSyntax.Function x, CssSyntax.Function y) => x = y
    | (CssSyntax.AtKeyword x, CssSyntax.AtKeyword y) => x = y
    | (CssSyntax.Hash x, CssSyntax.Hash y) => #value x = #value y andalso #isId x = #isId y
    | (CssSyntax.String x, CssSyntax.String y) => x = y
    | (CssSyntax.BadString x, CssSyntax.BadString y) => x = y
    | (CssSyntax.Url x, CssSyntax.Url y) => x = y
    | (CssSyntax.BadUrl x, CssSyntax.BadUrl y) => x = y
    | (CssSyntax.Delim x, CssSyntax.Delim y) => x = y
    | (CssSyntax.Number x, CssSyntax.Number y) =>
        Real.== (#value x, #value y) andalso #repr x = #repr y andalso #isInteger x = #isInteger y
    | (CssSyntax.Percentage x, CssSyntax.Percentage y) =>
        Real.== (#value x, #value y) andalso #repr x = #repr y
    | (CssSyntax.Dimension x, CssSyntax.Dimension y) =>
        Real.== (#value x, #value y) andalso #repr x = #repr y
        andalso #isInteger x = #isInteger y andalso #unit x = #unit y
    | (CssSyntax.Whitespace, CssSyntax.Whitespace) => true
    | (CssSyntax.Cdo, CssSyntax.Cdo) => true
    | (CssSyntax.Cdc, CssSyntax.Cdc) => true
    | (CssSyntax.Colon, CssSyntax.Colon) => true
    | (CssSyntax.Semicolon, CssSyntax.Semicolon) => true
    | (CssSyntax.Comma, CssSyntax.Comma) => true
    | (CssSyntax.LBracket, CssSyntax.LBracket) => true
    | (CssSyntax.RBracket, CssSyntax.RBracket) => true
    | (CssSyntax.LParen, CssSyntax.LParen) => true
    | (CssSyntax.RParen, CssSyntax.RParen) => true
    | (CssSyntax.LBrace, CssSyntax.LBrace) => true
    | (CssSyntax.RBrace, CssSyntax.RBrace) => true
    | _ => false

  fun tokListEq ([], []) = true
    | tokListEq (x :: xs, y :: ys) = tokenEq (x, y) andalso tokListEq (xs, ys)
    | tokListEq _ = false

  fun cvEq (a : CssSyntax.component_value, b : CssSyntax.component_value) : bool =
    case (a, b) of
      (CssSyntax.Token x, CssSyntax.Token y) => tokenEq (x, y)
    | (CssSyntax.CurlyBlock xs, CssSyntax.CurlyBlock ys) => cvListEq (xs, ys)
    | (CssSyntax.ParenBlock xs, CssSyntax.ParenBlock ys) => cvListEq (xs, ys)
    | (CssSyntax.BracketBlock xs, CssSyntax.BracketBlock ys) => cvListEq (xs, ys)
    | (CssSyntax.FunctionBlock x, CssSyntax.FunctionBlock y) =>
        #name x = #name y andalso cvListEq (#args x, #args y)
    | _ => false

  and cvListEq ([], []) = true
    | cvListEq (x :: xs, y :: ys) = cvEq (x, y) andalso cvListEq (xs, ys)
    | cvListEq _ = false

  fun hasTilde s =
    let
      val n = String.size s
      fun go i = i < n andalso (String.sub (s, i) = #"~" orelse go (i + 1))
    in
      go 0
    end

  fun testPreprocessingAndSpans () =
    let
      (* CR, CRLF, FF -> LF; NUL -> U+FFFD *)
      val s1 = "a\r\nb\rc\fd"
      val st1 = CssSyntax.tokenize s1
      val t1 = List.map #token st1
      val spans1 = List.map #span st1

      val nulSrc = "a" ^ String.str (Char.chr 0) ^ "b"
      val nulToks = toksOf nulSrc
      val repl = Utf8.encode Utf8.replacement
    in
      check ("CRLF/CR/FF tokenize as Whitespace",
             tokListEq (t1, [CssSyntax.Ident "a", CssSyntax.Whitespace,
                             CssSyntax.Ident "b", CssSyntax.Whitespace,
                             CssSyntax.Ident "c", CssSyntax.Whitespace,
                             CssSyntax.Ident "d"]));
      check ("span line 1 col 1 for 'a'",
             case spans1 of
               {startPos = {byteOffset = 0, line = 1, column = 1, ...},
                endPos = {byteOffset = 1, ...}, ...} :: _ => true
             | _ => false);
      check ("span line 2 col 1 byte 3 for 'b' after CRLF",
             case List.nth (spans1, 2) of
               {startPos = {byteOffset = 3, line = 2, column = 1, ...},
                endPos = {byteOffset = 4, ...}, ...} => true
             | _ => false);
      check ("span line 3 col 1 for 'c' after CR",
             #line (#startPos (List.nth (spans1, 4))) = 3 andalso #column (#startPos (List.nth (spans1, 4))) = 1);
      check ("span line 4 col 1 for 'd' after FF",
             #line (#startPos (List.nth (spans1, 6))) = 4 andalso #column (#startPos (List.nth (spans1, 6))) = 1);
      check ("NUL replaced with U+FFFD in ident",
             tokListEq (nulToks, [CssSyntax.Ident ("a" ^ repl ^ "b")]))
    end

  fun testAllTokenKinds () =
    let
      val src =
        "ident fn( @media #id #123 \"str\" 'q' url(a/b.png) "
        ^ "10 -3.5e2 50% 12px <!-- --> : ; , [ ] ( ) { } + * ~"
      val ts = toksOf src
      val hasBadStr =
        case toksOf "\"unclosed\nnext" of
          CssSyntax.BadString "unclosed" :: CssSyntax.Whitespace :: CssSyntax.Ident "next" :: [] => true
        | _ => false
      val hasBadUrl =
        case toksOf "url(a b) next" of
          CssSyntax.BadUrl _ :: CssSyntax.Whitespace :: CssSyntax.Ident "next" :: [] => true
        | _ => false
      val hasBadUrlQuote =
        case toksOf "url(foo'bar)" of
          [CssSyntax.BadUrl _] => true
        | _ => false
      val hasQuotedUrlFn =
        case toksOf "url(\"foo bar.png\")" of
          [CssSyntax.Function "url", CssSyntax.String "foo bar.png", CssSyntax.RParen] => true
        | _ => false
      val hasSpacedQuotedUrlFn =
        case toksOf "URL( 'a.svg' )" of
          [CssSyntax.Function "URL", CssSyntax.Whitespace, CssSyntax.String "a.svg",
           CssSyntax.Whitespace, CssSyntax.RParen] => true
        | _ => false
      val hasUnquotedSpacedUrl =
        case toksOf "url(  #grad1  )" of
          [CssSyntax.Url "#grad1"] => true
        | _ => false
    in
      check ("Ident token", tokenEq (List.nth (ts, 0), CssSyntax.Ident "ident"));
      check ("Function token", tokenEq (List.nth (ts, 2), CssSyntax.Function "fn"));
      check ("AtKeyword token", tokenEq (List.nth (ts, 4), CssSyntax.AtKeyword "media"));
      check ("Hash isId=true",
             tokenEq (List.nth (ts, 6), CssSyntax.Hash {value = "id", isId = true}));
      check ("Hash isId=false",
             tokenEq (List.nth (ts, 8), CssSyntax.Hash {value = "123", isId = false}));
      check ("Double-quoted String", tokenEq (List.nth (ts, 10), CssSyntax.String "str"));
      check ("Single-quoted String", tokenEq (List.nth (ts, 12), CssSyntax.String "q"));
      check ("Unquoted Url", tokenEq (List.nth (ts, 14), CssSyntax.Url "a/b.png"));
      check ("Integer Number",
             case List.nth (ts, 16) of
               CssSyntax.Number {value, repr = "10", isInteger = true} => Real.== (value, 10.0)
             | _ => false);
      check ("Float scientific Number",
             case List.nth (ts, 18) of
               CssSyntax.Number {value, repr = "-3.5e2", isInteger = false} => Real.== (value, ~350.0)
             | _ => false);
      check ("Percentage token",
             case List.nth (ts, 20) of
               CssSyntax.Percentage {value, repr = "50"} => Real.== (value, 50.0)
             | _ => false);
      check ("Dimension token",
             case List.nth (ts, 22) of
               CssSyntax.Dimension {value, repr = "12", isInteger = true, unit = "px"} => Real.== (value, 12.0)
             | _ => false);
      check ("Cdo and Cdc tokens",
             tokenEq (List.nth (ts, 24), CssSyntax.Cdo) andalso tokenEq (List.nth (ts, 26), CssSyntax.Cdc));
      check ("Punctuation tokens",
             tokenEq (List.nth (ts, 28), CssSyntax.Colon)
             andalso tokenEq (List.nth (ts, 30), CssSyntax.Semicolon)
             andalso tokenEq (List.nth (ts, 32), CssSyntax.Comma)
             andalso tokenEq (List.nth (ts, 34), CssSyntax.LBracket)
             andalso tokenEq (List.nth (ts, 36), CssSyntax.RBracket)
             andalso tokenEq (List.nth (ts, 38), CssSyntax.LParen)
             andalso tokenEq (List.nth (ts, 40), CssSyntax.RParen)
             andalso tokenEq (List.nth (ts, 42), CssSyntax.LBrace)
             andalso tokenEq (List.nth (ts, 44), CssSyntax.RBrace));
      check ("Delim tokens",
             tokenEq (List.nth (ts, 46), CssSyntax.Delim #"+")
             andalso tokenEq (List.nth (ts, 48), CssSyntax.Delim #"*")
             andalso tokenEq (List.nth (ts, 50), CssSyntax.Delim #"~"));
      check ("BadString on unescaped newline", hasBadStr);
      check ("BadUrl on interior whitespace", hasBadUrl);
      check ("BadUrl on quote", hasBadUrlQuote);
      check ("Quoted url() emits Function token", hasQuotedUrlFn);
      check ("Quoted URL() with spaces emits Function token", hasSpacedQuotedUrlFn);
      check ("Unquoted url() with outer spaces emits Url token", hasUnquotedSpacedUrl)
    end

  fun testEscapesCommentsAndDashes () =
    let
      val repl = Utf8.encode Utf8.replacement
      val emoji = Utf8.encode 0x1F600
      val tsEmoji = toksOf "\\1f600 a"
      val tsEmoji2 = toksOf "\\1f600  a"
      val tsSix = toksOf "\\000041b"
      val tsSixSp = toksOf "\\000041 b"
      val tsZero = toksOf "\\0 "
      val tsOutRange = toksOf "\\110000 "
      val tsSurr = toksOf "\\d800 "
      val tsStrCont = toksOf "\"hello\\\nworld\""
      val tsComments = toksOf "a/* c1 *//* c2 */b /* unclosed"
      val tsDashes = toksOf "--custom -webkit-box -10px - --"
    in
      check ("hex escape consumes one trailing space",
             tokListEq (tsEmoji, [CssSyntax.Ident (emoji ^ "a")]));
      check ("hex escape leaves second space as Whitespace",
             tokListEq (tsEmoji2, [CssSyntax.Ident emoji, CssSyntax.Whitespace, CssSyntax.Ident "a"]));
      check ("6-digit hex escape stops at 6 digits",
             tokListEq (tsSix, [CssSyntax.Ident "Ab"]));
      check ("6-digit hex escape still consumes one trailing space",
             tokListEq (tsSixSp, [CssSyntax.Ident "Ab"]));
      check ("\\0 decodes to U+FFFD", tokListEq (tsZero, [CssSyntax.Ident repl]));
      check ("out-of-range hex decodes to U+FFFD", tokListEq (tsOutRange, [CssSyntax.Ident repl]));
      check ("surrogate hex decodes to U+FFFD", tokListEq (tsSurr, [CssSyntax.Ident repl]));
      check ("escaped newline in string is line continuation",
             tokListEq (tsStrCont, [CssSyntax.String "helloworld"]));
      check ("comments stripped without merging tokens",
             tokListEq (tsComments, [CssSyntax.Ident "a", CssSyntax.Ident "b", CssSyntax.Whitespace]));
      check ("--custom, -webkit-box, -10px, -, --",
             case tsDashes of
               [CssSyntax.Ident "--custom", CssSyntax.Whitespace,
                CssSyntax.Ident "-webkit-box", CssSyntax.Whitespace,
                CssSyntax.Dimension {repr = "-10", unit = "px", ...}, CssSyntax.Whitespace,
                CssSyntax.Delim #"-", CssSyntax.Whitespace,
                CssSyntax.Ident "--"] => true
             | _ => false)
    end

  fun testDeclarationsAndErrorRecovery () =
    let
      val src =
        "fill: red; bad-no-colon; *star-hack: 1; 123: bad; "
        ^ "stroke-width: 2px ! important; opacity: 0.5 !IMPORTANT; "
        ^ "@nested 1; color: green"
      val items = CssSyntax.parseDeclarationList src
      val decls = CssSyntax.parseDeclarations src
      val names = List.map #name decls
      val imps = List.map #important decls
      val vals = List.map (CssSyntax.formatValues o #value) decls
    in
      check ("parseDeclarationList preserves 4 decls + 1 nested at-rule",
             List.length items = 5);
      check ("parseDeclarations recovers all 4 valid sibling declarations",
             names = ["fill", "stroke-width", "opacity", "color"]);
      check ("!important whitespace and case tolerance",
             imps = [false, true, true, false]);
      check ("declaration values trimmed cleanly",
             vals = ["red", "2px", "0.5", "green"])
    end

  fun testStylesheetAndFormatters () =
    let
      val src =
        "<!--\n"
        ^ "@import \"base.css\";\n"
        ^ "rect.a { fill: #ff0000; stroke-width: -2px; bad-decl; opacity: 0.5 ! important; }\n"
        ^ "a :hover { color: blue; }\n"
        ^ "g { width: calc(10px + 5px); }\n"
        ^ "@media screen and (min-width: 600px) { circle { r: 10px; } }\n"
        ^ "-->\n"
        ^ "incomplete-rule-without-block"
      val sheet = CssSyntax.parseStylesheet src
      val fmt = CssSyntax.formatStylesheet sheet
      val mini = CssSyntax.minifyStylesheet sheet
      val pretty = CssSyntax.prettyStylesheet 60 sheet
      val repFmt = CssSyntax.parseStylesheet fmt
      val repMini = CssSyntax.parseStylesheet mini
      val repPretty = CssSyntax.parseStylesheet pretty
      (* Adjacent token separation *)
      val adj = [CssSyntax.Token (CssSyntax.Ident "a"), CssSyntax.Token (CssSyntax.Ident "b")]
      val adjFmt = CssSyntax.formatValues adj
      (* Universal selector descendant combinator minification *)
      val starSheet = CssSyntax.parseStylesheet "div * { color: red; } * div { color: blue; } g { width: calc(2 * 3px); }"
      val starMini = CssSyntax.minifyStylesheet starSheet
      (* Deep nesting DoS regression: 4000 nested parens must not stack-overflow *)
      val deepOpens = CharVector.tabulate (4000, fn _ => #"(")
      val deepCloses = CharVector.tabulate (4000, fn _ => #")")
      val deepCvs = CssSyntax.parseComponentValues (deepOpens ^ "1" ^ deepCloses)
      val nulHashFmt = CssSyntax.formatValues [CssSyntax.Token (CssSyntax.Hash {value = "a\000b", isId = false})]
    in
      check ("CDO/CDC ignored and incomplete trailing rule discarded -> 5 rules",
             List.length sheet = 5);
      check ("formatStylesheet round-trips rule count", List.length repFmt = 5);
      check ("minifyStylesheet round-trips rule count", List.length repMini = 5);
      check ("prettyStylesheet round-trips rule count", List.length repPretty = 5);
      check ("no SML tilde in any formatted output",
             not (hasTilde fmt) andalso not (hasTilde mini) andalso not (hasTilde pretty));
      check ("minify preserves spaces inside calc(10px + 5px)",
             String.isSubstring "calc(10px + 5px)" mini);
      check ("minify preserves descendant space before :hover",
             String.isSubstring "a :hover{" mini);
      check ("minify preserves descendant spaces around universal * while tightening calc *",
             String.isSubstring "div *{" starMini
             andalso String.isSubstring "* div{" starMini
             andalso String.isSubstring "calc(2*3px)" starMini);
      check ("deeply nested parens (4000) parse safely without stack overflow",
             List.length deepCvs = 1 andalso String.size (CssSyntax.formatValues deepCvs) > 4000);
      check ("formatValues replaces NUL in non-id hash with U+FFFD",
             nulHashFmt = "#a" ^ Utf8.encode Utf8.replacement ^ "b");
      check ("formatValues inserts /**/ between adjacent merging tokens",
             adjFmt = "a/**/b" andalso cvListEq (CssSyntax.parseComponentValues adjFmt, adj))
    end

  val tests =
    Test.describe "css/syntax"
      [Test.it "preprocessing-and-spans" testPreprocessingAndSpans,
       Test.it "all-token-kinds" testAllTokenKinds,
       Test.it "escapes-comments-and-dashes" testEscapesCommentsAndDashes,
       Test.it "declarations-and-error-recovery" testDeclarationsAndErrorRecovery,
       Test.it "stylesheet-and-formatters" testStylesheetAndFormatters]
end

structure CssSyntaxTestsMain =
  Main (struct val name = "css/syntax" val tests = CssSyntaxTests.tests end)
val () = CssSyntaxTestsMain.main ()
