-- Module System.Environment, chapter 39 of the Haskell 2010 Report, which
-- prints no code for it: rhc's library of Haskell 98's System, the names
-- 2010 gives this module, as provenance.tsv says. A modified version of the
-- Report and of 98's code, which does not define Haskell 2010: LICENSE says
-- what was changed.

module System.Environment (
    getArgs, getProgName, getEnv
  ) where

import PreludeRuntime                   -- the system's calls (rhc's)

getArgs                 :: IO [String]
getArgs                 =  command_arg_count >>= \n ->
                           mapM (\i -> command_arg i >>= return . primUnpackString) [0 .. n - 1]
getProgName             :: IO String
getProgName             =  command_name >>= \s -> return (base (primUnpackString s))
  where base f = case break (== '/') f of
                   (b, [])     -> b
                   (_, _:rest) -> base rest
getEnv                  :: String -> IO String
getEnv v                =  os_has_env (primPackString v) >>= \b ->
                           if b then os_getenv (primPackString v) >>= return . primUnpackString
                           else ioError (primMakeIOError DoesNotExist ("getEnv: " ++ v ++ ": no such variable") Nothing Nothing)
