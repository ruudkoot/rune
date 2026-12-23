(* Malformed and misplaced `Equivalents:` paragraphs: each is an error. *)
signature BASE =
sig
  type t
end

signature EQ_ERRORS =
sig
  (* Equivalents: PARI/GP gcd without backquotes. *)
  val unquoted : int -> int

  (* Equivalents: *)
  type empty_body

  (* Equivalents (PARI): `gcd`. *)
  type with_modifier

  datatype tree =
      Leaf (* Equivalents: `0`. *)
    | Node of tree * tree

  val record : {x : int, (* Equivalents: `x`. *)
                y : int} -> int

  (* Standalone prose inside a signature.

     Equivalents: `prose_eq`. *)

  structure A : BASE
  structure B : BASE

  (* Equivalents: `sharing_eq`. *)
  sharing type A.t = B.t

  (* Equivalents: `include_eq`. *)
  include BASE
end
