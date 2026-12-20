(* Full ANSI Common Lisp Chapter 11 packages, symbol interning, name-conflict
   detection and resolution, `DEFPACKAGE`, package iterators, and opt-in
   Package-Local Nicknames (docs/plans/language/lisp.md, M3).

   Initializes `COMMON-LISP` (`CL`) with all 978 standardized symbols exported,
   `COMMON-LISP-USER` (`CL-USER`) using `CL`, and `KEYWORD` with
   self-evaluating external constants.

   Area: Compiler and languages *)
signature CL_PACKAGE =
sig
  (* ---- Types and exceptions ---- *)

  (* Mutable ANSI Common Lisp package descriptor. *)
  type package

  (* Package system registry holding live packages, name/nickname tables, and
     opt-in extension flags. *)
  type registry

  (* Accessibility status of a symbol within a package (`find-symbol`). *)
  datatype status =
      Internal
    | External
    | Inherited

  (* Symbol visibility selector for `packageIterator` (`with-package-iterator`). *)
  datatype symbol_type =
      IterInternal
    | IterExternal
    | IterInherited

  (* Classification of CLHS section 11.1.1.2.5 / Chapter 11 package errors and name
     conflicts. *)
  datatype conflict_kind =
      ImportConflict
    | ExportConflict
    | ExportInaccessible
    | UsePackageConflict
    | UninternConflict
    | DeleteUsedConflict

  (* Structured record describing a correctable Chapter 11 package conflict. *)
  type conflict = {
    kind : conflict_kind,
    targetPkg : package,
    symName : string,
    existing : ClSym.sym option,
    incoming : ClSym.sym list,
    message : string
  }

  (* Restart action chosen by a conflict resolver callback. *)
  datatype resolution =
      KeepExisting
    | UseIncoming of ClSym.sym
    | UninternExisting
    | ShadowSymbol of ClSym.sym
    | ContinueAction
    | AbortConflict

  (* Callback invoked to resolve correctable Chapter 11 conflicts. *)
  type resolver = conflict -> resolution

  (* Declarative specification corresponding to ANSI `DEFPACKAGE` clauses. *)
  type defpackage_spec = {
    name : string,
    nicknames : string list,
    documentation : string option,
    size : int option,
    shadows : string list,
    shadowingImportFrom : (string * string list) list,
    use : string list option,
    importFrom : (string * string list) list,
    interns : string list,
    exports : string list,
    localNicknames : (string * string) list
  }

  (* Raised on unresolvable package errors, deleted-package operations, or
     aborted Chapter 11 name conflicts. *)
  exception PackageError of {pkgName : string option, message : string}

  (* ---- Registry and standard packages ---- *)

  (* `newRegistry ()` creates a strict ANSI package registry with `COMMON-LISP`
     (978 exports), `COMMON-LISP-USER`, `KEYWORD`, and PLN disabled. *)
  val newRegistry : unit -> registry

  (* `newRegistryWith {plnEnabled}` creates a package registry with optional
     Package-Local Nicknames enabled according to `plnEnabled`. *)
  val newRegistryWith : {plnEnabled : bool} -> registry

  (* `plnEnabled reg` returns `true` iff Package-Local Nicknames are enabled
     in `reg`. *)
  val plnEnabled : registry -> bool

  (* `setPlnEnabled (reg, flag)` enables or disables Package-Local Nicknames in
     `reg`. *)
  val setPlnEnabled : registry * bool -> unit

  (* `clPackage reg` returns the `COMMON-LISP` (`CL`) package of `reg`. *)
  val clPackage : registry -> package

  (* `clUserPackage reg` returns the `COMMON-LISP-USER` (`CL-USER`) package of
     `reg`. *)
  val clUserPackage : registry -> package

  (* `keywordPackage reg` returns the `KEYWORD` package of `reg`. *)
  val keywordPackage : registry -> package

  (* The 978 standardized external symbol names of `COMMON-LISP` in sorted
     ASCII order. *)
  val allClSymbolNames : string list

  (* The 25 standardized special operator names of `COMMON-LISP`. *)
  val specialOperatorNames : string list

  (* `strictResolver c` aborts every conflict with `AbortConflict`, causing
     `PackageError`. *)
  val strictResolver : resolver

  (* ---- Package accessors and lifecycle ---- *)

  (* `packageId p` returns the unique monotonic integer ID of `p`. *)
  val packageId : package -> int

  (* `packageEqual (a, b)` returns `true` iff `a` and `b` are the same package. *)
  val packageEqual : package * package -> bool

  (* `packageName p` returns `SOME name` of `p`, or `NONE` if `p` has been
     deleted. *)
  val packageName : package -> string option

  (* `packageNicknames p` returns the nicknames of `p` (`[]` if deleted). *)
  val packageNicknames : package -> string list

  (* `packageUseList p` returns the packages used by `p` (`package-use-list`). *)
  val packageUseList : package -> package list

  (* `packageUsedByList p` returns the packages that use `p`
     (`package-used-by-list`). *)
  val packageUsedByList : package -> package list

  (* `packageShadowingSymbols p` returns the shadowing symbols present in `p`. *)
  val packageShadowingSymbols : package -> ClSym.sym list

  (* `packageDocumentation p` returns the documentation string of `p`, if any. *)
  val packageDocumentation : package -> string option

  (* `setPackageDocumentation (p, docOpt)` sets the documentation string of `p`.

     Raises: `PackageError` if `p` has been deleted. *)
  val setPackageDocumentation : package * string option -> unit

  (* `isDeleted p` returns `true` iff `p` has been deleted by `deletePackage`. *)
  val isDeleted : package -> bool

  (* `findPackage (reg, name)` looks up a live package by primary name or
     global nickname. *)
  val findPackage : registry * string -> package option

  (* `findPackageIn (reg, curPkg, name)` looks up `name` in `curPkg`'s local
     nicknames first when PLN is enabled, falling back to `findPackage`. *)
  val findPackageIn : registry * package * string -> package option

  (* `listAllPackages reg` returns all live packages in `reg` in creation
     order. *)
  val listAllPackages : registry -> package list

  (* `makePackage (reg, {name, nicknames, use})` creates a new package with the
     given name, nicknames, and used packages.

     Raises: `PackageError` on name/nickname collisions, deleted `use`
     packages, or unresolved `use` name conflicts. *)
  val makePackage : registry * {
    name : string,
    nicknames : string list,
    use : package list
  } -> package

  (* `renamePackage (reg, p, newName, newNicknames)` changes the name and
     nicknames of `p` and returns `p`.

     Raises: `PackageError` if `p` is deleted or a name/nickname belongs to
     another package. *)
  val renamePackage : registry * package * string * string list -> package

  (* `deletePackage (reg, p)` deletes `p` strictly (failing if used by other
     packages), returning `false` if already deleted.

     Raises: `PackageError` if `p` is standard or still used by another package. *)
  val deletePackage : registry * package -> bool

  (* `deletePackageWith (reg, r, p)` deletes `p`, invoking `r` if `p` is still
     used by other packages.

     Raises: `PackageError` if `p` is standard or `r` aborts. *)
  val deletePackageWith : registry * resolver * package -> bool

  (* ---- Symbol interning, accessibility, and conflicts ---- *)

  (* `intern (reg, name, p)` finds or creates a symbol named `name` in `p`,
     returning `(sym, statusOpt)` where `statusOpt` is `NONE` if newly created.

     Raises: `PackageError` if `p` has been deleted. *)
  val intern : registry * string * package -> ClSym.sym * status option

  (* `findSymbol (name, p)` searches `p` and its use list for a symbol named
     `name`, returning its accessibility status or `NONE`.

     Raises: `PackageError` if `p` has been deleted. *)
  val findSymbol : string * package -> (ClSym.sym * status) option

  (* `findAllSymbols (reg, name)` returns all distinct symbols named `name`
     present in any live package of `reg`. *)
  val findAllSymbols : registry * string -> ClSym.sym list

  (* `unintern (reg, s, p)` strictly removes present symbol `s` from `p`,
     clearing `s`'s home package if it was `p`.

     Raises: `PackageError` if `p` is deleted or removal exposes a name
     conflict. *)
  val unintern : registry * ClSym.sym * package -> bool

  (* `uninternWith (reg, r, s, p)` removes present symbol `s` from `p`,
     invoking `r` if removal exposes an inheritance conflict.

     Raises: `PackageError` if `p` is deleted or `r` aborts. *)
  val uninternWith : registry * resolver * ClSym.sym * package -> bool

  (* `export (reg, syms, p)` strictly exports accessible symbols `syms` from
     `p`.

     Raises: `PackageError` on inaccessible symbols, deleted packages, or
     name conflicts in using packages. *)
  val export : registry * ClSym.sym list * package -> unit

  (* `exportWith (reg, r, syms, p)` exports `syms` from `p`, invoking `r` on
     inaccessible symbols or name conflicts in using packages.

     Raises: `PackageError` if `p` is deleted or `r` aborts. *)
  val exportWith : registry * resolver * ClSym.sym list * package -> unit

  (* `unexport (syms, p)` demotes external symbols `syms` of `p` back to
     internal (no-op on internal/inherited symbols).

     Raises: `PackageError` if `p` is deleted, `p` is `KEYWORD`, or a symbol
     is not accessible in `p`. *)
  val unexport : ClSym.sym list * package -> unit

  (* `import (reg, syms, p)` strictly imports `syms` into `p` as internal
     symbols, setting home package to `p` when previously uninterned.

     Raises: `PackageError` if `p` is deleted or a name conflict occurs. *)
  val import : registry * ClSym.sym list * package -> unit

  (* `importWith (reg, r, syms, p)` imports `syms` into `p`, invoking `r` on
     name conflicts.

     Raises: `PackageError` if `p` is deleted or `r` aborts. *)
  val importWith : registry * resolver * ClSym.sym list * package -> unit

  (* `shadow (reg, names, p)` ensures each name in `names` is shadowed by a
     present symbol in `p` without signaling conflicts.

     Raises: `PackageError` if `p` has been deleted. *)
  val shadow : registry * string list * package -> unit

  (* `shadowingImport (reg, syms, p)` imports `syms` into `p` as shadowing
     symbols, uninterning any conflicting present symbols.

     Raises: `PackageError` if `p` has been deleted. *)
  val shadowingImport : registry * ClSym.sym list * package -> unit

  (* `usePackage (reg, uses, p)` strictly adds `uses` to `p`'s use list.

     Raises: `PackageError` if any package is deleted or a name conflict occurs. *)
  val usePackage : registry * package list * package -> unit

  (* `usePackageWith (reg, r, uses, p)` adds `uses` to `p`'s use list,
     invoking `r` on any section 11.1.1.2.5 name conflicts.

     Raises: `PackageError` if any package is deleted or `r` aborts. *)
  val usePackageWith : registry * resolver * package list * package -> unit

  (* `unusePackage (uses, p)` removes `uses` from `p`'s use list.

     Raises: `PackageError` if `p` has been deleted. *)
  val unusePackage : package list * package -> unit

  (* `gentemp (reg, prefix, p)` interns a fresh symbol starting with `prefix`
     whose name was not previously accessible in `p` (`CL:GENTEMP`).

     Raises: `PackageError` if `p` has been deleted. *)
  val gentemp : registry * string * package -> ClSym.sym

  (* ---- Package iterators and DEFPACKAGE ---- *)

  (* `presentSymbols p` returns all external and internal `(sym, status)` pairs
     present in `p` in deterministic order.

     Raises: `PackageError` if `p` has been deleted. *)
  val presentSymbols : package -> (ClSym.sym * status) list

  (* `externalSymbols p` returns all external symbols of `p` in sorted name
     order.

     Raises: `PackageError` if `p` has been deleted. *)
  val externalSymbols : package -> ClSym.sym list

  (* `inheritedSymbols p` returns all non-shadowed inherited symbols of `p` in
     deterministic order.

     Raises: `PackageError` if `p` has been deleted. *)
  val inheritedSymbols : package -> ClSym.sym list

  (* `packageIterator (pkgs, types)` returns a stateful iterator yielding
     `SOME (sym, status, pkg)` or `NONE` per `with-package-iterator`.

     Raises: `PackageError` if `types` is empty or any package is deleted. *)
  val packageIterator : package list * symbol_type list -> unit -> (ClSym.sym * status * package) option

  (* `defpackage (reg, spec)` strictly creates or updates a package according
     to ANSI `DEFPACKAGE` clause ordering.

     Raises: `PackageError` on missing packages/symbols, PLN in strict mode,
     or unresolved conflicts. *)
  val defpackage : registry * defpackage_spec -> package

  (* `defpackageWith (reg, r, spec)` creates or updates a package per
     `DEFPACKAGE`, invoking `r` on any name conflicts.

     Raises: `PackageError` on missing packages/symbols, PLN in strict mode, or
     if `r` aborts. *)
  val defpackageWith : registry * resolver * defpackage_spec -> package

  (* ---- Package-Local Nicknames (PLN extension) ---- *)

  (* `packageLocalNicknames (reg, p)` returns the `(localNick, targetPkg)`
     bindings configured on `p` (`[]` when PLN is disabled).

     Raises: `PackageError` if `p` has been deleted. *)
  val packageLocalNicknames : registry * package -> (string * package) list

  (* `packageLocallyNicknamedByList (reg, targetPkg)` returns all live packages
     that define a local nickname pointing to `targetPkg`.

     Raises: `PackageError` if `targetPkg` has been deleted. *)
  val packageLocallyNicknamedByList : registry * package -> package list

  (* `addPackageLocalNickname (reg, localNick, targetPkg, inPkg)` defines
     `localNick` for `targetPkg` inside `inPkg`.

     Raises: `PackageError` if PLN is disabled, a package is deleted, or
     `localNick` is reserved (`"CL"`, `"COMMON-LISP"`, `"KEYWORD"`). *)
  val addPackageLocalNickname : registry * string * package * package -> unit

  (* `removePackageLocalNickname (reg, localNick, inPkg)` removes `localNick`
     from `inPkg`, returning `true` if a binding was removed.

     Raises: `PackageError` if PLN is disabled or `inPkg` has been deleted. *)
  val removePackageLocalNickname : registry * string * package -> bool
end
