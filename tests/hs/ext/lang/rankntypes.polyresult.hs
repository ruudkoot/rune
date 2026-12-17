-- RankNTypes: a function whose result is a polymorphic value that is no
-- function, `Int -> forall a. Maybe a`, which Core to Mid makes a local
-- function of unit over the forall's variables called under a Let at a
-- scheme (the mid-proposals roadmap's D2 and M1): recursive, used at two
-- types, passed on, its result shared; and one whose value's code takes a
-- polymorphic local, so that Lift leaves it where it is and Simplify meets
-- the call at a scheme, which it does not put in place (D2's guard). GHC
-- 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}
module Main (main) where

nothing :: Int -> forall a. Maybe a
nothing n = if n > 0 then Nothing else nothing (n + 1)

pair :: Int -> forall a. [a]
pair n = replicate n undefined `seq` []

apply :: (Int -> forall a. Maybe a) -> (Maybe Int, Maybe Bool)
apply h = (h 3, h 4)

outer :: Int -> Int -> forall a. [a]
outer m = let e = replicate 0 undefined in \n -> if n > m then e else reverse e

main :: IO ()
main = do
  print (nothing 1 :: Maybe Int)
  print (nothing (-2) :: Maybe Bool)
  print (apply nothing)
  print (length (pair 5 :: [Char]), length (pair 0 :: [Int]))
  print (outer 1 2 :: [Int], outer 3 2 :: [Bool])
  print (length (outer 5 1 :: String))
