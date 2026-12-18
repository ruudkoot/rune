(* Forward-compatible configuration, extension toggles, HTML/Markdown output
   options, and resource bounds for `lib/markdown`.

   `config` is abstract so future Markdown extensions or rendering options can
   be added without breaking SML '97 callers.

   Area: Text and terminals *)
signature MD_CONFIG =
sig
  (* Preferred heading syntax when serializing Markdown. *)
  datatype heading_style =
      Atx
    | Setext

  (* Preferred bullet marker when serializing unordered lists. *)
  datatype bullet_char =
      Dash
    | Asterisk
    | Plus

  (* Preferred fence character when serializing fenced code blocks. *)
  datatype fence_char =
      Backtick
    | Tilde

  (* Preferred emphasis delimiter when serializing Markdown. *)
  datatype emphasis_char =
      EmAsterisk
    | EmUnderscore

  (* Configurable DoS and memory-safety resource bounds. *)
  type limits = {
    maxDepth : int option,
    maxBlocks : int option,
    maxInlines : int option,
    maxLinkDefs : int option,
    maxTableCols : int option,
    maxInputBytes : int option
  }

  (* Options controlling CommonMark / GFM HTML rendering. *)
  type html_config = {
    unsafeHtml : bool,
    tagFilter : bool,
    xhtml : bool,
    headingIds : bool,
    softBreak : string,
    hardBreak : string
  }

  (* Options controlling Markdown serialization (`Md.encodeWith`). *)
  type emit_config = {
    width : int,
    headingStyle : heading_style,
    bullet : bullet_char,
    fence : fence_char,
    emphasis : emphasis_char,
    alignTables : bool,
    lineEnding : string
  }

  (* Abstract parser and extension configuration. *)
  type config

  (* Strict CommonMark 0.31.2 configuration (all GFM and extra extensions off). *)
  val commonmark : config

  (* Default GitHub Flavored Markdown 0.29.0-gfm.13 preset.

     Enables tables, strikethrough, task lists, extended autolinks, and GFM
     tagfilter while keeping extra extensions opt-in. *)
  val gfm : config

  (* Alias for `gfm` (default configuration). *)
  val default : config

  (* Full modern Markdown preset (GFM 0.29 plus YAML/TOML/JSON frontmatter,
     footnotes, heading IDs, math, GitHub alerts, smart punctuation, and
     definition lists). *)
  val full : config

  (* Safe default resource bounds preventing pathological nesting and floods. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`MdStream`). *)
  val unlimited : limits

  (* Strict CommonMark 0.31.2 HTML options (`unsafeHtml = true`,
     `tagFilter = false`, `headingIds = false`). *)
  val commonmarkHtml : html_config

  (* Default GFM 0.29 HTML options (`unsafeHtml = true`, `tagFilter = true`,
     `headingIds = false`). *)
  val gfmHtml : html_config

  (* Safe default HTML options (`unsafeHtml = false`, `tagFilter = true`,
     `headingIds = true`). *)
  val safeHtml : html_config

  (* Default Markdown serialization options (`width = 80`, `Atx`, `Dash`,
     `Backtick`, `EmAsterisk`, `alignTables = true`, LF). *)
  val defaultEmit : emit_config

  (* ---- Extension & option modifiers ---- *)

  (* `withTables b cfg` enables or disables GFM pipe tables. *)
  val withTables : bool -> config -> config

  (* `withStrikethrough b cfg` enables or disables GFM `~`/`~~` strikethrough. *)
  val withStrikethrough : bool -> config -> config

  (* `withTaskLists b cfg` enables or disables GFM `- [ ]`/`- [x]` task items. *)
  val withTaskLists : bool -> config -> config

  (* `withAutolinks b cfg` enables or disables GFM extended autolinks. *)
  val withAutolinks : bool -> config -> config

  (* `withTagFilter b cfg` enables or disables GFM disallowed raw-HTML filtering. *)
  val withTagFilter : bool -> config -> config

  (* `withFrontmatter b cfg` enables or disables YAML/TOML/JSON frontmatter. *)
  val withFrontmatter : bool -> config -> config

  (* `withFootnotes b cfg` enables or disables `[^id]` footnotes. *)
  val withFootnotes : bool -> config -> config

  (* `withHeadingIds b cfg` enables or disables `{#id}` and auto-slug heading IDs. *)
  val withHeadingIds : bool -> config -> config

  (* `withMath b cfg` enables or disables `$inline$` and `$$display$$` math. *)
  val withMath : bool -> config -> config

  (* `withAlerts b cfg` enables or disables GitHub `> [!NOTE]` callout blocks. *)
  val withAlerts : bool -> config -> config

  (* `withSmartPunct b cfg` enables or disables smart dashes, ellipses, and quotes. *)
  val withSmartPunct : bool -> config -> config

  (* `withDefLists b cfg` enables or disables `Term\n: Definition` lists. *)
  val withDefLists : bool -> config -> config

  (* `withSourceName name cfg` attaches a file or stream name to all spans. *)
  val withSourceName : string option -> config -> config

  (* `withLimits lim cfg` sets parser resource bounds. *)
  val withLimits : limits -> config -> config

  (* ---- Read-only accessors ---- *)

  (* `tablesOf cfg` is `true` iff GFM tables are enabled.

     Example: `MdConfig.tablesOf MdConfig.gfm andalso not (MdConfig.tablesOf MdConfig.commonmark)` *)
  val tablesOf : config -> bool

  (* `strikethroughOf cfg` is `true` iff GFM strikethrough is enabled. *)
  val strikethroughOf : config -> bool

  (* `taskListsOf cfg` is `true` iff GFM task list items are enabled. *)
  val taskListsOf : config -> bool

  (* `autolinksOf cfg` is `true` iff GFM extended autolinks are enabled. *)
  val autolinksOf : config -> bool

  (* `tagFilterOf cfg` is `true` iff GFM raw-HTML tagfilter is enabled. *)
  val tagFilterOf : config -> bool

  (* `frontmatterOf cfg` is `true` iff YAML/TOML/JSON frontmatter is enabled. *)
  val frontmatterOf : config -> bool

  (* `footnotesOf cfg` is `true` iff footnotes are enabled. *)
  val footnotesOf : config -> bool

  (* `headingIdsOf cfg` is `true` iff heading IDs/slugs are enabled. *)
  val headingIdsOf : config -> bool

  (* `mathOf cfg` is `true` iff `$...$` / `$$...$$` math is enabled. *)
  val mathOf : config -> bool

  (* `alertsOf cfg` is `true` iff GitHub callout alerts are enabled. *)
  val alertsOf : config -> bool

  (* `smartPunctOf cfg` is `true` iff smart punctuation is enabled. *)
  val smartPunctOf : config -> bool

  (* `defListsOf cfg` is `true` iff definition lists are enabled. *)
  val defListsOf : config -> bool

  (* `sourceNameOf cfg` returns the source name attached to spans, if any. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` returns the active resource limits of `cfg`. *)
  val limitsOf : config -> limits
end
