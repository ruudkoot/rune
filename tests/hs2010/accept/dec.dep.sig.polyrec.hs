-- rows: dec.dep.sig.group.h2010 R21
-- Report 2010 4.5.1 and 4.4.1: a signed binding is used at its declared type. A use of `f` adds no dependency, so `g`
-- is a group before `f`'s and uses `f` at `Char` and at `Bool` (what R21(c) gave 98, 2010's text); and `depth` uses
-- itself at `Nested [a]`, recursion at another type that only a signature allows.
module Main (main) where

f :: a -> a
f x = const x (g 1)

g y = const y (f 'c', f True)

data Nested a = Flat a | Nest (Nested [a])

depth :: Nested a -> Int
depth (Flat _) = 0
depth (Nest n) = 1 + depth n

main :: IO ()
main = print (f True, g (2 :: Int), depth (Nest (Nest (Flat [[()]]))))
