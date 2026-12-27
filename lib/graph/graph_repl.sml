(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `('n, 'e) Graph.t` and `GraphCsr.t`.

   Implements: GRAPH_REPL *)
structure GraphRepl :> GRAPH_REPL =
struct
  type print_options = {
    maxNodes : int,
    maxEdges : int,
    showDegrees : bool,
    showWeights : bool,
    precision : int
  }

  val defaultOptions : print_options = {
    maxNodes = 8,
    maxEdges = 12,
    showDegrees = true,
    showWeights = true,
    precision = 4
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun dirName (d : GraphCsr.direction) : string =
    case d of
      GraphCsr.Directed => "Directed"
    | GraphCsr.Undirected => "Undirected"
    | GraphCsr.Mixed => "Mixed"

  fun fmtFixed (dec : int) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val p = Int.max (0, Int.min (12, dec))
        val y = if Real.abs x < 0.5e~14 then 0.0 else x
        val s = Real.fmt (StringCvt.FIX (SOME p)) y
      in
        String.map (fn #"~" => #"-" | c => c) s
      end

  fun blockLines ([] : Compiler.pretty list) : Compiler.pretty =
        Compiler.PrettyBlock (0, true, [], [])
    | blockLines (x :: xs) =
        let
          fun inter [] = []
            | inter (y :: ys) = Compiler.PrettyLineBreak :: y :: inter ys
        in
          Compiler.PrettyBlock (0, true, [], x :: inter xs)
        end

  fun prettyGraph (depth : int)
      (showNode : 'n * int -> Compiler.pretty, showEdge : 'e * int -> Compiler.pretty)
      (g : ('n, 'e) Graph.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val nv = Graph.nodeCount g
        val ne = Graph.edgeCount g
        val hdr =
          Compiler.PrettyString (
            "Graph(" ^ dirName (Graph.direction g)
            ^ ", V=" ^ Int.toString nv
            ^ ", E=" ^ Int.toString ne ^ ")")
        val subDepth = Int.max (0, depth - 1)
        val nodeLines =
          if nv = 0 orelse #maxNodes opts <= 0 then []
          else
            let
              val allNodes = Graph.nodes g
              val cap = Int.min (#maxNodes opts, nv)
              val shown = List.take (allNodes, cap)
              fun fmtNode (u, lbl) =
                let
                  val degPart =
                    if #showDegrees opts then
                      [Compiler.PrettyString (" [deg=" ^ Int.toString (Graph.degree (g, u)) ^ "]")]
                    else []
                in
                  Compiler.PrettyBlock (0, false, [],
                    [Compiler.PrettyString ("  v" ^ Int.toString u ^ ": "),
                     showNode (lbl, subDepth)] @ degPart)
                end
              val lines = List.map fmtNode shown
            in
              if nv > cap then
                lines @ [Compiler.PrettyString ("  ... (" ^ Int.toString (nv - cap) ^ " more nodes)")]
              else lines
            end
        val edgeLines =
          if ne = 0 orelse #maxEdges opts <= 0 then []
          else
            let
              val allEdges = Graph.edges g
              val cap = Int.min (#maxEdges opts, ne)
              val shown = List.take (allEdges, cap)
              fun fmtEdge (_, {src, dst, data, directed}) =
                let
                  val arrow = if directed then " -> " else " -- "
                  val dataPart =
                    if #showWeights opts then
                      [Compiler.PrettyString ": ", showEdge (data, subDepth)]
                    else []
                in
                  Compiler.PrettyBlock (0, false, [],
                    [Compiler.PrettyString ("  e(" ^ Int.toString src ^ arrow ^ Int.toString dst ^ ")")]
                    @ dataPart)
                end
              val lines = List.map fmtEdge shown
            in
              if ne > cap then
                lines @ [Compiler.PrettyString ("  ... (" ^ Int.toString (ne - cap) ^ " more edges)")]
              else lines
            end
      in
        blockLines (hdr :: (nodeLines @ edgeLines))
      end

  fun prettyCsr (depth : int) () (g : GraphCsr.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val nv = GraphCsr.nodeCount g
        val ne = GraphCsr.edgeCount g
        val wFlag = GraphCsr.hasWeights g
        val flags =
          (if GraphCsr.isMulti g then ["multi"] else [])
          @ (if GraphCsr.hasSelfLoops g then ["selfLoops"] else [])
        val flagStr = if List.null flags then "" else ", " ^ String.concatWith "," flags
        val hdr =
          Compiler.PrettyString (
            "GraphCsr(" ^ dirName (GraphCsr.direction g)
            ^ ", V=" ^ Int.toString nv
            ^ ", E=" ^ Int.toString ne
            ^ ", weighted=" ^ (if wFlag then "true" else "false")
            ^ flagStr ^ ")")
        val edgeLines =
          if ne = 0 orelse #maxEdges opts <= 0 then []
          else
            let
              val cap = Int.min (#maxEdges opts, ne)
              val lines =
                List.tabulate (cap, fn e =>
                  let
                    val (u, v) = GraphCsr.edgeEndpoints (g, e)
                    val arrow = if GraphCsr.edgeDirected (g, e) then " -> " else " -- "
                    val wStr =
                      if wFlag andalso #showWeights opts then
                        " (w=" ^ fmtFixed (#precision opts) (GraphCsr.edgeWeight (g, e)) ^ ")"
                      else ""
                  in
                    Compiler.PrettyString ("  " ^ Int.toString u ^ arrow ^ Int.toString v ^ wStr)
                  end)
            in
              if ne > cap then
                lines @ [Compiler.PrettyString ("  ... (" ^ Int.toString (ne - cap) ^ " more edges)")]
              else lines
            end
      in
        blockLines (hdr :: edgeLines)
      end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyGraph;
     Compiler.addPrettyPrinter prettyCsr)

  val () = installPrinters ()
end
