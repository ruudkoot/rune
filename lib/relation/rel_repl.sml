(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Rel.t`, `Rel.ordered`, and `RelOltp.t` activated upon
   `rune-repl --library relation` or `:load relation`.

   Implements: REL_REPL *)
structure RelRepl :> REL_REPL =
struct
  type print_options = RelFmt.options
  val defaultOptions : print_options = RelFmt.defaultOptions

  val maxRows : int ref = ref (#maxRows defaultOptions)
  val maxCols : int ref = ref (#maxCols defaultOptions)
  val maxCellWidth : int ref = ref (#maxCellWidth defaultOptions)
  val ascii : bool ref = ref (#ascii defaultOptions)
  val showTypes : bool ref = ref (#showTypes defaultOptions)
  val showFds : bool ref = ref (#showFds defaultOptions)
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
         showTypes := #showTypes ro;
         showFds := #showFds ro;
         lastReplOptions := ro;
         ro)
      else
        let
          val cur : print_options = {
            maxRows = !maxRows,
            maxCols = !maxCols,
            maxCellWidth = !maxCellWidth,
            ascii = !ascii,
            showTypes = !showTypes,
            showFds = !showFds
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
     showTypes := #showTypes opts;
     showFds := #showFds opts;
     replOptions := opts;
     lastReplOptions := opts)

  fun getPrintOptions () : print_options = syncOptions ()

  fun currentOptions () : RelFmt.options = syncOptions ()

  fun roleToRepl (r : RelFmt.role) : string =
    case r of
      RelFmt.RoleBorder => "repl.ui"
    | RelFmt.RoleHeader => "syn.keyword"
    | RelFmt.RoleType => "syn.type"
    | RelFmt.RoleNumber => "syn.number"
    | RelFmt.RoleNull => "faint"
    | RelFmt.RoleText => "text"

  val textNode : string -> Compiler.pretty = PrettyRepl.textNode

  fun docToPrettyWith (roleName : 'role -> string) (doc : 'role Pretty.doc) : Compiler.pretty =
    PrettyRepl.docToPrettyWith {width = 100000, roleName = roleName} doc

  fun unitDocToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    PrettyRepl.unitDocToPrettyWith (Int.max (40, !Compiler.lineLength)) doc

  fun docToPretty (doc : RelFmt.role Pretty.doc) : Compiler.pretty =
    docToPrettyWith roleToRepl doc

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun prettyRel (depth : int) (r : Rel.t) : Compiler.pretty =
    if depth <= 0 then dots
    else docToPretty (RelFmt.toDoc (currentOptions ()) r)

  fun prettyOrdered (depth : int) (ord : Rel.ordered) : Compiler.pretty =
    if depth <= 0 then dots
    else docToPretty (RelFmt.orderedToDoc (currentOptions ()) ord)

  fun prettyOltp (depth : int) (tbl : RelOltp.t) : Compiler.pretty =
    if depth <= 0 then dots
    else docToPretty (RelFmt.oltpToDoc (currentOptions ()) tbl)

  fun addRel (d : int) () (r : Rel.t) : Compiler.pretty = prettyRel d r
  fun addOrdered (d : int) () (ord : Rel.ordered) : Compiler.pretty = prettyOrdered d ord
  fun addOltp (d : int) () (t : RelOltp.t) : Compiler.pretty = prettyOltp d t

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter addRel;
     Compiler.addPrettyPrinter addOrdered;
     Compiler.addPrettyPrinter addOltp)

  val () = installPrinters ()
end
