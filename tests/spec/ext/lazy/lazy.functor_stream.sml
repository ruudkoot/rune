(* Laziness under a functor: a lazy datatype and a fun lazy producer in a
   functor body, instantiated twice.  The suspensions of one instance are
   independent of the other's, and each element is produced once. *)
signature ELEM =
  sig
    type t
    val show : t -> string
    val next : t -> t
  end

functor Stream (E : ELEM) =
  struct
    datatype lazy stream = Nil | Cons of E.t * stream
    fun lazy from x = (print ("from " ^ E.show x ^ "\n"); Cons (x, from (E.next x)))
    fun take 0 _ = []
      | take n s = case s of Nil => [] | Cons (x, xs) => x :: take (n - 1) xs
    fun showAll [] = "\n"
      | showAll (x :: xs) = E.show x ^ " " ^ showAll xs
  end

structure I = Stream (struct type t = int val show = Int.toString fun next n = n + 1 end)
structure S = Stream (struct type t = string fun show s = s fun next s = s ^ "a" end)

val is = I.from 1
val ss = S.from "a"
val _ = print "built\n"
val _ = print (I.showAll (I.take 3 is))
val _ = print (S.showAll (S.take 2 ss))
val _ = print (I.showAll (I.take 2 is))
