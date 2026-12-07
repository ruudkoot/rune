(* Unicode character classes, CaseFolding equivalence classes, Unicode Blocks
   and XML 1.0 5e NameStartChar/NameChar predicates for lib/regex. *)
structure RegexClass =
struct
  fun once (build : unit -> 'a) : unit -> 'a =
    let val made = ref NONE
    in fn () => case !made of SOME v => v | NONE => let val v = build () in made := SOME v; v end end

  (* Deterministic O(n log n) merge sort *)
  fun sortBy (lt : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if lt (y, x) then y :: merge (x :: xs', ys')
            else x :: merge (xs', y :: ys')
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun ms [] = []
        | ms [x] = [x]
        | ms l =
            let val (a, b) = split (l, [], [])
            in merge (ms a, ms b) end
    in ms xs end

  (* ---- Unicode CaseFolding (C + S) ---- *)

  fun foldCodePoint (cp : int) : int =
    if cp < 0 then cp
    else if cp < 128 then
      if cp >= 65 andalso cp <= 90 then cp + 32 else cp
    else
      let
        val tbl = RegexUnicodeData.caseFoldTable ()
        fun bsearch (lo, hi) =
          if lo > hi then cp
          else
            let
              val mid = lo + (hi - lo) div 2
              val (k, v) = Vector.sub (tbl, mid)
            in
              if cp < k then bsearch (lo, mid - 1)
              else if cp > k then bsearch (mid + 1, hi)
              else v
            end
      in
        bsearch (0, Vector.length tbl - 1)
      end

  fun sameFolded (a : int, b : int) : bool =
    a = b orelse foldCodePoint a = foldCodePoint b

  (* Build sorted equivalence classes: (canonDst, sortedMemberList) *)
  val equivTable : unit -> (int * int list) vector = once (fn () =>
    let
      val cf = RegexUnicodeData.caseFoldTable ()
      val n = Vector.length cf
      fun collect (i, acc) =
        if i >= n then acc
        else
          let val (src, dst) = Vector.sub (cf, i)
          in collect (i + 1, (dst, src) :: acc) end
      val pairs = sortBy (fn ((d1, s1), (d2, s2)) => d1 < d2 orelse (d1 = d2 andalso s1 < s2)) (collect (0, []))
      fun group ([], acc) = List.rev acc
        | group ((dst, src) :: rest, acc) =
            let
              fun takeSame ([], ms) = ([], ms)
                | takeSame ((d, s) :: xs, ms) =
                    if d = dst then takeSame (xs, s :: ms)
                    else ((d, s) :: xs, ms)
              val (rem, ms) = takeSame (rest, [src])
              val all = sortBy (op <) (dst :: ms)
            in
              group (rem, (dst, all) :: acc)
            end
    in
      Vector.fromList (group (pairs, []))
    end)

  (* All code points belonging to any non-trivial equivalence class, sorted by member cp *)
  val allCaseMembers : unit -> (int * int) vector = once (fn () =>
    let
      val eqs = equivTable ()
      val n = Vector.length eqs
      fun collect (i, acc) =
        if i >= n then acc
        else
          let
            val (dst, ms) = Vector.sub (eqs, i)
            val acc' = List.foldl (fn (m, a) => (m, dst) :: a) acc ms
          in collect (i + 1, acc') end
      val sorted = sortBy (fn ((m1, _), (m2, _)) => m1 < m2) (collect (0, []))
    in
      Vector.fromList sorted
    end)

  fun lookupEquivByCanon (canon : int) : int list option =
    let
      val tbl = equivTable ()
      fun bsearch (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (k, ms) = Vector.sub (tbl, mid)
          in
            if canon < k then bsearch (lo, mid - 1)
            else if canon > k then bsearch (mid + 1, hi)
            else SOME ms
          end
    in
      bsearch (0, Vector.length tbl - 1)
    end

  fun equivClass (cp : int) : int list =
    case lookupEquivByCanon (foldCodePoint cp) of
      SOME ms => ms
    | NONE => [cp]

  fun hasCaseVariants (cp : int) : bool =
    Option.isSome (lookupEquivByCanon (foldCodePoint cp))

  (* ---- Normalized sorted disjoint inclusive ranges ---- *)

  fun normalizeRanges (rs : (int * int) list) : (int * int) list =
    let
      val sorted = sortBy (fn ((a1, b1), (a2, b2)) => a1 < a2 orelse (a1 = a2 andalso b1 < b2)) rs
      fun merge ([], acc) = List.rev acc
        | merge ((lo, hi) :: rest, []) = merge (rest, [(lo, hi)])
        | merge ((lo, hi) :: rest, (plo, phi) :: acc) =
            if lo <= phi + 1 then merge (rest, (plo, Int.max (phi, hi)) :: acc)
            else merge (rest, (lo, hi) :: (plo, phi) :: acc)
    in
      merge (sorted, [])
    end

  fun lowerBoundMembers (tbl : (int * int) vector, target : int) : int =
    let
      fun go (lo, hi) =
        if lo >= hi then lo
        else
          let
            val mid = lo + (hi - lo) div 2
            val (m, _) = Vector.sub (tbl, mid)
          in
            if m < target then go (mid + 1, hi) else go (lo, mid)
          end
    in
      go (0, Vector.length tbl)
    end

  fun expandCaseRanges (rs : (int * int) list) : (int * int) list =
    let
      val norm = normalizeRanges rs
      val members = allCaseMembers ()
      val n = Vector.length members
      fun addForRange ((lo, hi), acc) =
        let
          fun scan (i, a) =
            if i >= n then a
            else
              let val (m, canon) = Vector.sub (members, i)
              in
                if m > hi then a
                else
                  let
                    val a' =
                      case lookupEquivByCanon canon of
                        SOME ms => List.foldl (fn (c, x) => (c, c) :: x) a ms
                      | NONE => a
                  in scan (i + 1, a') end
              end
        in
          scan (lowerBoundMembers (members, lo), acc)
        end
      val extra = List.foldl addForRange norm norm
    in
      normalizeRanges extra
    end

  (* ---- Unicode Blocks & General Categories ---- *)

  fun normalizeBlockName (s : string) : string =
    let
      val n = size s
      fun go (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #" " orelse c = #"-" orelse c = #"_" then go (i + 1, acc)
            else go (i + 1, c :: acc)
          end
    in
      go (0, [])
    end

  fun lookupBlock (rawName : string) : (int * int) option =
    let
      val key = normalizeBlockName rawName
      val tbl = RegexUnicodeData.blocksTable ()
      fun bsearch (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (name, bLo, bHi) = Vector.sub (tbl, mid)
          in
            case String.compare (key, name) of
              LESS => bsearch (lo, mid - 1)
            | GREATER => bsearch (mid + 1, hi)
            | EQUAL => SOME (bLo, bHi)
          end
    in
      case bsearch (0, Vector.length tbl - 1) of
        SOME r => SOME r
      | NONE =>
          (* XSD 1.0 / Unicode 3.1 legacy block names retained for Appendix G *)
          (case key of
             "Greek" => SOME (0x0370, 0x03FF)
           | "CombiningMarksforSymbols" => SOME (0x20D0, 0x20FF)
           | "PrivateUse" => SOME (0xE000, 0xF8FF)
           | "CyrillicSupplementary" => SOME (0x0500, 0x052F)
           | _ => NONE)
    end

  (* ---- XML 1.0 5e NameStartChar (\i) and NameChar (\c) ---- *)

  fun isNameStartChar (cp : int) : bool =
    cp = 0x3A
    orelse (cp >= 0x41 andalso cp <= 0x5A)
    orelse cp = 0x5F
    orelse (cp >= 0x61 andalso cp <= 0x7A)
    orelse (cp >= 0xC0 andalso cp <= 0xD6)
    orelse (cp >= 0xD8 andalso cp <= 0xF6)
    orelse (cp >= 0xF8 andalso cp <= 0x2FF)
    orelse (cp >= 0x370 andalso cp <= 0x37D)
    orelse (cp >= 0x37F andalso cp <= 0x1FFF)
    orelse (cp >= 0x200C andalso cp <= 0x200D)
    orelse (cp >= 0x2070 andalso cp <= 0x218F)
    orelse (cp >= 0x2C00 andalso cp <= 0x2FEF)
    orelse (cp >= 0x3001 andalso cp <= 0xD7FF)
    orelse (cp >= 0xF900 andalso cp <= 0xFDCF)
    orelse (cp >= 0xFDF0 andalso cp <= 0xFFFD)
    orelse (cp >= 0x10000 andalso cp <= 0xEFFFF)

  fun isNameChar (cp : int) : bool =
    isNameStartChar cp
    orelse cp = 0x2D
    orelse cp = 0x2E
    orelse (cp >= 0x30 andalso cp <= 0x39)
    orelse cp = 0xB7
    orelse (cp >= 0x0300 andalso cp <= 0x036F)
    orelse (cp >= 0x203F andalso cp <= 0x2040)

  fun isWordChar (cp : int) : bool =
    if cp < 0 orelse cp > 0x10FFFF then false
    else
      let val m = CodePoint.major (CodePoint.category cp)
      in m <> CodePoint.Punctuation andalso m <> CodePoint.Separator andalso m <> CodePoint.Other end

  (* ---- Predicate ADT and O(1)-ASCII compiled class ---- *)

  datatype pred =
      Empty
    | AnyChar
    | DotNoNewline
    | Ranges of (int * int) vector
    | Category of CodePoint.category
    | Major of CodePoint.major
    | WordChar
    | NameStart
    | NameChar
    | Union of pred vector
    | Diff of pred * pred
    | Neg of pred

  fun lookupCategory (s : string) : pred option =
    case s of
      "L" => SOME (Major CodePoint.Letter)
    | "M" => SOME (Major CodePoint.Mark)
    | "N" => SOME (Major CodePoint.Number)
    | "P" => SOME (Major CodePoint.Punctuation)
    | "S" => SOME (Major CodePoint.Symbol)
    | "Z" => SOME (Major CodePoint.Separator)
    | "C" => SOME (Major CodePoint.Other)
    | _ =>
        (case CodePoint.fromAbbreviation s of
           SOME cat => SOME (Category cat)
         | NONE => NONE)

  fun rangesPred (rs : (int * int) list) : pred =
    case normalizeRanges rs of
      [] => Empty
    | norm => Ranges (Vector.fromList norm)

  val spacePred : pred =
    Ranges (Vector.fromList [(0x09, 0x0A), (0x0D, 0x0D), (0x20, 0x20)])

  val digitPred : pred = Category CodePoint.DecimalNumber

  fun unionPred (ps : pred list) : pred =
    let
      fun collect ([], rs, others) = (rs, List.rev others)
        | collect (Empty :: rest, rs, others) = collect (rest, rs, others)
        | collect (Ranges v :: rest, rs, others) =
            let val rs' = Vector.foldl (fn (r, a) => r :: a) rs v
            in collect (rest, rs', others) end
        | collect (Union v :: rest, rs, others) =
            collect (Vector.foldr (op ::) rest v, rs, others)
        | collect (p :: rest, rs, others) = collect (rest, rs, p :: others)
      val (rs, others) = collect (ps, [], [])
      val parts =
        case normalizeRanges rs of
          [] => others
        | norm => Ranges (Vector.fromList norm) :: others
    in
      case parts of
        [] => Empty
      | [p] => p
      | _ => Union (Vector.fromList parts)
    end

  fun inRanges (v : (int * int) vector, cp : int) : bool =
    let
      fun bsearch (lo, hi) =
        if lo > hi then false
        else
          let
            val mid = lo + (hi - lo) div 2
            val (a, b) = Vector.sub (v, mid)
          in
            if cp < a then bsearch (lo, mid - 1)
            else if cp > b then bsearch (mid + 1, hi)
            else true
          end
    in
      bsearch (0, Vector.length v - 1)
    end

  fun evalPred (p : pred, cp : int) : bool =
    case p of
      Empty => false
    | AnyChar => true
    | DotNoNewline => cp <> 0x0A andalso cp <> 0x0D
    | Ranges v => inRanges (v, cp)
    | Category cat => CodePoint.category cp = cat
    | Major m => CodePoint.major (CodePoint.category cp) = m
    | WordChar => isWordChar cp
    | NameStart => isNameStartChar cp
    | NameChar => isNameChar cp
    | Union v =>
        let
          val n = Vector.length v
          fun go i = i < n andalso (evalPred (Vector.sub (v, i), cp) orelse go (i + 1))
        in go 0 end
    | Diff (a, b) => evalPred (a, cp) andalso not (evalPred (b, cp))
    | Neg a => not (evalPred (a, cp))

  type t = {
    asciiLo : Word64.word,
    asciiHi : Word64.word,
    pred : pred
  }

  fun compile (p : pred) : t =
    let
      fun buildMask (base, i, acc) =
        if i >= 64 then acc
        else
          let
            val acc' =
              if evalPred (p, base + i) then
                Word64.orb (acc, Word64.<< (0w1, Word.fromInt i))
              else acc
          in buildMask (base, i + 1, acc') end
    in
      {asciiLo = buildMask (0, 0, 0w0),
       asciiHi = buildMask (64, 0, 0w0),
       pred = p}
    end

  fun matches (cls : t, cp : int) : bool =
    if cp < 0 then false
    else if cp < 64 then
      Word64.andb (#asciiLo cls, Word64.<< (0w1, Word.fromInt cp)) <> 0w0
    else if cp < 128 then
      Word64.andb (#asciiHi cls, Word64.<< (0w1, Word.fromInt (cp - 64))) <> 0w0
    else
      evalPred (#pred cls, cp)
end
