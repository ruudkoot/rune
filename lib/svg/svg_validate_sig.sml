(* Static profile-aware SVG 1.1 and SVG 2 document validator.

   Checks document-wide `id` uniqueness, dangling local `#id` and `url(#id)`
   references, cyclic reference graphs across `<use>`, `<linearGradient>`,
   `<radialGradient>`, and `<pattern>`, `<clipPath>` restricted content models,
   and SVG 1.1 vs SVG 2 profile compatibility rules.

   Area: Graphics *)
signature SVG_VALIDATE =
sig
  (* Diagnostic severity level (`Error` invalidates a document; `Warning` is advisory). *)
  datatype severity = Error | Warning

  (* A single static validation diagnostic with stable machine-readable `code`, human `message`, and optional `elementId`. *)
  type diagnostic = {
    severity : severity,
    code : string,
    message : string,
    elementId : string option
  }

  (* `validate profile doc` validates `doc` against `profile` (`Svg1_1`, `Svg2`, or `Auto`), returning all diagnostics in deterministic order.

     When `profile` is `Svg.Auto`, uses `#profile doc` (defaulting to `Svg.Svg2`
     if also `Auto`).

     Example: `List.null (validate Svg.Svg2 (SvgBuild.doc {width = 100.0, height = 100.0} [SvgBuild.rect [SvgBuild.id "r1"] {x = 0.0, y = 0.0, width = 10.0, height = 10.0}]))` *)
  val validate : Svg.profile -> Svg.document -> diagnostic list

  (* `isValid profile doc` is `true` iff `validate profile doc` reports no `Error` diagnostics.

     Example: `isValid Svg.Svg1_1 (SvgBuild.doc {width = 50.0, height = 50.0} [SvgBuild.circle [] {cx = 25.0, cy = 25.0, r = 10.0}])` *)
  val isValid : Svg.profile -> Svg.document -> bool
end
