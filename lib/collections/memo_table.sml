(* Tables from integers to values that the bound of their group empties.

   What is done for each question is kept short: a table is one `ref`, whose
   record has the arrays, and what says how far it may fill. The bound is the
   group's, but `add` does not look at the group. The group gives a table room
   for some entries at a time, never more in all than its bound, and `more`
   asks for it; when the group has none left it takes back what the tables
   have not used, and when they have used all of it they are emptied.

   Implements: MEMO_TABLE *)
structure MemoTable :> MEMO_TABLE =
struct
  (* What a group asks of a table: how many entries it holds, to give back the
     room it has not used, to be empty and without room. *)
  type member = {held : unit -> int, trim : unit -> unit, empty : unit -> unit}

  datatype group =
    Group of {bound : int ref,
              free : int ref,      (* the bound less the room of every table *)
              emptied : int ref,
              members : member list ref,
              hooks : (unit -> unit) list ref}

  (* `keys` has ~1 where there is no entry, and `vals` then has `none`. The
     arrays are as long as each other, a power of two, and at most
     `most (length keys)` entries are in them, so that a search ends: none in
     arrays of 1, which a table without storage has.
     `used <= room <= most (length keys)`. *)
  datatype 'a state =
    State of {keys : int array, vals : 'a array, mask : word, used : int ref, room : int, none : 'a,
              group : group}

  type 'a table = 'a state ref

  fun most capacity = capacity div 3 * 2

  (* The first place to look for k: bits from the middle of its product with a
     number that has no pattern, which depend on both halves of a key. The
     factor is written as a product since a constant may not have more bits
     than a word has, and the larger divisor is for a word of more than 40.
     The compiler works both out, and divides by a power of two with a
     shift. What the mask has left is below the length of an array, so
     `Word.toInt` has nothing to raise, and native code does it in line, where
     it calls C for `toIntX`. *)
  fun place (k, mask) =
    let val p = Word.fromInt k * (0wx5E3779B9 * 0wx7F4A7C15)
    in
      Word.toInt (Word.andb (Word.div (p, if 0wx40000000 * 0w1024 <> 0w0 then 0wx40000000 else 0w256), mask))
    end

  fun next (i, mask) = Word.toInt (Word.andb (Word.fromInt (i + 1), mask))

  (* A field of the table is read where it is needed: the arrays are most of
     what a question costs, and a hit has no use for `none`. *)
  fun search (s as State {keys, mask, ...}, k, i) =
    let val x = Array.sub (keys, i)
    in
      if x = k then let val State {vals, ...} = s in Array.sub (vals, i) end
      else if x < 0 then let val State {none, ...} = s in none end
      else search (s, k, next (i, mask))
    end

  (* The first look is written out, since most questions end there. *)
  fun find (ref (s as State {keys, mask, ...}), k) =
    let val i = place (k, mask)
        val x = Array.sub (keys, i)
    in
      if x = k then let val State {vals, ...} = s in Array.sub (vals, i) end
      else if x < 0 then let val State {none, ...} = s in none end
      else search (s, k, next (i, mask))
    end

  (* Where k goes: the free place i, or ~1 - i if k is at i already. *)
  fun slot (keys, mask, k, i) =
    let val x = Array.sub (keys, i)
    in
      if x < 0 then i else if x = k then ~1 - i else slot (keys, mask, k, next (i, mask))
    end

  fun fresh (capacity, room, none, group) =
    State {keys = Array.array (capacity, ~1), vals = Array.array (capacity, none),
           mask = Word.fromInt capacity - 0w1, used = ref 0, room = room, none = none, group = group}

  fun withRoom (State {keys, vals, mask, used, none, group, ...}, room) =
    State {keys = keys, vals = vals, mask = mask, used = used, room = room, none = none, group = group}

  fun size (ref (State {used, ...})) = !used

  (* ---- Groups ---- *)

  fun group n =
    if n < 1 then raise Domain
    else Group {bound = ref n, free = ref n, emptied = ref 0, members = ref [], hooks = ref []}

  fun bound (Group {bound, ...}) = !bound
  fun emptied (Group {emptied, ...}) = !emptied
  fun held (Group {members, ...}) = List.foldl (fn (m : member, n) => n + #held m ()) 0 (!members)
  fun onEmpty (Group {hooks, ...}, f) = hooks := !hooks @ [f]

  fun empty (Group {bound, free, members, hooks, ...}) =
    (List.app (fn m : member => #empty m ()) (!members);
     free := !bound;
     List.app (fn f => f ()) (!hooks))

  (* Takes back the room that no table has used. *)
  fun trim (g as Group {bound, free, members, ...}) =
    (List.app (fn m : member => #trim m ()) (!members); free := !bound - held g)

  fun setBound (g as Group {bound, ...}, n) =
    if n < 1 then raise Domain
    else (bound := n; if held g > n then empty g else trim g)

  (* ---- Tables ---- *)

  (* The arrays of a table are kept when it is emptied, unless they were less
     than a sixteenth full: those of one large use would be cleared again for
     each small one after it. They are made anew, which is cheaper than to
     write each place. A table without entries has no room either, since room
     is given for an entry that comes at once. *)
  fun emptyTable t =
    let val State {keys, used, none, group, ...} = !t
        val capacity = Array.length keys
    in
      if !used = 0 then ()
      else t := fresh (if 16 * !used < capacity then capacity div 4 else capacity, 0, none, group)
    end

  fun table (g as Group {members, ...}, none) =
    let val t = ref (fresh (1, 0, none, g))
    in
      members := {held = fn () => size t, trim = fn () => t := withRoom (!t, size t),
                  empty = fn () => emptyTable t} :: !members;
      t
    end

  (* The same entries in arrays of twice the length. *)
  fun double (State {keys, vals, used, room, none, group, ...}) =
    let
      val capacity = Array.length keys
      val s as State {keys = keys', vals = vals', mask, used = used', ...} =
        fresh (Int.max (16, 2 * capacity), room, none, group)
      fun move i =
        if i = capacity then ()
        else
          let val k = Array.sub (keys, i)
          in
            if k < 0 then ()
            else
              let val j = slot (keys', mask, k, place (k, mask))
              in Array.update (keys', j, k); Array.update (vals', j, Array.sub (vals, i))
              end;
            move (i + 1)
          end
    in
      move 0; used' := !used; s
    end

  (* Gives a table that has used its room some more: up to what its arrays
     take, but not more than a quarter of what the group has left, so that a
     table that grows leaves some for the others. *)
  fun more t =
    let
      val State {group = g as Group {free, emptied, ...}, ...} = !t
      val () = if !free = 0 then trim g else ()
      val () = if !free = 0 then (emptied := !emptied + 1; empty g) else ()
      val s as State {keys, room, ...} = !t
      val s = if room >= most (Array.length keys) then double s else s
      val State {keys, ...} = s
      val given = Int.min (most (Array.length keys) - room, !free div 4 + 1)
    in
      free := !free - given;
      t := withRoom (s, room + given)
    end

  fun fill (keys, vals, used, i, k, v) =
    (Array.update (keys, i, k); Array.update (vals, i, v); used := !used + 1)

  fun add (t, k, v) =
    let val State {keys, vals, mask, used, room, ...} = !t
    in
      if !used >= room then (if k < 0 then raise Domain else more t; add (t, k, v))
      else
        let val i = place (k, mask)
            val x = Array.sub (keys, i)
        in
          if x < 0 then if k < 0 then raise Domain else fill (keys, vals, used, i, k, v)
          else if x = k then Array.update (vals, i, v)
          else
            let val i = slot (keys, mask, k, next (i, mask))
            in
              if i < 0 then Array.update (vals, ~1 - i, v)
              else if k < 0 then raise Domain
              else fill (keys, vals, used, i, k, v)
            end
        end
    end
end
