-- MultiParamTypeClasses: a deriving clause that names a class of two parameters alone gives it the newtype only,
-- where it takes two types; GHC 9.4.7 refuses it too ("not a unary constraint").
module Main (main) where

class C a b where
  op :: a -> b -> b

instance C Int Char where
  op _ x = x

newtype T = T Char deriving (C)

main :: IO ()
main = print 'x'
