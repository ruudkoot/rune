(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Cube.t`, `CellSet.t`, `MdxAst.statement`, and `CubePlan.t`
   activated upon `rune-repl --library cube` or `:load cube`.

   Implements: CUBE_REPL *)
structure CubeRepl :> CUBE_REPL =
struct
  type print_options = CubeFmt.options
  val defaultOptions : print_options = CubeFmt.defaultOptions

  val maxRows : int ref = ref (#maxRows defaultOptions)
  val maxCols : int ref = ref (#maxCols defaultOptions)
  val maxCellWidth : int ref = ref (#maxCellWidth defaultOptions)
  val ascii : bool ref = ref (#ascii defaultOptions)
  val showSlicer : bool ref = ref (#showSlicer defaultOptions)
  val showStats : bool ref = ref (#showStats defaultOptions)
  val indentHierarchy : bool ref = ref (#indentHierarchy defaultOptions)
  val replOptions : print_options ref = ref defaultOptions
  val lastReplOptions : print_options ref = ref defaultOptions

  fun syncOptions () : print_options =
    let
      val ro = !replOptions
    in
      if ro <> !lastReplOptions then
        (maxRows := #maxRows ro;
         maxCols := #maxCols ro;
         maxCellWidth := #maxCellWidth ro;
         ascii := #ascii ro;
         showSlicer := #showSlicer ro;
         showStats := #showStats ro;
         indentHierarchy := #indentHierarchy ro;
         lastReplOptions := ro;
         ro)
      else
        let
          val cur : print_options = {
            maxRows = !maxRows,
            maxCols = !maxCols,
            maxCellWidth = !maxCellWidth,
            ascii = !ascii,
            showSlicer = !showSlicer,
            showStats = !showStats,
            indentHierarchy = !indentHierarchy,
            emptyText = #emptyText ro
          }
        in
          replOptions := cur;
          lastReplOptions := cur;
          cur
        end
    end

  fun setPrintOptions (opts : print_options) : unit =
    (maxRows := #maxRows opts;
     maxCols := #maxCols opts;
     maxCellWidth := #maxCellWidth opts;
     ascii := #ascii opts;
     showSlicer := #showSlicer opts;
     showStats := #showStats opts;
     indentHierarchy := #indentHierarchy opts;
     replOptions := opts;
     lastReplOptions := opts)

  fun getPrintOptions () : print_options = syncOptions ()

  fun currentOptions () : CubeFmt.options = syncOptions ()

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
    PrettyRepl.docToPrettyWith {width = 100000, roleName = roleToRepl} doc

  fun unitDocToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    PrettyRepl.unitDocToPrettyWith (Int.max (40, !Compiler.lineLength)) doc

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

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter ppCube;
     Compiler.addPrettyPrinter ppCellSet;
     Compiler.addPrettyPrinter ppStmt;
     Compiler.addPrettyPrinter ppPlan)

  val () = installPrinters ()
end
