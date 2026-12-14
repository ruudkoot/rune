(* Functional Dependency algebra engine (Armstrong, Beeri-Bernstein,
   Lucchesi-Osborn, Darwen 1998). *)
structure FdSet :> FD_SET =
struct
  type attr = string
  type attr_set = attr list
  type fd = {lhs : attr_set, rhs : attr_set}
  type t = fd list

  val maxExactProjectAttrs : int = 24

  fun setFromList (xs : attr list) : attr_set =
    ListSort.sortUnique String.compare xs

  fun setToList (s : attr_set) : attr list = s

  fun setUnion (a : attr_set, b : attr_set) : attr_set =
    ListSort.mergeUnique String.compare (a, b)

  fun setInter (a : attr_set, b : attr_set) : attr_set =
    let
      fun go ([], _, acc) = List.rev acc
        | go (_, [], acc) = List.rev acc
        | go (x :: xs, y :: ys, acc) =
            case String.compare (x, y) of
              LESS => go (xs, y :: ys, acc)
            | GREATER => go (x :: xs, ys, acc)
            | EQUAL => go (xs, ys, x :: acc)
    in
      go (a, b, [])
    end

  fun setDiff (a : attr_set, b : attr_set) : attr_set =
    let
      fun go ([], _, acc) = List.rev acc
        | go (xs, [], acc) = List.revAppend (acc, xs)
        | go (x :: xs, y :: ys, acc) =
            case String.compare (x, y) of
              LESS => go (xs, y :: ys, x :: acc)
            | GREATER => go (x :: xs, ys, acc)
            | EQUAL => go (xs, ys, acc)
    in
      go (a, b, [])
    end

  fun setSubset (a : attr_set, b : attr_set) : bool =
    let
      fun go ([], _) = true
        | go (_, []) = false
        | go (x :: xs, y :: ys) =
            case String.compare (x, y) of
              LESS => false
            | GREATER => go (x :: xs, ys)
            | EQUAL => go (xs, ys)
    in
      go (a, b)
    end

  fun setEqual (a : attr_set, b : attr_set) : bool =
    a = b

  fun compareAttrSet (a : attr_set, b : attr_set) : order =
    let
      fun go ([], []) = EQUAL
        | go ([], _) = LESS
        | go (_, []) = GREATER
        | go (x :: xs, y :: ys) =
            case String.compare (x, y) of
              EQUAL => go (xs, ys)
            | ord => ord
    in
      go (a, b)
    end

  fun compareFd ({lhs = l1, rhs = r1} : fd, {lhs = l2, rhs = r2} : fd) : order =
    case compareAttrSet (l1, l2) of
      EQUAL => compareAttrSet (r1, r2)
    | ord => ord

  val empty : t = []

  fun normalizeRaw (fds : fd list) : t =
    let
      (* Group by LHS, keeping only non-trivial RHS attributes. *)
      fun insertFd ({lhs, rhs}, acc) =
        let
          val rhs' = setDiff (rhs, lhs)
        in
          if List.null rhs' then acc
          else {lhs = lhs, rhs = rhs'} :: acc
        end
      val nonTrivial = List.foldl insertFd [] fds
      val sorted = ListSort.sort compareFd nonTrivial
      fun mergeSameLhs ([], acc) = List.rev acc
        | mergeSameLhs ([x], acc) = List.rev (x :: acc)
        | mergeSameLhs ({lhs = l1, rhs = r1} :: {lhs = l2, rhs = r2} :: rest, acc) =
            if setEqual (l1, l2) then
              mergeSameLhs ({lhs = l1, rhs = setUnion (r1, r2)} :: rest, acc)
            else
              mergeSameLhs ({lhs = l2, rhs = r2} :: rest, {lhs = l1, rhs = r1} :: acc)
    in
      mergeSameLhs (sorted, [])
    end

  fun fromList (fds : fd list) : t =
    normalizeRaw fds

  fun toList (fds : t) : fd list = fds

  fun fromKeys {universe : attr_set, keys : attr_set list} : t =
    normalizeRaw (List.map (fn k => {lhs = k, rhs = universe}) keys)

  (* Beeri-Bernstein linear-time attribute closure X^+ under F. *)
  fun closure (fds : t, x : attr_set) : attr_set =
    let
      val nFds = List.length fds
    in
      if nFds = 0 then x
      else
        let
          val lhsVec = Vector.fromList (List.map #lhs fds)
          val rhsVec = Vector.fromList (List.map #rhs fds)
          val count = Array.array (nFds, 0)
          val watchRef : int list StringMap.map ref = ref StringMap.empty
          val resultRef : StringSet.set ref = ref (List.foldl (fn (a, s) => StringSet.add (s, a)) StringSet.empty x)
          val workRef : attr Queue.t ref = ref Queue.empty
          val () = List.app (fn a => workRef := Queue.enqueue (!workRef, a)) x
          val zeroLhsFds : int list ref = ref []

          fun initFd i =
            let
              val lhs = Vector.sub (lhsVec, i)
              val len = List.length lhs
            in
              Array.update (count, i, len);
              if len = 0 then
                zeroLhsFds := i :: !zeroLhsFds
              else
                List.app (fn a =>
                  let
                    val cur = case StringMap.find (!watchRef, a) of SOME l => l | NONE => []
                  in
                    watchRef := StringMap.insert (!watchRef, a, i :: cur)
                  end) lhs
            end

          fun triggerFd i =
            let
              val rhs = Vector.sub (rhsVec, i)
            in
              List.app (fn b =>
                if StringSet.member (!resultRef, b) then ()
                else
                  (resultRef := StringSet.add (!resultRef, b);
                   workRef := Queue.enqueue (!workRef, b))) rhs
            end

          fun loop () =
            case Queue.dequeue (!workRef) of
              NONE => ()
            | SOME (a, qRest) =>
                let
                  val () = workRef := qRest
                  val watchers = case StringMap.find (!watchRef, a) of SOME l => l | NONE => []
                in
                  List.app (fn i =>
                    let
                      val c = Array.sub (count, i) - 1
                    in
                      Array.update (count, i, c);
                      if c = 0 then triggerFd i else ()
                    end) watchers;
                  loop ()
                end

          fun initAll i =
            if i >= nFds then ()
            else (initFd i; initAll (i + 1))
        in
          initAll 0;
          List.app triggerFd (!zeroLhsFds);
          loop ();
          StringSet.toList (!resultRef)
        end
    end

  fun implies (fds : t, {lhs, rhs} : fd) : bool =
    setSubset (rhs, closure (fds, lhs))

  fun impliesAll (f1 : t, f2 : t) : bool =
    List.all (fn fd => implies (f1, fd)) f2

  fun equivalent (f1 : t, f2 : t) : bool =
    impliesAll (f1, f2) andalso impliesAll (f2, f1)

  (* Canonical minimal cover:
     1. Split RHSs into singletons (ignoring trivial ones).
     2. Minimize each LHS by eliminating extraneous attributes.
     3. Eliminate redundant FDs.
     4. Merge FDs with identical LHS. *)
  fun canonicalCover (fds : t) : t =
    let
      fun splitSingletons ({lhs, rhs}, acc) =
        let
          val rhs' = setDiff (rhs, lhs)
        in
          List.foldr (fn (b, a) => {lhs = lhs, rhs = [b]} :: a) acc rhs'
        end
      val singletons = List.foldr splitSingletons [] fds

      fun minimizeLhs ({lhs, rhs}, curFds) =
        let
          fun tryDrop (a, curLhs) =
            let
              val reduced = setDiff (curLhs, [a])
            in
              if setSubset (rhs, closure (curFds, reduced)) then reduced
              else curLhs
            end
          val minLhs = List.foldl tryDrop lhs lhs
        in
          {lhs = minLhs, rhs = rhs}
        end

      fun minimizeAll ([], prefix) = List.rev prefix
        | minimizeAll (fd :: rest, prefix) =
            let
              val all = List.revAppend (prefix, fd :: rest)
              val fd' = minimizeLhs (fd, all)
            in
              minimizeAll (rest, fd' :: prefix)
            end

      val minimized = minimizeAll (singletons, [])

      fun dropRedundant ([], kept) = List.rev kept
        | dropRedundant (fd :: rest, kept) =
            let
              val others = List.revAppend (kept, rest)
            in
              if implies (others, fd) then dropRedundant (rest, kept)
              else dropRedundant (rest, fd :: kept)
            end

      val nonRedundant = dropRedundant (minimized, [])
    in
      normalizeRaw nonRedundant
    end

  fun isSuperkey ({universe, fds}, s : attr_set) : bool =
    setSubset (universe, closure (fds, s))

  (* Reduce a superkey greedily to a minimal candidate key. *)
  fun reduceToKey (universe : attr_set, fds : t, s : attr_set) : attr_set =
    List.foldl (fn (a, cur) =>
      let
        val candidate = setDiff (cur, [a])
      in
        if isSuperkey ({universe = universe, fds = fds}, candidate) then candidate
        else cur
      end) s s

  structure AttrSetOrd =
  struct
    type ord_key = attr_set
    val compare = compareAttrSet
  end
  structure KeySet = OrdSetFn (AttrSetOrd)

  (* Lucchesi-Osborn (1978) candidate key enumeration bounded by maxKeys. *)
  fun candidateKeys {universe : attr_set, fds : t, maxKeys : int} : attr_set list =
    if maxKeys <= 0 then []
    else if List.null universe then [[]]
    else
      let
        val cover = canonicalCover fds
        val k1 = reduceToKey (universe, cover, universe)
        val foundSet = ref (KeySet.singleton k1)
        val foundList = ref [k1]
        val qRef : attr_set Queue.t ref = ref (Queue.enqueue (Queue.empty, k1))

        fun containsAnyFound (s : attr_set) : bool =
          List.exists (fn k => setSubset (k, s)) (!foundList)

        fun loop () =
          if List.length (!foundList) >= maxKeys then ()
          else
            case Queue.dequeue (!qRef) of
              NONE => ()
            | SOME (k, qRest) =>
                let
                  val () = qRef := qRest
                  fun tryFd ({lhs, rhs} : fd) =
                    if List.length (!foundList) >= maxKeys then ()
                    else
                      let
                        val s = setUnion (lhs, setDiff (k, rhs))
                      in
                        if containsAnyFound s then ()
                        else
                          let
                            val newKey = reduceToKey (universe, cover, s)
                          in
                            if KeySet.member (!foundSet, newKey) then ()
                            else
                              (foundSet := KeySet.add (!foundSet, newKey);
                               foundList := newKey :: !foundList;
                               qRef := Queue.enqueue (!qRef, newKey))
                          end
                      end
                in
                  List.app tryFd cover;
                  loop ()
                end
      in
        loop ();
        ListSort.sort compareAttrSet (!foundList)
      end

  fun isBcnf {universe : attr_set, fds : t} : bool =
    let
      val cover = canonicalCover fds
    in
      List.all (fn {lhs, rhs} =>
        setSubset (rhs, lhs) orelse isSuperkey ({universe = universe, fds = cover}, lhs)) cover
    end

  fun is3nf {universe : attr_set, fds : t} : bool =
    let
      val cover = canonicalCover fds
      val keys = candidateKeys {universe = universe, fds = cover, maxKeys = 1024}
      val primes = List.foldl setUnion [] keys
      fun checkFd ({lhs, rhs} : fd) =
        if isSuperkey ({universe = universe, fds = cover}, lhs) then true
        else
          let
            val nonTrivial = setDiff (rhs, lhs)
          in
            setSubset (nonTrivial, primes)
          end
    in
      List.all checkFd cover
    end

  (* ---- Darwen (1998) algebraic FD propagation ---- *)

  datatype select_hint =
      ConstEq of attr
    | AttrEq of attr * attr

  fun propagateSelect (fds : t, hints : select_hint list) : t =
    let
      fun hintToFds (ConstEq a) = [{lhs = [], rhs = [a]}]
        | hintToFds (AttrEq (a, b)) =
            if a = b then []
            else [{lhs = [a], rhs = [b]}, {lhs = [b], rhs = [a]}]
      val extra = List.concat (List.map hintToFds hints)
    in
      canonicalCover (fds @ extra)
    end

  fun propagateProject {universe = _ : attr_set, keep : attr_set, fds : t} : t =
    let
      val keepList = setToList keep
      val nKeep = List.length keepList
      val cover = canonicalCover fds
    in
      if nKeep = 0 then []
      else if nKeep <= maxExactProjectAttrs then
        let
          (* Attributes in keep that never appear on any FD's LHS cannot
             contribute to closing anything outside themselves unless in empty+. *)
          val emptyClos = setInter (closure (cover, []), keep)
          val baseFds =
            if List.null emptyClos then []
            else [{lhs = [], rhs = emptyClos}]
          val lhsAttrsInFds =
            List.foldl (fn ({lhs, ...}, acc) => setUnion (lhs, acc)) [] cover
          val activeKeep =
            List.filter (fn a => List.exists (fn b => a = b) lhsAttrsInFds) keepList
          val activeVec = Vector.fromList activeKeep
          val nActive = Vector.length activeVec
          val accFds = ref baseFds

          fun dfs (idx : int, curLhs : attr_set) =
            let
              val curClos = setInter (closure (cover, curLhs), keep)
              val extra = setDiff (curClos, setUnion (curLhs, emptyClos))
              val () =
                if List.null extra then ()
                else accFds := {lhs = curLhs, rhs = extra} :: !accFds
            in
              if setSubset (keep, curClos) then
                (* Pruning: curLhs already determines all of keep; adding more
                   attributes only creates non-minimal LHSs. *)
                ()
              else
                let
                  fun branch i =
                    if i >= nActive then ()
                    else
                      let
                        val a = Vector.sub (activeVec, i)
                        val nextLhs = setUnion (curLhs, [a])
                      in
                        dfs (i + 1, nextLhs);
                        branch (i + 1)
                      end
                in
                  branch idx
                end
            end
        in
          dfs (0, []);
          canonicalCover (!accFds)
        end
      else
        (* Sound bounded projection cover for > maxExactProjectAttrs. *)
        let
          val emptyClos = setInter (closure (cover, []), keep)
          val baseFds =
            if List.null emptyClos then []
            else [{lhs = [], rhs = emptyClos}]
          val direct =
            List.mapPartial (fn {lhs, rhs} =>
              if setSubset (lhs, keep) then
                let val r = setInter (rhs, keep)
                in if List.null r then NONE else SOME {lhs = lhs, rhs = r} end
              else NONE) cover
          val singles =
            List.map (fn a =>
              {lhs = [a], rhs = setInter (closure (cover, [a]), keep)}) keepList
          fun pairFds ([], acc) = acc
            | pairFds (a :: rest, acc) =
                let
                  val acc' =
                    List.foldl (fn (b, aList) =>
                      let val lhs = setFromList [a, b]
                      in {lhs = lhs, rhs = setInter (closure (cover, lhs), keep)} :: aList end)
                      acc rest
                in
                  pairFds (rest, acc')
                end
          val pairs = pairFds (keepList, [])
        in
          canonicalCover (baseFds @ direct @ singles @ pairs)
        end
    end

  fun propagateExtend {fds : t, deps : attr_set, newAttr : attr} : t =
    canonicalCover ({lhs = deps, rhs = [newAttr]} :: fds)

  fun propagateRename {fds : t, mapping : (attr * attr) list} : t =
    let
      val mapTbl =
        List.foldl (fn ((old, new), m) => StringMap.insert (m, old, new)) StringMap.empty mapping
      fun ren a =
        case StringMap.find (mapTbl, a) of
          SOME a' => a'
        | NONE => a
      fun renSet s = setFromList (List.map ren s)
      val renamed = List.map (fn {lhs, rhs} => {lhs = renSet lhs, rhs = renSet rhs}) fds
    in
      canonicalCover renamed
    end

  fun propagateJoin {left : t, right : t, eqPairs : (attr * attr) list} : t =
    let
      val eqFds =
        List.concat (List.map (fn (a, b) =>
          if a = b then []
          else [{lhs = [a], rhs = [b]}, {lhs = [b], rhs = [a]}]) eqPairs)
    in
      canonicalCover (left @ right @ eqFds)
    end

  (* In general relational algebra, two relations R1 and R2 can both satisfy
     X -> Y while R1 U R2 violates X -> Y due to cross-source conflicts.
     Conservatively returning empty guarantees unconditional soundness under
     verifyOnRows without inspecting row data. *)
  fun propagateUnion {universe = _ : attr_set, left = _ : t, right = _ : t} : t =
    empty

  fun propagateGroup {universe : attr_set, by : attr_set, aggs : attr_set, fds : t} : t =
    let
      val projFds = propagateProject {universe = universe, keep = by, fds = fds}
    in
      canonicalCover ({lhs = by, rhs = aggs} :: projFds)
    end

  fun propagateLeftJoin {left : t, leftAttrs : attr_set} : t =
    propagateProject {universe = leftAttrs, keep = leftAttrs, fds = left}

  fun verifyOnRows {fds : t, get : 'r * attr -> string} (rows : 'r list) : (fd * 'r * 'r) option =
    let
      fun keyOf (attrs : attr_set, r : 'r) : string list =
        List.map (fn a => get (r, a)) attrs
      fun checkFd (fd as {lhs, rhs} : fd) : (fd * 'r * 'r) option =
        let
          fun go ([], _) = NONE
            | go (r :: rest, seen) =
                let
                  val k = keyOf (lhs, r)
                  val v = keyOf (rhs, r)
                in
                  case List.find (fn (k', _, _) => k' = k) seen of
                    SOME (_, v', r') =>
                      if v = v' then go (rest, seen)
                      else SOME (fd, r', r)
                  | NONE => go (rest, (k, v, r) :: seen)
                end
        in
          go (rows, [])
        end
      fun checkAll [] = NONE
        | checkAll (fd :: rest) =
            case checkFd fd of
              SOME ce => SOME ce
            | NONE => checkAll rest
    in
      checkAll fds
    end
end
