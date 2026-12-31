(* Line: first come, first served, in two lists of what waits and its place.

   A line that nobody comes to serve would keep who has left it for good. Once
   it is as long as it is let get, those are taken out, and it is let get as long
   again as what is left: so that an entry costs the same however long the line.

   Implements: LINE *)
structure Line :> LINE =
struct
  type place = bool ref   (* whether who had it has left *)
  type 'a entries = ('a * place) list ref
  type count = int ref
  datatype 'a line = Line of {front : 'a entries, back : 'a entries, count : count, limit : int ref}

  val few = 16
  fun new () = Line {front = ref [], back = ref [], count = ref 0, limit = ref few}
  fun place () = ref false
  fun leave place = place := true

  fun count (Line {count, ...}) = count
  fun none count = !count = 0
  fun isEmpty (Line {count, ...}) = !count = 0

  fun sweep (Line {front, back, count, limit}) =
    let
      val here = List.filter (fn (_, place) => not (!place)) (!front @ List.rev (!back))
      val n = List.length here
    in front := here; back := []; count := n; limit := few + 2 * n end
  fun add (line as Line {back, count, limit, ...}, x, place) =
    (back := (x, place) :: !back;
     count := !count + 1;
     if !count > !limit then sweep line else ())
  (* what seldom happens apart from what often does *)
  fun turn (line as Line {front, back, count, ...}) =
    case !front of
      (x, place) :: rest => (front := rest; count := !count - 1; if !place then turn line else SOME x)
    | [] => (case !back of [] => NONE | entries => (back := []; front := List.rev entries; turn line))
  fun take (line as Line {front, back, count, ...}) =
    case !front of
      (x, ref false) :: rest => (front := rest; count := !count - 1; SOME x)
    | [] => (case !back of [(x, ref false)] => (back := []; count := !count - 1; SOME x) | _ => turn line)
    | _ => turn line

  (* The wait ended too, where an exception comes before the park, or in its
     place: it is in the line still, and a value given to it would be nobody's.
     Where nobody may wait, in a function that C called back, the park refuses
     and leaves the wait as it was, so that another worker may have given it
     something since: that was there in time then, and is no failure. *)
  fun gone (w, place, e) =
    let
      val was = Lock.mask ()
      val given = Fiber.parkUntil (w, Time.zeroTime) handle Fail _ => NONE
    in
      place := true;
      Lock.unmask was;
      case (given, e) of (SOME x, Fail _) => x | _ => raise e
    end
  fun park (w, place, was) =
    let val x = (Lock.unmask was; Fiber.park w) handle e => gone (w, place, e)
    in place := true; x end
  fun parkUntil (w, t, place, was) =
    let val x = (Lock.unmask was; Fiber.parkUntil (w, t)) handle e => SOME (gone (w, place, e))
    in place := true; x end

  (* What was given is taken however the wait ends. An exception may be raised as
     the mask goes, before the park, and the wait is then as it was: a time
     that has passed asks whether it was given something, and ends it. One
     that the park raised has ended it. *)
  fun hold (w, until, place, was) =
    let
      val given = ref NONE
      val raised =
        (Lock.unmask was;
         given := (case until of NONE => SOME (Fiber.park w) | SOME t => Fiber.parkUntil (w, t));
         ignore (Lock.mask ());
         NONE)
        handle e =>
          (ignore (Lock.mask ());
           case !given of
             NONE => given := (Fiber.parkUntil (w, Time.zeroTime) handle Fail _ => NONE)
           | SOME _ => ();
           SOME e)
    in place := true; (!given, raised) end
end
