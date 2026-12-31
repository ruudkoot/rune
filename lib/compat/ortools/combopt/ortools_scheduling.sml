(* Shallow vendor-isolated Google OR-Tools v10.0 `scheduling` facade.

   Implements: ORTOOLS_SCHEDULING *)
structure OrToolsScheduling :> ORTOOLS_SCHEDULING =
struct
  datatype status = datatype Schedule.status
  type jssp_problem = Schedule.jssp_problem
  type jssp_solution = Schedule.jssp_solution
  type rcpsp_problem = Schedule.rcpsp_problem
  type rcpsp_solution = Schedule.rcpsp_solution
  type course_problem = Schedule.course_problem
  type course_solution = Schedule.course_solution

  fun parseJssp text = CombOptCodec.parseJssp CombOptLimits.default text
  fun parseFjssp text = CombOptCodec.parseFjssp CombOptLimits.default text
  fun solveJobShop prob = Schedule.solveJobShop Schedule.defaultOptions prob
  fun checkJobShopSolution ps = Schedule.checkJobShopSolution ps
  fun encodeJsspProto prob = CombOptProto.encodeJsspProblem prob
  fun decodeJsspProto bytes = CombOptProto.decodeJsspProblem CombOptLimits.default bytes

  fun parsePsplib text = CombOptCodec.parseRcpspPsplib CombOptLimits.default text
  fun parsePatterson text = CombOptCodec.parseRcpspPatterson CombOptLimits.default text
  fun parseProgenMax text = CombOptCodec.parseRcpspProgenMax CombOptLimits.default text
  fun solveRcpsp prob = Schedule.solveRcpsp Schedule.defaultOptions prob
  fun checkRcpspSolution ps = Schedule.checkRcpspSolution ps
  fun encodeRcpspProto prob = CombOptProto.encodeRcpspProblem prob
  fun decodeRcpspProto bytes = CombOptProto.decodeRcpspProblem CombOptLimits.default bytes

  fun solveCourse prob = Schedule.solveCourse Schedule.defaultOptions prob
  fun checkCourseSolution ps = Schedule.checkCourseSolution ps
  fun encodeCourseProto prob = CombOptProto.encodeCourseModel prob
  fun decodeCourseProto bytes = CombOptProto.decodeCourseModel CombOptLimits.default bytes
end
