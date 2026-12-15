{-# LANGUAGE Haskell2010, NoNondecreasingIndentation #-}
-- NondecreasingIndentation on by -X, off by the header, the last step: the
-- `do` block opens at the column of the alternatives, so it is empty, `{}`.
module Main (main) where

main :: IO ()
main = case () of
  () -> do
  print (1 :: Int)
