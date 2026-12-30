# signature NAG_H

[NAG Compatibility: Optimization &amp; Operations Research (E04, E05, H)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_H**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/opt/nag\_h\_sig.sml](../../../../../lib/compat/nag/opt/nag_h_sig.sml) |

## Synopsis

```sml
signature NAG_H
structure NagH :> NAG_H
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagH`](../str/NagH.md) | NAG Mark 31.1 Chapter H Operations Research compatibility facade delegating directly to `OptMilp`, `OptMinlp`, and `OptOr`. | [lib/compat/nag/opt/nag\_h.sml](../../../../../lib/compat/nag/opt/nag_h.sml) |

NAG Mark 31.1 Chapter `H` Operations Research compatibility facade covering
sparse branch-and-cut MILP ([`h02bk`](#val-h02bk)), outer-approximation and B&amp;B MINLP
([`h02da`](#val-h02da)), Transportation ([`h03ab`](#val-h03ab)), Traveling Salesman ([`h03bb`](#val-h03bb)), exact
best-k-subset branch-and-bound ([`h05aa`](#val-h05aa), [`h05ab`](#val-h05ab)), linear assignment, and
0-1 / bounded knapsack over [`OptMilp`](../../../math/opt/str/OptMilp.md), [`OptMinlp`](../../../math/opt/str/OptMinlp.md), and [`OptOr`](../../../math/opt/str/OptOr.md).

**Equivalents** NAG Mark 31.1 `H` ([`h02bk`](#val-h02bk), [`h02da`](#val-h02da), [`h03ab`](#val-h03ab), [`h03bb`](#val-h03bb),
[`h05aa`](#val-h05aa), [`h05ab`](#val-h05ab)); [`OptMilp`](../../../math/opt/str/OptMilp.md), [`OptMinlp`](../../../math/opt/str/OptMinlp.md), [`OptOr`](../../../math/opt/str/OptOr.md).

## Interface

<pre>
signature NAG_H =
sig
  val <a href="#val-h02bk">h02bk</a> : OptMilp.options -&gt; OptMilp.problem -&gt; OptMilp.solution
  val <a href="#val-nag_mip_ilp_sparse">nag_mip_ilp_sparse</a> : OptMilp.options -&gt; OptMilp.problem -&gt; OptMilp.solution
  val <a href="#val-h02da">h02da</a> : OptMinlp.options -&gt; OptMinlp.problem -&gt; OptMinlp.solution
  val <a href="#val-nag_mip_minlp">nag_mip_minlp</a> : OptMinlp.options -&gt; OptMinlp.problem -&gt; OptMinlp.solution
  val <a href="#val-h03ab">h03ab</a> : {
    <a href="#fld-h03ab.supply">supply</a> : RealVector.vector,
    <a href="#fld-h03ab.demand">demand</a> : RealVector.vector,
    <a href="#fld-h03ab.cost">cost</a> : Tensor.f64,
    <a href="#fld-h03ab.limits">limits</a> : OptLimits.t option
  } -&gt; OptOr.transport_result
  val <a href="#val-nag_mip_transportation">nag_mip_transportation</a> : {
    <a href="#fld-nag_mip_transportation.supply">supply</a> : RealVector.vector,
    <a href="#fld-nag_mip_transportation.demand">demand</a> : RealVector.vector,
    <a href="#fld-nag_mip_transportation.cost">cost</a> : Tensor.f64,
    <a href="#fld-nag_mip_transportation.limits">limits</a> : OptLimits.t option
  } -&gt; OptOr.transport_result
  val <a href="#val-h03bb">h03bb</a> : {
    <a href="#fld-h03bb.dist">dist</a> : Tensor.f64,
    <a href="#fld-h03bb.method">method</a> : OptOr.tsp_method option,
    <a href="#fld-h03bb.limits">limits</a> : OptLimits.t option
  } -&gt; OptOr.tsp_result
  val <a href="#val-nag_mip_tsp">nag_mip_tsp</a> : {
    <a href="#fld-nag_mip_tsp.dist">dist</a> : Tensor.f64,
    <a href="#fld-nag_mip_tsp.method">method</a> : OptOr.tsp_method option,
    <a href="#fld-nag_mip_tsp.limits">limits</a> : OptLimits.t option
  } -&gt; OptOr.tsp_result
  val <a href="#val-h05aa">h05aa</a> : {
    <a href="#fld-h05aa.n">n</a> : int,
    <a href="#fld-h05aa.k">k</a> : int,
    <a href="#fld-h05aa.numbest">numBest</a> : int,
    <a href="#fld-h05aa.sense">sense</a> : OptLp.sense,
    <a href="#fld-h05aa.monotonicity">monotonicity</a> : OptOr.monotonicity,
    <a href="#fld-h05aa.eval">eval</a> : int list -&gt; real,
    <a href="#fld-h05aa.limits">limits</a> : OptLimits.t option
  } -&gt; OptOr.subset_result
  val <a href="#val-h05ab">h05ab</a> : {
    <a href="#fld-h05ab.n">n</a> : int,
    <a href="#fld-h05ab.k">k</a> : int,
    <a href="#fld-h05ab.numbest">numBest</a> : int,
    <a href="#fld-h05ab.sense">sense</a> : OptLp.sense,
    <a href="#fld-h05ab.monotonicity">monotonicity</a> : OptOr.monotonicity,
    <a href="#fld-h05ab.eval">eval</a> : int list -&gt; real,
    <a href="#fld-h05ab.limits">limits</a> : OptLimits.t option
  } -&gt; OptOr.subset_result
  val <a href="#val-nag_mip_best_subset_given_size">nag_mip_best_subset_given_size</a> : {
    <a href="#fld-nag_mip_best_subset_given_size.n">n</a> : int,
    <a href="#fld-nag_mip_best_subset_given_size.k">k</a> : int,
    <a href="#fld-nag_mip_best_subset_given_size.numbest">numBest</a> : int,
    <a href="#fld-nag_mip_best_subset_given_size.sense">sense</a> : OptLp.sense,
    <a href="#fld-nag_mip_best_subset_given_size.monotonicity">monotonicity</a> : OptOr.monotonicity,
    <a href="#fld-nag_mip_best_subset_given_size.eval">eval</a> : int list -&gt; real,
    <a href="#fld-nag_mip_best_subset_given_size.limits">limits</a> : OptLimits.t option
  } -&gt; OptOr.subset_result
  val <a href="#val-nag_mip_assignment">nag_mip_assignment</a> : {
    <a href="#fld-nag_mip_assignment.sense">sense</a> : OptLp.sense,
    <a href="#fld-nag_mip_assignment.cost">cost</a> : Tensor.f64,
    <a href="#fld-nag_mip_assignment.method">method</a> : OptOr.assign_method option,
    <a href="#fld-nag_mip_assignment.limits">limits</a> : OptLimits.t option
  } -&gt; OptOr.assignment_result
  val <a href="#val-nag_mip_knapsack01">nag_mip_knapsack01</a> : {
    <a href="#fld-nag_mip_knapsack01.values">values</a> : RealVector.vector,
    <a href="#fld-nag_mip_knapsack01.weights">weights</a> : RealVector.vector,
    <a href="#fld-nag_mip_knapsack01.capacity">capacity</a> : real,
    <a href="#fld-nag_mip_knapsack01.limits">limits</a> : OptLimits.t option
  } -&gt; OptOr.knapsack_result
  val <a href="#val-nag_mip_knapsack_bounded">nag_mip_knapsack_bounded</a> : {
    <a href="#fld-nag_mip_knapsack_bounded.values">values</a> : RealVector.vector,
    <a href="#fld-nag_mip_knapsack_bounded.weights">weights</a> : RealVector.vector,
    <a href="#fld-nag_mip_knapsack_bounded.upper">upper</a> : int vector,
    <a href="#fld-nag_mip_knapsack_bounded.capacity">capacity</a> : real,
    <a href="#fld-nag_mip_knapsack_bounded.limits">limits</a> : OptLimits.t option
  } -&gt; OptOr.knapsack_result
end
</pre>

### <a name="val-h02bk"></a>`h02bk`

```sml
val h02bk : OptMilp.options -> OptMilp.problem -> OptMilp.solution
```

`h02bk opts prob` solves a sparse Mixed-Integer Linear Program via branch-and-cut ([`OptMilp`](../../../math/opt/str/OptMilp.md)).

**Equivalents** NAG [`h02bk`](#val-h02bk) ([`nag_mip_ilp_sparse`](#val-nag_mip_ilp_sparse)).

### <a name="val-nag_mip_ilp_sparse"></a>`nag_mip_ilp_sparse`

```sml
val nag_mip_ilp_sparse : OptMilp.options -> OptMilp.problem -> OptMilp.solution
```

`nag_mip_ilp_sparse opts prob` solves a sparse MILP ([`h02bk`](#val-h02bk)).

### <a name="val-h02da"></a>`h02da`

```sml
val h02da : OptMinlp.options -> OptMinlp.problem -> OptMinlp.solution
```

`h02da opts prob` solves a Mixed-Integer Nonlinear Program via Outer Approximation or B&amp;B ([`OptMinlp`](../../../math/opt/str/OptMinlp.md)).

**Equivalents** NAG [`h02da`](#val-h02da) ([`nag_mip_minlp`](#val-nag_mip_minlp)).

### <a name="val-nag_mip_minlp"></a>`nag_mip_minlp`

```sml
val nag_mip_minlp : OptMinlp.options -> OptMinlp.problem -> OptMinlp.solution
```

`nag_mip_minlp opts prob` solves a MINLP ([`h02da`](#val-h02da)).

### <a name="val-h03ab"></a>`h03ab`

```sml
val h03ab : {
  supply : RealVector.vector,
  demand : RealVector.vector,
  cost : Tensor.f64,
  limits : OptLimits.t option
} -> OptOr.transport_result
```

`h03ab spec` solves a transportation problem via Network Simplex ([`OptOr`](../../../math/opt/str/OptOr.md)).

**Equivalents** NAG [`h03ab`](#val-h03ab) ([`nag_mip_transportation`](#val-nag_mip_transportation)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-h03ab.supply"></a>`supply` | `RealVector.vector` |  |
| <a name="fld-h03ab.demand"></a>`demand` | `RealVector.vector` |  |
| <a name="fld-h03ab.cost"></a>`cost` | `Tensor.f64` |  |
| <a name="fld-h03ab.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-nag_mip_transportation"></a>`nag_mip_transportation`

```sml
val nag_mip_transportation : {
  supply : RealVector.vector,
  demand : RealVector.vector,
  cost : Tensor.f64,
  limits : OptLimits.t option
} -> OptOr.transport_result
```

`nag_mip_transportation spec` solves a transportation problem ([`h03ab`](#val-h03ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mip_transportation.supply"></a>`supply` | `RealVector.vector` |  |
| <a name="fld-nag_mip_transportation.demand"></a>`demand` | `RealVector.vector` |  |
| <a name="fld-nag_mip_transportation.cost"></a>`cost` | `Tensor.f64` |  |
| <a name="fld-nag_mip_transportation.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-h03bb"></a>`h03bb`

```sml
val h03bb : {
  dist : Tensor.f64,
  method : OptOr.tsp_method option,
  limits : OptLimits.t option
} -> OptOr.tsp_result
```

`h03bb spec` solves a symmetric or asymmetric Traveling Salesman Problem ([`OptOr`](../../../math/opt/str/OptOr.md)).

**Equivalents** NAG [`h03bb`](#val-h03bb) ([`nag_mip_tsp`](#val-nag_mip_tsp)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-h03bb.dist"></a>`dist` | `Tensor.f64` |  |
| <a name="fld-h03bb.method"></a>`method` | `OptOr.tsp_method option` |  |
| <a name="fld-h03bb.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-nag_mip_tsp"></a>`nag_mip_tsp`

```sml
val nag_mip_tsp : {
  dist : Tensor.f64,
  method : OptOr.tsp_method option,
  limits : OptLimits.t option
} -> OptOr.tsp_result
```

`nag_mip_tsp spec` solves a Traveling Salesman Problem ([`h03bb`](#val-h03bb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mip_tsp.dist"></a>`dist` | `Tensor.f64` |  |
| <a name="fld-nag_mip_tsp.method"></a>`method` | `OptOr.tsp_method option` |  |
| <a name="fld-nag_mip_tsp.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-h05aa"></a>`h05aa`

```sml
val h05aa : {
  n : int,
  k : int,
  numBest : int,
  sense : OptLp.sense,
  monotonicity : OptOr.monotonicity,
  eval : int list -> real,
  limits : OptLimits.t option
} -> OptOr.subset_result
```

`h05aa spec` finds the best `numBest` subsets of cardinality `k` via exact branch-and-bound ([`OptOr`](../../../math/opt/str/OptOr.md)).

**Equivalents** NAG [`h05aa`](#val-h05aa) ([`nag_mip_best_subset_given_size`](#val-nag_mip_best_subset_given_size)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-h05aa.n"></a>`n` | `int` |  |
| <a name="fld-h05aa.k"></a>`k` | `int` |  |
| <a name="fld-h05aa.numbest"></a>`numBest` | `int` |  |
| <a name="fld-h05aa.sense"></a>`sense` | `OptLp.sense` |  |
| <a name="fld-h05aa.monotonicity"></a>`monotonicity` | `OptOr.monotonicity` |  |
| <a name="fld-h05aa.eval"></a>`eval` | `int list -> real` |  |
| <a name="fld-h05aa.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-h05ab"></a>`h05ab`

```sml
val h05ab : {
  n : int,
  k : int,
  numBest : int,
  sense : OptLp.sense,
  monotonicity : OptOr.monotonicity,
  eval : int list -> real,
  limits : OptLimits.t option
} -> OptOr.subset_result
```

`h05ab spec` finds the best `numBest` subsets of cardinality `k` ([`h05aa`](#val-h05aa)).

**Equivalents** NAG [`h05ab`](#val-h05ab) (`nag_mip_best_subset_given_size_monotone`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-h05ab.n"></a>`n` | `int` |  |
| <a name="fld-h05ab.k"></a>`k` | `int` |  |
| <a name="fld-h05ab.numbest"></a>`numBest` | `int` |  |
| <a name="fld-h05ab.sense"></a>`sense` | `OptLp.sense` |  |
| <a name="fld-h05ab.monotonicity"></a>`monotonicity` | `OptOr.monotonicity` |  |
| <a name="fld-h05ab.eval"></a>`eval` | `int list -> real` |  |
| <a name="fld-h05ab.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-nag_mip_best_subset_given_size"></a>`nag_mip_best_subset_given_size`

```sml
val nag_mip_best_subset_given_size : {
  n : int,
  k : int,
  numBest : int,
  sense : OptLp.sense,
  monotonicity : OptOr.monotonicity,
  eval : int list -> real,
  limits : OptLimits.t option
} -> OptOr.subset_result
```

`nag_mip_best_subset_given_size spec` finds optimal k-subsets ([`h05aa`](#val-h05aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mip_best_subset_given_size.n"></a>`n` | `int` |  |
| <a name="fld-nag_mip_best_subset_given_size.k"></a>`k` | `int` |  |
| <a name="fld-nag_mip_best_subset_given_size.numbest"></a>`numBest` | `int` |  |
| <a name="fld-nag_mip_best_subset_given_size.sense"></a>`sense` | `OptLp.sense` |  |
| <a name="fld-nag_mip_best_subset_given_size.monotonicity"></a>`monotonicity` | `OptOr.monotonicity` |  |
| <a name="fld-nag_mip_best_subset_given_size.eval"></a>`eval` | `int list -> real` |  |
| <a name="fld-nag_mip_best_subset_given_size.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-nag_mip_assignment"></a>`nag_mip_assignment`

```sml
val nag_mip_assignment : {
  sense : OptLp.sense,
  cost : Tensor.f64,
  method : OptOr.assign_method option,
  limits : OptLimits.t option
} -> OptOr.assignment_result
```

`nag_mip_assignment spec` solves rectangular linear sum assignment ([`OptOr`](../../../math/opt/str/OptOr.md)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mip_assignment.sense"></a>`sense` | `OptLp.sense` |  |
| <a name="fld-nag_mip_assignment.cost"></a>`cost` | `Tensor.f64` |  |
| <a name="fld-nag_mip_assignment.method"></a>`method` | `OptOr.assign_method option` |  |
| <a name="fld-nag_mip_assignment.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-nag_mip_knapsack01"></a>`nag_mip_knapsack01`

```sml
val nag_mip_knapsack01 : {
  values : RealVector.vector,
  weights : RealVector.vector,
  capacity : real,
  limits : OptLimits.t option
} -> OptOr.knapsack_result
```

`nag_mip_knapsack01 spec` solves exact 0-1 knapsack ([`OptOr`](../../../math/opt/str/OptOr.md)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mip_knapsack01.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-nag_mip_knapsack01.weights"></a>`weights` | `RealVector.vector` |  |
| <a name="fld-nag_mip_knapsack01.capacity"></a>`capacity` | `real` |  |
| <a name="fld-nag_mip_knapsack01.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-nag_mip_knapsack_bounded"></a>`nag_mip_knapsack_bounded`

```sml
val nag_mip_knapsack_bounded : {
  values : RealVector.vector,
  weights : RealVector.vector,
  upper : int vector,
  capacity : real,
  limits : OptLimits.t option
} -> OptOr.knapsack_result
```

`nag_mip_knapsack_bounded spec` solves exact bounded integer knapsack ([`OptOr`](../../../math/opt/str/OptOr.md)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mip_knapsack_bounded.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-nag_mip_knapsack_bounded.weights"></a>`weights` | `RealVector.vector` |  |
| <a name="fld-nag_mip_knapsack_bounded.upper"></a>`upper` | `int vector` |  |
| <a name="fld-nag_mip_knapsack_bounded.capacity"></a>`capacity` | `real` |  |
| <a name="fld-nag_mip_knapsack_bounded.limits"></a>`limits` | `OptLimits.t option` |  |

---

<sub>Generated by runedoc from lib/compat/nag/opt/nag\_h\_sig.sml; do not edit.</sub>
