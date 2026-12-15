-- NondecreasingIndentation off (D36's probe, X1's nondecr.hs): the `do`'s
-- block opens at the column of the enclosing `case` alternatives, so 9.3
-- makes it empty, `{}`, and a `do` block may not be empty.
-- GHC 9.4.7 refuses it too, in Haskell2010 mode.
module Main (main) where

main :: IO ()
main = case () of
  () -> do
  print 1
