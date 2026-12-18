# signature ASCII

[Unicode](../README.md) &rsaquo; Text and terminals &rsaquo; **ASCII**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/unicode/ascii\_sig.sml](../../../../lib/unicode/ascii_sig.sml) |

## Synopsis

```sml
signature ASCII
structure Ascii :> ASCII
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ascii`](../str/Ascii.md) |  | [lib/unicode/ascii.sml](../../../../lib/unicode/ascii.sml) |

Locale-independent US-ASCII character classification, case folding, and trimming.

## Interface

<pre>
signature ASCII =
sig
  val <a href="#val-isspace">isSpace</a> : char -&gt; bool
  val <a href="#val-isdigit">isDigit</a> : char -&gt; bool
  val <a href="#val-ishexdigit">isHexDigit</a> : char -&gt; bool
  val <a href="#val-hexval">hexVal</a> : char -&gt; int option
  val <a href="#val-isalpha">isAlpha</a> : char -&gt; bool
  val <a href="#val-isalphanum">isAlphaNum</a> : char -&gt; bool
  val <a href="#val-tolowerchar">toLowerChar</a> : char -&gt; char
  val <a href="#val-toupperchar">toUpperChar</a> : char -&gt; char
  val <a href="#val-tolower">toLower</a> : string -&gt; string
  val <a href="#val-toupper">toUpper</a> : string -&gt; string
  val <a href="#val-eqignorecase">eqIgnoreCase</a> : string * string -&gt; bool
  val <a href="#val-trimwith">trimWith</a> : (char -&gt; bool) -&gt; string -&gt; string
  val <a href="#val-trimleftwith">trimLeftWith</a> : (char -&gt; bool) -&gt; string -&gt; string
  val <a href="#val-trimrightwith">trimRightWith</a> : (char -&gt; bool) -&gt; string -&gt; string
  val <a href="#val-trim">trim</a> : string -&gt; string
  val <a href="#val-trimleft">trimLeft</a> : string -&gt; string
  val <a href="#val-trimright">trimRight</a> : string -&gt; string
  val <a href="#val-startswith">startsWith</a> : {<a href="#fld-startswith.prefix">prefix</a> : string, <a href="#fld-startswith.text">text</a> : string} -&gt; bool
  val <a href="#val-endswith">endsWith</a> : {<a href="#fld-endswith.suffix">suffix</a> : string, <a href="#fld-endswith.text">text</a> : string} -&gt; bool
end
</pre>

### <a name="val-isspace"></a>`isSpace`

```sml
val isSpace : char -> bool
```

`isSpace c` is `true` for ASCII space, tab, LF, FF, or CR (`" \t\n\012\r"`).

### <a name="val-isdigit"></a>`isDigit`

```sml
val isDigit : char -> bool
```

`isDigit c` is `true` for ASCII decimal digits `#"0"..#"9"`.

### <a name="val-ishexdigit"></a>`isHexDigit`

```sml
val isHexDigit : char -> bool
```

`isHexDigit c` is `true` for ASCII hex digits `0-9`, `a-f`, `A-F`.

### <a name="val-hexval"></a>`hexVal`

```sml
val hexVal : char -> int option
```

`hexVal c` returns `SOME n` (`0..15`) for an ASCII hex digit, or `NONE`.

### <a name="val-isalpha"></a>`isAlpha`

```sml
val isAlpha : char -> bool
```

`isAlpha c` is `true` for ASCII letters `A-Z` or `a-z`.

### <a name="val-isalphanum"></a>`isAlphaNum`

```sml
val isAlphaNum : char -> bool
```

`isAlphaNum c` is `true` for ASCII letters or digits.

### <a name="val-tolowerchar"></a>`toLowerChar`

```sml
val toLowerChar : char -> char
```

`toLowerChar c` maps `#"A"..#"Z"` to `#"a"..#"z"`, leaving all other bytes unchanged.

### <a name="val-toupperchar"></a>`toUpperChar`

```sml
val toUpperChar : char -> char
```

`toUpperChar c` maps `#"a"..#"z"` to `#"A"..#"Z"`, leaving all other bytes unchanged.

### <a name="val-tolower"></a>`toLower`

```sml
val toLower : string -> string
```

`toLower s` lower-cases ASCII letters in `s`, preserving non-ASCII UTF-8 bytes untouched.

**Example** `Ascii.toLower "HTTP/1.1" = "http/1.1"`

### <a name="val-toupper"></a>`toUpper`

```sml
val toUpper : string -> string
```

`toUpper s` upper-cases ASCII letters in `s`, preserving non-ASCII UTF-8 bytes untouched.

### <a name="val-eqignorecase"></a>`eqIgnoreCase`

```sml
val eqIgnoreCase : string * string -> bool
```

`eqIgnoreCase (a, b)` compares `a` and `b` case-insensitively on ASCII letters.

**Example** `Ascii.eqIgnoreCase ("Utf-8", "UTF-8")`

### <a name="val-trimwith"></a>`trimWith`

```sml
val trimWith : (char -> bool) -> string -> string
```

`trimWith p s` strips leading and trailing characters satisfying `p` from `s`.

### <a name="val-trimleftwith"></a>`trimLeftWith`

```sml
val trimLeftWith : (char -> bool) -> string -> string
```

`trimLeftWith p s` strips leading characters satisfying `p` from `s`.

### <a name="val-trimrightwith"></a>`trimRightWith`

```sml
val trimRightWith : (char -> bool) -> string -> string
```

`trimRightWith p s` strips trailing characters satisfying `p` from `s`.

### <a name="val-trim"></a>`trim`

```sml
val trim : string -> string
```

`trim s` strips leading and trailing ASCII whitespace ([`isSpace`](#val-isspace)) from `s`.

**Example** `Ascii.trim "  hi \r\n" = "hi"`

### <a name="val-trimleft"></a>`trimLeft`

```sml
val trimLeft : string -> string
```

`trimLeft s` strips leading ASCII whitespace from `s`.

### <a name="val-trimright"></a>`trimRight`

```sml
val trimRight : string -> string
```

`trimRight s` strips trailing ASCII whitespace from `s`.

### <a name="val-startswith"></a>`startsWith`

```sml
val startsWith : {prefix : string, text : string} -> bool
```

`startsWith {prefix, text}` is `true` iff `text` starts with `prefix`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-startswith.prefix"></a>`prefix` | `string` |  |
| <a name="fld-startswith.text"></a>`text` | `string` |  |

### <a name="val-endswith"></a>`endsWith`

```sml
val endsWith : {suffix : string, text : string} -> bool
```

`endsWith {suffix, text}` is `true` iff `text` ends with `suffix`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-endswith.suffix"></a>`suffix` | `string` |  |
| <a name="fld-endswith.text"></a>`text` | `string` |  |

---

<sub>Generated by runedoc from lib/unicode/ascii\_sig.sml; do not edit.</sub>
