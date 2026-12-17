(* CSS Cascading and Inheritance Level 4 engine with SVG 1.1/2 property
   registry and cycle-checked `--*`/`var(...)` custom property resolution over
   `Xml.document`.

   Implements Level 4 origin, importance, specificity, and source-order sorting
   (including SVG presentation attributes below author stylesheets), `@media`,
   `@supports`, `@namespace`, opt-in `@import` (`NONE` denies external imports
   by default), shorthand expansion, inheritance, CSS-wide keywords, and
   dependency-graph cycle detection for CSS custom properties.

   Area: Text and terminals *)
signature CSS_CASCADE =
sig
  (* ---- Property registry ---- *)

  (* Metadata for a single CSS property: canonical lowercase name, whether it
     inherits by default, and its initial value text. *)
  type property_spec = {
    name : string,
    inherited : bool,
    initial : string
  }

  (* An immutable registry mapping lowercase CSS property names to their
     `property_spec` metadata. *)
  type registry

  (* An empty property registry containing no properties.

     Example: `not (Option.isSome (lookupProperty (emptyRegistry, "fill")))` *)
  val emptyRegistry : registry

  (* Built-in property registry covering SVG 1.1, SVG 2, and core CSS
     presentation properties with standard inheritance flags and initial values.

     Example: `case lookupProperty (svgRegistry, "fill") of SOME s => #inherited s andalso #initial s = "black" | NONE => false` *)
  val svgRegistry : registry

  (* Built-in property registry covering W3C MathML Core and core CSS
     presentation properties.

     Covers `math-style`, `math-depth`, `math-shift`, `direction`, `color`,
     `background-color`, `font-*`, `display`, and related presentation hints.

     Example: `case lookupProperty (mathmlRegistry, "math-style") of SOME s => #inherited s andalso #initial s = "compact" | NONE => false` *)
  val mathmlRegistry : registry

  (* `register spec reg` returns `reg` updated with `spec` (keyed by lowercase
     `#name spec`).

     Example: `Option.isSome (lookupProperty (register {name = "x-custom", inherited = false, initial = "0"} emptyRegistry, "X-Custom"))` *)
  val register : property_spec -> registry -> registry

  (* `lookupProperty (reg, name)` looks up `name` (ASCII case-insensitively) in
     `reg`.

     Example: `case lookupProperty (svgRegistry, "OPACITY") of SOME s => not (#inherited s) andalso #initial s = "1" | NONE => false` *)
  val lookupProperty : registry * string -> property_spec option

  (* ---- Cascade configuration ---- *)

  (* Configuration controlling cascading over an `Xml.document`.

     `authorSheets` are applied in order before embedded document `<style>`
     elements. `importResolver = NONE` denies all `@import` rules.
     `presAttrNames` filters an element's attribute local names to those
     treated as low-priority presentation hints. *)
  type config = {
    registry : registry,
    media : CssMedia.env,
    matchEnv : CssSelect.match_env,
    userAgentSheets : CssSheet.t list,
    authorSheets : CssSheet.t list,
    importResolver : (string -> string option) option,
    presAttrNames : string list -> string list
  }

  (* Default SVG cascade configuration with `svgRegistry` and `Deny` imports.

     Uses `CssMedia.defaultEnv`, `CssSelect.defaultMatchEnv`, no external
     sheets, `importResolver = NONE`, and SVG presentation attribute filtering.

     Example: `not (Option.isSome (#importResolver defaultSvgConfig))` *)
  val defaultSvgConfig : config

  (* Default MathML Core cascade configuration with `mathmlRegistry` and `Deny` imports.

     Uses `CssMedia.defaultEnv`, `CssSelect.defaultMatchEnv`, no external
     sheets, `importResolver = NONE`, and MathML Core presentation attribute filtering.

     Example: `not (Option.isSome (#importResolver defaultMathmlConfig))` *)
  val defaultMathmlConfig : config

  (* ---- Computed styles and variable substitution ---- *)

  (* Resolved property table for a single element after cascading, inheritance,
     and `var(...)` substitution. *)
  type computed_style

  (* `get (style, name)` returns the resolved value of standard CSS property
     `name` (ASCII case-insensitively), or custom property when `name` begins
     with `"--"`.

     Example: `get (Vector.sub (cascadeDocument defaultSvgConfig (Xml.parse "<svg><rect fill=\"red\"/></svg>"), 1), "fill") = SOME "red"` *)
  val get : computed_style * string -> string option

  (* `getCustom (style, name)` returns the resolved value of custom property
     `name` (case-sensitively), or `NONE` if unset or invalidated by a cycle.

     Example: `getCustom (Vector.sub (cascadeDocument defaultSvgConfig (Xml.parse "<svg style=\"--k: 4px\"/>"), 0), "--k") = SOME "4px"` *)
  val getCustom : computed_style * string -> string option

  (* `toList style` returns all resolved `(name, value)` pairs in `style` in
     deterministic sorted order.

     Example: `not (List.null (toList (Vector.sub (cascadeDocument defaultSvgConfig (Xml.parse "<svg/>"), 0))))` *)
  val toList : computed_style -> (string * string) list

  (* `resolveVars (customs, vals)` substitutes all `var(--name, fallback)`
     calls in `vals` using `customs` with dependency-graph cycle detection.

     Returns `NONE` when a referenced variable is undefined without a fallback,
     participates in a dependency cycle without an outer fallback, or exceeds
     substitution safety limits.

     Example: `Option.map CssSyntax.formatValues (resolveVars ([("--c", "red")], CssSyntax.parseComponentValues "var(--c)")) = SOME "red"` *)
  val resolveVars :
    (string * string) list * CssSyntax.component_value list ->
    CssSyntax.component_value list option

  (* `cascadeDocument cfg doc` computes the cascaded and inherited style for
     every element in `doc`.

     Result indices match preorder element order in `XmlCursor` traversal.

     Example: `Vector.length (cascadeDocument defaultSvgConfig (Xml.parse "<svg><g><rect/></g></svg>")) = 3` *)
  val cascadeDocument : config -> Xml.document -> computed_style vector
end
