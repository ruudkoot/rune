(* Pretty-printing and structured summary tables for CP-SAT models and responses.

   Implements: CPSAT_PRETTY *)
structure CpSatPretty :> CPSAT_PRETTY =
struct
  type print_options = {
    precision : int,
    maxVars : int,
    lineWidth : int
  }

  val defaultOptions : print_options = {
    precision = 6,
    maxVars = 16,
    lineWidth = 80
  }

  fun fmtIntInf (n : IntInf.int) : string =
    String.map (fn #"~" => #"-" | c => c) (IntInf.toString n)

  fun fmtReal (prec : int) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val p = Int.max (0, Int.min (16, prec))
        val ax = Real.abs x
        val raw =
          if Real.== (x, 0.0) then
            if p = 0 then "0" else "0." ^ CharVector.tabulate (p, fn _ => #"0")
          else if ax >= 1.0e7 orelse ax < 1.0e~4 then
            Real.fmt (StringCvt.SCI (SOME p)) x
          else
            Real.fmt (StringCvt.FIX (SOME p)) x
      in
        String.map (fn #"~" => #"-" | c => c) raw
      end

  fun linesDoc (ds : unit Pretty.doc list) : unit Pretty.doc =
    case ds of
      [] => Pretty.empty
    | [d] => d
    | d :: rest => Pretty.concat (d :: List.concat (List.map (fn x => [Pretty.hardline, x]) rest))

  fun kv (k : string, v : string) : unit Pretty.doc =
    Pretty.text ("  " ^ k ^ ": " ^ v)

  fun solPreviewDoc (opts : print_options, v : IntInf.int vector) : unit Pretty.doc =
    let
      val n = Vector.length v
      val lim = Int.max (1, #maxVars opts)
      fun item i = Pretty.text (fmtIntInf (Vector.sub (v, i)))
      val items =
        if n <= lim then List.tabulate (n, item)
        else
          let
            val headN = Int.max (1, lim div 2)
            val tailN = Int.max (1, lim - headN)
            val headDs = List.tabulate (headN, item)
            val tailDs = List.tabulate (tailN, fn k => item (n - tailN + k))
          in headDs @ [Pretty.ellipsis] @ tailDs end
    in
      Pretty.sequence {opening = "[", closing = "]", separator = ","} items
    end

  fun modelDoc (_ : print_options) (m : CpModel.t) : unit Pretty.doc =
    let
      val s = CpModel.summary m
      val header = Pretty.text ("CpModel \"" ^ #name s ^ "\"")
      val varsLine = kv ("variables",
        Int.toString (#numVars s) ^ " (bool=" ^ Int.toString (#numBoolVars s) ^ ")")
      val consLine = kv ("constraints", Int.toString (#numConstraints s))
      val metaLine = kv ("metadata",
        "objective=" ^ (if #hasObjective s then "yes" else "no")
        ^ ", assumptions=" ^ Int.toString (#numAssumptions s)
        ^ ", strategies=" ^ Int.toString (#numSearchStrategies s))
    in
      linesDoc [header, varsLine, consLine, metaLine]
    end

  fun responseDoc (opts : print_options) (resp : CpSolver.response) : unit Pretty.doc =
    let
      val p = #precision opts
      val st = #stats resp
      val header = Pretty.text ("CpSolver.response [status=" ^ CpSolver.statusToString (#status resp) ^ "]")
      val objLine = kv ("objective",
        "value=" ^ fmtReal p (#objectiveValue resp)
        ^ ", bound=" ^ fmtReal p (#bestObjectiveBound resp))
      val statLine = kv ("search",
        "conflicts=" ^ fmtIntInf (#numConflicts st)
        ^ ", branches=" ^ fmtIntInf (#numBranches st)
        ^ ", restarts=" ^ fmtIntInf (#numRestarts st)
        ^ ", cuts=" ^ Int.toString (#numCutsAdded st))
      val solLine = Pretty.concat [Pretty.text "  solution: ", Pretty.align (solPreviewDoc (opts, #solution resp))]
    in
      linesDoc [header, objLine, statLine, solLine]
    end

  fun modelToStringWith opts m = Pretty.render (Int.max (20, #lineWidth opts)) (modelDoc opts m)
  fun modelToString m = modelToStringWith defaultOptions m
  fun responseToStringWith opts r = Pretty.render (Int.max (20, #lineWidth opts)) (responseDoc opts r)
  fun responseToString r = responseToStringWith defaultOptions r
end
