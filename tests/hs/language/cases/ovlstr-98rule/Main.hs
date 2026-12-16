{-# LANGUAGE OverloadedStrings #-}
-- A module of Haskell 98 reads no name of its header but an edition's (D6):
-- OverloadedStrings is not on here, and X1's probe prints 3
module Main where
class C a where
  c :: a -> Int
instance C [b] where
  c = length
main :: IO ()
main = print (c "abc")
