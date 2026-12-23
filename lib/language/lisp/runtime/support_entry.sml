(* Root compilation entry unit for compiling the frozen Common Lisp SML
   runtime support layer (`bin/rlisp.support.layer`) with
   `rune --units --emit-units`.

   Referencing `ClSupport` pulls the entire Common Lisp runtime layer
   (`ClSym`, `ClPackage`, `ClVal`, `ClNum`, `ClEqual`, `ClSpecial`,
   `ClControl`, `ClArray`, `ClHashtab`, `ClSubtype`, `ClClosRt`, `ClPathname`,
   `ClStream`, `ClPrims`, `ClSupport`) together with `lib/collections`,
   `lib/binary`, `lib/unicode`, `lib/digest`, `lib/rational`, `lib/math/float`,
   `lib/bdd`, and `lib/random` into the emitted `.rbu`/`.rbi` unit layer
   deterministically. *)
structure ClSupportEntry =
struct
  val init : unit -> unit = ClSupport.rt_init
end
