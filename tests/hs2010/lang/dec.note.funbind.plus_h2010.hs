-- rows: dec.note.funbind.paren
-- Report 2010 4.4.3.1: x + 1 = ... binds + (funlhs -> pat varop pat), and (x + y) z = ... binds + of three arguments
-- (funlhs -> ( funlhs ) apat). Haskell 2010's copy of tests/hs/lang/dec.note.funbind.plus, without its n+k bindings,
-- which 2010 removes: (x + 1) = ... (98's dec.note.patbind.npk, 2010's refused dec.note.patbind.npk.h2010) and
-- (n + 1) * y = ... (dec.note.funbind.star), whose (n + 1) is no pattern in 2010.
module Main (main) where

import Prelude hiding ((+), (*))
import qualified Prelude as P

main :: IO ()
main = do
  print (let { a + 1 = a P.* 10 } in 7 + 1 :: Int)
  print (let { (a + b) c = a P.+ b P.+ c } in (+) 1 2 3 :: Int)
