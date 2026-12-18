(* Cycle-safe, depth- and byte-bounded variable interpolation for INI values.

   Supports Python `configparser` `BasicInterpolation` (`%(key)s`, `%%` escape)
   and `ExtendedInterpolation` (`${section:key}` / `${key}`, `$$` escape),
   with optional `[DEFAULT]` fallback and custom variable/environment hooks.

   Area: Data formats *)
signature INI_INTERP =
sig
  (* A lookup callback resolving `(sectionOpt, key)` to a raw string value.

     `sectionOpt = NONE` refers to the active section; `SOME s` refers to an
     explicitly named section in `ExtendedInterpolation`. *)
  type lookup = string option * string -> string option

  (* Interpolation options governing syntax mode and resource bounds. *)
  type options = {
    mode : IniConfig.interpolation_mode,
    maxDepth : int,
    maxExpandedBytes : int,
    fallback : lookup option
  }

  (* Default `BasicInterpolation` options (`maxDepth = 10`, `maxExpandedBytes = 1048576`). *)
  val basicOptions : options

  (* Default `ExtendedInterpolation` options (`maxDepth = 10`, `maxExpandedBytes = 1048576`). *)
  val extendedOptions : options

  (* `optionsFromConfig cfg` derives interpolation options from `cfg`. *)
  val optionsFromConfig : IniConfig.config -> options

  (* `expand opts lookup {section, key, raw}` expands interpolation expressions
     in `raw` within context `(section, key)`.

     Tracks active recursion cycles and enforces `maxDepth` and
     `maxExpandedBytes`.

     Raises: `IniPos.IniError` (`InterpolationCycle`, `InterpolationSyntax`,
     `InterpolationMissing`, or `Limit`).

     Example: `IniInterp.expand IniInterp.basicOptions (fn (_, "dir") => SOME "/opt" | _ => NONE) {section = "app", key = "bin", raw = "%(dir)s/rune"} = "/opt/rune"` *)
  val expand : options -> lookup -> {section : string, key : string, raw : string} -> string

  (* `escapeBasic s` doubles every `%` in `s` so it survives `BasicInterpolation` literally.

     Example: `IniInterp.escapeBasic "100% ok" = "100%% ok"` *)
  val escapeBasic : string -> string

  (* `escapeExtended s` doubles every `$` in `s` so it survives `ExtendedInterpolation` literally.

     Example: `IniInterp.escapeExtended "$HOME/bin" = "$$HOME/bin"` *)
  val escapeExtended : string -> string
end
