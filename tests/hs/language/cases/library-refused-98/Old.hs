{-# LANGUAGE Haskell98 #-}
-- a module of Haskell 98 in a program of 2010, whose library has no `Monad`
module Old (twice) where
import Monad (join)

twice :: [a] -> [a]
twice xs = join [xs, xs]
