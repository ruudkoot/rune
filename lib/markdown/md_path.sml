(* Structural Markdown document paths (M7). *)

(* Implements: MD_PATH *)
structure MdPath :> MD_PATH =
struct
  datatype segment =
      Section of string
    | SectionIndex of int
    | Block of int
    | Item of int
    | TableRow of int
    | TableCell of int
    | Task of int
    | Wildcard

  type path = segment list

  fun pathErr (code, msg) =
    raise MdPos.MdError {
      category = MdPos.Path,
      code = code,
      message = msg,
      span = MdPos.emptySpan,
      context = NONE
    }

  val root : path = []
  fun fromSegments segs = segs
  fun segments p = p
  fun section (p, s) = p @ [Section s]
  fun block (p, i) = p @ [Block i]
  fun isConcrete p = List.all (fn Wildcard => false | _ => true) p
  fun equal (a : path, b : path) = a = b

  fun parseBracketInt (prefix : string, tok : string) : int option =
    let val pn = String.size prefix; val tn = String.size tok in
      if String.isPrefix (prefix ^ "[") tok andalso tn > pn + 2 andalso String.sub (tok, tn - 1) = #"]" then
        let
          val inner = String.substring (tok, pn + 1, tn - pn - 2)
        in
          if String.size inner > 0 andalso String.sub (inner, 0) = #"-" then
            Option.map (fn v => ~v) (Int.fromString (String.extract (inner, 1, NONE)))
          else Int.fromString inner
        end
      else NONE
    end

  fun parse (s : string) : path =
    let
      val t = Ascii.trimWith MdUnicode.isAsciiWhite s
    in
      if t = "" orelse t = "/" then []
      else if String.sub (t, 0) = #"#" then
        let
          val parts = String.fields (fn c => c = #"/") (String.extract (t, 1, NONE))
          val () = if List.exists (fn p => p = "") parts then pathErr ("P001", "empty heading segment in Markdown path") else ()
        in
          List.map Section parts
        end
      else
        let
          val parts = String.fields (fn c => c = #".") t
          fun parseOne p =
            if p = "*" then Wildcard
            else if String.size p > 1 andalso String.sub (p, 0) = #"#" then Section (String.extract (p, 1, NONE))
            else
              case parseBracketInt ("section", p) of SOME i => SectionIndex i | NONE =>
              case parseBracketInt ("block", p) of SOME i => Block i | NONE =>
              case parseBracketInt ("item", p) of SOME i => Item i | NONE =>
              case parseBracketInt ("row", p) of SOME i => TableRow i | NONE =>
              case parseBracketInt ("cell", p) of SOME i => TableCell i | NONE =>
              case parseBracketInt ("task", p) of SOME i => Task i | NONE =>
              pathErr ("P002", "invalid Markdown path segment: " ^ p)
        in
          List.map parseOne parts
        end
    end

  fun toString (p : path) : string =
    if List.null p then ""
    else if List.all (fn Section _ => true | _ => false) p then
      "#" ^ String.concatWith "/" (List.map (fn Section s => s | _ => "") p)
    else
      let
        fun fmtIdx i = if i < 0 then "-" ^ Int.toString (~i) else Int.toString i
        fun one seg =
          case seg of
            Section s => "#" ^ s
          | SectionIndex i => "section[" ^ fmtIdx i ^ "]"
          | Block i => "block[" ^ fmtIdx i ^ "]"
          | Item i => "item[" ^ fmtIdx i ^ "]"
          | TableRow i => "row[" ^ fmtIdx i ^ "]"
          | TableCell i => "cell[" ^ fmtIdx i ^ "]"
          | Task i => "task[" ^ fmtIdx i ^ "]"
          | Wildcard => "*"
      in
        String.concatWith "." (List.map one p)
      end

  fun headingMatches (target : string, blk : MdAst.block) : bool =
    case blk of
      MdAst.Heading {id, children, ...} =>
        let
          val title = MdAst.plainText children
          val slug = case id of SOME explicit => explicit | NONE => MdAst.slugify title
          val tSlug = MdAst.slugify target
        in
          title = target orelse slug = target orelse slug = tSlug
        end
    | _ => false

  (* Finds the (headingIdx, endExclusiveIdx) of a heading matching target inside blocks[lo..hi) *)
  fun findSectionRange (blocks : MdAst.block vector, lo : int, hi : int, target : string) : (int * int) option =
    let
      fun findEnd (i, lvl) =
        if i >= hi then hi
        else
          case Vector.sub (blocks, i) of
            MdAst.Heading {level, ...} => if level <= lvl then i else findEnd (i + 1, lvl)
          | _ => findEnd (i + 1, lvl)
      fun scan i =
        if i >= hi then NONE
        else
          let val b = Vector.sub (blocks, i) in
            if headingMatches (target, b) then
              case b of
                MdAst.Heading {level, ...} => SOME (i, findEnd (i + 1, level))
              | _ => NONE
            else scan (i + 1)
          end
    in
      scan lo
    end

  fun findSectionByIndex (blocks : MdAst.block vector, lo : int, hi : int, targetIdx : int) : (int * int) option =
    let
      fun findEnd (i, lvl) =
        if i >= hi then hi
        else
          case Vector.sub (blocks, i) of
            MdAst.Heading {level, ...} => if level <= lvl then i else findEnd (i + 1, lvl)
          | _ => findEnd (i + 1, lvl)
      fun scan (i, count) =
        if i >= hi then NONE
        else
          case Vector.sub (blocks, i) of
            MdAst.Heading {level, ...} =>
              let val e = findEnd (i + 1, level) in
                if count = targetIdx then SOME (i, e) else scan (e, count + 1)
              end
          | _ => scan (i + 1, count)
    in
      if targetIdx < 0 then NONE else scan (lo, 0)
    end

  fun sliceVec (v : 'a vector, lo : int, hi : int) : 'a list =
    let
      fun go (i, acc) =
        if i < lo then acc else go (i - 1, Vector.sub (v, i) :: acc)
    in
      if hi <= lo then [] else go (hi - 1, [])
    end

  fun getSection (p : path, doc : MdAst.document) : (MdAst.block * MdAst.block list) option =
    let
      val bv = Vector.fromList (#blocks doc)
      val n = Vector.length bv
      fun walk (lo, hi, []) = NONE
        | walk (lo, hi, [Section s]) =
            Option.map (fn (h, e) => (Vector.sub (bv, h), sliceVec (bv, h + 1, e)))
              (findSectionRange (bv, lo, hi, s))
        | walk (lo, hi, [SectionIndex i]) =
            Option.map (fn (h, e) => (Vector.sub (bv, h), sliceVec (bv, h + 1, e)))
              (findSectionByIndex (bv, lo, hi, i))
        | walk (lo, hi, Section s :: rest) =
            (case findSectionRange (bv, lo, hi, s) of
               SOME (h, e) => walk (h + 1, e, rest)
             | NONE => NONE)
        | walk (lo, hi, SectionIndex i :: rest) =
            (case findSectionByIndex (bv, lo, hi, i) of
               SOME (h, e) => walk (h + 1, e, rest)
             | NONE => NONE)
        | walk _ = NONE
    in
      walk (0, n, p)
    end

  fun getBlock (p : path, doc : MdAst.document) : MdAst.block option =
    let
      val bv = Vector.fromList (#blocks doc)
      val n = Vector.length bv
      fun walk (lo, hi, []) = NONE
        | walk (lo, hi, [Block i]) =
            let val idx = lo + i in
              if i >= 0 andalso idx < hi then SOME (Vector.sub (bv, idx)) else NONE
            end
        | walk (lo, hi, [Section s]) =
            Option.map (fn (h, _) => Vector.sub (bv, h)) (findSectionRange (bv, lo, hi, s))
        | walk (lo, hi, [SectionIndex i]) =
            Option.map (fn (h, _) => Vector.sub (bv, h)) (findSectionByIndex (bv, lo, hi, i))
        | walk (lo, hi, Section s :: rest) =
            (case findSectionRange (bv, lo, hi, s) of
               SOME (h, e) => walk (h + 1, e, rest)
             | NONE => NONE)
        | walk (lo, hi, SectionIndex i :: rest) =
            (case findSectionByIndex (bv, lo, hi, i) of
               SOME (h, e) => walk (h + 1, e, rest)
             | NONE => NONE)
        | walk (lo, hi, Block i :: Item itIdx :: rest) =
            let val idx = lo + i in
              if i >= 0 andalso idx < hi then
                case Vector.sub (bv, idx) of
                  MdAst.List {items, ...} =>
                    if itIdx >= 0 andalso itIdx < List.length items then
                      let val ibs = #blocks (List.nth (items, itIdx)) in
                        case rest of
                          [] => (case ibs of b :: _ => SOME b | [] => NONE)
                        | [Block bi] => if bi >= 0 andalso bi < List.length ibs then SOME (List.nth (ibs, bi)) else NONE
                        | _ => NONE
                      end
                    else NONE
                | _ => NONE
              else NONE
            end
        | walk _ = NONE
    in
      walk (0, n, p)
    end

  fun exists (p : path, doc : MdAst.document) : bool =
    case p of
      [] => true
    | [Task i] => i >= 0 andalso i < List.length (MdAst.extractTasks doc)
    | _ => Option.isSome (getBlock (p, doc)) orelse Option.isSome (getSection (p, doc))
end
