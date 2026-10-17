(* deriv.sml -- printing derivation trees: one line per node, `[rule N[.i]] INPUTS |- PHRASE => OUTPUTS`, the kids
   indented two spaces (docs/spec.md, Running a program).  The node of a negated premise that held (rule 187's =/=>)
   prints as `[=/=>]`, and the Programs rules 187-189 print as a spine: the recursive premise's node at the level of
   its parent, so that a program's derivation reads one topdec after another. *)
structure Deriv =
struct
  open Term Engine
  (* --derive-full: the dump as the replay needs it (replay.sml): nothing cut, every term resolved after the run (a free
     variable as '?N by its number), a type name with its stamp and attributes, positions dropped, and under each node the
     bindings of the rule's metavariables (the witnesses of the side conditions, which the plain dump does not carry) *)
  val full = ref false
  fun cut (s, n) = if !full orelse String.size s <= n then s else String.substring (s, 0, n - 3) ^ "..."
  fun fullTerm (t : term) : string =
    let fun go t =
          case deref t of
            Atom ("t", i) => let val (n, k, eq) = tyNameInfo i in n ^ "#" ^ Int.toString i ^ "/" ^ Int.toString k ^ (if eq then "=" else "") end
          | Var (ref (Free {id, ...})) => "'?" ^ Int.toString id
          | Con (f, xs) => (case xs of [] => f | _ => f ^ "(" ^ String.concatWith ", " (List.map go xs) ^ ")")
          | Map ME => "{}"
          | Map kvs => "{" ^ String.concatWith ", " (List.map (fn (k, v) => go k ^ " |-> " ^ go v) (mapList kvs)) ^ "}"
          | t' => toString t'
    in go (SpecUnify.resolve t) end
  fun line (D {label, inst, key, ins, phrase, outs, binds, ...}) =
    (if label = "=/=>" then "[=/=>] " else "[rule " ^ label ^ (if inst > 0 then "." ^ Int.toString inst else "") ^ "] ") ^
    (if !full then
       (case ins of [] => "" | _ => String.concatWith ", " (List.map fullTerm ins) ^ " ") ^
       "|- " ^ fullTerm phrase ^
       (if label = "=/=>" then " =/=> (no derivation)" else " => " ^ String.concatWith ", " (List.map fullTerm outs)) ^
       (case binds of [] => "" | _ => "\n    where " ^ String.concatWith "; " (List.map (fn (m, t) => m ^ " = " ^ fullTerm t) binds))
     else
       (case ins of [] => "" | _ => cut (String.concatWith ", " (List.map short ins), 40) ^ " ") ^
       "|- " ^ cut (Pretty.phrase phrase, 60) ^
       (if label = "=/=>" then " =/=> (no derivation)"
        else " => " ^ cut (String.concatWith ", " (List.map (fn t => if String.isPrefix "static/" key then toString (SpecUnify.resolve t) else short t) outs), 80)))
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
