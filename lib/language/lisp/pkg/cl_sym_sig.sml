(* Common Lisp Lisp-2 symbol descriptors, canonical `CL:NIL` / `CL:T`
   singletons, `gensym`, and polymorphic Lisp-2 symbol-cell registries
   (docs/plans/language/lisp.md, M3).

   Keeps symbol descriptors (`sym`) independent of `ClVal` while providing
   a polymorphic `'v cell` / `'v registry` so `syntax`, `expand`, `core`,
   and `runtime` can share symbol identity without circular dependencies.

   Area: Compiler and languages *)
signature CL_SYM =
sig
  (* ---- Types and exceptions ---- *)

  (* Lisp-2 symbol descriptor carrying unique integer identity, print name,
     optional home package ID, and mutable symbol flags. *)
  type sym

  (* Polymorphic Lisp-2 symbol slot cell storing value, function, `setf`
     function, and property-list references for a symbol. *)
  type 'v cell

  (* Polymorphic Lisp-2 slot registry mapping symbol IDs to `'v cell` records
     with canonical `NIL`, `T`, and `KEYWORD` self-evaluating bindings. *)
  type 'v registry

  (* Mutable state tracking `*gensym-counter*` for `gensym`. *)
  type gensym_state

  (* Argument selector for `gensym`: default `"G"` and counter, explicit string
     prefix, or explicit non-negative integer suffix without advancing the
     counter. *)
  datatype gensym_arg =
      GensymDefault
    | GensymPrefix of string
    | GensymCounter of IntInf.int

  (* Raised when reading the value slot of an unbound symbol. *)
  exception UnboundVariable of sym

  (* Raised when reading the function or `setf`-function slot of an unbound
     symbol. *)
  exception UndefinedFunction of sym

  (* Raised when mutating or unbinding the value of a constant symbol such as
     `NIL`, `T`, or a keyword. *)
  exception ConstantSymbol of sym

  (* ---- Canonical package IDs and singletons ---- *)

  (* Canonical package ID (`0`) of `COMMON-LISP`. *)
  val clPkgId : int

  (* Canonical package ID (`1`) of `COMMON-LISP-USER`. *)
  val clUserPkgId : int

  (* Canonical package ID (`2`) of `KEYWORD`. *)
  val keywordPkgId : int

  (* Canonical `CL:NIL` symbol descriptor (`id = 0`, name `"NIL"`, home package
     `CL`, constant). *)
  val nilSym : sym

  (* Canonical `CL:T` symbol descriptor (`id = 1`, name `"T"`, home package
     `CL`, constant). *)
  val tSym : sym

  (* ---- Symbol descriptor accessors and predicates ---- *)

  (* `id s` returns the unique dense integer identifier of `s`. *)
  val id : sym -> int

  (* `name s` returns the print name of `s` (`symbol-name`). *)
  val name : sym -> string

  (* `homePkgId s` returns the home package ID of `s`, or `NONE` if `s` is
     uninterned. *)
  val homePkgId : sym -> int option

  (* `setHomePkgId (s, pkgOpt)` updates the home package ID of `s` and keeps
     its keyword flag synchronized with `keywordPkgId`. *)
  val setHomePkgId : sym * int option -> unit

  (* `isNil s` returns `true` iff `s` is the canonical `CL:NIL` descriptor. *)
  val isNil : sym -> bool

  (* `isT s` returns `true` iff `s` is the canonical `CL:T` descriptor. *)
  val isT : sym -> bool

  (* `isKeyword s` returns `true` iff `s` has home package `KEYWORD`. *)
  val isKeyword : sym -> bool

  (* `isConstant s` returns `true` iff `s` is marked constant (`constantp`). *)
  val isConstant : sym -> bool

  (* `setConstant (s, flag)` sets or clears the constant flag on `s`. *)
  val setConstant : sym * bool -> unit

  (* `isSpecial s` returns `true` iff `s` is proclaimed special. *)
  val isSpecial : sym -> bool

  (* `setSpecial (s, flag)` sets or clears the special-variable flag on `s`. *)
  val setSpecial : sym * bool -> unit

  (* `isSpecialOp s` returns `true` iff `s` names an ANSI special operator. *)
  val isSpecialOp : sym -> bool

  (* `setSpecialOp (s, flag)` sets or clears the special-operator flag on `s`. *)
  val setSpecialOp : sym * bool -> unit

  (* `isMacro s` returns `true` iff `s` is marked as a global macro. *)
  val isMacro : sym -> bool

  (* `setMacro (s, flag)` sets or clears the macro flag on `s`. *)
  val setMacro : sym * bool -> unit

  (* `isSelfEvaluating s` returns `true` iff `s` evaluates to itself (`NIL`,
     `T`, or a `KEYWORD` symbol). *)
  val isSelfEvaluating : sym -> bool

  (* `equal (a, b)` returns `true` iff `a` and `b` are the identical symbol
     (`EQ`). *)
  val equal : sym * sym -> bool

  (* `compare (a, b)` orders `a` and `b` deterministically by symbol ID. *)
  val compare : sym * sym -> order

  (* `hash s` returns a deterministic hash word derived from `s`'s symbol ID. *)
  val hash : sym -> word

  (* ---- Symbol constructors and gensym ---- *)

  (* `makeSymbol sname` creates a fresh uninterned symbol named `sname`. *)
  val makeSymbol : string -> sym

  (* `makeInterned (sname, pkgId)` creates a fresh symbol named `sname` with
     home package `pkgId`, marking it keyword and constant when `pkgId` is
     `keywordPkgId`. *)
  val makeInterned : string * int -> sym

  (* `copySymbol (s, copyProps)` creates a fresh uninterned symbol with the
     same print name as `s`. *)
  val copySymbol : sym * bool -> sym

  (* `newGensymState ()` allocates a fresh `*gensym-counter*` initialized to `0`. *)
  val newGensymState : unit -> gensym_state

  (* `gensymCounter st` returns the current `*gensym-counter*` of `st`. *)
  val gensymCounter : gensym_state -> IntInf.int

  (* `setGensymCounter (st, n)` sets `*gensym-counter*` of `st` to `n`.

     Raises: `Domain` if `n < 0`. *)
  val setGensymCounter : gensym_state * IntInf.int -> unit

  (* `gensym (st, arg)` creates a fresh uninterned symbol per `CL:GENSYM`.

     Raises: `Domain` if `arg` is `GensymCounter n` with `n < 0`. *)
  val gensym : gensym_state * gensym_arg -> sym

  (* ---- Polymorphic Lisp-2 cell registry ---- *)

  (* `newRegistry {unbound, nilVal, tVal, wrapSym}` creates a Lisp-2 slot
     registry parameterized over the host value representation `'v`. *)
  val newRegistry : {
    unbound : 'v,
    nilVal : 'v,
    tVal : 'v,
    wrapSym : sym -> 'v
  } -> 'v registry

  (* `cellOf (reg, s)` returns the canonical `'v cell` for `s` in `reg`,
     initializing `NIL`, `T`, and `KEYWORD` self-values on first access. *)
  val cellOf : 'v registry * sym -> 'v cell

  (* `cellSym cell` returns the underlying symbol descriptor of `cell`. *)
  val cellSym : 'v cell -> sym

  (* `cellValRef cell` returns the mutable value reference of `cell` for fast
     shallow dynamic binding (`SpecRef`/`SpecSet`). *)
  val cellValRef : 'v cell -> 'v ref

  (* `cellBoundRef cell` returns the mutable bound-status reference of `cell`. *)
  val cellBoundRef : 'v cell -> bool ref

  (* `cellPlistRef cell` returns a mutable raw plist value reference initialized
     to `nilVal` for runtime cons-list plist integration. *)
  val cellPlistRef : 'v cell -> 'v ref

  (* `boundp (reg, s)` returns `true` iff `s` has a value binding in `reg`. *)
  val boundp : 'v registry * sym -> bool

  (* `symbolValue (reg, s)` returns the current value of `s` in `reg`.

     Raises: `UnboundVariable` if `s` is unbound in `reg`. *)
  val symbolValue : 'v registry * sym -> 'v

  (* `setSymbolValue (reg, s, v)` binds the value of `s` to `v` in `reg`.

     Raises: `ConstantSymbol` if `s` is constant (`NIL`, `T`, keyword, or
     constant). *)
  val setSymbolValue : 'v registry * sym * 'v -> unit

  (* `setSymbolValueInit (reg, s, v)` sets the value of `s` to `v` even when
     `s` is marked constant, for `defconstant` and runtime boot. *)
  val setSymbolValueInit : 'v registry * sym * 'v -> unit

  (* `makunbound (reg, s)` removes the value binding of `s` in `reg` and
     returns `s`.

     Raises: `ConstantSymbol` if `s` is constant. *)
  val makunbound : 'v registry * sym -> sym

  (* `fboundp (reg, s)` returns `true` iff `s` has a function binding in `reg`. *)
  val fboundp : 'v registry * sym -> bool

  (* `symbolFunction (reg, s)` returns the function binding of `s` in `reg`.

     Raises: `UndefinedFunction` if `s` has no function binding. *)
  val symbolFunction : 'v registry * sym -> 'v

  (* `setSymbolFunction (reg, s, f)` sets the function binding of `s` to `f`. *)
  val setSymbolFunction : 'v registry * sym * 'v -> unit

  (* `fmakunbound (reg, s)` removes the function binding of `s` in `reg` and
     returns `s`. *)
  val fmakunbound : 'v registry * sym -> sym

  (* `setfBoundp (reg, s)` returns `true` iff `(setf s)` has a function
     binding in `reg`. *)
  val setfBoundp : 'v registry * sym -> bool

  (* `symbolSetfFunction (reg, s)` returns the `(setf s)` function binding in
     `reg`.

     Raises: `UndefinedFunction` if `(setf s)` is unbound. *)
  val symbolSetfFunction : 'v registry * sym -> 'v

  (* `setSymbolSetfFunction (reg, s, f)` binds the `(setf s)` function of `s`
     to `f`. *)
  val setSymbolSetfFunction : 'v registry * sym * 'v -> unit

  (* `fmakunboundSetf (reg, s)` removes the `(setf s)` function binding of `s`
     in `reg` and returns `s`. *)
  val fmakunboundSetf : 'v registry * sym -> sym

  (* `symbolPlist (reg, s)` returns the property list pairs of `s` in `reg`. *)
  val symbolPlist : 'v registry * sym -> (sym * 'v) list

  (* `setSymbolPlist (reg, s, entries)` replaces the property list pairs of `s`
     in `reg`. *)
  val setSymbolPlist : 'v registry * sym * (sym * 'v) list -> unit

  (* `getProp (reg, s, ind)` looks up indicator `ind` in `s`'s property list
     using `equal`. *)
  val getProp : 'v registry * sym * sym -> 'v option

  (* `putProp (reg, s, ind, v)` sets indicator `ind` to `v` in `s`'s property
     list and returns `v`. *)
  val putProp : 'v registry * sym * sym * 'v -> 'v

  (* `remProp (reg, s, ind)` removes indicator `ind` from `s`'s property list,
     returning `true` iff an entry was removed. *)
  val remProp : 'v registry * sym * sym -> bool

  (* `copySymbolCell (reg, s, copyProps)` creates an uninterned symbol like `s`.

     When `copyProps` is `true`, copies value, function, `setf` function, and
     property list entries in `reg`. *)
  val copySymbolCell : 'v registry * sym * bool -> sym

  (* `setLazyFunHooks (reg, hooks)` registers callbacks used when a symbol has
     no materialized function cell yet, preserving lazy built-in primitives. *)
  val setLazyFunHooks :
    'v registry * {
      check : sym -> bool,
      lookup : sym -> 'v option,
      beforeUnbind : sym -> unit
    } -> unit

  (* `resetLazyFuns reg` clears `fmakunbound` tombstones recorded in `reg`. *)
  val resetLazyFuns : 'v registry -> unit
end
