(* Recursive-descent parser for Standard ML '97 with precedence-climbing
   resolution of user-defined infix operators. *)
structure Parser =
struct
  (* The top-level declarations of each file that end a top-level
     declaration of the Definition (Section 8: topdec), by the end of their
     span: those a `;` or the end of the file follows, which the parser does
     not otherwise keep. Elaborate settles flexible records there
     (--flex-records=topdec), and the REPL compiles a topdec as one unit.
     The file's parsed last are its own. *)
  val topdecEnds : unit StampTable.table StringMap.map ref = ref StringMap.empty
  val () = CompilerState.refRoot ("Parser.topdecEnds", topdecEnds, StringMap.map StampTable.copy)
  fun endsTopdec ({file, stop, ...} : Source.span) : bool =
    case StringMap.find (!topdecEnds, file) of
      SOME t => isSome (StampTable.find (t, stop))
    | NONE => false
  (* those of one text, for a session to put away once the text is compiled
     and to bring back where it compiles it again (ReplLoop) *)
  fun endings (name : string) : unit StampTable.table option = StringMap.find (!topdecEnds, name)
  fun setEndings (name : string, table : unit StampTable.table option) : unit =
    topdecEnds := (case table of
                     SOME t => StringMap.insert (!topdecEnds, name, t)
                   | NONE => if StringMap.member (!topdecEnds, name) then StringMap.remove (!topdecEnds, name) else !topdecEnds)

  (* The extension of or-patterns, (p1 | ... | pn): off (Standard ML '97)
     unless the driver sets it (--or-patterns). *)
  val orPatterns = ref false
  val () = CompilerState.cellRoot ("Parser.orPatterns", orPatterns)

  local
    structure Core = ParserCoreFn
      (struct
         type id_gen = unit
         fun newIdGen () = ()
         fun freshId () = Ast.freshId ()
         val lookupFixity = Fixity.lookup
         val recover = false
       end)
  in
    datatype item = datatype Core.item
    datatype ctx = datatype Core.ctx

    (* Parse the tokens of a file (Lexer.tokenize), so that the driver can look
       at them before it decides what else to parse. *)
    fun parseTokensWith (toks : Lexer.item vector, initialFixity : Fixity.env) : Ast.program * Fixity.env =
      let
        val file = #file (#2 (Vector.sub (toks, 0)))
        val table = StampTable.table 16
        val () = topdecEnds := StringMap.insert (!topdecEnds, file, table)
        fun onTopdecEnd ({file = f, stop, ...} : Source.span) =
          if f = file then StampTable.insert (table, stop, ())
          else
            case StringMap.find (!topdecEnds, f) of
              SOME t => StampTable.insert (t, stop, ())
            | NONE =>
                let val t = StampTable.table 16
                in StampTable.insert (t, stop, ()); topdecEnds := StringMap.insert (!topdecEnds, f, t) end
      in
        Core.parseTokensWith (toks, initialFixity, !orPatterns, onTopdecEnd)
      end
  end

  (* Parse a file starting from the given fixity environment; returns the
     program and the fixity environment in effect at the end (so that infix
     declarations carry over to later files of the same program). *)
  fun parseFileWith (file : Source.file, initialFixity : Fixity.env) : Ast.program * Fixity.env =
    parseTokensWith (Lexer.tokenize file, initialFixity)

  fun parseFile (file : Source.file) : Ast.program = #1 (parseFileWith (file, Fixity.initial))
end
