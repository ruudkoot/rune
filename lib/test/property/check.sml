(* The runner and the shrinker (docs/plans/quickcheck.md, D3, D9 and D13).
   Case k of a run has the k-th word of the run's generator as its seed, and
   the size k * maxSize / (tests - 1). A failing case is shrunk: its nodes are
   set to the words the case read, and changed (elements of lists deleted,
   joined and swapped, generated functions made constants, words lowered)
   while the case still fails in the same class and gets simpler. *)

(* Implements: CHECK *)
structure Check :> CHECK =
struct
  structure S = PropertySource

  type config = {seed : Word64.word option, tests : int, maxSize : int, maxDiscards : int, maxShrinks : int,
                 exhaustiveBelow : int, smallScope : int}

  val default : config = {seed = NONE, tests = 100, maxSize = 100, maxDiscards = 1000, maxShrinks = 5000,
                          exhaustiveBelow = 65536, smallScope = 100}

  datatype result =
      Passed of {tests : int, discarded : int, exhaustive : bool, labels : (string * int) list,
                 short : (string * real * real) list}
    | Failed of {test : int, size : int, class : string, message : string, counterexample : string list,
                 calls : string list list, shrinks : int, replay : string}
    | GaveUp of {tests : int, discarded : int}

  fun hex (w : Word64.word) : string = StringCvt.padLeft #"0" 16 (Word64.fmt StringCvt.HEX w)

  fun token (seed : Word64.word, size : int) : string = hex seed ^ ":" ^ Int.toString size

  fun count (m : (string * int) list, l : string) : (string * int) list =
    case List.partition (fn (l', _) => l' = l) m of
      ([(_, n)], rest) => (l, n + 1) :: rest
    | _ => (l, 1) :: m

  fun classOf (r : Prop.result) : string option =
    case #verdict r of Prop.Fail {class, ...} => SOME class | _ => NONE

  (* The cases of the law that runs, counted, so that a runner can name the
     case the machine could not hold (RUNE_PROPERTY_CASES) and skip it when
     the law is run again (RUNE_PROPERTY_SKIP); see `laws`. *)
  val caseIndex = ref 0
  val tracing = ref false
  val skipping : int list ref = ref []
  val skipped = ref 0

  fun discarded (why : string) : Prop.result =
    {verdict = Prop.Discard, shown = [], labels = [], covers = []}

  (* the result of p on the source, the case's cleanups run; a case that went
     past the source's budget is discarded, whatever it did *)
  fun runCase (p : Prop.prop) (s : S.source) : Prop.result =
    let
      val () = caseIndex := !caseIndex + 1
      val k = !caseIndex
      val () = if !tracing then (TextIO.output (TextIO.stdOut, "CASE " ^ Int.toString k ^ "\n"); TextIO.flushOut TextIO.stdOut)
               else ()
    in
      if List.exists (fn j => j = k) (!skipping) then (skipped := !skipped + 1; discarded "skipped")
      else
        let val r = Prop.run p (s, S.root) handle S.TooBig => discarded "too big" | e => (S.cleanUp s; raise e)
        in S.cleanUp s; if S.tooBig s then discarded "too big" else r end
    end

  (* ---- the shrinker ---- *)

  (* smaller words for a node's word: 0, then ever closer to it, each also
     with its parity, which under zigzag keeps a number's sign *)
  fun smaller (w : Word64.word) : Word64.word list =
    let
      fun halves (k, acc) =
        if k > 63 then acc
        else halves (k + 1, Word64.- (w, Word64.>> (w, Word.fromInt k)) :: acc)
      val parity = Word64.andb (w, 0w1)
      fun same c = Word64.orb (Word64.andb (c, Word64.notb 0w1), parity)
      val cs = List.concat (List.map (fn c => [c, same c]) (0w0 :: List.rev (halves (1, []))))
      fun dedup ([], _, acc) = List.rev acc
        | dedup (c :: rest, seen, acc) =
            if List.exists (fn c' => c' = c) seen then dedup (rest, seen, acc)
            else dedup (rest, c :: seen, c :: acc)
    in
      List.filter (fn c => c < w) (dedup (cs, [], []))
    end

  (* a real is simpler when it is finite before infinite before NaN, whole
     before not, and smaller in magnitude, positive before negative *)
  fun realKey (x : real) : int * real * int =
    if Real.isNan x then (3, 0.0, 0)
    else if not (Real.isFinite x) then (2, 0.0, if x > 0.0 then 0 else 1)
    else (if Real.== (x, Real.realTrunc x) then 0 else 1, Real.abs x, if Real.signBit x then 1 else 0)
  fun realKeyCompare ((a, b, c) : int * real * int, (a', b', c') : int * real * int) : order =
    case Int.compare (a, a') of
      EQUAL =>
        (case Real.compare (b, b') of
           EQUAL => Int.compare (c, c')
         | ord => ord)
    | ord => ord
  fun realLess (k1, k2) : bool = realKeyCompare (k1, k2) = LESS
  fun simplerReals (w : Word64.word) : Word64.word list =
    let
      val x = S.realOf w
      val kx = realKey x
      val cs = [0.0, 1.0, ~1.0, 0.5] @ (if Real.isFinite x then [Real.realTrunc x, Real.realRound x, x / 2.0, ~x] else [])
      val ws = List.map S.bitsOf (List.filter (fn c => realLess (realKey c, kx)) cs)
      fun dedup ([], _, acc) = List.rev acc
        | dedup (c :: rest, seen, acc) =
            if List.exists (fn c' => c' = c) seen then dedup (rest, seen, acc)
            else dedup (rest, c :: seen, c :: acc)
    in
      dedup (ws, [], [])
    end

  fun candidates (n : S.node) : Word64.word list =
    case #kind n of
      S.MarkNode => if #word n = 0w0 then [] else [0w0]
    | S.BoolNode => if #word n = 0w0 then [] else [0w0]
    | S.RealNode => simplerReals (#word n)
    | _ => smaller (#word n)

  fun setWord (set : S.node list, a : Word64.word, w : Word64.word) : S.node list =
    List.map (fn n => if #address n = a then S.withWord (n, w) else n) set

  fun kindRank (k : S.kind) : int =
    case k of
      S.BoolNode => 0
    | S.MarkNode => 1
    | S.ChoiceNode => 2
    | S.LengthNode => 3
    | S.CharNode => 4
    | S.IntNode => 5
    | S.WordNode => 6
    | S.RealNode => 7

  fun nodeCompare (n : S.node, n' : S.node) : order =
    case Int.compare (kindRank (#kind n), kindRank (#kind n')) of
      EQUAL =>
        (case #kind n of
           S.RealNode => realKeyCompare (realKey (S.realOf (#word n)), realKey (S.realOf (#word n')))
         | _ => Word64.compare (#word n, #word n'))
    | ord => ord

  (* a case is simpler than another when it reads fewer nodes, or as many and
     its nodes are smaller where they first differ: a strict well-founded order
     on finite node sequences, so that shrinking always ends, agrees with
     `simplerReals` for real nodes, and never counts a step that only draws a
     node anew *)
  fun simpler (s : S.source, s' : S.source) : bool =
    let
      val (ns, ns') = (S.nodes s, S.nodes s')
      fun lex (n :: rest, n' :: rest') =
            (case nodeCompare (n, n') of
               LESS => true
             | GREATER => false
             | EQUAL => lex (rest, rest'))
        | lex _ = false
      val (len, len') = (List.length ns, List.length ns')
    in
      len < len' orelse (len = len' andalso lex (ns, ns'))
    end

  (* the set with the elements below base renumbered: element j to f j, or
     gone where f j is NONE *)
  fun renumbered (set : S.node list, base : Word64.word list, f : int -> int option) : S.node list =
    let
      val baseLen = List.length base
      fun move (n : S.node) : S.node option =
        if List.length (#path n) > baseLen andalso S.isPrefix (base, #path n) then
          let val rest = List.drop (#path n, baseLen)
          in
            (case f (Word64.toInt (hd rest)) of
               NONE => NONE
             | SOME j =>
                 let val path = base @ [Word64.fromInt j] @ tl rest
                 in SOME (S.withPath (n, path, S.addressOf path)) end)
            handle Overflow => SOME n
          end
        else SOME n
    in
      List.mapPartial move set
    end

  (* the same for a sequence's parts and marks *)
  fun renumber (set : S.node list, q : S.sequence, f : int -> int option) : S.node list =
    let val set = renumbered (set, #parts q, f)
    in case #marks q of SOME m => renumbered (set, m, f) | NONE => set end

  fun lengthOf (set : S.node list, q : S.sequence) : Word64.word option =
    Option.map #word (List.find (fn n => #address n = #length q) set)

  (* the set with element i of the sequence deleted and the elements after it
     moved down, its length one less *)
  fun deleted (set : S.node list, q : S.sequence, i : int) : S.node list =
    List.map (fn n => if #address n = #length q andalso #word n > 0w0 then S.withWord (n, Word64.- (#word n, 0w1)) else n)
             (renumber (set, q, fn j => if j = i then NONE else if j < i then SOME j else SOME (j - 1)))

  (* the set with elements i and i + 1 of the sequence swapped *)
  fun swapped (set : S.node list, q : S.sequence, i : int) : S.node list =
    renumber (set, q, fn j => if j = i then SOME (i + 1) else if j = i + 1 then SOME i else SOME j)

  (* the elements of a sequence: one more than the last index of a node below
     its parts or marks *)
  fun elementsOf (set : S.node list, q : S.sequence) : int =
    let
      fun last base =
        let val baseLen = List.length base
        in
          List.foldl (fn (n : S.node, m) =>
                        if List.length (#path n) > baseLen andalso S.isPrefix (base, #path n) then
                          (Int.max (m, Word64.toInt (List.nth (#path n, baseLen)) + 1) handle Overflow => m)
                        else m)
                     0 set
        end
    in
      Int.max (last (#parts q), case #marks q of SOME m => last m | NONE => 0)
    end

  (* element i of the sequence o, when the element is a list (Gen.list): its
     length is its node's word, and its elements can be moved *)
  fun elementList (qs : S.sequence list, outer : S.sequence, i : int) : S.sequence option =
    let val at = #parts outer @ [Word64.fromInt i]
    in List.find (fn q => #parts q = at @ [0w2] andalso #marks q = SOME (at @ [0w1])) qs end

  (* the set with the list that is element j of outer appended to the one
     that is element i, and element j deleted: the move that the shrinking
     challenge's problems of lists of lists need *)
  fun joined (set : S.node list, qs : S.sequence list, outer : S.sequence, i : int, j : int) : S.node list option =
    case (elementList (qs, outer, i), elementList (qs, outer, j)) of
      (SOME q, SOME r) =>
        (case (lengthOf (set, q), lengthOf (set, r)) of
           (SOME m, SOME n) =>
             if m > 0w1000000 orelse n > 0w1000000 then NONE
             else
               let
                 fun into (from : Word64.word list, to : Word64.word list) set =
                   List.map (fn (nd : S.node) =>
                               if List.length (#path nd) > List.length from andalso S.isPrefix (from, #path nd) then
                                 let
                                   val rest = List.drop (#path nd, List.length from)
                                   val path = to @ [Word64.+ (m, hd rest)] @ tl rest
                                 in
                                   S.withPath (nd, path, S.addressOf path)
                                 end
                               else nd)
                            set
                 val set = into (#parts r, #parts q) set
                 val set = case (#marks r, #marks q) of (SOME a, SOME b) => into (a, b) set | _ => set
                 val set = setWord (set, #length q, Word64.+ (m, n))
               in
                 SOME (deleted (set, outer, j))
               end
         | _ => NONE)
    | _ => NONE

  (* The shrinker works in sweeps. A pass is a list of sites (an element of
     a list, a node, a pair of nodes, ...), each with the changes it may
     make, tried in order; a change that is taken is tried again at the same
     site, and a site with none moves the sweep on. The passes are swept in
     turn until none changes anything, or the runs are spent. *)
  fun shrink (p : Prop.prop, seed : Word64.word, size : int, class : string, maxRuns : int)
             (s0 : S.source, r0 : Prop.result) : S.source * Prop.result * int =
    let
      val runs = ref 0
      val tooBig = ref 0
      fun upTo n = List.tabulate (Int.max (n, 0), fn i => i)
      fun distinctBy key xs =
        List.rev (List.foldl (fn (x, acc) => if List.exists (fn y => key y = key x) acc then acc else x :: acc) [] xs)

      (* the case of the change, if it fails as s does and is simpler; a
         function made a constant need only be as simple, as the words it
         has read may already be 0, and the zeroed paths only grow *)
      fun attempt (s : S.source) (set : S.node list, zeros : Word64.word list list) : (S.source * Prop.result) option =
        if !runs >= maxRuns then NONE
        (* a case the machine could not hold ends the shrinking there, with
           the simplest case so far *)
        else if List.exists (fn j => j = !caseIndex + 1) (!skipping) then
          (caseIndex := !caseIndex + 1; skipped := !skipped + 1; runs := maxRuns; NONE)
        else
          let
            val () = runs := !runs + 1
            val s' = S.new (seed, size, set, zeros)
            val r = runCase p s'
            (* ten candidates too big to judge end the shrinking: near the
               edge of what the machine holds, each costs a million reads *)
            val () = if S.tooBig s' then (tooBig := !tooBig + 1; if !tooBig >= 10 then runs := maxRuns else ()) else ()
          in
            if classOf r = SOME class andalso (simpler (s', s) orelse (List.length zeros > List.length (#zeros s)
                                                                        andalso not (simpler (s, s'))))
            then SOME (s', r) else NONE
          end

      (* the changes of a site, as sets and zeroed paths *)
      type change = S.node list * Word64.word list list
      (* each pass: the sites of a case, and a site's changes *)
      fun deletions (s : S.source) : (unit -> change list) list =
        let val set = S.nodes s
        in List.concat (List.map (fn q => List.map (fn i => fn () => [(deleted (set, q, i), #zeros s)])
                                                   (upTo (elementsOf (set, q))))
                                 (S.sequences s))
        end
      (* a generated function made a constant: all of it zeroed, which makes
         it pure, or its results and raises alone, which keeps its kind *)
      fun constants (s : S.source) : (unit -> change list) list =
        let
          val set = S.nodes s
          val zeros = #zeros s
          fun zeroed paths = (List.filter (fn n => not (List.exists (fn z => S.isPrefix (z, #path n)) paths)) set,
                              paths @ zeros)
          fun covered path = List.exists (fn z => S.isPrefix (z, path)) zeros
        in
          List.map (fn (f : S.position) => fn () =>
                      List.map zeroed (List.filter (fn ps => not (List.all covered ps))
                                                   [[#path f], [#path f @ [0w1], #path f @ [0w2]]]))
                   (distinctBy #address (List.map #1 (S.calls s)))
        end
      fun joins (s : S.source) : (unit -> change list) list =
        let
          val set = S.nodes s
          val qs = S.sequences s
        in
          if List.length qs <= 1 then []
          else
            List.concat (List.map (fn outer =>
              let
                val n = elementsOf (set, outer)
                val innerIdx = List.filter (fn i => isSome (elementList (qs, outer, i))) (upTo n)
              in
                if List.length innerIdx < 2 then []
                else
                  List.concat (List.map (fn i =>
                    List.map (fn j => fn () => case joined (set, qs, outer, i, j) of SOME set => [(set, #zeros s)] | NONE => [])
                             (List.filter (fn j => j <> i) innerIdx))
                    innerIdx)
              end) qs)
        end
      fun lowerings (s : S.source) : (unit -> change list) list =
        let val set = S.nodes s
        in List.map (fn n => fn () => List.map (fn c => (setWord (set, #address n, c), #zeros s)) (candidates n)) set end
      fun together (s : S.source) : (unit -> change list) list =
        let
          val set = S.nodes s
          val groups =
            List.filter (fn g => List.length g > 1)
              (List.map (fn n => List.filter (fn m => #kind m = #kind n andalso #word m = #word n) set)
                        (distinctBy (fn n : S.node => (#kind n, #word n)) (List.filter (fn n => #word n <> 0w0) set)))
        in
          List.map (fn g => fn () =>
                      List.map (fn c => (List.foldl (fn (n, set) => setWord (set, #address n, c)) set g, #zeros s))
                               (candidates (hd g)))
                   groups
        end
      fun redistribute (s : S.source) : (unit -> change list) list =
        let
          val set = S.nodes s
          val ints = List.filter (fn n => #kind n = S.IntNode andalso #word n > 0w1) set
          val pairCap = Int.max (maxRuns, 0)
          fun pairs xs =
            let
              fun outer ([], _, acc) = List.rev acc
                | outer (_, 0, acc) = List.rev acc
                | outer (n :: rest, rem, acc) =
                    let
                      fun inner ([], r, a) = outer (rest, r, a)
                        | inner (_, 0, a) = List.rev a
                        | inner (m :: ms, r, a) = inner (ms, r - 1, (n, m) :: a)
                    in
                      inner (rest, rem, acc)
                    end
            in
              outer (xs, pairCap, [])
            end
          val maxWord64 = Word64.notb 0w0
        in
          List.map (fn (n : S.node, m : S.node) => fn () =>
                      List.map (fn d => (setWord (setWord (set, #address n, Word64.- (#word n, d)), #address m, Word64.+ (#word m, d)),
                                         #zeros s))
                               (List.filter (fn d => d > 0w0 andalso d <= #word n andalso Word64.- (maxWord64, #word m) >= d)
                                            [Word64.andb (#word n, Word64.notb 0w1),
                                             Word64.andb (Word64.>> (#word n, 0w1), Word64.notb 0w1), 0w2]))
                   (pairs ints)
        end
      fun swaps (s : S.source) : (unit -> change list) list =
        let
          val set = S.nodes s
          fun sameSubtree (base : Word64.word list, i : int, j : int) : bool =
            let
              val wi = Word64.fromInt i
              val wj = Word64.fromInt j
              val baseLen = List.length base
              fun collect idx =
                List.mapPartial (fn (n : S.node) =>
                  if List.length (#path n) > baseLen andalso S.isPrefix (base, #path n) then
                    case List.drop (#path n, baseLen) of
                      k :: rest => if k = idx then SOME (rest, #kind n, #word n) else NONE
                    | [] => NONE
                  else NONE) set
            in
              collect wi = collect wj
            end
          fun sameElem (q : S.sequence, i : int) : bool =
            sameSubtree (#parts q, i, i + 1)
            andalso (case #marks q of NONE => true | SOME m => sameSubtree (m, i, i + 1))
        in
          List.concat (List.map (fn q =>
            List.mapPartial (fn i =>
              if sameElem (q, i) then NONE
              else SOME (fn () => [(swapped (set, q, i), #zeros s)]))
              (upTo (elementsOf (set, q) - 1)))
            (S.sequences s))
        end

      (* a sweep of a pass from site i: caches `pass s` across non-shrinking
         sites and recomputes only when `s` actually shrinks *)
      fun sweep pass (st0, changed0) =
        let
          fun restart (st as (s, _), i, ch) =
            let val sites = List.drop (pass s, i) handle Subscript => []
            in walk (st, i, sites, ch) end
          and walk (st, _, [], ch) = (st, ch)
            | walk (st as (s, _), i, site :: rest, ch) =
                let
                  fun try [] = NONE
                    | try (c :: cs) = case attempt s c of SOME st' => SOME st' | NONE => try cs
                in
                  case try (site ()) of
                    SOME st' => restart (st', i, true)
                  | NONE => if !runs >= maxRuns then (st, ch) else walk (st, i + 1, rest, ch)
                end
        in
          restart (st0, 0, changed0)
        end
      val passes = [deletions, constants, joins, lowerings, together, redistribute, swaps]
      fun round st =
        let
          val (st, changed) = List.foldl (fn (pass, (st, changed)) =>
                                            let val (st, c) = sweep pass (st, false) in (st, changed orelse c) end)
                                         (st, false) passes
        in
          if changed andalso !runs < maxRuns then round st else st
        end
      val (s, r) = round (s0, r0)
    in
      (s, r, !runs)
    end

  (* the calls of each generated function of a case, in the order made *)
  fun callsOf (s : S.source) : string list list =
    let
      val cs = S.calls s
      val fs = List.rev (List.foldl (fn ((f : S.position, _), fs) =>
                                       if List.exists (fn f' => f' = #address f) fs then fs else #address f :: fs)
                                    [] cs)
      (* each call once: the sides of a law and its condition call copies of
         the function, which log the same calls *)
      fun once xs =
        List.rev (List.foldl (fn (x, acc) => if List.exists (fn y => y = x) acc then acc else x :: acc) [] xs)
    in
      List.map (fn f => once (List.map #2 (List.filter (fn (f' : S.position, _) => #address f' = f) cs))) fs
    end

  (* ---- exhaustive mode and the small scope ---- *)

  (* The case after s, when every node reads 0 unless it is set: the last
     node s read that has a word left below its bound (and below cap, where
     there is one) is raised by one, the nodes read before it are kept and
     those after it forgotten. So the cases come in the order of their
     words, simplest first, and each shape of the tree is met once. *)
  fun nextCase (s : S.source, cap : Word64.word option) : S.node list option =
    let
      fun top (n : S.node) =
        case cap of
          NONE => #bound n
        | SOME c => if #bound n = 0w0 then c else Word64.min (#bound n, c)
      fun bump [] = NONE
        | bump ((n : S.node) :: earlier) =
            let val t = top n
            in
              if t > 0w0 andalso #word n < Word64.- (t, 0w1) then
                SOME (List.rev (S.withWord (n, Word64.+ (#word n, 0w1)) :: earlier))
              else bump earlier
            end
    in
      bump (List.rev (S.nodes s))
    end

  fun finite (s : S.source) : bool = List.all (fn n => #bound n <> 0w0) (S.nodes s)

  (* the product of the bounds of the nodes s read, if it is at most limit *)
  fun product (s : S.source, limit : int) : int option =
    List.foldl (fn (n : S.node, SOME k) =>
                  if #bound n = 0w0 orelse #bound n > Word64.fromInt limit then NONE
                  else let val b = Word64.toInt (#bound n) in if k > limit div b then NONE else SOME (k * b) end
                | (_, NONE) => NONE)
               (SOME 1) (S.nodes s)

  fun exhaustiveToken (s : S.source, size : int) : string =
    "X" ^ String.concatWith "." (List.map (fn n => Word64.fmt StringCvt.HEX (#word n)) (S.nodes s)) ^ ":" ^ Int.toString size

  (* ---- runs ---- *)

  fun addCover (m : (string * real * int) list, (l : string, pct : real, b : bool)) : (string * real * int) list =
    let
      fun go ([], acc) = List.rev ((l, pct, if b then 1 else 0) :: acc)
        | go ((entry as (l', pct0, hits)) :: rest, acc) =
            if l' = l then
              let
                val pct' =
                  if Real.isNan pct0 orelse Real.isNan pct then 0.0 / 0.0
                  else Real.max (pct0, pct)
              in
                List.revAppend (acc, (l', pct', if b then hits + 1 else hits) :: rest)
              end
            else go (rest, entry :: acc)
    in
      go (m, [])
    end

  fun addCovers (m : (string * real * int) list, cs : (string * real * bool) list) : (string * real * int) list =
    List.foldl (fn (c, acc) => addCover (acc, c)) m cs

  (* the result of a run that passed: coverage that fell short of what was
     asked for is reported *)
  fun passedAfter (passed : int, discarded : int, exhaustive : bool, labels : (string * int) list,
                   covers : (string * real * int) list) : result =
    let
      val short =
        List.mapPartial (fn (l, pct, hits) =>
                           let val had = 100.0 * real hits / real (Int.max (passed, 1))
                           in if Real.isNan pct orelse had < pct then SOME (l, pct, had) else NONE end)
                        covers
    in
      Passed {tests = passed, discarded = discarded, exhaustive = exhaustive, labels = labels, short = short}
    end

  (* What running the cases in order found: a failure, every case passing,
     or a stop before the last. *)
  datatype enumerated =
      Found of result
    | Complete of int * int * (string * int) list * (string * real * int) list
    | Stopped

  (* The cases of p in order, at most limit of them. Exhaustive: every node
     must have a finite bound, and the bounds of a case must multiply to at
     most limit, or the run stops. With a cap: every node's words are below
     it too. *)
  fun cases (p : Prop.prop, size : int, cap : Word64.word option, limit : int, exhaustive : bool) : enumerated =
    let
      fun loop (set, k, passed, discarded, labels, covers) =
        if k >= limit then Stopped
        else
          let
            val s = S.new (0w0, size, set, [[]])
            val r = runCase p s
          in
            if exhaustive andalso (not (finite s) orelse not (isSome (product (s, limit)))) then Stopped
            else
              case #verdict r of
                Prop.Fail {class, message} =>
                  Found (Failed {test = k, size = size, class = class, message = message, counterexample = #shown r,
                                 calls = callsOf s, shrinks = 0, replay = exhaustiveToken (s, size)})
              | v =>
                  let
                    val (passed, discarded, labels, covers) =
                      case v of
                        Prop.Pass => (passed + 1, discarded, List.foldl (fn (l, m) => count (m, l)) labels (#labels r),
                                      addCovers (covers, #covers r))
                      | _ => (passed, discarded + 1, labels, covers)
                  in
                    case nextCase (s, cap) of
                      SOME set => loop (set, k + 1, passed, discarded, labels, covers)
                    | NONE => Complete (passed, discarded, labels, covers)
                  end
          end
    in
      loop ([], 0, 0, 0, [], [])
    end

  fun check ({seed, tests, maxSize, maxDiscards, maxShrinks, exhaustiveBelow, smallScope} : config) (name : string)
            (p : Prop.prop) : result =
    let
      val seed = case seed of SOME s => s | NONE => Random.hashString name
      val maxSz = Int.max (maxSize, 0)
      fun sizeOf k =
        if tests <= 1 then maxSz
        else
          Int.fromLarge
            (LargeInt.div (LargeInt.* (LargeInt.fromInt (Int.min (k, tests - 1)), LargeInt.fromInt maxSz),
                           LargeInt.fromInt (tests - 1)))
      fun loop (g, passed, discarded, labels, covers) =
        if passed >= tests then passedAfter (passed, discarded, false, labels, covers)
        else if discarded > maxDiscards then GaveUp {tests = passed, discarded = discarded}
        else
          let
            val (caseSeed, g) = Random.word64 g
            (* discarded cases grow the size too, a tenth as fast, as
               QuickCheck's do: a condition that small values never meet
               must not keep the run at size 0 *)
            val size = sizeOf (passed + discarded div 10)
            val s = S.new (caseSeed, size, [], [])
            val r = runCase p s
          in
            case #verdict r of
              Prop.Pass => loop (g, passed + 1, discarded, List.foldl (fn (l, m) => count (m, l)) labels (#labels r),
                                 addCovers (covers, #covers r))
            | Prop.Discard => loop (g, passed, discarded + 1, labels, covers)
            | Prop.Fail {class, ...} =>
                let
                  val (s', r', runs) = shrink (p, caseSeed, size, class, maxShrinks) (s, r)
                  val message = case #verdict r' of Prop.Fail {message, ...} => message | _ => ""
                in
                  Failed {test = passed + discarded, size = size, class = class, message = message,
                          counterexample = #shown r', calls = callsOf s', shrinks = runs,
                          replay = token (caseSeed, size)}
                end
          end
      fun random () = loop (Random.fromSeed seed, 0, 0, [], [])
    in
      case if exhaustiveBelow > 0 then cases (p, maxSz, NONE, exhaustiveBelow, true) else Stopped of
        Found r => r
      | Complete (passed, discarded, labels, covers) =>
          if passed = 0 andalso discarded > 0 then GaveUp {tests = 0, discarded = discarded}
          else passedAfter (passed, discarded, true, labels, covers)
      | Stopped =>
          (* the small scope: the cases whose words are all below 3, the
             simplest first, before the random ones *)
          case if smallScope > 0 then cases (p, maxSz, SOME 0w3, smallScope, false) else Stopped of
            Found r => r
          | _ => random ()
    end

  (* the case of an exhaustive token: its words set in the order they are
     read, one run for each *)
  fun exhaustiveCase (p : Prop.prop) (words : Word64.word list, size : int) : Prop.result option =
    let
      fun go (set, len, ws) =
        let
          val s = S.new (0w0, size, set, [[]])
          val r = runCase p s
        in
          case ws of
            [] => SOME r
          | w :: rest =>
              (case List.drop (S.nodes s, len) of
                 n :: _ => go (S.withWord (n, w) :: set, len + 1, rest)
               | [] => NONE)
              handle Subscript => NONE
        end
    in
      go ([], 0, words)
    end

  fun parseHexWord64 (s : string) : Word64.word option =
    if String.size s = 0 orelse not (CharVector.all Char.isHexDigit s) then NONE
    else
      (case Word64.scan StringCvt.HEX Substring.getc (Substring.full s) of
         SOME (w, rest) => if Substring.isEmpty rest then SOME w else NONE
       | NONE => NONE)
      handle Overflow => NONE

  fun parseNonNegInt (s : string) : int option =
    if String.size s = 0 orelse not (CharVector.all Char.isDigit s) then NONE
    else
      (case Int.scan StringCvt.DEC Substring.getc (Substring.full s) of
         SOME (n, rest) => if Substring.isEmpty rest andalso n >= 0 then SOME n else NONE
       | NONE => NONE)
      handle Overflow => NONE

  fun replay (t : string) (p : Prop.prop) : Prop.result option =
    case String.fields (fn c => c = #":") t of
      [s, n] =>
        if String.isPrefix "X" s then
          let
            val body = String.extract (s, 1, NONE)
            val ws =
              if body = "" then []
              else List.map parseHexWord64 (String.fields (fn c => c = #".") body)
          in
            case (List.all isSome ws, parseNonNegInt n) of
              (true, SOME size) => exhaustiveCase p (List.map valOf ws, size)
            | _ => NONE
          end
        else
          (case (parseHexWord64 s, parseNonNegInt n) of
             (SOME seed, SOME size) =>
               let
                 val src = S.new (seed, size, [], [])
                 val r = runCase p src
               in
                 case classOf r of
                   SOME class => SOME (#2 (shrink (p, seed, size, class, #maxShrinks default) (src, r)))
                 | NONE => SOME r
               end
           | _ => NONE)
    | _ => NONE

  fun passed (Passed {short, ...}) = List.null short
    | passed _ = false

  fun pct (x : real) : string = Real.fmt (StringCvt.FIX (SOME 1)) x ^ "%"

  fun report (name : string) (r : result) : string =
    case r of
      Passed {tests, discarded, exhaustive, labels, short} =>
        (if List.null short then "PASS " else "FAIL ") ^ name ^ ": " ^ Int.toString tests ^ " cases"
        ^ (if exhaustive then ", every one" else "")
        ^ (if discarded > 0 then ", " ^ Int.toString discarded ^ " discarded" else "") ^ "\n"
        ^ String.concat (List.map (fn (l, n) => "  " ^ pct (100.0 * real n / real (Int.max (tests, 1))) ^ " " ^ l ^ "\n")
                                  (List.rev labels))
        ^ String.concat (List.map (fn (l, want, had) => "  coverage of " ^ l ^ ": " ^ pct had ^ ", asked " ^ pct want ^ "\n")
                                  short)
    | Failed {test, size, class, message, counterexample, calls, shrinks, replay} =>
        "FAIL " ^ name ^ ": " ^ class ^ " at case " ^ Int.toString (test + 1) ^ " (size " ^ Int.toString size ^ ")"
        ^ (if message = "" then "" else ": " ^ message) ^ "\n"
        ^ String.concat (List.map (fn x => "  " ^ x ^ "\n") counterexample)
        ^ String.concat (List.map (fn cs => "  fn " ^ String.concatWith " | " cs ^ "\n") calls)
        ^ "  shrunk in " ^ Int.toString shrinks ^ " runs; replay " ^ replay ^ "\n"
    | GaveUp {tests, discarded} =>
        "FAIL " ^ name ^ ": gave up after " ^ Int.toString tests ^ " cases and " ^ Int.toString discarded
        ^ " discarded\n"

  fun main (ps : (string * Prop.prop) list) : unit =
    let
      val results = List.map (fn (name, p) => let val r = check default name p in print (report name r); r end) ps
    in
      if List.all passed results then () else OS.Process.exit OS.Process.failure
    end

  (* ---- the programs of runedoc --laws (docs/plans/quickcheck.md, M8 and D9) ---- *)

  fun say (s : string) : unit = (TextIO.output (TextIO.stdOut, s); TextIO.flushOut TextIO.stdOut)

  fun safeIntFromString (s : string) : int option =
    Int.fromString s handle Overflow => NONE

  (* the deep mode (P11): 10000 cases for each seed from 1 to 1000, or to
     RUNE_PROPERTY_SEEDS, until one fails *)
  fun deep (name : string) (p : Prop.prop) : result =
    let
      val seeds = case Option.mapPartial safeIntFromString (OS.Process.getEnv "RUNE_PROPERTY_SEEDS") of
                    SOME n => Int.max (n, 1)
                  | NONE => 1000
      fun go k =
        let
          val r = check {seed = SOME (Word64.fromInt k), tests = 10000, maxSize = 100, maxDiscards = 100000,
                         maxShrinks = 5000, exhaustiveBelow = #exhaustiveBelow default, smallScope = #smallScope default}
                        name p
        in
          case r of
            Passed {exhaustive = true, ...} => r
          | Passed _ => if k >= seeds then r else go (k + 1)
          | _ => r
        end
    in
      go 1
    end

  fun laws (ls : (string * (unit -> Prop.prop)) list) : unit =
    let
      val deepMode = isSome (OS.Process.getEnv "RUNE_PROPERTY_DEEP")
      (* the laws after one, where a run that was stopped goes on *)
      fun after (l, []) = []
        | after (l, (n, p) :: rest) = if n = l then rest else after (l, rest)
      val chosen = case (OS.Process.getEnv "RUNE_PROPERTY_ONLY", OS.Process.getEnv "RUNE_PROPERTY_AFTER") of
                     (SOME l, _) => List.filter (fn (n, _) => n = l) ls
                   | (NONE, SOME l) => if l = "" then ls else after (l, ls)
                   | (NONE, NONE) => ls
      (* the laws at one structure: those whose label ends in @Structure *)
      val chosen = case OS.Process.getEnv "RUNE_PROPERTY_AT" of
                     SOME st => List.filter (fn (n, _) => String.isSuffix ("@" ^ st) n) chosen
                   | NONE => chosen
      (* RUNE_PROPERTY_SKIP: `label:k` for each case k of a law to skip *)
      val skips =
        case OS.Process.getEnv "RUNE_PROPERTY_SKIP" of
          NONE => []
        | SOME t =>
            List.mapPartial (fn w => case String.fields (fn c => c = #":") w of
                                       [l, k] => Option.map (fn k => (l, k)) (safeIntFromString k)
                                     | _ => NONE)
                            (String.tokens Char.isSpace t)
      val () = tracing := isSome (OS.Process.getEnv "RUNE_PROPERTY_CASES")
      fun one (name, make) =
        (caseIndex := 0;
         skipped := 0;
         skipping := List.map #2 (List.filter (fn (l, _) => l = name) skips);
         say ("LAW " ^ name ^ "\n");
         let
           val p = make ()
         in
           case OS.Process.getEnv "RUNE_PROPERTY_REPLAY" of
             SOME t =>
               (case replay t p of
                  SOME r =>
                    (say ((case #verdict r of
                             Prop.Pass => "PASS "
                           | Prop.Discard => "DISCARDED "
                           | Prop.Fail {class, ...} => "FAIL " ^ class ^ ": ")
                          ^ name ^ " at " ^ t ^ "\n" ^ String.concat (List.map (fn x => "  " ^ x ^ "\n") (#shown r)));
                     not (isSome (classOf r)))
                | NONE => (say ("FAIL " ^ name ^ ": " ^ t ^ " is no replay token\n"); false))
           | NONE =>
               let
                 val r = if deepMode then deep name p else check default name p
                 val note = if !skipped = 0 then ""
                            else "  " ^ Int.toString (!skipped) ^ " cases skipped: the machine could not hold them\n"
               in say (report name r ^ note); passed r end
         end
         handle e => (say ("FAIL " ^ name ^ ": " ^ exnName e ^ " while the law was made\n"); false))
      val results = List.map one chosen
      val failures = List.length (List.filter not results)
    in
      say ("laws: " ^ Int.toString (List.length results - failures) ^ " pass, " ^ Int.toString failures ^ " fail\n");
      if failures = 0 then () else OS.Process.exit OS.Process.failure
    end
end
