module Data.Thing (thing, twice, Box (..), (<+>)) where

thing :: String
thing = "thing"

twice :: Int -> Int
twice = (* 2)

data Box a = Box { unbox :: a }

(<+>) :: Int -> Int -> Int
a <+> b = a * 10 + b
