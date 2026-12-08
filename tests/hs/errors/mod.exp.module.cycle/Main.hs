-- rows: R161
-- Report 5.2 and 5: A and B export each other's module and import nothing else of the program; C defines c, which
-- Main imports qualified alone. A larger solution than the least has A and B export c, each because the other does
-- (hs/names/cyc, 7 pairs at the greatest fixpoint, which rhc no longer has; with the library read, that fixpoint gave
-- them every entity of the program, and refused both for names exported twice). At the least, rhc's reading (R161),
-- A does not export c, and Main's c is not in scope. Written by hand: no oracle compiles a cycle as written (R94).
module Main (main) where

import A
import qualified C

main :: IO ()
main = print c
