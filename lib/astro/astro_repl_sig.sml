(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for core
   `lib/astro` opaque types (`AstroConst.angle`, `AstroTime.t`,
   `AstroTime.eop_table`, `AstroOrbit.sgp4_sat`, `Wcs.t`, `AstroMoc.smoc`,
   `AstroMoc.tmoc`, `AstroMoc.stmoc`, `AstroCosmo.t`, `AstroPhot.epsf`, and
   `AstroSolve.quad_index`).

   When `lib/astro` is loaded in `rune-repl`, `AstroRepl` automatically installs
   custom pretty-printers. In batch programs compiled by `rune`, printer
   registration is a zero-cost no-op.

   Area: Science and engineering

   Equivalents: Astropy `astropy.coordinates.SkyCoord` / `astropy.time.Time`
   `__repr__` formatters; Poly/ML `PolyML.addPrettyPrinter`. *)
signature ASTRO_REPL =
sig
  (* Display options governing `lib/astro` REPL pretty-printers. *)
  type print_options = {
    ascii : bool,      (* Render 7-bit ASCII units instead of UTF-8 symbols (default `false`). *)
    maxItems : int,    (* Maximum preview items or characters in summary previews (default `12`). *)
    precision : int    (* Decimal places used for angles, coordinates, and cosmological parameters (default `3`). *)
  }

  (* Default REPL print options (`ascii = false`, `maxItems = 12`, `precision = 3`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL display options for `lib/astro`. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyAngle depth args a` formats `AstroConst.angle` for `Compiler.addPrettyPrinter`. *)
  val prettyAngle : int -> unit -> AstroConst.angle -> Compiler.pretty

  (* `prettyTime depth args tm` formats `AstroTime.t` for `Compiler.addPrettyPrinter`. *)
  val prettyTime : int -> unit -> AstroTime.t -> Compiler.pretty

  (* `prettyEopTable depth args tab` formats `AstroTime.eop_table` for `Compiler.addPrettyPrinter`. *)
  val prettyEopTable : int -> unit -> AstroTime.eop_table -> Compiler.pretty

  (* `prettySgp4Sat depth args sat` formats `AstroOrbit.sgp4_sat` for `Compiler.addPrettyPrinter`. *)
  val prettySgp4Sat : int -> unit -> AstroOrbit.sgp4_sat -> Compiler.pretty

  (* `prettyWcs depth args w` formats `Wcs.t` for `Compiler.addPrettyPrinter`. *)
  val prettyWcs : int -> unit -> Wcs.t -> Compiler.pretty

  (* `prettySmoc depth args m` formats `AstroMoc.smoc` for `Compiler.addPrettyPrinter`. *)
  val prettySmoc : int -> unit -> AstroMoc.smoc -> Compiler.pretty

  (* `prettyTmoc depth args m` formats `AstroMoc.tmoc` for `Compiler.addPrettyPrinter`. *)
  val prettyTmoc : int -> unit -> AstroMoc.tmoc -> Compiler.pretty

  (* `prettyStmoc depth args m` formats `AstroMoc.stmoc` for `Compiler.addPrettyPrinter`. *)
  val prettyStmoc : int -> unit -> AstroMoc.stmoc -> Compiler.pretty

  (* `prettyCosmo depth args c` formats `AstroCosmo.t` for `Compiler.addPrettyPrinter`. *)
  val prettyCosmo : int -> unit -> AstroCosmo.t -> Compiler.pretty

  (* `prettyEpsf depth args e` formats `AstroPhot.epsf` for `Compiler.addPrettyPrinter`. *)
  val prettyEpsf : int -> unit -> AstroPhot.epsf -> Compiler.pretty

  (* `prettyQuadIndex depth args idx` formats `AstroSolve.quad_index` for `Compiler.addPrettyPrinter`. *)
  val prettyQuadIndex : int -> unit -> AstroSolve.quad_index -> Compiler.pretty

  (* `installPrinters ()` registers all eleven `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
