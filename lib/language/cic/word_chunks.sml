(* Words in chunks.

   Implements: WORD_CHUNKS *)
structure WordChunks :> WORD_CHUNKS =
struct
  type chunks = word array array ref

  (* what stands for a chunk that was not made *)
  val none : word array = Array.fromList []

  fun new () = ref (Array.array (1, none))

  (* Below 2^29 for the places that are used, so there is nothing to raise. *)
  fun chunk i = Word.toInt (Word.div (i, 0w16384))
  fun offset i = Word.toInt (Word.andb (i, 0w16383))

  fun get (c, i) = Array.sub (Array.sub (!c, chunk i), offset i)

  (* A chunk that is there from before stays. *)
  fun prepare (c, k) =
    let val n = Array.length (!c)
    in
      if k < n then ()
      else
        let val more = Array.array (2 * n, none)
        in Array.copy {src = !c, dst = more, di = 0}; c := more
        end;
      if Array.length (Array.sub (!c, k)) = 0 then Array.update (!c, k, Array.array (16384, 0w0)) else ()
    end

  fun put (c, i, w) =
    (if offset i = 0 then prepare (c, chunk i) else ();
     Array.update (Array.sub (!c, chunk i), offset i, w))
end
