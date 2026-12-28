(* Used by a fiber of uses.in while others use the files beside this one:
   what each kind of declaration leaves in the session *)
datatype shape = Square of int | Oblong of int * int | Pile of shape list
exception Flat of shape;
infix 6 beside
fun a beside b = Pile [a, b];
fun area (Square n) = n * n
  | area (Oblong (_, 0)) = raise Flat (Oblong (3, 1))
  | area (Oblong (m, n)) = m * n
  | area (Pile ss) = List.foldl (fn (s, n) => n + area s) 0 ss;
signature SHAPES = sig type t val all : t list val size : t -> int end;
structure Shapes : SHAPES = struct type t = shape val all = [Square 2, Oblong (2, 3), Square 3 beside Square 4] val size = area end;
functor Sizes (S : SHAPES) = struct val sizes = List.map S.size S.all val total = List.foldl op+ 0 sizes end;
structure ShapeSizes = Sizes (Shapes);
val shapes = ShapeSizes.total;
val flat = area (Oblong (7, 0)) handle Flat s => area (s beside Square 1);
