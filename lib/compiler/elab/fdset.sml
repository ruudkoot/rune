(* Functional dependency propagation and Armstrong's axioms over string
   attribute sets (Darwen's relation type FD algebra).

   Uses pure Standard ML Basis and StringMap from compiler utilities so it
   builds with every SML host compiler and keeps no mutable state. *)
structure FdSet =
struct
  type attr = string
  type attr_set = attr list
  type fd = attr_set * attr_set
  type t = fd list

  (* ---- Sorted-list string-set primitives ---- *)

  fun sortStrings (xs : string list) : string list =
    let
      fun split ([], a, b) = (a, b)
        | split (x :: rest, a, b) = split (rest, b, x :: a)
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            case String.compare (x, y) of
              LESS => x :: merge (xs', y :: ys')
            | GREATER => y :: merge (x :: xs', ys')
            | EQUAL => x :: merge (xs', ys')
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let
              val (a, b) = split (ys, [], [])
            in
              merge (sort a, sort b)
            end
    in
      sort xs
    end

  fun setNormalize (xs : string list) : attr_set = sortStrings xs

  fun setMem (k : string, xs : attr_set) : bool =
    case xs of
      [] => false
    | x :: rest =>
        case String.compare (k, x) of
          LESS => false
        | EQUAL => true
        | GREATER => setMem (k, rest)

  fun setUnion (xs : attr_set, ys : attr_set) : attr_set =
    case (xs, ys) of
      ([], _) => ys
    | (_, []) => xs
    | (x :: xs', y :: ys') =>
        case String.compare (x, y) of
          LESS => x :: setUnion (xs', ys)
        | GREATER => y :: setUnion (xs, ys')
        | EQUAL => x :: setUnion (xs', ys')

  fun setInter (xs : attr_set, ys : attr_set) : attr_set =
    case (xs, ys) of
      ([], _) => []
    | (_, []) => []
    | (x :: xs', y :: ys') =>
        case String.compare (x, y) of
          LESS => setInter (xs', ys)
        | GREATER => setInter (xs, ys')
        | EQUAL => x :: setInter (xs', ys')

  fun setDiff (xs : attr_set, ys : attr_set) : attr_set =
    case (xs, ys) of
      ([], _) => []
    | (_, []) => xs
    | (x :: xs', y :: ys') =>
        case String.compare (x, y) of
          LESS => x :: setDiff (xs', ys)
        | GREATER => setDiff (xs, ys')
        | EQUAL => setDiff (xs', ys')

  fun setSubset (xs : attr_set, ys : attr_set) : bool =
    case (xs, ys) of
      ([], _) => true
    | (_, []) => false
    | (x :: xs', y :: ys') =>
        case String.compare (x, y) of
          LESS => false
        | EQUAL => setSubset (xs', ys')
        | GREATER => setSubset (xs, ys')

  fun setEqual (xs : attr_set, ys : attr_set) : bool =
    case (xs, ys) of
      ([], []) => true
    | (x :: xs', y :: ys') => x = y andalso setEqual (xs', ys')
    | _ => false

  fun setCompare (xs : attr_set, ys : attr_set) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (x :: xs', y :: ys') =>
        case String.compare (x, y) of
          EQUAL => setCompare (xs', ys')
        | ord => ord

  fun fdCompare ((l1, r1) : fd, (l2, r2) : fd) : order =
    case setCompare (l1, l2) of
      EQUAL => setCompare (r1, r2)
    | ord => ord

  fun dedupFds (fds : fd list) : fd list =
    let
      fun split ([], a, b) = (a, b)
        | split (x :: rest, a, b) = split (rest, b, x :: a)
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            case fdCompare (x, y) of
              LESS => x :: merge (xs', y :: ys')
            | GREATER => y :: merge (x :: xs', ys')
            | EQUAL => x :: merge (xs', ys')
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let
              val (a, b) = split (ys, [], [])
            in
              merge (sort a, sort b)
            end
    in
      sort fds
    end

  fun mergeSameLhs (fds : fd list) : fd list =
    case dedupFds fds of
      [] => []
    | (l, r) :: rest =>
        let
          fun go (curL, curR, [], acc) = List.rev ((curL, curR) :: acc)
            | go (curL, curR, (l', r') :: ys, acc) =
                if setEqual (curL, l') then go (curL, setUnion (curR, r'), ys, acc)
                else go (l', r', ys, (curL, curR) :: acc)
        in
          go (l, r, rest, [])
        end

  (* ---- Normalization & Attribute Closure ---- *)

  fun normalize (fds : fd list) : t =
    let
      val cleaned =
        List.mapPartial (fn (l, r) =>
          let
            val l' = setNormalize l
            val r' = setDiff (setNormalize r, l')
          in
            if List.null r' then NONE else SOME (l', r')
          end) fds
    in
      mergeSameLhs cleaned
    end

  (* Linear-time closure algorithm using dependency counters. *)
  fun closure (fds : t) (seed : attr_set) : attr_set =
    let
      val seedNorm = setNormalize seed
    in
      case fds of
        [] => seedNorm
      | _ =>
          let
            fun addSet (xs, m) = List.foldl (fn (a, acc) => StringMap.insert (acc, a, ())) m xs
            fun allAttrsMap () =
              List.foldl (fn ((l, r), acc) => addSet (r, addSet (l, acc)))
                (addSet (seedNorm, StringMap.empty)) fds
            val attrMap = allAttrsMap ()
            val numAttrs = StringMap.numItems attrMap
            val (idxMap, idxToNameRev, _) =
              StringMap.foldli (fn (k, _, (m, names, i)) =>
                (StringMap.insert (m, k, i), k :: names, i + 1))
                (StringMap.empty, [], 0) attrMap
            val names = Vector.fromList (List.rev idxToNameRev)
            fun idxOf a = StringMap.lookup (idxMap, a)
            val numFds = List.length fds
            val fdVec = Vector.fromList fds
            val rem = Array.array (numFds, 0)
            val rhsVec = Array.array (numFds, [] : int list)
            val triggers = Array.array (numAttrs, [] : int list)
            fun initFd (i, (lhs, rhs)) =
              let
                val lIdxs = List.map idxOf lhs
                val rIdxs = List.map idxOf rhs
              in
                Array.update (rem, i, List.length lIdxs);
                Array.update (rhsVec, i, rIdxs);
                List.app (fn aIdx =>
                  Array.update (triggers, aIdx, i :: Array.sub (triggers, aIdx))) lIdxs
              end
            val () = Vector.appi initFd fdVec
            val inClosure = Array.array (numAttrs, false)
            fun enqueue (aIdx, q) =
              if Array.sub (inClosure, aIdx) then q
              else (Array.update (inClosure, aIdx, true); aIdx :: q)
            fun enqueueEmptyFds (i, q) =
              if i >= numFds then q
              else if Array.sub (rem, i) = 0 then
                enqueueEmptyFds (i + 1, List.foldl enqueue q (Array.sub (rhsVec, i)))
              else
                enqueueEmptyFds (i + 1, q)
            val q0 = List.foldl (fn (a, q) => enqueue (idxOf a, q)) [] seedNorm
            val q1 = enqueueEmptyFds (0, q0)
            fun bfs [] = ()
              | bfs (aIdx :: rest) =
                  let
                    fun fireFd (fdIdx, q) =
                      let
                        val c = Array.sub (rem, fdIdx) - 1
                      in
                        Array.update (rem, fdIdx, c);
                        if c = 0 then List.foldl enqueue q (Array.sub (rhsVec, fdIdx))
                        else q
                      end
                    val q' = List.foldl fireFd rest (Array.sub (triggers, aIdx))
                  in
                    bfs q'
                  end
            val () = bfs q1
            fun collect (i, acc) =
              if i >= numAttrs then setNormalize acc
              else if Array.sub (inClosure, i) then collect (i + 1, Vector.sub (names, i) :: acc)
              else collect (i + 1, acc)
          in
            collect (0, [])
          end
    end

  fun implies (fds : t) (l : attr_set, r : attr_set) : bool =
    setSubset (setNormalize r, closure fds l)

  fun impliesAll (fds1 : t, fds2 : t) : bool =
    List.all (fn fd => implies fds1 fd) fds2

  fun equivalent (fds1 : t, fds2 : t) : bool =
    impliesAll (fds1, fds2) andalso impliesAll (fds2, fds1)

  fun isSuperkey {universe : attr_set, fds : t} (attrs : attr_set) : bool =
    setSubset (setNormalize universe, closure fds attrs)

  fun fdFromKey (universe : attr_set) (key : attr_set) : t =
    let
      val k = setNormalize key
      val rhs = setDiff (setNormalize universe, k)
    in
      if List.null rhs then [] else [(k, rhs)]
    end

  fun allNonEmptySubsets (xs : attr_set) : attr_set list =
    let
      fun go [] = [[]]
        | go (a :: rest) =
            let
              val subs = go rest
            in
              subs @ List.map (fn s => a :: s) subs
            end
    in
      List.filter (fn s => not (List.null s)) (go xs)
    end

  (* Minimal superkeys (candidate keys) over universe. *)
  fun candidateKeys {universe : attr_set, fds : t} : attr_set list =
    let
      val u = setNormalize universe
      val fixed = closure fds []
      val rem = setDiff (u, fixed)
    in
      if setSubset (u, fixed) then [[]]
      else if List.length rem > 16 then
        (* Greedy minimal reduction fallback for wide schemas to avoid exponential blowup. *)
        let
          fun shrink ([], cur) = cur
            | shrink (a :: rest, cur) =
                let
                  val without = setDiff (cur, [a])
                in
                  if isSuperkey {universe = u, fds = fds} without then shrink (rest, without)
                  else shrink (rest, cur)
                end
        in
          [shrink (rem, u)]
        end
      else
        let
          val rhsAttrs =
            List.foldl (fn ((_, r), acc) => setUnion (acc, r)) [] fds
          val necessary = setDiff (u, rhsAttrs)
          val optional = setDiff (rem, necessary)
          val candidates =
            if isSuperkey {universe = u, fds = fds} necessary then [necessary]
            else
              List.map (fn s => setUnion (necessary, s)) (allNonEmptySubsets optional)
          val superkeys =
            List.filter (isSuperkey {universe = u, fds = fds}) candidates
          fun isMinimal s =
            not (List.exists (fn s' =>
              not (setEqual (s, s')) andalso setSubset (s', s)) superkeys)
        in
          List.filter isMinimal superkeys
        end
    end

  fun minimalCover (fds : t) : t =
    let
      val singletons =
        List.concat (List.map (fn (l, r) => List.map (fn a => (l, [a])) r) (normalize fds))
      fun reduceLhs (l, [a]) others =
        let
          fun go ([], curL) = (curL, [a])
            | go (x :: rest, curL) =
                let
                  val l' = setDiff (curL, [x])
                in
                  if implies (normalize ((curL, [a]) :: others)) (l', [a])
                  then go (rest, l')
                  else go (rest, curL)
                end
        in
          go (l, l)
        end
        | reduceLhs fd _ = fd
      fun step1 ([], doneRev) = List.rev doneRev
        | step1 (fd :: rest, doneRev) =
            let
              val reduced = reduceLhs fd (List.revAppend (doneRev, rest))
            in
              step1 (rest, reduced :: doneRev)
            end
      val lhsReduced = step1 (singletons, [])
      fun step2 ([], keptRev) = List.rev keptRev
        | step2 (fd :: rest, keptRev) =
            let
              val others = List.revAppend (keptRev, rest)
            in
              if implies (normalize others) fd then step2 (rest, keptRev)
              else step2 (rest, fd :: keptRev)
            end
    in
      mergeSameLhs (step2 (lhsReduced, []))
    end

  (* ---- Darwen's FD Algebra across relational operators ---- *)

  (* Project onto `keep` by enumerating subsets of `keep` whose closure intersects `keep`. *)
  fun project {universe : attr_set, fds : t} (keep : attr_set) : t =
    let
      val u = setNormalize universe
      val k = setInter (setNormalize keep, u)
      val emptyCl = setInter (closure fds [], k)
      val base = if List.null emptyCl then [] else [([], emptyCl)]
    in
      if List.length k <= 12 then
        let
          val subs = allNonEmptySubsets k
          val raw =
            List.foldl (fn (lhs, acc) =>
              let
                val det = setDiff (setInter (closure fds lhs, k), lhs)
              in
                if List.null det then acc else (lhs, det) :: acc
              end) base subs
        in
          normalize raw
        end
      else
        (* For wide projections, project FDs whose LHS and part of RHS lie in k, plus
           transitive projections through dropped attributes (bounded width). *)
        let
          val direct =
            List.mapPartial (fn (l, r) =>
              if setSubset (l, k) then
                let val r' = setInter (r, k)
                in if List.null r' then NONE else SOME (l, r')
                end
              else NONE) fds
          (* Also check candidate keys projected into k *)
          val keySubs =
            List.mapPartial (fn ck =>
              if setSubset (ck, k) then
                let val rest = setDiff (k, ck)
                in if List.null rest then NONE else SOME (ck, rest)
                end
              else NONE) (candidateKeys {universe = u, fds = fds})
        in
          normalize (base @ direct @ keySubs)
        end
    end

  fun extend {fds : t} (newAttr : attr, deps : attr_set) : t =
    let
      val depsNorm = setNormalize deps
      val newFd = if List.null depsNorm then ([], [newAttr]) else (depsNorm, [newAttr])
    in
      normalize (newFd :: fds)
    end

  fun rename {fds : t} (renaming : (attr * attr) list) : t =
    let
      val map =
        List.foldl (fn ((old, new), m) => StringMap.insert (m, old, new)) StringMap.empty renaming
      fun ren a = getOpt (StringMap.find (map, a), a)
    in
      normalize (List.map (fn (l, r) => (List.map ren l, List.map ren r)) fds)
    end

  fun join (fds1 : t, fds2 : t) : t =
    normalize (fds1 @ fds2)

  fun equijoin {fds1 : t, fds2 : t, pairs : (attr * attr) list} : t =
    let
      val eqFds =
        List.concat (List.map (fn (a, b) => [([a], [b]), ([b], [a])]) pairs)
    in
      normalize (fds1 @ fds2 @ eqFds)
    end

  fun outerJoin {fds1 : t, fds2 : t, common : attr_set, droppedRightNulls : bool} : t =
    if droppedRightNulls then
      (* Left outer join keeps left FDs; right attributes may be NULL so right-hand
         determining sets on common keys are only nullable/weakened unless left FD holds. *)
      fds1
    else
      fds1

  (* Darwen generalization for Union: only FDs common to both closure relations survive. *)
  fun union (u : attr_set) (fds1 : t, fds2 : t) : t =
    let
      val uNorm = setNormalize u
    in
      if List.length uNorm <= 12 then
        let
          val subs = [] :: allNonEmptySubsets uNorm
          val raw =
            List.foldl (fn (lhs, acc) =>
              let
                val c1 = closure fds1 lhs
                val c2 = closure fds2 lhs
                val both = setDiff (setInter (c1, c2), lhs)
              in
                if List.null both then acc else (lhs, both) :: acc
              end) [] subs
        in
          normalize raw
        end
      else
        let
          val kept1 = List.filter (implies fds2) fds1
          val kept2 = List.filter (implies fds1) fds2
        in
          normalize (kept1 @ kept2)
        end
    end

  (* Intersect rows satisfy BOTH R1 and R2, so both FD sets hold! *)
  fun intersect (fds1 : t, fds2 : t) : t =
    normalize (fds1 @ fds2)

  fun difference (fds1 : t, _ : t) : t =
    fds1
end
