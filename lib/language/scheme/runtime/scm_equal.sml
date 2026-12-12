(* Adams-Dybvig (2008) two-phase cycle-safe structural equality (`equal?`)
   (docs/plans/language/scheme.md, D20, M7).

   Phase 1 performs zero-allocation bounded recursive descent up to depth 64.
   Phase 2 falls back to an explicit worklist with Union-Find over lazy
   GC-safe local object identifiers (`Runtime.same` bucket lookup, never
   hashing raw memory addresses and retaining zero global state).

   Area: Languages *)
signature SCM_EQUAL =
sig
  (* `equal (a, b)` implements cycle-safe Scheme `equal?` over `ScmVal.scm_val`.

     Terminates on arbitrary cyclic graphs in pairs and vectors, and behaves
     like `ScmVal.eqv` on all atomic and opaque values. *)
  val equal : ScmVal.scm_val * ScmVal.scm_val -> bool
end

(* Implements: SCM_EQUAL *)
structure ScmEqual :> SCM_EQUAL =
struct
  structure V = ScmVal

  val fastDepthLimit = 64

  fun strEq (a : int array, b : int array) : bool =
    let
      val n = Array.length a
      fun loop i =
        if i >= n then true
        else if Array.sub (a, i) = Array.sub (b, i) then loop (i + 1)
        else false
    in
      n = Array.length b andalso loop 0
    end

  fun bytesEq (a : Word8Array.array, b : Word8Array.array) : bool =
    let
      val n = Word8Array.length a
      fun loop i =
        if i >= n then true
        else if Word8Array.sub (a, i) = Word8Array.sub (b, i) then loop (i + 1)
        else false
    in
      n = Word8Array.length b andalso loop 0
    end

  fun fastEqual (a : V.scm_val, b : V.scm_val, depth : int) : bool option =
    if V.eqv (a, b) then SOME true
    else if depth <= 0 then NONE
    else
      case (a, b) of
        (V.Pair (ca1, cd1, _), V.Pair (ca2, cd2, _)) =>
          (case fastEqual (!ca1, !ca2, depth - 1) of
             SOME true => fastEqual (!cd1, !cd2, depth - 1)
           | res => res)
      | (V.Vec (v1, _), V.Vec (v2, _)) =>
          let
            val n = Array.length v1
            fun loop i =
              if i >= n then SOME true
              else
                case fastEqual (Array.sub (v1, i), Array.sub (v2, i), depth - 1) of
                  SOME true => loop (i + 1)
                | res => res
          in
            if n <> Array.length v2 then SOME false else loop 0
          end
      | (V.Str (s1, _), V.Str (s2, _)) => SOME (strEq (s1, s2))
      | (V.Bytevec (b1, _), V.Bytevec (b2, _)) => SOME (bytesEq (b1, b2))
      | _ => SOME false

  (* Phase 2: Adams-Dybvig Union-Find over ephemeral GC-safe object IDs. *)
  fun slowEqual (a0 : V.scm_val, b0 : V.scm_val) : bool =
    let
      val bucketCount = 128
      val idBuckets : (V.scm_val * int) list array = Array.array (bucketCount, [])
      val parent : int DynArray.t = DynArray.new (64, 0)
      val rank : int DynArray.t = DynArray.new (64, 0)
      val nextId = ref 0

      fun objBucketHint (V.Vec (arr, _)) = Array.length arr + 1
        | objBucketHint _ = 0

      fun sameNode (x, y) =
        case (x, y) of
          (V.Pair (r1, _, _), V.Pair (r2, _, _)) => r1 = r2
        | (V.Vec (v1, _), V.Vec (v2, _)) => v1 = v2
        | _ => Runtime.same (x, y)

      fun localId (v : V.scm_val) : int =
        let
          val idx = Int.mod (objBucketHint v, bucketCount)
          val bucket = Array.sub (idBuckets, idx)
          fun search [] =
                let
                  val id = !nextId
                  val () = nextId := id + 1
                  val () = Array.update (idBuckets, idx, (v, id) :: bucket)
                  val () = DynArray.push (parent, id)
                  val () = DynArray.push (rank, 0)
                in
                  id
                end
            | search ((x, id) :: rest) =
                if sameNode (x, v) then id else search rest
        in
          search bucket
        end

      fun find (x : int) : int =
        let
          val p = DynArray.sub (parent, x)
        in
          if p = x then x
          else
            let val root = find p in
              DynArray.update (parent, x, root);
              root
            end
        end

      fun unionIfDistinct (x : int, y : int) : bool =
        let
          val rx = find x
          val ry = find y
        in
          if rx = ry then false
          else
            let
              val rkx = DynArray.sub (rank, rx)
              val rky = DynArray.sub (rank, ry)
            in
              if rkx < rky then
                DynArray.update (parent, rx, ry)
              else if rkx > rky then
                DynArray.update (parent, ry, rx)
              else (
                DynArray.update (parent, ry, rx);
                DynArray.update (rank, rx, rkx + 1)
              );
              true
            end
        end

      fun work [] = true
        | work ((a, b) :: rest) =
            if V.eqv (a, b) then work rest
            else
              case (a, b) of
                (V.Pair (ca1, cd1, _), V.Pair (ca2, cd2, _)) =>
                  let
                    val id1 = localId a
                    val id2 = localId b
                  in
                    if unionIfDistinct (id1, id2) then
                      work ((!ca1, !ca2) :: (!cd1, !cd2) :: rest)
                    else
                      work rest
                  end
              | (V.Vec (v1, _), V.Vec (v2, _)) =>
                  let
                    val n = Array.length v1
                  in
                    if n <> Array.length v2 then false
                    else
                      let
                        val id1 = localId a
                        val id2 = localId b
                      in
                        if unionIfDistinct (id1, id2) then
                          let
                            fun pushElems (i, acc) =
                              if i < 0 then acc
                              else pushElems (i - 1, (Array.sub (v1, i), Array.sub (v2, i)) :: acc)
                          in
                            work (pushElems (n - 1, rest))
                          end
                        else
                          work rest
                      end
                  end
              | (V.Str (s1, _), V.Str (s2, _)) =>
                  strEq (s1, s2) andalso work rest
              | (V.Bytevec (b1, _), V.Bytevec (b2, _)) =>
                  bytesEq (b1, b2) andalso work rest
              | _ => false
    in
      work [(a0, b0)]
    end

  fun equal (a : V.scm_val, b : V.scm_val) : bool =
    case fastEqual (a, b, fastDepthLimit) of
      SOME res => res
    | NONE => slowEqual (a, b)
end
