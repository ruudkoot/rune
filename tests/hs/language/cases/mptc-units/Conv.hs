{-# LANGUAGE Haskell2010, MultiParamTypeClasses, FlexibleInstances, FlexibleContexts #-}
-- M22: a class of two parameters with superclasses, instances found by
-- matching, and overlapping instances, used from another module
module Conv where

class (Show a, Eq b) => Convert a b where
  convert :: a -> b

instance Convert Int Bool where
  convert n = n /= 0

instance Convert [Char] Int where
  convert = length

instance Convert a b => Convert [a] [b] where
  convert = map convert

class Describe a where
  describe :: a -> String

instance {-# OVERLAPPABLE #-} Show a => Describe [a] where
  describe xs = "a list of " ++ show (length xs)

instance {-# OVERLAPPING #-} Describe [Char] where
  describe s = "the string " ++ s

-- a superclass of a class of two parameters, through its dictionary
showSource :: Convert a b => a -> b -> String
showSource x _ = show x
