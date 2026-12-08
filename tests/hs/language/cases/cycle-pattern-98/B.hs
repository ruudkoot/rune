{-# LANGUAGE Haskell2010 #-}
module B (p, q) where
import A (k)

p :: a -> a
(p, q) = (\x -> x, fst k)
