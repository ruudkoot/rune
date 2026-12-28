(* Used by a fiber of uses.in: a file that uses another, and then its names *)
val outerFirst = 20;
use "tests/repl/together/inner.sml";
val outer = outerFirst + inner;
