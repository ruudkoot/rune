# signature SCHEDULE

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **SCHEDULE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/math/combopt/schedule\_sig.sml](../../../../../lib/math/combopt/schedule_sig.sml) |

## Synopsis

```sml
signature SCHEDULE
structure Schedule :> SCHEDULE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Schedule`](../str/Schedule.md) | Job-Shop, Flexible Job-Shop, RCPSP, and Course Scheduling over `CpSolver`. | [lib/math/combopt/schedule.sml](../../../../../lib/math/combopt/schedule.sml) |

Job-Shop, Flexible Job-Shop, RCPSP, and Course Scheduling over [`CpSolver`](../../cpsat/str/CpSolver.md).

Models JSSP/FJSSP with optional machine alternatives, setup transition
matrices, job precedences, and earliness/tardiness objectives; single- and
multi-mode RCPSP (renewable, non-renewable, consumer/producer, resource
investment, generalized RCPSP/max precedence lags, and cyclic-precedence
rejection); and school Course Scheduling, each with an independent solution
verifier.

**Equivalents** Google OR-Tools v10.0 `ortools/scheduling` (`JsspInputProblem`,
`RcpspProblem`, `CourseSchedulingModel`).

## Contents

[Job-Shop &amp; Flexible Job-Shop Scheduling (JSSP / FJSSP)](#job-shop--flexible-job-shop-scheduling-jssp--fjssp) &middot;
[Resource-Constrained Project Scheduling (RCPSP)](#resource-constrained-project-scheduling-rcpsp) &middot;
[Course Scheduling](#course-scheduling)

## Interface

<pre>
signature SCHEDULE =
sig
  datatype <a href="#type-status">status</a> =
      <a href="#con-optimal">Optimal</a>
    | <a href="#con-feasible">Feasible</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-invalid">Invalid</a>
    | <a href="#con-unknown">Unknown</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.horizonoverride">horizonOverride</a> : int option,
    <a href="#fld-options.limits">limits</a> : CombOptLimits.t
  }
  type <a href="#type-check_report">check_report</a> = {
    <a href="#fld-check_report.feasible">feasible</a> : bool,
    <a href="#fld-check_report.objective">objective</a> : IntInf.int,
    <a href="#fld-check_report.violations">violations</a> : string list
  }
  type <a href="#type-jssp_alternative">jssp_alternative</a> = {
    <a href="#fld-jssp_alternative.machine">machine</a> : int,
    <a href="#fld-jssp_alternative.duration">duration</a> : IntInf.int,
    <a href="#fld-jssp_alternative.cost">cost</a> : IntInf.int
  }
  type <a href="#type-jssp_task">jssp_task</a> = {
    <a href="#fld-jssp_task.alternatives">alternatives</a> : jssp_alternative vector
  }
  type <a href="#type-jssp_job">jssp_job</a> = {
    <a href="#fld-jssp_job.name">name</a> : string,
    <a href="#fld-jssp_job.tasks">tasks</a> : jssp_task vector,
    <a href="#fld-jssp_job.earlieststart">earliestStart</a> : IntInf.int option,
    <a href="#fld-jssp_job.latestend">latestEnd</a> : IntInf.int option,
    <a href="#fld-jssp_job.earlyduedate">earlyDueDate</a> : IntInf.int,
    <a href="#fld-jssp_job.lateduedate">lateDueDate</a> : IntInf.int,
    <a href="#fld-jssp_job.earlinesscostperunit">earlinessCostPerUnit</a> : IntInf.int,
    <a href="#fld-jssp_job.latenesscostperunit">latenessCostPerUnit</a> : IntInf.int
  }
  type <a href="#type-jssp_machine">jssp_machine</a> = {
    <a href="#fld-jssp_machine.name">name</a> : string,
    <a href="#fld-jssp_machine.transitiontimes">transitionTimes</a> : IntInf.int vector option
  }
  type <a href="#type-jssp_precedence">jssp_precedence</a> = {
    <a href="#fld-jssp_precedence.firstjob">firstJob</a> : int,
    <a href="#fld-jssp_precedence.secondjob">secondJob</a> : int,
    <a href="#fld-jssp_precedence.mindelay">minDelay</a> : IntInf.int
  }
  type <a href="#type-jssp_problem">jssp_problem</a> = {
    <a href="#fld-jssp_problem.name">name</a> : string,
    <a href="#fld-jssp_problem.jobs">jobs</a> : jssp_job vector,
    <a href="#fld-jssp_problem.machines">machines</a> : jssp_machine vector,
    <a href="#fld-jssp_problem.precedences">precedences</a> : jssp_precedence vector,
    <a href="#fld-jssp_problem.makespancostperunit">makespanCostPerUnit</a> : IntInf.int,
    <a href="#fld-jssp_problem.scalingfactor">scalingFactor</a> : real option,
    <a href="#fld-jssp_problem.seed">seed</a> : int
  }
  type <a href="#type-jssp_assigned_task">jssp_assigned_task</a> = {
    <a href="#fld-jssp_assigned_task.alternativeindex">alternativeIndex</a> : int,
    <a href="#fld-jssp_assigned_task.machine">machine</a> : int,
    <a href="#fld-jssp_assigned_task.starttime">startTime</a> : IntInf.int,
    <a href="#fld-jssp_assigned_task.endtime">endTime</a> : IntInf.int
  }
  type <a href="#type-jssp_assigned_job">jssp_assigned_job</a> = {
    <a href="#fld-jssp_assigned_job.tasks">tasks</a> : jssp_assigned_task vector,
    <a href="#fld-jssp_assigned_job.duedatecost">dueDateCost</a> : IntInf.int,
    <a href="#fld-jssp_assigned_job.sumoftaskcosts">sumOfTaskCosts</a> : IntInf.int
  }
  type <a href="#type-jssp_solution">jssp_solution</a> = {
    <a href="#fld-jssp_solution.status">status</a> : status,
    <a href="#fld-jssp_solution.jobs">jobs</a> : jssp_assigned_job vector,
    <a href="#fld-jssp_solution.makespan">makespan</a> : IntInf.int,
    <a href="#fld-jssp_solution.makespancost">makespanCost</a> : IntInf.int,
    <a href="#fld-jssp_solution.totalcost">totalCost</a> : IntInf.int,
    <a href="#fld-jssp_solution.scaledtotalcost">scaledTotalCost</a> : real,
    <a href="#fld-jssp_solution.solverinfo">solverInfo</a> : string
  }
  type <a href="#type-rcpsp_resource">rcpsp_resource</a> = {
    <a href="#fld-rcpsp_resource.maxcapacity">maxCapacity</a> : int,
    <a href="#fld-rcpsp_resource.mincapacity">minCapacity</a> : int,
    <a href="#fld-rcpsp_resource.renewable">renewable</a> : bool,
    <a href="#fld-rcpsp_resource.unitcost">unitCost</a> : int
  }
  type <a href="#type-rcpsp_recipe">rcpsp_recipe</a> = {
    <a href="#fld-rcpsp_recipe.duration">duration</a> : int,
    <a href="#fld-rcpsp_recipe.demands">demands</a> : int vector,
    <a href="#fld-rcpsp_recipe.resources">resources</a> : int vector
  }
  type <a href="#type-rcpsp_task">rcpsp_task</a> = {
    <a href="#fld-rcpsp_task.successors">successors</a> : int vector,
    <a href="#fld-rcpsp_task.recipes">recipes</a> : rcpsp_recipe vector,
    <a href="#fld-rcpsp_task.successordelays">successorDelays</a> : int vector vector vector
  }
  type <a href="#type-rcpsp_problem">rcpsp_problem</a> = {
    <a href="#fld-rcpsp_problem.name">name</a> : string,
    <a href="#fld-rcpsp_problem.resources">resources</a> : rcpsp_resource vector,
    <a href="#fld-rcpsp_problem.tasks">tasks</a> : rcpsp_task vector,
    <a href="#fld-rcpsp_problem.isconsumerproducer">isConsumerProducer</a> : bool,
    <a href="#fld-rcpsp_problem.isresourceinvestment">isResourceInvestment</a> : bool,
    <a href="#fld-rcpsp_problem.isrcpspmax">isRcpspMax</a> : bool,
    <a href="#fld-rcpsp_problem.deadline">deadline</a> : int,
    <a href="#fld-rcpsp_problem.horizon">horizon</a> : int,
    <a href="#fld-rcpsp_problem.releasedate">releaseDate</a> : int,
    <a href="#fld-rcpsp_problem.duedate">dueDate</a> : int,
    <a href="#fld-rcpsp_problem.tardinesscost">tardinessCost</a> : int,
    <a href="#fld-rcpsp_problem.mpmtime">mpmTime</a> : int,
    <a href="#fld-rcpsp_problem.seed">seed</a> : IntInf.int,
    <a href="#fld-rcpsp_problem.basedata">basedata</a> : string
  }
  type <a href="#type-rcpsp_solution">rcpsp_solution</a> = {
    <a href="#fld-rcpsp_solution.status">status</a> : status,
    <a href="#fld-rcpsp_solution.startoftask">startOfTask</a> : IntInf.int vector,
    <a href="#fld-rcpsp_solution.selectedrecipeoftask">selectedRecipeOfTask</a> : int vector,
    <a href="#fld-rcpsp_solution.makespan">makespan</a> : IntInf.int,
    <a href="#fld-rcpsp_solution.objectivevalue">objectiveValue</a> : IntInf.int,
    <a href="#fld-rcpsp_solution.solverinfo">solverInfo</a> : string
  }
  type <a href="#type-course_spec">course_spec</a> = {
    <a href="#fld-course_spec.displayname">displayName</a> : string,
    <a href="#fld-course_spec.meetingscount">meetingsCount</a> : int,
    <a href="#fld-course_spec.maxcapacity">maxCapacity</a> : int,
    <a href="#fld-course_spec.mincapacity">minCapacity</a> : int,
    <a href="#fld-course_spec.consecutiveslotscount">consecutiveSlotsCount</a> : int,
    <a href="#fld-course_spec.teacherindices">teacherIndices</a> : int vector,
    <a href="#fld-course_spec.teachersectioncounts">teacherSectionCounts</a> : int vector,
    <a href="#fld-course_spec.roomindices">roomIndices</a> : int vector
  }
  type <a href="#type-teacher_spec">teacher_spec</a> = {
    <a href="#fld-teacher_spec.displayname">displayName</a> : string,
    <a href="#fld-teacher_spec.restrictedtimeslots">restrictedTimeSlots</a> : int vector
  }
  type <a href="#type-student_spec">student_spec</a> = {
    <a href="#fld-student_spec.displayname">displayName</a> : string,
    <a href="#fld-student_spec.courseindices">courseIndices</a> : int vector
  }
  type <a href="#type-room_spec">room_spec</a> = {
    <a href="#fld-room_spec.displayname">displayName</a> : string,
    <a href="#fld-room_spec.capacity">capacity</a> : int
  }
  type <a href="#type-course_problem">course_problem</a> = {
    <a href="#fld-course_problem.displayname">displayName</a> : string,
    <a href="#fld-course_problem.dayscount">daysCount</a> : int,
    <a href="#fld-course_problem.dailytimeslotcount">dailyTimeSlotCount</a> : int,
    <a href="#fld-course_problem.courses">courses</a> : course_spec vector,
    <a href="#fld-course_problem.teachers">teachers</a> : teacher_spec vector,
    <a href="#fld-course_problem.students">students</a> : student_spec vector,
    <a href="#fld-course_problem.rooms">rooms</a> : room_spec vector
  }
  type <a href="#type-class_assignment">class_assignment</a> = {
    <a href="#fld-class_assignment.courseindex">courseIndex</a> : int,
    <a href="#fld-class_assignment.sectionnumber">sectionNumber</a> : int,
    <a href="#fld-class_assignment.timeslots">timeSlots</a> : int vector,
    <a href="#fld-class_assignment.roomindices">roomIndices</a> : int vector
  }
  type <a href="#type-student_assignment">student_assignment</a> = {
    <a href="#fld-student_assignment.studentindex">studentIndex</a> : int,
    <a href="#fld-student_assignment.courseindices">courseIndices</a> : int vector,
    <a href="#fld-student_assignment.sectionindices">sectionIndices</a> : int vector
  }
  type <a href="#type-course_solution">course_solution</a> = {
    <a href="#fld-course_solution.status">status</a> : status,
    <a href="#fld-course_solution.message">message</a> : string,
    <a href="#fld-course_solution.classassignments">classAssignments</a> : class_assignment vector,
    <a href="#fld-course_solution.studentassignments">studentAssignments</a> : student_assignment vector
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-statustostring">statusToString</a> : status -&gt; string
  val <a href="#val-validatejobshop">validateJobShop</a> : CombOptLimits.t -&gt; jssp_problem -&gt; unit
  val <a href="#val-solvejobshop">solveJobShop</a> : options -&gt; jssp_problem -&gt; jssp_solution
  val <a href="#val-checkjobshopsolution">checkJobShopSolution</a> : jssp_problem * jssp_solution -&gt; check_report
  val <a href="#val-validatercpsp">validateRcpsp</a> : CombOptLimits.t -&gt; rcpsp_problem -&gt; unit
  val <a href="#val-solvercpsp">solveRcpsp</a> : options -&gt; rcpsp_problem -&gt; rcpsp_solution
  val <a href="#val-checkrcpspsolution">checkRcpspSolution</a> : rcpsp_problem * rcpsp_solution -&gt; check_report
  val <a href="#val-validatecourse">validateCourse</a> : CombOptLimits.t -&gt; course_problem -&gt; unit
  val <a href="#val-solvecourse">solveCourse</a> : options -&gt; course_problem -&gt; course_solution
  val <a href="#val-checkcoursesolution">checkCourseSolution</a> : course_problem * course_solution -&gt; check_report
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status =
    Optimal
  | Feasible
  | Infeasible
  | Invalid
  | Unknown
```

Shared scheduling solver termination status.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optimal"></a>`Optimal` |  | Proven optimal schedule found. |
| <a name="con-feasible"></a>`Feasible` |  | Feasible schedule found without proven optimality. |
| <a name="con-infeasible"></a>`Infeasible` |  | No feasible schedule exists. |
| <a name="con-invalid"></a>`Invalid` |  | Problem failed structural validation. |
| <a name="con-unknown"></a>`Unknown` |  | Solver limit reached before finding a proven verdict. |

### <a name="type-options"></a>`options`

```sml
type options = {
  horizonOverride : int option,
  limits : CombOptLimits.t
}
```

Configuration options shared across scheduling solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.horizonoverride"></a>`horizonOverride` | `int option` | Optional explicit horizon cap (`NONE` computes automatically). |
| <a name="fld-options.limits"></a>`limits` | `CombOptLimits.t` | Pre-allocation, job, task, horizon, and iteration limits. |

### <a name="type-check_report"></a>`check_report`

```sml
type check_report = {
  feasible : bool,
  objective : IntInf.int,
  violations : string list
}
```

Independent verification report returned by scheduling solution checkers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-check_report.feasible"></a>`feasible` | `bool` | `true` iff every precedence, resource, and capacity constraint holds. |
| <a name="fld-check_report.objective"></a>`objective` | `IntInf.int` | Exact recomputed integer objective (makespan or total cost). |
| <a name="fld-check_report.violations"></a>`violations` | `string list` | Human-readable diagnostic messages if infeasible. |

## Job-Shop &amp; Flexible Job-Shop Scheduling (JSSP / FJSSP)

### <a name="type-jssp_alternative"></a>`jssp_alternative`

```sml
type jssp_alternative = {
  machine : int,
  duration : IntInf.int,
  cost : IntInf.int
}
```

Single alternative machine assignment for a task inside a job.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jssp_alternative.machine"></a>`machine` | `int` | 0-based machine index. |
| <a name="fld-jssp_alternative.duration"></a>`duration` | `IntInf.int` | Non-negative processing duration. |
| <a name="fld-jssp_alternative.cost"></a>`cost` | `IntInf.int` | Cost incurred when this alternative is selected. |

### <a name="type-jssp_task"></a>`jssp_task`

```sml
type jssp_task = {
  alternatives : jssp_alternative vector
}
```

Task with one (JSSP) or multiple (FJSSP) alternative machine modes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jssp_task.alternatives"></a>`alternatives` | `jssp_alternative vector` | Non-empty vector of allowed machine modes. |

### <a name="type-jssp_job"></a>`jssp_job`

```sml
type jssp_job = {
  name : string,
  tasks : jssp_task vector,
  earliestStart : IntInf.int option,
  latestEnd : IntInf.int option,
  earlyDueDate : IntInf.int,
  lateDueDate : IntInf.int,
  earlinessCostPerUnit : IntInf.int,
  latenessCostPerUnit : IntInf.int
}
```

Job consisting of ordered tasks with hard window and soft due-date penalties.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jssp_job.name"></a>`name` | `string` | Optional job name. |
| <a name="fld-jssp_job.tasks"></a>`tasks` | `jssp_task vector` | Sequential tasks executed in order. |
| <a name="fld-jssp_job.earlieststart"></a>`earliestStart` | `IntInf.int option` | Optional hard lower bound on job start time. |
| <a name="fld-jssp_job.latestend"></a>`latestEnd` | `IntInf.int option` | Optional hard upper bound on job completion time. |
| <a name="fld-jssp_job.earlyduedate"></a>`earlyDueDate` | `IntInf.int` | Target early due date (`<= lateDueDate` when active). |
| <a name="fld-jssp_job.lateduedate"></a>`lateDueDate` | `IntInf.int` | Target late due date. |
| <a name="fld-jssp_job.earlinesscostperunit"></a>`earlinessCostPerUnit` | `IntInf.int` | Non-negative penalty per unit early before `earlyDueDate`. |
| <a name="fld-jssp_job.latenesscostperunit"></a>`latenessCostPerUnit` | `IntInf.int` | Non-negative penalty per unit late after `lateDueDate`. |

### <a name="type-jssp_machine"></a>`jssp_machine`

```sml
type jssp_machine = {
  name : string,
  transitionTimes : IntInf.int vector option
}
```

Machine with optional sequence-dependent job transition delay matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jssp_machine.name"></a>`name` | `string` | Optional machine name. |
| <a name="fld-jssp_machine.transitiontimes"></a>`transitionTimes` | `IntInf.int vector option` | Optional flat `numJobs * numJobs` transition matrix. |

### <a name="type-jssp_precedence"></a>`jssp_precedence`

```sml
type jssp_precedence = {
  firstJob : int,
  secondJob : int,
  minDelay : IntInf.int
}
```

Inter-job precedence `start(secondJob) >= end(firstJob) + minDelay`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jssp_precedence.firstjob"></a>`firstJob` | `int` | 0-based predecessor job index. |
| <a name="fld-jssp_precedence.secondjob"></a>`secondJob` | `int` | 0-based successor job index. |
| <a name="fld-jssp_precedence.mindelay"></a>`minDelay` | `IntInf.int` | Minimum delay between end of `firstJob` and start of `secondJob`. |

### <a name="type-jssp_problem"></a>`jssp_problem`

```sml
type jssp_problem = {
  name : string,
  jobs : jssp_job vector,
  machines : jssp_machine vector,
  precedences : jssp_precedence vector,
  makespanCostPerUnit : IntInf.int,
  scalingFactor : real option,
  seed : int
}
```

Job-Shop or Flexible Job-Shop scheduling problem aligned with JsspInputProblem.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jssp_problem.name"></a>`name` | `string` | Problem name. |
| <a name="fld-jssp_problem.jobs"></a>`jobs` | `jssp_job vector` | Jobs to schedule. |
| <a name="fld-jssp_problem.machines"></a>`machines` | `jssp_machine vector` | Available disjunctive machines. |
| <a name="fld-jssp_problem.precedences"></a>`precedences` | `jssp_precedence vector` | Inter-job precedence constraints. |
| <a name="fld-jssp_problem.makespancostperunit"></a>`makespanCostPerUnit` | `IntInf.int` | Weight of makespan in the total cost objective. |
| <a name="fld-jssp_problem.scalingfactor"></a>`scalingFactor` | `real option` | Optional display scaling factor for total cost. |
| <a name="fld-jssp_problem.seed"></a>`seed` | `int` | Optional benchmark generator seed metadata. |

### <a name="type-jssp_assigned_task"></a>`jssp_assigned_task`

```sml
type jssp_assigned_task = {
  alternativeIndex : int,
  machine : int,
  startTime : IntInf.int,
  endTime : IntInf.int
}
```

Scheduled execution of one task in a JSSP/FJSSP solution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jssp_assigned_task.alternativeindex"></a>`alternativeIndex` | `int` | Selected index into `#alternatives task`. |
| <a name="fld-jssp_assigned_task.machine"></a>`machine` | `int` | Selected 0-based machine index. |
| <a name="fld-jssp_assigned_task.starttime"></a>`startTime` | `IntInf.int` | Scheduled start time. |
| <a name="fld-jssp_assigned_task.endtime"></a>`endTime` | `IntInf.int` | Scheduled completion time (`startTime + duration`). |

### <a name="type-jssp_assigned_job"></a>`jssp_assigned_job`

```sml
type jssp_assigned_job = {
  tasks : jssp_assigned_task vector,
  dueDateCost : IntInf.int,
  sumOfTaskCosts : IntInf.int
}
```

Scheduled execution and cost breakdown of one job.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jssp_assigned_job.tasks"></a>`tasks` | `jssp_assigned_task vector` | Assigned tasks in job order. |
| <a name="fld-jssp_assigned_job.duedatecost"></a>`dueDateCost` | `IntInf.int` | Earliness plus lateness penalty for this job. |
| <a name="fld-jssp_assigned_job.sumoftaskcosts"></a>`sumOfTaskCosts` | `IntInf.int` | Sum of selected alternative costs across tasks. |

### <a name="type-jssp_solution"></a>`jssp_solution`

```sml
type jssp_solution = {
  status : status,
  jobs : jssp_assigned_job vector,
  makespan : IntInf.int,
  makespanCost : IntInf.int,
  totalCost : IntInf.int,
  scaledTotalCost : real,
  solverInfo : string
}
```

Complete JSSP/FJSSP schedule aligned with JsspOutputSolution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jssp_solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-jssp_solution.jobs"></a>`jobs` | `jssp_assigned_job vector` | Per-job task schedules and costs. |
| <a name="fld-jssp_solution.makespan"></a>`makespan` | `IntInf.int` | Maximum completion time across all jobs. |
| <a name="fld-jssp_solution.makespancost"></a>`makespanCost` | `IntInf.int` | `makespan * makespanCostPerUnit`. |
| <a name="fld-jssp_solution.totalcost"></a>`totalCost` | `IntInf.int` | Total unscaled integer objective. |
| <a name="fld-jssp_solution.scaledtotalcost"></a>`scaledTotalCost` | `real` | Total cost multiplied by `scalingFactor` (default `1.0`). |
| <a name="fld-jssp_solution.solverinfo"></a>`solverInfo` | `string` | Diagnostic solver summary. |

## Resource-Constrained Project Scheduling (RCPSP)

### <a name="type-rcpsp_resource"></a>`rcpsp_resource`

```sml
type rcpsp_resource = {
  maxCapacity : int,
  minCapacity : int,
  renewable : bool,
  unitCost : int
}
```

Renewable, non-renewable, or consumer/producer resource in an RCPSP instance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rcpsp_resource.maxcapacity"></a>`maxCapacity` | `int` | Maximum capacity (`-1` when variable in resource investment problems). |
| <a name="fld-rcpsp_resource.mincapacity"></a>`minCapacity` | `int` | Minimum level for consumer/producer resources (`-1` if unused). |
| <a name="fld-rcpsp_resource.renewable"></a>`renewable` | `bool` | `true` for renewable cumulative resource; `false` for non-renewable. |
| <a name="fld-rcpsp_resource.unitcost"></a>`unitCost` | `int` | Unit capacity cost for resource investment problems (`0` otherwise). |

### <a name="type-rcpsp_recipe"></a>`rcpsp_recipe`

```sml
type rcpsp_recipe = {
  duration : int,
  demands : int vector,
  resources : int vector
}
```

Execution mode (recipe) of an RCPSP task.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rcpsp_recipe.duration"></a>`duration` | `int` | Non-negative mode duration. |
| <a name="fld-rcpsp_recipe.demands"></a>`demands` | `int vector` | Resource demands aligned with `resources`. |
| <a name="fld-rcpsp_recipe.resources"></a>`resources` | `int vector` | 0-based resource indices aligned with `demands`. |

### <a name="type-rcpsp_task"></a>`rcpsp_task`

```sml
type rcpsp_task = {
  successors : int vector,
  recipes : rcpsp_recipe vector,
  successorDelays : int vector vector vector
}
```

Task node inside an RCPSP precedence DAG or RCPSP/max delay network.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rcpsp_task.successors"></a>`successors` | `int vector` | 0-based successor task indices. |
| <a name="fld-rcpsp_task.recipes"></a>`recipes` | `rcpsp_recipe vector` | Available execution modes (`length >= 1`). |
| <a name="fld-rcpsp_task.successordelays"></a>`successorDelays` | `int vector vector vector` | Optional `[succIdx][mode1][mode2]` min start-to-start lags. |

### <a name="type-rcpsp_problem"></a>`rcpsp_problem`

```sml
type rcpsp_problem = {
  name : string,
  resources : rcpsp_resource vector,
  tasks : rcpsp_task vector,
  isConsumerProducer : bool,
  isResourceInvestment : bool,
  isRcpspMax : bool,
  deadline : int,
  horizon : int,
  releaseDate : int,
  dueDate : int,
  tardinessCost : int,
  mpmTime : int,
  seed : IntInf.int,
  basedata : string
}
```

RCPSP problem aligned with RcpspProblem.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rcpsp_problem.name"></a>`name` | `string` | Problem name. |
| <a name="fld-rcpsp_problem.resources"></a>`resources` | `rcpsp_resource vector` | Project resources. |
| <a name="fld-rcpsp_problem.tasks"></a>`tasks` | `rcpsp_task vector` | Project tasks (conventionally source `0`, sink `n-1`). |
| <a name="fld-rcpsp_problem.isconsumerproducer"></a>`isConsumerProducer` | `bool` | `true` for consumer/producer reservoir variant. |
| <a name="fld-rcpsp_problem.isresourceinvestment"></a>`isResourceInvestment` | `bool` | `true` for resource investment cost-minimization variant. |
| <a name="fld-rcpsp_problem.isrcpspmax"></a>`isRcpspMax` | `bool` | `true` for generalized precedence lag (RCPSP/max) variant. |
| <a name="fld-rcpsp_problem.deadline"></a>`deadline` | `int` | Strict project deadline (`<= 0` means none). |
| <a name="fld-rcpsp_problem.horizon"></a>`horizon` | `int` | Optional safe horizon (`<= 0` means auto-compute). |
| <a name="fld-rcpsp_problem.releasedate"></a>`releaseDate` | `int` | PSPLIB release date metadata. |
| <a name="fld-rcpsp_problem.duedate"></a>`dueDate` | `int` | PSPLIB due date metadata. |
| <a name="fld-rcpsp_problem.tardinesscost"></a>`tardinessCost` | `int` | PSPLIB tardiness cost metadata. |
| <a name="fld-rcpsp_problem.mpmtime"></a>`mpmTime` | `int` | PSPLIB MPM critical-path metadata. |
| <a name="fld-rcpsp_problem.seed"></a>`seed` | `IntInf.int` | Benchmark generator seed metadata. |
| <a name="fld-rcpsp_problem.basedata"></a>`basedata` | `string` | PSPLIB basedata metadata. |

### <a name="type-rcpsp_solution"></a>`rcpsp_solution`

```sml
type rcpsp_solution = {
  status : status,
  startOfTask : IntInf.int vector,
  selectedRecipeOfTask : int vector,
  makespan : IntInf.int,
  objectiveValue : IntInf.int,
  solverInfo : string
}
```

RCPSP solution aligned with RcpspAssignment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rcpsp_solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-rcpsp_solution.startoftask"></a>`startOfTask` | `IntInf.int vector` | Scheduled start time of each task. |
| <a name="fld-rcpsp_solution.selectedrecipeoftask"></a>`selectedRecipeOfTask` | `int vector` | 0-based selected recipe index per task. |
| <a name="fld-rcpsp_solution.makespan"></a>`makespan` | `IntInf.int` | Maximum completion time across all tasks. |
| <a name="fld-rcpsp_solution.objectivevalue"></a>`objectiveValue` | `IntInf.int` | Exact objective (makespan or total resource investment cost). |
| <a name="fld-rcpsp_solution.solverinfo"></a>`solverInfo` | `string` | Diagnostic solver summary. |

## Course Scheduling

### <a name="type-course_spec"></a>`course_spec`

```sml
type course_spec = {
  displayName : string,
  meetingsCount : int,
  maxCapacity : int,
  minCapacity : int,
  consecutiveSlotsCount : int,
  teacherIndices : int vector,
  teacherSectionCounts : int vector,
  roomIndices : int vector
}
```

Course specification aligned with Course in course\_scheduling.proto.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-course_spec.displayname"></a>`displayName` | `string` | Course display name. |
| <a name="fld-course_spec.meetingscount"></a>`meetingsCount` | `int` | Meetings per schedule rotation (at most one per day). |
| <a name="fld-course_spec.maxcapacity"></a>`maxCapacity` | `int` | Maximum students per section (`<= 0` means unbounded). |
| <a name="fld-course_spec.mincapacity"></a>`minCapacity` | `int` | Minimum students per section (`>= 0`). |
| <a name="fld-course_spec.consecutiveslotscount"></a>`consecutiveSlotsCount` | `int` | Consecutive time slots per meeting (`1` or `2`). |
| <a name="fld-course_spec.teacherindices"></a>`teacherIndices` | `int vector` | Teacher indices teaching sections of this course. |
| <a name="fld-course_spec.teachersectioncounts"></a>`teacherSectionCounts` | `int vector` | Number of sections taught by each listed teacher. |
| <a name="fld-course_spec.roomindices"></a>`roomIndices` | `int vector` | Candidate room indices (empty if rooms are unassigned). |

### <a name="type-teacher_spec"></a>`teacher_spec`

```sml
type teacher_spec = {
  displayName : string,
  restrictedTimeSlots : int vector
}
```

Teacher specification aligned with Teacher in course\_scheduling.proto.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-teacher_spec.displayname"></a>`displayName` | `string` | Teacher display name. |
| <a name="fld-teacher_spec.restrictedtimeslots"></a>`restrictedTimeSlots` | `int vector` | Disallowed global time slot indices. |

### <a name="type-student_spec"></a>`student_spec`

```sml
type student_spec = {
  displayName : string,
  courseIndices : int vector
}
```

Student specification aligned with Student in course\_scheduling.proto.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-student_spec.displayname"></a>`displayName` | `string` | Student display name. |
| <a name="fld-student_spec.courseindices"></a>`courseIndices` | `int vector` | Required course indices for this student. |

### <a name="type-room_spec"></a>`room_spec`

```sml
type room_spec = {
  displayName : string,
  capacity : int
}
```

Room specification aligned with Room in course\_scheduling.proto.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-room_spec.displayname"></a>`displayName` | `string` | Room display name. |
| <a name="fld-room_spec.capacity"></a>`capacity` | `int` | Maximum student capacity of the room. |

### <a name="type-course_problem"></a>`course_problem`

```sml
type course_problem = {
  displayName : string,
  daysCount : int,
  dailyTimeSlotCount : int,
  courses : course_spec vector,
  teachers : teacher_spec vector,
  students : student_spec vector,
  rooms : room_spec vector
}
```

Complete course scheduling instance aligned with CourseSchedulingModel.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-course_problem.displayname"></a>`displayName` | `string` | Schedule display name. |
| <a name="fld-course_problem.dayscount"></a>`daysCount` | `int` | Number of days in rotation (`>= 1`). |
| <a name="fld-course_problem.dailytimeslotcount"></a>`dailyTimeSlotCount` | `int` | Time slots per day (`>= 1`). |
| <a name="fld-course_problem.courses"></a>`courses` | `course_spec vector` | Courses to schedule. |
| <a name="fld-course_problem.teachers"></a>`teachers` | `teacher_spec vector` | Available teachers. |
| <a name="fld-course_problem.students"></a>`students` | `student_spec vector` | Students to enroll. |
| <a name="fld-course_problem.rooms"></a>`rooms` | `room_spec vector` | Available rooms. |

### <a name="type-class_assignment"></a>`class_assignment`

```sml
type class_assignment = {
  courseIndex : int,
  sectionNumber : int,
  timeSlots : int vector,
  roomIndices : int vector
}
```

Scheduled time slots and rooms for one course section.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_assignment.courseindex"></a>`courseIndex` | `int` | 0-based course index. |
| <a name="fld-class_assignment.sectionnumber"></a>`sectionNumber` | `int` | 0-based section index within the course. |
| <a name="fld-class_assignment.timeslots"></a>`timeSlots` | `int vector` | Assigned global time slot indices. |
| <a name="fld-class_assignment.roomindices"></a>`roomIndices` | `int vector` | Assigned room indices aligned with `timeSlots` (or empty). |

### <a name="type-student_assignment"></a>`student_assignment`

```sml
type student_assignment = {
  studentIndex : int,
  courseIndices : int vector,
  sectionIndices : int vector
}
```

Section enrollment assignment for one student.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-student_assignment.studentindex"></a>`studentIndex` | `int` | 0-based student index. |
| <a name="fld-student_assignment.courseindices"></a>`courseIndices` | `int vector` | Enrolled course indices. |
| <a name="fld-student_assignment.sectionindices"></a>`sectionIndices` | `int vector` | Assigned section number aligned with `courseIndices`. |

### <a name="type-course_solution"></a>`course_solution`

```sml
type course_solution = {
  status : status,
  message : string,
  classAssignments : class_assignment vector,
  studentAssignments : student_assignment vector
}
```

Complete course scheduling result aligned with CourseSchedulingResult.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-course_solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-course_solution.message"></a>`message` | `string` | Human-readable solver diagnostic. |
| <a name="fld-course_solution.classassignments"></a>`classAssignments` | `class_assignment vector` | Section time-slot and room assignments. |
| <a name="fld-course_solution.studentassignments"></a>`studentAssignments` | `student_assignment vector` | Student section enrollments. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default scheduling options (`horizonOverride = NONE`, [`CombOptLimits.default`](../sig/COMBOPT_LIMITS.md#val-default)).

### <a name="val-statustostring"></a>`statusToString`

```sml
val statusToString : status -> string
```

`statusToString st` returns the canonical uppercase status name of `st`.

### <a name="val-validatejobshop"></a>`validateJobShop`

```sml
val validateJobShop : CombOptLimits.t -> jssp_problem -> unit
```

`validateJobShop lim prob` checks bounds, indices, and job-precedence acyclicity of `prob`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`InvalidModel`, `InvalidIndex`, `CyclicGraph`, or `LimitExceeded`).

### <a name="val-solvejobshop"></a>`solveJobShop`

```sml
val solveJobShop : options -> jssp_problem -> jssp_solution
```

`solveJobShop opts prob` solves JSSP or FJSSP `prob` via CP-SAT `NoOverlap` and precedences.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid models, cyclic precedences, or exceeded limits.

### <a name="val-checkjobshopsolution"></a>`checkJobShopSolution`

```sml
val checkJobShopSolution : jssp_problem * jssp_solution -> check_report
```

`checkJobShopSolution (prob, sol)` independently verifies task durations, precedences, machines, transitions, and costs.

### <a name="val-validatercpsp"></a>`validateRcpsp`

```sml
val validateRcpsp : CombOptLimits.t -> rcpsp_problem -> unit
```

`validateRcpsp lim prob` checks bounds, indices, and rejects cyclic precedence graphs before solving.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`InvalidModel`, `InvalidIndex`, `CyclicGraph`, or `LimitExceeded`).

### <a name="val-solvercpsp"></a>`solveRcpsp`

```sml
val solveRcpsp : options -> rcpsp_problem -> rcpsp_solution
```

`solveRcpsp opts prob` solves single- or multi-mode RCPSP `prob` via CP-SAT `Cumulative`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid models, cyclic precedences, or exceeded limits.

### <a name="val-checkrcpspsolution"></a>`checkRcpspSolution`

```sml
val checkRcpspSolution : rcpsp_problem * rcpsp_solution -> check_report
```

`checkRcpspSolution (prob, sol)` independently verifies precedences, lags, resource profiles, and objective.

### <a name="val-validatecourse"></a>`validateCourse`

```sml
val validateCourse : CombOptLimits.t -> course_problem -> unit
```

`validateCourse lim prob` checks course, teacher, student, room, and slot counts against `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`InvalidModel`, `InvalidIndex`, or `LimitExceeded`).

### <a name="val-solvecourse"></a>`solveCourse`

```sml
val solveCourse : options -> course_problem -> course_solution
```

`solveCourse opts prob` solves course scheduling instance `prob` via [`CpSolver`](../../cpsat/str/CpSolver.md).

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid models or exceeded limits.

### <a name="val-checkcoursesolution"></a>`checkCourseSolution`

```sml
val checkCourseSolution : course_problem * course_solution -> check_report
```

`checkCourseSolution (prob, sol)` independently verifies meetings, teachers, rooms, capacities, and student conflicts.

## See also

[`COMBOPT_ERROR`](../sig/COMBOPT_ERROR.md), [`COMBOPT_LIMITS`](../sig/COMBOPT_LIMITS.md), `CP_MODEL`, `CP_SOLVER`

---

<sub>Generated by runedoc from lib/math/combopt/schedule\_sig.sml; do not edit.</sub>
