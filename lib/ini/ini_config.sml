(* Multi-dialect INI configuration presets, emission options, and resource
   bounds (docs/plans/lib/ini.md, M1). *)

(* Implements: INI_CONFIG *)
structure IniConfig :> INI_CONFIG =
struct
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

  datatype case_mode =
      CaseSensitive
    | AsciiCaseInsensitive
    | UnicodeCaseFold

  datatype section_syntax =
      SimpleSection
    | GitSubsection
    | EditorConfigGlob
    | FreedesktopGroup

  datatype inline_comment_mode =
      NoInlineComments
    | InlineAfterSpace
    | InlineUnquoted

  datatype multiline_mode =
      NoMultiline
    | IndentContinuation of {allowEmptyLines : bool}
    | BackslashContinuation of {joinWith : string, skipComments : bool}
    | QuotedMultiline

  datatype quote_mode =
      RawValue
    | StripOuterQuotes
    | StandardQuoted
    | GitQuoted
    | FreedesktopEscape

  datatype section_dup_policy =
      MergeSections
    | ErrorDuplicateSection
    | KeepLastSection
    | KeepFirstSection

  datatype key_dup_policy =
      KeepAll
    | KeepLast
    | KeepFirst
    | ErrorDuplicateKey
    | SystemdResetOnEmpty

  datatype valueless_policy =
      RejectValueless
    | ValuelessAsNone
    | ValuelessAsTrue
    | ValuelessAsEmpty

  datatype interpolation_mode =
      NoInterpolation
    | BasicInterpolation
    | ExtendedInterpolation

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

  type config = {
    dialect : dialect,
    commentPrefixes : char list,
    inlineCommentPrefixes : char list,
    inlineCommentMode : inline_comment_mode,
    delimiters : char list,
    sectionSyntax : section_syntax,
    sectionCase : case_mode,
    subsectionCase : case_mode,
    keyCase : case_mode,
    sectionDupPolicy : section_dup_policy,
    keyDupPolicy : key_dup_policy,
    allowRootKeys : bool,
    valuelessPolicy : valueless_policy,
    quoteMode : quote_mode,
    multilineMode : multiline_mode,
    interpolation : interpolation_mode,
    defaultSection : string option,
    arrayKeys : bool,
    encoding : Encoding.scheme option,
    allowBom : bool,
    reportComments : bool,
    sourceName : string option,
    limits : limits
  }

  val defaultLimits : limits = {
    maxInputBytes = SOME (64 * 1024 * 1024),
    maxLineBytes = SOME (1024 * 1024),
    maxValueBytes = SOME (4 * 1024 * 1024),
    maxContinuationLines = SOME 10000,
    maxSections = SOME 100000,
    maxEntries = SOME 1000000,
    maxInterpolationDepth = SOME 10,
    maxExpandedBytes = SOME (1024 * 1024)
  }

  val unlimited : limits = {
    maxInputBytes = NONE,
    maxLineBytes = NONE,
    maxValueBytes = NONE,
    maxContinuationLines = NONE,
    maxSections = NONE,
    maxEntries = NONE,
    maxInterpolationDepth = SOME 10,
    maxExpandedBytes = NONE
  }

  val standard : config = {
    dialect = Standard,
    commentPrefixes = [#"#", #";"],
    inlineCommentPrefixes = [#"#", #";"],
    inlineCommentMode = NoInlineComments,
    delimiters = [#"="],
    sectionSyntax = SimpleSection,
    sectionCase = CaseSensitive,
    subsectionCase = CaseSensitive,
    keyCase = CaseSensitive,
    sectionDupPolicy = MergeSections,
    keyDupPolicy = KeepAll,
    allowRootKeys = true,
    valuelessPolicy = RejectValueless,
    quoteMode = RawValue,
    multilineMode = NoMultiline,
    interpolation = NoInterpolation,
    defaultSection = NONE,
    arrayKeys = false,
    encoding = NONE,
    allowBom = true,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val default : config = standard

  val strict : config = {
    dialect = Strict,
    commentPrefixes = [#"#", #";"],
    inlineCommentPrefixes = [],
    inlineCommentMode = NoInlineComments,
    delimiters = [#"="],
    sectionSyntax = SimpleSection,
    sectionCase = CaseSensitive,
    subsectionCase = CaseSensitive,
    keyCase = CaseSensitive,
    sectionDupPolicy = ErrorDuplicateSection,
    keyDupPolicy = ErrorDuplicateKey,
    allowRootKeys = true,
    valuelessPolicy = RejectValueless,
    quoteMode = StandardQuoted,
    multilineMode = NoMultiline,
    interpolation = NoInterpolation,
    defaultSection = NONE,
    arrayKeys = false,
    encoding = SOME Encoding.Utf8,
    allowBom = false,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val python : config = {
    dialect = Python,
    commentPrefixes = [#"#", #";"],
    inlineCommentPrefixes = [],
    inlineCommentMode = NoInlineComments,
    delimiters = [#"=", #":"],
    sectionSyntax = SimpleSection,
    sectionCase = CaseSensitive,
    subsectionCase = CaseSensitive,
    keyCase = AsciiCaseInsensitive,
    sectionDupPolicy = ErrorDuplicateSection,
    keyDupPolicy = ErrorDuplicateKey,
    allowRootKeys = false,
    valuelessPolicy = RejectValueless,
    quoteMode = RawValue,
    multilineMode = IndentContinuation {allowEmptyLines = true},
    interpolation = BasicInterpolation,
    defaultSection = SOME "DEFAULT",
    arrayKeys = false,
    encoding = NONE,
    allowBom = true,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val git : config = {
    dialect = Git,
    commentPrefixes = [#"#", #";"],
    inlineCommentPrefixes = [#"#", #";"],
    inlineCommentMode = InlineUnquoted,
    delimiters = [#"="],
    sectionSyntax = GitSubsection,
    sectionCase = AsciiCaseInsensitive,
    subsectionCase = CaseSensitive,
    keyCase = AsciiCaseInsensitive,
    sectionDupPolicy = MergeSections,
    keyDupPolicy = KeepAll,
    allowRootKeys = false,
    valuelessPolicy = ValuelessAsTrue,
    quoteMode = GitQuoted,
    multilineMode = BackslashContinuation {joinWith = "", skipComments = false},
    interpolation = NoInterpolation,
    defaultSection = NONE,
    arrayKeys = false,
    encoding = NONE,
    allowBom = true,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val freedesktop : config = {
    dialect = Freedesktop,
    commentPrefixes = [#"#"],
    inlineCommentPrefixes = [],
    inlineCommentMode = NoInlineComments,
    delimiters = [#"="],
    sectionSyntax = FreedesktopGroup,
    sectionCase = CaseSensitive,
    subsectionCase = CaseSensitive,
    keyCase = CaseSensitive,
    sectionDupPolicy = ErrorDuplicateSection,
    keyDupPolicy = ErrorDuplicateKey,
    allowRootKeys = false,
    valuelessPolicy = RejectValueless,
    quoteMode = FreedesktopEscape,
    multilineMode = NoMultiline,
    interpolation = NoInterpolation,
    defaultSection = NONE,
    arrayKeys = false,
    encoding = SOME Encoding.Utf8,
    allowBom = false,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val systemd : config = {
    dialect = Systemd,
    commentPrefixes = [#"#", #";"],
    inlineCommentPrefixes = [],
    inlineCommentMode = NoInlineComments,
    delimiters = [#"="],
    sectionSyntax = SimpleSection,
    sectionCase = CaseSensitive,
    subsectionCase = CaseSensitive,
    keyCase = CaseSensitive,
    sectionDupPolicy = MergeSections,
    keyDupPolicy = SystemdResetOnEmpty,
    allowRootKeys = false,
    valuelessPolicy = RejectValueless,
    quoteMode = RawValue,
    multilineMode = BackslashContinuation {joinWith = " ", skipComments = true},
    interpolation = NoInterpolation,
    defaultSection = NONE,
    arrayKeys = false,
    encoding = NONE,
    allowBom = true,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val php : config = {
    dialect = Php,
    commentPrefixes = [#";"],
    inlineCommentPrefixes = [#";"],
    inlineCommentMode = InlineUnquoted,
    delimiters = [#"="],
    sectionSyntax = SimpleSection,
    sectionCase = CaseSensitive,
    subsectionCase = CaseSensitive,
    keyCase = CaseSensitive,
    sectionDupPolicy = MergeSections,
    keyDupPolicy = KeepAll,
    allowRootKeys = true,
    valuelessPolicy = RejectValueless,
    quoteMode = StandardQuoted,
    multilineMode = QuotedMultiline,
    interpolation = NoInterpolation,
    defaultSection = NONE,
    arrayKeys = true,
    encoding = NONE,
    allowBom = true,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val windows : config = {
    dialect = Windows,
    commentPrefixes = [#";"],
    inlineCommentPrefixes = [],
    inlineCommentMode = NoInlineComments,
    delimiters = [#"="],
    sectionSyntax = SimpleSection,
    sectionCase = AsciiCaseInsensitive,
    subsectionCase = AsciiCaseInsensitive,
    keyCase = AsciiCaseInsensitive,
    sectionDupPolicy = MergeSections,
    keyDupPolicy = KeepLast,
    allowRootKeys = true,
    valuelessPolicy = RejectValueless,
    quoteMode = StripOuterQuotes,
    multilineMode = NoMultiline,
    interpolation = NoInterpolation,
    defaultSection = NONE,
    arrayKeys = false,
    encoding = NONE,
    allowBom = true,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val editorconfig : config = {
    dialect = EditorConfig,
    commentPrefixes = [#"#", #";"],
    inlineCommentPrefixes = [],
    inlineCommentMode = NoInlineComments,
    delimiters = [#"="],
    sectionSyntax = EditorConfigGlob,
    sectionCase = CaseSensitive,
    subsectionCase = CaseSensitive,
    keyCase = AsciiCaseInsensitive,
    sectionDupPolicy = MergeSections,
    keyDupPolicy = KeepLast,
    allowRootKeys = true,
    valuelessPolicy = RejectValueless,
    quoteMode = RawValue,
    multilineMode = NoMultiline,
    interpolation = NoInterpolation,
    defaultSection = NONE,
    arrayKeys = false,
    encoding = NONE,
    allowBom = true,
    reportComments = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  fun preset d =
    case d of
      Standard => standard
    | Strict => strict
    | Python => python
    | Git => git
    | Freedesktop => freedesktop
    | Systemd => systemd
    | Php => php
    | Windows => windows
    | EditorConfig => editorconfig

  val defaultEmit : emit_config = {
    dialect = Standard,
    delimiter = #"=",
    spaceAroundDelimiter = true,
    indent = "",
    commentPrefix = #"#",
    blankLineBetweenSections = true,
    sortSections = false,
    sortKeys = false,
    quoteValues = false,
    lineEnding = "\n",
    encoding = Encoding.Utf8,
    emitBom = false
  }

  fun emitFor d =
    case d of
      Standard => defaultEmit
    | Strict => {
        dialect = Strict, delimiter = #"=", spaceAroundDelimiter = true,
        indent = "", commentPrefix = #"#", blankLineBetweenSections = true,
        sortSections = false, sortKeys = false, quoteValues = false,
        lineEnding = "\n", encoding = Encoding.Utf8, emitBom = false
      }
    | Python => {
        dialect = Python, delimiter = #"=", spaceAroundDelimiter = true,
        indent = "", commentPrefix = #"#", blankLineBetweenSections = true,
        sortSections = false, sortKeys = false, quoteValues = false,
        lineEnding = "\n", encoding = Encoding.Utf8, emitBom = false
      }
    | Git => {
        dialect = Git, delimiter = #"=", spaceAroundDelimiter = true,
        indent = "\t", commentPrefix = #"#", blankLineBetweenSections = false,
        sortSections = false, sortKeys = false, quoteValues = false,
        lineEnding = "\n", encoding = Encoding.Utf8, emitBom = false
      }
    | Freedesktop => {
        dialect = Freedesktop, delimiter = #"=", spaceAroundDelimiter = false,
        indent = "", commentPrefix = #"#", blankLineBetweenSections = true,
        sortSections = false, sortKeys = false, quoteValues = false,
        lineEnding = "\n", encoding = Encoding.Utf8, emitBom = false
      }
    | Systemd => {
        dialect = Systemd, delimiter = #"=", spaceAroundDelimiter = false,
        indent = "", commentPrefix = #"#", blankLineBetweenSections = true,
        sortSections = false, sortKeys = false, quoteValues = false,
        lineEnding = "\n", encoding = Encoding.Utf8, emitBom = false
      }
    | Php => {
        dialect = Php, delimiter = #"=", spaceAroundDelimiter = true,
        indent = "", commentPrefix = #";", blankLineBetweenSections = true,
        sortSections = false, sortKeys = false, quoteValues = false,
        lineEnding = "\n", encoding = Encoding.Utf8, emitBom = false
      }
    | Windows => {
        dialect = Windows, delimiter = #"=", spaceAroundDelimiter = false,
        indent = "", commentPrefix = #";", blankLineBetweenSections = true,
        sortSections = false, sortKeys = false, quoteValues = false,
        lineEnding = "\r\n", encoding = Encoding.Utf8, emitBom = false
      }
    | EditorConfig => {
        dialect = EditorConfig, delimiter = #"=", spaceAroundDelimiter = true,
        indent = "", commentPrefix = #"#", blankLineBetweenSections = true,
        sortSections = false, sortKeys = false, quoteValues = false,
        lineEnding = "\n", encoding = Encoding.Utf8, emitBom = false
      }

  fun withCommentPrefixes v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = v,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withInlineCommentPrefixes v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = v, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withInlineCommentMode v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = v,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withDelimiters v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = v, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withSectionSyntax v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = v,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withSectionCase v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = v, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withSubsectionCase v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = v, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withKeyCase v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = v,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withSectionDupPolicy v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = v, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withKeyDupPolicy v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = v,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withAllowRootKeys v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = v, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withValuelessPolicy v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = v,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withQuoteMode v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = v, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withMultilineMode v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = v,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withInterpolation v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = v, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withDefaultSection v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = v,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withArrayKeys v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = v, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withEncoding v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = v, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withAllowBom v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = v,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = #limits c
  }

  fun withReportComments v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = v, sourceName = #sourceName c, limits = #limits c
  }

  fun withSourceName v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = v, limits = #limits c
  }

  fun withLimits v (c : config) : config = {
    dialect = #dialect c, commentPrefixes = #commentPrefixes c,
    inlineCommentPrefixes = #inlineCommentPrefixes c, inlineCommentMode = #inlineCommentMode c,
    delimiters = #delimiters c, sectionSyntax = #sectionSyntax c,
    sectionCase = #sectionCase c, subsectionCase = #subsectionCase c, keyCase = #keyCase c,
    sectionDupPolicy = #sectionDupPolicy c, keyDupPolicy = #keyDupPolicy c,
    allowRootKeys = #allowRootKeys c, valuelessPolicy = #valuelessPolicy c,
    quoteMode = #quoteMode c, multilineMode = #multilineMode c,
    interpolation = #interpolation c, defaultSection = #defaultSection c,
    arrayKeys = #arrayKeys c, encoding = #encoding c, allowBom = #allowBom c,
    reportComments = #reportComments c, sourceName = #sourceName c, limits = v
  }

  fun dialectOf (c : config) = #dialect c
  fun commentPrefixesOf (c : config) = #commentPrefixes c
  fun inlineCommentPrefixesOf (c : config) = #inlineCommentPrefixes c
  fun inlineCommentModeOf (c : config) = #inlineCommentMode c
  fun delimitersOf (c : config) = #delimiters c
  fun sectionSyntaxOf (c : config) = #sectionSyntax c
  fun sectionCaseOf (c : config) = #sectionCase c
  fun subsectionCaseOf (c : config) = #subsectionCase c
  fun keyCaseOf (c : config) = #keyCase c
  fun sectionDupPolicyOf (c : config) = #sectionDupPolicy c
  fun keyDupPolicyOf (c : config) = #keyDupPolicy c
  fun allowRootKeysOf (c : config) = #allowRootKeys c
  fun valuelessPolicyOf (c : config) = #valuelessPolicy c
  fun quoteModeOf (c : config) = #quoteMode c
  fun multilineModeOf (c : config) = #multilineMode c
  fun interpolationOf (c : config) = #interpolation c
  fun defaultSectionOf (c : config) = #defaultSection c
  fun arrayKeysOf (c : config) = #arrayKeys c
  fun encodingOf (c : config) = #encoding c
  fun allowBomOf (c : config) = #allowBom c
  fun reportCommentsOf (c : config) = #reportComments c
  fun sourceNameOf (c : config) = #sourceName c
  fun limitsOf (c : config) = #limits c
end
