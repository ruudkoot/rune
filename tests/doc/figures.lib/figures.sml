(* A small library without `requires draw` whose doc comments embed figures.

   Area: Graphics

   Figure (overview): Minimal empty canvas with explicit `FontBook.default ()` and white background.

       let
         val _ = FontBook.default ()
       in
         {widthPt = 40.0, heightPt = 30.0, background = SOME Color.white, root = Draw.Empty}
       end *)
signature FIGURES_DOC =
sig
  (* Box dimensions in points. *)
  type box = {w : real, h : real}

  (* `makeBox (w, h)` creates a box of dimensions `(w, h)`.

     Figure: Deterministic seeded rectangle figure.

         let
           val b = makeBox (20.0, 10.0)
           val g = Random.fromSeed 0w42
           val (r, _) = Random.int (0, 255) g
           val c = Color.fromRgb8 (r, 128, 200)
         in
           {widthPt = 60.0, heightPt = 40.0,
            background = SOME Color.white,
            root = Draw.Fill {
              contours = DrawPath.rect {minX = 5.0, minY = 5.0, maxX = 5.0 + #w b, maxY = 5.0 + #h b},
              rule = Draw.NonZero,
              paint = Draw.Solid c}}
         end *)
  val makeBox : real * real -> box
end

(* Implementation of `FIGURES_DOC`.

   Implements: FIGURES_DOC

   Figure: Structure-level figure using makeBox. `let val b = makeBox (12.0, 12.0) in {widthPt = 30.0, heightPt = 30.0, background = SOME Color.white, root = Draw.Fill {contours = DrawPath.rect {minX = 4.0, minY = 4.0, maxX = 4.0 + #w b, maxY = 4.0 + #h b}, rule = Draw.NonZero, paint = Draw.Solid Color.black}} end` *)
structure FiguresDoc : FIGURES_DOC =
struct
  type box = {w : real, h : real}
  fun makeBox (w, h) = {w = w, h = h}
end
