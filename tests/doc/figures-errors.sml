(* Signature overview with two unnamed figures (missing slugs).

   Figure: First overview figure. `ov1 ()`

   Figure: Second overview figure. `ov2 ()` *)
signature FIGURES_ERRORS =
sig
  (* Invalid slugs.

     Figure (BadSlug): Uppercase slug. `s1 ()`

     Figure (bad_slug): Underscore slug. `s2 ()`

     Figure (bad slug): Space slug. `s3 ()`

     Figure (a/b): Slash slug. `s4 ()`

     Figure (a.b): Dot slug. `s5 ()`

     Figure (): Empty slug. `s6 ()` *)
  type slugs

  (* Figure:

         emptyCaption () *)
  type empty_cap

  (* Figure: `emptyInlineCaption ()` *)
  type empty_inline

  (* Figure: Caption without any code. *)
  type no_code

  (* Figure: Multiple `a` and `b` inline codes without a code block. *)
  type multi_inline

  (* Duplicate slugs and missing slug on a value.

     Figure (dup): First dup. `d1 ()`

     Figure (dup): Second dup. `d2 ()`

     Figure: Missing slug alongside named figures. `d3 ()` *)
  val multi : int -> int

  (* Prose block with two unnamed figures.

     Figure: Prose one. `p1 ()`

     Figure: Prose two. `p2 ()` *)

  (* Forbidden on constructors and record fields. *)
  datatype bad_parts =
      (* Figure: Forbidden on constructor. `c1 ()` *)
      ConA
    | ConB of {
        (* Figure: Forbidden on field. `f1 ()` *)
        x : int
      }

  (* Figure: Forbidden on include. `inc ()` *)
  include OTHER

  (* Figure: Forbidden on sharing. `shr ()` *)
  sharing type slugs = no_code
end

(* Structure with duplicate slug across before and after comments.

   Figure (same): Before structure. `st1 ()` *)
structure FigErr = struct
  (* Figure: Forbidden on declaration inside struct. `dec1 ()` *)
  val v = 1
end (* Figure (same): After structure. `st2 ()` *)

(* Figure: Forbidden on top-level declaration. `top1 ()` *)
val topDecl = 1

(* Figure: Forbidden on functor. `fn1 ()` *)
functor FigFn (X : sig end) = struct end
