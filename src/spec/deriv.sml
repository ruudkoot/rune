(* deriv.sml -- printing derivation trees: one line per node, `[rule N[.i]] INPUTS |- PHRASE => OUTPUTS`, the kids
   indented two spaces (docs/spec.md, Running a program).  The node of a negated premise that held (rule 187's =/=>)
   prints as `[=/=>]`, and the Programs rules 187-189 print as a spine: the recursive premise's node at the level of
   its parent, so that a program's derivation reads one topdec after another. *)
structure Deriv =
struct
  open Term Engine
  fun cut (s, n) = if String.size s > n then String.substring (s, 0, n - 3) ^ "..." else s
  fun line (D {label, inst, key, ins, phrase, outs, ...}) =
    (if label = "=/=>" then "[=/=>] " else "[rule " ^ label ^ (if inst > 0 then "." ^ Int.toString inst else "") ^ "] ") ^
    (case ins of [] => "" | _ => cut (String.concatWith ", " (List.map short ins), 40) ^ " ") ^
    "|- " ^ cut (Pretty.phrase phrase, 60) ^
    (if label = "=/=>" then " =/=> (no derivation)"
     else " => " ^ cut (String.concatWith ", " (List.map (fn t => if String.isPrefix "static/" key then toString (SpecUnify.resolve t) else short t) outs), 80))
  (* printTree prints every node; printTreeWith prints the kids the predicate admits (--derive static leaves the dynamic
     subtrees out of a program's derivation, --derive dyn the static ones) *)
  fun printTreeWith (out : string -> unit, admit : deriv -> bool, d : deriv) =
    let fun go (d as D {key, kids, ...}, indent) =
          (out (String.concat (List.tabulate (indent, fn _ => " ")) ^ line d ^ "\n");
           List.app (fn (kd as D {key = key', ...}) =>
                       if not (admit kd) then ()
                       else if isPrograms key andalso key' = key then go (kd, indent) else go (kd, indent + 2)) kids)
    in go (d, 0) end
  fun printTree (out : string -> unit, d : deriv) = printTreeWith (out, fn _ => true, d)
end
