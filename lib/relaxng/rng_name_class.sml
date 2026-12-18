(* ISO/IEC 19757-2 RELAX NG Name Classes with exact witness-point overlap
   and infiniteness decision procedures (docs/plans/lib/relaxng.md, M2).

   Implements: RNG_NAME_CLASS *)
structure RngNameClass :> RNG_NAME_CLASS =
struct
  datatype name_class =
      NcAnyName
    | NcAnyNameExcept of name_class
    | NcNsName of string
    | NcNsNameExcept of string * name_class
    | NcName of {uri : string, localName : string}
    | NcChoice of name_class * name_class

  fun contains (nc : name_class, q as {uri, localName} : {uri : string, localName : string}) : bool =
    case nc of
      NcAnyName => true
    | NcAnyNameExcept exc => not (contains (exc, q))
    | NcNsName ns => uri = ns
    | NcNsNameExcept (ns, exc) => uri = ns andalso not (contains (exc, q))
    | NcName {uri = u, localName = l} => uri = u andalso localName = l
    | NcChoice (a, b) => contains (a, q) orelse contains (b, q)

  (* Collect all explicitly mentioned namespace URIs, local names, and exact pairs. *)
  fun collect (nc : name_class,
               uris : string list ref,
               locs : string list ref,
               pairs : {uri : string, localName : string} list ref) : unit =
    case nc of
      NcAnyName => ()
    | NcAnyNameExcept exc => collect (exc, uris, locs, pairs)
    | NcNsName ns => uris := ns :: !uris
    | NcNsNameExcept (ns, exc) => (uris := ns :: !uris; collect (exc, uris, locs, pairs))
    | NcName (q as {uri, localName}) =>
        (uris := uri :: !uris; locs := localName :: !locs; pairs := q :: !pairs)
    | NcChoice (a, b) => (collect (a, uris, locs, pairs); collect (b, uris, locs, pairs))

  fun dedupStrings (xs : string list) : string list =
    let
      val s = List.foldl (fn (x, acc) => StringSet.add (acc, x)) StringSet.empty xs
    in
      StringSet.toList s
    end

  fun freshString (prefix : string, avoid : string list) : string =
    let
      val s = List.foldl (fn (x, acc) => StringSet.add (acc, x)) StringSet.empty avoid
      fun loop cand =
        if StringSet.member (s, cand) then loop (cand ^ "_") else cand
    in
      loop prefix
    end

  fun overlap (nc1 : name_class, nc2 : name_class) : bool =
    let
      val urisRef = ref ([] : string list)
      val locsRef = ref ([] : string list)
      val pairsRef = ref ([] : {uri : string, localName : string} list)
      val () = collect (nc1, urisRef, locsRef, pairsRef)
      val () = collect (nc2, urisRef, locsRef, pairsRef)
      val uris = dedupStrings (!urisRef)
      val freshUri = freshString ("\000fresh-ns", uris)
      val freshLoc = freshString ("\000fresh-loc", !locsRef)
      fun both q = contains (nc1, q) andalso contains (nc2, q)
    in
      both {uri = freshUri, localName = freshLoc}
      orelse List.exists (fn u => both {uri = u, localName = freshLoc}) uris
      orelse List.exists both (!pairsRef)
    end

  fun isInfinite (nc : name_class) : bool =
    let
      val urisRef = ref ([] : string list)
      val locsRef = ref ([] : string list)
      val pairsRef = ref ([] : {uri : string, localName : string} list)
      val () = collect (nc, urisRef, locsRef, pairsRef)
      val uris = dedupStrings (!urisRef)
      val freshUri = freshString ("\000fresh-ns", uris)
      val freshLoc = freshString ("\000fresh-loc", !locsRef)
    in
      contains (nc, {uri = freshUri, localName = freshLoc})
      orelse List.exists (fn u => contains (nc, {uri = u, localName = freshLoc})) uris
    end

  fun equal (a : name_class, b : name_class) : bool =
    a = b

  fun format (nc : name_class) : string =
    case nc of
      NcAnyName => "*"
    | NcAnyNameExcept exc => "* - (" ^ format exc ^ ")"
    | NcNsName "" => ":*"
    | NcNsName ns => "{" ^ ns ^ "}*"
    | NcNsNameExcept ("", exc) => ":* - (" ^ format exc ^ ")"
    | NcNsNameExcept (ns, exc) => "{" ^ ns ^ "}* - (" ^ format exc ^ ")"
    | NcName {uri = "", localName} => localName
    | NcName {uri, localName} => "{" ^ uri ^ "}" ^ localName
    | NcChoice (a, b) => format a ^ " | " ^ format b
end
