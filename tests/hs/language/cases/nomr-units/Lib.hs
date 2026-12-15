{-# LANGUAGE NoMonomorphismRestriction #-}
-- generalised bindings, a pattern binding's with its dictionary, used from another module through the store
module Lib (inc, scale, big) where
Just inc = Just (+ 1)
[scale] = [\k x -> k * x]
big = 2^64
