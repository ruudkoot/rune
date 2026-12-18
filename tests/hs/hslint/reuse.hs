{-# LANGUAGE Haskell2010, GeneralizedNewtypeDeriving, DerivingVia, DefaultSignatures #-}
-- The haskell2010 roadmap's M21b: instances that reuse another's
-- dictionary, cast whole (D37), GND's at a newtype's field and
-- DerivingVia's at a type written, and an instance that takes a default
-- whose signature has a context of its own: replay holds each reused
-- dictionary to HsLint's own representation of the type, refused by
-- `dict inst` with its fault, and the default's dictionaries to its
-- context, refused by `dict tuple` with its fault
module Main (main) where

class Size a where
  size :: a -> Int

instance Size Int where
  size n = n

newtype Twice = Twice Int

instance Size Twice where
  size (Twice n) = 2 * n

newtype Age = Age Int deriving (Show, Size)

newtype Pair = Pair Int deriving Size via Twice

class Describe a where
  describe :: a -> String
  default describe :: Show a => a -> String
  describe x = "<" ++ show x ++ ">"

instance Describe Age

main :: IO ()
main = putStrLn (show (size (Age 3), size (Pair 4)) ++ " " ++ describe (Age 5))
