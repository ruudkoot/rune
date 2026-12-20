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

  fun docToPretty (doc : CubeFmt.role Pretty.doc) : Compiler.pretty =
    RelRepl.docToPrettyWith roleToRepl doc

  fun unitDocToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    RelRepl.unitDocToPretty doc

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
