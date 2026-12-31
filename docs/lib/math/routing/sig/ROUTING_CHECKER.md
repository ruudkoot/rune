# signature ROUTING_CHECKER

[Vehicle Routing and Local Search](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ROUTING_CHECKER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/math/routing/routing\_checker\_sig.sml](../../../../../lib/math/routing/routing_checker_sig.sml) |

## Synopsis

```sml
signature ROUTING_CHECKER
structure RoutingChecker :> ROUTING_CHECKER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RoutingChecker`](../str/RoutingChecker.md) | Independent verifier for vehicle routing solutions against [`RoutingModel.t`](../sig/ROUTING_MODEL.md#type-t). | [lib/math/routing/routing\_checker.sml](../../../../../lib/math/routing/routing_checker.sml) |

Independent verifier for vehicle routing solutions against [`RoutingModel.t`](../sig/ROUTING_MODEL.md#type-t).

Checks route structure, vehicle compatibility, disjunction cardinalities and
penalties, pickup-and-delivery pairing and LIFO/FIFO ordering, cumulative
dimension feasibility, driver breaks, and exact total objective cost.

**Equivalents** Google OR-Tools `ortools/routing` solution feasibility verification.

## Interface

<pre>
signature ROUTING_CHECKER =
sig
  type <a href="#type-cost_breakdown">cost_breakdown</a> = {
    <a href="#fld-cost_breakdown.arccost">arcCost</a> : IntInf.int,
    <a href="#fld-cost_breakdown.fixedcost">fixedCost</a> : IntInf.int,
    <a href="#fld-cost_breakdown.disjunctionpenalty">disjunctionPenalty</a> : IntInf.int,
    <a href="#fld-cost_breakdown.spancost">spanCost</a> : IntInf.int,
    <a href="#fld-cost_breakdown.globalspancost">globalSpanCost</a> : IntInf.int,
    <a href="#fld-cost_breakdown.softboundcost">softBoundCost</a> : IntInf.int,
    <a href="#fld-cost_breakdown.piecewisecost">piecewiseCost</a> : IntInf.int,
    <a href="#fld-cost_breakdown.totalcost">totalCost</a> : IntInf.int
  }
  type <a href="#type-dim_schedule">dim_schedule</a> = {
    <a href="#fld-dim_schedule.dimension">dimension</a> : string,
    <a href="#fld-dim_schedule.cumuls">cumuls</a> : IntInf.int vector vector,
    <a href="#fld-dim_schedule.breakstarts">breakStarts</a> : IntInf.int list vector
  }
  type <a href="#type-report">report</a> = {
    <a href="#fld-report.feasible">feasible</a> : bool,
    <a href="#fld-report.violations">violations</a> : string list,
    <a href="#fld-report.costs">costs</a> : cost_breakdown option,
    <a href="#fld-report.schedules">schedules</a> : dim_schedule list
  }
  val <a href="#val-verify">verify</a> : RoutingModel.t * int list vector -&gt; report
  val <a href="#val-verifywithschedules">verifyWithSchedules</a> : RoutingModel.t * int list vector * dim_schedule list -&gt; report
end
</pre>

### <a name="type-cost_breakdown"></a>`cost_breakdown`

```sml
type cost_breakdown = {
  arcCost : IntInf.int,
  fixedCost : IntInf.int,
  disjunctionPenalty : IntInf.int,
  spanCost : IntInf.int,
  globalSpanCost : IntInf.int,
  softBoundCost : IntInf.int,
  piecewiseCost : IntInf.int,
  totalCost : IntInf.int
}
```

Exact [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) breakdown of all objective cost components.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cost_breakdown.arccost"></a>`arcCost` | `IntInf.int` | Total arc traversal cost across all active vehicles. |
| <a name="fld-cost_breakdown.fixedcost"></a>`fixedCost` | `IntInf.int` | Total fixed activation cost of all non-empty vehicles. |
| <a name="fld-cost_breakdown.disjunctionpenalty"></a>`disjunctionPenalty` | `IntInf.int` | Total penalty paid for unperformed disjunctions. |
| <a name="fld-cost_breakdown.spancost"></a>`spanCost` | `IntInf.int` | Total per-vehicle dimension span cost. |
| <a name="fld-cost_breakdown.globalspancost"></a>`globalSpanCost` | `IntInf.int` | Total fleet-wide dimension global-span cost. |
| <a name="fld-cost_breakdown.softboundcost"></a>`softBoundCost` | `IntInf.int` | Total linear soft lower/upper cumul penalty cost. |
| <a name="fld-cost_breakdown.piecewisecost"></a>`piecewiseCost` | `IntInf.int` | Total piecewise-linear cumul cost. |
| <a name="fld-cost_breakdown.totalcost"></a>`totalCost` | `IntInf.int` | Exact sum of all cost components. |

### <a name="type-dim_schedule"></a>`dim_schedule`

```sml
type dim_schedule = {
  dimension : string,
  cumuls : IntInf.int vector vector,
  breakStarts : IntInf.int list vector
}
```

Per-vehicle cumulative arrival schedule and break start times for one dimension.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dim_schedule.dimension"></a>`dimension` | `string` | Dimension name matching [`RoutingModel`](../str/RoutingModel.md). |
| <a name="fld-dim_schedule.cumuls"></a>`cumuls` | `IntInf.int vector vector` | Per vehicle: cumul values for `[start, v1, ..., vk, end]`, or empty if unused. |
| <a name="fld-dim_schedule.breakstarts"></a>`breakStarts` | `IntInf.int list vector` | Per vehicle: scheduled start times of mandatory breaks in chronological order. |

### <a name="type-report"></a>`report`

```sml
type report = {
  feasible : bool,
  violations : string list,
  costs : cost_breakdown option,
  schedules : dim_schedule list
}
```

Structured verification outcome returned by [`verify`](#val-verify) and [`verifyWithSchedules`](#val-verifywithschedules).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-report.feasible"></a>`feasible` | `bool` | `true` iff zero constraint violations were found. |
| <a name="fld-report.violations"></a>`violations` | `string list` | Human-readable list of detected constraint violations (empty when feasible). |
| <a name="fld-report.costs"></a>`costs` | `cost_breakdown option` | Exact recomputed cost breakdown when feasible, else `NONE`. |
| <a name="fld-report.schedules"></a>`schedules` | `dim_schedule list` | Verified cumulative schedules per dimension when feasible. |

### <a name="val-verify"></a>`verify`

```sml
val verify : RoutingModel.t * int list vector -> report
```

`verify (model, routes)` independently verifies `routes` against `model` and computes exact costs.

### <a name="val-verifywithschedules"></a>`verifyWithSchedules`

```sml
val verifyWithSchedules : RoutingModel.t * int list vector * dim_schedule list -> report
```

`verifyWithSchedules (model, routes, schedules)` independently verifies `routes` and explicit `schedules`.

## See also

[`ROUTING_MODEL`](../sig/ROUTING_MODEL.md), [`ROUTING_SOLVER`](../sig/ROUTING_SOLVER.md)

---

<sub>Generated by runedoc from lib/math/routing/routing\_checker\_sig.sml; do not edit.</sub>
