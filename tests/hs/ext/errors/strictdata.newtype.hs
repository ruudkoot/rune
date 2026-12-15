-- A newtype's field takes no mark, `~` no more than `!`.
-- GHC 9.4.7 refuses it too: "A newtype constructor cannot have a
-- strictness annotation".
module Main (main) where

newtype N = N ~Int

main :: IO ()
main = case N 1 of N n -> print n
