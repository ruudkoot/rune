# structure CombOptPretty

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **CombOptPretty**

|  |  |
| --- | --- |
| Signature | [`COMBOPT_PRETTY`](../sig/COMBOPT_PRETTY.md) |
| Status | required |
| Members | 19 |
| Tests | not listed |
| Source | [lib/math/combopt/combopt\_pretty.sml](../../../../../lib/math/combopt/combopt_pretty.sml) |

## Synopsis

```sml
structure CombOptPretty :> COMBOPT_PRETTY
```

Pretty-printing and structured summary tables for combinatorial OR models and solutions.

## Members

What each means is on [`COMBOPT_PRETTY`](../sig/COMBOPT_PRETTY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`print_options`](../sig/COMBOPT_PRETTY.md#type-print_options) | `{lineWidth : int, maxItems : int, maxRows : int}` |
| val | [`courseSolutionDoc`](../sig/COMBOPT_PRETTY.md#val-coursesolutiondoc) | `print_options -> {classAssignments : {courseIndex : int, roomIndices : int vector, sectionNumber : int, timeSlots : int vector} vector, message : string, status : Schedule.status, studentAssignments : {courseIndices : int vector, sectionIndices : int vector, studentIndex : int} vector} -> unit Pretty.doc` |
| val | [`defaultOptions`](../sig/COMBOPT_PRETTY.md#val-defaultoptions) | `print_options` |
| val | [`jsspSolutionDoc`](../sig/COMBOPT_PRETTY.md#val-jsspsolutiondoc) | `print_options -> {jobs : {dueDateCost : IntInf.int, sumOfTaskCosts : IntInf.int, tasks : {alternativeIndex : int, endTime : IntInf.int, machine : int, startTime : IntInf.int} vector} vector, makespan : IntInf.int, makespanCost : IntInf.int, scaledTotalCost : real, solverInfo : string, status : Schedule.status, totalCost : IntInf.int} -> unit Pretty.doc` |
| val | [`jsspSolutionToString`](../sig/COMBOPT_PRETTY.md#val-jsspsolutiontostring) | `{jobs : {dueDateCost : IntInf.int, sumOfTaskCosts : IntInf.int, tasks : {alternativeIndex : int, endTime : IntInf.int, machine : int, startTime : IntInf.int} vector} vector, makespan : IntInf.int, makespanCost : IntInf.int, scaledTotalCost : real, solverInfo : string, status : Schedule.status, totalCost : IntInf.int} -> string` |
| val | [`knapsackSolutionDoc`](../sig/COMBOPT_PRETTY.md#val-knapsacksolutiondoc) | `print_options -> {algorithmUsed : Knapsack.algorithm, nodesExplored : int, profit : IntInf.int, selected : bool vector, selectedItems : int list, status : Knapsack.status, upperBound : IntInf.int} -> unit Pretty.doc` |
| val | [`knapsackSolutionToString`](../sig/COMBOPT_PRETTY.md#val-knapsacksolutiontostring) | `{algorithmUsed : Knapsack.algorithm, nodesExplored : int, profit : IntInf.int, selected : bool vector, selectedItems : int list, status : Knapsack.status, upperBound : IntInf.int} -> string` |
| val | [`pack2dSolutionDoc`](../sig/COMBOPT_PRETTY.md#val-pack2dsolutiondoc) | `print_options -> {numBinsUsed : int, placements : {binIndex : int, copyIndex : int, height : IntInf.int, itemIndex : int, shapeIndex : int, width : IntInf.int, x : IntInf.int, y : IntInf.int} vector, solverInfo : string, status : BinPack.status} -> unit Pretty.doc` |
| val | [`qapSolutionDoc`](../sig/COMBOPT_PRETTY.md#val-qapsolutiondoc) | `print_options -> {algorithmUsed : Qap.algorithm, cost : IntInf.int, iterations : int, lowerBound : IntInf.int option, permutation : int vector, status : Qap.status} -> unit Pretty.doc` |
| val | [`qapSolutionToString`](../sig/COMBOPT_PRETTY.md#val-qapsolutiontostring) | `{algorithmUsed : Qap.algorithm, cost : IntInf.int, iterations : int, lowerBound : IntInf.int option, permutation : int vector, status : Qap.status} -> string` |
| val | [`rcpspSolutionDoc`](../sig/COMBOPT_PRETTY.md#val-rcpspsolutiondoc) | `print_options -> {makespan : IntInf.int, objectiveValue : IntInf.int, selectedRecipeOfTask : int vector, solverInfo : string, startOfTask : IntInf.int vector, status : Schedule.status} -> unit Pretty.doc` |
| val | [`rcpspSolutionToString`](../sig/COMBOPT_PRETTY.md#val-rcpspsolutiontostring) | `{makespan : IntInf.int, objectiveValue : IntInf.int, selectedRecipeOfTask : int vector, solverInfo : string, startOfTask : IntInf.int vector, status : Schedule.status} -> string` |
| val | [`setCoverModelDoc`](../sig/COMBOPT_PRETTY.md#val-setcovermodeldoc) | `print_options -> SetCover.model -> unit Pretty.doc` |
| val | [`setCoverModelToString`](../sig/COMBOPT_PRETTY.md#val-setcovermodeltostring) | `SetCover.model -> string` |
| val | [`setCoverModelToStringWith`](../sig/COMBOPT_PRETTY.md#val-setcovermodeltostringwith) | `print_options -> SetCover.model -> string` |
| val | [`setCoverSolutionDoc`](../sig/COMBOPT_PRETTY.md#val-setcoversolutiondoc) | `print_options -> {algorithmName : string, cardinality : int, cost : real, isOptimal : bool, isUnicost : bool, iterations : int, lowerBound : real, selected : bool vector, selectedSubsets : int list, status : SetCover.status} -> unit Pretty.doc` |
| val | [`setCoverSolutionToString`](../sig/COMBOPT_PRETTY.md#val-setcoversolutiontostring) | `{algorithmName : string, cardinality : int, cost : real, isOptimal : bool, isUnicost : bool, iterations : int, lowerBound : real, selected : bool vector, selectedSubsets : int list, status : SetCover.status} -> string` |
| val | [`vbpSolutionDoc`](../sig/COMBOPT_PRETTY.md#val-vbpsolutiondoc) | `print_options -> {arcFlowArcs : int, arcFlowNodes : int, bins : {itemCopies : int vector, itemIndices : int vector} vector, dpStatesExplored : int, missingOptionalCopies : int vector, numBinsUsed : int, objectiveValue : real, solverInfo : string, status : BinPack.status} -> unit Pretty.doc` |
| val | [`vbpSolutionToString`](../sig/COMBOPT_PRETTY.md#val-vbpsolutiontostring) | `{arcFlowArcs : int, arcFlowNodes : int, bins : {itemCopies : int vector, itemIndices : int vector} vector, dpStatesExplored : int, missingOptionalCopies : int vector, numBinsUsed : int, objectiveValue : real, solverInfo : string, status : BinPack.status} -> string` |

---

<sub>Generated by runedoc from lib/math/combopt/combopt\_pretty.sml; do not edit.</sub>
