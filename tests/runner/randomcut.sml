(* A random program (RandomSml) made smaller for as long as it fails
   (docs/testing.md, Random programs): first the functions whose lines are
   not needed go, with those that only they call, then what every program
   declares and this one does not use, then the bindings and lines that are
   not needed, and then each term that may stand for what holds it, or be the
   simplest of its type. Every step asks whether what is left fails still,
   which is a compile: so the largest parts are asked first, and no more is
   asked than a number of times. *)
structure RandomCut =
struct
  open RandomSml

  fun uses (ps : part list, names) =
    List.foldl (fn (p, ns) => case p of V x => x :: ns | E (T (_, qs)) => uses (qs, ns) | K (_, qs) => uses (qs, ns) | _ => ns) names ps
  fun binds (ps : part list, names) =
    List.foldl (fn (p, ns) => case p of B x => x :: ns | E (T (_, qs)) => binds (qs, ns) | K (_, qs) => binds (qs, ns) | _ => ns) names ps
  fun length' ps = List.foldl (fn (p, n) => case p of S s => n + size s | V _ => n + 1 | B _ => n + 1 | E (T (_, qs)) => length' qs + n | K (_, qs) => length' qs + n) 0 ps
  fun has (x : string, xs) = List.exists (fn y => y = x) xs

  (* the program of the functions that are to show something, and of those
     that they call *)
  fun rooted ({head, made} : program, roots) : program =
    let
      fun go ([], _, done) = done
        | go (m :: rest : made list, wanted, done) =
            if has (#name m, roots) then go (rest, uses (#text m, uses (#shows m, wanted)), m :: done)
            else if has (#name m, wanted) then go (rest, uses (#text m, wanted), {name = #name m, text = #text m, shows = []} :: done)
            else go (rest, wanted, done)
    in {head = head, made = go (List.rev made, [], [])} end

  (* as few of xs as will do: half of them left out, then quarters, and so on *)
  fun fewest holds xs =
    let
      fun pass (n, xs) =
        let
          fun go (before', []) = List.rev before'
            | go (before', rest) =
                let val k = Int.min (n, List.length rest) val (now, later) = (List.take (rest, k), List.drop (rest, k))
                in if holds (List.revAppend (before', later)) then go (before', later) else go (List.revAppend (now, before'), later) end
          val xs = go ([], xs)
        in if n <= 1 then xs else pass ((n + 1) div 2, xs) end
    in case xs of [] => [] | [_] => if holds [] then [] else xs | _ => pass ((List.length xs + 1) div 2, xs) end

  (* the terms of a type in a term, but for those in another of them, that
     use no name that only the term around them binds *)
  fun inner (t, ps) =
    let
      val all = binds (ps, [])
      fun free qs = let val own = binds (qs, []) in not (List.exists (fn x => has (x, all) andalso not (has (x, own))) (uses (qs, []))) end
      fun go (p, found) =
        case p of
          E (d as T (u, qs)) => if u = t andalso free qs then d :: found else List.foldl go found qs
        | K (_, qs) => List.foldl go found qs
        | _ => found
    in List.rev (List.foldl go [] ps) end

  (* the names in a text, and those that a declaration of the head declares *)
  val words = String.tokens (fn c => not (Char.isAlphaNum c orelse c = #"_" orelse c = #"'"))
  fun declares text =
    let
      fun constructors (s :: c :: rest) = if s = "=" orelse s = "|" then c :: constructors rest else constructors (c :: rest)
        | constructors _ = []
    in
      case words text of
        "datatype" :: t :: _ => t :: constructors (String.tokens Char.isSpace text)
      | _ :: x :: _ => [x]
      | _ => []
    end

  fun keys ps = List.rev (List.foldl (fn (K (k, _), ks) => if List.exists (fn j => j = k) ks then ks else k :: ks | (_, ks) => ks) [] ps)
  fun only ks ps = List.filter (fn K (k, _) => List.exists (fn j => j = k) ks | _ => true) ps

  fun cut {fails : program -> bool, most : int, hint : string option} (p : program) : program * int =
    let
      val asked = ref 0
      fun holds p = !asked < most andalso (asked := !asked + 1; fails p)
      val names = List.map #name (#made p)
      val roots = case hint of SOME f => if has (f, names) andalso holds (rooted (p, [f])) then [f] else names | NONE => names
      val roots = fewest (fn rs => not (null rs) andalso holds (rooted (p, rs))) roots
      val {head, made} = rooted (p, roots)

      fun reduce (ps, holds) : part list =
        let
          val ps = only (fewest (fn ks => holds (only ks ps)) (keys ps)) ps
          fun go (_, []) = []
            | go (before', p :: later) =
                let
                  fun there q = holds (List.revAppend (before', q :: later))
                  val p = case p of
                            E t => E (term (t, there o E))
                          | K (k, qs) => K (k, reduce (qs, fn qs => there (K (k, qs))))
                          | _ => p
                in p :: go (p :: before', later) end
        in go ([], ps) end
      and term (t as T (u, ps), holds) : term =
        let val simplest as T (_, qs) = least u
        in
          if length' ps <= length' qs then t
          else if holds simplest then simplest
          else case List.find holds (inner (u, ps)) of
                 SOME d => term (d, holds)
               | NONE => T (u, reduce (ps, fn ps => holds (T (u, ps))))
        end
      (* the head without the declarations whose names nothing has that is left:
         which are one question, the last declaration being looked at first;
         and before that, where the lines of state are to go too, without
         those that are not missed *)
      fun trim (lines, head, made) : part list =
        let
          fun there head = holds {head = head, made = made}
          fun inside (_, []) = []
            | inside (before', p :: later) =
                let val p = case p of K (k, qs as _ :: _ :: _) => K (k, reduce (qs, fn qs => there (List.revAppend (before', K (k, qs) :: later)))) | _ => p
                in p :: inside (p :: before', later) end
          fun asked (few, all) = if length' few < length' all andalso there few then few else all
          val head = if lines then inside ([], head) else head
          fun used ([], _, left) = left
            | used (p :: rest, names, left) =
                let val text = String.concat (text ([p], []))
                in if List.exists (fn x => has (x, names)) (declares text) then used (rest, words text @ names, p :: left) else used (rest, names, left) end
          val head = asked (used (List.rev head, words (show {head = [], made = made}), []), head)
        (* and without what runs there *)
        in asked (List.filter (fn p => declares (String.concat (text ([p], []))) <> ["_"]) head, head) end
      (* the last function first: what it does not need of the others goes with it *)
      fun each (_, made, []) = made
        | each (head, made, f :: rest) =
            let
              fun with' g = List.map (fn m : made => if #name m = f then g m else m) made
              fun part (get, set, made) =
                case List.find (fn m : made => #name m = f) made of
                  SOME m => let fun set' ps = List.map (fn n : made => if #name n = f then set (n, ps) else n) made
                            in set' (reduce (get m, fn ps => holds {head = head, made = set' ps})) end
                | NONE => made
              val made = part (#shows, fn (m, ps) => {name = #name m, text = #text m, shows = ps}, made)
              val made = part (#text, fn (m, ps) => {name = #name m, text = ps, shows = #shows m}, made)
            in each (head, made, rest) end
      (* again as long as it gets smaller: what one term needed may be gone with another *)
      fun size' made = List.foldl (fn (m : made, n) => length' (#text m) + length' (#shows m) + n) 0 made
      fun rounds (head, made) =
        let
          val less = each (head, made, List.rev (List.map #name made))
          val head = trim (true, head, less)
        in if size' less < size' made andalso !asked < most then rounds (head, less) else (head, less) end
      val (head, made) = rounds (trim (false, head, made), made)
      (* what nothing calls any more *)
      val left = rooted ({head = head, made = made}, List.mapPartial (fn m : made => if null (#shows m) andalso #name m <> "many" then NONE else SOME (#name m)) made)
    in (if List.length (#made left) < List.length made andalso holds left then left else {head = head, made = made}, !asked) end
end
