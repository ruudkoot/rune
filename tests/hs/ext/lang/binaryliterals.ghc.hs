-- BinaryLiterals: GHC's testsuite, parser/should_run/BinaryLiterals1, its
-- boxed literals (the unboxed ones need MagicHash): `0b` and `0B` binary
-- literals of Integer, negated by 3.4's `-`, and one of 128 digits.
-- GHC 9.4.7 prints the same.
module Main (main) where

main :: IO ()
main =
  print [ 0b0, 0b1, 0b10, 0b11, 0b100, 0B101, 0B110, 0B111 :: Integer
        , -0b0, -0b1, -0b10, -0b11, -0b100, -0b101, -0b110, -0b111
        , 0b11111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111
        , -0b11111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111
        ]
