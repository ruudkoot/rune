(* LaTeX math parser and ISO/IEC 14496-22 section 6.3.6 OpenType MATH table
   plus Knuth TeXbook Appendix G formula layout engine.

   Area: Graphics *)
signature FONT_MATH =
sig
  (* ---- Types ---- *)

  (* TeX math display style level controlling scaling, limits, and mu-spacing. *)
  datatype math_style =
      DisplayStyle      (* Display equation style (`\displaystyle`). *)
    | TextStyle         (* Inline text math style (`\textstyle`). *)
    | ScriptStyle       (* First-level subscript and superscript style (`\scriptstyle`). *)
    | ScriptScriptStyle (* Second-level and deeper script style (`\scriptscriptstyle`). *)

  (* Mathematical alphabet style selected by font commands such as `\mathbf` or `\mathbb`. *)
  datatype math_font_style =
      MathDefault    (* Default TeX math styling: italic variables, upright digits and operators. *)
    | MathRoman      (* Upright roman alphabet (`\mathrm`). *)
    | MathBold       (* Bold mathematical alphabet (`\mathbf`). *)
    | MathItalic     (* Explicit mathematical italic alphabet (`\mathit`). *)
    | MathSans       (* Sans-serif mathematical alphabet (`\mathsf`). *)
    | MathMono       (* Monospace typewriter alphabet (`\mathtt`). *)
    | MathCal        (* Calligraphic script alphabet (`\mathcal`). *)
    | MathBlackboard (* Blackboard bold alphabet (`\mathbb`). *)

  (* Typed abstract syntax tree produced by `parseLatex` and consumed by `layoutAst`. *)
  datatype math_ast =
      MOrd of string                                                    (* Ordinary symbol, variable, or numeral atom. *)
    | MOp of {text : string, limits : bool option}                      (* Large or named operator with optional `\limits`/`\nolimits` override. *)
    | MBin of string                                                    (* Binary operator atom (subject to unary demotion to ordinary). *)
    | MRel of string                                                    (* Relational or arrow atom. *)
    | MOpen of string                                                   (* Opening delimiter atom. *)
    | MClose of string                                                  (* Closing delimiter atom. *)
    | MPunct of string                                                  (* Punctuation atom (such as comma or semicolon). *)
    | MFrac of {num : math_ast, den : math_ast, barThickness : real option} (* Stacked fraction or binomial with optional explicit rule thickness. *)
    | MSqrt of {index : math_ast option, radicand : math_ast}           (* Square or nth root radical expression. *)
    | MScript of {base : math_ast, sub : math_ast option, sup : math_ast option} (* Base atom with optional subscript and superscript. *)
    | MAccent of {accent : string, wide : bool, body : math_ast}        (* Diacritical accent, wide hat/tilde, overline, or underline. *)
    | MDelim of {left : string, right : string, body : math_ast}        (* Extensible `\left ... \right` delimited subformula. *)
    | MMatrix of {left : string, right : string, rows : math_ast list list} (* Matrix, cases, or aligned grid with optional enclosing delimiters. *)
    | MText of string                                                   (* Embedded prose run shaped on the paired prose typeface (`\text{...}`). *)
    | MStyled of math_font_style * math_ast                             (* Subexpression rendered in an explicit mathematical alphabet style. *)
    | MSpace of real                                                    (* Explicit horizontal math glue in `mu` (`1/18 em`). *)
    | MRow of math_ast list                                             (* Horizontal sequence of math atoms. *)

  (* Positioned drawing primitive emitted inside a `math_box` in baseline-relative Y-up points. *)
  datatype math_prim =
      MathGlyph of {
        font : OpenType.font,
        glyphId : int,
        codepoint : int option,
        sizePt : real,
        xPt : real,
        yPt : real
      } (* Positioned glyph from the resolved math or paired prose font. *)
    | MathRule of {xPt : real, yPt : real, widthPt : real, heightPt : real} (* Filled horizontal or vertical rule such as a fraction bar or radical vinculum. *)

  (* Measured and laid-out mathematical formula box aligned to baseline `y = 0`. *)
  type math_box = {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    italicCorrPt : real,
    prims : math_prim list
  }

  (* Raised by `parseLatex` and `typeset` on syntax errors or excessive nesting depth (`> 64`). *)
  exception MathParseError of {offset : int, message : string}

  (* ---- Shared OpenType MATH metrics, stretching, and layout combinators ---- *)

  (* 4-field formula box extents in points, relative to baseline `y = 0`. *)
  type box_metrics = {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    italicCorrPt : real
  }

  (* `glyphMetricsPt cfg` measures glyph `glyphId` of `font` at `sizePt` points,
     including optional `OpenTypeMath` italic correction. *)
  val glyphMetricsPt : {
    font : OpenType.font,
    mathTable : OpenTypeMath.math_table option,
    glyphId : int,
    sizePt : real,
    emptyAscDescFallback : bool
  } -> {advancePt : real, ascentPt : real, descentPt : real, italicCorrPt : real}

  (* `stretchGlyph cfg` selects a discrete size variant or builds a multi-part
     `GlyphAssembly` from `mathTable` for `glyphId` (horizontal or vertical) to cover `targetPt`. *)
  val stretchGlyph : {
    mathFont : OpenType.font,
    mathTable : OpenTypeMath.math_table,
    codepoint : int,
    glyphId : int,
    sizePt : real,
    isVertical : bool,
    targetPt : real,
    centerOnAxis : bool
  } -> math_box

  (* `layoutFractionGeom cfg` computes OpenType `MATH` / TeX Appendix G numerator, denominator, and bar coordinates. *)
  val layoutFractionGeom : {
    mathTable : OpenTypeMath.math_table,
    unitsPerEm : int,
    sizePt : real,
    display : bool,
    ruleThicknessPt : real option,
    padXPt : real,
    numAlign : int,
    denAlign : int,
    num : box_metrics,
    den : box_metrics
  } -> {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    numX : real,
    numY : real,
    denX : real,
    denY : real,
    rule : {xPt : real, yPt : real, widthPt : real, heightPt : real} option
  }

  (* `layoutScriptsGeom cfg` computes Appendix G side-script offsets with `OpenTypeMath` cut-in kerning. *)
  val layoutScriptsGeom : {
    mathTable : OpenTypeMath.math_table,
    unitsPerEm : int,
    sizePt : real,
    cramped : bool,
    isPre : bool,
    singleChar : bool,
    baseFirstGid : int option,
    baseLastGid : int option,
    base : box_metrics,
    sub : box_metrics option,
    sup : box_metrics option
  } -> {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    subX : real,
    subY : real,
    supX : real,
    supY : real
  }

  (* `layoutLimitsGeom cfg` computes stacked upper/lower limit offsets centered above/below `base`. *)
  val layoutLimitsGeom : {
    mathTable : OpenTypeMath.math_table,
    unitsPerEm : int,
    sizePt : real,
    isAccent : bool,
    base : box_metrics,
    under : box_metrics option,
    over : box_metrics option
  } -> {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    baseX : real,
    underX : real,
    underY : real,
    overX : real,
    overY : real
  }

  (* `layoutRadicalGeom cfg` computes OpenType `MATH` radical surd, degree index, and vinculum coordinates. *)
  val layoutRadicalGeom : {
    mathTable : OpenTypeMath.math_table,
    unitsPerEm : int,
    sizePt : real,
    display : bool,
    radicand : box_metrics,
    surd : box_metrics,
    degree : box_metrics option,
    ruleOverhangPt : real
  } -> {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    surdX : real,
    surdY : real,
    radX : real,
    degX : real,
    degY : real,
    rule : {xPt : real, yPt : real, widthPt : real, heightPt : real}
  }

  (* ---- Parsing, layout, and vector outline export ---- *)

  (* `parseLatex src` parses LaTeX math source `src` into a `math_ast`.

     Enforces a maximum nesting depth of 64 levels.

     Raises: `MathParseError` on malformed syntax, unmatched delimiters, or excessive nesting.

     Example: `case parseLatex "\\frac{a}{b}" of MFrac _ => true | _ => false` *)
  val parseLatex : string -> math_ast

  (* `layoutAst (book, cfg) ast` typesets `ast` into a positioned `math_box` using OpenType `MATH` and Knuth Appendix G rules.

     Applies the 8-state cramped style lattice, 8x8 mu-spacing with unary `+/-` demotion,
     `ssty`/`dtls` substitutions, and paired prose shaping for `MText`. *)
  val layoutAst : FontBook.t * {
    typeface : FontBook.typeface_pair,
    sizePt : real,
    style : math_style
  } -> math_ast -> math_box

  (* `typeset (book, cfg) latex` parses and lays out LaTeX formula `latex` into a `math_box`.

     Raises: `MathParseError` if `latex` fails to parse.

     Example: `let val b = FontBook.default () val box = typeset (b, {typeface = FontBook.latinModernPair, sizePt = 12.0, style = DisplayStyle}) "x^2 + 1" in #widthPt box > 0.0 andalso not (List.null (#prims box)) end` *)
  val typeset : FontBook.t * {
    typeface : FontBook.typeface_pair,
    sizePt : real,
    style : math_style
  } -> string -> math_box

  (* `toOutlinesPt box` converts all glyphs and rules in `box` into closed 2D vector contours in points.

     Example: `let val b = FontBook.default () val box = typeset (b, {typeface = FontBook.latinModernPair, sizePt = 12.0, style = TextStyle}) "\\frac{1}{2}" in not (List.null (toOutlinesPt box)) end` *)
  val toOutlinesPt : math_box -> Geom2d.segment list list
end
