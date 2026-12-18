(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Cube.t`, `CellSet.t`, `MdxAst.statement`, and `CubePlan.t`
   activated upon `rune-repl --library cube` or `:load cube`.

   Implements: CUBE_REPL *)
structure CubeRepl :> CUBE_REPL =
struct
  val maxRows : int ref = ref 24
  val maxCols : int ref = ref 12
  val maxCellWidth : int ref = ref 28
  val ascii : bool ref = ref false
  val showSlicer : bool ref = ref true
  val showStats : bool ref = ref true
  val indentHierarchy : bool ref = ref true

  fun currentOptions () : CubeFmt.options = {
    maxRows = !maxRows,
    maxCols = !maxCols,
    maxCellWidth = !maxCellWidth,
    ascii = !ascii,
    showSlicer = !showSlicer,
    showStats = !showStats,
    indentHierarchy = !indentHierarchy,
    emptyText = ""
  }

  fun roleToRepl (r : CubeFmt.role) : string =
    case r of
      CubeFmt.RoleBorder => "repl.ui"
    | CubeFmt.RoleAxisHeader => "syn.keyword"
    | CubeFmt.RoleMember => "text"
    | CubeFmt.RoleSubtotal => "syn.type"
    | CubeFmt.RoleMeasure => "syn.type"
    | CubeFmt.RoleNumber => "syn.number"
    | CubeFmt.RoleEmpty => "faint"
    | CubeFmt.RoleError => "syn.error"
    | CubeFmt.RoleBanner => "syn.type"

  fun textNode (s : string) : Compiler.pretty =
    let
      val w = DisplayWidth.columns s
    in
      if w = String.size s then Compiler.PrettyString s
      else Compiler.PrettyStringWithWidth (s, w)
    end

  fun docToPretty (doc : CubeFmt.role Pretty.doc) : Compiler.pretty =
    let
      val pieces = Pretty.layout 100000 doc
      fun spaces n =
        if n <= 0 then ""
        else CharVector.tabulate (n, fn _ => #" ")
      fun pushItem (item : Compiler.pretty, (rlOpt, acc) :: rest) =
            (rlOpt, item :: acc) :: rest
        | pushItem (_, []) = []
      fun loop ([], [(NONE, acc)]) =
            Compiler.PrettyBlock (0, true, [], List.rev acc)
        | loop ([], (NONE, acc) :: rest) =
            let
              val blk = Compiler.PrettyBlock (0, true, [], List.rev acc)
            in
              loop ([], pushItem (blk, rest))
            end
        | loop ([], (SOME rl, acc) :: rest) =
            let
              val blk =
                Compiler.PrettyBlock
                  (0, true, [Compiler.ContextProperty ("role", roleToRepl rl)], List.rev acc)
            in
              loop ([], pushItem (blk, rest))
            end
        | loop ([], []) = Compiler.PrettyBlock (0, true, [], [])
        | loop (p :: ps, stack) =
            (case p of
               Pretty.Text s =>
                 loop (ps, pushItem (textNode s, stack))
             | Pretty.Newline ind =>
                 let
                   val stack' = pushItem (Compiler.PrettyLineBreak, stack)
                   val stack'' =
                     if ind > 0 then pushItem (Compiler.PrettyString (spaces ind), stack')
                     else stack'
                 in
                   loop (ps, stack'')
                 end
             | Pretty.Begin rl =>
                 loop (ps, (SOME rl, []) :: stack)
             | Pretty.End =>
                 (case stack of
                    (SOME rl, acc) :: parent =>
                      let
                        val blk =
                          Compiler.PrettyBlock
                            (0, true, [Compiler.ContextProperty ("role", roleToRepl rl)], List.rev acc)
                      in
                        loop (ps, pushItem (blk, parent))
                      end
                  | _ => loop (ps, stack)))
    in
      loop (pieces, [(NONE, [])])
    end

  fun unitDocToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    let
      val width = Int.max (40, !Compiler.lineLength)
      val pieces = Pretty.layout width doc
      fun spaces n =
        if n <= 0 then ""
        else CharVector.tabulate (n, fn _ => #" ")
      fun loop ([], acc) =
            Compiler.PrettyBlock (0, true, [], List.rev acc)
        | loop (p :: ps, acc) =
            (case p of
               Pretty.Text s =>
                 loop (ps, textNode s :: acc)
             | Pretty.Newline ind =>
                 let
                   val acc' = Compiler.PrettyLineBreak :: acc
                   val acc'' =
                     if ind > 0 then Compiler.PrettyString (spaces ind) :: acc'
                     else acc'
                 in
                   loop (ps, acc'')
                 end
             | Pretty.Begin () => loop (ps, acc)
             | Pretty.End => loop (ps, acc))
    in
      loop (pieces, [])
    end

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun prettyCube (depth : int) (c : Cube.t) : Compiler.pretty =
    if depth <= 0 then dots
    else docToPretty (CubeFmt.cubeSummaryToDoc (currentOptions ()) c)

  fun prettyCellSet (depth : int) (cs : CellSet.t) : Compiler.pretty =
    if depth <= 0 then dots
    else docToPretty (CubeFmt.cellSetToDoc (currentOptions ()) cs)

  fun prettyStmt (depth : int) (stmt : MdxAst.statement) : Compiler.pretty =
    if depth <= 0 then dots
    else unitDocToPretty (MdxAst.stmtToDoc stmt)

  fun prettyPlan (depth : int) (plan : CubePlan.t) : Compiler.pretty =
    if depth <= 0 then dots
    else unitDocToPretty (CubePlan.toDoc plan)

  fun ppCube (d : int) () (c : Cube.t) : Compiler.pretty = prettyCube d c
  fun ppCellSet (d : int) () (cs : CellSet.t) : Compiler.pretty = prettyCellSet d cs
  fun ppStmt (d : int) () (s : MdxAst.statement) : Compiler.pretty = prettyStmt d s
  fun ppPlan (d : int) () (p : CubePlan.t) : Compiler.pretty = prettyPlan d p

  val () =
    (Compiler.addPrettyPrinter ppCube;
     Compiler.addPrettyPrinter ppCellSet;
     Compiler.addPrettyPrinter ppStmt;
     Compiler.addPrettyPrinter ppPlan)
end
