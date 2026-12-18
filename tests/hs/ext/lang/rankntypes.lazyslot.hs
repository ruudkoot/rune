-- RankNTypes: a lazy slot whose type has a forall in it, a suspension of a
-- function of a polytype's argument, which Mid takes since it is
-- impredicative (the mid-proposals roadmap's D1 and M1): a rank-3
-- argument of a recursive function, shared, passed on and never forced; a
-- constructor's field of rank 3; a class method of rank 2, which its
-- dictionary holds lazily, defined by one instance and left out by another
-- (rhc's error at the method's polytype, GHC's tc161), each where the
-- simplifier at -O2 cannot take the suspension away. GHC 9.4.7 prints the
-- same.
{-# LANGUAGE RankNTypes #-}
module Main (main) where

rank3 :: ((forall a. a -> a) -> Int) -> Int
rank3 k = k id

loop :: Int -> ((forall a. a -> a) -> Int) -> Int
loop 0 k = k id
loop n k = 1 + loop (n - 1) k

twice :: ((forall a. a -> a) -> Int) -> [Int]
twice k = [rank3 k, loop 3 k]

lazyArg :: Int -> ((forall a. a -> a) -> Int) -> Int
lazyArg n k = if n > 0 then n else rank3 k

data R = R (forall r. ((forall a. a -> a) -> r) -> r)

runR :: R -> (Int, Bool)
runR (R g) = (g (\f -> f 3), g (\f -> f True))

class Foo a where
  op :: (forall b. b -> b) -> a -> a

instance Foo Int where
  op f x = f x + length (f "ab")

instance Foo Bool

main :: IO ()
main = do
  print (rank3 (\f -> f 4 + length (f "ab")))
  print (twice (\f -> f 10))
  print (lazyArg 7 (\_ -> error "never forced"))
  print (lazyArg 0 (\f -> length (f [True, False])))
  print (loop 5 (\f -> f 2))
  print (runR (R (\k -> k id)))
  print (op id (3 :: Int))
  print (length [op id True])
