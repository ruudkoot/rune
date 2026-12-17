-- Without StrictData a field cannot be marked lazy (4.2.1's `!` alone).
-- GHC 9.4.7 refuses it too: "Lazy annotation (~) without StrictData".
module Main (main) where

data T = T ~Int

main :: IO ()
main = case T 1 of T n -> print n
