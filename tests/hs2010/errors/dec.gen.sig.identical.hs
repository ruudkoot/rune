-- rows: R21
-- Report 2010 4.5.2: the signatures of several variables of one declaration group have contexts identical up to
-- renaming. Under 2010's groups (4.5.1, D16) a signed variable makes no dependency, so two signed variables share a
-- group only by one binding: here f and g, of the contexts Eq a and Ord a, by one pattern binding, which is refused.
-- rhc refuses it by 4.5.5 first (R19): a context on a variable of a pattern binding that is not simple, which 4.5.2's
-- rule (R21(b)) would refuse in turn, the contexts unequal.
module Main (main) where

f :: Eq a => a -> Bool
g :: Ord a => a -> Bool
(f, g) = (\x -> x == x, \y -> y < y)

main :: IO ()
main = print (f 'c', g True)
