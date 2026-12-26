(* Names as a word each, and their parts once each.

   **The word**, from its lowest bit:

       bits 0-28   the last part: a place in `parts`, or a number
       bits 29-57  the name before it
       bits 58-59  what the part is: 0 a string, 1 a number below 2^29, 2 a
                   larger one, whose digits are in `parts`, 3 none

   There is one word for a name, so two names are equal exactly when their words
   are. An environment has many times more names than it has parts: of the
   42,433 of Lean's `Init` that end in a string there are 7,300 such parts.

   Implements: NAMES *)
structure Names :> NAMES =
struct
  type name = word

  datatype view =
      Anonymous
    | Str of name * string
    | Num of name * IntInf.int

  type names =
    {words : WordChunks.chunks, used : int ref, index : PlaceIndex.index,
     parts : string DynArray.t, places : PlaceIndex.index}

  (* A field holds less than 2^29. *)
  val most = 536870911

  fun pack (what, before', part) = what * (0wx20000000 * 0wx20000000) + before' * 0wx20000000 + part

  val anonymous : name = 0w0

  (* The name of a word. *)
  fun intern ({words, used, index, ...} : names, w) =
    let
      val h = PlaceIndex.spread w
      val x = PlaceIndex.find (index, h, fn x => WordChunks.get (words, x) = w)
    in
      if PlaceIndex.isPlace x then x
      else
        let val n = Word.fromInt (!used)
        in
          if !used >= most then raise Size else ();
          WordChunks.put (words, n, w);
          PlaceIndex.enter (index, x, h, n);
          used := !used + 1;
          n
        end
    end

  fun new () =
    let
      val t = {words = WordChunks.new (), used = ref 0, index = PlaceIndex.new (),
               parts = DynArray.new (0, ""), places = PlaceIndex.new ()}
    in
      ignore (intern (t, pack (0w3, 0w0, 0w0))); t
    end

  (* The place of a string in `parts`. There are no more parts than names. *)
  fun place ({parts, places, ...} : names, s) =
    let
      val h = PlaceIndex.spread (Word.fromLarge (Word32.toLarge (Hash.string s)))
      val x = PlaceIndex.find (places, h, fn x => DynArray.sub (parts, Word.toIntX x) = s)
    in
      if PlaceIndex.isPlace x then x
      else
        let val n = Word.fromInt (DynArray.length parts)
        in DynArray.push (parts, s); PlaceIndex.enter (places, x, h, n); n
        end
    end

  fun str (t, n, s) = intern (t, pack (0w0, n, place (t, s)))

  fun num (t, n, i) =
    if IntInf.< (i, IntInf.fromInt 0) then raise Domain
    else if IntInf.< (i, IntInf.fromInt most) then intern (t, pack (0w1, n, Word.fromLargeInt i))
    else intern (t, pack (0w2, n, place (t, IntInf.toString i)))

  fun view ({words, parts, ...} : names, n) =
    let
      val w = WordChunks.get (words, n)
      val part = Word.andb (w, 0wx1FFFFFFF)
      val before' = Word.andb (Word.div (w, 0wx20000000), 0wx1FFFFFFF)
      fun text () = DynArray.sub (parts, Word.toIntX part)
    in
      case Word.toIntX (Word.div (w, 0wx20000000 * 0wx20000000)) of
        0 => Str (before', text ())
      | 1 => Num (before', Word.toLargeInt part)
      | 2 => Num (before', valOf (IntInf.fromString (text ())))
      | _ => Anonymous
    end

  fun size ({used, ...} : names) = !used

  fun number n = Word.toIntX n

  fun nth (t, i) = if 0 <= i andalso i < size t then Word.fromInt i else raise Subscript

  fun plain c = Char.isAlphaNum c orelse c = #"_" orelse c = #"'" orelse Char.ord c > 127

  fun part s =
    if s <> "" andalso not (Char.isDigit (String.sub (s, 0))) andalso CharVector.all plain s then s
    else "\194\171" ^ s ^ "\194\187"

  fun toString (t, n) =
    let
      (* The parts before those of `rest`. *)
      fun parts (n, rest) =
        case view (t, n) of
          Anonymous => rest
        | Str (m, s) => parts (m, part s :: rest)
        | Num (m, i) => parts (m, IntInf.toString i :: rest)
    in
      if n = anonymous then "[anonymous]" else String.concatWith "." (parts (n, []))
    end
end
