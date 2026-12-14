(* Forward-compatible configuration and resource bounds for Markdown (M1). *)

(* Implements: MD_CONFIG *)
structure MdConfig :> MD_CONFIG =
struct
  datatype heading_style = Atx | Setext
  datatype bullet_char = Dash | Asterisk | Plus
  datatype fence_char = Backtick | Tilde
  datatype emphasis_char = EmAsterisk | EmUnderscore

  type limits = {
    maxDepth : int option,
    maxBlocks : int option,
    maxInlines : int option,
    maxLinkDefs : int option,
    maxTableCols : int option,
    maxInputBytes : int option
  }

  type html_config = {
    unsafeHtml : bool,
    tagFilter : bool,
    xhtml : bool,
    headingIds : bool,
    softBreak : string,
    hardBreak : string
  }

  type emit_config = {
    width : int,
    headingStyle : heading_style,
    bullet : bullet_char,
    fence : fence_char,
    emphasis : emphasis_char,
    alignTables : bool,
    lineEnding : string
  }

  type config = {
    tables : bool,
    strikethrough : bool,
    taskLists : bool,
    autolinks : bool,
    tagFilter : bool,
    frontmatter : bool,
    footnotes : bool,
    headingIds : bool,
    math : bool,
    alerts : bool,
    smartPunct : bool,
    defLists : bool,
    sourceName : string option,
    limits : limits
  }

  val defaultLimits : limits = {
    maxDepth = SOME 128,
    maxBlocks = SOME 200000,
    maxInlines = SOME 500000,
    maxLinkDefs = SOME 20000,
    maxTableCols = SOME 256,
    maxInputBytes = SOME (64 * 1024 * 1024)
  }

  val unlimited : limits = {
    maxDepth = SOME 256,
    maxBlocks = NONE,
    maxInlines = NONE,
    maxLinkDefs = NONE,
    maxTableCols = SOME 1024,
    maxInputBytes = NONE
  }

  val commonmark : config = {
    tables = false,
    strikethrough = false,
    taskLists = false,
    autolinks = false,
    tagFilter = false,
    frontmatter = false,
    footnotes = false,
    headingIds = false,
    math = false,
    alerts = false,
    smartPunct = false,
    defLists = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val gfm : config = {
    tables = true,
    strikethrough = true,
    taskLists = true,
    autolinks = true,
    tagFilter = true,
    frontmatter = false,
    footnotes = false,
    headingIds = false,
    math = false,
    alerts = false,
    smartPunct = false,
    defLists = false,
    sourceName = NONE,
    limits = defaultLimits
  }

  val default = gfm

  val full : config = {
    tables = true,
    strikethrough = true,
    taskLists = true,
    autolinks = true,
    tagFilter = true,
    frontmatter = true,
    footnotes = true,
    headingIds = true,
    math = true,
    alerts = true,
    smartPunct = true,
    defLists = true,
    sourceName = NONE,
    limits = defaultLimits
  }

  val commonmarkHtml : html_config = {
    unsafeHtml = true,
    tagFilter = false,
    xhtml = false,
    headingIds = false,
    softBreak = "\n",
    hardBreak = "<br />\n"
  }

  val gfmHtml : html_config = {
    unsafeHtml = true,
    tagFilter = true,
    xhtml = false,
    headingIds = false,
    softBreak = "\n",
    hardBreak = "<br />\n"
  }

  val safeHtml : html_config = {
    unsafeHtml = false,
    tagFilter = true,
    xhtml = false,
    headingIds = true,
    softBreak = "\n",
    hardBreak = "<br />\n"
  }

  val defaultEmit : emit_config = {
    width = 80,
    headingStyle = Atx,
    bullet = Dash,
    fence = Backtick,
    emphasis = EmAsterisk,
    alignTables = true,
    lineEnding = "\n"
  }

  fun withTables b (c : config) : config =
    {tables = b, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withStrikethrough b (c : config) : config =
    {tables = #tables c, strikethrough = b, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withTaskLists b (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = b,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withAutolinks b (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = b, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withTagFilter b (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = b, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withFrontmatter b (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = b,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withFootnotes b (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = b, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withHeadingIds b (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = b, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withMath b (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = b,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withAlerts b (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = b, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withSmartPunct b (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = b, defLists = #defLists c,
     sourceName = #sourceName c, limits = #limits c}

  fun withDefLists b (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = b,
     sourceName = #sourceName c, limits = #limits c}

  fun withSourceName s (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = s, limits = #limits c}

  fun withLimits lim (c : config) : config =
    {tables = #tables c, strikethrough = #strikethrough c, taskLists = #taskLists c,
     autolinks = #autolinks c, tagFilter = #tagFilter c, frontmatter = #frontmatter c,
     footnotes = #footnotes c, headingIds = #headingIds c, math = #math c,
     alerts = #alerts c, smartPunct = #smartPunct c, defLists = #defLists c,
     sourceName = #sourceName c, limits = lim}

  fun tablesOf (c : config) = #tables c
  fun strikethroughOf (c : config) = #strikethrough c
  fun taskListsOf (c : config) = #taskLists c
  fun autolinksOf (c : config) = #autolinks c
  fun tagFilterOf (c : config) = #tagFilter c
  fun frontmatterOf (c : config) = #frontmatter c
  fun footnotesOf (c : config) = #footnotes c
  fun headingIdsOf (c : config) = #headingIds c
  fun mathOf (c : config) = #math c
  fun alertsOf (c : config) = #alerts c
  fun smartPunctOf (c : config) = #smartPunct c
  fun defListsOf (c : config) = #defLists c
  fun sourceNameOf (c : config) = #sourceName c
  fun limitsOf (c : config) = #limits c
end
