(* Frozen SML support layer loader, ABI symbol index, and cross-unit linker for
   compiled Prolog programs (`docs/plans/language/prolog.md`, D6 and M8).

   `SupportAbi` loads precompiled `.rbu` bytecode units produced by
   `rune --units --emit-units`, extracts each exported SML function's link key,
   arity, and low-level representation signature, and links compiled Prolog
   `Link.unitCode` units on top of the support layer through Rune's `Link`
   interface checker.

   Area: Compiler and languages *)
signature SUPPORT_ABI =
sig
  (* ---- Types and exceptions ---- *)

  (* Raised when a support layer directory, manifest, unit file, or target
     specification is invalid or inconsistent. *)
  exception SupportError of string

  (* An exported SML function entry in a precompiled support layer. *)
  type symbol = {
    name : string,        (* exported SML function label, e.g. `"PlSupport.rt_unify"` *)
    key : Link.key,       (* `{unit, number}` link key for cross-unit imports *)
    arity : int,          (* number of direct `CallK` parameters expected by this entry *)
    paramReps : int list, (* `Low.repCode` of each parameter (`[]` for stack units) *)
    resultRep : int       (* `Low.repCode` of the return value (`0` for stack units) *)
  }

  (* A loaded frozen SML support layer with its ordered units and symbol index. *)
  type layer

  (* ---- Loading and constructing layers ---- *)

  (* `empty target` creates an empty support layer for bytecode `target`
     (`"registers"` or `"stack"`), suitable for standalone compilation.

     Raises: `SupportError` if `target` is neither `"registers"` nor `"stack"`. *)
  val empty : string -> layer

  (* `fromUnits (fingerprint, units)` indexes preloaded `units` sharing
     instruction-set `fingerprint` into a support layer.

     Raises: `SupportError` if `fingerprint` matches neither the register nor
     the stack instruction set. *)
  val fromUnits : int * Link.unitCode list -> layer

  (* `loadFiles paths` reads the `.rbu` unit files at `paths` in order via
     `UnitFile.readFile` and indexes their exported functions.

     Raises: `SupportError` if `paths` is empty, any file cannot be read or
     decoded, or the units disagree on their instruction-set fingerprint. *)
  val loadFiles : string list -> layer

  (* `loadDir dir` reads the `units` manifest written by
     `rune --units --emit-units` inside `dir`, loads every listed `.rbu` file in
     order, and indexes their exported functions. A listed path is taken from
     the working directory if a file is there, else by its file's name in
     `dir`, else joined to `dir`: the manifest's paths are the build tree's
     (`bin/rprolog.support.layer/registers/...`), and the layer is found from
     any directory.

     Raises: `SupportError` if `dir/units` is missing, empty, or any unit fails
     to load. *)
  val loadDir : string -> layer

  (* ---- Inspecting symbols and units ---- *)

  (* `target layer` returns `"registers"` or `"stack"` according to `layer`'s
     instruction-set fingerprint. *)
  val target : layer -> string

  (* `fingerprint layer` returns the bytecode instruction-set fingerprint of
     `layer`. *)
  val fingerprint : layer -> int

  (* `units layer` returns the loaded support `Link.unitCode` list in link
     order. *)
  val units : layer -> Link.unitCode list

  (* `symbols layer` returns all exported symbols in `layer` in deterministic
     unit and export order. *)
  val symbols : layer -> symbol list

  (* `find (layer, name)` returns the canonical exported symbol for `name`,
     preferring a 1-argument entry when multiple arities share `name`, or
     `NONE` if absent. *)
  val find : layer * string -> symbol option

  (* `findWithArity (layer, name, arity)` returns the exported symbol named
     `name` taking exactly `arity` direct parameters, or `NONE` if absent. *)
  val findWithArity : layer * string * int -> symbol option

  (* `findAll (layer, name)` returns every exported symbol named `name`,
     ordered deterministically by ascending arity. *)
  val findAll : layer * string -> symbol list

  (* `formatManifest layer` renders a deterministic plain-text ABI manifest
     describing every exported symbol in `layer`. *)
  val formatManifest : layer -> string

  (* `writeManifest (layer, path)` writes `formatManifest layer` to `path`.

     Raises: `SupportError` if `path` cannot be written. *)
  val writeManifest : layer * string -> unit

  (* ---- Linking ---- *)

  (* `linkProgram {supportUnits, prologUnits, target}` links `supportUnits`
     ahead of `prologUnits` for `target` (`"registers"` or `"stack"`) using
     `Link.program`, validating every cross-unit ABI boundary.

     Raises: `SupportError` if `target` is unknown.
     Raises: `Link.Mismatch` if any cross-unit call or global representation
     disagrees with the support layer. *)
  val linkProgram : {
    supportUnits : Link.unitCode list,
    prologUnits : Link.unitCode list,
    target : string
  } -> Code.program

  (* `linkWithSupport {supportUnits, prologUnits, target, out}` links
     `supportUnits` ahead of `prologUnits` for `target` and writes the linked
     `.rbc` program to `out`.

     Raises: `SupportError` if `target` is unknown.
     Raises: `Link.Mismatch` if any cross-unit call or global representation
     disagrees with the support layer. *)
  val linkWithSupport : {
    supportUnits : Link.unitCode list,
    prologUnits : Link.unitCode list,
    target : string,
    out : string
  } -> unit
end
