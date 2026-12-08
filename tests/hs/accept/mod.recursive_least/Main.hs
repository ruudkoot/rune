-- rows: R161
-- Report 5 and 5.2: A and B import each other and export each other's module. At the least solution of the cycle's
-- exports, rhc's reading (R161), what the cycle's modules define still goes round it: A exports B's b as well as its
-- own a, and B exports A's a, so Main sees both through A alone. What no module of the cycle defines or imports is
-- not exported (errors/mod.exp.module.cycle). Written by hand: no oracle compiles a cycle as written (R94).
module Main (main) where

import A

main :: IO ()
main = print (a + b)
