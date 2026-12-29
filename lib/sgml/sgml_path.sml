(* Structural addressing over SGML trees: #id, /gi[n]/@attr, ^(dtd)/...,
   and 1-based HyTime treeloc coordinates. *)
structure SgmlPath :> SGML_PATH =
struct
  datatype step =
      ById of string
    | ChildGi of string * int option
    | ChildIndex of int
    | Attr of string
    | TextNode of int
    | CommentNode of int
    | PINode of int
    | Concur of string

  type path = step list

  fun pathErr msg =
    raise SgmlInput.mkError (SgmlPos.Syntax, "SGML-PATH", msg, NONE, SgmlPos.start, [])

  fun parseIndex (s : string) : int =
    if String.size s = 0 orelse not (CharVector.all Ascii.isDigit s) then
      pathErr ("invalid integer path index: " ^ s)
    else
      ((case Int.fromString s of
          SOME n => if n >= 1 then n else pathErr ("1-based path index must be >= 1, got " ^ s)
        | NONE => pathErr ("invalid integer path index: " ^ s))
       handle Overflow => pathErr ("path index overflow: " ^ s))

  fun parseSegment (seg : string) : step =
    if String.size seg = 0 then pathErr "empty path segment"
    else if String.sub (seg, 0) = #"#" then
      let val id = String.extract (seg, 1, NONE)
      in if id = "" then pathErr "empty #id step" else ById id
      end
    else if String.sub (seg, 0) = #"@" then
      let val an = String.extract (seg, 1, NONE)
      in if an = "" then pathErr "empty @attr step" else Attr an
      end
    else if String.isPrefix "^(" seg andalso String.isSuffix ")" seg then
      let val nm = String.substring (seg, 2, String.size seg - 3)
      in if nm = "" then pathErr "empty ^(concur) step" else Concur nm
      end
    else if String.sub (seg, 0) = #"[" andalso String.isSuffix "]" seg then
      ChildIndex (parseIndex (String.substring (seg, 1, String.size seg - 2)))
    else if String.isPrefix "text()[" seg andalso String.isSuffix "]" seg then
      TextNode (parseIndex (String.substring (seg, 7, String.size seg - 8)))
    else if String.isPrefix "comment()[" seg andalso String.isSuffix "]" seg then
      CommentNode (parseIndex (String.substring (seg, 10, String.size seg - 11)))
    else if String.isPrefix "pi()[" seg andalso String.isSuffix "]" seg then
      PINode (parseIndex (String.substring (seg, 5, String.size seg - 6)))
    else
      (* `gi` or `gi[n]` *)
      let
        val ss = Substring.full seg
        val (namePart, rest) = Substring.splitl (fn c => c <> #"[") ss
        val gi = Substring.string namePart
        val restStr = Substring.string rest
      in
        if gi = "" then pathErr ("invalid path segment: " ^ seg)
        else if restStr = "" then ChildGi (gi, NONE)
        else if String.isPrefix "[" restStr andalso String.isSuffix "]" restStr then
          ChildGi (gi, SOME (parseIndex (String.substring (restStr, 1, String.size restStr - 2))))
        else pathErr ("malformed bracket predicate in path segment: " ^ seg)
      end

  fun parse (s : string) : path =
    let
      val trimmed = Ascii.trim s
      val rawSegs =
        if trimmed = "" orelse trimmed = "/" then []
        else
          let
            val stripped = if String.sub (trimmed, 0) = #"/" then String.extract (trimmed, 1, NONE) else trimmed
          in String.fields (fn c => c = #"/") stripped
          end
    in
      List.map parseSegment rawSegs
    end

  fun formatStep st =
    case st of
      ById id => "#" ^ id
    | ChildGi (gi, NONE) => gi
    | ChildGi (gi, SOME n) => gi ^ "[" ^ Int.toString n ^ "]"
    | ChildIndex n => "[" ^ Int.toString n ^ "]"
    | Attr an => "@" ^ an
    | TextNode n => "text()[" ^ Int.toString n ^ "]"
    | CommentNode n => "comment()[" ^ Int.toString n ^ "]"
    | PINode n => "pi()[" ^ Int.toString n ^ "]"
    | Concur d => "^(" ^ d ^ ")"

  fun toString (p : path) : string =
    case p of
      [] => "/"
    | ById id :: rest =>
        "#" ^ id ^ (if null rest then "" else "/" ^ String.concatWith "/" (List.map formatStep rest))
    | _ => "/" ^ String.concatWith "/" (List.map formatStep p)

  fun treeLoc (coords : int list) : path =
    List.map (fn n => if n >= 1 then ChildIndex n else pathErr "treeloc coordinates must be >= 1") coords

  fun giMatches (a : string, b : string) = a = b orelse Ascii.eqIgnoreCase (a, b)

  fun findByIdElem (targetId : string, root : Sgml.element) : Sgml.element option =
    let
      fun hasId (e : Sgml.element) =
        List.exists (fn (a : Sgml.attribute) =>
          (#attrType a = SgmlDtd.Id orelse Ascii.eqIgnoreCase (#name a, "ID"))
          andalso giMatches (#value a, targetId)) (#attributes e)
      fun walk e =
        if hasId e then SOME e
        else
          let
            fun walkKids [] = NONE
              | walkKids (Sgml.Element ch :: rest) =
                  (case walk ch of SOME hit => SOME hit | NONE => walkKids rest)
              | walkKids (_ :: rest) = walkKids rest
          in walkKids (#children e)
          end
    in walk root
    end

  fun childElementsOf (e : Sgml.element) : Sgml.element list =
    List.mapPartial (fn Sgml.Element ch => SOME ch | _ => NONE) (#children e)

  fun nth1 (xs : 'a list, n : int) : 'a option =
    if n < 1 then NONE
    else
      let
        fun lp (_, []) = NONE
          | lp (1, x :: _) = SOME x
          | lp (k, _ :: rest) = lp (k - 1, rest)
      in lp (n, xs)
      end

  fun findElements (p : path) (doc : Sgml.document) : Sgml.element list =
    let
      val (startRoot, restSteps) =
        case p of
          Concur d :: tail =>
            (case List.find (fn (nm, _) => giMatches (nm, d)) (Sgml.concurOf doc) of
               SOME (_, r) => (SOME r, tail)
             | NONE => (NONE, tail))
        | _ => (SOME (Sgml.rootOf doc), p)

      fun eval ([], cur) = cur
        | eval (ById id :: rest, _) =
            (case startRoot of
               NONE => []
             | SOME r =>
                 (case findByIdElem (id, r) of
                    SOME hit => eval (rest, [hit])
                  | NONE => []))
        | eval (ChildGi (gi, idxOpt) :: rest, cur) =
            let
              val next =
                List.concat (List.map (fn e =>
                  let val matched = List.filter (fn ch => giMatches (#gi ch, gi)) (childElementsOf e)
                  in
                    case idxOpt of
                      NONE => matched
                    | SOME n => (case nth1 (matched, n) of SOME x => [x] | NONE => [])
                  end) cur)
            in eval (rest, next)
            end
        | eval (ChildIndex n :: rest, cur) =
            let
              val next =
                List.mapPartial (fn e => nth1 (childElementsOf e, n)) cur
            in eval (rest, next)
            end
        | eval (Attr _ :: _, cur) = cur
        | eval (_ :: rest, cur) = eval (rest, cur)
    in
      case (startRoot, restSteps) of
        (NONE, _) => []
      | (SOME r, []) => [r]
      | (SOME r, ById _ :: _) => eval (restSteps, [r])
      | (SOME r, ChildGi (gi, idxOpt) :: tail) =>
          (* Leading `/root/...` matches root element directly when GI matches root,
             or falls back to root's children! *)
          if giMatches (#gi r, gi) andalso (idxOpt = NONE orelse idxOpt = SOME 1) then
            eval (tail, [r])
          else
            eval (restSteps, [r])
      | (SOME r, ChildIndex 1 :: tail) => eval (tail, [r])
      | (SOME r, _) => eval (restSteps, [r])
    end

  fun findFirst p doc =
    case findElements p doc of
      x :: _ => SOME x
    | [] => NONE

  fun findAttr (p : path) (doc : Sgml.document) : string option =
    case List.rev p of
      Attr an :: revPrefix =>
        (case findFirst (List.rev revPrefix) doc of
           SOME e => Sgml.attrOf (e, an)
         | NONE => NONE)
    | _ => NONE

  fun get (p : path, doc : Sgml.document) : Sgml.element option =
    findFirst p doc

  fun getAll (p : path, doc : Sgml.document) : Sgml.element list =
    findElements p doc

  fun exists (p : path, doc : Sgml.document) : bool =
    case List.rev p of
      Attr _ :: _ => isSome (findAttr p doc)
    | _ => isSome (findFirst p doc)
end
