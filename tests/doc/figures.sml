(* A signature overview with a multi-line figure.

   Figure: Overview figure with blank line inside the code block.

       let
         val x = 1

       in
         x + 1
       end

   Unrelated prose after the figure.

       val standalone = 42 *)
signature FIGURES =
sig
  (* ---- Types ---- *)

  (* Type `t` with a block figure.

     Figure: Block figure on a type entry.

         plotType () *)
  type t

  (* Equality type `u` with an inline figure.

     Figure: Inline figure on an eqtype entry. `plotEq ()` *)
  eqtype u

  (* Datatype `d` with a block figure.

     Figure: Block figure on a datatype entry.

         plotData () *)
  datatype d = A | B

  (* Exception `Bad` with an inline figure.

     Figure: Inline figure on an exception entry. `plotExn ()` *)
  exception Bad

  (* ---- Values ---- *)

  (* First standalone prose block with an unnamed figure.

     Figure: First prose figure. `prose1 ()` *)

  (* Second standalone prose block with an unnamed figure.

     Figure: Second prose figure. `prose2 ()` *)

  (* `wave x` plots two curves.

     Figure (sine): Sine curve of `sin x` with inline code in caption.

         plotSine ()

     Figure (cosine): Cosine curve inline. `plotCos ()`

     Standalone code after the figures:

         val notConsumed = 0

     Example: `1 = 1` *)
  val wave : real -> t

  (* Substructure `Sub` with a figure.

     Figure: Substructure figure. `plotSub ()` *)
  structure Sub :
  sig
    (* `inner x` has a figure.

       Figure: Value inside substructure. `plotInner ()` *)
    val inner : int -> int
  end
end

(* Top-level structure with two named figures.

   Implements: FIGURES

   Figure (overview-a): First structure figure.

       strFigA ()

   Figure (overview-b): Second structure figure. `strFigB ()` *)
structure Fig =
struct
  type t = int
  type u = int
  datatype d = A | B
  exception Bad
  fun wave _ = 0

  (* Nested structure with one unnamed figure.

     Figure: Nested structure figure. `nestedFig ()` *)
  structure Sub =
  struct
    fun inner x = x
  end
end
