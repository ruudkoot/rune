(* CSS Cascading and Inheritance Level 4 registries, configuration, computed
   style lookup, and dependency-checked `--*`/`var(...)` resolution.

   Instantiate `CssCascadeFn` over a `DOM_TREE` to cascade stylesheets over
   XML, HTML, SVG, or MathML documents.

   Area: XML and Web *)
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

     Example: `not (Option.isSome (CssCascade.lookupProperty (CssCascade.emptyRegistry, "color")))` *)
  val emptyRegistry : registry

  (* Core standard CSS property registry.

     Covers `color`, `background-color`, `display`, `visibility`, `opacity`,
     `font-*`, `margin-*`, `padding-*`, `border-*`, `width`, `height`,
     `overflow*`, and `transform*`.

     Example: `case CssCascade.lookupProperty (CssCascade.coreRegistry, "color") of SOME s => #inherited s andalso #initial s = "black" | NONE => false` *)
  val coreRegistry : registry

  (* `register spec reg` returns `reg` updated with `spec` (keyed by lowercase
     `#name spec`).

     Example: `Option.isSome (CssCascade.lookupProperty (CssCascade.register {name = "x-custom", inherited = false, initial = "0"} CssCascade.emptyRegistry, "X-Custom"))` *)
  val register : property_spec -> registry -> registry

  (* `registerAll specs reg` registers a list of `property_spec` records into `reg`. *)
  val registerAll : property_spec list -> registry -> registry

  (* `lookupProperty (reg, name)` looks up `name` (ASCII case-insensitively) in
     `reg`.

     Example: `case CssCascade.lookupProperty (CssCascade.coreRegistry, "OPACITY") of SOME s => not (#inherited s) andalso #initial s = "1" | NONE => false` *)
  val lookupProperty : registry * string -> property_spec option

  (* ---- Cascade configuration ---- *)

  (* Configuration controlling cascading over a `DOM_TREE`.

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

  (* Default CSS cascade configuration using `coreRegistry` and `NONE`
     import resolver.

     Example: `not (Option.isSome (#importResolver CssCascade.defaultConfig))` *)
  val defaultConfig : config

  (* ---- Computed styles and variable substitution ---- *)

  (* Resolved property table for a single element after cascading, inheritance,
     and `var(...)` substitution. *)
  type computed_style

  (* `get (style, name)` returns the resolved value of standard CSS property
     `name` (ASCII case-insensitively), or custom property when `name` begins
     with `"--"`. *)
  val get : computed_style * string -> string option

  (* `getCustom (style, name)` returns the resolved value of custom property
     `name` (case-sensitively), or `NONE` if unset or invalidated by a cycle. *)
  val getCustom : computed_style * string -> string option

  (* `allCustom style` returns all resolved `("--name", value)` custom
     property pairs in `style` in deterministic sorted order. *)
  val allCustom : computed_style -> (string * string) list

  (* `allProperties style` returns all resolved `(propertyName, value)` pairs
     for non-custom CSS properties in `style` in deterministic sorted order. *)
  val allProperties : computed_style -> (string * string) list

  (* `toList style` returns all resolved `(name, value)` pairs (custom and
     standard) in `style` in deterministic sorted order. *)
  val toList : computed_style -> (string * string) list

  (* `resolveVars (customs, vals)` substitutes all `var(--name, fallback)`
     calls in `vals` using `customs` with dependency-graph cycle detection.

     Returns `NONE` when a referenced variable is undefined without a fallback,
     participates in a dependency cycle without an outer fallback, or exceeds
     substitution safety limits.

     Example: `Option.map CssSyntax.formatValues (CssCascade.resolveVars ([("--c", "red")], CssSyntax.parseComponentValues "var(--c)")) = SOME "red"` *)
  val resolveVars :
    (string * string) list * CssSyntax.component_value list ->
    CssSyntax.component_value list option
end
