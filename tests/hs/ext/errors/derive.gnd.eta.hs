-- GeneralizedNewtypeDeriving: a class of type constructors derived for a newtype whose field does not end in its
-- last parameter, so no type stands for the newtype less it; GHC 9.4.7 refuses it too ("cannot eta-reduce the
-- representation type enough").
module Main (main) where

class Sized f where
  size :: f a -> Int

instance Sized (Either b) where
  size _ = 1

newtype N a = N (Either a Int) deriving (Sized)

main :: IO ()
main = print (size (N (Left 'x')))
