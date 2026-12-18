{-# LANGUAGE Haskell98 #-}
-- a file that asks for Haskell 98 refuses a pattern guard, whatever the command line says
module Main where
f :: Maybe Int -> Int
f m | Just k <- m = k
    | otherwise = 0
main :: IO ()
main = print (f Nothing)
