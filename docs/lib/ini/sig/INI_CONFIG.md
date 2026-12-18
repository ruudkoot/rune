# signature INI_CONFIG

[INI](../README.md) &rsaquo; Data formats &rsaquo; **INI_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 73 of 73 entries documented |
| Tests | not listed |
| Source | [lib/ini/ini\_config\_sig.sml](../../../../lib/ini/ini_config_sig.sml) |

## Synopsis

```sml
signature INI_CONFIG
structure IniConfig :> INI_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IniConfig`](../str/IniConfig.md) |  | [lib/ini/ini\_config.sml](../../../../lib/ini/ini_config.sml) |

Forward-compatible dialect configuration, emission options, and resource
bounds for multi-dialect INI parsing, streaming, interpolation, and
serialization.

[`config`](#type-config) is abstract so future dialect options can be added without
breaking SML '97 callers.

## Contents

[Built-in dialect presets](#built-in-dialect-presets) &middot;
[Forward-compatible \`with\*\` modifiers](#forward-compatible-with-modifiers) &middot;
[Read-only configuration accessors](#read-only-configuration-accessors)

## Interface

<pre>
signature INI_CONFIG =
sig
  datatype <a href="#type-dialect">dialect</a> =
      <a href="#con-standard">Standard</a>
    | <a href="#con-strict">Strict</a>
    | <a href="#con-python">Python</a>
    | <a href="#con-git">Git</a>
    | <a href="#con-freedesktop">Freedesktop</a>
    | <a href="#con-systemd">Systemd</a>
    | <a href="#con-php">Php</a>
    | <a href="#con-windows">Windows</a>
    | <a href="#con-editorconfig">EditorConfig</a>
  datatype <a href="#type-case_mode">case_mode</a> =
      <a href="#con-casesensitive">CaseSensitive</a>
    | <a href="#con-asciicaseinsensitive">AsciiCaseInsensitive</a>
    | <a href="#con-unicodecasefold">UnicodeCaseFold</a>
  datatype <a href="#type-section_syntax">section_syntax</a> =
      <a href="#con-simplesection">SimpleSection</a>
    | <a href="#con-gitsubsection">GitSubsection</a>
    | <a href="#con-editorconfigglob">EditorConfigGlob</a>
    | <a href="#con-freedesktopgroup">FreedesktopGroup</a>
  datatype <a href="#type-inline_comment_mode">inline_comment_mode</a> =
      <a href="#con-noinlinecomments">NoInlineComments</a>
    | <a href="#con-inlineafterspace">InlineAfterSpace</a>
    | <a href="#con-inlineunquoted">InlineUnquoted</a>
  datatype <a href="#type-multiline_mode">multiline_mode</a> =
      <a href="#con-nomultiline">NoMultiline</a>
    | <a href="#con-indentcontinuation">IndentContinuation</a> of {<a href="#fld-indentcontinuation.allowemptylines">allowEmptyLines</a> : bool}
    | <a href="#con-backslashcontinuation">BackslashContinuation</a> of {<a href="#fld-backslashcontinuation.joinwith">joinWith</a> : string, <a href="#fld-backslashcontinuation.skipcomments">skipComments</a> : bool}
    | <a href="#con-quotedmultiline">QuotedMultiline</a>
  datatype <a href="#type-quote_mode">quote_mode</a> =
      <a href="#con-rawvalue">RawValue</a>
    | <a href="#con-stripouterquotes">StripOuterQuotes</a>
    | <a href="#con-standardquoted">StandardQuoted</a>
    | <a href="#con-gitquoted">GitQuoted</a>
    | <a href="#con-freedesktopescape">FreedesktopEscape</a>
  datatype <a href="#type-section_dup_policy">section_dup_policy</a> =
      <a href="#con-mergesections">MergeSections</a>
    | <a href="#con-errorduplicatesection">ErrorDuplicateSection</a>
    | <a href="#con-keeplastsection">KeepLastSection</a>
    | <a href="#con-keepfirstsection">KeepFirstSection</a>
  datatype <a href="#type-key_dup_policy">key_dup_policy</a> =
      <a href="#con-keepall">KeepAll</a>
    | <a href="#con-keeplast">KeepLast</a>
    | <a href="#con-keepfirst">KeepFirst</a>
    | <a href="#con-errorduplicatekey">ErrorDuplicateKey</a>
    | <a href="#con-systemdresetonempty">SystemdResetOnEmpty</a>
  datatype <a href="#type-valueless_policy">valueless_policy</a> =
      <a href="#con-rejectvalueless">RejectValueless</a>
    | <a href="#con-valuelessasnone">ValuelessAsNone</a>
    | <a href="#con-valuelessastrue">ValuelessAsTrue</a>
    | <a href="#con-valuelessasempty">ValuelessAsEmpty</a>
  datatype <a href="#type-interpolation_mode">interpolation_mode</a> =
      <a href="#con-nointerpolation">NoInterpolation</a>
    | <a href="#con-basicinterpolation">BasicInterpolation</a>
    | <a href="#con-extendedinterpolation">ExtendedInterpolation</a>
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int option,
    <a href="#fld-limits.maxlinebytes">maxLineBytes</a> : int option,
    <a href="#fld-limits.maxvaluebytes">maxValueBytes</a> : int option,
    <a href="#fld-limits.maxcontinuationlines">maxContinuationLines</a> : int option,
    <a href="#fld-limits.maxsections">maxSections</a> : int option,
    <a href="#fld-limits.maxentries">maxEntries</a> : int option,
    <a href="#fld-limits.maxinterpolationdepth">maxInterpolationDepth</a> : int option,
    <a href="#fld-limits.maxexpandedbytes">maxExpandedBytes</a> : int option
  }
  type <a href="#type-emit_config">emit_config</a> = {
    <a href="#fld-emit_config.dialect">dialect</a> : dialect,
    <a href="#fld-emit_config.delimiter">delimiter</a> : char,
    <a href="#fld-emit_config.spacearounddelimiter">spaceAroundDelimiter</a> : bool,
    <a href="#fld-emit_config.indent">indent</a> : string,
    <a href="#fld-emit_config.commentprefix">commentPrefix</a> : char,
    <a href="#fld-emit_config.blanklinebetweensections">blankLineBetweenSections</a> : bool,
    <a href="#fld-emit_config.sortsections">sortSections</a> : bool,
    <a href="#fld-emit_config.sortkeys">sortKeys</a> : bool,
    <a href="#fld-emit_config.quotevalues">quoteValues</a> : bool,
    <a href="#fld-emit_config.lineending">lineEnding</a> : string,
    <a href="#fld-emit_config.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-emit_config.emitbom">emitBom</a> : bool
  }
  type <a href="#type-config">config</a>
  val <a href="#val-default">default</a> : config
  val <a href="#val-standard">standard</a> : config
  val <a href="#val-strict">strict</a> : config
  val <a href="#val-python">python</a> : config
  val <a href="#val-git">git</a> : config
  val <a href="#val-freedesktop">freedesktop</a> : config
  val <a href="#val-systemd">systemd</a> : config
  val <a href="#val-php">php</a> : config
  val <a href="#val-windows">windows</a> : config
  val <a href="#val-editorconfig">editorconfig</a> : config
  val <a href="#val-preset">preset</a> : dialect -&gt; config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-defaultemit">defaultEmit</a> : emit_config
  val <a href="#val-emitfor">emitFor</a> : dialect -&gt; emit_config
  val <a href="#val-withcommentprefixes">withCommentPrefixes</a> : char list -&gt; config -&gt; config
  val <a href="#val-withinlinecommentprefixes">withInlineCommentPrefixes</a> : char list -&gt; config -&gt; config
  val <a href="#val-withinlinecommentmode">withInlineCommentMode</a> : inline_comment_mode -&gt; config -&gt; config
  val <a href="#val-withdelimiters">withDelimiters</a> : char list -&gt; config -&gt; config
  val <a href="#val-withsectionsyntax">withSectionSyntax</a> : section_syntax -&gt; config -&gt; config
  val <a href="#val-withsectioncase">withSectionCase</a> : case_mode -&gt; config -&gt; config
  val <a href="#val-withsubsectioncase">withSubsectionCase</a> : case_mode -&gt; config -&gt; config
  val <a href="#val-withkeycase">withKeyCase</a> : case_mode -&gt; config -&gt; config
  val <a href="#val-withsectionduppolicy">withSectionDupPolicy</a> : section_dup_policy -&gt; config -&gt; config
  val <a href="#val-withkeyduppolicy">withKeyDupPolicy</a> : key_dup_policy -&gt; config -&gt; config
  val <a href="#val-withallowrootkeys">withAllowRootKeys</a> : bool -&gt; config -&gt; config
  val <a href="#val-withvaluelesspolicy">withValuelessPolicy</a> : valueless_policy -&gt; config -&gt; config
  val <a href="#val-withquotemode">withQuoteMode</a> : quote_mode -&gt; config -&gt; config
  val <a href="#val-withmultilinemode">withMultilineMode</a> : multiline_mode -&gt; config -&gt; config
  val <a href="#val-withinterpolation">withInterpolation</a> : interpolation_mode -&gt; config -&gt; config
  val <a href="#val-withdefaultsection">withDefaultSection</a> : string option -&gt; config -&gt; config
  val <a href="#val-witharraykeys">withArrayKeys</a> : bool -&gt; config -&gt; config
  val <a href="#val-withencoding">withEncoding</a> : Encoding.scheme option -&gt; config -&gt; config
  val <a href="#val-withallowbom">withAllowBom</a> : bool -&gt; config -&gt; config
  val <a href="#val-withreportcomments">withReportComments</a> : bool -&gt; config -&gt; config
  val <a href="#val-withsourcename">withSourceName</a> : string option -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-dialectof">dialectOf</a> : config -&gt; dialect
  val <a href="#val-commentprefixesof">commentPrefixesOf</a> : config -&gt; char list
  val <a href="#val-inlinecommentprefixesof">inlineCommentPrefixesOf</a> : config -&gt; char list
  val <a href="#val-inlinecommentmodeof">inlineCommentModeOf</a> : config -&gt; inline_comment_mode
  val <a href="#val-delimitersof">delimitersOf</a> : config -&gt; char list
  val <a href="#val-sectionsyntaxof">sectionSyntaxOf</a> : config -&gt; section_syntax
  val <a href="#val-sectioncaseof">sectionCaseOf</a> : config -&gt; case_mode
  val <a href="#val-subsectioncaseof">subsectionCaseOf</a> : config -&gt; case_mode
  val <a href="#val-keycaseof">keyCaseOf</a> : config -&gt; case_mode
  val <a href="#val-sectionduppolicyof">sectionDupPolicyOf</a> : config -&gt; section_dup_policy
  val <a href="#val-keyduppolicyof">keyDupPolicyOf</a> : config -&gt; key_dup_policy
  val <a href="#val-allowrootkeysof">allowRootKeysOf</a> : config -&gt; bool
  val <a href="#val-valuelesspolicyof">valuelessPolicyOf</a> : config -&gt; valueless_policy
  val <a href="#val-quotemodeof">quoteModeOf</a> : config -&gt; quote_mode
  val <a href="#val-multilinemodeof">multilineModeOf</a> : config -&gt; multiline_mode
  val <a href="#val-interpolationof">interpolationOf</a> : config -&gt; interpolation_mode
  val <a href="#val-defaultsectionof">defaultSectionOf</a> : config -&gt; string option
  val <a href="#val-arraykeysof">arrayKeysOf</a> : config -&gt; bool
  val <a href="#val-encodingof">encodingOf</a> : config -&gt; Encoding.scheme option
  val <a href="#val-allowbomof">allowBomOf</a> : config -&gt; bool
  val <a href="#val-reportcommentsof">reportCommentsOf</a> : config -&gt; bool
  val <a href="#val-sourcenameof">sourceNameOf</a> : config -&gt; string option
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
end
</pre>

### <a name="type-dialect"></a>`dialect`

```sml
datatype dialect =
    Standard
  | Strict
  | Python
  | Git
  | Freedesktop
  | Systemd
  | Php
  | Windows
  | EditorConfig
```

Named dialect presets covering major real-world INI specifications.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-standard"></a>`Standard` |  |  |
| <a name="con-strict"></a>`Strict` |  |  |
| <a name="con-python"></a>`Python` |  |  |
| <a name="con-git"></a>`Git` |  |  |
| <a name="con-freedesktop"></a>`Freedesktop` |  |  |
| <a name="con-systemd"></a>`Systemd` |  |  |
| <a name="con-php"></a>`Php` |  |  |
| <a name="con-windows"></a>`Windows` |  |  |
| <a name="con-editorconfig"></a>`EditorConfig` |  |  |

### <a name="type-case_mode"></a>`case_mode`

```sml
datatype case_mode =
    CaseSensitive
  | AsciiCaseInsensitive
  | UnicodeCaseFold
```

Case-comparison policy for section names, subsections, and keys.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-casesensitive"></a>`CaseSensitive` |  |  |
| <a name="con-asciicaseinsensitive"></a>`AsciiCaseInsensitive` |  |  |
| <a name="con-unicodecasefold"></a>`UnicodeCaseFold` |  |  |

### <a name="type-section_syntax"></a>`section_syntax`

```sml
datatype section_syntax =
    SimpleSection
  | GitSubsection
  | EditorConfigGlob
  | FreedesktopGroup
```

Section header grammar variant.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-simplesection"></a>`SimpleSection` |  | `[name]`, closing at first `]`. |
| <a name="con-gitsubsection"></a>`GitSubsection` |  | `[sec]`, `[sec "sub"]` (case-sensitive sub), `[sec.sub]`. |
| <a name="con-editorconfigglob"></a>`EditorConfigGlob` |  | `[glob]`, closing at last `]` on the line. |
| <a name="con-freedesktopgroup"></a>`FreedesktopGroup` |  | Strict ASCII printable `0x20..0x7E` excluding `[` and `]`. |

### <a name="type-inline_comment_mode"></a>`inline_comment_mode`

```sml
datatype inline_comment_mode =
    NoInlineComments
  | InlineAfterSpace
  | InlineUnquoted
```

Inline comment recognition inside key-value lines.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noinlinecomments"></a>`NoInlineComments` |  |  |
| <a name="con-inlineafterspace"></a>`InlineAfterSpace` |  | Inline comment prefix must be preceded by space or tab. |
| <a name="con-inlineunquoted"></a>`InlineUnquoted` |  | Inline comment prefix anywhere outside active quotes. |

### <a name="type-multiline_mode"></a>`multiline_mode`

```sml
datatype multiline_mode =
    NoMultiline
  | IndentContinuation of {allowEmptyLines : bool}
  | BackslashContinuation of {joinWith : string, skipComments : bool}
  | QuotedMultiline
```

Multi-line value continuation grammar.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nomultiline"></a>`NoMultiline` |  |  |
| <a name="con-indentcontinuation"></a>`IndentContinuation` | `{allowEmptyLines : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-indentcontinuation.allowemptylines"></a>`allowEmptyLines` | `bool` |  |
| <a name="con-backslashcontinuation"></a>`BackslashContinuation` | `{joinWith : string, skipComments : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backslashcontinuation.joinwith"></a>`joinWith` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backslashcontinuation.skipcomments"></a>`skipComments` | `bool` |  |
| <a name="con-quotedmultiline"></a>`QuotedMultiline` |  |  |

### <a name="type-quote_mode"></a>`quote_mode`

```sml
datatype quote_mode =
    RawValue
  | StripOuterQuotes
  | StandardQuoted
  | GitQuoted
  | FreedesktopEscape
```

Value quoting and escape decoding rules.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rawvalue"></a>`RawValue` |  | No quote stripping or escape interpretation. |
| <a name="con-stripouterquotes"></a>`StripOuterQuotes` |  | Strip matching outer `"..."` or `'...'` (Windows style). |
| <a name="con-standardquoted"></a>`StandardQuoted` |  | `"..."` with `\\`, `\"`, `\n`, `\r`, `\t`, `\0`; `'...'` literal. |
| <a name="con-gitquoted"></a>`GitQuoted` |  | Partial/mixed `"..."` \+ `\\`, `\"`, `\n`, `\t`, `\b`. |
| <a name="con-freedesktopescape"></a>`FreedesktopEscape` |  | Exact Desktop Entry `\s`, `\n`, `\t`, `\r`, `\\`. |

### <a name="type-section_dup_policy"></a>`section_dup_policy`

```sml
datatype section_dup_policy =
    MergeSections
  | ErrorDuplicateSection
  | KeepLastSection
  | KeepFirstSection
```

Policy when the same logical section header appears more than once.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mergesections"></a>`MergeSections` |  |  |
| <a name="con-errorduplicatesection"></a>`ErrorDuplicateSection` |  |  |
| <a name="con-keeplastsection"></a>`KeepLastSection` |  |  |
| <a name="con-keepfirstsection"></a>`KeepFirstSection` |  |  |

### <a name="type-key_dup_policy"></a>`key_dup_policy`

```sml
datatype key_dup_policy =
    KeepAll
  | KeepLast
  | KeepFirst
  | ErrorDuplicateKey
  | SystemdResetOnEmpty
```

Policy when the same logical key appears more than once in a section.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-keepall"></a>`KeepAll` |  | Preserve all occurrences in order (`get` returns last). |
| <a name="con-keeplast"></a>`KeepLast` |  | Overwrite with the latest occurrence. |
| <a name="con-keepfirst"></a>`KeepFirst` |  | Ignore subsequent occurrences. |
| <a name="con-errorduplicatekey"></a>`ErrorDuplicateKey` |  | Raise [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) (`DuplicateKey`). |
| <a name="con-systemdresetonempty"></a>`SystemdResetOnEmpty` |  | Accumulate occurrences; empty value `Key=` clears list. |

### <a name="type-valueless_policy"></a>`valueless_policy`

```sml
datatype valueless_policy =
    RejectValueless
  | ValuelessAsNone
  | ValuelessAsTrue
  | ValuelessAsEmpty
```

Policy for keys appearing without a delimiter (`flag` instead of `flag = true`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rejectvalueless"></a>`RejectValueless` |  |  |
| <a name="con-valuelessasnone"></a>`ValuelessAsNone` |  | Python `allow_no_value`: `value = NONE`. |
| <a name="con-valuelessastrue"></a>`ValuelessAsTrue` |  | Git implicit boolean: `value = SOME "true"`. |
| <a name="con-valuelessasempty"></a>`ValuelessAsEmpty` |  | Treat bare key as `value = SOME ""`. |

### <a name="type-interpolation_mode"></a>`interpolation_mode`

```sml
datatype interpolation_mode =
    NoInterpolation
  | BasicInterpolation
  | ExtendedInterpolation
```

Variable interpolation syntax mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nointerpolation"></a>`NoInterpolation` |  |  |
| <a name="con-basicinterpolation"></a>`BasicInterpolation` |  | Python `%(key)s` with `%%` literal escape. |
| <a name="con-extendedinterpolation"></a>`ExtendedInterpolation` |  | Python `${section:key}` / `${key}` with `$$` escape. |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxInputBytes : int option,
  maxLineBytes : int option,
  maxValueBytes : int option,
  maxContinuationLines : int option,
  maxSections : int option,
  maxEntries : int option,
  maxInterpolationDepth : int option,
  maxExpandedBytes : int option
}
```

Configurable DoS and memory-safety resource bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int option` |  |
| <a name="fld-limits.maxlinebytes"></a>`maxLineBytes` | `int option` |  |
| <a name="fld-limits.maxvaluebytes"></a>`maxValueBytes` | `int option` |  |
| <a name="fld-limits.maxcontinuationlines"></a>`maxContinuationLines` | `int option` |  |
| <a name="fld-limits.maxsections"></a>`maxSections` | `int option` |  |
| <a name="fld-limits.maxentries"></a>`maxEntries` | `int option` |  |
| <a name="fld-limits.maxinterpolationdepth"></a>`maxInterpolationDepth` | `int option` |  |
| <a name="fld-limits.maxexpandedbytes"></a>`maxExpandedBytes` | `int option` |  |

### <a name="type-emit_config"></a>`emit_config`

```sml
type emit_config = {
  dialect : dialect,
  delimiter : char,
  spaceAroundDelimiter : bool,
  indent : string,
  commentPrefix : char,
  blankLineBetweenSections : bool,
  sortSections : bool,
  sortKeys : bool,
  quoteValues : bool,
  lineEnding : string,
  encoding : Encoding.scheme,
  emitBom : bool
}
```

Formatting options for INI emission and serialization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-emit_config.dialect"></a>`dialect` | `dialect` |  |
| <a name="fld-emit_config.delimiter"></a>`delimiter` | `char` |  |
| <a name="fld-emit_config.spacearounddelimiter"></a>`spaceAroundDelimiter` | `bool` |  |
| <a name="fld-emit_config.indent"></a>`indent` | `string` |  |
| <a name="fld-emit_config.commentprefix"></a>`commentPrefix` | `char` |  |
| <a name="fld-emit_config.blanklinebetweensections"></a>`blankLineBetweenSections` | `bool` |  |
| <a name="fld-emit_config.sortsections"></a>`sortSections` | `bool` |  |
| <a name="fld-emit_config.sortkeys"></a>`sortKeys` | `bool` |  |
| <a name="fld-emit_config.quotevalues"></a>`quoteValues` | `bool` |  |
| <a name="fld-emit_config.lineending"></a>`lineEnding` | `string` |  |
| <a name="fld-emit_config.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-emit_config.emitbom"></a>`emitBom` | `bool` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

Abstract parser, streaming, and CST configuration.

## Built-in dialect presets

### <a name="val-default"></a>`default`

```sml
val default : config
```

Default clean portable INI configuration ([`standard`](#val-standard)).

### <a name="val-standard"></a>`standard`

```sml
val standard : config
```

Portable UTF-8 INI preset ([`default`](#val-default)).

### <a name="val-strict"></a>`strict`

```sml
val strict : config
```

Strict UTF-8 INI preset rejecting duplicates, bare keys, and BOMs.

### <a name="val-python"></a>`python`

```sml
val python : config
```

Python 3 stdlib `configparser` preset (`=`, `:`, `#`/`;`, indented
continuations, `[DEFAULT]`, ASCII-CI keys, strict duplicates, [`BasicInterpolation`](#con-basicinterpolation)).

### <a name="val-git"></a>`git`

```sml
val git : config
```

Git `git-config(1)` preset (`[sec "sub"]`, quote-aware `#`/`;` inline
comments, `\` continuations, partial quoting, bare-key true, multi-values).

### <a name="val-freedesktop"></a>`freedesktop`

```sml
val freedesktop : config
```

Freedesktop.org Desktop Entry / GLib `GKeyFile` preset (`#`\-only comments,
strict groups, no root keys, no duplicate groups, `\s\n\t\r\\` escapes).

### <a name="val-systemd"></a>`systemd`

```sml
val systemd : config
```

`systemd.syntax(7)` preset (`#`/`;` full-line comments, `\` continuations
with interleaved comments, multi-values, empty `Key=` reset).

### <a name="val-php"></a>`php`

```sml
val php : config
```

PHP `parse_ini_string` preset (`;` comments, multi-line double quotes,
`key[]` and `key[sub]` array syntax).

### <a name="val-windows"></a>`windows`

```sml
val windows : config
```

Windows Win32 legacy `.ini` preset (`;` comments, ASCII-CI sections/keys,
outer quote stripping, auto-BOM/Windows-1252 decoding, CRLF emission).

### <a name="val-editorconfig"></a>`editorconfig`

```sml
val editorconfig : config
```

EditorConfig `.editorconfig` preset (`#`/`;` full-line comments, last-`]`
glob headers, root preamble, UTF-8 BOM allowed, ASCII-CI keys).

### <a name="val-preset"></a>`preset`

```sml
val preset : dialect -> config
```

`preset d` returns the canonical configuration for dialect `d`.

**Example** `IniConfig.dialectOf (IniConfig.preset IniConfig.Git) = IniConfig.Git`

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe default resource bounds preventing flood and interpolation DoS.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Unbounded limits for trusted large streaming inputs ([`IniStream`](../str/IniStream.md)).

### <a name="val-defaultemit"></a>`defaultEmit`

```sml
val defaultEmit : emit_config
```

Default emission configuration (`=`, spaces around `=`, LF, UTF-8).

### <a name="val-emitfor"></a>`emitFor`

```sml
val emitFor : dialect -> emit_config
```

`emitFor d` returns idiomatic emission options for dialect `d`.

## Forward-compatible \`with\*\` modifiers

### <a name="val-withcommentprefixes"></a>`withCommentPrefixes`

```sml
val withCommentPrefixes : char list -> config -> config
```

`withCommentPrefixes cs cfg` sets full-line comment starter characters.

### <a name="val-withinlinecommentprefixes"></a>`withInlineCommentPrefixes`

```sml
val withInlineCommentPrefixes : char list -> config -> config
```

`withInlineCommentPrefixes cs cfg` sets inline comment starter characters.

### <a name="val-withinlinecommentmode"></a>`withInlineCommentMode`

```sml
val withInlineCommentMode : inline_comment_mode -> config -> config
```

`withInlineCommentMode m cfg` sets the inline comment stripping rule.

### <a name="val-withdelimiters"></a>`withDelimiters`

```sml
val withDelimiters : char list -> config -> config
```

`withDelimiters cs cfg` sets key-value delimiter characters (e.g. `[#"=", #":"]`).

### <a name="val-withsectionsyntax"></a>`withSectionSyntax`

```sml
val withSectionSyntax : section_syntax -> config -> config
```

`withSectionSyntax s cfg` selects section header grammar `s`.

### <a name="val-withsectioncase"></a>`withSectionCase`

```sml
val withSectionCase : case_mode -> config -> config
```

`withSectionCase m cfg` sets section name case-folding policy `m`.

### <a name="val-withsubsectioncase"></a>`withSubsectionCase`

```sml
val withSubsectionCase : case_mode -> config -> config
```

`withSubsectionCase m cfg` sets subsection name case-folding policy `m`.

### <a name="val-withkeycase"></a>`withKeyCase`

```sml
val withKeyCase : case_mode -> config -> config
```

`withKeyCase m cfg` sets key name case-folding policy `m`.

### <a name="val-withsectionduppolicy"></a>`withSectionDupPolicy`

```sml
val withSectionDupPolicy : section_dup_policy -> config -> config
```

`withSectionDupPolicy p cfg` sets duplicate section handling `p`.

### <a name="val-withkeyduppolicy"></a>`withKeyDupPolicy`

```sml
val withKeyDupPolicy : key_dup_policy -> config -> config
```

`withKeyDupPolicy p cfg` sets duplicate key handling `p`.

### <a name="val-withallowrootkeys"></a>`withAllowRootKeys`

```sml
val withAllowRootKeys : bool -> config -> config
```

`withAllowRootKeys b cfg` permits or forbids entries before the first `[section]`.

### <a name="val-withvaluelesspolicy"></a>`withValuelessPolicy`

```sml
val withValuelessPolicy : valueless_policy -> config -> config
```

`withValuelessPolicy p cfg` configures keys written without a delimiter.

### <a name="val-withquotemode"></a>`withQuoteMode`

```sml
val withQuoteMode : quote_mode -> config -> config
```

`withQuoteMode m cfg` configures value quoting and escape interpretation.

### <a name="val-withmultilinemode"></a>`withMultilineMode`

```sml
val withMultilineMode : multiline_mode -> config -> config
```

`withMultilineMode m cfg` configures multi-line value continuation syntax.

### <a name="val-withinterpolation"></a>`withInterpolation`

```sml
val withInterpolation : interpolation_mode -> config -> config
```

`withInterpolation m cfg` selects [`NoInterpolation`](#con-nointerpolation), [`BasicInterpolation`](#con-basicinterpolation),
or [`ExtendedInterpolation`](#con-extendedinterpolation).

### <a name="val-withdefaultsection"></a>`withDefaultSection`

```sml
val withDefaultSection : string option -> config -> config
```

`withDefaultSection opt cfg` sets or disables the `[DEFAULT]` fallback
section name (e.g. `SOME "DEFAULT"` in [`python`](#val-python)).

### <a name="val-witharraykeys"></a>`withArrayKeys`

```sml
val withArrayKeys : bool -> config -> config
```

`withArrayKeys b cfg` enables or disables PHP `key[]` / `key[sub]` syntax.

### <a name="val-withencoding"></a>`withEncoding`

```sml
val withEncoding : Encoding.scheme option -> config -> config
```

`withEncoding opt cfg` fixes the input [`Encoding.scheme`](../../encoding/sig/ENCODING.md#type-scheme) (`NONE` \= auto-sniff
BOM, defaulting to UTF-8 or dialect fallback).

### <a name="val-withallowbom"></a>`withAllowBom`

```sml
val withAllowBom : bool -> config -> config
```

`withAllowBom b cfg` allows or rejects a leading Unicode BOM.

### <a name="val-withreportcomments"></a>`withReportComments`

```sml
val withReportComments : bool -> config -> config
```

`withReportComments b cfg` controls whether [`IniStream`](../str/IniStream.md) emits `Comment`
and `BlankLine` events.

### <a name="val-withsourcename"></a>`withSourceName`

```sml
val withSourceName : string option -> config -> config
```

`withSourceName name cfg` attaches a file or stream label to all spans.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits lim cfg` sets scanner, parser, and interpolation resource bounds.

## Read-only configuration accessors

### <a name="val-dialectof"></a>`dialectOf`

```sml
val dialectOf : config -> dialect
```

`dialectOf cfg` returns the base dialect preset of `cfg`.

### <a name="val-commentprefixesof"></a>`commentPrefixesOf`

```sml
val commentPrefixesOf : config -> char list
```

`commentPrefixesOf cfg` returns active full-line comment prefixes.

### <a name="val-inlinecommentprefixesof"></a>`inlineCommentPrefixesOf`

```sml
val inlineCommentPrefixesOf : config -> char list
```

`inlineCommentPrefixesOf cfg` returns active inline comment prefixes.

### <a name="val-inlinecommentmodeof"></a>`inlineCommentModeOf`

```sml
val inlineCommentModeOf : config -> inline_comment_mode
```

`inlineCommentModeOf cfg` returns the active inline comment rule.

### <a name="val-delimitersof"></a>`delimitersOf`

```sml
val delimitersOf : config -> char list
```

`delimitersOf cfg` returns active key-value delimiter characters.

### <a name="val-sectionsyntaxof"></a>`sectionSyntaxOf`

```sml
val sectionSyntaxOf : config -> section_syntax
```

`sectionSyntaxOf cfg` returns the active section header grammar.

### <a name="val-sectioncaseof"></a>`sectionCaseOf`

```sml
val sectionCaseOf : config -> case_mode
```

`sectionCaseOf cfg` returns the section name case-folding policy.

### <a name="val-subsectioncaseof"></a>`subsectionCaseOf`

```sml
val subsectionCaseOf : config -> case_mode
```

`subsectionCaseOf cfg` returns the subsection name case-folding policy.

### <a name="val-keycaseof"></a>`keyCaseOf`

```sml
val keyCaseOf : config -> case_mode
```

`keyCaseOf cfg` returns the key name case-folding policy.

### <a name="val-sectionduppolicyof"></a>`sectionDupPolicyOf`

```sml
val sectionDupPolicyOf : config -> section_dup_policy
```

`sectionDupPolicyOf cfg` returns the duplicate section policy.

### <a name="val-keyduppolicyof"></a>`keyDupPolicyOf`

```sml
val keyDupPolicyOf : config -> key_dup_policy
```

`keyDupPolicyOf cfg` returns the duplicate key policy.

### <a name="val-allowrootkeysof"></a>`allowRootKeysOf`

```sml
val allowRootKeysOf : config -> bool
```

`allowRootKeysOf cfg` is `true` iff entries before the first section are allowed.

### <a name="val-valuelesspolicyof"></a>`valuelessPolicyOf`

```sml
val valuelessPolicyOf : config -> valueless_policy
```

`valuelessPolicyOf cfg` returns the bare valueless-key policy.

### <a name="val-quotemodeof"></a>`quoteModeOf`

```sml
val quoteModeOf : config -> quote_mode
```

`quoteModeOf cfg` returns the active value quoting/escape mode.

### <a name="val-multilinemodeof"></a>`multilineModeOf`

```sml
val multilineModeOf : config -> multiline_mode
```

`multilineModeOf cfg` returns the active multi-line continuation mode.

### <a name="val-interpolationof"></a>`interpolationOf`

```sml
val interpolationOf : config -> interpolation_mode
```

`interpolationOf cfg` returns the active variable interpolation mode.

### <a name="val-defaultsectionof"></a>`defaultSectionOf`

```sml
val defaultSectionOf : config -> string option
```

`defaultSectionOf cfg` returns the fallback `[DEFAULT]` section name, if enabled.

### <a name="val-arraykeysof"></a>`arrayKeysOf`

```sml
val arrayKeysOf : config -> bool
```

`arrayKeysOf cfg` is `true` iff PHP `key[]` / `key[sub]` syntax is enabled.

### <a name="val-encodingof"></a>`encodingOf`

```sml
val encodingOf : config -> Encoding.scheme option
```

`encodingOf cfg` returns the explicit input encoding override, if set.

### <a name="val-allowbomof"></a>`allowBomOf`

```sml
val allowBomOf : config -> bool
```

`allowBomOf cfg` is `true` iff leading BOMs are accepted.

### <a name="val-reportcommentsof"></a>`reportCommentsOf`

```sml
val reportCommentsOf : config -> bool
```

`reportCommentsOf cfg` is `true` iff [`IniStream`](../str/IniStream.md) emits `Comment`/`BlankLine`.

### <a name="val-sourcenameof"></a>`sourceNameOf`

```sml
val sourceNameOf : config -> string option
```

`sourceNameOf cfg` returns the source label attached to spans, if any.

### <a name="val-limitsof"></a>`limitsOf`

```sml
val limitsOf : config -> limits
```

`limitsOf cfg` returns the active resource bounds of `cfg`.

---

<sub>Generated by runedoc from lib/ini/ini\_config\_sig.sml; do not edit.</sub>
