# structure OrToolsScheduling

[Google OR-Tools Combinatorial OR Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **OrToolsScheduling**

|  |  |
| --- | --- |
| Signature | [`ORTOOLS_SCHEDULING`](../sig/ORTOOLS_SCHEDULING.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/compat/ortools/combopt/ortools\_scheduling.sml](../../../../../lib/compat/ortools/combopt/ortools_scheduling.sml) |

## Synopsis

```sml
structure OrToolsScheduling :> ORTOOLS_SCHEDULING
```

Shallow vendor-isolated Google OR-Tools v10.0 `scheduling` facade.

## Members

What each means is on [`ORTOOLS_SCHEDULING`](../sig/ORTOOLS_SCHEDULING.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`course_problem`](../sig/ORTOOLS_SCHEDULING.md#type-course_problem) | `{courses : {consecutiveSlotsCount : int, displayName : string, maxCapacity : int, meetingsCount : int, minCapacity : int, roomIndices : int vector, teacherIndices : int vector, teacherSectionCounts : int vector} vector, dailyTimeSlotCount : int, daysCount : int, displayName : string, rooms : {capacity : int, displayName : string} vector, students : {courseIndices : int vector, displayName : string} vector, teachers : {displayName : string, restrictedTimeSlots : int vector} vector}` |
| type | [`course_solution`](../sig/ORTOOLS_SCHEDULING.md#type-course_solution) | `{classAssignments : {courseIndex : int, roomIndices : int vector, sectionNumber : int, timeSlots : int vector} vector, message : string, status : Schedule.status, studentAssignments : {courseIndices : int vector, sectionIndices : int vector, studentIndex : int} vector}` |
| type | [`jssp_problem`](../sig/ORTOOLS_SCHEDULING.md#type-jssp_problem) | `{jobs : {earliestStart : IntInf.int option, earlinessCostPerUnit : IntInf.int, earlyDueDate : IntInf.int, lateDueDate : IntInf.int, latenessCostPerUnit : IntInf.int, latestEnd : IntInf.int option, name : string, tasks : {alternatives : {cost : IntInf.int, duration : IntInf.int, machine : int} vector} vector} vector, machines : {name : string, transitionTimes : IntInf.int vector option} vector, makespanCostPerUnit : IntInf.int, name : string, precedences : {firstJob : int, minDelay : IntInf.int, secondJob : int} vector, scalingFactor : real option, seed : int}` |
| type | [`jssp_solution`](../sig/ORTOOLS_SCHEDULING.md#type-jssp_solution) | `{jobs : {dueDateCost : IntInf.int, sumOfTaskCosts : IntInf.int, tasks : {alternativeIndex : int, endTime : IntInf.int, machine : int, startTime : IntInf.int} vector} vector, makespan : IntInf.int, makespanCost : IntInf.int, scaledTotalCost : real, solverInfo : string, status : Schedule.status, totalCost : IntInf.int}` |
| type | [`rcpsp_problem`](../sig/ORTOOLS_SCHEDULING.md#type-rcpsp_problem) | `{basedata : string, deadline : int, dueDate : int, horizon : int, isConsumerProducer : bool, isRcpspMax : bool, isResourceInvestment : bool, mpmTime : int, name : string, releaseDate : int, resources : {maxCapacity : int, minCapacity : int, renewable : bool, unitCost : int} vector, seed : IntInf.int, tardinessCost : int, tasks : {recipes : {demands : int vector, duration : int, resources : int vector} vector, successorDelays : int vector vector vector, successors : int vector} vector}` |
| type | [`rcpsp_solution`](../sig/ORTOOLS_SCHEDULING.md#type-rcpsp_solution) | `{makespan : IntInf.int, objectiveValue : IntInf.int, selectedRecipeOfTask : int vector, solverInfo : string, startOfTask : IntInf.int vector, status : Schedule.status}` |
| datatype | [`status`](../sig/ORTOOLS_SCHEDULING.md#type-status) | `Optimal` &#124; `Feasible` &#124; `Infeasible` &#124; `Invalid` &#124; `Unknown` |
| val | [`checkCourseSolution`](../sig/ORTOOLS_SCHEDULING.md#val-checkcoursesolution) | `course_problem * course_solution -> {feasible : bool, objective : IntInf.int, violations : string list}` |
| val | [`checkJobShopSolution`](../sig/ORTOOLS_SCHEDULING.md#val-checkjobshopsolution) | `jssp_problem * jssp_solution -> {feasible : bool, objective : IntInf.int, violations : string list}` |
| val | [`checkRcpspSolution`](../sig/ORTOOLS_SCHEDULING.md#val-checkrcpspsolution) | `rcpsp_problem * rcpsp_solution -> {feasible : bool, objective : IntInf.int, violations : string list}` |
| val | [`decodeCourseProto`](../sig/ORTOOLS_SCHEDULING.md#val-decodecourseproto) | `Word8Vector.vector -> course_problem` |
| val | [`decodeJsspProto`](../sig/ORTOOLS_SCHEDULING.md#val-decodejsspproto) | `Word8Vector.vector -> jssp_problem` |
| val | [`decodeRcpspProto`](../sig/ORTOOLS_SCHEDULING.md#val-decodercpspproto) | `Word8Vector.vector -> rcpsp_problem` |
| val | [`encodeCourseProto`](../sig/ORTOOLS_SCHEDULING.md#val-encodecourseproto) | `course_problem -> Word8Vector.vector` |
| val | [`encodeJsspProto`](../sig/ORTOOLS_SCHEDULING.md#val-encodejsspproto) | `jssp_problem -> Word8Vector.vector` |
| val | [`encodeRcpspProto`](../sig/ORTOOLS_SCHEDULING.md#val-encodercpspproto) | `rcpsp_problem -> Word8Vector.vector` |
| val | [`parseFjssp`](../sig/ORTOOLS_SCHEDULING.md#val-parsefjssp) | `string -> jssp_problem` |
| val | [`parseJssp`](../sig/ORTOOLS_SCHEDULING.md#val-parsejssp) | `string -> jssp_problem` |
| val | [`parsePatterson`](../sig/ORTOOLS_SCHEDULING.md#val-parsepatterson) | `string -> rcpsp_problem` |
| val | [`parseProgenMax`](../sig/ORTOOLS_SCHEDULING.md#val-parseprogenmax) | `string -> rcpsp_problem` |
| val | [`parsePsplib`](../sig/ORTOOLS_SCHEDULING.md#val-parsepsplib) | `string -> rcpsp_problem` |
| val | [`solveCourse`](../sig/ORTOOLS_SCHEDULING.md#val-solvecourse) | `course_problem -> course_solution` |
| val | [`solveJobShop`](../sig/ORTOOLS_SCHEDULING.md#val-solvejobshop) | `jssp_problem -> jssp_solution` |
| val | [`solveRcpsp`](../sig/ORTOOLS_SCHEDULING.md#val-solvercpsp) | `rcpsp_problem -> rcpsp_solution` |

---

<sub>Generated by runedoc from lib/compat/ortools/combopt/ortools\_scheduling.sml; do not edit.</sub>
