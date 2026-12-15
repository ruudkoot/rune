(* Multi-line bidirectional paragraph layout with greedy and Knuth-Plass (1981)
   optimal line breaking and mixed prose / inline LaTeX math spans.

   Area: Graphics *)
signature FONT_LAYOUT =
sig
  (* ---- Types ---- *)

  (* Line-wrapping algorithm used to break paragraphs across `maxWidthPt`. *)
  datatype wrap_mode =
      NoWrap            (* Break only on explicit mandatory newlines. *)
    | GreedyWrap        (* Fit as many breakable tokens as possible on each line left-to-right. *)
    | KnuthPlassOptimal (* Knuth-Plass (1981) dynamic-programming minimum-demerits line breaking. *)

  (* Horizontal alignment of lines within the paragraph measure. *)
  datatype align =
      AlignLeft    (* Flush left at `x = 0`. *)
    | AlignCenter  (* Horizontally centered within the line measure. *)
    | AlignRight   (* Flush right against the line measure. *)
    | AlignJustify (* Expand inter-word spaces on non-final lines to fill the measure. *)

  (* A single inline element in a rich styled paragraph. *)
  datatype inline =
      TextSpan of {
        text : string,
        query : FontBook.query,
        sizePt : real,
        features : FontShape.feature list
      } (* Prose text span with explicit font query, point size, and OpenType features. *)
    | InlineMath of {
        latex : string,
        sizePt : real,
        style : FontMath.math_style
      } (* Inline LaTeX math span aligned on the shared prose baseline. *)

  (* A shaped glyph positioned relative to its line's `y = 0` baseline (Y-up in points). *)
  type positioned_glyph = {
    font : OpenType.font,
    glyphId : int,
    codepoint : int option,
    sizePt : real,
    xPt : real,
    yPt : real,
    cluster : int
  }

  (* A filled axis-aligned rule (such as a fraction bar or radical vinculum) relative to the line baseline. *)
  type rule_box = {xPt : real, yPt : real, widthPt : real, heightPt : real}

  (* One laid-out horizontal line with shared-baseline glyphs, math rules, and vertical metrics. *)
  type line = {
    glyphs : positioned_glyph list,
    rules : rule_box list,
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    baselineYPt : real
  }

  (* A laid-out multi-line paragraph with aggregate dimensions and first-line baseline offset. *)
  type paragraph = {
    lines : line list,
    widthPt : real,
    heightPt : real,
    firstBaselineYPt : real
  }

  (* Formatting, wrapping, alignment, and typeface options for paragraph layout. *)
  type paragraph_options = {
    book : FontBook.t,
    typeface : FontBook.typeface_pair,
    sizePt : real,
    maxWidthPt : real option,
    lineHeightFactor : real,
    baseDir : FontBidi.base_dir,
    wrap : wrap_mode,
    align : align,
    tabularNums : bool
  }

  (* ---- Paragraph layout entry points ---- *)

  (* `layoutParagraph opts text` lays out plain bidirectional UTF-8 prose `text` into wrapped lines.

     Example: `let val b = FontBook.default () val p = layoutParagraph {book = b, typeface = FontBook.latinModernPair, sizePt = 12.0, maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirAuto, wrap = NoWrap, align = AlignLeft, tabularNums = true} "Hello world" in List.length (#lines p) = 1 andalso #widthPt p > 0.0 end` *)
  val layoutParagraph : paragraph_options -> string -> paragraph

  (* `layoutMixedMath opts text` splits `text` on unescaped `$...$` math spans (honoring `\$`) and lays out prose and math on one shared `y = 0` baseline.

     Example: `let val b = FontBook.default () val p = layoutMixedMath {book = b, typeface = FontBook.latinModernPair, sizePt = 12.0, maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr, wrap = NoWrap, align = AlignLeft, tabularNums = true} "Value $x^2 + 1$" in List.length (#lines p) = 1 andalso #widthPt p > 0.0 end` *)
  val layoutMixedMath : paragraph_options -> string -> paragraph

  (* `layoutRich cfg spans` lays out a heterogeneous list of styled `TextSpan` and `InlineMath` items.

     Example: `let val b = FontBook.default () val p = layoutRich {book = b, maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr, wrap = NoWrap, align = AlignLeft} [TextSpan {text = "A ", query = FontBook.defaultQuery, sizePt = 12.0, features = []}, InlineMath {latex = "x+1", sizePt = 12.0, style = FontMath.TextStyle}] in List.length (#lines p) = 1 end` *)
  val layoutRich : {
    book : FontBook.t,
    maxWidthPt : real option,
    lineHeightFactor : real,
    baseDir : FontBidi.base_dir,
    wrap : wrap_mode,
    align : align
  } -> inline list -> paragraph
end
