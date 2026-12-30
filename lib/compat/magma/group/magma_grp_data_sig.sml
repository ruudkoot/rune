(* Magma V2.30 group database compatibility facade (`H73`) wiring
   `MathData.config` and `MathTables` GAP hooks into pure `GROUP_DB`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H73` (`Databases of Groups`), `SmallGroup`,
   `NumberOfSmallGroups`, `IdentifyGroup`, `TransitiveGroup`,
   `NumberOfTransitiveGroups`, `TransitiveGroupIdentification`,
   `PrimitiveGroup`, `NumberOfPrimitiveGroups`, `PerfectGroup`, `ATLASGroup`. *)
signature MAGMA_GRP_DATA =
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
  type perm_grp

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type pc_grp

  (* Concrete group handle returned from database lookup (`GROUP_DB.db_group`, refined via `where type`). *)
  type db_group

  (* SmallGroups lookup entry matching `GROUP_DB.small_group_entry`. *)
  type small_entry = {
    order : int,
    id : int,
    name : string,
    group : db_group
  }

  (* Permutation database lookup entry matching `GROUP_DB.perm_db_entry`. *)
  type perm_entry = {
    degree : int,
    id : int,
    name : string,
    order : IntInf.int,
    group : perm_grp
  }

  (* Database session handle binding `MathData.config` to `MathTables` GAP hooks. *)
  type db_env

  (* ---- Environment setup ---- *)

  (* `OpenDatabase cfg` prepares a database session backed by built-in tables plus `MathTables` hooks from `cfg`. *)
  val OpenDatabase : MathData.config -> db_env

  (* `BuiltInDatabase ()` returns a database session using built-in offline tables only (zero filesystem I/O). *)
  val BuiltInDatabase : unit -> db_env

  (* ---- SmallGroups ---- *)

  (* `NumberOfSmallGroups env n` returns the count of groups of order `n`, or `NONE` if outside database range. *)
  val NumberOfSmallGroups : db_env -> int -> int option

  (* `SmallGroup bdg env (n, id)` retrieves the `id`-th group of order `n`. *)
  val SmallGroup : budget -> db_env -> int * int -> small_entry

  (* `SmallGroups bdg env n` returns all groups of order `n`. *)
  val SmallGroups : budget -> db_env -> int -> small_entry list

  (* `IdentifyGroupPerm bdg env g` computes the SmallGroups ID `(order, id)` of `g`, or `NONE`. *)
  val IdentifyGroupPerm : budget -> db_env -> perm_grp -> (int * int) option

  (* `IdentifyGroupPC bdg env g` computes the SmallGroups ID `(order, id)` of PC group `g`, or `NONE`. *)
  val IdentifyGroupPC : budget -> db_env -> pc_grp -> (int * int) option

  (* ---- Transitive, Primitive, Perfect, and Atlas groups ---- *)

  (* `NumberOfTransitiveGroups env d` returns the count of transitive groups of degree `d`, or `NONE`. *)
  val NumberOfTransitiveGroups : db_env -> int -> int option

  (* `TransitiveGroup bdg env (d, id)` retrieves the `id`-th transitive group of degree `d`. *)
  val TransitiveGroup : budget -> db_env -> int * int -> perm_entry

  (* `TransitiveGroups bdg env d` returns all transitive groups of degree `d`. *)
  val TransitiveGroups : budget -> db_env -> int -> perm_entry list

  (* `TransitiveGroupIdentification bdg env g` returns `(degree, id)` of transitive `g`, or `NONE`. *)
  val TransitiveGroupIdentification : budget -> db_env -> perm_grp -> (int * int) option

  (* `NumberOfPrimitiveGroups env d` returns the count of primitive groups of degree `d`, or `NONE`. *)
  val NumberOfPrimitiveGroups : db_env -> int -> int option

  (* `PrimitiveGroup bdg env (d, id)` retrieves the `id`-th primitive group of degree `d`. *)
  val PrimitiveGroup : budget -> db_env -> int * int -> perm_entry

  (* `PrimitiveGroups bdg env d` returns all primitive groups of degree `d`. *)
  val PrimitiveGroups : budget -> db_env -> int -> perm_entry list

  (* `PerfectGroup bdg env (order, id)` retrieves the `id`-th perfect group of given order, or `NONE`. *)
  val PerfectGroup : budget -> db_env -> int * int -> perm_entry option

  (* `ATLASGroup bdg name` constructs a built-in small Atlas simple group by name, or `NONE`. *)
  val ATLASGroup : budget -> string -> perm_grp option
end
