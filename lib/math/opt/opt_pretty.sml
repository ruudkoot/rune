(* Pretty-printing and structured summary tables for optimization models and
   solutions via `lib/pretty`.

   Implements: OPT_PRETTY *)
structure OptPretty :> OPT_PRETTY =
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

  fun senseStr (s : OptLp.sense) : string =
    case s of OptLp.Minimize => "Minimize" | OptLp.Maximize => "Maximize"

  fun vecPreviewDoc (opts : print_options, v : RealVector.vector) : unit Pretty.doc =
    let
      val n = RealVector.length v
      val lim = Int.max (1, #maxVars opts)
      val prec = #precision opts
      fun item i = Pretty.text (fmtReal prec (RealVector.sub (v, i)))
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

  fun linesDoc (ds : unit Pretty.doc list) : unit Pretty.doc =
    case ds of
      [] => Pretty.empty
    | [d] => d
    | d :: rest => Pretty.concat (d :: List.concat (List.map (fn x => [Pretty.hardline, x]) rest))

  fun kv (k : string, v : string) : unit Pretty.doc =
    Pretty.text ("  " ^ k ^ ": " ^ v)

  fun modelDoc (opts : print_options) (m : OptModel.t) : unit Pretty.doc =
    let
      val _ = opts
      val s = OptModel.summary m
      val cls = OptModel.classToString (#problemClass s)
      val header = Pretty.text ("OptModel \"" ^ #name s ^ "\" [" ^ cls ^ ", " ^ senseStr (#sense s) ^ "]")
      val varsLine = kv ("variables",
        Int.toString (#numVars s) ^ " (int=" ^ Int.toString (#numIntVars s)
        ^ ", bin=" ^ Int.toString (#numBinVars s) ^ ")")
      val objLine = kv ("objective",
        (if #hasNonlinObj s then "nonlinear" else if #hasQuadObj s then "quadratic" else "linear"))
      val consLine = kv ("constraints",
        "lin=" ^ Int.toString (#numLinCons s)
        ^ ", quad=" ^ Int.toString (#numQuadCons s)
        ^ ", soc=" ^ Int.toString (#numSocCons s)
        ^ ", sdp=" ^ Int.toString (#numSdpCons s)
        ^ ", nonlin=" ^ Int.toString (#numNonlinCons s))
    in
      linesDoc [header, varsLine, objLine, consLine]
    end

  fun solutionDoc (opts : print_options) (sol : OptModel.solution) : unit Pretty.doc =
    let
      val p = #precision opts
      val header = Pretty.text ("OptModel.solution [" ^ OptModel.classToString (#problemClass sol)
                                ^ ", status=" ^ OptLp.statusToString (#status sol) ^ "]")
      val l1 = kv ("objVal", fmtReal p (#objVal sol))
      val l2 = kv ("residuals",
        "primal=" ^ fmtReal p (#primalRes sol)
        ^ ", dual=" ^ fmtReal p (#dualRes sol)
        ^ ", gap=" ^ fmtReal p (#dualityGap sol))
      val l3 = kv ("iterations", Int.toString (#iterations sol))
      val l4 = Pretty.concat [Pretty.text "  x: ", Pretty.align (vecPreviewDoc (opts, #x sol))]
    in
      linesDoc [header, l1, l2, l3, l4]
    end

  fun lpSolutionDoc (opts : print_options) (sol : OptLp.solution) : unit Pretty.doc =
    let
      val p = #precision opts
      val header = Pretty.text ("OptLp.solution [status=" ^ OptLp.statusToString (#status sol) ^ "]")
      val l1 = kv ("objVal", fmtReal p (#objVal sol))
      val l2 = kv ("residuals",
        "primal=" ^ fmtReal p (#primalRes sol)
        ^ ", dual=" ^ fmtReal p (#dualRes sol)
        ^ ", gap=" ^ fmtReal p (#dualityGap sol))
      val l3 = kv ("iterations", Int.toString (#iterations sol)
        ^ " (presolve elim rows=" ^ Int.toString (#presolveElimRows sol)
        ^ ", cols=" ^ Int.toString (#presolveElimCols sol) ^ ")")
      val l4 = Pretty.concat [Pretty.text "  x: ", Pretty.align (vecPreviewDoc (opts, #x sol))]
    in
      linesDoc [header, l1, l2, l3, l4]
    end

  fun nlpSolutionDoc (opts : print_options) (sol : OptNlp.solution) : unit Pretty.doc =
    let
      val p = #precision opts
      val header = Pretty.text ("OptNlp.solution [status=" ^ OptLp.statusToString (#status sol) ^ "]")
      val l1 = kv ("objVal", fmtReal p (#objVal sol))
      val l2 = kv ("kkt",
        "primal=" ^ fmtReal p (#primalRes sol)
        ^ ", dual=" ^ fmtReal p (#dualRes sol)
        ^ ", comp=" ^ fmtReal p (#compRes sol))
      val l3 = kv ("counts",
        "iterations=" ^ Int.toString (#iterations sol)
        ^ ", funcEvals=" ^ Int.toString (#funcEvals sol))
      val l4 = Pretty.concat [Pretty.text "  x: ", Pretty.align (vecPreviewDoc (opts, #x sol))]
    in
      linesDoc [header, l1, l2, l3, l4]
    end

  fun milpSolutionDoc (opts : print_options) (sol : OptMilp.solution) : unit Pretty.doc =
    let
      val p = #precision opts
      val header = Pretty.text ("OptMilp.solution [status=" ^ OptLp.statusToString (#status sol) ^ "]")
      val l1 = kv ("bounds",
        "bestObj=" ^ fmtReal p (#bestObj sol)
        ^ ", bestBound=" ^ fmtReal p (#bestBound sol)
        ^ ", gap=" ^ fmtReal p (#gap sol))
      val l2 = kv ("tree",
        "nodes=" ^ Int.toString (#nodesExplored sol)
        ^ ", cuts=" ^ Int.toString (#cutsAdded sol)
        ^ ", lpIter=" ^ Int.toString (#lpIterations sol))
      val l3 = Pretty.concat [Pretty.text "  x: ", Pretty.align (vecPreviewDoc (opts, #x sol))]
    in
      linesDoc [header, l1, l2, l3]
    end

  fun modelToStringWith opts m = Pretty.render (Int.max (20, #lineWidth opts)) (modelDoc opts m)
  fun modelToString m = modelToStringWith defaultOptions m
  fun solutionToStringWith opts s = Pretty.render (Int.max (20, #lineWidth opts)) (solutionDoc opts s)
  fun solutionToString s = solutionToStringWith defaultOptions s
end
