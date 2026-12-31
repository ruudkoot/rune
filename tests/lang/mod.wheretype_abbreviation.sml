(* rules 64 and 78: an abbreviation of a flexible type stands for that type
   in where type and sharing; and a datatype specified over a flexible type
   keeps the equality it has there (rule 71), whatever the type is later *)
signature A = sig type a type b = a val x : b end where type b = int
signature B = sig type a type b = a type c sharing type b = c val x : a val f : c -> string end
signature C = sig structure X : sig type a type b = a end structure Y : sig type a type b end sharing X = Y val x : X.a val f : Y.b -> string end
signature D = sig type t datatype d = D of t end where type t = int
signature E = sig type t datatype d = D of t eqtype u sharing type t = u end
signature F = sig type t structure X : sig datatype d = D of t end end where type t = int
structure A : A = struct type a = int type b = a val x = 1 end
structure B : B = struct type a = int type b = a type c = a val x = 2 val f = Int.toString end
structure C : C = struct structure X = struct type a = int type b = a end structure Y = X val x = 3 val f = Int.toString end
structure D : D = struct type t = int datatype d = D of t end
structure E : E = struct type t = int datatype d = D of t type u = t end
structure F : F = struct type t = int structure X = struct datatype d = D of t end end
val () = print (Int.toString (A.x + 1) ^ B.f B.x ^ C.f C.x
                ^ Int.toString (case (D.D 4, E.D 5, F.X.D 6) of (D.D a, E.D b, F.X.D c) => a + b + c) ^ "\n")
