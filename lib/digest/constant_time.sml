(* ConstantTime: constant-time byte-sequence equality.

   Implements: CONSTANT_TIME *)
structure ConstantTime :> CONSTANT_TIME =
struct
  fun equal (a : string, b : string) : bool =
    let
      val n = String.size a
    in
      n = String.size b
      andalso
        let
          fun go (i, acc) =
            if i = n then acc = 0w0
            else
              let
                val x = Word.fromInt (Char.ord (String.sub (a, i)))
                val y = Word.fromInt (Char.ord (String.sub (b, i)))
              in
                go (i + 1, Word.orb (acc, Word.xorb (x, y)))
              end
        in
          go (0, 0w0)
        end
    end

  fun equalBytes (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
    in
      n = Word8Vector.length b
      andalso
        let
          fun go (i, acc) =
            if i = n then acc = 0w0
            else
              let
                val x = Word8Vector.sub (a, i)
                val y = Word8Vector.sub (b, i)
              in
                go (i + 1, Word8.orb (acc, Word8.xorb (x, y)))
              end
        in
          go (0, 0w0)
        end
    end
end
