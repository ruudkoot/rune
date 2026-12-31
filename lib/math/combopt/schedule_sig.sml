(* Job-Shop, Flexible Job-Shop, RCPSP, and Course Scheduling over `CpSolver`.

   Models JSSP/FJSSP with optional machine alternatives, setup transition
   matrices, job precedences, and earliness/tardiness objectives; single- and
   multi-mode RCPSP (renewable, non-renewable, consumer/producer, resource
   investment, generalized RCPSP/max precedence lags, and cyclic-precedence
   rejection); and school Course Scheduling, each with an independent solution
   verifier.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/scheduling` (`JsspInputProblem`,
   `RcpspProblem`, `CourseSchedulingModel`).

   See also: `COMBOPT_ERROR`, `COMBOPT_LIMITS`, `CP_MODEL`, `CP_SOLVER` *)
signature SCHEDULE =
sig
  (* Shared scheduling solver termination status. *)
  datatype status =
      Optimal    (* Proven optimal schedule found. *)
    | Feasible   (* Feasible schedule found without proven optimality. *)
    | Infeasible (* No feasible schedule exists. *)
    | Invalid    (* Problem failed structural validation. *)
    | Unknown    (* Solver limit reached before finding a proven verdict. *)

  (* Configuration options shared across scheduling solvers. *)
  type options = {
    horizonOverride : int option, (* Optional explicit horizon cap (`NONE` computes automatically). *)
    limits : CombOptLimits.t      (* Pre-allocation, job, task, horizon, and iteration limits. *)
  }

  (* Independent verification report returned by scheduling solution checkers. *)
  type check_report = {
    feasible : bool,         (* `true` iff every precedence, resource, and capacity constraint holds. *)
    objective : IntInf.int,  (* Exact recomputed integer objective (makespan or total cost). *)
    violations : string list (* Human-readable diagnostic messages if infeasible. *)
  }

  (* ---- Job-Shop & Flexible Job-Shop Scheduling (JSSP / FJSSP) ---- *)

  (* Single alternative machine assignment for a task inside a job. *)
  type jssp_alternative = {
    machine : int,        (* 0-based machine index. *)
    duration : IntInf.int, (* Non-negative processing duration. *)
    cost : IntInf.int     (* Cost incurred when this alternative is selected. *)
  }

  (* Task with one (JSSP) or multiple (FJSSP) alternative machine modes. *)
  type jssp_task = {
    alternatives : jssp_alternative vector (* Non-empty vector of allowed machine modes. *)
  }

  (* Job consisting of ordered tasks with hard window and soft due-date penalties. *)
  type jssp_job = {
    name : string,                  (* Optional job name. *)
    tasks : jssp_task vector,       (* Sequential tasks executed in order. *)
    earliestStart : IntInf.int option, (* Optional hard lower bound on job start time. *)
    latestEnd : IntInf.int option,  (* Optional hard upper bound on job completion time. *)
    earlyDueDate : IntInf.int,      (* Target early due date (`<= lateDueDate` when active). *)
    lateDueDate : IntInf.int,       (* Target late due date. *)
    earlinessCostPerUnit : IntInf.int, (* Non-negative penalty per unit early before `earlyDueDate`. *)
    latenessCostPerUnit : IntInf.int   (* Non-negative penalty per unit late after `lateDueDate`. *)
  }

  (* Machine with optional sequence-dependent job transition delay matrix. *)
  type jssp_machine = {
    name : string,                            (* Optional machine name. *)
    transitionTimes : IntInf.int vector option (* Optional flat `numJobs * numJobs` transition matrix. *)
  }

  (* Inter-job precedence `start(secondJob) >= end(firstJob) + minDelay`. *)
  type jssp_precedence = {
    firstJob : int,        (* 0-based predecessor job index. *)
    secondJob : int,       (* 0-based successor job index. *)
    minDelay : IntInf.int  (* Minimum delay between end of `firstJob` and start of `secondJob`. *)
  }

  (* Job-Shop or Flexible Job-Shop scheduling problem aligned with JsspInputProblem. *)
  type jssp_problem = {
    name : string,                        (* Problem name. *)
    jobs : jssp_job vector,               (* Jobs to schedule. *)
    machines : jssp_machine vector,       (* Available disjunctive machines. *)
    precedences : jssp_precedence vector, (* Inter-job precedence constraints. *)
    makespanCostPerUnit : IntInf.int,     (* Weight of makespan in the total cost objective. *)
    scalingFactor : real option,          (* Optional display scaling factor for total cost. *)
    seed : int                            (* Optional benchmark generator seed metadata. *)
  }

  (* Scheduled execution of one task in a JSSP/FJSSP solution. *)
  type jssp_assigned_task = {
    alternativeIndex : int, (* Selected index into `#alternatives task`. *)
    machine : int,          (* Selected 0-based machine index. *)
    startTime : IntInf.int, (* Scheduled start time. *)
    endTime : IntInf.int    (* Scheduled completion time (`startTime + duration`). *)
  }

  (* Scheduled execution and cost breakdown of one job. *)
  type jssp_assigned_job = {
    tasks : jssp_assigned_task vector, (* Assigned tasks in job order. *)
    dueDateCost : IntInf.int,          (* Earliness plus lateness penalty for this job. *)
    sumOfTaskCosts : IntInf.int        (* Sum of selected alternative costs across tasks. *)
  }

  (* Complete JSSP/FJSSP schedule aligned with JsspOutputSolution. *)
  type jssp_solution = {
    status : status,                 (* Solver termination status. *)
    jobs : jssp_assigned_job vector, (* Per-job task schedules and costs. *)
    makespan : IntInf.int,           (* Maximum completion time across all jobs. *)
    makespanCost : IntInf.int,       (* `makespan * makespanCostPerUnit`. *)
    totalCost : IntInf.int,          (* Total unscaled integer objective. *)
    scaledTotalCost : real,          (* Total cost multiplied by `scalingFactor` (default `1.0`). *)
    solverInfo : string              (* Diagnostic solver summary. *)
  }

  (* ---- Resource-Constrained Project Scheduling (RCPSP) ---- *)

  (* Renewable, non-renewable, or consumer/producer resource in an RCPSP instance. *)
  type rcpsp_resource = {
    maxCapacity : int, (* Maximum capacity (`-1` when variable in resource investment problems). *)
    minCapacity : int, (* Minimum level for consumer/producer resources (`-1` if unused). *)
    renewable : bool,  (* `true` for renewable cumulative resource; `false` for non-renewable. *)
    unitCost : int     (* Unit capacity cost for resource investment problems (`0` otherwise). *)
  }

  (* Execution mode (recipe) of an RCPSP task. *)
  type rcpsp_recipe = {
    duration : int,       (* Non-negative mode duration. *)
    demands : int vector, (* Resource demands aligned with `resources`. *)
    resources : int vector (* 0-based resource indices aligned with `demands`. *)
  }

  (* Task node inside an RCPSP precedence DAG or RCPSP/max delay network. *)
  type rcpsp_task = {
    successors : int vector,                   (* 0-based successor task indices. *)
    recipes : rcpsp_recipe vector,             (* Available execution modes (`length >= 1`). *)
    successorDelays : int vector vector vector (* Optional `[succIdx][mode1][mode2]` min start-to-start lags. *)
  }

  (* RCPSP problem aligned with RcpspProblem. *)
  type rcpsp_problem = {
    name : string,                    (* Problem name. *)
    resources : rcpsp_resource vector, (* Project resources. *)
    tasks : rcpsp_task vector,        (* Project tasks (conventionally source `0`, sink `n-1`). *)
    isConsumerProducer : bool,        (* `true` for consumer/producer reservoir variant. *)
    isResourceInvestment : bool,      (* `true` for resource investment cost-minimization variant. *)
    isRcpspMax : bool,                (* `true` for generalized precedence lag (RCPSP/max) variant. *)
    deadline : int,                   (* Strict project deadline (`<= 0` means none). *)
    horizon : int,                    (* Optional safe horizon (`<= 0` means auto-compute). *)
    releaseDate : int,                (* PSPLIB release date metadata. *)
    dueDate : int,                    (* PSPLIB due date metadata. *)
    tardinessCost : int,              (* PSPLIB tardiness cost metadata. *)
    mpmTime : int,                    (* PSPLIB MPM critical-path metadata. *)
    seed : IntInf.int,                (* Benchmark generator seed metadata. *)
    basedata : string                 (* PSPLIB basedata metadata. *)
  }

  (* RCPSP solution aligned with RcpspAssignment. *)
  type rcpsp_solution = {
    status : status,                 (* Solver termination status. *)
    startOfTask : IntInf.int vector, (* Scheduled start time of each task. *)
    selectedRecipeOfTask : int vector, (* 0-based selected recipe index per task. *)
    makespan : IntInf.int,           (* Maximum completion time across all tasks. *)
    objectiveValue : IntInf.int,     (* Exact objective (makespan or total resource investment cost). *)
    solverInfo : string              (* Diagnostic solver summary. *)
  }

  (* ---- Course Scheduling ---- *)

  (* Course specification aligned with Course in course_scheduling.proto. *)
  type course_spec = {
    displayName : string,           (* Course display name. *)
    meetingsCount : int,            (* Meetings per schedule rotation (at most one per day). *)
    maxCapacity : int,              (* Maximum students per section (`<= 0` means unbounded). *)
    minCapacity : int,              (* Minimum students per section (`>= 0`). *)
    consecutiveSlotsCount : int,    (* Consecutive time slots per meeting (`1` or `2`). *)
    teacherIndices : int vector,    (* Teacher indices teaching sections of this course. *)
    teacherSectionCounts : int vector, (* Number of sections taught by each listed teacher. *)
    roomIndices : int vector        (* Candidate room indices (empty if rooms are unassigned). *)
  }

  (* Teacher specification aligned with Teacher in course_scheduling.proto. *)
  type teacher_spec = {
    displayName : string,           (* Teacher display name. *)
    restrictedTimeSlots : int vector (* Disallowed global time slot indices. *)
  }

  (* Student specification aligned with Student in course_scheduling.proto. *)
  type student_spec = {
    displayName : string,     (* Student display name. *)
    courseIndices : int vector (* Required course indices for this student. *)
  }

  (* Room specification aligned with Room in course_scheduling.proto. *)
  type room_spec = {
    displayName : string, (* Room display name. *)
    capacity : int        (* Maximum student capacity of the room. *)
  }

  (* Complete course scheduling instance aligned with CourseSchedulingModel. *)
  type course_problem = {
    displayName : string,        (* Schedule display name. *)
    daysCount : int,             (* Number of days in rotation (`>= 1`). *)
    dailyTimeSlotCount : int,    (* Time slots per day (`>= 1`). *)
    courses : course_spec vector, (* Courses to schedule. *)
    teachers : teacher_spec vector, (* Available teachers. *)
    students : student_spec vector, (* Students to enroll. *)
    rooms : room_spec vector     (* Available rooms. *)
  }

  (* Scheduled time slots and rooms for one course section. *)
  type class_assignment = {
    courseIndex : int,       (* 0-based course index. *)
    sectionNumber : int,     (* 0-based section index within the course. *)
    timeSlots : int vector,  (* Assigned global time slot indices. *)
    roomIndices : int vector (* Assigned room indices aligned with `timeSlots` (or empty). *)
  }

  (* Section enrollment assignment for one student. *)
  type student_assignment = {
    studentIndex : int,        (* 0-based student index. *)
    courseIndices : int vector, (* Enrolled course indices. *)
    sectionIndices : int vector (* Assigned section number aligned with `courseIndices`. *)
  }

  (* Complete course scheduling result aligned with CourseSchedulingResult. *)
  type course_solution = {
    status : status,                               (* Solver termination status. *)
    message : string,                              (* Human-readable solver diagnostic. *)
    classAssignments : class_assignment vector,    (* Section time-slot and room assignments. *)
    studentAssignments : student_assignment vector (* Student section enrollments. *)
  }

  (* Default scheduling options (`horizonOverride = NONE`, `CombOptLimits.default`). *)
  val defaultOptions : options

  (* `statusToString st` returns the canonical uppercase status name of `st`. *)
  val statusToString : status -> string

  (* `validateJobShop lim prob` checks bounds, indices, and job-precedence acyclicity of `prob`.

     Raises: `CombOptError.Error` (`InvalidModel`, `InvalidIndex`, `CyclicGraph`, or `LimitExceeded`). *)
  val validateJobShop : CombOptLimits.t -> jssp_problem -> unit

  (* `solveJobShop opts prob` solves JSSP or FJSSP `prob` via CP-SAT `NoOverlap` and precedences.

     Raises: `CombOptError.Error` on invalid models, cyclic precedences, or exceeded limits. *)
  val solveJobShop : options -> jssp_problem -> jssp_solution

  (* `checkJobShopSolution (prob, sol)` independently verifies task durations, precedences, machines, transitions, and costs. *)
  val checkJobShopSolution : jssp_problem * jssp_solution -> check_report

  (* `validateRcpsp lim prob` checks bounds, indices, and rejects cyclic precedence graphs before solving.

     Raises: `CombOptError.Error` (`InvalidModel`, `InvalidIndex`, `CyclicGraph`, or `LimitExceeded`). *)
  val validateRcpsp : CombOptLimits.t -> rcpsp_problem -> unit

  (* `solveRcpsp opts prob` solves single- or multi-mode RCPSP `prob` via CP-SAT `Cumulative`.

     Raises: `CombOptError.Error` on invalid models, cyclic precedences, or exceeded limits. *)
  val solveRcpsp : options -> rcpsp_problem -> rcpsp_solution

  (* `checkRcpspSolution (prob, sol)` independently verifies precedences, lags, resource profiles, and objective. *)
  val checkRcpspSolution : rcpsp_problem * rcpsp_solution -> check_report

  (* `validateCourse lim prob` checks course, teacher, student, room, and slot counts against `lim`.

     Raises: `CombOptError.Error` (`InvalidModel`, `InvalidIndex`, or `LimitExceeded`). *)
  val validateCourse : CombOptLimits.t -> course_problem -> unit

  (* `solveCourse opts prob` solves course scheduling instance `prob` via `CpSolver`.

     Raises: `CombOptError.Error` on invalid models or exceeded limits. *)
  val solveCourse : options -> course_problem -> course_solution

  (* `checkCourseSolution (prob, sol)` independently verifies meetings, teachers, rooms, capacities, and student conflicts. *)
  val checkCourseSolution : course_problem * course_solution -> check_report
end
