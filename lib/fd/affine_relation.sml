(* Immutable weighted union-find for exact IntInf.int affine relations
   x = coeff * y + offset over 0-based variable indices. *)

(* Implements: AFFINE_RELATION *)
structure AffineRelation :> AFFINE_RELATION =
struct
  type relation = {
    representative : int,
    coeff : IntInf.int,
    offset : IntInf.int
  }

  type node = {
    parent : int,
    coeff : IntInf.int,
    offset : IntInf.int
  }

  type t = {
    parents : node IntMap.map,
    sizes : int IntMap.map,
    ignored : IntSet.set
  }

  datatype try_result =
      Added of t
    | AlreadyImplied
    | Conflicting

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1

  val empty : t = {
    parents = IntMap.empty,
    sizes = IntMap.empty,
    ignored = IntSet.empty
  }

  fun numRelations ({parents, ...} : t) : int = IntMap.size parents

  (* Tail-recursive root lookup composing v = cAcc * cur + oAcc up to root. *)
  fun resolve (parents : node IntMap.map, v : int) : relation =
    let
      fun go (cur, cAcc, oAcc) =
        case IntMap.find (parents, cur) of
          NONE => {representative = cur, coeff = cAcc, offset = oAcc}
        | SOME {parent, coeff, offset} =>
            go (parent,
                IntInf.* (cAcc, coeff),
                IntInf.+ (IntInf.* (cAcc, offset), oAcc))
    in
      go (v, one, zero)
    end

  (* Functional path compression updating ancestors of v to point directly to root. *)
  fun compressPath (parents : node IntMap.map, v : int) : node IntMap.map =
    let
      fun walk (cur, path) =
        case IntMap.find (parents, cur) of
          NONE => (cur, path)
        | SOME edge => walk (#parent edge, (cur, edge) :: path)
      val (root, path) = walk (v, [])
      fun rebuild ([], pMap, _, _) = pMap
        | rebuild ((nodeVar, {coeff, offset, ...} : node) :: rest, pMap, cUp, oUp) =
            let
              val cNew = IntInf.* (coeff, cUp)
              val oNew = IntInf.+ (IntInf.* (coeff, oUp), offset)
              val pMap' =
                IntMap.insert (pMap, nodeVar, {parent = root, coeff = cNew, offset = oNew})
            in
              rebuild (rest, pMap', cNew, oNew)
            end
    in
      case path of
        [] => parents
      | [_] => parents
      | _ => rebuild (path, parents, one, zero)
    end

  fun sizeOfRoot (sizes : int IntMap.map, ignored : IntSet.set, r : int) : int =
    case IntMap.find (sizes, r) of
      SOME s => s
    | NONE => if IntSet.member (ignored, r) then 0 else 1

  fun get (x : int, {parents, ...} : t) : relation =
    if x < 0 then raise Domain
    else resolve (parents, x)

  fun classSize (x : int, {parents, sizes, ignored} : t) : int =
    if x < 0 then raise Domain
    else
      let val r = #representative (resolve (parents, x))
      in sizeOfRoot (sizes, ignored, r) end

  fun ignoreFromClassSize (x : int, rel as {parents, sizes, ignored} : t) : t =
    if x < 0 then raise Domain
    else if IntSet.member (ignored, x) then rel
    else
      let
        val r = #representative (resolve (parents, x))
        val curSz = sizeOfRoot (sizes, ignored, r)
        val newSz = if curSz > 0 then curSz - 1 else 0
      in
        {parents = parents,
         sizes = IntMap.insert (sizes, r, newSz),
         ignored = IntSet.add (ignored, x)}
      end

  fun tryAdd (x : int, y : int, coeff : IntInf.int, offset : IntInf.int)
             ({parents, sizes, ignored} : t) : try_result =
    if x < 0 orelse y < 0 orelse coeff = zero then raise Domain
    else
      let
        val rx = resolve (parents, x)
        val ry = resolve (parents, y)
        val rX = #representative rx
        val cX = #coeff rx
        val oX = #offset rx
        val rY = #representative ry
        val cY = #coeff ry
        val oY = #offset ry
        (* cX * rX + oX = coeff * (cY * rY + oY) + offset
           <=> cX * rX = newCoeff * rY + newOffset *)
        val newCoeff = IntInf.* (coeff, cY)
        val newOffset = IntInf.- (IntInf.+ (IntInf.* (coeff, oY), offset), oX)
      in
        if rX = rY then
          if cX = newCoeff andalso newOffset = zero then AlreadyImplied
          else Conflicting
        else
          let
            val cond1 =
              IntInf.rem (newCoeff, cX) = zero andalso IntInf.rem (newOffset, cX) = zero
            val cond2 =
              IntInf.rem (cX, newCoeff) = zero andalso IntInf.rem (newOffset, newCoeff) = zero
          in
            if not cond1 andalso not cond2 then Conflicting
            else
              let
                val szX = sizeOfRoot (sizes, ignored, rX)
                val szY = sizeOfRoot (sizes, ignored, rY)
                val keepY =
                  if cond1 andalso not cond2 then true
                  else if cond2 andalso not cond1 then false
                  else if szX < szY then true
                  else if szY < szX then false
                  else rY < rX
                val p0 = compressPath (compressPath (parents, x), y)
              in
                if keepY then
                  let
                    val cLink = IntInf.quot (newCoeff, cX)
                    val oLink = IntInf.quot (newOffset, cX)
                    val p1 = IntMap.insert (p0, rX, {parent = rY, coeff = cLink, offset = oLink})
                    val p2 = compressPath (p1, x)
                    val s1 = IntMap.insert (IntMap.remove (sizes, rX), rY, szX + szY)
                  in
                    Added {parents = p2, sizes = s1, ignored = ignored}
                  end
                else
                  let
                    val cLink = IntInf.quot (cX, newCoeff)
                    val oLink = IntInf.quot (IntInf.~ newOffset, newCoeff)
                    val p1 = IntMap.insert (p0, rY, {parent = rX, coeff = cLink, offset = oLink})
                    val p2 = compressPath (p1, y)
                    val s1 = IntMap.insert (IntMap.remove (sizes, rY), rX, szX + szY)
                  in
                    Added {parents = p2, sizes = s1, ignored = ignored}
                  end
              end
          end
      end

  fun allRelations ({parents, ...} : t) : (int * relation) list =
    IntMap.foldri (fn (v, _, acc) => (v, resolve (parents, v)) :: acc) [] parents
end
