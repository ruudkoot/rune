(* An index with open addressing: its slots are searched from a place that the
   hash gives to the first empty one.

   The lowest 29 bits of a hash as it is kept are 0, and its highest. So the
   hash and a slot that has it differ by a number below 2^29, which is the
   place, and an empty slot, all of whose bits are set, differs from every hash
   by more.

   A constant of more than 31 bits is written as a product, which the compiler
   works out, since a word may be too narrow to have it. The owner sees to it
   that a word has 63 bits.

   A slot's number is what a mask below the length of the array has left, so
   `Word.toInt` has nothing to raise. Native code does it in line, and calls C
   for `toIntX`.

   Implements: PLACE_INDEX *)
structure PlaceIndex :> PLACE_INDEX =
struct
  type index = {slots : word array ref, count : int ref}
  type found = word

  val empty = 0w0 - 0w1

  fun new () = {slots = ref (Array.array (1024, empty)), count = ref 0}

  fun isPlace f = f < 0wx20000000

  (* w and what is above its lowest 32 bits together, times a number without a
     pattern *)
  fun spread w = Word.xorb (w, Word.div (w, 0w65536 * 0w65536)) * (0wx5E3779B9 * 0wx7F4A7C15)

  (* the bits 29 to 61 *)
  fun kept h = Word.andb (h, 0wx40000000 * (0w65536 * 0w65536) - 0wx20000000)

  fun mask slots = Word.fromInt (Array.length slots) - 0w1
  fun home (h, m) = Word.andb (Word.div (h, 0wx40000000), m)

  fun seek (slots, m, h, same, i) =
    let
      val e = Array.sub (slots, Word.toInt i)
      val x = Word.xorb (e, h)
    in
      if isPlace x andalso same x then x
      else if e = empty then i + 0wx20000000
      else seek (slots, m, h, same, Word.andb (i + 0w1, m))
    end

  fun find ({slots, ...} : index, h, same) =
    let
      val slots = !slots
      val m = mask slots
      val h = kept h
    in
      seek (slots, m, h, same, home (h, m))
    end

  (* The first empty slot from i. *)
  fun free (slots, m, i) =
    if Array.sub (slots, Word.toInt i) = empty then i else free (slots, m, Word.andb (i + 0w1, m))

  fun double ({slots, ...} : index) =
    let
      val old = !slots
      val new = Array.array (2 * Array.length old, empty)
      val m = mask new
      fun move e = if e = empty then () else Array.update (new, Word.toInt (free (new, m, home (e, m))), e)
    in
      Array.app move old; slots := new
    end

  (* A third of the slots stay empty. *)
  fun enter (x as {slots, count} : index, found, h, i) =
    (Array.update (!slots, Word.toInt (found - 0wx20000000), kept h + i);
     count := !count + 1;
     if 3 * !count >= 2 * Array.length (!slots) then double x else ())

  (* The slots after the one that is taken out, up to an empty one, are looked
     at in turn: one that is searched for from the hole or from before it moves
     into the hole, which is then where that one was. *)
  fun remove ({slots, count} : index, h, x) =
    let
      val slots = !slots
      val m = mask slots
      val h = kept h
      fun at i = Array.sub (slots, Word.toInt i)
      fun set (i, e) = Array.update (slots, Word.toInt i, e)
      fun next i = Word.andb (i + 0w1, m)
      fun slotOf i =
        if at i = h + x then i else if at i = empty then raise Fail "PlaceIndex.remove" else slotOf (next i)
      fun close (hole, i) =
        let val e = at i
        in
          if e = empty then set (hole, empty)
          else if Word.andb (i - home (e, m), m) >= Word.andb (i - hole, m) then (set (hole, e); close (i, next i))
          else close (hole, next i)
        end
      val hole = slotOf (home (h, m))
    in
      close (hole, next hole); count := !count - 1
    end
end
