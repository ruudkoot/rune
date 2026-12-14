(* Bridge from TableFmt.role Pretty.doc to Rune's Compiler.pretty for rune-repl. *)
structure RelReplPrinter =
struct
  fun roleName (r : TableFmt.role) : string =
    case r of
      TableFmt.RoleBorder => "repl.ui"
    | TableFmt.RoleHeader => "syn.keyword"
    | TableFmt.RoleType => "faint"
    | TableFmt.RoleBanner => "repl.ui"
    | TableFmt.RoleNull => "faint"
    | TableFmt.RoleNumber => "syn.number"
    | TableFmt.RoleText => "syn.string"
    | TableFmt.RoleDefault => ""

  fun leafOfText (s : string) : Compiler.pretty =
    let
      val w = DisplayWidth.columns s
    in
      if w = String.size s then Compiler.PrettyString s
      else Compiler.PrettyStringWithWidth (s, w)
    end

  fun toCompilerPretty (width : int) (doc : TableFmt.role Pretty.doc) : Compiler.pretty =
    let
      val pieces = Pretty.layout (Int.max (40, width)) doc
      fun parse (ps : TableFmt.role Pretty.piece list, acc : Compiler.pretty list)
                : Compiler.pretty list * TableFmt.role Pretty.piece list =
        case ps of
          [] => (List.rev acc, [])
        | Pretty.End :: rest => (List.rev acc, rest)
        | Pretty.Text s :: rest => parse (rest, leafOfText s :: acc)
        | Pretty.Newline ind :: rest =>
            let
              val item =
                if ind <= 0 then [Compiler.PrettyLineBreak]
                else [Compiler.PrettyLineBreak,
                      Compiler.PrettyString (CharVector.tabulate (ind, fn _ => #" "))]
            in
              parse (rest, List.revAppend (item, acc))
            end
        | Pretty.Begin r :: rest =>
            let
              val (inner, after) = parse (rest, [])
              val rn = roleName r
              val props =
                if rn = "" then []
                else [Compiler.ContextProperty ("role", rn)]
              val blk = Compiler.PrettyBlock (0, false, props, inner)
            in
              parse (after, blk :: acc)
            end
      val (items, _) = parse (pieces, [])
    in
      Compiler.PrettyBlock (0, true, [], items)
    end

  fun formatTable (cfg : TableFmt.config) (inp : TableFmt.input) : Compiler.pretty =
    toCompilerPretty (!Compiler.lineLength) (TableFmt.formatDoc cfg inp)
end
