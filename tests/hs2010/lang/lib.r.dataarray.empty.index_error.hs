-- Report 16.1: indexing an empty array is an error.
module Main (main) where

import Data.Array as Array

main :: IO ()
main = do
  putStrLn "before"
  print ((array (2, 1) [] :: Array Int Char) ! 1)
