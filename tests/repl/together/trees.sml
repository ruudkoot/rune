(* Used by a fiber of uses.in: a type of its own under names that shapes.sml
   has too *)
datatype 'a tree = Leaf | Node of 'a tree * 'a * 'a tree;
fun insert (x : int, Leaf) = Node (Leaf, x, Leaf)
  | insert (x, t as Node (l, y, r)) = if x < y then Node (insert (x, l), y, r) else if y < x then Node (l, y, insert (x, r)) else t;
fun fold f z Leaf = z | fold f z (Node (l, x, r)) = fold f (f (x, fold f z l)) r;
structure Trees = struct datatype t = Square of int tree val made = Square (List.foldl insert Leaf [5, 2, 8, 1, 9, 3]) end;
val trees = case Trees.made of Trees.Square t => fold op:: [] t;
fun sum t = fold op+ 0 t;
val sums = case Trees.made of Trees.Square t => sum t;
val folded = fold (fn (x, s) => s ^ Int.toString x) "" (insert (7, insert (6, Leaf)));
