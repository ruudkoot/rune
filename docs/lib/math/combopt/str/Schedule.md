# structure Schedule

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Schedule**

|  |  |
| --- | --- |
| Signature | [`SCHEDULE`](../sig/SCHEDULE.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/math/combopt/schedule.sml](../../../../../lib/math/combopt/schedule.sml) |

## Synopsis

```sml
structure Schedule :> SCHEDULE
```

Job-Shop, Flexible Job-Shop, RCPSP, and Course Scheduling over [`CpSolver`](../../cpsat/str/CpSolver.md).

## Members

What each means is on [`SCHEDULE`](../sig/SCHEDULE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`check_report`](../sig/SCHEDULE.md#type-check_report) | `{feasible : bool, objective : IntInf.int, violations : string list}` |
| type | [`class_assignment`](../sig/SCHEDULE.md#type-class_assignment) | `{courseIndex : int, roomIndices : int vector, sectionNumber : int, timeSlots : int vector}` |
| type | [`course_problem`](../sig/SCHEDULE.md#type-course_problem) | `{courses : course_spec vector, dailyTimeSlotCount : int, daysCount : int, displayName : string, rooms : room_spec vector, students : student_spec vector, teachers : teacher_spec vector}` |
| type | [`course_solution`](../sig/SCHEDULE.md#type-course_solution) | `{classAssignments : class_assignment vector, message : string, status : status, studentAssignments : student_assignment vector}` |
| type | [`course_spec`](../sig/SCHEDULE.md#type-course_spec) | `{consecutiveSlotsCount : int, displayName : string, maxCapacity : int, meetingsCount : int, minCapacity : int, roomIndices : int vector, teacherIndices : int vector, teacherSectionCounts : int vector}` |
| type | [`jssp_alternative`](../sig/SCHEDULE.md#type-jssp_alternative) | `{cost : IntInf.int, duration : IntInf.int, machine : int}` |
| type | [`jssp_assigned_job`](../sig/SCHEDULE.md#type-jssp_assigned_job) | `{dueDateCost : IntInf.int, sumOfTaskCosts : IntInf.int, tasks : jssp_assigned_task vector}` |
| type | [`jssp_assigned_task`](../sig/SCHEDULE.md#type-jssp_assigned_task) | `{alternativeIndex : int, endTime : IntInf.int, machine : int, startTime : IntInf.int}` |
| type | [`jssp_job`](../sig/SCHEDULE.md#type-jssp_job) | `{earliestStart : IntInf.int option, earlinessCostPerUnit : IntInf.int, earlyDueDate : IntInf.int, lateDueDate : IntInf.int, latenessCostPerUnit : IntInf.int, latestEnd : IntInf.int option, name : string, tasks : jssp_task vector}` |
| type | [`jssp_machine`](../sig/SCHEDULE.md#type-jssp_machine) | `{name : string, transitionTimes : IntInf.int vector option}` |
| type | [`jssp_precedence`](../sig/SCHEDULE.md#type-jssp_precedence) | `{firstJob : int, minDelay : IntInf.int, secondJob : int}` |
| type | [`jssp_problem`](../sig/SCHEDULE.md#type-jssp_problem) | `{jobs : jssp_job vector, machines : jssp_machine vector, makespanCostPerUnit : IntInf.int, name : string, precedences : jssp_precedence vector, scalingFactor : real option, seed : int}` |
| type | [`jssp_solution`](../sig/SCHEDULE.md#type-jssp_solution) | `{jobs : jssp_assigned_job vector, makespan : IntInf.int, makespanCost : IntInf.int, scaledTotalCost : real, solverInfo : string, status : status, totalCost : IntInf.int}` |
| type | [`jssp_task`](../sig/SCHEDULE.md#type-jssp_task) | `{alternatives : jssp_alternative vector}` |
| type | [`options`](../sig/SCHEDULE.md#type-options) | `{horizonOverride : int option, limits : {maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int}}` |
| type | [`rcpsp_problem`](../sig/SCHEDULE.md#type-rcpsp_problem) | `{basedata : string, deadline : int, dueDate : int, horizon : int, isConsumerProducer : bool, isRcpspMax : bool, isResourceInvestment : bool, mpmTime : int, name : string, releaseDate : int, resources : rcpsp_resource vector, seed : IntInf.int, tardinessCost : int, tasks : rcpsp_task vector}` |
| type | [`rcpsp_recipe`](../sig/SCHEDULE.md#type-rcpsp_recipe) | `{demands : int vector, duration : int, resources : int vector}` |
| type | [`rcpsp_resource`](../sig/SCHEDULE.md#type-rcpsp_resource) | `{maxCapacity : int, minCapacity : int, renewable : bool, unitCost : int}` |
| type | [`rcpsp_solution`](../sig/SCHEDULE.md#type-rcpsp_solution) | `{makespan : IntInf.int, objectiveValue : IntInf.int, selectedRecipeOfTask : int vector, solverInfo : string, startOfTask : IntInf.int vector, status : status}` |
| type | [`rcpsp_task`](../sig/SCHEDULE.md#type-rcpsp_task) | `{recipes : rcpsp_recipe vector, successorDelays : int vector vector vector, successors : int vector}` |
| type | [`room_spec`](../sig/SCHEDULE.md#type-room_spec) | `{capacity : int, displayName : string}` |
| datatype | [`status`](../sig/SCHEDULE.md#type-status) | `Optimal` &#124; `Feasible` &#124; `Infeasible` &#124; `Invalid` &#124; `Unknown` |
| type | [`student_assignment`](../sig/SCHEDULE.md#type-student_assignment) | `{courseIndices : int vector, sectionIndices : int vector, studentIndex : int}` |
| type | [`student_spec`](../sig/SCHEDULE.md#type-student_spec) | `{courseIndices : int vector, displayName : string}` |
| type | [`teacher_spec`](../sig/SCHEDULE.md#type-teacher_spec) | `{displayName : string, restrictedTimeSlots : int vector}` |
| val | [`checkCourseSolution`](../sig/SCHEDULE.md#val-checkcoursesolution) | `course_problem * course_solution -> check_report` |
| val | [`checkJobShopSolution`](../sig/SCHEDULE.md#val-checkjobshopsolution) | `jssp_problem * jssp_solution -> check_report` |
| val | [`checkRcpspSolution`](../sig/SCHEDULE.md#val-checkrcpspsolution) | `rcpsp_problem * rcpsp_solution -> check_report` |
| val | [`defaultOptions`](../sig/SCHEDULE.md#val-defaultoptions) | `options` |
| val | [`solveCourse`](../sig/SCHEDULE.md#val-solvecourse) | `options -> course_problem -> course_solution` |
| val | [`solveJobShop`](../sig/SCHEDULE.md#val-solvejobshop) | `options -> jssp_problem -> jssp_solution` |
| val | [`solveRcpsp`](../sig/SCHEDULE.md#val-solvercpsp) | `options -> rcpsp_problem -> rcpsp_solution` |
| val | [`statusToString`](../sig/SCHEDULE.md#val-statustostring) | `status -> string` |
| val | [`validateCourse`](../sig/SCHEDULE.md#val-validatecourse) | `{maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int} -> course_problem -> unit` |
| val | [`validateJobShop`](../sig/SCHEDULE.md#val-validatejobshop) | `{maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int} -> jssp_problem -> unit` |
| val | [`validateRcpsp`](../sig/SCHEDULE.md#val-validatercpsp) | `{maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int} -> rcpsp_problem -> unit` |

---

<sub>Generated by runedoc from lib/math/combopt/schedule.sml; do not edit.</sub>
