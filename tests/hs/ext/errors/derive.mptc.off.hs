-- Without MultiParamTypeClasses a class in a deriving clause is given no type before the data type's: a 98 module
-- refuses the type there as before. GHC 9.4.7 refuses it too ("not a unary constraint").
module Main (main) where

class C a where
  op :: a -> a

newtype T = T Char deriving (C Int)

main :: IO ()
main = print 'x'
