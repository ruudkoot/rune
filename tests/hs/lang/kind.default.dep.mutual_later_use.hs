-- Report 4.6 (the haskell2010 roadmap's D47): a parameter whose kind only a later declaration of its own group
-- fixes. T and U are one group, each naming the other; T's f is applied in no field of T, and U's field applies T to
-- Maybe, so f is of kind * -> * for the whole group, not the default *. The same with a newtype in the group (N, by
-- V's N []) and with a synonym (S, by Syn's S Maybe).
module Main (main) where

data T f = T [U]
data U = U (T Maybe) | Stop

newtype N f = N [V]
data V = V (N []) | VStop

data S f = S Syn
type Syn = [S Maybe]

depth :: T f -> Int
depth (T us) = sum (map one us)
  where
    one (U t) = 1 + depth t
    one Stop = 0

depthN :: N f -> Int
depthN (N vs) = sum (map one vs)
  where
    one (V n) = 1 + depthN n
    one VStop = 0

size :: S f -> Int
size (S xs) = length xs + sum (map size xs)

main :: IO ()
main = do
  print (depth (T [U (T [U (T []), Stop]), Stop] :: T Maybe))
  print (depth (T [U (T [])] :: T []))
  print (depthN (N [V (N [V (N [])]), VStop] :: N Maybe))
  print (size (S [S [], S [S []]] :: S IO))
