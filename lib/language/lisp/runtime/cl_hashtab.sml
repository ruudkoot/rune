(* GC-safe ANSI Common Lisp hash tables (`cl_hashtab_sig.sml`).

   Implements: CL_HASHTAB *)
structure ClHashtab :> CL_HASHTAB =
struct
  structure V = ClVal
  structure E = ClEqual

  fun normCap (n : int) : int =
    if n < 8 then 8 else if n > 65536 then 65536 else n

  fun makeHashTable {test, size, rehashSize, rehashSizeVal, rehashThreshold} : V.cl_hashtab =
    let
      val cap = normCap size
      val rSize = if rehashSize <= 1.0 then 1.5 else rehashSize
      val rSizeVal =
        case rehashSizeVal of
          SOME v => v
        | NONE => V.SFloat (V.realToSingle rSize)
      val rThresh =
        if rehashThreshold < 0.0 orelse rehashThreshold > 1.0 then 0.75
        else rehashThreshold
    in
      V.ClHashTab {
        id = V.freshObjId (),
        test = test,
        buckets = ref (Array.array (cap, [])),
        count = ref 0,
        rehashSize = rSize,
        rehashSizeVal = rSizeVal,
        rehashThreshold = rThresh
      }
    end

  fun test (V.ClHashTab h) = #test h
  fun count (V.ClHashTab h) = !(#count h)
  fun size (V.ClHashTab h) = Array.length (!(#buckets h))
  fun rehashSize (V.ClHashTab h) = #rehashSize h
  fun rehashSizeVal (V.ClHashTab h) = #rehashSizeVal h
  fun rehashThreshold (V.ClHashTab h) = #rehashThreshold h

  fun hashKey (t : V.hashtab_test, k : V.cl_val) : int =
    case t of
      V.HtEq => E.eqlHash k
    | V.HtEql => E.eqlHash k
    | V.HtEqual => E.sxhash k
    | V.HtEqualp => E.equalpHash k

  fun matchKey (t : V.hashtab_test, a : V.cl_val, b : V.cl_val) : bool =
    case t of
      V.HtEq => E.eq (a, b)
    | V.HtEql => E.eql (a, b)
    | V.HtEqual => E.equal (a, b)
    | V.HtEqualp => E.equalp (a, b)

  fun bucketIdx (t : V.hashtab_test, cap : int, k : V.cl_val) : int =
    Word.toInt (Word.mod (Word.fromInt (hashKey (t, k)), Word.fromInt cap))

  fun gethash (V.ClHashTab h, key : V.cl_val, defaultVal : V.cl_val) : V.cl_val * bool =
    let
      val arr = !(#buckets h)
      val idx = bucketIdx (#test h, Array.length arr, key)
      fun find [] = (defaultVal, false)
        | find ((k, v) :: rest) =
            if matchKey (#test h, k, key) then (v, true)
            else find rest
    in
      find (Array.sub (arr, idx))
    end

  fun rehash (V.ClHashTab h) : unit =
    let
      val oldArr = !(#buckets h)
      val oldCap = Array.length oldArr
      val newCap =
        case #rehashSizeVal h of
          V.Fixnum k => oldCap + Int.max (8, Int.min (k, 65536))
        | V.Bignum _ => oldCap + 65536
        | _ =>
            let
              val scaled = Real.ceil (Real.fromInt oldCap * #rehashSize h)
            in
              Int.max (oldCap + 8, scaled)
            end
      val newArr = Array.array (newCap, [])
      val t = #test h
      fun insertAll [] = ()
        | insertAll ((k, v) :: rest) =
            let
              val idx = bucketIdx (t, newCap, k)
            in
              Array.update (newArr, idx, (k, v) :: Array.sub (newArr, idx));
              insertAll rest
            end
      fun loop i =
        if i >= oldCap then ()
        else (insertAll (Array.sub (oldArr, i)); loop (i + 1))
    in
      loop 0;
      #buckets h := newArr
    end

  fun puthash (ht as V.ClHashTab h, key : V.cl_val, value : V.cl_val) : V.cl_val =
    let
      val arr = !(#buckets h)
      val cap = Array.length arr
      val idx = bucketIdx (#test h, cap, key)
      val bucket = Array.sub (arr, idx)
      fun update [] = (false, [(key, value)])
        | update ((k, v) :: rest) =
            if matchKey (#test h, k, key) then (true, (k, value) :: rest)
            else
              let val (found, rest') = update rest in
                (found, (k, v) :: rest')
              end
      val (found, bucket') = update bucket
      val () = Array.update (arr, idx, bucket')
      val () =
        if found then ()
        else (
          #count h := !(#count h) + 1;
          if Real.fromInt (!(#count h)) > Real.fromInt cap * Real.max (0.25, #rehashThreshold h) then
            rehash ht
          else ()
        )
    in
      value
    end

  fun remhash (V.ClHashTab h, key : V.cl_val) : bool =
    let
      val arr = !(#buckets h)
      val idx = bucketIdx (#test h, Array.length arr, key)
      val bucket = Array.sub (arr, idx)
      fun remove [] = (false, [])
        | remove ((k, v) :: rest) =
            if matchKey (#test h, k, key) then (true, rest)
            else
              let val (hit, rest') = remove rest in
                (hit, (k, v) :: rest')
              end
      val (hit, bucket') = remove bucket
    in
      if hit then (
        Array.update (arr, idx, bucket');
        #count h := !(#count h) - 1;
        true
      ) else false
    end

  fun clrhash (ht as V.ClHashTab h) : V.cl_hashtab =
    let
      val arr = !(#buckets h)
      val n = Array.length arr
      fun lp i =
        if i >= n then ()
        else (Array.update (arr, i, []); lp (i + 1))
    in
      lp 0;
      #count h := 0;
      ht
    end

  fun entries (V.ClHashTab h) : (V.cl_val * V.cl_val) list =
    let
      val arr = !(#buckets h)
      val n = Array.length arr
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, List.revAppend (Array.sub (arr, i), acc))
    in
      List.rev (lp (0, []))
    end

  fun maphash (f : V.cl_val * V.cl_val -> unit, ht : V.cl_hashtab) : unit =
    List.app f (entries ht)
end
