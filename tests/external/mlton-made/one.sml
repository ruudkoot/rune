structure S = struct datatype t = A | B of t val x = B (B A) fun f A = A | f (B y) = f y end
val r = S.f S.x
