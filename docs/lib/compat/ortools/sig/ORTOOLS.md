# signature ORTOOLS

[Google OR-Tools Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/ortools\_sig.sml](../../../../../lib/compat/ortools/ortools_sig.sml) |

## Synopsis

```sml
signature ORTOOLS
structure OrTools : ORTOOLS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrTools`](../str/OrTools.md) | Unified Google OR-Tools v10.0 compatibility facade ([`OrTools`](../str/OrTools.md)) re-exporting all 18 slice sub-structures and the 31-directory v10.0 ledger. | [lib/compat/ortools/ortools.sml](../../../../../lib/compat/ortools/ortools.sml) |

Unified Google OR-Tools v10.0 compatibility facade ([`ORTOOLS`](ORTOOLS.md)) unifying all
seven slices, all 18 slice modules, and the 31-directory ledger.

Exposes the mechanical 31-directory OR-Tools v10.0 completeness ledger (`16`
active mathematical/OR directories, `1` mapped legacy CP directory, and `14`
excluded platform/wrapper/binding directories) together with every slice
sub-structure under [`OrTools`](../str/OrTools.md) with zero algorithmic logic in the
compatibility layer.

**Equivalents** Google OR-Tools v10.0 (`ortools/algorithms`, `ortools/bop`,
`ortools/constraint_solver`, `ortools/flatzinc`, `ortools/glop`,
`ortools/graph`, `ortools/linear_solver`, `ortools/lp_data`,
`ortools/math_opt`, `ortools/model_builder`, `ortools/packing`,
`ortools/pdlp`, `ortools/routing`, `ortools/sat`, `ortools/scheduling`,
`ortools/set_cover`, `ortools/util`).

## Contents

