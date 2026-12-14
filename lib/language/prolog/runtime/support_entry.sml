(* Root compilation entry unit for compiling the frozen Prolog SML runtime
   support layer (`bin/rprolog.support.layer`) with `rune --units --emit-units`.

   Referencing `PlSupport` pulls the entire runtime layer, `PlTerm`, syntax
   parser/printer, `lib/unicode`, `lib/rational`, `lib/bdd`, `lib/simplex`, and
   `lib/fd` into the emitted `.rbu`/`.rbi` unit layer deterministically. *)
structure PlSupportEntry =
struct
  val init : unit -> unit = PlSupport.rt_init
  val initSwi : unit -> unit = PlSupport.rt_init_swi
end
