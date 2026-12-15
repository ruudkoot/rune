{-# LANGUAGE Haskell2010, BangPatterns, StrictData #-}
module Main (main) where

data T = T Int ~Int
data I = !Int :* ~Int

(!) :: [a] -> Int -> a
xs ! n = xs !! n

f :: Int -> Int -> Int
f !a b = let !c = a + b in c

main :: IO ()
main = do
  !x <- return (1 :: Int)
  print (f x 2, (\ !y -> y) 'c', "abc"!1, [3 :: Int] ! 0)
  case T 4 5 of T !p _ -> print p
  case 6 :* 7 of !(l :* _) -> print l
