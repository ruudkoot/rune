-- NondecreasingIndentation on, then off, by -X: the last step wins, and the
-- `do` block opening at the column of the alternatives is empty, `{}`.
module Main (main) where

main :: IO ()
main = case () of
  () -> do
  print (1 :: Int)
