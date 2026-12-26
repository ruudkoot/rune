(* The container of a .vo: a header, segments of bytes each with its digest, and
   at the end the list of them. The numbers in it are written with the highest
   byte first. It is that of Rocq's lib/objFile.ml.

     magic      4 bytes, `Coq!`
     version    4 bytes
     where      8 bytes: the place of the list
     ...        the bytes of each segment, and then their digest, 16 bytes
     list       4 bytes: how many; and for each segment the length of its name
                in 4 bytes, the name, its place and its length without the digest
                in 8 bytes each, and the digest *)
structure RocqSegments =
struct
  type segment = {name : string, start : int, length : int, digest : string}

  fun bad why = Verdict.reject why

  (* The number in the `k` bytes from `at` on, which is a place in the text or a
     length. *)
  fun number (text, at, k) =
    let
      val size = String.size text
      fun go (i, n) =
        if i = k then n
        else if n > size then bad "it is cut short, or a length in it is wrong"
        else go (i + 1, n * 256 + Char.ord (String.sub (text, at + i)))
    in
      if at < 0 orelse at > size - k then bad "it is cut short" else go (0, 0)
    end

  fun piece (text, at, k) =
    if at < 0 orelse k < 0 orelse k > String.size text - at then bad "it is cut short"
    else String.substring (text, at, k)

  (* The segments of every .vo, in the order in which the list has them. *)
  val known = ["library", "opaques", "summary", "vmlibrary"]

  (* The segments of a file, by its list. They fill the file from the header to
     the list, in any order, each followed by the digest that the list has. *)
  fun segments text =
    let
      val list = number (text, 8, 8)
      val count = number (text, list, 4)
      fun has name = List.exists (fn {name = other, ...} : segment => other = name)
      fun go (0, at, done) =
            if at <> String.size text then bad "it has bytes after the list of its segments" else rev done
        | go (k, at, done) =
            let
              val size = number (text, at, 4)
              val name = piece (text, at + 4, size)
              val at = at + 4 + size
              val start = number (text, at, 8)
              val length = number (text, at + 8, 8)
              val digest = piece (text, at + 16, 16)
            in
              if has name done then bad ("it has two segments " ^ name)
              else if not (List.exists (fn x => x = name) known)
              then Verdict.decline ("its segment " ^ String.toString name ^ ", which is not known here")
              else if piece (text, start + length, 16) <> digest
              then bad ("its segment " ^ name ^ " has one digest at its end and another in the list")
              else go (k - 1, at + 32, {name = name, start = start, length = length, digest = digest} :: done)
            end
      val all = go (count, list + 4, [])
      (* Whether the rest of them fill the file from `at` on. *)
      fun filled (at, []) = at = list
        | filled (at, rest) =
            case List.partition (fn {start, ...} : segment => start = at) rest of
              ([{length, ...}], rest) => filled (at + length + 16, rest)
            | _ => false
    in
      if filled (16, all) then all else bad "its segments leave out bytes of it, or share some"
    end

  (* Refuses the bytes of a segment whose digest is another. *)
  fun verify (name, bytes, digest) =
    if Byte.bytesToString (Md5.digestString bytes) = digest then ()
    else bad ("its segment " ^ name ^ " is damaged: its digest is not that of its bytes")

  fun find (segments, name) =
    case List.find (fn {name = other, ...} : segment => other = name) segments of
      SOME s => s
    | NONE => bad ("it has no segment " ^ name)
end
