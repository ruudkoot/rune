{-# LANGUAGE Haskell2010, ConstrainedClassMethods #-}
-- a method's context constrains its class's variable
module Main (main) where

class Collection c where
  cinsert :: c -> [c] -> [c]
  cmember :: Eq c => c -> [c] -> Bool

instance Collection Int where
  cinsert = (:)
  cmember = elem

main :: IO ()
main = print (cmember (2 :: Int) (cinsert 2 []), cmember (3 :: Int) [])
