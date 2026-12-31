# structure FlatZinc

[Constraint Programming SAT Solver](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **FlatZinc**

|  |  |
| --- | --- |
| Signature | [`FLATZINC`](../sig/FLATZINC.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/math/cpsat/flatzinc.sml](../../../../../lib/math/cpsat/flatzinc.sml) |

## Synopsis

```sml
structure FlatZinc :> FLATZINC
```

Complete FlatZinc 2.0 lexer, parser, CP-SAT flattener, and solution checker.

## Members

What each means is on [`FLATZINC`](../sig/FLATZINC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`ann`](../sig/FLATZINC.md#type-ann) | `AnnAtom` &#124; `AnnCall` &#124; `AnnExpr` &#124; `AnnArray` |
| type | [`constraint_decl`](../sig/FLATZINC.md#type-constraint_decl) | `{annotations : ann list, args : expr list, name : string}` |
| datatype | [`expr`](../sig/FLATZINC.md#type-expr) | `EBool` &#124; `EInt` &#124; `EFloat` &#124; `EString` &#124; `ESetRange` &#124; `ESetLit` &#124; `EIdent` &#124; `EArrayAccess` &#124; `EArrayLit` |
| type | [`flattened`](../sig/FLATZINC.md#type-flattened) | *a type of its own* |
| datatype | [`fz_domain`](../sig/FLATZINC.md#type-fz_domain) | `DomBool` &#124; `DomAllInt` &#124; `DomIntRange` &#124; `DomIntSet` &#124; `DomFloat` &#124; `DomFloatRange` &#124; `DomSetOf` |
| type | [`model`](../sig/FLATZINC.md#type-model) | `{constraints : constraint_decl list, parameters : par_decl list, predicates : pred_decl list, solve : solve_decl, variables : var_decl list}` |
| type | [`par_decl`](../sig/FLATZINC.md#type-par_decl) | `{indexRange : (IntInf.int * IntInf.int) option, name : string, ty : string, value : expr}` |
| type | [`pred_decl`](../sig/FLATZINC.md#type-pred_decl) | `{name : string, params : (string * string) list}` |
| datatype | [`sol_val`](../sig/FLATZINC.md#type-sol_val) | `SolBool` &#124; `SolInt` &#124; `SolIntSet` |
| type | [`solution`](../sig/FLATZINC.md#type-solution) | `{cpResponse : {additionalSolutions : IntInf.int vector vector, bestObjectiveBound : real, innerObjectiveLowerBound : IntInf.int option, innerObjectiveValue : IntInf.int option, objectiveValue : real, solution : IntInf.int vector, solutionInfo : string, stats : {numBinaryPropagations : IntInf.int, numBooleans : IntInf.int, numBranches : IntInf.int, numConflicts : IntInf.int, numCutsAdded : int, numFixedBooleans : IntInf.int, numIntegerPropagations : IntInf.int, numIntegers : IntInf.int, numLpIterations : IntInf.int, numRestarts : IntInf.int}, status : CpSolver.status, sufficientAssumptions : int vector, tightenedVariables : {domain : FdDomain.t, name : string} vector}, objectiveValue : real option, status : CpSolver.status, values : (string * sol_val) list}` |
| type | [`solve_decl`](../sig/FLATZINC.md#type-solve_decl) | `{annotations : ann list, goal : solve_goal}` |
| datatype | [`solve_goal`](../sig/FLATZINC.md#type-solve_goal) | `Satisfy` &#124; `Minimize` &#124; `Maximize` |
| type | [`var_decl`](../sig/FLATZINC.md#type-var_decl) | `{annotations : ann list, domain : fz_domain, indexRange : (IntInf.int * IntInf.int) option, isArray : bool, name : string, rhs : expr option}` |
| val | [`checkSolution`](../sig/FLATZINC.md#val-checksolution) | `model * (string * sol_val) list -> string option` |
| val | [`cpModel`](../sig/FLATZINC.md#val-cpmodel) | `flattened -> CpModel.t` |
| val | [`extractSolution`](../sig/FLATZINC.md#val-extractsolution) | `flattened * IntInf.int vector -> (string * sol_val) list` |
| val | [`flatten`](../sig/FLATZINC.md#val-flatten) | `{maxBoolLiterals : int, maxBranches : int, maxBytes : IntInf.int, maxConflicts : int, maxConstraints : int, maxDomainIntervals : int, maxLpSolves : int, maxPresolvePasses : int, maxVars : int} -> model -> flattened` |
| val | [`formatSolution`](../sig/FLATZINC.md#val-formatsolution) | `model * solution -> string` |
| val | [`parse`](../sig/FLATZINC.md#val-parse) | `{maxBoolLiterals : int, maxBranches : int, maxBytes : IntInf.int, maxConflicts : int, maxConstraints : int, maxDomainIntervals : int, maxLpSolves : int, maxPresolvePasses : int, maxVars : int} -> string -> model` |
| val | [`solve`](../sig/FLATZINC.md#val-solve) | `{enumerateAllSolutions : bool, fillTightenedDomains : bool, limits : {maxBoolLiterals : int, maxBranches : int, maxBytes : IntInf.int, maxConflicts : int, maxConstraints : int, maxDomainIntervals : int, maxLpSolves : int, maxPresolvePasses : int, maxVars : int}, maxCutRounds : int, maxSolutions : int option, presolve : bool, probing : bool, randomSeed : Word64.word, searchBranching : CpSolver.search_branching, symmetry : bool, useCuts : bool, useLp : bool} -> model -> solution` |
| val | [`solveString`](../sig/FLATZINC.md#val-solvestring) | `{enumerateAllSolutions : bool, fillTightenedDomains : bool, limits : {maxBoolLiterals : int, maxBranches : int, maxBytes : IntInf.int, maxConflicts : int, maxConstraints : int, maxDomainIntervals : int, maxLpSolves : int, maxPresolvePasses : int, maxVars : int}, maxCutRounds : int, maxSolutions : int option, presolve : bool, probing : bool, randomSeed : Word64.word, searchBranching : CpSolver.search_branching, symmetry : bool, useCuts : bool, useLp : bool} -> string -> solution` |
| val | [`toCpModel`](../sig/FLATZINC.md#val-tocpmodel) | `{maxBoolLiterals : int, maxBranches : int, maxBytes : IntInf.int, maxConflicts : int, maxConstraints : int, maxDomainIntervals : int, maxLpSolves : int, maxPresolvePasses : int, maxVars : int} -> model -> CpModel.t` |

---

<sub>Generated by runedoc from lib/math/cpsat/flatzinc.sml; do not edit.</sub>
