(* SVG CSS property registry and cascade defaults over `CssCascade`
   (docs/plans/lib/svg.md).

   Area: Graphics *)
signature SVG_CSS =
sig
  (* W3C SVG 1.1 / SVG 2 presentation property registry.

     Specifies canonical lowercase names, inheritance defaults, and initial
     CSS values for SVG styling properties (`fill`, `stroke`, `opacity`,
     `font-*`, `marker*`, etc.).

     Example: `case CssCascade.lookupProperty (SvgCss.svgRegistry, "fill") of SOME s => #inherited s andalso #initial s = "black" | NONE => false` *)
  val svgRegistry : CssCascade.registry

  (* Default CSS selector matching environment binding the `svg` and `xlink`
     namespace prefixes for SVG documents.

     Example: `List.length (#namespaces SvgCss.svgMatchEnv) = 2` *)
  val svgMatchEnv : CssSelect.match_env

  (* Default cascade configuration for SVG documents using `svgRegistry`,
     `svgMatchEnv`, and SVG presentation attribute filtering.

     Example: `not (Option.isSome (#importResolver SvgCss.defaultSvgConfig))` *)
  val defaultSvgConfig : CssCascade.config
end
