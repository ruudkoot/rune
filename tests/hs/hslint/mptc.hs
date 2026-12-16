{-# LANGUAGE Haskell2010, MultiParamTypeClasses, FlexibleInstances, FlexibleContexts #-}
-- The haskell2010 roadmap's M22: a class of two parameters with
-- superclasses and a default method through them, instances found by
-- matching, a deferred context of a type other than a variable, a
-- constrained method, and overlapping instances whose methods use their
-- own head (GHC's tc176)
module Main (main) where

class (Show a, Eq b) => Convert a b where
  convert :: a -> b
  describe :: a -> b -> String
  describe x y = show x ++ (if convert x == y then " converts" else " does not convert")

instance Convert Int Bool where
  convert n = n /= 0

instance Convert [Char] Int where
  convert = length

instance Convert a b => Convert [a] [b] where
  convert = map convert

-- a superclass of a class of two parameters, through its dictionary
source :: Convert a b => a -> b -> String
source x _ = show x

-- no instance matches `Convert [a] b` yet: its context is inferred
twice x = convert [x, x]

class Pretty a where
  pretty :: a -> String
  same :: Eq a => a -> a -> String
  same x y = if x == y then pretty x else pretty x ++ "/" ++ pretty y

instance {-# OVERLAPPABLE #-} Pretty a => Pretty [a] where
  pretty xs = "[" ++ concatMap pretty xs ++ "]" ++ rest xs

instance {-# OVERLAPPING #-} Pretty [Char] where
  pretty s = show s

instance Pretty Int where
  pretty = show

-- the instance's own head is given in its methods
rest :: Pretty [a] => [a] -> String
rest xs = if length xs > 2 then pretty (drop 2 xs) else ""

main :: IO ()
main = do
  print (convert (3 :: Int) :: Bool)
  print (convert "four" :: Int)
  print (convert [0, 1 :: Int] :: [Bool])
  putStrLn (describe (2 :: Int) True)
  putStrLn (describe "two" (3 :: Int))
  putStrLn (source (7 :: Int) False)
  print (twice (1 :: Int) :: [Bool])
  putStrLn (pretty "hello")
  putStrLn (pretty [1, 2, 3, 4 :: Int])
  putStrLn (same (1 :: Int) 2)
  putStrLn (same "a" "a")
