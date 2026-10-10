(* errors.sml -- the oracle's diagnostics: positions as FILE:LINE:COL from
   the offsets the phrases carry, and the wording of a failed elaboration
   from the engine's record of the last primitive failure (the rule, the
   premise and why it failed).  The vocabulary is small and fixed; it is
   documented in docs/spec.md, Running a program, and mapped to kinds in
   tests/spec/kinds.txt (the runespec block). *)
structure Errors =
struct
  open Term

  val file : Source.file option ref = ref NONE

  fun position (pos : int) : string =
    case !file of
      SOME f => let val (l, c) = Source.lineCol (f, pos) in #name f ^ ":" ^ Int.toString l ^ ":" ^ Int.toString c end
    | NONE => "?:" ^ Int.toString pos

  fun errorLine (pos, msg) = position pos ^ ": error: " ^ msg
  fun warningLine (pos, msg) = position pos ^ ": warning: " ^ msg

  fun has (s, sub) = String.isSubstring sub s

  (* the wording of a failure: the reasons the engine computed are kept (unbound, duplicate, equality, overloading,
     circular, the explicit type variables, the escaping type names); a rule's premise is named where the premise alone
     says what went wrong; else the type mismatch *)
  fun wording ({pos, rule, label, inst, text, reason, phrase} : Engine.failure) : string =
    let
      val r = reason
      val t = text
      fun constructorName () = Pretty.phrase (case deref phrase of Con ("pat/longvid atpat", [v, _]) => v | Con ("atpat/longvid", [v]) => v | p => p)
    in
      if label = "" then r      (* the front end's own message (a restriction of 2.9 or 3.5 over the AST; engine.sml, solve) *)
      else if String.isPrefix "unbound " r orelse String.isPrefix "duplicate " r orelse has (r, "does not admit equality")
         orelse String.isPrefix "overloaded operator" r orelse String.isPrefix "circular type" r
         orelse String.isPrefix "explicit type variable" r orelse has (r, "escapes its scope")
         (* the Modules wordings (the Modules pass): signature matching (5.6), the flexible names of rules 64 and 78, rule 77's
            duplicate specification, the arity of a realisation (5.2), rule 64's well-formedness and equality *)
         orelse String.isPrefix "signature matching" r orelse has (r, "is not a flexible type") orelse has (r, "parameter(s)")
         orelse has (r, "can only be identified") orelse has (r, "is an equality type but") then r
      else if rule = 35 andalso String.isPrefix "sigma >" t then "constructor " ^ constructorName () ^ " expects an argument (rule 35: " ^ t ^ ")"
      else if (rule = 41 orelse rule = 43) andalso String.isPrefix "sigma >" t then "constructor " ^ constructorName () ^ " takes no argument (rule " ^ label ^ ": " ^ t ^ ")"
      else if has (t, "U inter tyvars") then "explicit type variable cannot be generalised (rule " ^ label ^ ": " ^ t ^ ")"
      else if String.isPrefix "tynames" t andalso has (t, "subset T of C") then "local datatype escapes its scope (rule " ^ label ^ ": " ^ t ^ ")"
      else if String.isPrefix "arity" t then "type constructor applied to the wrong number of type arguments (rule " ^ label ^ ": " ^ t ^ ")"
      else if has (t, "maximises") then "equality attribute (rule " ^ label ^ ": " ^ t ^ ")"
      else if String.isPrefix "type mismatch" r then
        (* the explicit type variables are rigid (4.6): a mismatch that involves one is named as such *)
        let fun rigid s = has (s, " '") orelse String.isPrefix "'" s
            val parts = String.fields (fn c => c = #" ") (String.extract (r, 15, NONE))
            val mentionsTyvar = List.exists (fn w => String.isPrefix "'" w andalso not (String.isPrefix "''" w orelse String.isPrefix "'ov" w) andalso
                                                     String.size w > 1 andalso Char.isAlpha (String.sub (w, 1))) parts
        in if mentionsTyvar then "explicit type variable is rigid: " ^ r ^ " (rule " ^ label ^ ": " ^ t ^ ")"
           else r ^ " (rule " ^ label ^ ": " ^ t ^ ")" end
      else r ^ " (rule " ^ label ^ ": " ^ t ^ ")"
    end
end
