{-# LANGUAGE Haskell2010, LambdaCase, TupleSections, BlockArguments, ParallelListComp #-}
{-# LANGUAGE PostfixOperators, NamedFieldPuns, ImportQualifiedPost #-}
module Main (main) where

import Char qualified as C

data P = P { x :: Int, y :: Int }

(!) :: Int -> Int
(!) n = product [1 .. n]

main :: IO ()
main = do
  let f = \case { 0 -> "zero"; _ -> "other" }
      g = \cases { a b | a > b -> a; _ b -> b }
      p = P {x = 2, y = 3}
      norm P {x, y} = x + y
  mapM_ putStrLn (map f [0, 1 :: Int])
  print (g 1 (2 :: Int), map (, 'z') "ab", [(a, b) | a <- "ab" | b <- [1 :: Int ..]])
  print (norm p, (4 !), map C.toUpper "up")
  mapM_ print do [1, 2 :: Int]
