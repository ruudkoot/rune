(* libraries: test/unit *)
(* Unit and regression tests for lib/regex (docs/plans/lib/xml-part2.md, M2):
   XSD 1.1 Appendix G classes/subtraction/blocks/literals, XPath 3.1 section 7.6
   flags (s/m/i/x/q), reluctant quantifiers, captures, backreferences (\1..\99),
   replace/tokenize/analyze, FORX0001-FORX0004/XSD-REGEX errors, and ReDoS
   linear-time stress tests. *)
structure RegexSuiteTests =
struct
  val check = Expect.that

  fun mkFlags {s, m, i, x, q} : Regex.flags = {
    dotAll = s,
    multiLine = m,
    caseInsensitive = i,
    ignoreWhitespace = x,
    literal = q
  }

  fun xsd pat =
    Regex.compile {dialect = Regex.Xsd1_1, flags = Regex.defaultFlags, maxSteps = NONE} pat

  fun xpath pat =
    Regex.compile {dialect = Regex.XPath3_1, flags = Regex.defaultFlags, maxSteps = NONE} pat

  fun xpathF fl pat =
    Regex.compile {dialect = Regex.XPath3_1, flags = fl, maxSteps = NONE} pat

  fun pcre pat =
    Regex.compile {dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = NONE} pat

  fun pcreF fl pat =
    Regex.compile {dialect = Regex.PcreLite, flags = fl, maxSteps = NONE} pat

  fun expectCode (label, expectedCode, f) =
    Expect.raises (label, fn Regex.RegexError e => #code e = expectedCode | _ => false, f)

  fun repeatStr (s, n) =
    let
      fun go (0, acc) = String.concat acc
        | go (k, acc) = go (k - 1, s :: acc)
    in go (n, []) end

  (* 1. XSD 1.1 implicit anchoring and literal ^ / $ *)
  fun testXsdAnchoringAndLiterals () =
    let
      val rAbc = xsd "abc"
      val rCaretDollar = xsd "^a$"
      val rEsc = xsd "\\n\\r\\t\\\\\\|\\.\\-\\^\\?\\*\\+\\{\\}\\(\\)\\[\\]"
    in
      check ("xsd exact match", Regex.isMatch (rAbc, "abc"));
      check ("xsd rejects prefix extra", not (Regex.isMatch (rAbc, "xabc")));
      check ("xsd rejects suffix extra", not (Regex.isMatch (rAbc, "abcy")));
      check ("xsd caret and dollar are literal", Regex.isMatch (rCaretDollar, "^a$"));
      check ("xsd caret and dollar do not anchor", not (Regex.isMatch (rCaretDollar, "a")));
      check ("xsd single-char escapes", Regex.isMatch (rEsc, "\n\r\t\\|.-^?*+{}()[]"));
      check ("xsd findFirst matches whole",
        Regex.findFirst (rAbc, "abc") = SOME {whole = {start = 0, length = 3}, groups = Vector.fromList []});
      check ("xsd findFirst rejects partial", Regex.findFirst (rAbc, "xabcy") = NONE);
      check ("xsd findAll at most one", List.length (Regex.findAll (rAbc, "abc")) = 1);
      expectCode ("xsd rejects \\$ escape", "XSD-REGEX", fn () => xsd "\\$")
    end

  (* 2. XSD 1.1 character classes and nested subtraction *)
  fun testXsdCharClassesAndSubtraction () =
    let
      val rCons = xsd "[a-z-[aeiou]]+"
      val rNested = xsd "[a-z-[b-y-[m-p]]]"
      val rNegSub = xsd "[^a-z-[0-9]]"
      val rCatSub = xsd "[\\p{L}-[a-z]]+"
      val rLeadHyphen = xsd "[-a]"
      val rTrailHyphen = xsd "[a-]"
      val rOnlyHyphen = xsd "[-]"
      val rNegHyphen = xsd "[^-a]"
      val rMidCaret = xsd "[a^b]"
      val rEscCaret = xsd "[\\^a]"
    in
      check ("subtraction matches consonants", Regex.isMatch (rCons, "bcdfgz"));
      check ("subtraction rejects vowels", not (Regex.isMatch (rCons, "abc")));
      check ("nested sub includes a", Regex.isMatch (rNested, "a"));
      check ("nested sub includes z", Regex.isMatch (rNested, "z"));
      check ("nested sub re-includes m", Regex.isMatch (rNested, "m"));
      check ("nested sub re-includes p", Regex.isMatch (rNested, "p"));
      check ("nested sub excludes b", not (Regex.isMatch (rNested, "b")));
      check ("nested sub excludes q", not (Regex.isMatch (rNested, "q")));
      check ("negated class with sub excludes a", not (Regex.isMatch (rNegSub, "a")));
      check ("negated class with sub excludes 5", not (Regex.isMatch (rNegSub, "5")));
      check ("negated class with sub includes !", Regex.isMatch (rNegSub, "!"));
      check ("category minus ascii lower matches uppercase + Greek",
        Regex.isMatch (rCatSub, "AB\206\177\206\178"));
      check ("category minus ascii lower rejects ascii lower",
        not (Regex.isMatch (rCatSub, "Aa")));
      check ("leading hyphen", Regex.isMatch (rLeadHyphen, "-") andalso Regex.isMatch (rLeadHyphen, "a"));
      check ("trailing hyphen", Regex.isMatch (rTrailHyphen, "-") andalso Regex.isMatch (rTrailHyphen, "a"));
      check ("only hyphen", Regex.isMatch (rOnlyHyphen, "-") andalso not (Regex.isMatch (rOnlyHyphen, "a")));
      check ("negated leading hyphen",
        not (Regex.isMatch (rNegHyphen, "-")) andalso not (Regex.isMatch (rNegHyphen, "a"))
        andalso Regex.isMatch (rNegHyphen, "b"));
      check ("middle caret is literal", Regex.isMatch (rMidCaret, "^"));
      check ("escaped leading caret is literal", Regex.isMatch (rEscCaret, "^") andalso not (Regex.isMatch (rEscCaret, "b")));
      expectCode ("empty class []", "XSD-REGEX", fn () => xsd "[]");
      expectCode ("empty negated class [^]", "XSD-REGEX", fn () => xsd "[^]");
      expectCode ("empty before sub [-[a]]", "XSD-REGEX", fn () => xsd "[-[a]]");
      expectCode ("double hyphen [a--b]", "XSD-REGEX", fn () => xsd "[a--b]");
      expectCode ("leading double hyphen [--a]", "XSD-REGEX", fn () => xsd "[--a]");
      expectCode ("reversed range [z-a]", "XSD-REGEX", fn () => xsd "[z-a]");
      expectCode ("multi-char escape as range start", "XSD-REGEX", fn () => xsd "[\\d-a]");
      expectCode ("unescaped [ in class", "XSD-REGEX", fn () => xsd "[a[b]]")
    end

  (* 3. XSD 1.1 escapes, Unicode General Categories, and Unicode Blocks *)
  fun testXsdEscapesCategoriesAndBlocks () =
    let
      val rName = xsd "\\i\\c*"
      val rNotI = xsd "\\I"
      val rNotC = xsd "\\C"
      val rDigit = xsd "\\d+"
      val rNotDigit = xsd "\\D"
      val rSpace = xsd "\\s+"
      val rNotSpace = xsd "\\S+"
      val rWord = xsd "\\w+"
      val rNotWord = xsd "\\W+"
      val rUpper = xsd "\\p{Lu}+"
      val rLower = xsd "\\p{Ll}+"
      val rLetter = xsd "\\p{L}+"
      val rUnassigned = xsd "\\p{Cn}"
      val rNotLetter = xsd "\\P{L}+"
      val rBasicLatin = xsd "\\p{IsBasicLatin}+"
      val rGreek = xsd "\\p{IsGreek}+"
      val rGreekCoptic = xsd "\\p{IsGreekandCoptic}+"
      val rLat1Hyphen = xsd "\\p{IsLatin-1Supplement}+"
      val rLat1NoHyphen = xsd "\\p{IsLatin1Supplement}+"
      val rCyrillic = xsd "\\p{IsCyrillic}+"
      val rNotBasicLatin = xsd "\\P{IsBasicLatin}+"
    in
      (* XML 1.0 5e NameStartChar / NameChar *)
      check ("\\i\\c* accepts XML name with colon/underscore/digits/hyphen/dot",
        Regex.isMatch (rName, "ns:_elem-1.2"));
      check ("\\i\\c* accepts Greek + combining mark",
        Regex.isMatch (rName, "\206\177\204\128"));
      check ("\\i\\c* rejects leading digit", not (Regex.isMatch (rName, "1abc")));
      check ("\\i\\c* rejects leading hyphen", not (Regex.isMatch (rName, "-abc")));
      check ("\\I matches digit and hyphen", Regex.isMatch (rNotI, "0") andalso Regex.isMatch (rNotI, "-"));
      check ("\\C matches space", Regex.isMatch (rNotC, " ") andalso not (Regex.isMatch (rNotC, "-")));
      (* \d Nd including Arabic-Indic digit U+0667 *)
      check ("\\d matches ASCII and Arabic-Indic Nd", Regex.isMatch (rDigit, "09\217\167"));
      check ("\\D rejects digit", not (Regex.isMatch (rNotDigit, "5")) andalso Regex.isMatch (rNotDigit, "a"));
      (* \s is XML whitespace only, NOT NBSP U+00A0 *)
      check ("\\s matches space/tab/cr/lf", Regex.isMatch (rSpace, " \t\r\n"));
      check ("\\s rejects NBSP U+00A0", not (Regex.isMatch (rSpace, "\194\160")));
      check ("\\S accepts NBSP U+00A0", Regex.isMatch (rNotSpace, "\194\160"));
      (* \w is non-P,Z,C: includes letters, digits, symbols (+), excludes _ (Pc) and space *)
      check ("\\w accepts letters, digits, +", Regex.isMatch (rWord, "abc123+\206\177"));
      check ("\\w excludes underscore Pc", not (Regex.isMatch (rWord, "_")));
      check ("\\W matches underscore and punctuation", Regex.isMatch (rNotWord, "_., "));
      (* General categories *)
      check ("\\p{Lu}", Regex.isMatch (rUpper, "ABC\206\163") andalso not (Regex.isMatch (rUpper, "a")));
      check ("\\p{Ll}", Regex.isMatch (rLower, "abc\206\177") andalso not (Regex.isMatch (rLower, "A")));
      check ("\\p{L}", Regex.isMatch (rLetter, "Aa\206\177\228\184\173"));
      check ("\\p{Cn} matches unassigned U+0378", Regex.isMatch (rUnassigned, "\205\184"));
      check ("\\P{L} matches digits and punctuation", Regex.isMatch (rNotLetter, "123!"));
      (* Unicode blocks *)
      check ("\\p{IsBasicLatin}", Regex.isMatch (rBasicLatin, "Hello~09") andalso not (Regex.isMatch (rBasicLatin, "\195\169")));
      check ("\\p{IsGreek} legacy alias", Regex.isMatch (rGreek, "\206\177\206\178\206\163"));
      check ("\\p{IsGreekandCoptic}", Regex.isMatch (rGreekCoptic, "\206\177\206\178\206\163"));
      check ("\\p{IsLatin-1Supplement}", Regex.isMatch (rLat1Hyphen, "\195\169\195\159"));
      check ("\\p{IsLatin1Supplement}", Regex.isMatch (rLat1NoHyphen, "\195\169\195\159"));
      check ("\\p{IsCyrillic}", Regex.isMatch (rCyrillic, "\208\144\208\177"));
      check ("\\P{IsBasicLatin}", Regex.isMatch (rNotBasicLatin, "\195\169\206\177") andalso not (Regex.isMatch (rNotBasicLatin, "a")));
      expectCode ("unknown Unicode block", "XSD-REGEX", fn () => xsd "\\p{IsDoesNotExist}");
      expectCode ("unknown Unicode category", "XSD-REGEX", fn () => xsd "\\p{Zz}")
    end

  (* 4. XSD 1.1 rejections (reluctant quantifiers, backrefs, non-capturing, flags) *)
  fun testXsdRejections () =
    (expectCode ("xsd rejects *?", "XSD-REGEX", fn () => xsd "a*?");
     expectCode ("xsd rejects +?", "XSD-REGEX", fn () => xsd "a+?");
     expectCode ("xsd rejects ??", "XSD-REGEX", fn () => xsd "a??");
     expectCode ("xsd rejects {1,2}?", "XSD-REGEX", fn () => xsd "a{1,2}?");
     expectCode ("xsd rejects backref", "XSD-REGEX", fn () => xsd "(a)\\1");
     expectCode ("xsd rejects non-capturing group", "XSD-REGEX", fn () => xsd "(?:a)");
     expectCode ("xsd rejects flags with FORX0001", "FORX0001", fn () =>
       Regex.compile {dialect = Regex.Xsd1_1, flags = mkFlags {s = true, m = false, i = false, x = false, q = false}, maxSteps = NONE} "a"))

  (* 5. XPath 3.1 anchors and flags s, m, i, x, q *)
  fun testXPathAnchorsAndFlags () =
    let
      val flS = mkFlags {s = true, m = false, i = false, x = false, q = false}
      val flM = mkFlags {s = false, m = true, i = false, x = false, q = false}
      val flI = mkFlags {s = false, m = false, i = true, x = false, q = false}
      val flX = mkFlags {s = false, m = false, i = false, x = true, q = false}
      val flQ = mkFlags {s = false, m = false, i = false, x = false, q = true}
      val flQI = mkFlags {s = false, m = false, i = true, x = false, q = true}
      val flQX = mkFlags {s = false, m = false, i = false, x = true, q = true}
    in
      (* Unanchored default *)
      check ("xpath unanchored", Regex.isMatch (xpath "bc", "abcd"));
      check ("xpath ^ without m", not (Regex.isMatch (xpath "^b", "a\nb")));
      check ("xpath $ without m", not (Regex.isMatch (xpath "a$", "a\nb")));
      (* m flag *)
      check ("xpath ^ with m matches after LF", Regex.isMatch (xpathF flM "^b", "a\nb"));
      check ("xpath $ with m matches before LF", Regex.isMatch (xpathF flM "^a$", "a\nb"));
      check ("xpath ^ with m does NOT match at EOF after trailing LF",
        not (Regex.isMatch (xpathF flM "^$", "a\n")));
      check ("xpath m ignores CR", not (Regex.isMatch (xpathF flM "^b", "a\rb")));
      (* s flag *)
      check ("dot excludes LF without s", not (Regex.isMatch (xpath "^.$", "\n")));
      check ("dot excludes CR without s", not (Regex.isMatch (xpath "^.$", "\r")));
      check ("dot matches LF and CR with s",
        Regex.isMatch (xpathF flS "^..$", "\r\n"));
      (* i flag: Unicode CaseFolding C+S *)
      check ("i ASCII", Regex.isMatch (xpathF flI "^hello$", "HeLLo"));
      check ("i Kelvin sign U+212A matches k", Regex.isMatch (xpathF flI "^k$", "\226\132\170"));
      check ("i long s U+017F matches s", Regex.isMatch (xpathF flI "^s$", "\197\191"));
      check ("i Greek Sigma/sigma/final-sigma",
        Regex.isMatch (xpathF flI "^\206\163\206\163$", "\207\131\207\130"));
      check ("i German sharp S U+00DF / U+1E9E",
        Regex.isMatch (xpathF flI "^\195\159$", "\225\186\158"));
      check ("i range [j-l] includes Kelvin sign",
        Regex.isMatch (xpathF flI "^[j-l]$", "\226\132\170"));
      check ("i negated [^a] excludes A", not (Regex.isMatch (xpathF flI "^[^a]$", "A")));
      check ("i subtracted [a-z-[d]] excludes D", not (Regex.isMatch (xpathF flI "^[a-z-[d]]$", "D")));
      check ("i does NOT fold \\p{Lu}", not (Regex.isMatch (xpathF flI "^\\p{Lu}$", "a")));
      (* x flag *)
      check ("x strips whitespace outside class",
        Regex.isMatch (xpathF flX "^ a \t b \n { 2 } $", "abb"));
      check ("x preserves whitespace inside class",
        Regex.isMatch (xpathF flX "^[ ]+$", "   ") andalso not (Regex.isMatch (xpathF flX "^[ ]+$", "")));
      check ("x preserves whitespace inside subtracted class",
        not (Regex.isMatch (xpathF flX "^[a-z -[ ]]$", " ")) andalso Regex.isMatch (xpathF flX "^[a-z -[ ]]$", "a"));
      check ("x inside non-capturing group and prop",
        Regex.isMatch (xpathF flX "^ ( ? : \\p{ L u } ) $", "Z"));
      (* q flag *)
      check ("q treats metacharacters literally",
        Regex.isMatch (xpathF flQ "a.b+([1])$^\\", "xxa.b+([1])$^\\yy")
        andalso not (Regex.isMatch (xpathF flQ "a.b", "axb")));
      check ("q + i applies case folding to literals",
        Regex.isMatch (xpathF flQI "a.b", "A.B") andalso not (Regex.isMatch (xpathF flQI "a.b", "AXB")));
      check ("q + x ignores x and keeps spaces literal",
        Regex.isMatch (xpathF flQX "a b", "a b") andalso not (Regex.isMatch (xpathF flQX "a b", "ab")));
      check ("q disables $ and \\ in replace",
        Regex.replace (xpathF flQ "a.b", "xa.by", "$1\\z$") = "x$1\\z$y")
    end

  (* 6. Reluctant quantifiers, captures, and UTF-8 byte spans *)
  fun testQuantifiersCapturesAndUtf8 () =
    let
      val rGreedy = xpath "a+"
      val rReluctant = xpath "a+?"
      val rRelStar = xpath ".*?b"
      val rAlt = xpath "(a|ab)"
      val rNonCap = xpath "(?:a)(b)(c)?"
      val rRepOpt = xpath "(a(b)?)+"
      val rUtf8 = xpath "(\\p{L}+)"
      val rCounted = xpath "^a{2,4}?b"
    in
      check ("greedy a+ takes all", Regex.replace (rGreedy, "aaaa", "X") = "X");
      check ("reluctant a+? takes one each", Regex.replace (rReluctant, "aaaa", "X") = "XXXX");
      check ("reluctant .*?b", Regex.replace (rRelStar, "aabb", "X") = "XX");
      check ("leftmost-first alternation (a|ab)", Regex.replace (rAlt, "ab", "[$1]") = "[a]b");
      check ("non-capturing + optional group",
        case Regex.findFirst (rNonCap, "ab") of
          SOME {whole = {start = 0, length = 2}, groups} =>
            Vector.length groups = 2
            andalso Vector.sub (groups, 0) = SOME {start = 1, length = 1}
            andalso Vector.sub (groups, 1) = NONE
        | _ => false);
      check ("repeated group retains inner capture",
        Regex.replace (rRepOpt, "aba", "[$1|$2]") = "[a|b]");
      check ("counted reluctant {2,4}?",
        case Regex.findFirst (rCounted, "aaab") of
          SOME {whole = {start = 0, length = 4}, ...} => true
        | _ => false);
      check ("counted {0} matches empty and does not set group",
        case Regex.findFirst (xpath "(a){0}b", "b") of
          SOME {whole = {start = 0, length = 1}, groups} =>
            Vector.length groups = 1 andalso Vector.sub (groups, 0) = NONE
        | _ => false);
      (* UTF-8 byte offsets: "\240\159\152\128" (4 bytes) + "caf\195\169" (5 bytes) *)
      check ("exact UTF-8 byte span",
        case Regex.findFirst (rUtf8, "\240\159\152\128caf\195\169!") of
          SOME {whole = {start = 4, length = 5}, groups} =>
            Vector.sub (groups, 0) = SOME {start = 4, length = 5}
        | _ => false)
    end

  (* 7. Backreferences \1..\99, errors, and maxSteps *)
  fun testBackreferences () =
    let
      val flI = mkFlags {s = false, m = false, i = true, x = false, q = false}
      val rPair = xpath "^(\\w+)-(\\d+)-\\2-\\1$"
      val rTen = xpath "^(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)\\10$"
      val rTwoTen = xpath "^(a)(b)\\10$"
      val rQuant = xpath "^(ab)\\1+$"
      val rUnmatched = xpath "^(a)?b\\1$"
      val rCI = xpathF flI "^(a)\\1$"
      val rGreekCI = xpathF flI "^(\206\163)\\1$"
    in
      check ("multiple backrefs", Regex.isMatch (rPair, "foo-42-42-foo") andalso not (Regex.isMatch (rPair, "foo-42-43-foo")));
      check ("two-digit backref \\10 when 10 groups", Regex.isMatch (rTen, "abcdefghijj") andalso not (Regex.isMatch (rTen, "abcdefghija0")));
      check ("\\10 with 2 groups is \\1 + literal 0", Regex.isMatch (rTwoTen, "aba0") andalso not (Regex.isMatch (rTwoTen, "ab")));
      check ("quantified backref", Regex.isMatch (rQuant, "ababab") andalso not (Regex.isMatch (rQuant, "ab")));
      check ("unmatched optional group backref matches empty", Regex.isMatch (rUnmatched, "b"));
      check ("case-insensitive ASCII backref", Regex.isMatch (rCI, "aA") andalso Regex.isMatch (rCI, "Aa"));
      check ("case-insensitive Greek Sigma backref", Regex.isMatch (rGreekCI, "\206\163\207\130"));
      expectCode ("invalid backref \\0", "FORX0002", fn () => xpath "\\0");
      expectCode ("forward backref \\1(a)", "FORX0002", fn () => xpath "\\1(a)");
      expectCode ("out-of-range backref (a)\\2", "FORX0002", fn () => xpath "(a)\\2");
      expectCode ("self-referential backref (a\\1)", "FORX0002", fn () => xpath "(a\\1)");
      expectCode ("enclosing unclosed backref ((a)\\1)", "FORX0002", fn () => xpath "((a)\\1)");
      expectCode ("non-positive maxSteps raises FORX0001", "FORX0001", fn () =>
        Regex.compile {dialect = Regex.XPath3_1, flags = Regex.defaultFlags, maxSteps = SOME 0} "a");
      expectCode ("backref step limit exceeded raises FORX0002", "FORX0002", fn () =>
        let
          val re = Regex.compile {dialect = Regex.XPath3_1, flags = Regex.defaultFlags, maxSteps = SOME 15} "^(a+)\\1b$"
        in
          Regex.isMatch (re, "aaaaaaaaaaaaaaaaaaaa!")
        end)
    end

  (* 8. replace, tokenize, analyze, FORX0003, FORX0004 *)
  fun testReplaceTokenizeAnalyze () =
    let
      val r2 = xpath "(a)(b)"
      val r12 = xpath "(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)(k)(l)"
      val rComma = xpath ","
      val rNum = xpath "(\\d+)(?:([a-z]))?"
      val rZeroStar = xpath "a*"
      val rZeroCaret = xpath "^"
      val rZeroEmpty = xpath ""
    in
      (* replace group substitution rules *)
      check ("replace $0", Regex.replace (r2, "xaby", "[$0]") = "x[ab]y");
      check ("replace $01 is $0 + literal 1", Regex.replace (r2, "ab", "$01") = "ab1");
      check ("replace $12 with 2 groups is $1 + literal 2", Regex.replace (r2, "ab", "$12") = "a2");
      check ("replace $12 with 12 groups is group 12", Regex.replace (r12, "abcdefghijkl", "$12") = "l");
      check ("replace $3 out-of-range is empty", Regex.replace (r2, "ab", "[$3]") = "[]");
      check ("replace escaped \\$ and \\\\", Regex.replace (r2, "ab", "\\$1\\\\$2") = "$1\\b");
      (* tokenize *)
      check ("tokenize empty input -> []", Regex.tokenize (rComma, "") = []);
      check ("tokenize no match -> [input]", Regex.tokenize (rComma, "abc") = ["abc"]);
      check ("tokenize trailing/leading/empty delimiters",
        Regex.tokenize (rComma, ",a,,b,") = ["", "a", "", "b", ""]);
      (* analyze *)
      check ("analyze empty input -> []", Regex.analyze (rNum, "") = []);
      check ("analyze no match -> [NonMatch]", Regex.analyze (rNum, "!!!") = [Regex.NonMatch "!!!"]);
      check ("analyze alternating parts and optional groups",
        Regex.analyze (rNum, "x12a+34!") =
          [Regex.NonMatch "x",
           Regex.Match {text = "12a", groups = [(1, "12"), (2, "a")]},
           Regex.NonMatch "+",
           Regex.Match {text = "34", groups = [(1, "34")]},
           Regex.NonMatch "!"]);
      (* FORX0003 zero-length match guards *)
      check ("matchesZeroLength true for a*", Regex.matchesZeroLength rZeroStar);
      check ("matchesZeroLength true for ^", Regex.matchesZeroLength rZeroCaret);
      check ("matchesZeroLength true for empty", Regex.matchesZeroLength rZeroEmpty);
      check ("matchesZeroLength false for a+", not (Regex.matchesZeroLength (xpath "a+")));
      expectCode ("replace FORX0003 on a*", "FORX0003", fn () => Regex.replace (rZeroStar, "abc", "x"));
      expectCode ("tokenize FORX0003 on ^", "FORX0003", fn () => Regex.tokenize (rZeroCaret, "abc"));
      expectCode ("analyze FORX0003 on empty", "FORX0003", fn () => Regex.analyze (rZeroEmpty, ""));
      (* FORX0004 replacement syntax errors, even when pattern does not match *)
      expectCode ("replace FORX0004 trailing $", "FORX0004", fn () => Regex.replace (r2, "zzz", "$"));
      expectCode ("replace FORX0004 $x", "FORX0004", fn () => Regex.replace (r2, "zzz", "$x"));
      expectCode ("replace FORX0004 trailing \\", "FORX0004", fn () => Regex.replace (r2, "zzz", "\\"));
      expectCode ("replace FORX0004 \\n", "FORX0004", fn () => Regex.replace (r2, "zzz", "\\n"))
    end

  (* 9. ReDoS linear-time NFA & memoized backtracker stress tests *)
  fun testReDoSStress () =
    let
      val a500 = repeatStr ("a", 500) ^ "!"
      val a35 = repeatStr ("a", 35)
      val a34 = repeatStr ("a", 34)
      val rEvil1 = xpath "(a+)+b"
      val rEvil2 = xpath "(a|a)+b"
      val rEvil3 = xpath "(a?){35}a{35}"
      val rEvil4 = xsd "([a-zA-Z]+)*b"
      val rMemoBackref = xpath "(a)\\1(b+)+c"
      val b200 = "aa" ^ repeatStr ("b", 200) ^ "!"
    in
      check ("ReDoS (a+)+b isMatch false fast", not (Regex.isMatch (rEvil1, a500)));
      check ("ReDoS (a+)+b findFirst NONE fast", Regex.findFirst (rEvil1, a500) = NONE);
      check ("ReDoS (a|a)+b isMatch false fast", not (Regex.isMatch (rEvil2, a500)));
      check ("ReDoS (a?){35}a{35} matches 35 a's fast", Regex.isMatch (rEvil3, a35));
      check ("ReDoS (a?){35}a{35} rejects 34 a's fast", not (Regex.isMatch (rEvil3, a34)));
      check ("ReDoS XSD ([a-zA-Z]+)*b rejects fast", not (Regex.isMatch (rEvil4, a500)));
      check ("Memoized backref (a)\\1(b+)+c rejects fast within budget",
        not (Regex.isMatch (rMemoBackref, b200)))
    end

  (* 10. RFC 9485 I-Regexp (IRegexp & IRegexpSearch) *)
  fun testIRegexp () =
    let
      fun ireg pat = Regex.compile {dialect = Regex.IRegexp, flags = Regex.defaultFlags, maxSteps = NONE} pat
      fun isearch pat = Regex.compile {dialect = Regex.IRegexpSearch, flags = Regex.defaultFlags, maxSteps = NONE} pat
    in
      check ("IRegexp full-string match", Regex.isMatch (ireg "a.c", "abc") andalso not (Regex.isMatch (ireg "a.c", "xabcy")));
      check ("IRegexpSearch substring match", Regex.isMatch (isearch "a.c", "xabcy") andalso not (Regex.isMatch (isearch "a.c", "a\nc")));
      check ("IRegexp dot excludes LF and CR", not (Regex.isMatch (ireg ".", "\n")) andalso not (Regex.isMatch (ireg ".", "\r")) andalso Regex.isMatch (ireg ".", "\t"));
      check ("IRegexp caret and dollar are literal", Regex.isMatch (ireg "^a$", "^a$") andalso not (Regex.isMatch (ireg "^a$", "a")));
      check ("IRegexp Unicode category \\p{Lu}", Regex.isMatch (ireg "\\p{Lu}+", "ABC") andalso not (Regex.isMatch (ireg "\\p{Lu}+", "Abc")));
      check ("IRegexp leading/trailing dash in class", Regex.isMatch (ireg "[-a]+", "-a-") andalso Regex.isMatch (ireg "[a-]+", "a-a"));
      check ("IRegexp ReDoS linear time", not (Regex.isMatch (ireg "(a+)+b", repeatStr ("a", 400) ^ "!")));
      expectCode ("IRegexp rejects \\d", "IREGEXP", fn () => ireg "\\d");
      expectCode ("IRegexp rejects \\s", "IREGEXP", fn () => ireg "\\s");
      expectCode ("IRegexp rejects \\w", "IREGEXP", fn () => ireg "\\w");
      expectCode ("IRegexp rejects \\i", "IREGEXP", fn () => ireg "\\i");
      expectCode ("IRegexp rejects \\p{IsBasicLatin}", "IREGEXP", fn () => ireg "\\p{IsBasicLatin}");
      expectCode ("IRegexp rejects \\p{Cs}", "IREGEXP", fn () => ireg "\\p{Cs}");
      expectCode ("IRegexp rejects char class subtraction", "IREGEXP", fn () => ireg "[a-z-[aeiou]]");
      expectCode ("IRegexp rejects reluctant quantifier", "IREGEXP", fn () => ireg "a+?");
      expectCode ("IRegexp rejects non-capturing group", "IREGEXP", fn () => ireg "(?:a)");
      expectCode ("IRegexp rejects backreference", "IREGEXP", fn () => ireg "(a)\\1");
      expectCode ("IRegexp rejects flags", "FORX0001", fn () =>
        Regex.compile {dialect = Regex.IRegexp, flags = mkFlags {s = true, m = false, i = false, x = false, q = false}, maxSteps = NONE} "a")
    end

  fun matchTexts (re, input) =
    List.map (fn m => String.substring (input, #start (#whole m), #length (#whole m)))
      (Regex.findAll (re, input))

  (* 11. PcreLite anchors, word boundaries, and escapes *)
  fun testPcreAnchorsWordBoundariesAndEscapes () =
    let
      val flM = mkFlags {s = false, m = true, i = false, x = false, q = false}
    in
      check ("PcreLite unanchored", Regex.isMatch (pcre "bc", "abcd"));
      check ("PcreLite \\A and \\z ignore m",
        not (Regex.isMatch (pcreF flM "\\Ab", "a\nb"))
        andalso not (Regex.isMatch (pcreF flM "a\\z", "a\nb"))
        andalso Regex.isMatch (pcreF flM "\\Aa\\nb\\z", "a\nb"));
      check ("PcreLite \\Z matches EOF and before trailing LF",
        Regex.isMatch (pcre "a\\Z", "a")
        andalso Regex.isMatch (pcre "a\\Z", "a\n")
        andalso not (Regex.isMatch (pcre "a\\Z", "a\n\n")));
      check ("PcreLite \\b and \\B with ASCII and _",
        Regex.isMatch (pcre "\\bhello\\b", "hello-world")
        andalso not (Regex.isMatch (pcre "\\bhello\\b", "hello_world"))
        andalso Regex.isMatch (pcre "\\bhello_world\\b", "hello_world!")
        andalso Regex.isMatch (pcre "\\Bll\\B", "hello")
        andalso not (Regex.isMatch (pcre "\\b", ""))
        andalso Regex.isMatch (pcre "\\B", ""));
      check ("PcreLite \\b with Unicode letters and digits",
        Regex.isMatch (pcre "\\b\\p{L}+\\b", " \206\177\206\178 ")
        andalso Regex.isMatch (pcre "\\b123\\b", "x+123-y"));
      check ("PcreLite \\w includes _ and excludes +",
        Regex.isMatch (pcre "^\\w+$", "a_1\206\177\217\167")
        andalso not (Regex.isMatch (pcre "\\w", "+")));
      check ("PcreLite \\s uses Unicode White_Space (NBSP, VT, FF, U+3000)",
        Regex.isMatch (pcre "^\\s+$", " \t\r\n\011\012\194\160\227\128\128")
        andalso not (Regex.isMatch (pcre "\\S", "\194\160")));
      check ("PcreLite \\v \\f \\xNN \\uNNNN \\u{H...}",
        Regex.isMatch (pcre "^\\v\\f\\x41\\u03B1\\u{1F600}$", "\011\012A\206\177\240\159\152\128"));
      check ("PcreLite \\x{H...} in class",
        Regex.isMatch (pcre "^[\\x{41}-\\x{43}\\u03B1]+$", "AB\206\177C"));
      expectCode ("PcreLite rejects XML \\i", "PCRE-REGEX", fn () => pcre "\\i");
      expectCode ("PcreLite rejects XML \\c", "PCRE-REGEX", fn () => pcre "\\c");
      expectCode ("PcreLite rejects surrogate \\uD800", "PCRE-REGEX", fn () => pcre "\\uD800");
      expectCode ("PcreLite rejects out-of-range \\u{110000}", "PCRE-REGEX", fn () => pcre "\\u{110000}")
    end

  (* 12. PcreLite character-class and punctuation escape rules *)
  fun testPcreCharClassesAndEscapes () =
    (check ("PcreLite unescaped [ in class",
       Regex.isMatch (pcre "^[a[b]+$", "a[b"));
     check ("PcreLite -- and literal - in class",
       Regex.isMatch (pcre "^[a-z--]+$", "az-")
       andalso Regex.isMatch (pcre "^[--0]+$", "-./0")
       andalso Regex.isMatch (pcre "^[\\d-a]+$", "1-a"));
     check ("PcreLite -[... not treated as class subtraction",
       Regex.isMatch (pcre "^[a-z-[0]+$", "a-0[z")
       andalso not (Regex.isMatch (pcre "^[a-z-[0]+$", "1")));
     check ("PcreLite leading ] in class",
       Regex.isMatch (pcre "^[]a]+$", "]a]")
       andalso Regex.isMatch (pcre "^[^]a]+$", "bc")
       andalso not (Regex.isMatch (pcre "^[^]a]$", "]")));
     check ("PcreLite punctuation escapes",
       Regex.isMatch (pcre "^\\/\\'\\\"\\-\\+\\.\\\\\\ \\#$", "/'\"-+.\\ #")
       andalso Regex.isMatch (pcre "^[\\/\\'\\\"\\-\\+]+$", "/'\"-+")))

  (* 13. PcreLite lexically scoped inline flags *)
  fun testPcreInlineFlagsAndScoping () =
    let
      val flI = mkFlags {s = false, m = false, i = true, x = false, q = false}
      val flM = mkFlags {s = false, m = true, i = false, x = false, q = false}
      val flS = mkFlags {s = true, m = false, i = false, x = false, q = false}
    in
      check ("(?i:...) scopes case insensitivity",
        Regex.isMatch (pcre "^(?i:ab)c$", "ABc")
        andalso not (Regex.isMatch (pcre "^(?i:ab)c$", "ABC")));
      check ("(?-i:...) restores case sensitivity",
        Regex.isMatch (pcreF flI "^a(?-i:b)c$", "AbC")
        andalso not (Regex.isMatch (pcreF flI "^a(?-i:b)c$", "ABC")));
      check ("(?i:...) folds \\p{Lu}/\\p{Ll}/\\p{Lt} in PcreLite",
        Regex.isMatch (pcre "^(?i:\\p{Lu})+$", "Aa\197\133\206\163\207\131")
        andalso Regex.isMatch (pcre "^(?i:[\\p{Lu}])+$", "aA")
        andalso not (Regex.isMatch (pcre "^(?i:\\P{Lu})$", "a"))
        andalso not (Regex.isMatch (pcreF flI "^(?-i:\\p{Lu})$", "a")));
      check ("(?i:...) scopes backreference",
        Regex.isMatch (pcre "^(a)(?i:\\1)$", "aA")
        andalso not (Regex.isMatch (pcreF flI "^(a)(?-i:\\1)$", "aA")));
      check ("(?m:...) and (?-m:...) scope multiline anchors",
        Regex.isMatch (pcre "(?m:^b)", "a\nb")
        andalso not (Regex.isMatch (pcreF flM "(?-m:^b)", "a\nb")));
      check ("(?s:...) and (?-s:...) scope dotAll",
        Regex.isMatch (pcre "^(?s:.)$", "\n")
        andalso not (Regex.isMatch (pcreF flS "^(?-s:.)$", "\n")));
      check ("(?x:...) and (?-x:...) scope whitespace and # comments",
        Regex.isMatch (pcre "^(?x: a # comment\n b (?-x:c d) e )$", "abc de")
        andalso not (Regex.isMatch (pcre "^(?x: a (?-x: b c ) d )$", "abcd")));
      check ("standalone (?i) and (?#comment)",
        Regex.isMatch (pcre "^(?i)ab(?#skip)cd$", "ABCD"));
      expectCode ("invalid inline flag (?q:a)", "PCRE-REGEX", fn () => pcre "(?q:a)");
      expectCode ("empty negated inline flag (?-:a)", "PCRE-REGEX", fn () => pcre "(?-:a)")
    end

  (* 14. PcreLite possessive quantifiers, atomic groups, and lookarounds *)
  fun testPcrePossessiveAtomicAndLookaround () =
    (check ("possessive quantifiers *+, ++, ?+, {m,n}+",
       not (Regex.isMatch (pcre "a++a", "aaa"))
       andalso not (Regex.isMatch (pcre "a*+a", "aaa"))
       andalso not (Regex.isMatch (pcre "a?+a", "a"))
       andalso not (Regex.isMatch (pcre "a{2,3}+a", "aaa"))
       andalso Regex.isMatch (pcre "a{2,3}+a", "aaaa"));
     check ("atomic group (?>...) commits first branch",
       Regex.isMatch (pcre "^(?>a|ab)b$", "ab")
       andalso not (Regex.isMatch (pcre "^(?>ab|a)b$", "ab"))
       andalso not (Regex.isMatch (pcre "^(?>a+)a$", "aaa")));
     check ("lookahead (?=...) and (?!...)",
       matchTexts (pcre "\\w+(?=\\d)", "a1 b c2") = ["a", "c"]
       andalso matchTexts (pcre "\\s+(?!\\S)", "a   b  ") = ["  ", "  "]);
     check ("fixed-width lookbehind (?<=...) and (?<!...)",
       matchTexts (pcre "(?<=aa|bb)\\d+", "aa1 bb2 c3") = ["1", "2"]
       andalso matchTexts (pcre "(?<!a)\\d+", "a1 b2") = ["2"]);
     check ("positive lookaround preserves capture for backref",
       Regex.isMatch (pcre "^(?=(a))\\1$", "a"));
     check ("negative lookahead isolates slots on failure and does not leak captures",
       case Regex.findFirst (pcre "^(?:(?!(a)b)|(.))(.)$", "ab") of
         SOME {groups, ...} =>
           Vector.sub (groups, 0) = NONE
           andalso Vector.sub (groups, 1) = SOME {start = 0, length = 1}
           andalso Vector.sub (groups, 2) = SOME {start = 1, length = 1}
       | NONE => false);
     check ("atomic group failure restores outer slots",
       case Regex.findFirst (pcre "^(?:(?>a(b))c|(a)(b))$", "ab") of
         SOME {groups, ...} =>
           Vector.sub (groups, 0) = NONE
           andalso Vector.sub (groups, 1) = SOME {start = 0, length = 1}
           andalso Vector.sub (groups, 2) = SOME {start = 1, length = 1}
       | NONE => false);
     expectCode ("variable-width lookbehind (?<=a+)b rejected", "PCRE-REGEX", fn () => pcre "(?<=a+)b");
     expectCode ("variable-width alt lookbehind (?<=a|bb) rejected", "PCRE-REGEX", fn () => pcre "(?<=a|bb)c");
     expectCode ("variable-width neg lookbehind (?<!a?) rejected", "PCRE-REGEX", fn () => pcre "(?<!a?)b");
     expectCode ("backref in lookbehind (?<=\\1) rejected", "PCRE-REGEX", fn () => pcre "(a)(?<=\\1)b"))

  (* 15. PcreLite named captures, groupNames, and findFrom *)
  fun testPcreNamedCapturesAndFindFrom () =
    let
      val rNamed = pcre "(?<word>\\w+)-(x)-(?P<num>\\d+)"
      val rLookbehind = pcre "(?<=a)b+"
      val rUtf8 = pcre "(?<=\\p{L})[a-z]+"
    in
      check ("groupNames sorted by 1-based index",
        Regex.groupNames rNamed = [("word", 1), ("num", 3)]);
      check ("named capture fills match_result groups",
        case Regex.findFirst (rNamed, "foo-x-42") of
          SOME {whole = {start = 0, length = 8}, groups} =>
            Vector.sub (groups, 0) = SOME {start = 0, length = 3}
            andalso Vector.sub (groups, 1) = SOME {start = 4, length = 1}
            andalso Vector.sub (groups, 2) = SOME {start = 6, length = 2}
        | _ => false);
      check ("findFrom preserves lookbehind visibility",
        Regex.findFrom (rLookbehind, "xabb", 2) =
          SOME {whole = {start = 2, length = 2}, groups = Vector.fromList []});
      check ("findFrom respects UTF-8 boundaries and lookbehind across multibyte",
        Regex.findFrom (rUtf8, "\195\169ab", 2) =
          SOME {whole = {start = 2, length = 2}, groups = Vector.fromList []});
      check ("findFrom at size input matches \\z",
        Regex.findFrom (pcre "\\z", "abc", 3) =
          SOME {whole = {start = 3, length = 0}, groups = Vector.fromList []});
      check ("findFrom on anchored XSD returns NONE when startByte > 0",
        Regex.findFrom (xsd "abc", "abc", 1) = NONE);
      expectCode ("findFrom non-UTF8 boundary raises PCRE-OFFSET", "PCRE-OFFSET", fn () =>
        Regex.findFrom (rUtf8, "\195\169ab", 1));
      Expect.raises ("findFrom negative offset raises Subscript",
        fn Subscript => true | _ => false, fn () => Regex.findFrom (rLookbehind, "abc", ~1));
      Expect.raises ("findFrom past-end offset raises Subscript",
        fn Subscript => true | _ => false, fn () => Regex.findFrom (rLookbehind, "abc", 4));
      expectCode ("empty group name (?<>a)", "PCRE-REGEX", fn () => pcre "(?<>a)");
      expectCode ("invalid group name (?<1a>a)", "PCRE-REGEX", fn () => pcre "(?<1a>a)")
    end

  (* 16. OpenAI/Llama-3/Qwen-2 pre-tokenizer regexes and ReDoS step-budget bombs *)
  fun testPcreTokenizersAndReDoS () =
    let
      val r50k = pcre "'s|'t|'re|'ve|'m|'ll|'d| ?\\p{L}+| ?\\p{N}+| ?[^\\s\\p{L}\\p{N}]+|\\s+(?!\\S)|\\s+"
      val cl100k = pcre "(?i:'s|'t|'re|'ve|'m|'ll|'d)|[^\\r\\n\\p{L}\\p{N}]?\\p{L}+|\\p{N}{1,3}| ?[^\\s\\p{L}\\p{N}]+[\\r\\n]*|\\s*[\\r\\n]+|\\s+(?!\\S)|\\s+"
      val o200k = pcre "[^\\r\\n\\p{L}\\p{N}]?[\\p{Lu}\\p{Lt}\\p{Lm}\\p{Lo}\\p{M}]*[\\p{Ll}\\p{Lm}\\p{Lo}\\p{M}]+(?i:'s|'t|'re|'ve|'m|'ll|'d)?|[^\\r\\n\\p{L}\\p{N}]?[\\p{Lu}\\p{Lt}\\p{Lm}\\p{Lo}\\p{M}]+[\\p{Ll}\\p{Lm}\\p{Lo}\\p{M}]*(?i:'s|'t|'re|'ve|'m|'ll|'d)?|\\p{N}{1,3}| ?[^\\s\\p{L}\\p{N}]+[\\r\\n/]*|\\s*[\\r\\n]+|\\s+(?!\\S)|\\s+"
      val llama3 = pcre "(?i:'s|'t|'re|'ve|'m|'ll|'d)|[^\\r\\n\\p{L}\\p{N}]?\\p{L}+|\\p{N}{1,3}| ?[^\\s\\p{L}\\p{N}]+[\\r\\n]*|\\s*[\\r\\n]+|\\s+(?!\\S)|\\s+"
      val qwen2 = pcre "(?i:'s|'t|'re|'ve|'m|'ll|'d)|[^\\r\\n\\p{L}\\p{N}]?\\p{L}+|\\p{N}| ?[^\\s\\p{L}\\p{N}]+[\\r\\n]*|\\s*[\\r\\n]+|\\s+(?!\\S)|\\s+"
      val sample1 = "Hello, world! Don't stop 12345   x\n"
      val sample2 = "HelloWorld I'VE 42a/b   end"
      val rNfaEvil = pcre "(a+)+b"
      val a500 = repeatStr ("a", 500) ^ "!"
      val rBomb = Regex.compile {dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = SOME 200} "^(a+)(a+)(a+)\\1\\2\\3c$"
      val a30 = repeatStr ("a", 30) ^ "!"
    in
      check ("r50k_base/p50k_base tokenization",
        matchTexts (r50k, "Hello, world! don't 12345  x") =
          ["Hello", ",", " world", "!", " don", "'t", " 12345", " ", " x"]
        andalso matchTexts (r50k, "a  ") = ["a", "  "]);
      check ("cl100k_base tokenization",
        matchTexts (cl100k, sample1) =
          ["Hello", ",", " world", "!", " Don", "'t", " stop", " ", "123", "45", "  ", " x", "\n"]
        andalso matchTexts (cl100k, "a   \n") = ["a", "   \n"]);
      check ("o200k_base tokenization",
        matchTexts (o200k, sample2) =
          ["Hello", "World", " I'VE", " ", "42", "a", "/b", "  ", " end"]);
      check ("Llama-3 tokenization",
        matchTexts (llama3, "I'VE 1234!") = ["I", "'VE", " ", "123", "4", "!"]);
      check ("Qwen-2 single-digit tokenization",
        matchTexts (qwen2, "I'VE 123!") = ["I", "'VE", " ", "1", "2", "3", "!"]);
      check ("PcreLite linear NFA on (a+)+b",
        not (Regex.isMatch (rNfaEvil, a500)));
      expectCode ("PcreLite ReDoS bomb raises PCRE-STEPS", "PCRE-STEPS", fn () =>
        Regex.isMatch (rBomb, a30))
    end

  (* 17. Audit regressions: DoS bounds, nesting depth, balanced Alt, iterative
     NFA/VM, sound memoization after IJmp, shared findAll step budget, small
     maxSteps compile, duplicate group names, zero-width findAll, invalid UTF-8 *)
  fun testAuditRegressions () =
    let
      val bigAltPat =
        let
          fun build (i, acc) =
            if i < 0 then String.concatWith "|" acc
            else build (i - 1, ("w" ^ Int.toString i) :: acc)
        in build (999, []) end
      val rBigAlt = xpath bigAltPat
      val rEpsChain = xpath (repeatStr ("a?", 500) ^ "b")
      val rLongVm = pcre "(?=\\w)\\w+"
      val a5000 = repeatStr ("a", 5000)
      val rMemoAlt = Regex.compile {dialect = Regex.XPath3_1, flags = Regex.defaultFlags, maxSteps = SOME 50000} "^(a)\\1(b|b|c)+d$"
      val rMemoAlt2 = Regex.compile {dialect = Regex.XPath3_1, flags = Regex.defaultFlags, maxSteps = SOME 50000} "^(a)\\1(?:b+|b+)+d$"
      val rMemoNull = Regex.compile {dialect = Regex.XPath3_1, flags = Regex.defaultFlags, maxSteps = SOME 50000} "^(a)\\1(b*|b*)+d$"
      val b100 = "aa" ^ repeatStr ("b", 100) ^ "!"
      val b50 = "aa" ^ repeatStr ("b", 50) ^ "!"
      val rSmallBudgetXpath =
        Regex.compile {dialect = Regex.XPath3_1, flags = Regex.defaultFlags, maxSteps = SOME 1} "^(a)\\1$"
      val rSmallBudgetPcre =
        Regex.compile {dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = SOME 1} "(?<=a)b"
      val rFindAllBudget =
        Regex.compile {dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = SOME 50} "(?=\\w)\\w+"
      val rMultiCap = xpath "([a-z]+)=(\\d+)"
      val rNestOk = xpath (repeatStr ("(", 200) ^ "a" ^ repeatStr (")", 200))
      val rEmptyRep = xpath "(?:){100000}"
      val badUtf8 = "\226\130a"
    in
      (* Quantifier bound and compile-work bombs *)
      expectCode ("quantifier overflow bomb a{1000000000} rejected", "FORX0002", fn () => xpath "a{1000000000}");
      expectCode ("quantifier above maxBound a{200001} rejected", "FORX0002", fn () => xpath "a{200001}");
      expectCode ("nested repetition bomb ((a{100}){100}){100} rejected", "FORX0002", fn () => xpath "((a{100}){100}){100}");
      expectCode ("nested zero-count compile-work bomb rejected fast", "FORX0002", fn () =>
        xpath "((((a{0}){100}){100}){100}){100}");
      check ("empty-body repetition (?:){100000} compiles fast",
        Regex.matchesZeroLength rEmptyRep andalso Regex.isMatch (rEmptyRep, ""));
      (* Nesting depth limits *)
      expectCode ("300 nested parens rejected", "FORX0002", fn () =>
        xpath (repeatStr ("(", 300) ^ "a" ^ repeatStr (")", 300)));
      expectCode ("300 nested XSD char class subtractions rejected", "XSD-REGEX", fn () =>
        xsd (repeatStr ("[a-", 300) ^ "[b]" ^ repeatStr ("]", 300)));
      check ("200 nested parens compiles and matches", Regex.isMatch (rNestOk, "a"));
      (* Balanced alternation & iterative epsilon closure & iterative backtracking VM *)
      check ("1000-branch alternation matches first/mid/last",
        Regex.isMatch (rBigAlt, "w0")
        andalso Regex.isMatch (rBigAlt, "w500")
        andalso Regex.isMatch (rBigAlt, "w999")
        andalso not (Regex.isMatch (rBigAlt, "x999")));
      check ("balanced alt preserves leftmost-first priority",
        matchTexts (xpath "a|ab|abc|abcd", "abcd") = ["a"]);
      check ("500-step epsilon chain runs iteratively",
        Regex.isMatch (rEpsChain, "b")
        andalso (case Regex.findFirst (rEpsChain, "aaab") of
                   SOME {whole = {start = 0, length = 4}, ...} => true
                 | NONE => false));
      check ("backtracking VM handles 5000-char match iteratively",
        case Regex.findFirst (rLongVm, a5000) of
          SOME {whole = {start = 0, length = 5000}, ...} => true
        | NONE => false);
      (* Memoization after IJmp avoids exponential ReDoS *)
      check ("memoized (a)\\1(b|b|c)+d rejects fast", not (Regex.isMatch (rMemoAlt, b100)));
      check ("memoized (a)\\1(?:b+|b+)+d rejects fast", not (Regex.isMatch (rMemoAlt2, b100)));
      check ("memoized (a)\\1(b*|b*)+d rejects fast", not (Regex.isMatch (rMemoNull, b50)));
      check ("backtracking VM epsilon-cycle soundness",
        matchTexts (pcre "((a?)*)(?=b)b", "aab") = ["aab"]
        andalso matchTexts (pcre "(|a)*(?=b)b", "ab") = ["ab"]
        andalso matchTexts (pcre "(|a)*(?=)", "a") = ["a", ""]);
      (* Small valid maxSteps compiles without spurious step error, fails on match *)
      check ("small maxSteps compiles cleanly (XPath)", not (Regex.matchesZeroLength rSmallBudgetXpath));
      expectCode ("small maxSteps XPath raises FORX0002 on match", "FORX0002", fn () =>
        Regex.isMatch (rSmallBudgetXpath, "aa"));
      check ("small maxSteps compiles cleanly (PcreLite)", not (Regex.matchesZeroLength rSmallBudgetPcre));
      expectCode ("small maxSteps PcreLite raises PCRE-STEPS on match", "PCRE-STEPS", fn () =>
        Regex.isMatch (rSmallBudgetPcre, "ab"));
      (* Shared maxSteps budget across findAll *)
      expectCode ("findAll shares maxSteps across matches", "PCRE-STEPS", fn () =>
        Regex.findAll (rFindAllBudget, "a b c d e f g h i j k l m n o p q r s t u v w x y z"));
      (* Duplicate named capture groups rejected *)
      expectCode ("duplicate (?<x>a)(?<x>b) rejected", "PCRE-REGEX", fn () => pcre "(?<x>a)(?<x>b)");
      expectCode ("duplicate (?<x>a)(?P<x>b) rejected", "PCRE-REGEX", fn () => pcre "(?<x>a)(?P<x>b)");
      (* Zero-width findAll / replace termination *)
      check ("findAll on empty pattern terminates",
        List.map #whole (Regex.findAll (xpath "", "ab")) =
          [{start = 0, length = 0}, {start = 1, length = 0}, {start = 2, length = 0}]);
      check ("findAll on a* terminates",
        List.map #whole (Regex.findAll (xpath "a*", "ab")) =
          [{start = 0, length = 1}, {start = 1, length = 0}, {start = 2, length = 0}]);
      check ("findAll on ^ and $ terminates",
        List.map #whole (Regex.findAll (xpath "^", "ab")) = [{start = 0, length = 0}]
        andalso List.map #whole (Regex.findAll (xpath "$", "ab")) = [{start = 2, length = 0}]);
      check ("replace on \\b inserts at word boundaries without looping",
        Regex.replace (pcre "\\b", "hi there", "|") = "|hi| |there|");
      check ("findAll on (?=a) terminates",
        List.map #whole (Regex.findAll (pcre "(?=a)", "aa")) =
          [{start = 0, length = 0}, {start = 1, length = 0}]);
      (* Pike VM reused seen array + multi-match captures *)
      check ("findAll with captures returns all spans accurately",
        case Regex.findAll (rMultiCap, "a=1 b=22 c=333") of
          [m1, m2, m3] =>
            #whole m1 = {start = 0, length = 3}
            andalso Vector.sub (#groups m1, 0) = SOME {start = 0, length = 1}
            andalso Vector.sub (#groups m1, 1) = SOME {start = 2, length = 1}
            andalso #whole m2 = {start = 4, length = 4}
            andalso Vector.sub (#groups m2, 0) = SOME {start = 4, length = 1}
            andalso Vector.sub (#groups m2, 1) = SOME {start = 6, length = 2}
            andalso #whole m3 = {start = 9, length = 5}
            andalso Vector.sub (#groups m3, 0) = SOME {start = 9, length = 1}
            andalso Vector.sub (#groups m3, 1) = SOME {start = 11, length = 3}
        | _ => false);
      (* Invalid UTF-8 in pattern and input *)
      expectCode ("invalid UTF-8 in XPath pattern", "FORX0002", fn () => xpath "\255");
      expectCode ("invalid UTF-8 in PcreLite pattern", "PCRE-REGEX", fn () => pcre "\226\130");
      check ("invalid UTF-8 input preserves byte offsets",
        Regex.findFirst (xpath "a", badUtf8) =
          SOME {whole = {start = 2, length = 1}, groups = Vector.fromList []});
      expectCode ("findFrom inside ill-formed UTF-8 sequence raises PCRE-OFFSET", "PCRE-OFFSET", fn () =>
        Regex.findFrom (pcre "a", badUtf8, 1))
    end

  val tests =
    Test.describe "regex"
      [Test.it "xsd11-anchoring-and-literals" testXsdAnchoringAndLiterals,
       Test.it "xsd11-char-classes-and-subtraction" testXsdCharClassesAndSubtraction,
       Test.it "xsd11-escapes-unicode-categories-and-blocks" testXsdEscapesCategoriesAndBlocks,
       Test.it "xsd11-rejections" testXsdRejections,
       Test.it "xpath31-anchors-and-flags" testXPathAnchorsAndFlags,
       Test.it "xpath31-quantifiers-captures-and-utf8" testQuantifiersCapturesAndUtf8,
       Test.it "xpath31-backreferences" testBackreferences,
       Test.it "xpath31-replace-tokenize-analyze" testReplaceTokenizeAnalyze,
       Test.it "redos-linear-time-stress" testReDoSStress,
       Test.it "rfc9485-iregexp" testIRegexp,
       Test.it "pcrelite-anchors-word-boundaries-escapes" testPcreAnchorsWordBoundariesAndEscapes,
       Test.it "pcrelite-char-classes-escapes" testPcreCharClassesAndEscapes,
       Test.it "pcrelite-inline-flags-scoping" testPcreInlineFlagsAndScoping,
       Test.it "pcrelite-possessive-atomic-lookaround" testPcrePossessiveAtomicAndLookaround,
       Test.it "pcrelite-named-captures-findFrom" testPcreNamedCapturesAndFindFrom,
       Test.it "pcrelite-tokenizers-and-redos" testPcreTokenizersAndReDoS,
       Test.it "audit-regressions" testAuditRegressions]
end

structure RegexSuiteTestsMain = Main (struct val name = "regex/suite" val tests = RegexSuiteTests.tests end)
val () = RegexSuiteTestsMain.main ()
