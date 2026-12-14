(* Total ordering, deterministic hashing, and formatting dictionaries,
   including IEEE-754 binary64 totalOrder via PackRealBig. *)
signature ORD_HASH =
sig
  type 'a t = {
    compare : 'a * 'a -> order,
    hash : 'a -> word,
    show : 'a -> string
  }

  exception NaNKey

  val equal : 'a t -> 'a * 'a -> bool
  val unit : unit t
  val bool : bool t
  val int : int t
  val int64 : Int64.int t
  val word : word t
  val char : char t
  val string : string t
  val realTotal : real t            (* -0.0 = +0.0; ~inf < finite < +inf < NaN *)
  val realStrict : real t           (* raises NaNKey on NaN; -0.0 = +0.0 *)
  val civilDate : CivilDate.t t
  val instant : DateTime.instant t
  val rational : Rational.t t

  val option : 'a t -> 'a option t
  val list : 'a t -> 'a list t
  val vector : 'a t -> 'a vector t
  val pair : 'a t * 'b t -> ('a * 'b) t
  val triple : 'a t * 'b t * 'c t -> ('a * 'b * 'c) t
  val contramap : ('b -> 'a) * ('b -> string) -> 'a t -> 'b t
  val desc : 'a t -> 'a t
  val descOn : ('b -> 'a) * 'a t -> ('b * 'b -> order)
  val chain : ('a * 'a -> order) list -> ('a * 'a -> order)
end
