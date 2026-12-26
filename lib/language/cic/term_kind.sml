(* The kinds of node a term is made of. *)
structure TermKind : TERM_KIND =
struct
  datatype kind =
      Var | Named | Sort | Const | Ind | Con | App | Apps | Lam | Pi | Let | Proj
    | Cast | Case | Fix | CoFix | Array | Nat | Int | Float | Str | Bytes

  val all =
    [Var, Named, Sort, Const, Ind, Con, App, Apps, Lam, Pi, Let, Proj,
     Cast, Case, Fix, CoFix, Array, Nat, Int, Float, Str, Bytes]

  fun toString k =
    case k of
      Var => "var"
    | Named => "named"
    | Sort => "sort"
    | Const => "const"
    | Ind => "ind"
    | Con => "con"
    | App => "app"
    | Apps => "apps"
    | Lam => "lam"
    | Pi => "pi"
    | Let => "let"
    | Proj => "proj"
    | Cast => "cast"
    | Case => "case"
    | Fix => "fix"
    | CoFix => "cofix"
    | Array => "array"
    | Nat => "nat"
    | Int => "int"
    | Float => "float"
    | Str => "str"
    | Bytes => "bytes"
end
