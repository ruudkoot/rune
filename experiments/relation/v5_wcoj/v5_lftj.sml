(* Veldhuizen (ICDT 2014) Leapfrog Join and Leapfrog Triejoin (Lftj.wcoj)
   supporting arbitrary multi-way variable-at-a-time cyclic joins over
   TrieRel, plus typed polymorphic adapters (M6 / V5). *)
structure Lftj =
struct
  exception JoinError of string

  type 'a sorted_iter = {
    atEnd : unit -> bool,
    key : unit -> 'a,
    next : unit -> unit,
    seek : 'a -> unit
  }

  type 'v atom = {
    rel : 'v TrieRel.t,
    vars : string list
  }

  fun atom (rel : 'v TrieRel.t, vars : string list) : 'v atom =
    {rel = rel, vars = vars}

  fun cursorIter (c : 'v TrieRel.cursor) : 'v sorted_iter =
    {atEnd = fn () => TrieRel.atEnd c,
     key = fn () => TrieRel.key c,
     next = fn () => TrieRel.next c,
     seek = fn k => TrieRel.seek (c, k)}

  (* Insertion sort of small iterator arrays by current key *)
  fun sortByKey (cmp : 'a * 'a -> order)
                (arr : 'a array)
                (keyOf : 'a -> 'b)
                (cmpKey : 'b * 'b -> order) : unit =
    let
      val n = Array.length arr
      fun ins (i : int) : unit =
        if i >= n then ()
        else
          let
            val x = Array.sub (arr, i)
            val kx = keyOf x
            fun shift j =
              if j <= 0 then Array.update (arr, 0, x)
              else
                let
                  val y = Array.sub (arr, j - 1)
                in
                  case cmpKey (kx, keyOf y) of
                    LESS => (Array.update (arr, j, y); shift (j - 1))
                  | _ => Array.update (arr, j, x)
                end
          in
            shift i;
            ins (i + 1)
          end
    in
      let val _ = cmp in ins 1 end
    end

  fun sortIters (cmp : 'a * 'a -> order) (arr : 'a sorted_iter array) : unit =
    let
      val n = Array.length arr
      fun ins i =
        if i >= n then ()
        else
          let
            val x = Array.sub (arr, i)
            val kx = (#key x) ()
            fun shift j =
              if j <= 0 then Array.update (arr, 0, x)
              else
                let
                  val y = Array.sub (arr, j - 1)
                in
                  case cmp (kx, (#key y) ()) of
                    LESS => (Array.update (arr, j, y); shift (j - 1))
                  | _ => Array.update (arr, j, x)
                end
          in
            shift i;
            ins (i + 1)
          end
    in
      ins 1
    end

  fun leapfrogJoin (cmp : 'a * 'a -> order)
                   (iters : 'a sorted_iter list)
                   (emit : 'a -> unit) : unit =
    case iters of
      [] => ()
    | _ =>
        if List.exists (fn it => (#atEnd it) ()) iters then ()
        else
          let
            val arr = Array.fromList iters
            val k = Array.length arr
            val () = sortIters cmp arr
            val pRef = ref 0
            val maxRef = ref ((#key (Array.sub (arr, k - 1))) ())
            fun search () : bool =
              let
                val p = !pRef
                val it = Array.sub (arr, p)
                val x' = (#key it) ()
                val maxK = !maxRef
              in
                case cmp (x', maxK) of
                  EQUAL => true
                | _ =>
                    let
                      val () = (#seek it) maxK
                    in
                      if (#atEnd it) () then false
                      else
                        (maxRef := (#key it) ();
                         pRef := (p + 1) mod k;
                         search ())
                    end
              end
            fun loop () : unit =
              if search () then
                let
                  val matchKey = !maxRef
                  val () = emit matchKey
                  val p = !pRef
                  val it = Array.sub (arr, p)
                in
                  (#next it) ();
                  if (#atEnd it) () then ()
                  else
                    (maxRef := (#key it) ();
                     pRef := (p + 1) mod k;
                     loop ())
                end
              else ()
          in
            loop ()
          end

  fun leapfrogCollect (cmp : 'a * 'a -> order) (iters : 'a sorted_iter list) : 'a list =
    let
      val acc = ref []
    in
      leapfrogJoin cmp iters (fn x => acc := x :: !acc);
      List.rev (!acc)
    end

  (* Fast specialization directly on TrieRel.cursor arrays without closure indirection *)
  fun sortCursors (cmp : 'v * 'v -> order) (arr : 'v TrieRel.cursor array) : unit =
    let
      val n = Array.length arr
      fun ins i =
        if i >= n then ()
        else
          let
            val x = Array.sub (arr, i)
            val kx = TrieRel.key x
            fun shift j =
              if j <= 0 then Array.update (arr, 0, x)
              else
                let
                  val y = Array.sub (arr, j - 1)
                in
                  case cmp (kx, TrieRel.key y) of
                    LESS => (Array.update (arr, j, y); shift (j - 1))
                  | _ => Array.update (arr, j, x)
                end
          in
            shift i;
            ins (i + 1)
          end
    in
      ins 1
    end

  fun leapfrogCursors (cmp : 'v * 'v -> order)
                      (arr : 'v TrieRel.cursor array)
                      (onMatch : 'v -> unit) : unit =
    let
      val k = Array.length arr
    in
      if k = 0 then ()
      else
        let
          fun anyEnd i =
            if i >= k then false
            else if TrieRel.atEnd (Array.sub (arr, i)) then true
            else anyEnd (i + 1)
        in
          if anyEnd 0 then ()
          else if k = 1 then
            let
              val c = Array.sub (arr, 0)
              fun loop1 () =
                if TrieRel.atEnd c then ()
                else
                  (onMatch (TrieRel.key c);
                   TrieRel.next c;
                   loop1 ())
            in
              loop1 ()
            end
          else
            let
              val () = sortCursors cmp arr
              val pRef = ref 0
              val maxRef = ref (TrieRel.key (Array.sub (arr, k - 1)))
              fun search () : bool =
                let
                  val p = !pRef
                  val c = Array.sub (arr, p)
                  val x' = TrieRel.key c
                  val maxK = !maxRef
                in
                  case cmp (x', maxK) of
                    EQUAL => true
                  | _ =>
                      let
                        val () = TrieRel.seek (c, maxK)
                      in
                        if TrieRel.atEnd c then false
                        else
                          (maxRef := TrieRel.key c;
                           pRef := (p + 1) mod k;
                           search ())
                      end
                end
              fun loop () : unit =
                if search () then
                  let
                    val matchKey = !maxRef
                    val () = onMatch matchKey
                    val p = !pRef
                    val c = Array.sub (arr, p)
                  in
                    TrieRel.next c;
                    if TrieRel.atEnd c then ()
                    else
                      (maxRef := TrieRel.key c;
                       pRef := (p + 1) mod k;
                       loop ())
                  end
                else ()
            in
              loop ()
            end
        end
    end

  (* ---- Variable ordering heuristic ---- *)

  fun planVarOrder (atoms : 'v atom list) : string list =
    let
      (* Count occurrences and min relation size per variable *)
      val stats : (string * int * int) list ref = ref []
      fun touch (v : string, sz : int) =
        let
          fun upd [] = [(v, 1, sz)]
            | upd ((name, cnt, minSz) :: rest) =
                if name = v then (name, cnt + 1, Int.min (minSz, sz)) :: rest
                else (name, cnt, minSz) :: upd rest
        in
          stats := upd (!stats)
        end
      val () =
        List.app (fn {rel, vars} =>
          let
            val sz = TrieRel.size rel
            val seen = ref []
          in
            List.app (fn v =>
              if List.exists (fn s => s = v) (!seen) then ()
              else (seen := v :: !seen; touch (v, sz))) vars
          end) atoms
      val cmpStat = fn ((n1, c1, s1), (n2, c2, s2)) =>
        case Int.compare (s1, s2) of
          EQUAL =>
            (case Int.compare (c2, c1) of
               EQUAL => String.compare (n1, n2)
             | ord => ord)
        | ord => ord
      val sorted = ListSort.sort cmpStat (!stats)
    in
      List.map #1 sorted
    end

  (* ---- Leapfrog Triejoin (WCOJ) ---- *)

  fun indexOfVar (v : string, vars : string list) : int option =
    let
      fun go (_, []) = NONE
        | go (i, x :: xs) = if x = v then SOME i else go (i + 1, xs)
    in
      go (0, vars)
    end

  fun checkNoDupVars (vars : string list) : unit =
    let
      fun go (_, []) = ()
        | go (seen, x :: xs) =
            if List.exists (fn y => y = x) seen then
              raise JoinError ("Lftj.wcoj: duplicate variable " ^ x)
            else go (x :: seen, xs)
    in
      go ([], vars)
    end

  type 'v prepared_atom = {
    depths : int list,
    trie : 'v TrieRel.trie,
    ordAtDepth : (int * 'v OrdHash.t) list
  }

  fun prepareAtom (globalVars : string list) ({rel, vars = atomVars} : 'v atom) : 'v prepared_atom =
    let
      val ar = TrieRel.relArity rel
      val () =
        if List.length atomVars <> ar then
          raise JoinError ("Lftj.wcoj: atom variable count (" ^ Int.toString (List.length atomVars)
                           ^ ") does not match relation arity (" ^ Int.toString ar ^ ")")
        else ()
      val ords = TrieRel.colOrds rel
      (* Pair each column with its global var index, if present in globalVars *)
      val colInfos =
        let
          fun go (_, []) = []
            | go (ci, v :: vs) = (ci, v, indexOfVar (v, globalVars)) :: go (ci + 1, vs)
        in
          go (0, atomVars)
        end
      val hasUnbound = List.exists (fn (_, _, NONE) => true | _ => false) colInfos
      (* Group columns by variable name to detect repeated vars like edge(x, x) *)
      val distinctBound =
        let
          fun add (ci, v, d, acc) =
            if List.exists (fn (d', _) => d' = d) acc then acc
            else (d, ci) :: acc
          val raw =
            List.foldl (fn ((ci, v, optD), acc) =>
              case optD of
                NONE => acc
              | SOME d => add (ci, v, d, acc)) [] colInfos
        in
          ListSort.sort (fn ((d1, _), (d2, _)) => Int.compare (d1, d2)) raw
        end
      val hasRepeated =
        let
          fun countBound [] = 0
            | countBound ((_, _, SOME _) :: rest) = 1 + countBound rest
            | countBound (_ :: rest) = countBound rest
        in
          countBound colInfos <> List.length distinctBound
        end
    in
      if not hasUnbound andalso not hasRepeated then
        let
          val perm = List.map #2 distinctBound
          val depths = List.map #1 distinctBound
          val tr = TrieRel.permutedTrie rel perm
          val ordList = List.map (fn (d, ci) => (d, Vector.sub (ords, ci))) distinctBound
        in
          {depths = depths, trie = tr, ordAtDepth = ordList}
        end
      else
        (* Filter repeated variables for equality, then project onto distinctBound *)
        let
          val eqGroups =
            let
              fun addGrp (ci, v, []) = [(v, [ci])]
                | addGrp (ci, v, (v', cis) :: rest) =
                    if v = v' then (v', ci :: cis) :: rest
                    else (v', cis) :: addGrp (ci, v, rest)
              val grps = List.foldl (fn ((ci, v, _), acc) => addGrp (ci, v, acc)) [] colInfos
            in
              List.filter (fn (_, cis) => List.length cis > 1) grps
            end
          fun rowSatisfiesEq (row : 'v vector) : bool =
            List.all (fn (_, cis) =>
              case cis of
                [] => true
              | c0 :: cs =>
                  let
                    val cmp = #compare (Vector.sub (ords, c0))
                    val v0 = Vector.sub (row, c0)
                  in
                    List.all (fn c => cmp (v0, Vector.sub (row, c)) = EQUAL) cs
                  end) eqGroups
          val rawRows = TrieRel.toVectors rel
          val filtRows = if hasRepeated then List.filter rowSatisfiesEq rawRows else rawRows
          val permVec = Vector.fromList (List.map #2 distinctBound)
          val plen = Vector.length permVec
          val cmps = Vector.map (fn ci => #compare (Vector.sub (ords, ci))) permVec
          val hashes = Vector.map (fn ci => #hash (Vector.sub (ords, ci))) permVec
          val projRows =
            List.map (fn r =>
              Vector.tabulate (plen, fn i => Vector.sub (r, Vector.sub (permVec, i))))
              filtRows
          val tr = TrieRel.fromRowsTrie cmps hashes projRows
          val depths = List.map #1 distinctBound
          val ordList = List.map (fn (d, ci) => (d, Vector.sub (ords, ci))) distinctBound
        in
          {depths = depths, trie = tr, ordAtDepth = ordList}
        end
    end

  fun wcojEngine ({vars, atoms} : {vars : string list, atoms : 'v atom list})
                 (onRow : 'v vector -> unit)
                 : (string * 'v OrdHash.t) list =
    let
      val () = checkNoDupVars vars
      val m = List.length vars
      val prepared = List.map (prepareAtom vars) atoms
      (* Collect OrdHash.t for each variable depth 0..m-1 *)
      val varOrdsOpt = Array.array (m, NONE)
      val () =
        List.app (fn pa =>
          List.app (fn (d, oh) =>
            case Array.sub (varOrdsOpt, d) of
              NONE => Array.update (varOrdsOpt, d, SOME oh)
            | SOME _ => ()) (#ordAtDepth pa)) prepared
      val varArr = Vector.fromList vars
      val varOrds =
        Vector.tabulate (m, fn d =>
          case Array.sub (varOrdsOpt, d) of
            SOME oh => oh
          | NONE => raise JoinError ("Lftj.wcoj: unbound variable " ^ Vector.sub (varArr, d)))
      val outSchema = List.tabulate (m, fn d => (Vector.sub (varArr, d), Vector.sub (varOrds, d)))
    in
      if List.null atoms then
        (if m = 0 then onRow (Vector.fromList []) else ();
         outSchema)
      else if List.exists (fn pa => TrieRel.trieIsEmpty (#trie pa)) prepared then
        outSchema
      else if m = 0 then
        (* All atoms are non-empty boolean guards *)
        (onRow (Vector.fromList []);
         outSchema)
      else
        let
          (* Create one cursor per prepared atom *)
          val cursors = Array.fromList (List.map (fn pa => TrieRel.newCursor (#trie pa)) prepared)
          (* For each depth 0..m-1, collect cursors of atoms active at that depth *)
          val depthLists = Array.array (m, [])
          val () =
            List.app (fn (ai, pa) =>
              let
                val c = Array.sub (cursors, ai)
              in
                List.app (fn d => Array.update (depthLists, d, c :: Array.sub (depthLists, d)))
                  (#depths pa)
              end) (List.tabulate (List.length prepared, fn i => (i, List.nth (prepared, i))))
          val depthCursors =
            Vector.tabulate (m, fn d => Array.fromList (List.rev (Array.sub (depthLists, d))))
          val sampleVal =
            let
              fun findSample [] = raise JoinError "Lftj.wcoj: internal error (no non-empty >=1-ary atom)"
                | findSample (pa :: rest) =
                    let
                      val lvls = TrieRel.trieLevels (#trie pa)
                    in
                      if Vector.length lvls > 0 then Vector.sub (Vector.sub (lvls, 0), 0)
                      else findSample rest
                    end
            in
              findSample prepared
            end
          val binding = Array.array (m, sampleVal)
          fun dfs (d : int) : unit =
            let
              val arr = Vector.sub (depthCursors, d)
              val len = Array.length arr
              val cmp = #compare (Vector.sub (varOrds, d))
              fun openAll i =
                if i >= len then ()
                else (TrieRel.openLevel (Array.sub (arr, i)); openAll (i + 1))
              fun upAll i =
                if i >= len then ()
                else (TrieRel.up (Array.sub (arr, i)); upAll (i + 1))
            in
              openAll 0;
              leapfrogCursors cmp arr (fn v =>
                (Array.update (binding, d, v);
                 if d = m - 1 then onRow (Array.vector binding)
                 else dfs (d + 1)));
              upAll 0
            end
        in
          dfs 0;
          outSchema
        end
    end

  fun wcojFold (q : {vars : string list, atoms : 'v atom list})
               (f : 'v vector * 'a -> 'a)
               (init : 'a) : 'a =
    let
      val acc = ref init
      val _ = wcojEngine q (fn row => acc := f (row, !acc))
    in
      !acc
    end

  fun wcojCount (q : {vars : string list, atoms : 'v atom list}) : int =
    let
      val cnt = ref 0
      val _ = wcojEngine q (fn _ => cnt := !cnt + 1)
    in
      !cnt
    end

  fun wcojRows (q : {vars : string list, atoms : 'v atom list}) : 'v vector list =
    let
      val acc = ref []
      val _ = wcojEngine q (fn row => acc := row :: !acc)
    in
      List.rev (!acc)
    end

  fun wcoj (q : {vars : string list, atoms : 'v atom list}) : 'v TrieRel.t =
    let
      val acc = ref []
      val outSchema = wcojEngine q (fn row => acc := row :: !acc)
    in
      TrieRel.fromSortedUnique outSchema (List.rev (!acc))
    end

  (* ---- Homogeneous & Typed Polymorphic Adapters ---- *)

  fun fromPairs (oh : 'v OrdHash.t) (c1 : string, c2 : string) (pairs : ('v * 'v) list) : 'v TrieRel.t =
    TrieRel.fromRows [(c1, oh), (c2, oh)]
      (List.map (fn (a, b) => Vector.fromList [a, b]) pairs)

  fun fromTriples (oh : 'v OrdHash.t)
                  (c1 : string, c2 : string, c3 : string)
                  (triples : ('v * 'v * 'v) list) : 'v TrieRel.t =
    TrieRel.fromRows [(c1, oh), (c2, oh), (c3, oh)]
      (List.map (fn (a, b, c) => Vector.fromList [a, b, c]) triples)

  fun fromRecords (oh : 'v OrdHash.t)
                  (cols : (string * ('r -> 'v)) list)
                  (rows : 'r list) : 'v TrieRel.t =
    let
      val schema = List.map (fn (n, _) => (n, oh)) cols
      val extractors = Vector.fromList (List.map #2 cols)
      val m = Vector.length extractors
      val vecs =
        List.map (fn r =>
          Vector.tabulate (m, fn i => Vector.sub (extractors, i) r)) rows
    in
      TrieRel.fromRows schema vecs
    end

  fun toRecords (build : 'v vector -> 'r) (rel : 'v TrieRel.t) : 'r list =
    List.map build (TrieRel.toVectors rel)

  (* Generative typed witness for heterogeneous multi-way polymorphic joins *)
  type 'a var_ty = {
    ordHash : 'a OrdHash.t,
    pack : 'a -> exn,
    unpack : exn -> 'a,
    exnOrd : exn OrdHash.t
  }

  fun mkVarTy (oh : 'a OrdHash.t) : 'a var_ty =
    let
      exception Wrap of 'a
      fun pack (x : 'a) : exn = Wrap x
      fun unpack (e : exn) : 'a =
        case e of
          Wrap x => x
        | _ => raise JoinError "var_ty: type mismatch during unwrap"
      val exnOrd : exn OrdHash.t = {
        compare = fn (e1, e2) =>
          (case (e1, e2) of
             (Wrap a, Wrap b) => #compare oh (a, b)
           | _ => raise JoinError "var_ty: type mismatch during compare"),
        hash = fn e =>
          (case e of
             Wrap a => #hash oh a
           | _ => raise JoinError "var_ty: type mismatch during hash"),
        show = fn e =>
          (case e of
             Wrap a => #show oh a
           | _ => "<var_ty>")
      }
    in
      {ordHash = oh, pack = pack, unpack = unpack, exnOrd = exnOrd}
    end

  fun adapt1 (t1 : 'a var_ty) (c1 : string) (f : 'r -> 'a) (rows : 'r list) : exn TrieRel.t =
    TrieRel.fromRows [(c1, #exnOrd t1)]
      (List.map (fn r => Vector.fromList [(#pack t1) (f r)]) rows)

  fun adapt2 (t1 : 'a var_ty, t2 : 'b var_ty)
             (c1 : string, c2 : string)
             (f : 'r -> 'a * 'b)
             (rows : 'r list) : exn TrieRel.t =
    TrieRel.fromRows [(c1, #exnOrd t1), (c2, #exnOrd t2)]
      (List.map (fn r =>
        let val (a, b) = f r
        in Vector.fromList [(#pack t1) a, (#pack t2) b] end) rows)

  fun adapt3 (t1 : 'a var_ty, t2 : 'b var_ty, t3 : 'c var_ty)
             (c1 : string, c2 : string, c3 : string)
             (f : 'r -> 'a * 'b * 'c)
             (rows : 'r list) : exn TrieRel.t =
    TrieRel.fromRows [(c1, #exnOrd t1), (c2, #exnOrd t2), (c3, #exnOrd t3)]
      (List.map (fn r =>
        let val (a, b, c) = f r
        in Vector.fromList [(#pack t1) a, (#pack t2) b, (#pack t3) c] end) rows)

  fun unadapt2 (t1 : 'a var_ty, t2 : 'b var_ty) (rel : exn TrieRel.t) : ('a * 'b) list =
    List.map (fn v =>
      ((#unpack t1) (Vector.sub (v, 0)),
       (#unpack t2) (Vector.sub (v, 1)))) (TrieRel.toVectors rel)

  fun unadapt3 (t1 : 'a var_ty, t2 : 'b var_ty, t3 : 'c var_ty) (rel : exn TrieRel.t) : ('a * 'b * 'c) list =
    List.map (fn v =>
      ((#unpack t1) (Vector.sub (v, 0)),
       (#unpack t2) (Vector.sub (v, 1)),
       (#unpack t3) (Vector.sub (v, 2)))) (TrieRel.toVectors rel)

  fun unadapt4 (t1 : 'a var_ty, t2 : 'b var_ty, t3 : 'c var_ty, t4 : 'd var_ty)
               (rel : exn TrieRel.t) : ('a * 'b * 'c * 'd) list =
    List.map (fn v =>
      ((#unpack t1) (Vector.sub (v, 0)),
       (#unpack t2) (Vector.sub (v, 1)),
       (#unpack t3) (Vector.sub (v, 2)),
       (#unpack t4) (Vector.sub (v, 3)))) (TrieRel.toVectors rel)
end
