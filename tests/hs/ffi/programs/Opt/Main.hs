-- E10's item 2 (results/E10/progs/Opt.hs), for Haskell 2010: what the optimiser does with foreign calls. Every
-- observation is a line C's puts writes, in C's order; the program ends with fflush(NULL). A pure import of puts
-- (pure_puts) is a probe of when a pure call runs: 8.4.3 makes such an import undefined behaviour, which is what makes
-- it an honest probe of evaluation.
module Main (main) where

import Foreign.Ptr
import Foreign.C.Types (CInt(..))
import Foreign.C.String (CString, newCString)

foreign import ccall "puts" c_puts :: CString -> IO CInt
foreign import ccall "puts" pure_puts :: CString -> CInt
foreign import ccall "fflush" c_fflush :: Ptr () -> IO CInt
foreign import ccall "abs" c_abs :: CInt -> CInt

say :: String -> IO ()
say m = newCString m >>= c_puts >> return ()

-- D51's core-cheap and M24's strictness see these through the simplifier
lazyIf :: Bool -> CString -> CInt
lazyIf b s = let y = pure_puts s in if b then y else 0

pick :: CInt -> CInt -> CInt
pick a b = if a > 0 then a else b

twice :: CString -> CInt
twice s = let z = pure_puts s in z + z

loop :: Int -> CString -> CInt -> CInt
loop 0 _ acc = acc
loop n s acc = loop (n - 1) s (acc + pure_puts s)

main :: IO ()
main = do
  say "1 io: three calls in order"
  a <- newCString "  io A"
  b <- newCString "  io B"
  _ <- c_puts a
  _ <- c_puts b
  _ <- c_puts a
  say "2 io: one action run twice, one never run, one seq'd"
  let act = c_puts a
  _ <- act
  _ <- act
  never <- newCString "  NEVER (an action not run)"
  let unused = c_puts never
  unused `seq` return ()
  say "3 io: a result discarded by >>, and one bound and unused"
  c_puts b >> return ()
  r <- c_puts b
  say "4 pure: a let not demanded (lazyIf False)"
  p1 <- newCString "  WRONG: lazyIf False ran pure_puts"
  lazyIf False p1 `seq` return ()
  say "5 pure: a let demanded (lazyIf True): one line"
  p2 <- newCString "  pure lazyIf True"
  lazyIf True p2 `seq` return ()
  say "6 pure: an argument pick does not demand"
  p3 <- newCString "  WRONG: pick forced its second argument"
  pick 1 (pure_puts p3) `seq` return ()
  say "7 pure: one let used twice (shared: one line)"
  p4 <- newCString "  pure shared"
  twice p4 `seq` return ()
  say "8 pure: the same call in a loop of 3 (3 lines unless floated, 1 if floated)"
  p5 <- newCString "  pure loop"
  loop 3 p5 0 `seq` return ()
  say "9 pure: strict in its argument, lazily applied"
  let q = c_abs (error "WRONG: an argument forced before the call was demanded")
  pick 1 q `seq` say "  q left unevaluated"
  say "10 end"
  _ <- c_fflush nullPtr
  return ()
