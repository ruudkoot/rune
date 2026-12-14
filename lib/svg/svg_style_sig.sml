(* W3C SVG 1.1 and SVG 2 presentation properties, paint servers, and CSS
   declaration codecs.

   Models typed SVG paint values (`none`, `currentColor`, CSS Color 3/4
   colors, `url(...)` paint servers with optional fallback, and SVG 2
   `context-fill`/`context-stroke`), stroke, compositing, masking, filter,
   marker, and typography properties, plus lossless preservation of custom and
   unrecognized CSS declarations and automatic SVG 1.1 color/opacity
   downgrading.

   Area: Graphics *)
signature SVG_STYLE =
sig
  (* ---- Paint and presentation enumerations ---- *)

  (* An SVG `<paint>` value for `fill` or `stroke`. *)
  datatype paint =
      (* No paint (`none`). *)
      PaintNone
      (* Inherit the element's `color` property (`currentColor`). *)
    | PaintCurrentColor
      (* A solid CSS Color 3/4 color value. *)
    | PaintColor of Color.t
      (* Paint server IRI reference `url(iri)` with optional fallback paint. *)
    | PaintServer of {iri : string, fallback : paint option}
      (* SVG 2 marker/use context fill paint (`context-fill`). *)
    | ContextFill
      (* SVG 2 marker/use context stroke paint (`context-stroke`). *)
    | ContextStroke

  (* Polygon and path interior winding rule (`fill-rule` / `clip-rule`). *)
  datatype fill_rule = NonZero | EvenOdd

  (* Stroke open-subpath end cap style (`stroke-linecap`). *)
  datatype linecap = Butt | RoundCap | SquareCap

  (* Stroke corner join style (`stroke-linejoin`), including SVG 2 `miter-clip` and `arcs`. *)
  datatype linejoin = Miter | MiterClip | RoundJoin | Bevel | ArcsJoin

  (* A single rendering layer in SVG 2 `paint-order`. *)
  datatype paint_step = StepFill | StepStroke | StepMarkers

  (* SVG 2 `vector-effect` mode controlling stroke scaling under transforms. *)
  datatype vector_effect = VectorEffectNone | NonScalingStroke

  (* Horizontal alignment of SVG `<text>` relative to its anchor point (`text-anchor`). *)
  datatype text_anchor = AnchorStart | AnchorMiddle | AnchorEnd

  (* Vertical baseline alignment for SVG text (`dominant-baseline`). *)
  datatype dominant_baseline =
      BaselineAuto | BaselineCentral | BaselineMiddle
    | BaselineHanging | BaselineAlphabetic | BaselineIdeographic
    | BaselineTextBeforeEdge | BaselineTextAfterEdge

  (* Element visibility state (`visibility`). *)
  datatype visibility = Visible | Hidden | Collapse

  (* Color space used for gradient, animation, and filter interpolation. *)
  datatype color_interp = InterpAuto | InterpSRgb | InterpLinearRgb

  (* ---- Presentation property set ---- *)

  (* Typed SVG 1.1 and SVG 2 presentation properties with lossless `customDecls` fallback. *)
  type props = {
    fill : paint option,
    fillRule : fill_rule option,
    fillOpacity : real option,
    stroke : paint option,
    strokeWidth : CssValue.length option,
    strokeOpacity : real option,
    strokeLinecap : linecap option,
    strokeLinejoin : linejoin option,
    strokeMiterlimit : real option,
    strokeDasharray : CssValue.length list option,
    strokeDashoffset : CssValue.length option,
    opacity : real option,
    paintOrder : paint_step list option,
    vectorEffect : vector_effect option,
    markerStart : string option,
    markerMid : string option,
    markerEnd : string option,
    clipPath : string option,
    clipRule : fill_rule option,
    mask : string option,
    filter : string option,
    color : Color.t option,
    colorInterpolation : color_interp option,
    colorInterpolationFilters : color_interp option,
    display : string option,
    visibility : visibility option,
    overflow : string option,
    mixBlendMode : string option,
    isolation : string option,
    fontFamily : string option,
    fontSize : CssValue.length option,
    fontWeight : string option,
    fontStyle : string option,
    textAnchor : text_anchor option,
    dominantBaseline : dominant_baseline option,
    letterSpacing : CssValue.length option,
    whiteSpace : string option,
    customDecls : CssSyntax.declaration list
  }

  (* ---- Construction and merging ---- *)

  (* Empty presentation property record with every optional field set to `NONE` and no custom declarations.

     Example: `not (isSome (#fill empty)) andalso List.null (#customDecls empty)` *)
  val empty : props

  (* `merge (base, over)` overlays `over` onto `base`, preferring `SOME` fields from `over`.

     Custom declarations in `over` replace any declaration of the same property
     name in `base` while preserving declaration order.

     Example: `case #fillRule (merge (fromDeclarations (CssSyntax.parseDeclarations "fill-rule: nonzero"), fromDeclarations (CssSyntax.parseDeclarations "fill-rule: evenodd"))) of SOME EvenOdd => true | _ => false` *)
  val merge : props * props -> props

  (* ---- Paint and declaration codecs ---- *)

  (* `parsePaint s` parses an SVG 1.1 or SVG 2 `<paint>` string `s`, returning `NONE` if invalid.

     Accepts `none`, `currentColor` (case-insensitive), `context-fill`,
     `context-stroke`, `url(...)` paint servers with optional fallback paint,
     and any CSS Color 3/4 color via `Color.parse`.

     Example: `case parsePaint "url(#grad) #ff0000" of SOME (PaintServer {iri = "#grad", fallback = SOME (PaintColor _)}) => true | _ => false` *)
  val parsePaint : string -> paint option

  (* `formatPaint {svg1_1} p` serializes paint `p`, splitting alpha into `extraOpacity` when `svg1_1` is `true`.

     When `svg1_1 = true`, `PaintColor c` and `PaintServer` fallback colors are
     downgraded through `Color.toSvg1_1` into `#rrggbb` plus optional opacity.

     Example: `let val r = formatPaint {svg1_1 = true} (PaintColor (Color.fromRgba8 (255, 0, 0, 0.5))) in #value r = "#ff0000" andalso isSome (#extraOpacity r) end` *)
  val formatPaint : {svg1_1 : bool} -> paint -> {value : string, extraOpacity : real option}

  (* `fromDeclarations decls` maps CSS declarations `decls` into typed `props`, expanding `marker` shorthands.

     Unrecognized properties, `--*` custom properties, and values using
     `var(...)` or untyped keywords are retained verbatim in `customDecls`.

     Example: `let val p = fromDeclarations (CssSyntax.parseDeclarations "marker: url(#dot); --brand: #123456") in #markerStart p = SOME "url(#dot)" andalso #markerEnd p = SOME "url(#dot)" andalso List.length (#customDecls p) = 1 end` *)
  val fromDeclarations : CssSyntax.declaration list -> props

  (* `toDeclarations {svg1_1, precision} p` converts typed `props` back into CSS declarations at `precision`.

     When `svg1_1 = true`, paint alpha channels from `formatPaint` combine
     multiplicatively with `fillOpacity` and `strokeOpacity`.

     Raises: `SvgNum.SvgNumberError` if any numeric property in `p` is non-finite.

     Example: `CssSyntax.formatDeclarations (toDeclarations {svg1_1 = true, precision = 4} (fromDeclarations (CssSyntax.parseDeclarations "fill: rgba(255, 0, 0, 0.5); fill-opacity: 0.5"))) = "fill: #ff0000; fill-opacity: 0.25"` *)
  val toDeclarations : {svg1_1 : bool, precision : int} -> props -> CssSyntax.declaration list
end
