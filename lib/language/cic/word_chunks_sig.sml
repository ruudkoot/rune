(* A column of words that grows without moving: chunks of 16,384 words, and an
   array that says where each is. It has no more than a chunk to spare, where an
   array that doubles has up to half of itself, and holds the old one beside the
   new one while it copies.

   How many words are in it, its owner knows. A place is a word, since that is
   what the columns of this library say of each other.

   Area: Compiler and languages *)
signature WORD_CHUNKS =
sig
  (* A column. *)
  type chunks

  (* `new ()` is a column without storage. *)
  val new : unit -> chunks

  (* `get (c, i)` is the word at the place `i`, which was put there. *)
  val get : chunks * word -> word

  (* `put (c, i, w)` puts `w` at the place `i`, one after the last or one that
     has a word already. What comes after `i` is then no longer in the column.

     Raises: `Size` where there is no memory for another chunk. *)
  val put : chunks * word * word -> unit
end
