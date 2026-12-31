(* Shallow vendor-isolated Google OR-Tools v10.0 `scheduling` facade.

   Provides pure immutable adapters mirroring OR-Tools JSSP/FJSSP, RCPSP
   (PSPLIB, Patterson, ProGenMax), and Course Scheduling parsers, Protobuf
   codecs, and CP-SAT solvers, delegating 100% to `Schedule`, `CombOptCodec`,
   and `CombOptProto`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/scheduling` (`JsspParser`,
   `RcpspParser`, `CourseSchedulingModel`).

   See also: `SCHEDULE`, `COMBOPT_CODEC`, `COMBOPT_PROTO` *)
signature ORTOOLS_SCHEDULING =
sig
  (* Termination status replicated from `Schedule.status`. *)
  datatype status = datatype Schedule.status

  (* Job-shop problem aliasing `Schedule.jssp_problem`. *)
  type jssp_problem = Schedule.jssp_problem

  (* Job-shop solution aliasing `Schedule.jssp_solution`. *)
  type jssp_solution = Schedule.jssp_solution

  (* RCPSP problem aliasing `Schedule.rcpsp_problem`. *)
  type rcpsp_problem = Schedule.rcpsp_problem

  (* RCPSP solution aliasing `Schedule.rcpsp_solution`. *)
  type rcpsp_solution = Schedule.rcpsp_solution

  (* Course scheduling model aliasing `Schedule.course_problem`. *)
  type course_problem = Schedule.course_problem

  (* Course scheduling result aliasing `Schedule.course_solution`. *)
  type course_solution = Schedule.course_solution

  (* `parseJssp text` parses an OR-Library, Taillard, SDST, or JET JSSP string.

     Raises: `CombOptError.Error` on malformed text or exceeded limits. *)
  val parseJssp : string -> jssp_problem

  (* `parseFjssp text` parses a Brandimarte Flexible Job-Shop string.

     Raises: `CombOptError.Error` on malformed text or exceeded limits. *)
  val parseFjssp : string -> jssp_problem

  (* `solveJobShop prob` solves JSSP or FJSSP `prob` via `Schedule.solveJobShop`.

     Raises: `CombOptError.Error` on invalid models, cyclic precedences, or exceeded limits. *)
  val solveJobShop : jssp_problem -> jssp_solution

  (* `checkJobShopSolution (prob, sol)` independently verifies a JSSP/FJSSP solution. *)
  val checkJobShopSolution : jssp_problem * jssp_solution -> Schedule.check_report

  (* `encodeJsspProto prob` encodes `prob` as JsspInputProblem binary bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val encodeJsspProto : jssp_problem -> Word8Vector.vector

  (* `decodeJsspProto bytes` decodes JsspInputProblem binary bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val decodeJsspProto : Word8Vector.vector -> jssp_problem

  (* `parsePsplib text` parses a PSPLIB RCPSP string.

     Raises: `CombOptError.Error` on malformed text, cyclic precedences, or exceeded limits. *)
  val parsePsplib : string -> rcpsp_problem

  (* `parsePatterson text` parses a Patterson RCPSP string.

     Raises: `CombOptError.Error` on malformed text, cyclic precedences, or exceeded limits. *)
  val parsePatterson : string -> rcpsp_problem

  (* `parseProgenMax text` parses a ProGen/max RCPSP/max string.

     Raises: `CombOptError.Error` on malformed text, positive-delay cycles, or exceeded limits. *)
  val parseProgenMax : string -> rcpsp_problem

  (* `solveRcpsp prob` solves RCPSP `prob` via `Schedule.solveRcpsp`.

     Raises: `CombOptError.Error` on invalid models, cyclic precedences, or exceeded limits. *)
  val solveRcpsp : rcpsp_problem -> rcpsp_solution

  (* `checkRcpspSolution (prob, sol)` independently verifies an RCPSP solution. *)
  val checkRcpspSolution : rcpsp_problem * rcpsp_solution -> Schedule.check_report

  (* `encodeRcpspProto prob` encodes `prob` as RcpspProblem binary bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val encodeRcpspProto : rcpsp_problem -> Word8Vector.vector

  (* `decodeRcpspProto bytes` decodes RcpspProblem binary bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val decodeRcpspProto : Word8Vector.vector -> rcpsp_problem

  (* `solveCourse prob` solves course scheduling model `prob` via `Schedule.solveCourse`.

     Raises: `CombOptError.Error` on invalid models or exceeded limits. *)
  val solveCourse : course_problem -> course_solution

  (* `checkCourseSolution (prob, sol)` independently verifies a course schedule. *)
  val checkCourseSolution : course_problem * course_solution -> Schedule.check_report

  (* `encodeCourseProto prob` encodes `prob` as CourseSchedulingModel binary bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val encodeCourseProto : course_problem -> Word8Vector.vector

  (* `decodeCourseProto bytes` decodes CourseSchedulingModel binary bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val decodeCourseProto : Word8Vector.vector -> course_problem
end
