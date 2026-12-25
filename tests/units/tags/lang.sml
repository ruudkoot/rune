(* The first unit of two whose link a cached build refused at --lint=2 (`flags`;
   cross/examples/xproc/publish, XInclude.applyLangFixup): in fix, whose `=` of
   two options is put in place at -O2, the tags of the two are compared, a test
   of the one's for SOME follows, and both are taken apart. The check of the
   whole program at the link (RegVerify, regverify-link) knows the second's tag
   by the first's, in a unit compiled just now; in one read back from the
   cache, as the warm build's are, it did not. *)
structure Lang = struct
  type el = {name : string, attrs : (string * string) list}
  fun lower s = String.map Char.toLower s
  fun find (attrs, key) = Option.map #2 (List.find (fn (k, _) => k = key) attrs)
  fun step (above : string option, attrs) =
    case find (attrs, "lang") of NONE => above | SOME v => if v = "" then NONE else SOME v
  fun fix (el : el, above : string option, parent : string option) : el =
    let
      val raw = find (#attrs el, "lang")
      val lang = step (above, #attrs el)
    in
      case raw of
        SOME _ => el
      | NONE =>
          if Option.map lower lang = Option.map lower parent then el
          else {name = #name el, attrs = ("lang", case lang of SOME l => l | NONE => "") :: #attrs el}
    end
end
