{-# LANGUAGE Haskell2010 #-}
-- a type with `forall` inside it in a module of 2010 without RankNTypes:
-- `forall` a type variable, and the `.` after the type it begins left
-- unread, with D11's hint
module Main (main) where

both :: (forall a. a -> a) -> (Int, Bool)
both f = (f 1, f True)

main :: IO ()
main = print (both id)
