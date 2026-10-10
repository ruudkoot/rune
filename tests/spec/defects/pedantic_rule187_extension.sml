(* Item: Section 8, rule 187 [pedantic]. "The negative premise in rule 187
   ... interpreted strictly precludes any conforming implementation from
   providing any sort of conservative semantic extension to the language":
   val s = "no"; strdec val s = "yes"; print s; prints yes exactly when the
   strdec elaborates under some extension.
   Book: prints:no -- Figure 27 types ~ at realint, so ~ 0w1 fails, the
   second program has no effect and s stays "no".
   Fix:  prints:no -- none proposed ("formalising an interactive toplevel
   is not worth the trouble"); under the Basis Library's ~ at word (Rune,
   HaMLet) the program prints yes.
   Tests: the item's program with ~ at word as the extension. *)
val s = "no";
val w = ~ 0w1 val s = "yes";
val () = print (s ^ "\n");
