(* Immutable persistent unit registries, unit systems, and equivalency contexts.

   Covers 13 built-in unit systems (SI, CGS/Gaussian/ESU/EMU, Imperial,
   US Customary, Nautical, Astronomical, Atomic, Planck, Typography, IEC),
   Pint/Astropy-style domain equivalency contexts, and a declarative DSL.

   Area: Science and engineering *)
signature UNIT_REGISTRY =
sig
  (* Built-in or user-named coherent unit system. *)
  datatype system =
      Si                      (* 2019 SI (m, kg, s, A, K, mol, cd). *)
    | Cgs                     (* Mechanical CGS (cm, g, s). *)
    | CgsEsu                  (* Electrostatic CGS (statC, statV, statA). *)
    | CgsEmu                  (* Electromagnetic CGS (abC, abV, abA, G, Oe). *)
    | CgsGaussian             (* Symmetric Gaussian CGS electromagnetic system. *)
    | Imperial                (* British Imperial system (ft, lb, UK gal). *)
    | UsCustomary             (* US Customary system (ft, lb, US gal, degF). *)
    | Nautical                (* Nautical navigation system (nmi, kt, fathom). *)
    | Astronomical            (* Astronomical units (AU, pc, M_sun, L_sun, Jy). *)
    | Atomic                  (* Hartree atomic units (a_0, m_e, hbar, e, E_h). *)
    | Planck                  (* Planck natural units (l_P, m_P, t_P, T_P). *)
    | Typography              (* Print and CSS typography units (pt, pc, px, in, mm). *)
    | IecBinary               (* IEC 80000-13 binary information units (bit, B, KiB..QiB). *)
    | CustomSystem of string  (* User-registered unit system. *)

  (* Single bidirectional cross-dimension equivalency transformation inside a `context`. *)
  type equivalency_rule = {
    name : string,
    srcDim : Dimension.t,
    dstDim : Dimension.t,
    forward : real -> real,
    backward : real -> real
  }

  (* Named collection of explicit domain-specific dimension equivalencies (never applied implicitly). *)
  type context

  (* Immutable persistent unit, alias, prefix, preferred-unit, and system registry. *)
  type t

  (* ---- Built-In Registries ---- *)

  (* Complete default registry preloaded with SI, CGS, Imperial, US Customary, Astro, Atomic, Planck, Typography, and IEC units. *)
  val default : t

  (* Empty registry containing only dimensionless unity and no prefixes or aliases. *)
  val empty : t

  (* Minimal coherent SI 2019 registry (7 base units, 22 coherent derived units, 24 SI prefixes). *)
  val minimalSi : t

  (* ---- Limits & Configuration ---- *)

  (* `limits reg` returns the `UnitLimits.t` enforced by `reg`. *)
  val limits : t -> UnitLimits.t

  (* `withLimits lim reg` returns a copy of `reg` enforcing `lim`. *)
  val withLimits : UnitLimits.t -> t -> t

  (* ---- Programmatic Registration (Pure / Persistent) ---- *)

  (* `registerBaseDim (name, baseUnit, reg)` adds a custom orthogonal base dimension and its coherent unit to `reg`. *)
  val registerBaseDim : string * Unit.t * t -> t

  (* `registerUnit {unit, aliases, prefixable} reg` registers `unit` with optional alias spellings and SI/IEC prefix eligibility. *)
  val registerUnit : {
    unit : Unit.t,
    aliases : string list,
    prefixable : bool
  } -> t -> t

  (* `registerAlias (alias, targetSymbol, reg)` binds `alias` to the unit currently named `targetSymbol`. *)
  val registerAlias : string * string * t -> t

  (* `registerPrefix (p, reg)` adds custom scaling prefix `p` to `reg`. *)
  val registerPrefix : Unit.prefix * t -> t

  (* `registerPreferred (u, reg)` designates `u` as the preferred display unit for `Unit.dimension u` in `reg`. *)
  val registerPreferred : Unit.t * t -> t

  (* `registerSystem (sys, baseUnits, reg)` associates coherent base units with `sys` in `reg`. *)
  val registerSystem : system * Unit.t list * t -> t

  (* `loadDefinitions {sourceName, text} reg` parses declarative Pint-style unit/prefix/alias/dimension lines into `reg`.

     Raises: `UnitError.Error` with `ParseError`, `CyclicDefinition`, or `LimitExceeded` carrying `SourcePos.span`. *)
  val loadDefinitions : {sourceName : string option, text : string} -> t -> t

  (* ---- Lookup & Introspection ---- *)

  (* `lookup (reg, nameOrSymbol)` finds an exact unit or alias match in `reg` without prefix decomposition. *)
  val lookup : t * string -> Unit.t option

  (* `lookupWithPrefix (reg, nameOrSymbol)` resolves `nameOrSymbol` as an exact unit or as `prefix + prefixable unit`. *)
  val lookupWithPrefix : t * string -> Unit.t option

  (* `preferredFor (reg, dim)` returns the preferred display unit registered for `dim`, if any. *)
  val preferredFor : t * Dimension.t -> Unit.t option

  (* `systemBaseUnits (reg, sys)` returns the ordered coherent base units registered for `sys`. *)
  val systemBaseUnits : t * system -> Unit.t list

  (* `allUnits reg` returns all registered canonical units in deterministic sorted order. *)
  val allUnits : t -> Unit.t list

  (* `allAliases reg` returns all `(alias, canonicalSymbol)` bindings in deterministic sorted order. *)
  val allAliases : t -> (string * string) list

  (* `unitCount reg` returns the number of registered canonical units in `reg`. *)
  val unitCount : t -> int

  (* `systemToString sys` formats `sys` as a human-readable ASCII identifier. *)
  val systemToString : system -> string

  (* ---- Built-In & Custom Equivalency Contexts ---- *)

  (* `spectroscopy ()` creates the wavelength <-> frequency <-> wavenumber <-> photon-energy equivalency context (`c`, `h`). *)
  val spectroscopy : unit -> context

  (* `boltzmann ()` creates the thermodynamic temperature <-> thermal energy (`E = k_B * T`) context. *)
  val boltzmann : unit -> context

  (* `massEnergy ()` creates the relativistic mass <-> energy (`E = m * c^2`) context. *)
  val massEnergy : unit -> context

  (* `chemistry {molarMassKgPerMol}` creates the amount (`mol`) <-> mass (`kg`) equivalency context for a substance of given molar mass. *)
  val chemistry : {molarMassKgPerMol : real} -> context

  (* `gaussianEm ()` creates the SI <-> CGS-Gaussian/ESU/EMU electromagnetic quantity equivalency context. *)
  val gaussianEm : unit -> context

  (* `customContext {name, rules}` builds a custom equivalency context from explicit bidirectional rules. *)
  val customContext : {name : string, rules : equivalency_rule list} -> context

  (* `composeContexts (name, ctxs)` merges multiple equivalency contexts in priority order. *)
  val composeContexts : string * context list -> context

  (* `contextName ctx` returns the descriptive name of `ctx`. *)
  val contextName : context -> string

  (* `contextRules ctx` returns the equivalency rules contained in `ctx`. *)
  val contextRules : context -> equivalency_rule list
end
