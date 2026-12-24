(* Unicode regular expressions for XML Schema 1.1 Appendix G, XPath/XQuery
   Functions and Operators 3.1 section 7.6, RFC 9485 I-Regexp, and PCRE-lite.

   `Xsd1_1` patterns are implicitly anchored to the entire input string, treat
   `^` and `$` as ordinary characters outside character classes, support nested
   character-class subtraction (`[a-z-[aeiou]]`), XML name classes (`\i`, `\c`),
   Unicode general categories (`\p{L}`, `\p{Lu}`..`\p{Cn}`) and Unicode blocks
   (`\p{IsBasicLatin}`, `\p{IsGreek}`), and reject reluctant quantifiers and
   backreferences. `XPath3_1` patterns are unanchored and add `^`/`$` anchors,
   flags (`s`, `m`, `i`, `x`, `q`), reluctant quantifiers, non-capturing groups
   `(?:...)`, capturing groups `(...)` and backreferences `\1`..`\99`.
   `IRegexp` (implicitly anchored) and `IRegexpSearch` (unanchored) implement
   RFC 9485 I-Regexp for RFC 9535 JSONPath `match()` and `search()`.
   `PcreLite` adds unanchored PCRE-style matching with lookarounds, possessive
   quantifiers, atomic groups, scoped inline flags, Unicode word boundaries,
   hex/Unicode escapes, and named capture groups.

   Backreference-free, lookaround-free, atomic-free, and possessive-free patterns
   run on a linear-time Thompson/Pike NFA immune to catastrophic backtracking;
   patterns using those features run on a step-bounded memoized backtracking VM.

   Area: XML and Web *)
