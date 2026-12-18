(* Forward-compatible dialect configuration, emission options, and resource
   bounds for multi-dialect INI parsing, streaming, interpolation, and
   serialization.

   `config` is abstract so future dialect options can be added without
   breaking SML '97 callers.

   Area: Data formats *)
signature INI_CONFIG =
sig
  (* Named dialect presets covering major real-world INI specifications. *)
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

  (* Case-comparison policy for section names, subsections, and keys. *)
  datatype case_mode =
      CaseSensitive
    | AsciiCaseInsensitive
    | UnicodeCaseFold

  (* Section header grammar variant. *)
  datatype section_syntax =
      SimpleSection     (* `[name]`, closing at first `]`. *)
    | GitSubsection     (* `[sec]`, `[sec "sub"]` (case-sensitive sub), `[sec.sub]`. *)
    | EditorConfigGlob  (* `[glob]`, closing at last `]` on the line. *)
    | FreedesktopGroup  (* Strict ASCII printable `0x20..0x7E` excluding `[` and `]`. *)

  (* Inline comment recognition inside key-value lines. *)
  datatype inline_comment_mode =
      NoInlineComments
    | InlineAfterSpace  (* Inline comment prefix must be preceded by space or tab. *)
    | InlineUnquoted    (* Inline comment prefix anywhere outside active quotes. *)

  (* Multi-line value continuation grammar. *)
  datatype multiline_mode =
      NoMultiline
    | IndentContinuation of {allowEmptyLines : bool}
    | BackslashContinuation of {joinWith : string, skipComments : bool}
    | QuotedMultiline

  (* Value quoting and escape decoding rules. *)
  datatype quote_mode =
      RawValue          (* No quote stripping or escape interpretation. *)
    | StripOuterQuotes  (* Strip matching outer `"..."` or `'...'` (Windows style). *)
    | StandardQuoted    (* `"..."` with `\\`, `\"`, `\n`, `\r`, `\t`, `\0`; `'...'` literal. *)
    | GitQuoted         (* Partial/mixed `"..."` + `\\`, `\"`, `\n`, `\t`, `\b`. *)
    | FreedesktopEscape (* Exact Desktop Entry `\s`, `\n`, `\t`, `\r`, `\\`. *)

  (* Policy when the same logical section header appears more than once. *)
  datatype section_dup_policy =
      MergeSections
    | ErrorDuplicateSection
    | KeepLastSection
    | KeepFirstSection

  (* Policy when the same logical key appears more than once in a section. *)
  datatype key_dup_policy =
      KeepAll             (* Preserve all occurrences in order (`get` returns last). *)
    | KeepLast            (* Overwrite with the latest occurrence. *)
    | KeepFirst           (* Ignore subsequent occurrences. *)
    | ErrorDuplicateKey   (* Raise `IniPos.IniError` (`DuplicateKey`). *)
    | SystemdResetOnEmpty (* Accumulate occurrences; empty value `Key=` clears list. *)

  (* Policy for keys appearing without a delimiter (`flag` instead of `flag = true`). *)
  datatype valueless_policy =
      RejectValueless
    | ValuelessAsNone     (* Python `allow_no_value`: `value = NONE`. *)
    | ValuelessAsTrue     (* Git implicit boolean: `value = SOME "true"`. *)
    | ValuelessAsEmpty    (* Treat bare key as `value = SOME ""`. *)

  (* Variable interpolation syntax mode. *)
  datatype interpolation_mode =
      NoInterpolation
    | BasicInterpolation    (* Python `%(key)s` with `%%` literal escape. *)
    | ExtendedInterpolation (* Python `${section:key}` / `${key}` with `$$` escape. *)

  (* Configurable DoS and memory-safety resource bounds. *)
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

  (* Formatting options for INI emission and serialization. *)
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

  (* Abstract parser, streaming, and CST configuration. *)
  type config

  (* ---- Built-in dialect presets ---- *)

  (* Default clean portable INI configuration (`standard`). *)
  val default : config

  (* Portable UTF-8 INI preset (`default`). *)
  val standard : config

  (* Strict UTF-8 INI preset rejecting duplicates, bare keys, and BOMs. *)
  val strict : config

  (* Python 3 stdlib `configparser` preset (`=`, `:`, `#`/`;`, indented
     continuations, `[DEFAULT]`, ASCII-CI keys, strict duplicates, `BasicInterpolation`). *)
  val python : config

  (* Git `git-config(1)` preset (`[sec "sub"]`, quote-aware `#`/`;` inline
     comments, `\` continuations, partial quoting, bare-key true, multi-values). *)
  val git : config

  (* Freedesktop.org Desktop Entry / GLib `GKeyFile` preset (`#`-only comments,
     strict groups, no root keys, no duplicate groups, `\s\n\t\r\\` escapes). *)
  val freedesktop : config

  (* `systemd.syntax(7)` preset (`#`/`;` full-line comments, `\` continuations
     with interleaved comments, multi-values, empty `Key=` reset). *)
  val systemd : config

  (* PHP `parse_ini_string` preset (`;` comments, multi-line double quotes,
     `key[]` and `key[sub]` array syntax). *)
  val php : config

  (* Windows Win32 legacy `.ini` preset (`;` comments, ASCII-CI sections/keys,
     outer quote stripping, auto-BOM/Windows-1252 decoding, CRLF emission). *)
  val windows : config

  (* EditorConfig `.editorconfig` preset (`#`/`;` full-line comments, last-`]`
     glob headers, root preamble, UTF-8 BOM allowed, ASCII-CI keys). *)
  val editorconfig : config

  (* `preset d` returns the canonical configuration for dialect `d`.

     Example: `IniConfig.dialectOf (IniConfig.preset IniConfig.Git) = IniConfig.Git` *)
  val preset : dialect -> config

  (* Safe default resource bounds preventing flood and interpolation DoS. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`IniStream`). *)
  val unlimited : limits

  (* Default emission configuration (`=`, spaces around `=`, LF, UTF-8). *)
  val defaultEmit : emit_config

  (* `emitFor d` returns idiomatic emission options for dialect `d`. *)
  val emitFor : dialect -> emit_config

  (* ---- Forward-compatible `with*` modifiers ---- *)

  (* `withCommentPrefixes cs cfg` sets full-line comment starter characters. *)
  val withCommentPrefixes : char list -> config -> config

  (* `withInlineCommentPrefixes cs cfg` sets inline comment starter characters. *)
  val withInlineCommentPrefixes : char list -> config -> config

  (* `withInlineCommentMode m cfg` sets the inline comment stripping rule. *)
  val withInlineCommentMode : inline_comment_mode -> config -> config

  (* `withDelimiters cs cfg` sets key-value delimiter characters (e.g. `[#"=", #":"]`). *)
  val withDelimiters : char list -> config -> config

  (* `withSectionSyntax s cfg` selects section header grammar `s`. *)
  val withSectionSyntax : section_syntax -> config -> config

  (* `withSectionCase m cfg` sets section name case-folding policy `m`. *)
  val withSectionCase : case_mode -> config -> config

  (* `withSubsectionCase m cfg` sets subsection name case-folding policy `m`. *)
  val withSubsectionCase : case_mode -> config -> config

  (* `withKeyCase m cfg` sets key name case-folding policy `m`. *)
  val withKeyCase : case_mode -> config -> config

  (* `withSectionDupPolicy p cfg` sets duplicate section handling `p`. *)
  val withSectionDupPolicy : section_dup_policy -> config -> config

  (* `withKeyDupPolicy p cfg` sets duplicate key handling `p`. *)
  val withKeyDupPolicy : key_dup_policy -> config -> config

  (* `withAllowRootKeys b cfg` permits or forbids entries before the first `[section]`. *)
  val withAllowRootKeys : bool -> config -> config

  (* `withValuelessPolicy p cfg` configures keys written without a delimiter. *)
  val withValuelessPolicy : valueless_policy -> config -> config

  (* `withQuoteMode m cfg` configures value quoting and escape interpretation. *)
  val withQuoteMode : quote_mode -> config -> config

  (* `withMultilineMode m cfg` configures multi-line value continuation syntax. *)
  val withMultilineMode : multiline_mode -> config -> config

  (* `withInterpolation m cfg` selects `NoInterpolation`, `BasicInterpolation`,
     or `ExtendedInterpolation`. *)
  val withInterpolation : interpolation_mode -> config -> config

  (* `withDefaultSection opt cfg` sets or disables the `[DEFAULT]` fallback
     section name (e.g. `SOME "DEFAULT"` in `python`). *)
  val withDefaultSection : string option -> config -> config

  (* `withArrayKeys b cfg` enables or disables PHP `key[]` / `key[sub]` syntax. *)
  val withArrayKeys : bool -> config -> config

  (* `withEncoding opt cfg` fixes the input `Encoding.scheme` (`NONE` = auto-sniff
     BOM, defaulting to UTF-8 or dialect fallback). *)
  val withEncoding : Encoding.scheme option -> config -> config

  (* `withAllowBom b cfg` allows or rejects a leading Unicode BOM. *)
  val withAllowBom : bool -> config -> config

  (* `withReportComments b cfg` controls whether `IniStream` emits `Comment`
     and `BlankLine` events. *)
  val withReportComments : bool -> config -> config

  (* `withSourceName name cfg` attaches a file or stream label to all spans. *)
  val withSourceName : string option -> config -> config

  (* `withLimits lim cfg` sets scanner, parser, and interpolation resource bounds. *)
  val withLimits : limits -> config -> config

  (* ---- Read-only configuration accessors ---- *)

  (* `dialectOf cfg` returns the base dialect preset of `cfg`. *)
  val dialectOf : config -> dialect

  (* `commentPrefixesOf cfg` returns active full-line comment prefixes. *)
  val commentPrefixesOf : config -> char list

  (* `inlineCommentPrefixesOf cfg` returns active inline comment prefixes. *)
  val inlineCommentPrefixesOf : config -> char list

  (* `inlineCommentModeOf cfg` returns the active inline comment rule. *)
  val inlineCommentModeOf : config -> inline_comment_mode

  (* `delimitersOf cfg` returns active key-value delimiter characters. *)
  val delimitersOf : config -> char list

  (* `sectionSyntaxOf cfg` returns the active section header grammar. *)
  val sectionSyntaxOf : config -> section_syntax

  (* `sectionCaseOf cfg` returns the section name case-folding policy. *)
  val sectionCaseOf : config -> case_mode

  (* `subsectionCaseOf cfg` returns the subsection name case-folding policy. *)
  val subsectionCaseOf : config -> case_mode

  (* `keyCaseOf cfg` returns the key name case-folding policy. *)
  val keyCaseOf : config -> case_mode

  (* `sectionDupPolicyOf cfg` returns the duplicate section policy. *)
  val sectionDupPolicyOf : config -> section_dup_policy

  (* `keyDupPolicyOf cfg` returns the duplicate key policy. *)
  val keyDupPolicyOf : config -> key_dup_policy

  (* `allowRootKeysOf cfg` is `true` iff entries before the first section are allowed. *)
  val allowRootKeysOf : config -> bool

  (* `valuelessPolicyOf cfg` returns the bare valueless-key policy. *)
  val valuelessPolicyOf : config -> valueless_policy

  (* `quoteModeOf cfg` returns the active value quoting/escape mode. *)
  val quoteModeOf : config -> quote_mode

  (* `multilineModeOf cfg` returns the active multi-line continuation mode. *)
  val multilineModeOf : config -> multiline_mode

  (* `interpolationOf cfg` returns the active variable interpolation mode. *)
  val interpolationOf : config -> interpolation_mode

  (* `defaultSectionOf cfg` returns the fallback `[DEFAULT]` section name, if enabled. *)
  val defaultSectionOf : config -> string option

  (* `arrayKeysOf cfg` is `true` iff PHP `key[]` / `key[sub]` syntax is enabled. *)
  val arrayKeysOf : config -> bool

  (* `encodingOf cfg` returns the explicit input encoding override, if set. *)
  val encodingOf : config -> Encoding.scheme option

  (* `allowBomOf cfg` is `true` iff leading BOMs are accepted. *)
  val allowBomOf : config -> bool

  (* `reportCommentsOf cfg` is `true` iff `IniStream` emits `Comment`/`BlankLine`. *)
  val reportCommentsOf : config -> bool

  (* `sourceNameOf cfg` returns the source label attached to spans, if any. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` returns the active resource bounds of `cfg`. *)
  val limitsOf : config -> limits
end
