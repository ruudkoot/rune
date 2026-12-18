-- Report 8.5.1: a static import without `&` is a C function, at a type that is no function's too: `pid :: Int`
-- calls the nullary getpid, once, as a value of the top level; in IO, at each run of the action.
module Main (main) where

foreign import ccall "unistd.h getpid" pid :: Int
foreign import ccall "unistd.h getpid" getPid :: IO Int

main :: IO ()
main = do
  p <- getPid
  print (pid > 0, pid == pid, p == pid)
