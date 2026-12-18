# structure IniConfig

[INI](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **IniConfig**

|  |  |
| --- | --- |
| Signature | [`INI_CONFIG`](../sig/INI_CONFIG.md) |
| Status | required |
| Members | 73 |
| Tests | not listed |
| Source | [lib/ini/ini\_config.sml](../../../../lib/ini/ini_config.sml) |

## Synopsis

```sml
structure IniConfig :> INI_CONFIG
```

## Members

What each means is on [`INI_CONFIG`](../sig/INI_CONFIG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`case_mode`](../sig/INI_CONFIG.md#type-case_mode) | `CaseSensitive` &#124; `AsciiCaseInsensitive` &#124; `UnicodeCaseFold` |
| type | [`config`](../sig/INI_CONFIG.md#type-config) | *a type of its own* |
| datatype | [`dialect`](../sig/INI_CONFIG.md#type-dialect) | `Standard` &#124; `Strict` &#124; `Python` &#124; `Git` &#124; `Freedesktop` &#124; `Systemd` &#124; `Php` &#124; `Windows` &#124; `EditorConfig` |
| type | [`emit_config`](../sig/INI_CONFIG.md#type-emit_config) | `{blankLineBetweenSections : bool, commentPrefix : char, delimiter : char, dialect : dialect, emitBom : bool, encoding : Encoding.scheme, indent : string, lineEnding : string, quoteValues : bool, sortKeys : bool, sortSections : bool, spaceAroundDelimiter : bool}` |
| datatype | [`inline_comment_mode`](../sig/INI_CONFIG.md#type-inline_comment_mode) | `NoInlineComments` &#124; `InlineAfterSpace` &#124; `InlineUnquoted` |
| datatype | [`interpolation_mode`](../sig/INI_CONFIG.md#type-interpolation_mode) | `NoInterpolation` &#124; `BasicInterpolation` &#124; `ExtendedInterpolation` |
| datatype | [`key_dup_policy`](../sig/INI_CONFIG.md#type-key_dup_policy) | `KeepAll` &#124; `KeepLast` &#124; `KeepFirst` &#124; `ErrorDuplicateKey` &#124; `SystemdResetOnEmpty` |
| type | [`limits`](../sig/INI_CONFIG.md#type-limits) | `{maxContinuationLines : int option, maxEntries : int option, maxExpandedBytes : int option, maxInputBytes : int option, maxInterpolationDepth : int option, maxLineBytes : int option, maxSections : int option, maxValueBytes : int option}` |
| datatype | [`multiline_mode`](../sig/INI_CONFIG.md#type-multiline_mode) | `NoMultiline` &#124; `IndentContinuation` &#124; `BackslashContinuation` &#124; `QuotedMultiline` |
| datatype | [`quote_mode`](../sig/INI_CONFIG.md#type-quote_mode) | `RawValue` &#124; `StripOuterQuotes` &#124; `StandardQuoted` &#124; `GitQuoted` &#124; `FreedesktopEscape` |
| datatype | [`section_dup_policy`](../sig/INI_CONFIG.md#type-section_dup_policy) | `MergeSections` &#124; `ErrorDuplicateSection` &#124; `KeepLastSection` &#124; `KeepFirstSection` |
| datatype | [`section_syntax`](../sig/INI_CONFIG.md#type-section_syntax) | `SimpleSection` &#124; `GitSubsection` &#124; `EditorConfigGlob` &#124; `FreedesktopGroup` |
| datatype | [`valueless_policy`](../sig/INI_CONFIG.md#type-valueless_policy) | `RejectValueless` &#124; `ValuelessAsNone` &#124; `ValuelessAsTrue` &#124; `ValuelessAsEmpty` |
| val | [`allowBomOf`](../sig/INI_CONFIG.md#val-allowbomof) | `config -> bool` |
| val | [`allowRootKeysOf`](../sig/INI_CONFIG.md#val-allowrootkeysof) | `config -> bool` |
| val | [`arrayKeysOf`](../sig/INI_CONFIG.md#val-arraykeysof) | `config -> bool` |
| val | [`commentPrefixesOf`](../sig/INI_CONFIG.md#val-commentprefixesof) | `config -> char list` |
| val | [`default`](../sig/INI_CONFIG.md#val-default) | `config` |
| val | [`defaultEmit`](../sig/INI_CONFIG.md#val-defaultemit) | `emit_config` |
| val | [`defaultLimits`](../sig/INI_CONFIG.md#val-defaultlimits) | `limits` |
| val | [`defaultSectionOf`](../sig/INI_CONFIG.md#val-defaultsectionof) | `config -> string option` |
| val | [`delimitersOf`](../sig/INI_CONFIG.md#val-delimitersof) | `config -> char list` |
| val | [`dialectOf`](../sig/INI_CONFIG.md#val-dialectof) | `config -> dialect` |
| val | [`editorconfig`](../sig/INI_CONFIG.md#val-editorconfig) | `config` |
| val | [`emitFor`](../sig/INI_CONFIG.md#val-emitfor) | `dialect -> emit_config` |
| val | [`encodingOf`](../sig/INI_CONFIG.md#val-encodingof) | `config -> Encoding.scheme option` |
| val | [`freedesktop`](../sig/INI_CONFIG.md#val-freedesktop) | `config` |
| val | [`git`](../sig/INI_CONFIG.md#val-git) | `config` |
| val | [`inlineCommentModeOf`](../sig/INI_CONFIG.md#val-inlinecommentmodeof) | `config -> inline_comment_mode` |
| val | [`inlineCommentPrefixesOf`](../sig/INI_CONFIG.md#val-inlinecommentprefixesof) | `config -> char list` |
| val | [`interpolationOf`](../sig/INI_CONFIG.md#val-interpolationof) | `config -> interpolation_mode` |
| val | [`keyCaseOf`](../sig/INI_CONFIG.md#val-keycaseof) | `config -> case_mode` |
| val | [`keyDupPolicyOf`](../sig/INI_CONFIG.md#val-keyduppolicyof) | `config -> key_dup_policy` |
| val | [`limitsOf`](../sig/INI_CONFIG.md#val-limitsof) | `config -> limits` |
| val | [`multilineModeOf`](../sig/INI_CONFIG.md#val-multilinemodeof) | `config -> multiline_mode` |
| val | [`php`](../sig/INI_CONFIG.md#val-php) | `config` |
| val | [`preset`](../sig/INI_CONFIG.md#val-preset) | `dialect -> config` |
| val | [`python`](../sig/INI_CONFIG.md#val-python) | `config` |
| val | [`quoteModeOf`](../sig/INI_CONFIG.md#val-quotemodeof) | `config -> quote_mode` |
| val | [`reportCommentsOf`](../sig/INI_CONFIG.md#val-reportcommentsof) | `config -> bool` |
| val | [`sectionCaseOf`](../sig/INI_CONFIG.md#val-sectioncaseof) | `config -> case_mode` |
| val | [`sectionDupPolicyOf`](../sig/INI_CONFIG.md#val-sectionduppolicyof) | `config -> section_dup_policy` |
| val | [`sectionSyntaxOf`](../sig/INI_CONFIG.md#val-sectionsyntaxof) | `config -> section_syntax` |
| val | [`sourceNameOf`](../sig/INI_CONFIG.md#val-sourcenameof) | `config -> string option` |
| val | [`standard`](../sig/INI_CONFIG.md#val-standard) | `config` |
| val | [`strict`](../sig/INI_CONFIG.md#val-strict) | `config` |
| val | [`subsectionCaseOf`](../sig/INI_CONFIG.md#val-subsectioncaseof) | `config -> case_mode` |
| val | [`systemd`](../sig/INI_CONFIG.md#val-systemd) | `config` |
| val | [`unlimited`](../sig/INI_CONFIG.md#val-unlimited) | `limits` |
| val | [`valuelessPolicyOf`](../sig/INI_CONFIG.md#val-valuelesspolicyof) | `config -> valueless_policy` |
| val | [`windows`](../sig/INI_CONFIG.md#val-windows) | `config` |
| val | [`withAllowBom`](../sig/INI_CONFIG.md#val-withallowbom) | `bool -> config -> config` |
| val | [`withAllowRootKeys`](../sig/INI_CONFIG.md#val-withallowrootkeys) | `bool -> config -> config` |
| val | [`withArrayKeys`](../sig/INI_CONFIG.md#val-witharraykeys) | `bool -> config -> config` |
| val | [`withCommentPrefixes`](../sig/INI_CONFIG.md#val-withcommentprefixes) | `char list -> config -> config` |
| val | [`withDefaultSection`](../sig/INI_CONFIG.md#val-withdefaultsection) | `string option -> config -> config` |
| val | [`withDelimiters`](../sig/INI_CONFIG.md#val-withdelimiters) | `char list -> config -> config` |
| val | [`withEncoding`](../sig/INI_CONFIG.md#val-withencoding) | `Encoding.scheme option -> config -> config` |
| val | [`withInlineCommentMode`](../sig/INI_CONFIG.md#val-withinlinecommentmode) | `inline_comment_mode -> config -> config` |
| val | [`withInlineCommentPrefixes`](../sig/INI_CONFIG.md#val-withinlinecommentprefixes) | `char list -> config -> config` |
| val | [`withInterpolation`](../sig/INI_CONFIG.md#val-withinterpolation) | `interpolation_mode -> config -> config` |
| val | [`withKeyCase`](../sig/INI_CONFIG.md#val-withkeycase) | `case_mode -> config -> config` |
| val | [`withKeyDupPolicy`](../sig/INI_CONFIG.md#val-withkeyduppolicy) | `key_dup_policy -> config -> config` |
| val | [`withLimits`](../sig/INI_CONFIG.md#val-withlimits) | `limits -> config -> config` |
| val | [`withMultilineMode`](../sig/INI_CONFIG.md#val-withmultilinemode) | `multiline_mode -> config -> config` |
| val | [`withQuoteMode`](../sig/INI_CONFIG.md#val-withquotemode) | `quote_mode -> config -> config` |
| val | [`withReportComments`](../sig/INI_CONFIG.md#val-withreportcomments) | `bool -> config -> config` |
| val | [`withSectionCase`](../sig/INI_CONFIG.md#val-withsectioncase) | `case_mode -> config -> config` |
| val | [`withSectionDupPolicy`](../sig/INI_CONFIG.md#val-withsectionduppolicy) | `section_dup_policy -> config -> config` |
| val | [`withSectionSyntax`](../sig/INI_CONFIG.md#val-withsectionsyntax) | `section_syntax -> config -> config` |
| val | [`withSourceName`](../sig/INI_CONFIG.md#val-withsourcename) | `string option -> config -> config` |
| val | [`withSubsectionCase`](../sig/INI_CONFIG.md#val-withsubsectioncase) | `case_mode -> config -> config` |
| val | [`withValuelessPolicy`](../sig/INI_CONFIG.md#val-withvaluelesspolicy) | `valueless_policy -> config -> config` |

---

<sub>Generated by runedoc from lib/ini/ini\_config.sml; do not edit.</sub>
