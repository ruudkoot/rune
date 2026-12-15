(* file: lib/sqlite/sqlite_rtree_sig.sml *)
(* SQLite R*Tree spatial index virtual table modules (`rtree` float32 and
   `rtree_i32` int32) with binary-compatible shadow tables (`%_node`,
   `%_rowid`, `%_parent`), 1D to 5D bounding boxes, and custom geometry queries.

   Area: Databases *)
signature SQLITE_RTREE =
sig
  (* A 1D..5D axis-aligned bounding box as `[(min0, max0), ...]`. *)
  type bbox = (real * real) list

  (* Spatial containment verdict returned by custom `MATCH` geometry callbacks. *)
  datatype geom_test =
      FullyWithin
    | PartlyWithin
    | NotWithin

  (* Custom geometry predicate `(queryArgs, nodeOrEntryBbox) -> geom_test`. *)
  type geom_callback = SqliteValue.value list * bbox -> geom_test

  (* `rtreeModule callbacks` constructs the IEEE-754 float32 `rtree` virtual
     table module implementing Beckman et al. R*-tree split and reinsert. *)
  val rtreeModule : (string * geom_callback) list -> SqliteVtab.module_impl

  (* `rtreeI32Module callbacks` constructs the 32-bit signed integer
     `rtree_i32` virtual table module. *)
  val rtreeI32Module : (string * geom_callback) list -> SqliteVtab.module_impl
end
