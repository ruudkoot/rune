(* Core Common Lisp type specifier engine: `TYPEP`, Baker/BDD-backed
   `SUBTYPEP`, `TYPE-OF`, `COERCE`, `UPGRADED-ARRAY-ELEMENT-TYPE`,
   `UPGRADED-COMPLEX-PART-TYPE`, and `DEFTYPE`/class registries
   (docs/plans/language/lisp.md, M7, M12).

   Area: Compiler and languages *)
signature CL_SUBTYPE =
sig
  (* Numeric interval endpoint for `(INTEGER lo hi)` and related specifiers. *)
  datatype bound =
      BoundOpen                (* `*` unbounded endpoint *)
    | BoundInc of ClVal.cl_val (* inclusive numeric endpoint *)
    | BoundExc of ClVal.cl_val (* exclusive numeric endpoint `(n)` *)

  (* Classification of a registered Common Lisp class or struct metatype. *)
  datatype class_kind =
      ClassBuiltIn    (* disjoint built-in class *)
    | ClassStructure  (* single-inheritance `DEFSTRUCT` structure class *)
    | ClassStandard   (* multiple-inheritance CLOS standard class *)
    | ClassCondition  (* multiple-inheritance condition class *)

  (* Parsed Common Lisp type specifier AST. *)
  datatype type_spec =
      TSAtom of ClVal.cl_val
    | TSAnd of type_spec list
    | TSOr of type_spec list
    | TSNot of type_spec
    | TSMember of ClVal.cl_val list
    | TSEql of ClVal.cl_val
    | TSSatisfies of ClVal.cl_val
    | TSCons of type_spec * type_spec
    | TSNumRange of string * bound * bound
    | TSMod of IntInf.int
    | TSSignedByte of int option
    | TSUnsignedByte of int option
    | TSArray of {simple : bool, elem : type_spec option, dims : int option list option}
    | TSComplex of type_spec option
    | TSFunction of {args : ClVal.cl_val option, ret : type_spec option}
    | TSValues of {req : type_spec list, opt : type_spec list, rest : type_spec option}
    | TSUnknown of ClVal.cl_val

  (* ---- Extensible hooks (`M12` / `M17`) ---- *)

  (* Callback type for expanding user `DEFTYPE` specifiers. *)
  type deftype_hook = ClVal.cl_val -> ClVal.cl_val option

  (* Callback type for custom `TYPEP` checks. *)
  type typep_hook = ClVal.cl_val * ClVal.cl_val -> bool option

  (* Callback type for custom `SUBTYPEP` checks. *)
  type subtypep_hook = ClVal.cl_val * ClVal.cl_val -> (bool * bool) option

  (* Callback type for custom `COERCE` targets. *)
  type coerce_hook = ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val option

  (* Callback type for custom `TYPE-OF` descriptors. *)
  type type_of_hook = ClVal.cl_val -> ClVal.cl_val option

  (* Hook to expand user `DEFTYPE` specifiers (`!deftypeHook spec`). *)
  val deftypeHook : deftype_hook ref

  (* Hook to evaluate custom `TYPEP` checks (`(obj, spec)`). *)
  val typepHook : typep_hook ref

  (* Hook to evaluate custom `SUBTYPEP` checks (`(t1, t2)` -> `SOME (sub, certain)`). *)
  val subtypepHook : subtypep_hook ref

  (* Hook for custom `COERCE` targets (`(obj, spec)`). *)
  val coerceHook : coerce_hook ref

  (* Hook for custom `TYPE-OF` descriptors (`!typeOfHook obj`). *)
  val typeOfHook : type_of_hook ref

  (* ---- DEFTYPE and class hierarchy registries ---- *)

  (* `registerDeftype (name, expander)` registers a `DEFTYPE` expander for `name`. *)
  val registerDeftype : ClSym.sym * (ClVal.cl_val list -> ClVal.cl_val) -> unit

  (* `unregisterDeftype name` removes any registered `DEFTYPE` expander for `name`. *)
  val unregisterDeftype : ClSym.sym -> unit

  (* `expandDeftype spec` recursively expands `DEFTYPE` specifiers in `spec`. *)
  val expandDeftype : ClVal.cl_val -> ClVal.cl_val

  (* `registerClass spec` registers a class or struct with its kind and direct superclasses. *)
  val registerClass : {name : ClSym.sym, kind : class_kind, superclasses : ClSym.sym list} -> unit

  (* `clearRegisteredClasses ()` removes all dynamically registered classes. *)
  val clearRegisteredClasses : unit -> unit

  (* ---- Core operations ---- *)

  (* `parseTypeSpec specVal` parses a Common Lisp symbol or list type specifier. *)
  val parseTypeSpec : ClVal.cl_val -> type_spec

  (* `typeOf obj` returns the most specific ANSI `TYPE-OF` descriptor for `obj`. *)
  val typeOf : ClVal.cl_val -> ClVal.cl_val

  (* `typep (obj, typeSpec)` tests whether `obj` belongs to `typeSpec`. *)
  val typep : ClVal.cl_val * ClVal.cl_val -> bool

  (* `subtypep (t1, t2)` returns `(isSubtype, isCertain)` using Baker/BDD normalization. *)
  val subtypep : ClVal.cl_val * ClVal.cl_val -> bool * bool

  (* `coerce (obj, targetType)` converts `obj` to `targetType` or signals `TYPE-ERROR`. *)
  val coerce : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val

  (* `upgradedArrayElementType spec` returns the specialized array element type for `spec`. *)
  val upgradedArrayElementType : ClVal.cl_val -> ClVal.cl_val

  (* `upgradedComplexPartType spec` returns the upgraded complex part type for `spec`. *)
  val upgradedComplexPartType : ClVal.cl_val -> ClVal.cl_val
end
