(* ITU-T T.4 Tables 1 & 2 Huffman code tables, 2D mode codes, decode tries,
   and 256-entry FillOrder bit-reversal table for Ccitt. *)
structure CcittTables =
struct
  type code = {bits : int, len : int}

  type trie = {
    left : int vector,
    right : int vector,
    value : int vector
  }

  fun parseCode s =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then {bits = acc, len = n}
        else
          let val bit = if String.sub (s, i) = #"1" then 1 else 0
          in go (i + 1, acc * 2 + bit) end
    in
      go (0, 0)
    end

  val whiteTermStrs = [
    "00110101", "000111", "0111", "1000", "1011", "1100", "1110", "1111",
    "10011", "10100", "00111", "01000", "001000", "000011", "110100", "110101",
    "101010", "101011", "0100111", "0001100", "0001000", "0010111", "0000011", "0000100",
    "0101000", "0101011", "0010011", "0100100", "0011000", "00000010", "00000011", "00011010",
    "00011011", "00010010", "00010011", "00010100", "00010101", "00010110", "00010111", "00101000",
    "00101001", "00101010", "00101011", "00101100", "00101101", "00000100", "00000101", "00001010",
    "00001011", "01010010", "01010011", "01010100", "01010101", "00100100", "00100101", "01011000",
    "01011001", "01011010", "01011011", "01001010", "01001011", "00110010", "00110011", "00110100"
  ]

  val whiteMakeupStrs = [
    "11011", "10010", "010111", "0110111", "00110110", "00110111", "01100100", "01100101",
    "01101000", "01100111", "011001100", "011001101", "011010010", "011010011", "011010100", "011010101",
    "011010110", "011010111", "011011000", "011011001", "011011010", "011011011", "010011000", "010011001",
    "010011010", "011000", "010011011"
  ]

  val blackTermStrs = [
    "0000110111", "010", "11", "10", "011", "0011", "0010", "00011",
    "000101", "000100", "0000100", "0000101", "0000111", "00000100", "00000111", "000011000",
    "0000010111", "0000011000", "0000001000", "00001100111", "00001101000", "00001101100", "00000110111", "00000101000",
    "00000010111", "00000011000", "000011001010", "000011001011", "000011001100", "000011001101", "000001101000", "000001101001",
    "000001101010", "000001101011", "000011010010", "000011010011", "000011010100", "000011010101", "000011010110", "000011010111",
    "000001101100", "000001101101", "000011011010", "000011011011", "000001010100", "000001010101", "000001010110", "000001010111",
    "000001100100", "000001100101", "000001010010", "000001010011", "000000100100", "000000110111", "000000111000", "000000100111",
    "000000101000", "000001011000", "000001011001", "000000101011", "000000101100", "000001011010", "000001100110", "000001100111"
  ]

  val blackMakeupStrs = [
    "0000001111", "000011001000", "000011001001", "000001011011", "000000110011", "000000110100", "000000110101", "0000001101100",
    "0000001101101", "0000001001010", "0000001001011", "0000001001100", "0000001001101", "0000001110010", "0000001110011", "0000001110100",
    "0000001110101", "0000001110110", "0000001110111", "0000001010010", "0000001010011", "0000001010100", "0000001010101", "0000001011010",
    "0000001011011", "0000001100100", "0000001100101"
  ]

  val extMakeupStrs = [
    "00000001000", "00000001100", "00000001101", "000000010010", "000000010011", "000000010100", "000000010101",
    "000000010110", "000000010111", "000000011100", "000000011101", "000000011110", "000000011111"
  ]

  val whiteTerm : code vector = Vector.fromList (List.map parseCode whiteTermStrs)
  val whiteMakeup : code vector = Vector.fromList (List.map parseCode (whiteMakeupStrs @ extMakeupStrs))
  val blackTerm : code vector = Vector.fromList (List.map parseCode blackTermStrs)
  val blackMakeup : code vector = Vector.fromList (List.map parseCode (blackMakeupStrs @ extMakeupStrs))

  val eolCode : code = {bits = 1, len = 12}

  val modePass : code = {bits = 1, len = 4}   (* 0001 *)
  val modeHoriz : code = {bits = 1, len = 3}  (* 001 *)
  val modeV0 : code = {bits = 1, len = 1}     (* 1 *)
  val modeVR1 : code = {bits = 3, len = 3}    (* 011 *)
  val modeVR2 : code = {bits = 3, len = 6}    (* 000011 *)
  val modeVR3 : code = {bits = 3, len = 7}    (* 0000011 *)
  val modeVL1 : code = {bits = 2, len = 3}    (* 010 *)
  val modeVL2 : code = {bits = 2, len = 6}    (* 000010 *)
  val modeVL3 : code = {bits = 2, len = 7}    (* 0000010 *)

  val symPass = 0
  val symHoriz = 1
  val symV0 = 2
  val symVR1 = 3
  val symVR2 = 4
  val symVR3 = 5
  val symVL1 = 6
  val symVL2 = 7
  val symVL3 = 8
  val symUncomp = 9

  val valInternal = ~1
  val valEol = ~2

  (* Build a flat binary trie from (bitString, symbol) pairs and attach the
     0{11,}1 EOL recognizer (with self-loop on fill zeros at depth 11). *)
  fun buildTrie entries =
    let
      val maxNodes = 1024
      val left = Array.array (maxNodes, ~1)
      val right = Array.array (maxNodes, ~1)
      val value = Array.array (maxNodes, valInternal)
      val count = ref 1

      fun allocNode () =
        let val id = !count
        in count := id + 1; id end

      fun step (node, isOne) =
        let
          val arr = if isOne then right else left
          val cur = Array.sub (arr, node)
        in
          if cur >= 0 then cur
          else
            let val child = allocNode ()
            in Array.update (arr, node, child); child end
        end

      fun insert (s, sym) =
        let
          val n = String.size s
          fun walk (i, node) =
            if i >= n then Array.update (value, node, sym)
            else walk (i + 1, step (node, String.sub (s, i) = #"1"))
        in
          walk (0, 0)
        end

      val () = List.app insert entries

      (* Attach EOL: 11+ zeros followed by 1 -> valEol *)
      fun walkZeros (0, node) = node
        | walkZeros (k, node) = walkZeros (k - 1, step (node, false))
      val z11 = walkZeros (11, 0)
      val eolLeaf = allocNode ()
      val () = Array.update (value, eolLeaf, valEol)
      val () = Array.update (left, z11, z11)
      val () = Array.update (right, z11, eolLeaf)

      val nNodes = !count
    in
      {
        left = Vector.tabulate (nNodes, fn i => Array.sub (left, i)),
        right = Vector.tabulate (nNodes, fn i => Array.sub (right, i)),
        value = Vector.tabulate (nNodes, fn i => Array.sub (value, i))
      }
    end

  fun indexedEntries (base, step, strs) =
    let
      fun go (_, [], acc) = List.rev acc
        | go (k, s :: ss, acc) = go (k + step, ss, (s, k) :: acc)
    in
      go (base, strs, [])
    end

  val whiteTrie : trie =
    buildTrie (
      indexedEntries (0, 1, whiteTermStrs) @
      indexedEntries (64, 64, whiteMakeupStrs @ extMakeupStrs)
    )

  val blackTrie : trie =
    buildTrie (
      indexedEntries (0, 1, blackTermStrs) @
      indexedEntries (64, 64, blackMakeupStrs @ extMakeupStrs)
    )

  val mode2DTrie : trie =
    buildTrie [
      ("0001", symPass),
      ("001", symHoriz),
      ("1", symV0),
      ("011", symVR1),
      ("000011", symVR2),
      ("0000011", symVR3),
      ("010", symVL1),
      ("000010", symVL2),
      ("0000010", symVL3),
      ("0000001", symUncomp)
    ]

  fun revByte8 b =
    let
      fun go (0, _, acc) = acc
        | go (k, x, acc) = go (k - 1, x div 2, acc * 2 + (x mod 2))
    in
      Word8.fromInt (go (8, b, 0))
    end

  val bitRev : Word8Vector.vector = Word8Vector.tabulate (256, revByte8)
end
