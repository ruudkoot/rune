# signature REGEX

[Regular expressions](../README.md) &rsaquo; XML and Web &rsaquo; **REGEX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/regex/regex\_sig.sml](../../../../lib/regex/regex_sig.sml) |

## Synopsis

```sml
signature REGEX
structure Regex :> REGEX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Regex`](../str/Regex.md) |  | [lib/regex/regex.sml](../../../../lib/regex/regex.sml) |

Unicode regular expressions for XML Schema 1.1 Appendix G, XPath/XQuery
Functions and Operators 3.1 section 7.6, RFC 9485 I-Regexp, and PCRE-lite.

[`Xsd1_1`](#con-xsd1_1) patterns are implicitly anchored to the entire input string, treat
[`^`](../../basis/sig/STRING.md#val-op-caret) and `$` as ordinary characters outside character classes, support nested
character-class subtraction (`[a-z-[aeiou]]`), XML name classes (`\i`, `\c`),
Unicode general categories (`\p{L}`, `\p{Lu}`..`\p{Cn}`) and Unicode blocks
(`\p{IsBasicLatin}`, `\p{IsGreek}`), and reject reluctant quantifiers and
backreferences. [`XPath3_1`](#con-xpath3_1) patterns are unanchored and add [`^`](../../basis/sig/STRING.md#val-op-caret)/`$` anchors,
flags (`s`, `m`, `i`, `x`, `q`), reluctant quantifiers, non-capturing groups
`(?:...)`, capturing groups `(...)` and backreferences `\1`..`\99`.
[`IRegexp`](#con-iregexp) (implicitly anchored) and [`IRegexpSearch`](#con-iregexpsearch) (unanchored) implement
RFC 9485 I-Regexp for RFC 9535 JSONPath `match()` and `search()`.
[`PcreLite`](#con-pcrelite) adds unanchored PCRE-style matching with lookarounds, possessive
quantifiers, atomic groups, scoped inline flags, Unicode word boundaries,
hex/Unicode escapes, and named capture groups.

Backreference-free, lookaround-free, atomic-free, and possessive-free patterns
run on a linear-time Thompson/Pike NFA immune to catastrophic backtracking;
patterns using those features run on a step-bounded memoized backtracking VM.

## Interface

<pre>
signature REGEX =
sig
  datatype <a href="#type-dialect">dialect</a> =
      <a href="#con-xsd1_1">Xsd1_1</a>
    | <a href="#con-xpath3_1">XPath3_1</a>
    | <a href="#con-iregexp">IRegexp</a>
    | <a href="#con-iregexpsearch">IRegexpSearch</a>
    | <a href="#con-pcrelite">PcreLite</a>
  type <a href="#type-flags">flags</a> = {
    <a href="#fld-flags.dotall">dotAll</a> : bool,
    <a href="#fld-flags.multiline">multiLine</a> : bool,
    <a href="#fld-flags.caseinsensitive">caseInsensitive</a> : bool,
    <a href="#fld-flags.ignorewhitespace">ignoreWhitespace</a> : bool,
    <a href="#fld-flags.literal">literal</a> : bool
  }
  val <a href="#val-defaultflags">defaultFlags</a> : flags
  exception <a href="#exn-regexerror">RegexError</a> of {
    <a href="#fld-regexerror.code">code</a> : string,
    <a href="#fld-regexerror.offset">offset</a> : int,
    <a href="#fld-regexerror.message">message</a> : string
  }
  type <a href="#type-regex">regex</a>
  type <a href="#type-span">span</a> = {<a href="#fld-span.start">start</a> : int, <a href="#fld-span.length">length</a> : int}
  type <a href="#type-match_result">match_result</a> = {
    <a href="#fld-match_result.whole">whole</a> : span,
    <a href="#fld-match_result.groups">groups</a> : span option vector
  }
  val <a href="#val-compile">compile</a> : {<a href="#fld-compile.dialect">dialect</a> : dialect, <a href="#fld-compile.flags">flags</a> : flags, <a href="#fld-compile.maxsteps">maxSteps</a> : int option} -&gt; string -&gt; regex
  val <a href="#val-groupnames">groupNames</a> : regex -&gt; (string * int) list
  val <a href="#val-matcheszerolength">matchesZeroLength</a> : regex -&gt; bool
  val <a href="#val-ismatch">isMatch</a> : regex * string -&gt; bool
  val <a href="#val-findfirst">findFirst</a> : regex * string -&gt; match_result option
  val <a href="#val-findfrom">findFrom</a> : regex * string * int -&gt; match_result option
  val <a href="#val-findall">findAll</a> : regex * string -&gt; match_result list
  val <a href="#val-replace">replace</a> : regex * string * string -&gt; string
  val <a href="#val-tokenize">tokenize</a> : regex * string -&gt; string list
  datatype <a href="#type-analyze_part">analyze_part</a> =
      <a href="#con-nonmatch">NonMatch</a> of string
    | <a href="#con-match">Match</a> of {<a href="#fld-match.text">text</a> : string, <a href="#fld-match.groups">groups</a> : (int * string) list}
  val <a href="#val-analyze">analyze</a> : regex * string -&gt; analyze_part list
end
</pre>

### <a name="type-dialect"></a>`dialect`

```sml
datatype dialect =
    Xsd1_1
  | XPath3_1
  | IRegexp
  | IRegexpSearch
  | PcreLite
```

The regular expression dialect selecting syntax and anchoring rules.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-xsd1_1"></a>`Xsd1_1` |  | Implicit full-string anchor; no ^/\$, no reluctant, no backrefs |
| <a name="con-xpath3_1"></a>`XPath3_1` |  | Unanchored; ^/\$, reluctant quantifiers, captures, backrefs \\1..\\99 |
| <a name="con-iregexp"></a>`IRegexp` |  | RFC 9485 I-Regexp, implicitly anchored (RFC 9535 `match`) |
| <a name="con-iregexpsearch"></a>`IRegexpSearch` |  | RFC 9485 I-Regexp, unanchored substring (RFC 9535 `search`) |
| <a name="con-pcrelite"></a>`PcreLite` |  | Unanchored PCRE-lite: lookarounds, possessive, atomic, inline flags, \\b, named groups |

### <a name="type-flags"></a>`flags`

```sml
type flags = {
  dotAll : bool,
  multiLine : bool,
  caseInsensitive : bool,
  ignoreWhitespace : bool,
  literal : bool
}
```

Matching flags (`s`, `m`, `i`, `x`, `q`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flags.dotall"></a>`dotAll` | `bool` |  |
| <a name="fld-flags.multiline"></a>`multiLine` | `bool` |  |
| <a name="fld-flags.caseinsensitive"></a>`caseInsensitive` | `bool` |  |
| <a name="fld-flags.ignorewhitespace"></a>`ignoreWhitespace` | `bool` |  |
| <a name="fld-flags.literal"></a>`literal` | `bool` |  |

### <a name="val-defaultflags"></a>`defaultFlags`

```sml
val defaultFlags : flags
```

The default flags record with every flag set to `false`.

**Example** `not (#dotAll defaultFlags) andalso not (#caseInsensitive defaultFlags)`

### <a name="exn-regexerror"></a>`RegexError`

```sml
exception RegexError of {
  code : string,
  offset : int,
  message : string
}
```

Raised on invalid flags, syntax errors, zero-length guards, invalid
replacements, invalid offsets, or step-budget exhaustion.

`code` carries W3C, RFC, or PCRE error codes (`FORX0001`, `FORX0002`,
`FORX0003`, `FORX0004`, `XSD-REGEX`, `IREGEXP`, `PCRE-REGEX`,
`PCRE-STEPS`, or `PCRE-OFFSET`) and `offset` is the 0-based UTF-8 byte
offset.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-regexerror.code"></a>`code` | `string` |  |
| <a name="fld-regexerror.offset"></a>`offset` | `int` |  |
| <a name="fld-regexerror.message"></a>`message` | `string` |  |

### <a name="type-regex"></a>`regex`

```sml
type regex
```

A compiled regular expression.

### <a name="type-span"></a>`span`

```sml
type span = {start : int, length : int}
```

A matched byte range (`start` and [`length`](../../basis/sig/LIST.md#val-length)) in a UTF-8 input string.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.start"></a>`start` | `int` |  |
| <a name="fld-span.length"></a>`length` | `int` |  |

### <a name="type-match_result"></a>`match_result`

```sml
type match_result = {
  whole : span,
  groups : span option vector
}
```

A match result with the whole matched [`span`](#type-span) and 1-based capturing `groups`.

Vector index `i` holds the capture span of group `i + 1`, or `NONE` when
that group did not participate in the match.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-match_result.whole"></a>`whole` | `span` |  |
| <a name="fld-match_result.groups"></a>`groups` | `span option vector` |  |

### <a name="val-compile"></a>`compile`

```sml
val compile : {dialect : dialect, flags : flags, maxSteps : int option} -> string -> regex
```

`compile {dialect, flags, maxSteps} pattern` compiles `pattern` under
`dialect` and `flags`.

`maxSteps` bounds backtracking steps for patterns that use the backtracking
VM (default `SOME 1000000` when `NONE` is given); linear-NFA patterns
execute in linear time without a step limit.

**Raises** [`RegexError`](#exn-regexerror) with `FORX0001` for unsupported flags or non-positive
`maxSteps`, `XSD-REGEX` for invalid [`Xsd1_1`](#con-xsd1_1) syntax, `IREGEXP` for invalid
[`IRegexp`](#con-iregexp) or [`IRegexpSearch`](#con-iregexpsearch) syntax, `FORX0002` for invalid [`XPath3_1`](#con-xpath3_1)
syntax, or `PCRE-REGEX` for invalid [`PcreLite`](#con-pcrelite) syntax.

**Example** `isMatch (compile {dialect = Xsd1_1, flags = defaultFlags, maxSteps = NONE} "[a-z-[aeiou]]+", "bcdfg")`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compile.dialect"></a>`dialect` | `dialect` |  |
| <a name="fld-compile.flags"></a>`flags` | `flags` |  |
| <a name="fld-compile.maxsteps"></a>`maxSteps` | `int option` |  |

### <a name="val-groupnames"></a>`groupNames`

```sml
val groupNames : regex -> (string * int) list
```

`groupNames re` returns the named capturing groups of `re` as `(name, index)` pairs sorted by 1-based group index.

**Example** `groupNames (compile {dialect = PcreLite, flags = defaultFlags, maxSteps = NONE} "(?<word>\\w+)-(?P<num>\\d+)") = [("word", 1), ("num", 2)]`

### <a name="val-matcheszerolength"></a>`matchesZeroLength`

```sml
val matchesZeroLength : regex -> bool
```

`matchesZeroLength re` is `true` if `re` matches the empty string `""`.

**Example** `matchesZeroLength (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "a*")`

### <a name="val-ismatch"></a>`isMatch`

```sml
val isMatch : regex * string -> bool
```

`isMatch (re, input)` reports whether `re` matches `input`.

In [`Xsd1_1`](#con-xsd1_1) and [`IRegexp`](#con-iregexp) the entire `input` must match; in [`XPath3_1`](#con-xpath3_1),
[`IRegexpSearch`](#con-iregexpsearch), and [`PcreLite`](#con-pcrelite) any substring of `input` suffices unless
anchored.

**Raises** [`RegexError`](#exn-regexerror) with `FORX0002` or `PCRE-STEPS` if the backtracking VM
exceeds its step limit.

**Example** `isMatch (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "([a-z]+)-\\1", "foo-foo")`

### <a name="val-findfirst"></a>`findFirst`

```sml
val findFirst : regex * string -> match_result option
```

`findFirst (re, input)` returns the leftmost match of `re` in `input`, or
`NONE` when `re` does not match.

**Raises** [`RegexError`](#exn-regexerror) with `FORX0002` or `PCRE-STEPS` if the backtracking VM
exceeds its step limit.

**Example** `case findFirst (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "(\\d+)", "id=42!") of SOME m => #whole m = {start = 3, length = 2} | NONE => false`

### <a name="val-findfrom"></a>`findFrom`

```sml
val findFrom : regex * string * int -> match_result option
```

`findFrom (re, input, startByte)` returns the leftmost match of `re` in `input` at or after `startByte`, preserving lookbehind context before `startByte`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `startByte < 0` or `startByte > size input`.

**Raises** [`RegexError`](#exn-regexerror) with `PCRE-OFFSET` if `startByte` is not on a UTF-8
code-point boundary, or with `FORX0002` or `PCRE-STEPS` if the step limit
is exceeded.

**Example** `case findFrom (compile {dialect = PcreLite, flags = defaultFlags, maxSteps = NONE} "(?<=a)b+", "xabb", 2) of SOME m => #whole m = {start = 2, length = 2} | NONE => false`

### <a name="val-findall"></a>`findAll`

```sml
val findAll : regex * string -> match_result list
```

`findAll (re, input)` returns all non-overlapping leftmost matches of `re`
in `input` in left-to-right order.

**Raises** [`RegexError`](#exn-regexerror) with `FORX0002` or `PCRE-STEPS` if the backtracking VM
exceeds its step limit.

**Example** `List.length (findAll (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "\\d+", "a1b22c333")) = 3`

### <a name="val-replace"></a>`replace`

```sml
val replace : regex * string * string -> string
```

`replace (re, input, replacement)` replaces every non-overlapping match of
`re` in `input` per XPath F&amp;O 3.1 `fn:replace`.

In normal mode `$0` substitutes the whole match, `$1`..`$99` substitute
capturing groups, and `\\` / `\$` escape literal backslashes and dollars.
When compiled with `literal = true` (`q`), `replacement` is inserted
verbatim.

**Raises** [`RegexError`](#exn-regexerror) with `FORX0003` if `matchesZeroLength re` is `true`,
`FORX0004` on invalid `$` or `\` escapes in `replacement`, or `FORX0002` /
`PCRE-STEPS` if the backtracking VM exceeds its step limit.

**Example** `replace (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "(\\w+)=(\\d+)", "a=1 b=2", "$2:$1") = "1:a 2:b"`

### <a name="val-tokenize"></a>`tokenize`

```sml
val tokenize : regex * string -> string list
```

`tokenize (re, input)` splits `input` at non-overlapping matches of `re`
per XPath F&amp;O 3.1 `fn:tokenize`.

Returns `[]` when `input` is `""`.

**Raises** [`RegexError`](#exn-regexerror) with `FORX0003` if `matchesZeroLength re` is `true`,
or `FORX0002` / `PCRE-STEPS` if the backtracking VM exceeds its step limit.

**Example** `tokenize (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} ",\\s*", "a, b,c") = ["a", "b", "c"]`

### <a name="type-analyze_part"></a>`analyze_part`

```sml
datatype analyze_part =
    NonMatch of string
  | Match of {text : string, groups : (int * string) list}
```

A segment emitted by [`analyze`](#val-analyze): either unmatched text or a matched
substring with its 1-based captured groups.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nonmatch"></a>`NonMatch` | `string` |  |
| <a name="con-match"></a>`Match` | `{text : string, groups : (int * string) list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-match.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-match.groups"></a>`groups` | `(int * string) list` |  |

### <a name="val-analyze"></a>`analyze`

```sml
val analyze : regex * string -> analyze_part list
```

`analyze (re, input)` partitions `input` into alternating [`NonMatch`](#con-nonmatch) and
[`Match`](#con-match) parts per XPath F&amp;O 3.1 `fn:analyze-string`.

Returns `[]` when `input` is `""`.

**Raises** [`RegexError`](#exn-regexerror) with `FORX0003` if `matchesZeroLength re` is `true`,
or `FORX0002` / `PCRE-STEPS` if the backtracking VM exceeds its step limit.

**Example** `analyze (compile {dialect = XPath3_1, flags = defaultFlags, maxSteps = NONE} "(\\d+)", "x12y") = [NonMatch "x", Match {text = "12", groups = [(1, "12")]}, NonMatch "y"]`

---

<sub>Generated by runedoc from lib/regex/regex\_sig.sml; do not edit.</sub>
