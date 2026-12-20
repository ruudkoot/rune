(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Rel.t`, `Rel.ordered`, and `RelOltp.t` activated upon
   `rune-repl --library relation` or `:load relation`.

   Implements: REL_REPL *)
structure RelRepl :> REL_REPL =
struct
  val maxRows : int ref = ref 20
  val maxCols : int ref = ref 12
  val maxCellWidth : int ref = ref 32
  val ascii : bool ref = ref false
  val showTypes : bool ref = ref true
  val showFds : bool ref = ref true

  fun currentOptions () : RelFmt.options = {
    maxRows = !maxRows,
    maxCols = !maxCols,
    maxCellWidth = !maxCellWidth,
    ascii = !ascii,
    showTypes = !showTypes,
    showFds = !showFds
  }

  fun roleToRepl (r : RelFmt.role) : string =
    case r of
      RelFmt.RoleBorder => "repl.ui"
    | RelFmt.RoleHeader => "syn.keyword"
    | RelFmt.RoleType => "syn.type"
    | RelFmt.RoleNumber => "syn.number"
    | RelFmt.RoleNull => "faint"
    | RelFmt.RoleText => "text"

  fun textNode (s : string) : Compiler.pretty =
    let
      val w = DisplayWidth.columns s
    in
      if w = String.size s then Compiler.PrettyString s
      else Compiler.PrettyStringWithWidth (s, w)
    end

  fun docToPrettyWithWidth (width : int) (roleName : 'role -> string) (doc : 'role Pretty.doc) : Compiler.pretty =
    let
      val pieces = Pretty.layout width doc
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
              val blk = Compiler.PrettyBlock (0, true, [Compiler.ContextProperty ("role", roleName rl)], List.rev acc)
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
                            (0, true, [Compiler.ContextProperty ("role", roleName rl)], List.rev acc)
                      in
                        loop (ps, pushItem (blk, parent))
                      end
                  | _ => loop (ps, stack)))
    in
      loop (pieces, [(NONE, [])])
    end

  fun docToPrettyWith (roleName : 'role -> string) (doc : 'role Pretty.doc) : Compiler.pretty =
    docToPrettyWithWidth 100000 roleName doc

  fun unitDocToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    docToPrettyWithWidth (Int.max (40, !Compiler.lineLength)) (fn () => "text") doc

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
