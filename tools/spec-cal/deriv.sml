(* deriv.sml -- printing derivation trees. *)
structure Deriv =
struct
  open Term Engine
  fun cut (s, n) = if String.size s > n then String.substring (s, 0, n - 3) ^ "..." else s
  fun line (D {rule, inst, key, ins, phrase, outs, ...}) =
    "[rule " ^ Int.toString rule ^ (if inst > 0 then "." ^ Int.toString inst else "") ^ "] " ^
    (case ins of [] => "" | _ => cut (String.concatWith ", " (List.map short ins), 40) ^ " ") ^
    "|- " ^ cut (Pretty.phrase phrase, 60) ^ " => " ^ cut (String.concatWith ", " (List.map (fn t => toString (if String.isPrefix "static/" key then Unify.resolve t else t)) outs), 80)
  fun printTree (out : string -> unit, d : deriv) =
    let fun go (d as D {kids, ...}, indent) =
          (out (String.concat (List.tabulate (indent, fn _ => " ")) ^ line d ^ "\n");
           List.app (fn kd => go (kd, indent + 2)) kids)
    in go (d, 0) end
end
