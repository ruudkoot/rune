# signature MD_CONFIG

[Markdown](../README.md) &rsaquo; Text and terminals &rsaquo; **MD_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/markdown/md\_config\_sig.sml](../../../../lib/markdown/md_config_sig.sml) |

## Synopsis

```sml
signature MD_CONFIG
structure MdConfig :> MD_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MdConfig`](../str/MdConfig.md) |  | [lib/markdown/md\_config.sml](../../../../lib/markdown/md_config.sml) |

Forward-compatible configuration, extension toggles, HTML/Markdown output
options, and resource bounds for `lib/markdown`.

[`config`](#type-config) is abstract so future Markdown extensions or rendering options can
be added without breaking SML '97 callers.

## Contents

[Extension &amp; option modifiers](#extension--option-modifiers) &middot;
[Read-only accessors](#read-only-accessors)

## Interface

<pre>
signature MD_CONFIG =
sig
  datatype <a href="#type-heading_style">heading_style</a> =
      <a href="#con-atx">Atx</a>
    | <a href="#con-setext">Setext</a>
  datatype <a href="#type-bullet_char">bullet_char</a> =
      <a href="#con-dash">Dash</a>
    | <a href="#con-asterisk">Asterisk</a>
    | <a href="#con-plus">Plus</a>
  datatype <a href="#type-fence_char">fence_char</a> =
      <a href="#con-backtick">Backtick</a>
    | <a href="#con-tilde">Tilde</a>
  datatype <a href="#type-emphasis_char">emphasis_char</a> =
      <a href="#con-emasterisk">EmAsterisk</a>
    | <a href="#con-emunderscore">EmUnderscore</a>
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxdepth">maxDepth</a> : int option,
    <a href="#fld-limits.maxblocks">maxBlocks</a> : int option,
    <a href="#fld-limits.maxinlines">maxInlines</a> : int option,
    <a href="#fld-limits.maxlinkdefs">maxLinkDefs</a> : int option,
    <a href="#fld-limits.maxtablecols">maxTableCols</a> : int option,
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int option
  }
  type <a href="#type-html_config">html_config</a> = {
    <a href="#fld-html_config.unsafehtml">unsafeHtml</a> : bool,
    <a href="#fld-html_config.tagfilter">tagFilter</a> : bool,
    <a href="#fld-html_config.xhtml">xhtml</a> : bool,
    <a href="#fld-html_config.headingids">headingIds</a> : bool,
    <a href="#fld-html_config.softbreak">softBreak</a> : string,
    <a href="#fld-html_config.hardbreak">hardBreak</a> : string
  }
  type <a href="#type-emit_config">emit_config</a> = {
    <a href="#fld-emit_config.width">width</a> : int,
    <a href="#fld-emit_config.headingstyle">headingStyle</a> : heading_style,
    <a href="#fld-emit_config.bullet">bullet</a> : bullet_char,
    <a href="#fld-emit_config.fence">fence</a> : fence_char,
    <a href="#fld-emit_config.emphasis">emphasis</a> : emphasis_char,
    <a href="#fld-emit_config.aligntables">alignTables</a> : bool,
    <a href="#fld-emit_config.lineending">lineEnding</a> : string
  }
  type <a href="#type-config">config</a>
  val <a href="#val-commonmark">commonmark</a> : config
  val <a href="#val-gfm">gfm</a> : config
  val <a href="#val-default">default</a> : config
  val <a href="#val-full">full</a> : config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-commonmarkhtml">commonmarkHtml</a> : html_config
  val <a href="#val-gfmhtml">gfmHtml</a> : html_config
  val <a href="#val-safehtml">safeHtml</a> : html_config
  val <a href="#val-defaultemit">defaultEmit</a> : emit_config
  val <a href="#val-withtables">withTables</a> : bool -&gt; config -&gt; config
  val <a href="#val-withstrikethrough">withStrikethrough</a> : bool -&gt; config -&gt; config
  val <a href="#val-withtasklists">withTaskLists</a> : bool -&gt; config -&gt; config
  val <a href="#val-withautolinks">withAutolinks</a> : bool -&gt; config -&gt; config
  val <a href="#val-withtagfilter">withTagFilter</a> : bool -&gt; config -&gt; config
  val <a href="#val-withfrontmatter">withFrontmatter</a> : bool -&gt; config -&gt; config
  val <a href="#val-withfootnotes">withFootnotes</a> : bool -&gt; config -&gt; config
  val <a href="#val-withheadingids">withHeadingIds</a> : bool -&gt; config -&gt; config
  val <a href="#val-withmath">withMath</a> : bool -&gt; config -&gt; config
  val <a href="#val-withalerts">withAlerts</a> : bool -&gt; config -&gt; config
  val <a href="#val-withsmartpunct">withSmartPunct</a> : bool -&gt; config -&gt; config
  val <a href="#val-withdeflists">withDefLists</a> : bool -&gt; config -&gt; config
  val <a href="#val-withsourcename">withSourceName</a> : string option -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-tablesof">tablesOf</a> : config -&gt; bool
  val <a href="#val-strikethroughof">strikethroughOf</a> : config -&gt; bool
  val <a href="#val-tasklistsof">taskListsOf</a> : config -&gt; bool
  val <a href="#val-autolinksof">autolinksOf</a> : config -&gt; bool
  val <a href="#val-tagfilterof">tagFilterOf</a> : config -&gt; bool
  val <a href="#val-frontmatterof">frontmatterOf</a> : config -&gt; bool
  val <a href="#val-footnotesof">footnotesOf</a> : config -&gt; bool
  val <a href="#val-headingidsof">headingIdsOf</a> : config -&gt; bool
  val <a href="#val-mathof">mathOf</a> : config -&gt; bool
  val <a href="#val-alertsof">alertsOf</a> : config -&gt; bool
  val <a href="#val-smartpunctof">smartPunctOf</a> : config -&gt; bool
  val <a href="#val-deflistsof">defListsOf</a> : config -&gt; bool
  val <a href="#val-sourcenameof">sourceNameOf</a> : config -&gt; string option
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
end
</pre>

### <a name="type-heading_style"></a>`heading_style`

```sml
datatype heading_style =
    Atx
  | Setext
```

Preferred heading syntax when serializing Markdown.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-atx"></a>`Atx` |  |  |
| <a name="con-setext"></a>`Setext` |  |  |

### <a name="type-bullet_char"></a>`bullet_char`

```sml
datatype bullet_char =
    Dash
  | Asterisk
  | Plus
```

Preferred bullet marker when serializing unordered lists.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dash"></a>`Dash` |  |  |
| <a name="con-asterisk"></a>`Asterisk` |  |  |
| <a name="con-plus"></a>`Plus` |  |  |

### <a name="type-fence_char"></a>`fence_char`

```sml
datatype fence_char =
    Backtick
  | Tilde
```

Preferred fence character when serializing fenced code blocks.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-backtick"></a>`Backtick` |  |  |
| <a name="con-tilde"></a>`Tilde` |  |  |

### <a name="type-emphasis_char"></a>`emphasis_char`

```sml
datatype emphasis_char =
    EmAsterisk
  | EmUnderscore
```

Preferred emphasis delimiter when serializing Markdown.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-emasterisk"></a>`EmAsterisk` |  |  |
| <a name="con-emunderscore"></a>`EmUnderscore` |  |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxDepth : int option,
  maxBlocks : int option,
  maxInlines : int option,
  maxLinkDefs : int option,
  maxTableCols : int option,
  maxInputBytes : int option
}
```

Configurable DoS and memory-safety resource bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int option` |  |
| <a name="fld-limits.maxblocks"></a>`maxBlocks` | `int option` |  |
| <a name="fld-limits.maxinlines"></a>`maxInlines` | `int option` |  |
| <a name="fld-limits.maxlinkdefs"></a>`maxLinkDefs` | `int option` |  |
| <a name="fld-limits.maxtablecols"></a>`maxTableCols` | `int option` |  |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int option` |  |

### <a name="type-html_config"></a>`html_config`

```sml
type html_config = {
  unsafeHtml : bool,
  tagFilter : bool,
  xhtml : bool,
  headingIds : bool,
  softBreak : string,
  hardBreak : string
}
```

Options controlling CommonMark / GFM HTML rendering.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-html_config.unsafehtml"></a>`unsafeHtml` | `bool` |  |
| <a name="fld-html_config.tagfilter"></a>`tagFilter` | `bool` |  |
| <a name="fld-html_config.xhtml"></a>`xhtml` | `bool` |  |
| <a name="fld-html_config.headingids"></a>`headingIds` | `bool` |  |
| <a name="fld-html_config.softbreak"></a>`softBreak` | `string` |  |
| <a name="fld-html_config.hardbreak"></a>`hardBreak` | `string` |  |

### <a name="type-emit_config"></a>`emit_config`

```sml
type emit_config = {
  width : int,
  headingStyle : heading_style,
  bullet : bullet_char,
  fence : fence_char,
  emphasis : emphasis_char,
  alignTables : bool,
  lineEnding : string
}
```

Options controlling Markdown serialization ([`Md.encodeWith`](../sig/MD.md#val-encodewith)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-emit_config.width"></a>`width` | `int` |  |
| <a name="fld-emit_config.headingstyle"></a>`headingStyle` | `heading_style` |  |
| <a name="fld-emit_config.bullet"></a>`bullet` | `bullet_char` |  |
| <a name="fld-emit_config.fence"></a>`fence` | `fence_char` |  |
| <a name="fld-emit_config.emphasis"></a>`emphasis` | `emphasis_char` |  |
| <a name="fld-emit_config.aligntables"></a>`alignTables` | `bool` |  |
| <a name="fld-emit_config.lineending"></a>`lineEnding` | `string` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

Abstract parser and extension configuration.

### <a name="val-commonmark"></a>`commonmark`

```sml
val commonmark : config
```

Strict CommonMark 0.31.2 configuration (all GFM and extra extensions off).

### <a name="val-gfm"></a>`gfm`

```sml
val gfm : config
```

Default GitHub Flavored Markdown 0.29.0-gfm.13 preset.

Enables tables, strikethrough, task lists, extended autolinks, and GFM
tagfilter while keeping extra extensions opt-in.

### <a name="val-default"></a>`default`

```sml
val default : config
```

Alias for [`gfm`](#val-gfm) (default configuration).

### <a name="val-full"></a>`full`

```sml
val full : config
```

Full modern Markdown preset (GFM 0.29 plus YAML/TOML/JSON frontmatter,
footnotes, heading IDs, math, GitHub alerts, smart punctuation, and
definition lists).

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe default resource bounds preventing pathological nesting and floods.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Unbounded limits for trusted large streaming inputs ([`MdStream`](../str/MdStream.md)).

### <a name="val-commonmarkhtml"></a>`commonmarkHtml`

```sml
val commonmarkHtml : html_config
```

Strict CommonMark 0.31.2 HTML options (`unsafeHtml = true`,
`tagFilter = false`, `headingIds = false`).

### <a name="val-gfmhtml"></a>`gfmHtml`

```sml
val gfmHtml : html_config
```

Default GFM 0.29 HTML options (`unsafeHtml = true`, `tagFilter = true`,
`headingIds = false`).

### <a name="val-safehtml"></a>`safeHtml`

```sml
val safeHtml : html_config
```

Safe default HTML options (`unsafeHtml = false`, `tagFilter = true`,
`headingIds = true`).

### <a name="val-defaultemit"></a>`defaultEmit`

```sml
val defaultEmit : emit_config
```

Default Markdown serialization options (`width = 80`, [`Atx`](#con-atx), [`Dash`](#con-dash),
[`Backtick`](#con-backtick), [`EmAsterisk`](#con-emasterisk), `alignTables = true`, LF).

## Extension &amp; option modifiers

### <a name="val-withtables"></a>`withTables`

```sml
val withTables : bool -> config -> config
```

`withTables b cfg` enables or disables GFM pipe tables.

### <a name="val-withstrikethrough"></a>`withStrikethrough`

```sml
val withStrikethrough : bool -> config -> config
```

`withStrikethrough b cfg` enables or disables GFM `~`/`~~` strikethrough.

### <a name="val-withtasklists"></a>`withTaskLists`

```sml
val withTaskLists : bool -> config -> config
```

`withTaskLists b cfg` enables or disables GFM `- [ ]`/`- [x]` task items.

### <a name="val-withautolinks"></a>`withAutolinks`

```sml
val withAutolinks : bool -> config -> config
```

`withAutolinks b cfg` enables or disables GFM extended autolinks.

### <a name="val-withtagfilter"></a>`withTagFilter`

```sml
val withTagFilter : bool -> config -> config
```

`withTagFilter b cfg` enables or disables GFM disallowed raw-HTML filtering.

### <a name="val-withfrontmatter"></a>`withFrontmatter`

```sml
val withFrontmatter : bool -> config -> config
```

`withFrontmatter b cfg` enables or disables YAML/TOML/JSON frontmatter.

### <a name="val-withfootnotes"></a>`withFootnotes`

```sml
val withFootnotes : bool -> config -> config
```

`withFootnotes b cfg` enables or disables `[^id]` footnotes.

### <a name="val-withheadingids"></a>`withHeadingIds`

```sml
val withHeadingIds : bool -> config -> config
```

`withHeadingIds b cfg` enables or disables `{#id}` and auto-slug heading IDs.

### <a name="val-withmath"></a>`withMath`

```sml
val withMath : bool -> config -> config
```

`withMath b cfg` enables or disables `$inline$` and `$$display$$` math.

### <a name="val-withalerts"></a>`withAlerts`

```sml
val withAlerts : bool -> config -> config
```

`withAlerts b cfg` enables or disables GitHub `> [!NOTE]` callout blocks.

### <a name="val-withsmartpunct"></a>`withSmartPunct`

```sml
val withSmartPunct : bool -> config -> config
```

`withSmartPunct b cfg` enables or disables smart dashes, ellipses, and quotes.

### <a name="val-withdeflists"></a>`withDefLists`

```sml
val withDefLists : bool -> config -> config
```

`withDefLists b cfg` enables or disables `Term\n: Definition` lists.

### <a name="val-withsourcename"></a>`withSourceName`

```sml
val withSourceName : string option -> config -> config
```

`withSourceName name cfg` attaches a file or stream name to all spans.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits lim cfg` sets parser resource bounds.

## Read-only accessors

### <a name="val-tablesof"></a>`tablesOf`

```sml
val tablesOf : config -> bool
```

`tablesOf cfg` is `true` iff GFM tables are enabled.

**Example** `MdConfig.tablesOf MdConfig.gfm andalso not (MdConfig.tablesOf MdConfig.commonmark)`

### <a name="val-strikethroughof"></a>`strikethroughOf`

```sml
val strikethroughOf : config -> bool
```

`strikethroughOf cfg` is `true` iff GFM strikethrough is enabled.

### <a name="val-tasklistsof"></a>`taskListsOf`

```sml
val taskListsOf : config -> bool
```

`taskListsOf cfg` is `true` iff GFM task list items are enabled.

### <a name="val-autolinksof"></a>`autolinksOf`

```sml
val autolinksOf : config -> bool
```

`autolinksOf cfg` is `true` iff GFM extended autolinks are enabled.

### <a name="val-tagfilterof"></a>`tagFilterOf`

```sml
val tagFilterOf : config -> bool
```

`tagFilterOf cfg` is `true` iff GFM raw-HTML tagfilter is enabled.

### <a name="val-frontmatterof"></a>`frontmatterOf`

```sml
val frontmatterOf : config -> bool
```

`frontmatterOf cfg` is `true` iff YAML/TOML/JSON frontmatter is enabled.

### <a name="val-footnotesof"></a>`footnotesOf`

```sml
val footnotesOf : config -> bool
```

`footnotesOf cfg` is `true` iff footnotes are enabled.

### <a name="val-headingidsof"></a>`headingIdsOf`

```sml
val headingIdsOf : config -> bool
```

`headingIdsOf cfg` is `true` iff heading IDs/slugs are enabled.

### <a name="val-mathof"></a>`mathOf`

```sml
val mathOf : config -> bool
```

`mathOf cfg` is `true` iff `$...$` / `$$...$$` math is enabled.

### <a name="val-alertsof"></a>`alertsOf`

```sml
val alertsOf : config -> bool
```

`alertsOf cfg` is `true` iff GitHub callout alerts are enabled.

### <a name="val-smartpunctof"></a>`smartPunctOf`

```sml
val smartPunctOf : config -> bool
```

`smartPunctOf cfg` is `true` iff smart punctuation is enabled.

### <a name="val-deflistsof"></a>`defListsOf`

```sml
val defListsOf : config -> bool
```

`defListsOf cfg` is `true` iff definition lists are enabled.

### <a name="val-sourcenameof"></a>`sourceNameOf`

```sml
val sourceNameOf : config -> string option
```

`sourceNameOf cfg` returns the source name attached to spans, if any.

### <a name="val-limitsof"></a>`limitsOf`

```sml
val limitsOf : config -> limits
```

`limitsOf cfg` returns the active resource limits of `cfg`.

---

<sub>Generated by runedoc from lib/markdown/md\_config\_sig.sml; do not edit.</sub>
