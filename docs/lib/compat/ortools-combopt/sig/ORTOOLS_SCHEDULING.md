# signature ORTOOLS_SCHEDULING

[Google OR-Tools Combinatorial OR Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_SCHEDULING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/combopt/ortools\_scheduling\_sig.sml](../../../../../lib/compat/ortools/combopt/ortools_scheduling_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_SCHEDULING
structure OrToolsScheduling :> ORTOOLS_SCHEDULING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsScheduling`](../str/OrToolsScheduling.md) | Shallow vendor-isolated Google OR-Tools v10.0 `scheduling` facade. | [lib/compat/ortools/combopt/ortools\_scheduling.sml](../../../../../lib/compat/ortools/combopt/ortools_scheduling.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 `scheduling` facade.

Provides pure immutable adapters mirroring OR-Tools JSSP/FJSSP, RCPSP
(PSPLIB, Patterson, ProGenMax), and Course Scheduling parsers, Protobuf
codecs, and CP-SAT solvers, delegating 100% to [`Schedule`](../../../math/combopt/str/Schedule.md), [`CombOptCodec`](../../../math/combopt/str/CombOptCodec.md),
and [`CombOptProto`](../../../math/combopt-io/str/CombOptProto.md).

**Equivalents** Google OR-Tools v10.0 `ortools/scheduling` (`JsspParser`,
`RcpspParser`, `CourseSchedulingModel`).

## Interface

<pre>
signature ORTOOLS_SCHEDULING =
sig
  datatype <a href="#type-status">status</a> = datatype Schedule.status
  type <a href="#type-jssp_problem">jssp_problem</a> = Schedule.jssp_problem
  type <a href="#type-jssp_solution">jssp_solution</a> = Schedule.jssp_solution
  type <a href="#type-rcpsp_problem">rcpsp_problem</a> = Schedule.rcpsp_problem
  type <a href="#type-rcpsp_solution">rcpsp_solution</a> = Schedule.rcpsp_solution
  type <a href="#type-course_problem">course_problem</a> = Schedule.course_problem
  type <a href="#type-course_solution">course_solution</a> = Schedule.course_solution
  val <a href="#val-parsejssp">parseJssp</a> : string -&gt; jssp_problem
  val <a href="#val-parsefjssp">parseFjssp</a> : string -&gt; jssp_problem
  val <a href="#val-solvejobshop">solveJobShop</a> : jssp_problem -&gt; jssp_solution
  val <a href="#val-checkjobshopsolution">checkJobShopSolution</a> : jssp_problem * jssp_solution -&gt; Schedule.check_report
  val <a href="#val-encodejsspproto">encodeJsspProto</a> : jssp_problem -&gt; Word8Vector.vector
  val <a href="#val-decodejsspproto">decodeJsspProto</a> : Word8Vector.vector -&gt; jssp_problem
  val <a href="#val-parsepsplib">parsePsplib</a> : string -&gt; rcpsp_problem
  val <a href="#val-parsepatterson">parsePatterson</a> : string -&gt; rcpsp_problem
  val <a href="#val-parseprogenmax">parseProgenMax</a> : string -&gt; rcpsp_problem
  val <a href="#val-solvercpsp">solveRcpsp</a> : rcpsp_problem -&gt; rcpsp_solution
  val <a href="#val-checkrcpspsolution">checkRcpspSolution</a> : rcpsp_problem * rcpsp_solution -&gt; Schedule.check_report
  val <a href="#val-encodercpspproto">encodeRcpspProto</a> : rcpsp_problem -&gt; Word8Vector.vector
  val <a href="#val-decodercpspproto">decodeRcpspProto</a> : Word8Vector.vector -&gt; rcpsp_problem
  val <a href="#val-solvecourse">solveCourse</a> : course_problem -&gt; course_solution
  val <a href="#val-checkcoursesolution">checkCourseSolution</a> : course_problem * course_solution -&gt; Schedule.check_report
  val <a href="#val-encodecourseproto">encodeCourseProto</a> : course_problem -&gt; Word8Vector.vector
  val <a href="#val-decodecourseproto">decodeCourseProto</a> : Word8Vector.vector -&gt; course_problem
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype Schedule.status
```

Termination status replicated from [`Schedule.status`](../../../math/combopt/sig/SCHEDULE.md#type-status).

### <a name="type-jssp_problem"></a>`jssp_problem`

```sml
type jssp_problem = Schedule.jssp_problem
```

Job-shop problem aliasing [`Schedule.jssp_problem`](../../../math/combopt/sig/SCHEDULE.md#type-jssp_problem).

### <a name="type-jssp_solution"></a>`jssp_solution`

```sml
type jssp_solution = Schedule.jssp_solution
```

Job-shop solution aliasing [`Schedule.jssp_solution`](../../../math/combopt/sig/SCHEDULE.md#type-jssp_solution).

### <a name="type-rcpsp_problem"></a>`rcpsp_problem`

```sml
type rcpsp_problem = Schedule.rcpsp_problem
```

RCPSP problem aliasing [`Schedule.rcpsp_problem`](../../../math/combopt/sig/SCHEDULE.md#type-rcpsp_problem).

### <a name="type-rcpsp_solution"></a>`rcpsp_solution`

```sml
type rcpsp_solution = Schedule.rcpsp_solution
```

RCPSP solution aliasing [`Schedule.rcpsp_solution`](../../../math/combopt/sig/SCHEDULE.md#type-rcpsp_solution).

### <a name="type-course_problem"></a>`course_problem`

```sml
type course_problem = Schedule.course_problem
```

Course scheduling model aliasing [`Schedule.course_problem`](../../../math/combopt/sig/SCHEDULE.md#type-course_problem).

### <a name="type-course_solution"></a>`course_solution`

```sml
type course_solution = Schedule.course_solution
```

Course scheduling result aliasing [`Schedule.course_solution`](../../../math/combopt/sig/SCHEDULE.md#type-course_solution).

### <a name="val-parsejssp"></a>`parseJssp`

```sml
val parseJssp : string -> jssp_problem
```

`parseJssp text` parses an OR-Library, Taillard, SDST, or JET JSSP string.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed text or exceeded limits.

### <a name="val-parsefjssp"></a>`parseFjssp`

```sml
val parseFjssp : string -> jssp_problem
```

`parseFjssp text` parses a Brandimarte Flexible Job-Shop string.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed text or exceeded limits.

### <a name="val-solvejobshop"></a>`solveJobShop`

```sml
val solveJobShop : jssp_problem -> jssp_solution
```

`solveJobShop prob` solves JSSP or FJSSP `prob` via [`Schedule.solveJobShop`](../../../math/combopt/sig/SCHEDULE.md#val-solvejobshop).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid models, cyclic precedences, or exceeded limits.

### <a name="val-checkjobshopsolution"></a>`checkJobShopSolution`

```sml
val checkJobShopSolution : jssp_problem * jssp_solution -> Schedule.check_report
```

`checkJobShopSolution (prob, sol)` independently verifies a JSSP/FJSSP solution.

### <a name="val-encodejsspproto"></a>`encodeJsspProto`

```sml
val encodeJsspProto : jssp_problem -> Word8Vector.vector
```

`encodeJsspProto prob` encodes `prob` as JsspInputProblem binary bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-decodejsspproto"></a>`decodeJsspProto`

```sml
val decodeJsspProto : Word8Vector.vector -> jssp_problem
```

`decodeJsspProto bytes` decodes JsspInputProblem binary bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-parsepsplib"></a>`parsePsplib`

```sml
val parsePsplib : string -> rcpsp_problem
```

`parsePsplib text` parses a PSPLIB RCPSP string.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed text, cyclic precedences, or exceeded limits.

### <a name="val-parsepatterson"></a>`parsePatterson`

```sml
val parsePatterson : string -> rcpsp_problem
```

`parsePatterson text` parses a Patterson RCPSP string.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed text, cyclic precedences, or exceeded limits.

### <a name="val-parseprogenmax"></a>`parseProgenMax`

```sml
val parseProgenMax : string -> rcpsp_problem
```

`parseProgenMax text` parses a ProGen/max RCPSP/max string.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed text, positive-delay cycles, or exceeded limits.

### <a name="val-solvercpsp"></a>`solveRcpsp`

```sml
val solveRcpsp : rcpsp_problem -> rcpsp_solution
```

`solveRcpsp prob` solves RCPSP `prob` via [`Schedule.solveRcpsp`](../../../math/combopt/sig/SCHEDULE.md#val-solvercpsp).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid models, cyclic precedences, or exceeded limits.

### <a name="val-checkrcpspsolution"></a>`checkRcpspSolution`

```sml
val checkRcpspSolution : rcpsp_problem * rcpsp_solution -> Schedule.check_report
```

`checkRcpspSolution (prob, sol)` independently verifies an RCPSP solution.

### <a name="val-encodercpspproto"></a>`encodeRcpspProto`

```sml
val encodeRcpspProto : rcpsp_problem -> Word8Vector.vector
```

`encodeRcpspProto prob` encodes `prob` as RcpspProblem binary bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-decodercpspproto"></a>`decodeRcpspProto`

```sml
val decodeRcpspProto : Word8Vector.vector -> rcpsp_problem
```

`decodeRcpspProto bytes` decodes RcpspProblem binary bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-solvecourse"></a>`solveCourse`

```sml
val solveCourse : course_problem -> course_solution
```

`solveCourse prob` solves course scheduling model `prob` via [`Schedule.solveCourse`](../../../math/combopt/sig/SCHEDULE.md#val-solvecourse).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid models or exceeded limits.

### <a name="val-checkcoursesolution"></a>`checkCourseSolution`

```sml
val checkCourseSolution : course_problem * course_solution -> Schedule.check_report
```

`checkCourseSolution (prob, sol)` independently verifies a course schedule.

### <a name="val-encodecourseproto"></a>`encodeCourseProto`

```sml
val encodeCourseProto : course_problem -> Word8Vector.vector
```

`encodeCourseProto prob` encodes `prob` as CourseSchedulingModel binary bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-decodecourseproto"></a>`decodeCourseProto`

```sml
val decodeCourseProto : Word8Vector.vector -> course_problem
```

`decodeCourseProto bytes` decodes CourseSchedulingModel binary bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

## See also

`SCHEDULE`, `COMBOPT_CODEC`, `COMBOPT_PROTO`

---

<sub>Generated by runedoc from lib/compat/ortools/combopt/ortools\_scheduling\_sig.sml; do not edit.</sub>