[OR-Tools v10.0 31-directory completeness ledger](#or-tools-v100-31-directory-completeness-ledger) &middot;
[Unified slice sub-structures (all 7 slices, 18 modules)](#unified-slice-sub-structures-all-7-slices-18-modules)

## Interface

<pre>
signature ORTOOLS =
sig
  val <a href="#val-version">version</a> : string
  datatype <a href="#type-dir_status">dir_status</a> =
      <a href="#con-inscopemath">InScopeMath</a>
    | <a href="#con-mappedexisting">MappedExisting</a>
    | <a href="#con-excludedplatform">ExcludedPlatform</a>
  type <a href="#type-dir_info">dir_info</a> = {
    <a href="#fld-dir_info.dir">dir</a> : string,
    <a href="#fld-dir_info.title">title</a> : string,
    <a href="#fld-dir_info.status">status</a> : dir_status,
    <a href="#fld-dir_info.pillar">pillar</a> : string,
    <a href="#fld-dir_info.slice">slice</a> : string,
    <a href="#fld-dir_info.modulename">moduleName</a> : string,
    <a href="#fld-dir_info.nativelibs">nativeLibs</a> : string list,
    <a href="#fld-dir_info.note">note</a> : string
  }
  val <a href="#val-directories">directories</a> : dir_info list
  val <a href="#val-directoryinfo">directoryInfo</a> : string -&gt; dir_info option
  val <a href="#val-inscopedirectories">inScopeDirectories</a> : dir_info list
  val <a href="#val-mappedexistingdirectories">mappedExistingDirectories</a> : dir_info list
  val <a href="#val-excludedplatformdirectories">excludedPlatformDirectories</a> : dir_info list
  structure <a href="#str-graph">Graph</a> : ORTOOLS_GRAPH
  structure <a href="#str-util">Util</a> : ORTOOLS_UTIL
  structure <a href="#str-cp">Cp</a> : ORTOOLS_CP
  structure <a href="#str-glop">Glop</a> : ORTOOLS_GLOP
  structure <a href="#str-pdlp">Pdlp</a> : ORTOOLS_PDLP
  structure <a href="#str-cpmodel">CpModel</a> : ORTOOLS_CP_MODEL
  structure <a href="#str-cpsolver">CpSolver</a> : ORTOOLS_CP_SOLVER
  structure <a href="#str-cpproto">CpProto</a> : ORTOOLS_CP_PROTO
  structure <a href="#str-bop">Bop</a> : ORTOOLS_BOP
  structure <a href="#str-flatzinc">FlatZinc</a> : ORTOOLS_FLATZINC
  structure <a href="#str-mathopt">MathOpt</a> : ORTOOLS_MATHOPT
  structure <a href="#str-linearsolver">LinearSolver</a> : ORTOOLS_LINEAR_SOLVER
  structure <a href="#str-routing">Routing</a> : ORTOOLS_ROUTING
  structure <a href="#str-knapsack">Knapsack</a> : ORTOOLS_KNAPSACK
  structure <a href="#str-setcover">SetCover</a> : ORTOOLS_SET_COVER
  structure <a href="#str-packing">Packing</a> : ORTOOLS_PACKING
  structure <a href="#str-scheduling">Scheduling</a> : ORTOOLS_SCHEDULING
  structure <a href="#str-qap">Qap</a> : ORTOOLS_QAP
end
</pre>

## OR-Tools v10.0 31-directory completeness ledger

### <a name="val-version"></a>`version`

```sml
val version : string
```

Google OR-Tools target release string (`"v10.0"`).

### <a name="type-dir_status"></a>`dir_status`

```sml
datatype dir_status =
    InScopeMath
  | MappedExisting
  | ExcludedPlatform
```

Mechanical disposition of a Google OR-Tools v10.0 directory in Rune.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-inscopemath"></a>`InScopeMath` |  | Active mathematical or OR directory implemented in Layer 1 and exposed via a slice. |
| <a name="con-mappedexisting"></a>`MappedExisting` |  | Deprecated legacy CP directory mapped onto existing Rune libraries (`constraint_solver`). |
| <a name="con-excludedplatform"></a>`ExcludedPlatform` |  | Non-math platform, C++ solver wrapper, gRPC service, or host-language binding directory. |

### <a name="type-dir_info"></a>`dir_info`

```sml
type dir_info = {
  dir : string,
  title : string,
  status : dir_status,
  pillar : string,
  slice : string,
  moduleName : string,
  nativeLibs : string list,
  note : string
}
```

Ledger record accounting for one canonical OR-Tools v10.0 subdirectory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dir_info.dir"></a>`dir` | `string` | Canonical `ortools/` subdirectory name (for example `"sat"`, `"glop"`, `"routing"`). |
| <a name="fld-dir_info.title"></a>`title` | `string` | Concise descriptive title of the OR-Tools v10.0 directory. |
| <a name="fld-dir_info.status"></a>`status` | `dir_status` | Coverage status ([`InScopeMath`](#con-inscopemath), [`MappedExisting`](#con-mappedexisting), or [`ExcludedPlatform`](#con-excludedplatform)). |
| <a name="fld-dir_info.pillar"></a>`pillar` | `string` | Roadmap pillar identifier(s) (for example `"P0, P2, P3"`), or `""` when excluded. |
| <a name="fld-dir_info.slice"></a>`slice` | `string` | Owning `compat/ortools/*` library slice path(s), or `""` when excluded. |
| <a name="fld-dir_info.modulename"></a>`moduleName` | `string` | Public facade structure name(s), or `""` when excluded. |
| <a name="fld-dir_info.nativelibs"></a>`nativeLibs` | `string list` | Backing Layer 1 Rune library names, or `[]` when excluded. |
| <a name="fld-dir_info.note"></a>`note` | `string` | Scope summary or exclusion rationale. |

### <a name="val-directories"></a>`directories`

```sml
val directories : dir_info list
```

All 31 canonical OR-Tools v10.0 `ortools/` subdirectories in alphabetical order.

### <a name="val-directoryinfo"></a>`directoryInfo`

```sml
val directoryInfo : string -> dir_info option
```

`directoryInfo name` looks up a canonical OR-Tools v10.0 directory case-insensitively.

Returns `NONE` for unknown directory names.

### <a name="val-inscopedirectories"></a>`inScopeDirectories`

```sml
val inScopeDirectories : dir_info list
```

The 16 active mathematical and OR directories (`status = InScopeMath`).

### <a name="val-mappedexistingdirectories"></a>`mappedExistingDirectories`

```sml
val mappedExistingDirectories : dir_info list
```

The 1 legacy CP directory mapped onto existing Rune libraries (`constraint_solver`).

### <a name="val-excludedplatformdirectories"></a>`excludedPlatformDirectories`

```sml
val excludedPlatformDirectories : dir_info list
```

The 14 excluded platform, external C++ wrapper, gRPC service, and host-binding directories.

## Unified slice sub-structures (all 7 slices, 18 modules)

### <a name="str-graph"></a>`Graph`

```sml
structure Graph : ORTOOLS_GRAPH
```

Exact integer max-flow, min-cost flow, and linear sum assignment ([`OrToolsGraph`](../../ortools-base/str/OrToolsGraph.md) in `compat/ortools/base`).

### <a name="str-util"></a>`Util`

```sml
structure Util : ORTOOLS_UTIL
```

Integer domains, piecewise-linear functions, and affine relations ([`OrToolsUtil`](../../ortools-base/str/OrToolsUtil.md) in `compat/ortools/base`).

### <a name="str-cp"></a>`Cp`

```sml
structure Cp : ORTOOLS_CP
```

Immutable legacy classical CP facade over [`FdSolver`](../../../fd/str/FdSolver.md) ([`OrToolsCp`](../../ortools-base/str/OrToolsCp.md) in `compat/ortools/base`).

### <a name="str-glop"></a>`Glop`

```sml
structure Glop : ORTOOLS_GLOP
```

Glop primal/dual revised simplex, sifting, and decomposition ([`OrToolsGlop`](../../ortools-lp/str/OrToolsGlop.md) in `compat/ortools/lp`).

### <a name="str-pdlp"></a>`Pdlp`

```sml
structure Pdlp : ORTOOLS_PDLP
```

PDLP matrix-free first-order LP and diagonal convex QP solver ([`OrToolsPdlp`](../../ortools-lp/str/OrToolsPdlp.md) in `compat/ortools/lp`).

### <a name="str-cpmodel"></a>`CpModel`

```sml
structure CpModel : ORTOOLS_CP_MODEL
```

Immutable CP-SAT `CpModelBuilder` facade ([`OrToolsCpModel`](../../ortools-sat/str/OrToolsCpModel.md) in `compat/ortools/sat`).

### <a name="str-cpsolver"></a>`CpSolver`

```sml
structure CpSolver : ORTOOLS_CP_SOLVER
```

CP-SAT solver, callbacks, enumeration, and UNSAT cores ([`OrToolsCpSolver`](../../ortools-sat/str/OrToolsCpSolver.md) in `compat/ortools/sat`).

### <a name="str-cpproto"></a>`CpProto`

```sml
structure CpProto : ORTOOLS_CP_PROTO
```

CP-SAT binary CpModelProto and CpSolverResponse wire codecs ([`OrToolsCpProto`](../../ortools-sat/str/OrToolsCpProto.md) in `compat/ortools/sat`).

### <a name="str-bop"></a>`Bop`

```sml
structure Bop : ORTOOLS_BOP
```

BOP 0-1 linear Boolean portfolio optimizer ([`OrToolsBop`](../../ortools-sat/str/OrToolsBop.md) in `compat/ortools/sat`).

### <a name="str-flatzinc"></a>`FlatZinc`

```sml
structure FlatZinc : ORTOOLS_FLATZINC
```

FlatZinc 2.0 parser, CP-SAT flattener, and AST checker ([`OrToolsFlatZinc`](../../ortools-flatzinc/str/OrToolsFlatZinc.md) in `compat/ortools/flatzinc`).

### <a name="str-mathopt"></a>`MathOpt`

```sml
structure MathOpt : ORTOOLS_MATHOPT
```

Unified MathOpt incremental multi-backend optimization facade ([`OrToolsMathOpt`](../../ortools-mathopt/str/OrToolsMathOpt.md) in `compat/ortools/mathopt`).

### <a name="str-linearsolver"></a>`LinearSolver`

```sml
structure LinearSolver : ORTOOLS_LINEAR_SOLVER
```

Legacy `MPSolver` and `model_builder` facade ([`OrToolsLinearSolver`](../../ortools-mathopt/str/OrToolsLinearSolver.md) in `compat/ortools/mathopt`).

### <a name="str-routing"></a>`Routing`

```sml
structure Routing : ORTOOLS_ROUTING
```

Multi-depot vehicle routing and local search metaheuristics ([`OrToolsRouting`](../../ortools-routing/str/OrToolsRouting.md) in `compat/ortools/routing`).

### <a name="str-knapsack"></a>`Knapsack`

```sml
structure Knapsack : ORTOOLS_KNAPSACK
```

Multi-dimensional exact integer `KnapsackSolver` facade ([`OrToolsKnapsack`](../../ortools-combopt/str/OrToolsKnapsack.md) in `compat/ortools/combopt`).

### <a name="str-setcover"></a>`SetCover`

```sml
structure SetCover : ORTOOLS_SET_COVER
```

Weighted and capacitated set cover with CFT and exact solvers ([`OrToolsSetCover`](../../ortools-combopt/str/OrToolsSetCover.md) in `compat/ortools/combopt`).

### <a name="str-packing"></a>`Packing`

```sml
structure Packing : ORTOOLS_PACKING
```

Brandao-Pedroso Arc-Flow vector and 2D orthogonal bin packing ([`OrToolsPacking`](../../ortools-combopt/str/OrToolsPacking.md) in `compat/ortools/combopt`).

### <a name="str-scheduling"></a>`Scheduling`

```sml
structure Scheduling : ORTOOLS_SCHEDULING
```

JSSP/FJSSP, RCPSP, and course scheduling facade ([`OrToolsScheduling`](../../ortools-combopt/str/OrToolsScheduling.md) in `compat/ortools/combopt`).

### <a name="str-qap"></a>`Qap`

```sml
structure Qap : ORTOOLS_QAP
```

QAPLIB reader, exact CP-SAT/MILP, and Robust Tabu QAP facade ([`OrToolsQap`](../../ortools-combopt/str/OrToolsQap.md) in `compat/ortools/combopt`).

## See also

`ORTOOLS_GRAPH`, `ORTOOLS_UTIL`, `ORTOOLS_CP`, `ORTOOLS_GLOP`,
`ORTOOLS_PDLP`, `ORTOOLS_CP_MODEL`, `ORTOOLS_CP_SOLVER`, `ORTOOLS_CP_PROTO`,
`ORTOOLS_BOP`, `ORTOOLS_FLATZINC`, `ORTOOLS_MATHOPT`,
`ORTOOLS_LINEAR_SOLVER`, `ORTOOLS_ROUTING`, `ORTOOLS_KNAPSACK`,
`ORTOOLS_SET_COVER`, `ORTOOLS_PACKING`, `ORTOOLS_SCHEDULING`, `ORTOOLS_QAP`

---

<sub>Generated by runedoc from lib/compat/ortools/ortools\_sig.sml; do not edit.</sub>
