(* Root compilation entry unit for compiling the frozen Scheme SML runtime
   support layer (`bin/rscheme.support.layer`) with `rune --units --emit-units`.

   Referencing `ScmSupport` pulls the entire Scheme runtime layer (`ScmVal`,
   `ScmNum`, `ScmEqual`, `ScmControl`, `ScmRecords`, `ScmPorts`, `ScmBytevec`,
   `ScmHashtab`, `ScmEnums`, `ScmPrims`, `ScmSupport`) together with
   `lib/collections`, `lib/binary`, `lib/unicode`, `lib/digest`, `lib/rational`,
   `lib/math/float`, and `lib/random` into the emitted `.rbu`/`.rbi` unit layer
   deterministically. *)
structure ScmSupportEntry =
struct
  val init : unit -> unit = ScmSupport.rt_init
end
