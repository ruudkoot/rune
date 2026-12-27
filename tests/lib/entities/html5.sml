(* libraries: test/unit *)
(* HTML5 named character references: tests for WHATWG HTML Living Standard §13.5
   legacy semicolon-less references, longest-prefix matching, and attribute
   boundary rules. *)
structure Html5EntitiesSuite =
struct
  val check = Expect.that

  fun legacyEntriesTest () =
    let
      val entries = Entities.htmlLegacyEntries
      val n = Vector.length entries
      fun checkSorted i =
        if i >= n - 1 then ()
        else
          let
            val (n1, _) = Vector.sub (entries, i)
            val (n2, _) = Vector.sub (entries, i + 1)
          in
            check ("sorted " ^ n1 ^ " < " ^ n2, String.compare (n1, n2) = LESS);
            checkSorted (i + 1)
          end
      fun checkLookup i =
        if i >= n then ()
        else
          let
            val (name, value) = Vector.sub (entries, i)
          in
            check ("legacy lookup " ^ name, Entities.lookupHtmlLegacy name = SOME value);
            checkLookup (i + 1)
          end
    in
      check ("legacy count is exactly 106", n = 106);
      checkSorted 0;
      checkLookup 0
    end

  fun legacyLookupRules () =
    (check ("copy legacy", Entities.lookupHtmlLegacy "copy" = SOME "\194\169");
     check ("COPY legacy", Entities.lookupHtmlLegacy "COPY" = SOME "\194\169");
     check ("amp legacy", Entities.lookupHtmlLegacy "amp" = SOME "&");
     check ("AMP legacy", Entities.lookupHtmlLegacy "AMP" = SOME "&");
     check ("lt legacy", Entities.lookupHtmlLegacy "lt" = SOME "<");
     check ("gt legacy", Entities.lookupHtmlLegacy "gt" = SOME ">");
     check ("quot legacy", Entities.lookupHtmlLegacy "quot" = SOME "\"");
     check ("not legacy", Entities.lookupHtmlLegacy "not" = SOME "\194\172");
     check ("deg legacy", Entities.lookupHtmlLegacy "deg" = SOME "\194\176");
     check ("frac12 legacy", Entities.lookupHtmlLegacy "frac12" = SOME "\194\189");
     check ("frac34 legacy", Entities.lookupHtmlLegacy "frac34" = SOME "\194\190");
     check ("plusmn legacy", Entities.lookupHtmlLegacy "plusmn" = SOME "\194\177");
     check ("times legacy", Entities.lookupHtmlLegacy "times" = SOME "\195\151");
     check ("divide legacy", Entities.lookupHtmlLegacy "divide" = SOME "\195\183");
     check ("notin requires semicolon", Entities.lookupHtmlLegacy "notin" = NONE);
     check ("CenterDot requires semicolon", Entities.lookupHtmlLegacy "CenterDot" = NONE);
     check ("DifferentialD requires semicolon", Entities.lookupHtmlLegacy "DifferentialD" = NONE);
     check ("NOT is not legacy", Entities.lookupHtmlLegacy "NOT" = NONE);
     check ("trailing semi in lookup is NONE", Entities.lookupHtmlLegacy "copy;" = NONE);
     check ("unknown name is NONE", Entities.lookupHtmlLegacy "doesNotExist" = NONE);
     check ("empty name is NONE", Entities.lookupHtmlLegacy "" = NONE))

  fun matchPrefixTerminated () =
    let
      val m1 = Entities.matchHtmlPrefix ("amp;rest", 0)
      val m2 = Entities.matchHtmlPrefix ("copy;and_more", 0)
      val m3 = Entities.matchHtmlPrefix ("notin;xyz", 0)
      val m4 = Entities.matchHtmlPrefix ("CenterDot;foo", 0)
      val m5 = Entities.matchHtmlPrefix ("CounterClockwiseContourIntegral;tail", 0)
    in
      check ("amp; match",
             case m1 of
               SOME m => #name m = "amp" andalso #value m = "&"
                         andalso #consumed m = 4 andalso #terminated m
             | NONE => false);
      check ("copy; match",
             case m2 of
               SOME m => #name m = "copy" andalso #value m = "\194\169"
                         andalso #consumed m = 5 andalso #terminated m
             | NONE => false);
      check ("notin; match",
             case m3 of
               SOME m => #name m = "notin" andalso #value m = "\226\136\137"
                         andalso #consumed m = 6 andalso #terminated m
             | NONE => false);
      check ("CenterDot; match",
             case m4 of
               SOME m => #name m = "CenterDot" andalso #value m = "\194\183"
                         andalso #consumed m = 10 andalso #terminated m
             | NONE => false);
      check ("32-char entity match",
             case m5 of
               SOME m => #name m = "CounterClockwiseContourIntegral"
                         andalso #consumed m = 32 andalso #terminated m
             | NONE => false)
    end

  fun matchPrefixLegacy () =
    let
      val m1 = Entities.matchHtmlPrefix ("copy 2026", 0)
      val m2 = Entities.matchHtmlPrefix ("copy", 0)
      val m3 = Entities.matchHtmlPrefix ("notit;rest", 0)
      val m4 = Entities.matchHtmlPrefix ("notinrest", 0)
      val m5 = Entities.matchHtmlPrefix ("degC", 0)
      val m6 = Entities.matchHtmlPrefix ("AMP and more", 0)
    in
      check ("copy legacy match",
             case m1 of
               SOME m => #name m = "copy" andalso #value m = "\194\169"
                         andalso #consumed m = 4 andalso not (#terminated m)
             | NONE => false);
      check ("copy exact end match",
             case m2 of
               SOME m => #name m = "copy" andalso #value m = "\194\169"
                         andalso #consumed m = 4 andalso not (#terminated m)
             | NONE => false);
      check ("notit; longest prefix is not",
             case m3 of
               SOME m => #name m = "not" andalso #value m = "\194\172"
                         andalso #consumed m = 3 andalso not (#terminated m)
             | NONE => false);
      check ("notinrest longest prefix is not",
             case m4 of
               SOME m => #name m = "not" andalso #value m = "\194\172"
                         andalso #consumed m = 3 andalso not (#terminated m)
             | NONE => false);
      check ("degC prefix is deg",
             case m5 of
               SOME m => #name m = "deg" andalso #value m = "\194\176"
                         andalso #consumed m = 3 andalso not (#terminated m)
             | NONE => false);
      check ("AMP prefix is AMP",
             case m6 of
               SOME m => #name m = "AMP" andalso #value m = "&"
                         andalso #consumed m = 3 andalso not (#terminated m)
             | NONE => false)
    end

  fun longestMatchPreference () =
    let
      val m1 = Entities.matchHtmlPrefix ("not;rest", 0)
      val m2 = Entities.matchHtmlPrefix ("notin;rest", 0)
      val m3 = Entities.matchHtmlPrefix ("copy;rest", 0)
      val m4 = Entities.matchHtmlPrefix ("amp;rest", 0)
    in
      check ("not; preferred over not",
             case m1 of
               SOME m => #name m = "not" andalso #consumed m = 4 andalso #terminated m
             | NONE => false);
      check ("notin; preferred over not",
             case m2 of
               SOME m => #name m = "notin" andalso #consumed m = 6 andalso #terminated m
             | NONE => false);
      check ("copy; preferred over copy",
             case m3 of
               SOME m => #name m = "copy" andalso #consumed m = 5 andalso #terminated m
             | NONE => false);
      check ("amp; preferred over amp",
             case m4 of
               SOME m => #name m = "amp" andalso #consumed m = 4 andalso #terminated m
             | NONE => false)
    end

  fun boundaryAndOffsetConditions () =
    let
      val s = "foo&copy;bar&notit=1"
      val m1 = Entities.matchHtmlPrefix (s, 4)
      val m2 = Entities.matchHtmlPrefix (s, 13)
      val mEmpty = Entities.matchHtmlPrefix ("", 0)
      val mNeg = Entities.matchHtmlPrefix (s, ~1)
      val mPast = Entities.matchHtmlPrefix (s, String.size s)
      val mSemiOnly = Entities.matchHtmlPrefix (";rest", 0)
      val mUnknown = Entities.matchHtmlPrefix ("foo;rest", 0)
      val mNoSemiNonLegacy = Entities.matchHtmlPrefix ("CenterDot rest", 0)
    in
      check ("offset into copy;",
             case m1 of
               SOME m => #name m = "copy" andalso #consumed m = 5 andalso #terminated m
             | NONE => false);
      check ("offset into notit",
             case m2 of
               SOME m => #name m = "not" andalso #consumed m = 3 andalso not (#terminated m)
             | NONE => false);
      check ("empty string", mEmpty = NONE);
      check ("negative offset", mNeg = NONE);
      check ("past end offset", mPast = NONE);
      check ("leading semi only", mSemiOnly = NONE);
      check ("unknown entity", mUnknown = NONE);
      check ("non-legacy entity without semi", mNoSemiNonLegacy = NONE)
    end

  fun attributeBoundaryRules () =
    let
      fun isValidInAttribute (s, offset, match : Entities.html_match) =
        if #terminated match then true
        else
          let
            val nextIdx = offset + #consumed match
          in
            if nextIdx >= String.size s then true
            else
              let
                val c = String.sub (s, nextIdx)
                val isAlnum =
                  (c >= #"0" andalso c <= #"9")
                  orelse (c >= #"a" andalso c <= #"z")
                  orelse (c >= #"A" andalso c <= #"Z")
              in
                not (c = #"=" orelse isAlnum)
              end
          end

      val sAttr1 = "copy=1"
      val mAttr1 = Entities.matchHtmlPrefix (sAttr1, 0)
      val sAttr2 = "notit=1"
      val mAttr2 = Entities.matchHtmlPrefix (sAttr2, 0)
      val sAttr3 = "copy;=1"
      val mAttr3 = Entities.matchHtmlPrefix (sAttr3, 0)
      val sAttr4 = "copy&foo"
      val mAttr4 = Entities.matchHtmlPrefix (sAttr4, 0)
      val sAttr5 = "copy\""
      val mAttr5 = Entities.matchHtmlPrefix (sAttr5, 0)
      val sAttr6 = "copy"
      val mAttr6 = Entities.matchHtmlPrefix (sAttr6, 0)
      val sAttr7 = "not;1"
      val mAttr7 = Entities.matchHtmlPrefix (sAttr7, 0)
    in
      check ("copy followed by '=' rejected in attribute",
             case mAttr1 of
               SOME m => not (#terminated m) andalso not (isValidInAttribute (sAttr1, 0, m))
             | NONE => false);
      check ("not followed by 'i' rejected in attribute",
             case mAttr2 of
               SOME m => not (#terminated m) andalso not (isValidInAttribute (sAttr2, 0, m))
             | NONE => false);
      check ("copy; followed by '=' valid in attribute (terminated)",
             case mAttr3 of
               SOME m => #terminated m andalso isValidInAttribute (sAttr3, 0, m)
             | NONE => false);
      check ("copy followed by '&' valid in attribute",
             case mAttr4 of
               SOME m => not (#terminated m) andalso isValidInAttribute (sAttr4, 0, m)
             | NONE => false);
      check ("copy followed by '\"' valid in attribute",
             case mAttr5 of
               SOME m => not (#terminated m) andalso isValidInAttribute (sAttr5, 0, m)
             | NONE => false);
      check ("copy at end of attribute valid",
             case mAttr6 of
               SOME m => not (#terminated m) andalso isValidInAttribute (sAttr6, 0, m)
             | NONE => false);
      check ("not; followed by '1' valid in attribute (terminated)",
             case mAttr7 of
               SOME m => #terminated m andalso isValidInAttribute (sAttr7, 0, m)
             | NONE => false)
    end

  fun boundedScanAndAllEntries () =
    let
      val entries = Entities.entries
      val n = Vector.length entries
      fun checkAll i =
        if i >= n then true
        else
          let
            val (name, expected) = Vector.sub (entries, i)
            val s = "pre" ^ name ^ ";post"
          in
            case Entities.matchHtmlPrefix (s, 3) of
              SOME m =>
                #name m = name
                andalso #value m = expected
                andalso #consumed m = String.size name + 1
                andalso #terminated m
                andalso checkAll (i + 1)
            | NONE => false
          end
      val longUnknown = CharVector.tabulate (100000, fn _ => #"a") ^ ";"
      val longCopy = "copy" ^ CharVector.tabulate (100000, fn _ => #"x") ^ ";"
      val exact31 = "CounterClockwiseContourIntegral;"
      val over31 = "CounterClockwiseContourIntegralx;"
      val legacyOver31 = "copy" ^ CharVector.tabulate (28, fn _ => #"x") ^ ";"
    in
      check ("all 2125 terminated entries match at nonzero offset", checkAll 0);
      check ("100k unknown alnum run returns NONE",
             Entities.matchHtmlPrefix (longUnknown, 0) = NONE);
      check ("100k alnum run with legacy prefix matches copy",
             case Entities.matchHtmlPrefix (longCopy, 0) of
               SOME m => #name m = "copy" andalso #value m = "\194\169"
                         andalso #consumed m = 4 andalso not (#terminated m)
             | NONE => false);
      check ("exact 31-char entity matches",
             case Entities.matchHtmlPrefix (exact31, 0) of
               SOME m => #name m = "CounterClockwiseContourIntegral"
                         andalso #value m = "\226\136\179"
                         andalso #consumed m = 32 andalso #terminated m
             | NONE => false);
      check ("32-char alnum terminated returns NONE",
             Entities.matchHtmlPrefix (over31, 0) = NONE);
      check ("32-char alnum with copy prefix matches legacy copy",
             case Entities.matchHtmlPrefix (legacyOver31, 0) of
               SOME m => #name m = "copy" andalso #consumed m = 4 andalso not (#terminated m)
             | NONE => false);
      check ("digit-leading and 1-char inputs return NONE",
             Entities.matchHtmlPrefix ("123;", 0) = NONE
             andalso Entities.matchHtmlPrefix ("0copy", 0) = NONE
             andalso Entities.matchHtmlPrefix ("a;", 0) = NONE
             andalso Entities.matchHtmlPrefix ("a", 0) = NONE
             andalso Entities.matchHtmlPrefix ("xxa", 2) = NONE
             andalso Entities.matchHtmlPrefix ("xx;", 2) = NONE);
      check ("shortest 2-char entities",
             (case Entities.matchHtmlPrefix ("DD;", 0) of
                SOME m => #name m = "DD" andalso #value m = "\226\133\133"
                          andalso #consumed m = 3 andalso #terminated m
              | NONE => false)
             andalso Entities.matchHtmlPrefix ("DD", 0) = NONE
             andalso (case Entities.matchHtmlPrefix ("xxlt", 2) of
                        SOME m => #name m = "lt" andalso #value m = "<"
                                  andalso #consumed m = 2 andalso not (#terminated m)
                      | NONE => false))
    end

  val tests =
    Test.describe "entities/html5"
      [Test.it "legacy-entries" legacyEntriesTest,
       Test.it "legacy-lookup-rules" legacyLookupRules,
       Test.it "match-prefix-terminated" matchPrefixTerminated,
       Test.it "match-prefix-legacy" matchPrefixLegacy,
       Test.it "longest-match-preference" longestMatchPreference,
       Test.it "boundary-and-offset-conditions" boundaryAndOffsetConditions,
       Test.it "attribute-boundary-rules" attributeBoundaryRules,
       Test.it "bounded-scan-and-all-entries" boundedScanAndAllEntries]
end

structure Html5EntitiesMain = Main (struct val name = "entities/html5" val tests = Html5EntitiesSuite.tests end)
val () = Html5EntitiesMain.main ()
