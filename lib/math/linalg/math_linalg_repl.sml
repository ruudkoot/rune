(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `IntMat.t` and `RatMat.t`.

   Implements: MATH_LINALG_REPL *)
structure MathLinalgRepl :> MATH_LINALG_REPL =
struct
  type print_options = {
    maxRows : int,
    maxCols : int,
    lineWidth : int
  }

  val defaultOptions : print_options = {
    maxRows = 8,
    maxCols = 8,
    lineWidth = 80
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun padLeft (w : int, s : string) : string =
    let val n = String.size s
    in
      if n >= w then s
      else CharVector.tabulate (w - n, fn _ => #" ") ^ s
    end

  fun formatMatrix (opts : print_options) (r : int) (c : int) (getCell : int * int -> string)
      : Compiler.pretty =
    if r = 0 andalso c = 0 then
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "syn.number")],
         [Compiler.PrettyString "Mat([])"])
    else if r = 0 orelse c = 0 then
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "syn.number")],
         [Compiler.PrettyString ("Mat(" ^ Int.toString r ^ "x" ^ Int.toString c ^ ")")])
    else
      let
        val maxR = Int.max (1, #maxRows opts)
        val maxC = Int.max (1, #maxCols opts)
        val showR = Int.min (r, maxR)
        val showC = Int.min (c, maxC)
        val truncR = r > maxR
        val truncC = c > maxC
        val effW = Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

        val grid =
          List.tabulate (showR, fn i =>
            List.tabulate (showC, fn j => getCell (i, j)))

        val rowStrings =
          List.map (fn row =>
            let val body = String.concatWith ", " row
            in if truncC then body ^ ", ..." else body end) grid

        val singleLine =
          if r = 1 andalso not truncR then
            "Mat([" ^ hd rowStrings ^ "])"
          else
            let
              val rowsPart =
                String.concatWith "; "
                  (if truncR then rowStrings @ ["..."] else rowStrings)
            in
              if truncR orelse truncC then
                "[" ^ rowsPart ^ "] (" ^ Int.toString r ^ "x" ^ Int.toString c ^ ")"
              else
                "[" ^ rowsPart ^ "]"
            end
      in
        if String.size singleLine <= effW then
          Compiler.PrettyBlock
            (0, false, [Compiler.ContextProperty ("role", "syn.number")],
             [Compiler.PrettyString singleLine])
        else
          let
            val colWidths =
              List.tabulate (showC, fn j =>
                List.foldl (fn (row, mx) => Int.max (mx, String.size (List.nth (row, j)))) 0 grid)
            fun fmtAlignedRow row =
              let
                val cells =
                  ListPair.map (fn (s, w) => padLeft (w, s)) (row, colWidths)
                val body = String.concatWith ", " cells
              in
                if truncC then body ^ ", ..." else body
              end
            val alignedRows = List.map fmtAlignedRow grid
            val allLines =
              if truncR then alignedRows @ ["..."] else alignedRows
            val nLines = List.length allLines
            val suffix =
              if truncR orelse truncC then
                "] (" ^ Int.toString r ^ "x" ^ Int.toString c ^ ")"
              else "]"
            fun buildLines (_, []) acc = List.rev acc
              | buildLines (idx, ln :: rest) acc =
                  let
                    val pfx = if idx = 0 then "[" else " "
                    val sfx = if idx = nLines - 1 then suffix else ";"
                    val item = Compiler.PrettyString (pfx ^ ln ^ sfx)
                    val acc' =
                      if idx = nLines - 1 then item :: acc
                      else Compiler.PrettyLineBreak :: item :: acc
                  in
                    buildLines (idx + 1, rest) acc'
                  end
          in
            Compiler.PrettyBlock
              (0, true, [Compiler.ContextProperty ("role", "syn.number")],
               buildLines (0, allLines) [])
          end
      end

  fun prettyIntMat (depth : int) () (m : IntMat.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      formatMatrix (!replOptions) (IntMat.rows m) (IntMat.cols m)
        (fn (i, j) => intInfToAscii (IntMat.sub (m, i, j)))

  fun prettyRatMat (depth : int) () (m : RatMat.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      formatMatrix (!replOptions) (RatMat.rows m) (RatMat.cols m)
        (fn (i, j) => Rational.toString (RatMat.sub (m, i, j)))

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyIntMat;
     Compiler.addPrettyPrinter prettyRatMat)

  val () = installPrinters ()
end
