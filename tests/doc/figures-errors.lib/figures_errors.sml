(* Library testing figure elaboration errors and AST determinism/purity lint.

   Area: Graphics *)
signature FIGURES_ERR =
sig
  (* A base type for testing figure checks.

     Figure (bad-type): Wrong return type (int instead of Draw.scene). `42`

     Figure (unbound): Unbound identifier. `noSuchFunction ()`

     Figure (seeded-ok): Deterministic Random.fromSeed is allowed.

         let
           val g = Random.fromSeed 0w7
           val (x, _) = Random.int (1, 10) g
         in
           {widthPt = Real.fromInt x + 10.0, heightPt = 20.0, background = SOME Color.white, root = Draw.Empty}
         end *)
  type t

  (* `probe x` tests all forbidden non-deterministic APIs.

     Figure (sys-fonts): Forbidden FontBook.withSystemFonts.

         let
           val _ = FontBook.withSystemFonts ()
         in
           {widthPt = 20.0, heightPt = 20.0, background = SOME Color.white, root = Draw.Empty}
         end

     Figure (add-dir): Forbidden FontBook.addDirectory.

         let
           val _ = FontBook.addDirectory (FontBook.default (), "/tmp")
         in
           {widthPt = 20.0, heightPt = 20.0, background = SOME Color.white, root = Draw.Empty}
         end

     Figure (entropy): Forbidden Random.fromEntropy.

         let
           val _ = Random.fromEntropy ()
         in
           {widthPt = 20.0, heightPt = 20.0, background = SOME Color.white, root = Draw.Empty}
         end

     Figure (time-now): Forbidden Time.now.

         let
           val _ = Time.now ()
         in
           {widthPt = 20.0, heightPt = 20.0, background = SOME Color.white, root = Draw.Empty}
         end

     Figure (date-local): Forbidden Date.fromTimeLocal.

         let
           val _ = Date.fromTimeLocal (Time.fromSeconds 0)
         in
           {widthPt = 20.0, heightPt = 20.0, background = SOME Color.white, root = Draw.Empty}
         end

     Figure (getenv): Forbidden OS.Process.getEnv.

         let
           val _ = OS.Process.getEnv "HOME"
         in
           {widthPt = 20.0, heightPt = 20.0, background = SOME Color.white, root = Draw.Empty}
         end

     Figure (open-time): Forbidden Time.now via open Time.

         let
           open Time
           val _ = now ()
         in
           {widthPt = 20.0, heightPt = 20.0, background = SOME Color.white, root = Draw.Empty}
         end

     Figure (alias-sysfonts): Forbidden FontBook.withSystemFonts via local alias.

         let
           val f = FontBook.withSystemFonts
           val _ = f ()
         in
           {widthPt = 20.0, heightPt = 20.0, background = SOME Color.white, root = Draw.Empty}
         end *)
  val probe : t -> t
end

(* Implementation of `FIGURES_ERR`.

   Implements: FIGURES_ERR *)
structure FiguresErr : FIGURES_ERR =
struct
  type t = int
  fun probe x = x
end
