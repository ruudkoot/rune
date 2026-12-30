(* Built-in group databases and pure external-table hooks (`H73`) for Small,
   Transitive, Primitive, Perfect, and Atlas Simple groups with zero file I/O.

   Ships built-in algorithmic tables offline (SmallGroups of order `<= 64`,
   TransitiveGroups of degree `<= 12`, PrimitiveGroups of degree `<= 20`, and
   small Atlas simple groups) and accepts pure lookup hooks supplied by
   `lib/compat/magma/group` via `MathTables` for external GAP datasets.

   Area: Mathematics

   Equivalents: Magma V2.30 `H73` (`Databases of Groups`), `SmallGroup`,
   `NumberOfSmallGroups`, `IdentifyGroup`, `TransitiveGroup`,
   `NumberOfTransitiveGroups`, `TransitiveGroupIdentification`,
   `PrimitiveGroup`, `NumberOfPrimitiveGroups`, `PerfectGroup`; GAP 4.12.1
   `SmallGroup`, `IdGroup`, `TransitiveGroup`, `PrimitiveGroup`. *)
signature GROUP_DB =
sig
  (* ---- Types ---- *)

  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type pc_group

  (* Concrete group representation returned from a database lookup. *)
  datatype db_group =
      DbPerm of perm_group   (* Finite permutation group representation. *)
    | DbPc of pc_group       (* Finite soluble power-conjugate representation. *)

  (* Entry from the SmallGroups library indexed by `(order, id)` (1-based `id`). *)
  type small_group_entry = {
    order : int,
    id : int,
    name : string,
    group : db_group
  }

  (* Entry from the Transitive, Primitive, or Perfect permutation group libraries. *)
  type perm_db_entry = {
    degree : int,
    id : int,
    name : string,
    order : IntInf.int,
    group : perm_group
  }

  (* Pure I/O-free lookup hook supplying external SmallGroups data beyond built-in tables. *)
  type small_hook = {
    countOfOrder : int -> int option,
    loadPermGens : int * int -> {name : string, degree : int, gens : int vector list} option,
    loadPcSpec : int * int -> {
      name : string,
      relOrders : int vector,
      powers : (int * int) list vector,
      conjugates : (int * int * (int * int) list) list
    } option
  }

  (* Pure I/O-free lookup hook supplying external Transitive/Primitive/Perfect permutation generators. *)
  type perm_hook = {
    countOfDegree : int -> int option,
    loadGens : int * int -> {name : string, order : IntInf.int, gens : int vector list} option
  }

  (* ---- Empty hooks (built-in tables only) ---- *)

  (* Empty `small_hook` consulting only built-in offline SmallGroups tables. *)
  val emptySmallHook : small_hook

  (* Empty `perm_hook` consulting only built-in offline permutation group tables. *)
  val emptyPermHook : perm_hook

  (* ---- SmallGroups (`order <= 64` built-in + `small_hook`) ---- *)

  (* `numberOfSmallGroups hook n` returns `SOME k` giving the number of groups of order `n`, or `NONE` if unavailable.

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: Magma V2.30 `NumberOfSmallGroups`. *)
  val numberOfSmallGroups : small_hook -> int -> int option

  (* `smallGroup bdg hook (n, id)` retrieves the `id`-th group of order `n` (1-based).

     Raises: `MathError.Error` with `Domain` if `(n, id)` is out of range or `DataMissing` if absent.

     Equivalents: Magma V2.30 `SmallGroup`. *)
  val smallGroup : budget -> small_hook -> int * int -> small_group_entry

  (* `smallGroupsOfOrder bdg hook n` returns all isomorphism classes of groups of order `n`.

     Raises: `MathError.Error` with `Domain`, `DataMissing`, or `Budget`.

     Equivalents: Magma V2.30 `SmallGroups`. *)
  val smallGroupsOfOrder : budget -> small_hook -> int -> small_group_entry list

  (* `identifySmallGroup bdg hook g` computes the SmallGroups ID `(order, id)` of `g`, or `NONE` if outside database range.

     Equivalents: Magma V2.30 `IdentifyGroup`. *)
  val identifySmallGroup : budget -> small_hook -> perm_group -> (int * int) option

  (* `identifySmallPcGroup bdg hook g` computes the SmallGroups ID `(order, id)` of PC group `g`, or `NONE`.

     Equivalents: Magma V2.30 `IdentifyGroup` on `GrpPC`. *)
  val identifySmallPcGroup : budget -> small_hook -> pc_group -> (int * int) option

  (* ---- TransitiveGroups (`degree <= 12` built-in + `perm_hook`) ---- *)

  (* `numberOfTransitiveGroups hook d` returns the count of transitive groups of degree `d`, or `NONE`.

     Raises: `MathError.Error` with `Domain` if `d < 1`.

     Equivalents: Magma V2.30 `NumberOfTransitiveGroups`. *)
  val numberOfTransitiveGroups : perm_hook -> int -> int option

  (* `transitiveGroup bdg hook (d, id)` retrieves the `id`-th transitive group of degree `d` (1-based).

     Raises: `MathError.Error` with `Domain` or `DataMissing`.

     Equivalents: Magma V2.30 `TransitiveGroup`. *)
  val transitiveGroup : budget -> perm_hook -> int * int -> perm_db_entry

  (* `transitiveGroupsOfDegree bdg hook d` returns all transitive groups of degree `d`.

     Equivalents: Magma V2.30 `TransitiveGroups`. *)
  val transitiveGroupsOfDegree : budget -> perm_hook -> int -> perm_db_entry list

  (* `identifyTransitiveGroup bdg hook g` identifies transitive `g` as `(degree, id)`, or `NONE`.

     Raises: `MathError.Error` with `Domain` if `g` is not transitive.

     Equivalents: Magma V2.30 `TransitiveGroupIdentification`. *)
  val identifyTransitiveGroup : budget -> perm_hook -> perm_group -> (int * int) option

  (* ---- PrimitiveGroups (`degree <= 20` built-in + `perm_hook`), Perfect & Atlas ---- *)

  (* `numberOfPrimitiveGroups hook d` returns the count of primitive groups of degree `d`, or `NONE`.

     Raises: `MathError.Error` with `Domain` if `d < 1`.

     Equivalents: Magma V2.30 `NumberOfPrimitiveGroups`. *)
  val numberOfPrimitiveGroups : perm_hook -> int -> int option

  (* `primitiveGroup bdg hook (d, id)` retrieves the `id`-th primitive group of degree `d` (1-based).

     Raises: `MathError.Error` with `Domain` or `DataMissing`.

     Equivalents: Magma V2.30 `PrimitiveGroup`. *)
  val primitiveGroup : budget -> perm_hook -> int * int -> perm_db_entry

  (* `primitiveGroupsOfDegree bdg hook d` returns all primitive groups of degree `d`.

     Equivalents: Magma V2.30 `PrimitiveGroups`. *)
  val primitiveGroupsOfDegree : budget -> perm_hook -> int -> perm_db_entry list

  (* `perfectGroup bdg hook (order, id)` retrieves the `id`-th perfect group of given order, or `NONE`.

     Equivalents: Magma V2.30 `PerfectGroup`. *)
  val perfectGroup : budget -> perm_hook -> int * int -> perm_db_entry option

  (* `atlasSimpleGroup bdg name` constructs a built-in small Atlas simple group by name (e.g. `"A5"`, `"M11"`, `"M12"`, `"J1"`).

     Equivalents: Magma V2.30 `ATLASGroup`. *)
  val atlasSimpleGroup : budget -> string -> perm_group option
end
