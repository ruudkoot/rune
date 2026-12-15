(* Logical and physical OLAP/MDX query plans, subcube batch extraction,
   ROLAP/MOLAP/HOLAP storage routing decisions, pushed SQL previews, and
   plan explainers.

   Area: Databases *)
signature CUBE_PLAN =
sig
  (* ---- Types ---- *)

  (* Batched subcube coordinate request extracted from query axes and slicer before touching storage. *)
  type subcube_req = {
    measureGroup : string,                  (* Target measure group. *)
    measures : string list,                 (* Base measures required in this batch. *)
    cuboidId : CubeStore.cuboid_id,         (* Grain needed to answer this batch. *)
    dimFilters : (string * CubeDim.member_id list) list (* Member filters per dimension role. *)
  }

  (* Physical execution operator tree node for an MDX or OLAP query. *)
  datatype plan_node =
      MolapCuboidScan of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        layout : CubeStore.cuboid_layout,
        exact : bool
      }
    | RolapRelScan of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        relPlanDesc : string
      }
    | RolapSqlitePushdown of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        sqlPreview : string
      }
    | SemiAdditiveScan of {
        measure : string,
        aggKind : CubeSchema.agg_kind,
        timeDim : string,
        child : plan_node
      }
    | ParentChildRollup of {
        dimRole : string,
        hierName : string,
        child : plan_node
      }
    | WritebackOverlay of {
        scenarioName : string,
        deltaCount : int,
        child : plan_node
      }
    | SecurityFilter of {
        roleName : string,
        visualTotals : bool,
        child : plan_node
      }
    | CalcPassEval of {
        calcMembers : string list,
        scopeCount : int,
        maxSolveOrder : int,
        children : plan_node list
      }
    | AxisAssemble of {
        axisCount : int,
        nonEmptyAxes : int list,
        dialect : CubeSchema.dialect_mode,
        child : plan_node
      }
    | DrillthroughScan of {
        measureGroup : string,
        maxRows : int option,
        pushedSql : string option
      }

  (* Compiled OLAP/MDX physical execution plan. *)
  type t

  (* ---- Construction & Diagnostics ---- *)

  (* `make spec` constructs a `CubePlan.t` from root node, subcube requests, storage mode, and cost estimate. *)
  val make : {
    cubeName : string,
    mode : CubeStore.storage_mode,
    root : plan_node,
    subcubes : subcube_req list,
    estimatedCost : real
  } -> t

  (* `cubeName p` returns the target cube name of `p`. *)
  val cubeName : t -> string

  (* `storageMode p` returns the storage mode (`ModeRolap`/`ModeMolap`/`ModeHolap`) used when planning `p`. *)
  val storageMode : t -> CubeStore.storage_mode

  (* `root p` returns the root `plan_node` of `p`. *)
  val root : t -> plan_node

  (* `subcubeRequests p` lists the batched `subcube_req`s extracted for `p`. *)
  val subcubeRequests : t -> subcube_req list

  (* `estimatedCost p` returns the planner's estimated scan/compute cost for `p`. *)
  val estimatedCost : t -> real

  (* `usesMolapCuboid p` is `true` iff any node in `p` routes to a materialized `MolapCuboidScan`. *)
  val usesMolapCuboid : t -> bool

  (* `usesSqlitePushdown p` is `true` iff any node in `p` pushes a subcube batch to `RolapSqlitePushdown`. *)
  val usesSqlitePushdown : t -> bool

  (* `explain p` renders `p` as a compact multi-line indented text plan tree. *)
  val explain : t -> string

  (* `toDoc p` renders `p` as a `unit Pretty.doc` for logs and REPL inspection. *)
  val toDoc : t -> unit Pretty.doc
end
