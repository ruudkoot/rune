(* The classes and instances of Haskell 98's checker (the haskell98
   roadmap's M13; the Report's 4.3): every class and instance of the
   program, for entailment. Instances are not names: every instance a
   program declares, or derives, is in force in all of it.

   Area: Compiler and languages *)
signature HS_CLASSES =
sig
  (* A class: its key, its superclasses' assertions, its methods' keys,
     in order, its parameters' kinds, its defaults and its dependencies.

     A class of Haskell 98 has one parameter, and each of its superclasses'
     assertions is at it. The assertions are over the parameters, `TGen 0`
     to `TGen (n - 1)`. The defaults are keys, in the methods' order: what
     an instance of another module that leaves a method out is made of
     (4.3.2), so that a default given or taken away moves the class's
     fingerprint. The superclasses are the direct ones, and the defaults
     the methods it gives a default. A functional dependency is the places
     of the parameters that determine and of those they determine, each in
     order, as the class writes it (the haskell2010 roadmap's M23); a class
     without FunctionalDependencies has none. *)
  type class = {key : string, supers : HsTypes.pred list, methods : string list, kinds : HsTypes.kind list,
                defaults : string list, fundeps : (int list * int list) list}

  (* How an instance may overlap another, by GHC's pragmas (the roadmap's
     M22).

     Not at all, as Haskell 98's; a more specific one may take its place
     (OVERLAPPABLE); it may take a less specific one's (OVERLAPPING); both
     (OVERLAPS, and every instance of a module under OverlappingInstances);
     or both, and chosen whatever another that is not chosen could match
     once a type is known (INCOHERENT). *)
  datatype overlap = Exclusive | Overlappable | Overlapping | Overlaps | Incoherent

  (* An instance `C t1 ... tn`: its identity, class, type constructor,
     number of variables, and head over `TGen 0` to `TGen (vars - 1)`.

     With them, its context over the same variables, whether it is
     derived, the module that declares it, and how it may overlap another.
     The type constructor is that of a head of Haskell 98's shape,
     `C (T a1 ... ak)`, by which `findInstance` finds it, where the
     instance overlaps none; "" for any other, found by matching its head
     (`ofClass`), whose identity is its head written flat (`flexId`). *)
  type instance = {id : string, cls : string, tycon : string, vars : int, head : HsTypes.ty list,
                   ctx : HsTypes.pred list, derived : bool, home : string, overlap : overlap}

  (* `simpleHead (tycon, vars)` is the head of Haskell 98's shape at
     `tycon`, of `vars` variables: `[T a1 ... ak]`. *)
  val simpleHead : string * int -> HsTypes.ty list

  (* `flexId (cls, head)` is the identity of an instance found by
     matching: its class and its head written flat, as Core reads one
     name, `C@{Prelude.Int,g0}`. *)
  val flexId : string * HsTypes.ty list -> string

  (* `isSimple c` is whether `c` is of Haskell 98's shape: one parameter,
     each superclass's assertion at it.

     Its superclasses' dictionaries are named by their classes; another
     class's by `superTag`. *)
  val isSimple : class -> bool

  (* `superTag (c, (i, s))` names the field of `c`'s dictionary of its
     `i`th superclass assertion `s`: the class of `s` where `c` is simple,
     else that and `i`, `S/i`. *)
  val superTag : class * (int * HsTypes.pred) -> string

  (* `superNames c` is the classes of `c`'s superclasses' assertions, in
     order. *)
  val superNames : class -> string list

  (* The classes and instances of a program. *)
  type env

  (* No class and no instance. *)
  val empty : env
  (* `addClass (env, c)` is `env` with the class `c`. *)
  val addClass : env * class -> env
  (* `addInstance (env, i)` is `env` with the instance `i`. *)
  val addInstance : env * instance -> env

  (* `withContext (env, id, ctx)` is `env` with the context of the
     instance `id` replaced, as deriving's fixpoint does. *)
  val withContext : env * string * HsTypes.pred list -> env

  (* `findClass (env, key)` is the class of `key`. *)
  val findClass : env * string -> class option
  (* `findInstance (env, cls, tycon)` is the instance of `cls` at `tycon`,
     a read of the instance's, found or not (HsUsage, H2). *)
  val findInstance : env * string * string -> instance option
  (* `instances env` is every instance of `env`. *)
  val instances : env -> instance list

  (* `instanceById (env, id)` is the instance `id`, a read of nothing. *)
  val instanceById : env * string -> instance option

  (* `ofClass (env, cls)` is every instance of the class `cls`, by their
     identities, a read of them all (HsUsage's instance of `cls` at "",
     the roadmap's M22). *)
  val ofClass : env * string -> instance list

  (* `byMatching (env, cls)` is whether the instances of `cls` are found by
     matching their heads.

     They are where the class has several parameters, or an instance of it
     is not of Haskell 98's shape or may overlap. *)
  val byMatching : env * string -> bool

  (* `instancesOf (env, homes)` is every instance of `env` that a module of
     `homes` declares, in the order of `instances env`.

     It costs as those, not as every instance (build-cache-issues.md,
     issue 39). *)
  val instancesOf : env * string list -> instance list

  (* `classList env` is every class of `env`. *)
  val classList : env -> class list

  (* `classesAt (env, prefixes)` is every class of `env` whose key begins
     with one of `prefixes`.

     A prefix's classes come after those of the prefixes before it, each
     prefix's in the order of `classList env`. *)
  val classesAt : env * string list -> class list

  (* `instanceId (cls, tycon)` is the identity of the instance of `cls`
     at `tycon`. *)
  val instanceId : string * string -> string

  (* `showInstance id` is the instance `id` as a message names it: its
     class and its type constructor. *)
  val showInstance : string -> string

  (* `superPath (env, c, s)` is the classes from `c` to its superclass `s`,
     `c` first and `s` last.

     Each is the direct superclass of the one before, by the classes of its
     assertions (`superNames`); NONE where `s` is no superclass of `c`. *)
  val superPath : env * string * string -> string list option

  (* `superclasses (env, c)` is every superclass of `c`, through, by the
     classes of their assertions. *)
  val superclasses : env * string -> string list
end
