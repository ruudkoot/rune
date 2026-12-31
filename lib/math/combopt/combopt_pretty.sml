(* Pretty-printing and structured summary tables for combinatorial OR models and solutions.

   Implements: COMBOPT_PRETTY *)
structure CombOptPretty :> COMBOPT_PRETTY =
struct
  type print_options = {
    maxItems : int,
    maxRows : int,
    lineWidth : int
  }

  val defaultOptions : print_options = {
    maxItems = 16,
    maxRows = 16,
    lineWidth = 80
  }

  fun linesDoc (ds : unit Pretty.doc list) : unit Pretty.doc =
    case ds of
      [] => Pretty.empty
    | [d] => d
    | d :: rest => Pretty.concat (d :: List.concat (List.map (fn x => [Pretty.hardline, x]) rest))

  fun kv (k : string, v : string) : unit Pretty.doc =
    Pretty.text ("  " ^ k ^ ": " ^ v)

  fun fmtReal (x : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 8)) x)

  fun fmtIntList (cap : int, xs : int list) : string =
    let val n = List.length xs
    in
      if n <= cap then "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"
      else "[" ^ String.concatWith ", " (List.map Int.toString (List.take (xs, cap)))
           ^ ", ... (" ^ Int.toString n ^ " total)]"
    end

  fun knapsackSolutionDoc (opts : print_options) (sol : Knapsack.solution) : unit Pretty.doc =
    linesDoc [
      Pretty.text ("Knapsack.solution [status=" ^ Knapsack.statusToString (#status sol)
                   ^ ", alg=" ^ Knapsack.algorithmToString (#algorithmUsed sol) ^ "]"),
      kv ("profit", IntInf.toString (#profit sol) ^ " (upperBound=" ^ IntInf.toString (#upperBound sol) ^ ")"),
      kv ("selected", fmtIntList (Int.max (1, #maxItems opts), #selectedItems sol)),
      kv ("nodesExplored", Int.toString (#nodesExplored sol))
    ]

  fun setCoverModelDoc (_ : print_options) (m : SetCover.model) : unit Pretty.doc =
    let val v = SetCover.inspect m
    in
      linesDoc [
        Pretty.text ("SetCover.model \"" ^ #name v ^ "\""),
        kv ("shape", Int.toString (#numElements v) ^ " elements x "
            ^ Int.toString (#numSubsets v) ^ " subsets (nnz=" ^ Int.toString (SetCover.numNonzeros m) ^ ")"),
        kv ("properties", "unicost=" ^ Bool.toString (#isUnicost v)
            ^ ", capacityConstraints=" ^ Int.toString (Vector.length (#capacities v)))
      ]
    end

  fun setCoverSolutionDoc (opts : print_options) (sol : SetCover.solution) : unit Pretty.doc =
    linesDoc [
      Pretty.text ("SetCover.solution [status=" ^ SetCover.statusToString (#status sol)
                   ^ ", alg=" ^ #algorithmName sol ^ "]"),
      kv ("cost", fmtReal (#cost sol) ^ " (lowerBound=" ^ fmtReal (#lowerBound sol)
          ^ ", optimal=" ^ Bool.toString (#isOptimal sol) ^ ")"),
      kv ("subsets", fmtIntList (Int.max (1, #maxItems opts), #selectedSubsets sol)),
      kv ("stats", "cardinality=" ^ Int.toString (#cardinality sol)
          ^ ", iterations=" ^ Int.toString (#iterations sol))
    ]

  fun vbpSolutionDoc (opts : print_options) (sol : BinPack.vbp_solution) : unit Pretty.doc =
    let
      val maxB = Int.max (1, #maxRows opts)
      val nb = Vector.length (#bins sol)
      val shown = Int.min (nb, maxB)
      val binLines =
        List.tabulate (shown, fn bi =>
          let
            val b = Vector.sub (#bins sol, bi)
            val pairs = List.tabulate (Vector.length (#itemIndices b), fn k =>
              Int.toString (Vector.sub (#itemIndices b, k)) ^ "x" ^ Int.toString (Vector.sub (#itemCopies b, k)))
          in Pretty.text ("    bin " ^ Int.toString bi ^ ": " ^ String.concatWith ", " pairs) end)
      val extra =
        if nb > shown then [Pretty.text ("    ... (" ^ Int.toString (nb - shown) ^ " more bins)")] else []
    in
      linesDoc (
        Pretty.text ("BinPack.vbp_solution [status=" ^ BinPack.statusToString (#status sol)
                     ^ ", " ^ #solverInfo sol ^ "]")
        :: kv ("objective", fmtReal (#objectiveValue sol) ^ " (bins=" ^ Int.toString (#numBinsUsed sol) ^ ")")
        :: kv ("arcFlow", "nodes=" ^ Int.toString (#arcFlowNodes sol)
               ^ ", arcs=" ^ Int.toString (#arcFlowArcs sol)
               ^ ", dpStates=" ^ Int.toString (#dpStatesExplored sol))
        :: (binLines @ extra))
    end

  fun pack2dSolutionDoc (opts : print_options) (sol : BinPack.pack2d_solution) : unit Pretty.doc =
    let
      val maxP = Int.max (1, #maxRows opts)
      val np = Vector.length (#placements sol)
      val shown = Int.min (np, maxP)
      val pLines =
        List.tabulate (shown, fn i =>
          let val p = Vector.sub (#placements sol, i)
          in
            Pretty.text ("    item " ^ Int.toString (#itemIndex p) ^ "#" ^ Int.toString (#copyIndex p)
                         ^ " -> bin " ^ Int.toString (#binIndex p)
                         ^ " @(" ^ IntInf.toString (#x p) ^ "," ^ IntInf.toString (#y p) ^ ") "
                         ^ IntInf.toString (#width p) ^ "x" ^ IntInf.toString (#height p))
          end)
      val extra =
        if np > shown then [Pretty.text ("    ... (" ^ Int.toString (np - shown) ^ " more placements)")] else []
    in
      linesDoc (
        Pretty.text ("BinPack.pack2d_solution [status=" ^ BinPack.statusToString (#status sol) ^ "]")
        :: kv ("binsUsed", Int.toString (#numBinsUsed sol) ^ " (" ^ #solverInfo sol ^ ")")
        :: (pLines @ extra))
    end

  fun jsspSolutionDoc (opts : print_options) (sol : Schedule.jssp_solution) : unit Pretty.doc =
    let
      val maxJ = Int.max (1, #maxRows opts)
      val nj = Vector.length (#jobs sol)
      val shown = Int.min (nj, maxJ)
      val jLines =
        List.tabulate (shown, fn ji =>
          let
            val aj = Vector.sub (#jobs sol, ji)
            val ts = List.tabulate (Vector.length (#tasks aj), fn ti =>
              let val t = Vector.sub (#tasks aj, ti)
              in "M" ^ Int.toString (#machine t) ^ "[" ^ IntInf.toString (#startTime t)
                 ^ ".." ^ IntInf.toString (#endTime t) ^ "]" end)
          in Pretty.text ("    J" ^ Int.toString ji ^ ": " ^ String.concatWith " -> " ts) end)
      val extra =
        if nj > shown then [Pretty.text ("    ... (" ^ Int.toString (nj - shown) ^ " more jobs)")] else []
    in
      linesDoc (
        Pretty.text ("Schedule.jssp_solution [status=" ^ Schedule.statusToString (#status sol) ^ "]")
        :: kv ("makespan", IntInf.toString (#makespan sol)
               ^ ", totalCost=" ^ IntInf.toString (#totalCost sol)
               ^ " (scaled=" ^ fmtReal (#scaledTotalCost sol) ^ ")")
        :: (jLines @ extra))
    end

  fun rcpspSolutionDoc (opts : print_options) (sol : Schedule.rcpsp_solution) : unit Pretty.doc =
    let
      val maxT = Int.max (1, #maxRows opts)
      val nt = Vector.length (#startOfTask sol)
      val shown = Int.min (nt, maxT)
      val tStrs =
        List.tabulate (shown, fn t =>
          "T" ^ Int.toString t ^ "@" ^ IntInf.toString (Vector.sub (#startOfTask sol, t))
          ^ "(m" ^ Int.toString (Vector.sub (#selectedRecipeOfTask sol, t)) ^ ")")
      val extra = if nt > shown then ["..."] else []
    in
      linesDoc [
        Pretty.text ("Schedule.rcpsp_solution [status=" ^ Schedule.statusToString (#status sol) ^ "]"),
        kv ("objective", IntInf.toString (#objectiveValue sol) ^ " (makespan=" ^ IntInf.toString (#makespan sol) ^ ")"),
        kv ("schedule", String.concatWith ", " (tStrs @ extra))
      ]
    end

  fun courseSolutionDoc (_ : print_options) (sol : Schedule.course_solution) : unit Pretty.doc =
    linesDoc [
      Pretty.text ("Schedule.course_solution [status=" ^ Schedule.statusToString (#status sol) ^ "]"),
      kv ("assignments", Int.toString (Vector.length (#classAssignments sol)) ^ " classes, "
          ^ Int.toString (Vector.length (#studentAssignments sol)) ^ " students"),
      kv ("info", #message sol)
    ]

  fun qapSolutionDoc (opts : print_options) (sol : Qap.solution) : unit Pretty.doc =
    let
      val lbStr = case #lowerBound sol of SOME lb => IntInf.toString lb | NONE => "n/a"
      val pList = Vector.foldr op:: [] (#permutation sol)
    in
      linesDoc [
        Pretty.text ("Qap.solution [status=" ^ Qap.statusToString (#status sol)
                     ^ ", alg=" ^ Qap.algorithmToString (#algorithmUsed sol) ^ "]"),
        kv ("cost", IntInf.toString (#cost sol) ^ " (lowerBound=" ^ lbStr ^ ")"),
        kv ("permutation", fmtIntList (Int.max (1, #maxItems opts), pList)),
        kv ("iterations", Int.toString (#iterations sol))
      ]
    end

  fun render opts doc = Pretty.render (Int.max (20, #lineWidth opts)) doc

  fun setCoverModelToStringWith opts m = render opts (setCoverModelDoc opts m)
  fun setCoverModelToString m = setCoverModelToStringWith defaultOptions m
  fun knapsackSolutionToString sol = render defaultOptions (knapsackSolutionDoc defaultOptions sol)
  fun setCoverSolutionToString sol = render defaultOptions (setCoverSolutionDoc defaultOptions sol)
  fun vbpSolutionToString sol = render defaultOptions (vbpSolutionDoc defaultOptions sol)
  fun jsspSolutionToString sol = render defaultOptions (jsspSolutionDoc defaultOptions sol)
  fun rcpspSolutionToString sol = render defaultOptions (rcpspSolutionDoc defaultOptions sol)
  fun qapSolutionToString sol = render defaultOptions (qapSolutionDoc defaultOptions sol)
end
