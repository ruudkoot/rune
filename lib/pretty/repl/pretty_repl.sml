(* Shared bridge converting Pretty.doc layouts into Compiler.pretty trees
   with Unicode DisplayWidth.columns measurement.

   Implements: PRETTY_REPL *)
structure PrettyRepl :> PRETTY_REPL =
struct
  val defaultWidth : int = 80

  fun textNode (s : string) : Compiler.pretty =
    let
      val w = DisplayWidth.columns s
    in
      if w = String.size s then Compiler.PrettyString s
      else Compiler.PrettyStringWithWidth (s, w)
    end

  fun spaces (n : int) : string =
    if n <= 0 then ""
    else CharVector.tabulate (n, fn _ => #" ")

  fun docToPrettyWith {width : int, roleName : 'role -> string} (doc : 'role Pretty.doc) : Compiler.pretty =
    let
      val pieces = Pretty.layout (Int.max (0, width)) doc
      fun mkRoleBlock (rl : 'role, items : Compiler.pretty list) : Compiler.pretty =
        Compiler.PrettyBlock
          (0, true, [Compiler.ContextProperty ("role", roleName rl)], items)

      fun pushItem (item : Compiler.pretty, (rlOpt, acc) :: rest) =
            (rlOpt, item :: acc) :: rest
        | pushItem (item, []) = [(NONE, [item])]

      fun unwindForNewline ([(NONE, acc)], closedRoles) =
            ([(NONE, acc)], closedRoles)
        | unwindForNewline ((NONE, acc) :: rest, closedRoles) =
            let
              val blk = Compiler.PrettyBlock (0, true, [], List.rev acc)
            in
              unwindForNewline (pushItem (blk, rest), closedRoles)
            end
        | unwindForNewline ((SOME rl, acc) :: rest, closedRoles) =
            let
              val rest' =
                if List.null acc then rest
                else pushItem (mkRoleBlock (rl, List.rev acc), rest)
            in
              unwindForNewline (rest', rl :: closedRoles)
            end
        | unwindForNewline ([], closedRoles) = ([(NONE, [])], closedRoles)

      fun reopenRoles (stack, []) = stack
        | reopenRoles (stack, rl :: rls) = reopenRoles ((SOME rl, []) :: stack, rls)

      fun finishStack [(NONE, acc)] =
            Compiler.PrettyBlock (0, true, [], List.rev acc)
        | finishStack ((NONE, acc) :: rest) =
            let
              val blk = Compiler.PrettyBlock (0, true, [], List.rev acc)
            in
              finishStack (pushItem (blk, rest))
            end
        | finishStack ((SOME rl, acc) :: rest) =
            if List.null acc then finishStack rest
            else
              let
                val blk = mkRoleBlock (rl, List.rev acc)
              in
                finishStack (pushItem (blk, rest))
              end
        | finishStack [] = Compiler.PrettyBlock (0, true, [], [])

      fun loop ([], stack) = finishStack stack
        | loop (p :: ps, stack) =
            case p of
              Pretty.Text s =>
                if s = "" then loop (ps, stack)
                else loop (ps, pushItem (textNode s, stack))
            | Pretty.Newline ind =>
                let
                  val (rootStack, closedRoles) = unwindForNewline (stack, [])
                  val rootStack' = pushItem (Compiler.PrettyLineBreak, rootStack)
                  val rootStack'' =
                    if ind > 0 then pushItem (Compiler.PrettyString (spaces ind), rootStack')
                    else rootStack'
                in
                  loop (ps, reopenRoles (rootStack'', closedRoles))
                end
            | Pretty.Begin rl =>
                loop (ps, (SOME rl, []) :: stack)
            | Pretty.End =>
                (case stack of
                   (SOME rl, acc) :: parent =>
                     if List.null acc then loop (ps, parent)
                     else loop (ps, pushItem (mkRoleBlock (rl, List.rev acc), parent))
                 | _ => loop (ps, stack))
    in
      loop (pieces, [(NONE, [])])
    end

  fun unitDocToPrettyWith (width : int) (doc : unit Pretty.doc) : Compiler.pretty =
    let
      val pieces = Pretty.layout (Int.max (0, width)) doc
      fun loop ([], acc) =
            Compiler.PrettyBlock (0, true, [], List.rev acc)
        | loop (p :: ps, acc) =
            case p of
              Pretty.Text s =>
                if s = "" then loop (ps, acc)
                else loop (ps, textNode s :: acc)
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
            | Pretty.End => loop (ps, acc)
    in
      loop (pieces, [])
    end

  fun unitDocToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    unitDocToPrettyWith defaultWidth doc
end
