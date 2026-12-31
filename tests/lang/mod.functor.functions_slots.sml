(* What the slots of a structure's record hold, each at its own type
   (docs/ir.md, Functors compiled once): polymorphic values, whole and at an
   instance where the parameter's signature asks for a less general one, of
   a structure made for the application (Whole) and of a parameter given on
   to another functor (Both, twice, and Given); a value of a type that its
   scheme's variable drops out of (Empty); constructors, a primitive and an
   exception given as values; and a virtual structure's and a virtual
   functor's, whose slots are set from their record. *)
fun p s = print (s ^ "\n")
signature POLY = sig
  val id : 'a -> 'a
  val swap : 'a * 'b -> 'b * 'a
  val none : 'a option
  structure S : sig val empty : 'a list val cons : 'a * 'a list -> 'a list structure D : sig val k : 'a -> 'b -> 'a end end
end
signature MONO = sig
  val id : int -> int
  val swap : int * 'b -> 'b * int
  val none : string option
  structure S : sig val empty : int list val cons : int * int list -> int list structure D : sig val k : 'a -> int -> 'a end end
end
functor Mono (X : MONO) = struct
  val a = X.id 3
  val (s, n) = X.swap (a, "s")
  val l = X.S.cons (a, X.S.empty)
  structure D = X.S.D
  val k = D.k
  val none = X.none
  fun same x = X.S.D.k x 0
  val pairs = (X.swap (1, true), X.swap (2, #"c"))
end
functor Both (X : POLY) = struct structure R = Mono (X) structure Again = Mono (X) val both = (X.id 1, X.id "one") end
functor Given (X : POLY) = Both (X)
structure Arg = struct
  fun id x = x
  fun swap (a, b) = (b, a)
  val none = NONE
  structure S = struct val empty = [] fun cons (x, l) = x :: l structure D = struct fun k x _ = x end end
end
structure A = Both (Arg)
structure B = Given (Arg)
structure Whole = Mono (Arg)
(* 3 + 3 + 3 + 1 + 1 *)
val () = p (Int.toString (A.R.a + B.R.n + Whole.n + length A.R.l + length B.Again.l) ^ " " ^ A.R.s ^ " " ^ #2 B.both)
val () = p (A.R.same "k" ^ Int.toString (B.R.same 4) ^ " " ^ Bool.toString (#1 (#1 Whole.pairs)) ^ " " ^ str (#1 (#2 A.Again.pairs)))
val () = p (getOpt (A.R.none, "none") ^ " " ^ Whole.D.k "d" 1 ^ " " ^ Bool.toString (B.R.k true 2))

functor Empty (X : sig type 'a t val x : 'a t val show : 'a t -> string end) = struct val s = X.show X.x val y = X.x end
structure E1 = Empty (struct type 'a t = int val x = 7 val show = Int.toString end)
structure E2 = Empty (struct type 'a t = 'a list val x = [] fun show l = "list" ^ Int.toString (length l) end)
structure E3 = Empty (struct datatype 'a t = N | C of 'a val x = N fun show N = "N" | show (C _) = "C" end)
val () = p (E1.s ^ " " ^ E2.s ^ " " ^ E3.s ^ " " ^ Int.toString (E1.y + length (1 :: E2.y) + length ("a" :: E2.y)))

functor Cons (X : sig type t val A : t val B : int -> t val app : t -> int val abs : int -> int val order : order end) = struct
  val r = X.app X.A + X.app (X.B 5) + X.abs ~4
  fun f () = map X.B [1, 2]
  val order = X.order
end
structure C = Cons (struct datatype t = A | B of int fun app A = 100 | app (B n) = n val abs = Int.abs val order = LESS end)
val () = p (Int.toString C.r ^ " " ^ Int.toString (length (C.f ())) ^ " " ^ (case C.order of LESS => "less" | _ => "?"))

functor Exns (X : sig exception Bad of int exception None end) = struct
  fun f 0 = raise X.None | f n = raise X.Bad n
  fun g n = f n handle X.Bad k => k | X.None => ~1
  exception Mine = X.Bad
end
structure Given = struct exception Bad of int exception None = Empty end
structure X = Exns (Given)
val () = p (Int.toString (X.g 5) ^ " " ^ Int.toString (X.g 0) ^ " " ^ ((raise Given.Bad 9) handle X.Mine n => Int.toString n)
            ^ " " ^ ((hd []; "no") handle Given.None => "none"))

_export structure V : POLY = Arg
_export functor Twice (X : POLY) : sig val two : 'a -> 'a * 'a val n : int end = struct fun two x = X.swap (x, X.id x) val n = X.id 6 end
structure V = _virtual : POLY
functor Twice = _virtual (X : POLY) : sig val two : 'a -> 'a * 'a val n : int end
structure T = Twice (V)
val () = p (#1 (V.swap (V.id 1, V.S.D.k "v" ())) ^ getOpt (V.none, "none") ^ Int.toString (length (V.S.cons (T.n, V.S.empty)))
            ^ #2 (T.two "t") ^ Int.toString (#1 (T.two T.n)))