signature REGEX =
sig
  (* The regular expression dialect selecting syntax and anchoring rules. *)
  datatype dialect =
      Xsd1_1        (* Implicit full-string anchor; no ^/$, no reluctant, no backrefs *)
    | XPath3_1      (* Unanchored; ^/$, reluctant quantifiers, captures, backrefs \1..\99 *)
    | IRegexp       (* RFC 9485 I-Regexp, implicitly anchored (RFC 9535 `match`) *)
    | IRegexpSearch (* RFC 9485 I-Regexp, unanchored substring (RFC 9535 `search`) *)
    | PcreLite      (* Unanchored PCRE-lite: lookarounds, possessive, atomic, inline flags, \b, named groups *)

  (* Matching flags (`s`, `m`, `i`, `x`, `q`). *)
  type flags = {
    dotAll : bool,
    multiLine : bool,
    caseInsensitive : bool,
    ignoreWhitespace : bool,
    literal : bool
  }

  (* The default flags record with every flag set to `false`.

     Example: `not (#dotAll defaultFlags) andalso not (#caseInsensitive defaultFlags)` *)
  val defaultFlags : flags

  (* Raised on invalid flags, syntax errors, zero-length guards, invalid
     replacements, invalid offsets, or step-budget exhaustion.

     `code` carries W3C, RFC, or PCRE error codes (`FORX0001`, `FORX0002`,
     `FORX0003`, `FORX0004`, `XSD-REGEX`, `IREGEXP`, `PCRE-REGEX`,
     `PCRE-STEPS`, or `PCRE-OFFSET`) and `offset` is the 0-based UTF-8 byte
     offset. *)
  exception RegexError of {
    code : string,
    offset : int,
    message : string
  }

  (* A compiled regular expression. *)
  type regex

  (* A matched byte range (`start` and `length`) in a UTF-8 input string. *)
  type span = {start : int, length : int}

  (* A match result with the whole matched `span` and 1-based capturing `groups`.

     Vector index `i` holds the capture span of group `i + 1`, or `NONE` when
     that group did not participate in the match. *)
  type match_result = {
    whole : span,
    groups : span option vector
  }

  (* `compile {dialect, flags, maxSteps} pattern` compiles `pattern` under
     `dialect` and `flags`.

     `maxSteps` bounds backtracking steps for patterns that use the backtracking
     VM (default `SOME 1000000` when `NONE` is given); linear-NFA patterns
     execute in linear time without a step limit.

     Raises: `RegexError` with `FORX0001` for unsupported flags or non-positive
     `maxSteps`, `XSD-REGEX` for invalid `Xsd1_1` syntax, `IREGEXP` for invalid
     `IRegexp` or `IRegexpSearch` syntax, `FORX0002` for invalid `XPath3_1`
     syntax, or `PCRE-REGEX` for invalid `PcreLite` syntax.

     Example: `isMatch (compile {dialect = Xsd1_1, flags = defaultFlags, maxSteps = NONE} "[a-z-[aeiou]]+", "bcdfg")` *)
  val compile : {dialect : dialect, flags : flags, maxSteps : int option} -> string -> regex

  (* `groupNames re` returns the named capturing groups of `re` as `(name, index)` pairs sorted by 1-based group index.

     Example: `groupNames (compile {dialect = PcreLite, flags = defaultFlags, maxSteps = NONE} "(?<word>\\w+)-(?P<num>\\d+)") = [("word", 1), ("num", 2)]` *)
  val groupNames : regex -> (string * int) list

  (* `matchesZeroLength re` is `true` if `re` matches the empty string `""`.

     Example: `matchesZeroLength (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "a*")` *)
  val matchesZeroLength : regex -> bool

  (* `isMatch (re, input)` reports whether `re` matches `input`.

     In `Xsd1_1` and `IRegexp` the entire `input` must match; in `XPath3_1`,
     `IRegexpSearch`, and `PcreLite` any substring of `input` suffices unless
     anchored.

     Raises: `RegexError` with `FORX0002` or `PCRE-STEPS` if the backtracking VM
     exceeds its step limit.

     Example: `isMatch (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "([a-z]+)-\\1", "foo-foo")` *)
  val isMatch : regex * string -> bool

  (* `findFirst (re, input)` returns the leftmost match of `re` in `input`, or
     `NONE` when `re` does not match.

     Raises: `RegexError` with `FORX0002` or `PCRE-STEPS` if the backtracking VM
     exceeds its step limit.

     Example: `case findFirst (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "(\\d+)", "id=42!") of SOME m => #whole m = {start = 3, length = 2} | NONE => false` *)
  val findFirst : regex * string -> match_result option

  (* `findFrom (re, input, startByte)` returns the leftmost match of `re` in `input` at or after `startByte`, preserving lookbehind context before `startByte`.

     Raises: `Subscript` if `startByte < 0` or `startByte > size input`.

     Raises: `RegexError` with `PCRE-OFFSET` if `startByte` is not on a UTF-8
     code-point boundary, or with `FORX0002` or `PCRE-STEPS` if the step limit
     is exceeded.

     Example: `case findFrom (compile {dialect = PcreLite, flags = defaultFlags, maxSteps = NONE} "(?<=a)b+", "xabb", 2) of SOME m => #whole m = {start = 2, length = 2} | NONE => false` *)
  val findFrom : regex * string * int -> match_result option

  (* `findAll (re, input)` returns all non-overlapping leftmost matches of `re`
     in `input` in left-to-right order.

     Raises: `RegexError` with `FORX0002` or `PCRE-STEPS` if the backtracking VM
     exceeds its step limit.

     Example: `List.length (findAll (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "\\d+", "a1b22c333")) = 3` *)
  val findAll : regex * string -> match_result list

  (* `replace (re, input, replacement)` replaces every non-overlapping match of
     `re` in `input` per XPath F&O 3.1 `fn:replace`.

     In normal mode `$0` substitutes the whole match, `$1`..`$99` substitute
     capturing groups, and `\\` / `\$` escape literal backslashes and dollars.
     When compiled with `literal = true` (`q`), `replacement` is inserted
     verbatim.

     Raises: `RegexError` with `FORX0003` if `matchesZeroLength re` is `true`,
     `FORX0004` on invalid `$` or `\` escapes in `replacement`, or `FORX0002` /
     `PCRE-STEPS` if the backtracking VM exceeds its step limit.

     Example: `replace (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "(\\w+)=(\\d+)", "a=1 b=2", "$2:$1") = "1:a 2:b"` *)
  val replace : regex * string * string -> string

  (* `tokenize (re, input)` splits `input` at non-overlapping matches of `re`
     per XPath F&O 3.1 `fn:tokenize`.

     Returns `[]` when `input` is `""`.

     Raises: `RegexError` with `FORX0003` if `matchesZeroLength re` is `true`,
     or `FORX0002` / `PCRE-STEPS` if the backtracking VM exceeds its step limit.

     Example: `tokenize (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} ",\\s*", "a, b,c") = ["a", "b", "c"]` *)
  val tokenize : regex * string -> string list

  (* A segment emitted by `analyze`: either unmatched text or a matched
     substring with its 1-based captured groups. *)
  datatype analyze_part =
      NonMatch of string
    | Match of {text : string, groups : (int * string) list}

  (* `analyze (re, input)` partitions `input` into alternating `NonMatch` and
     `Match` parts per XPath F&O 3.1 `fn:analyze-string`.

     Returns `[]` when `input` is `""`.

     Raises: `RegexError` with `FORX0003` if `matchesZeroLength re` is `true`,
     or `FORX0002` / `PCRE-STEPS` if the backtracking VM exceeds its step limit.

     Example: `analyze (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "(\\d+)", "x12y") = [NonMatch "x", Match {text = "12", groups = [(1, "12")]}, NonMatch "y"]` *)
  val analyze : regex * string -> analyze_part list
end
