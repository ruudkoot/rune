-- Module System.IO, chapter 41 of the Haskell 2010 Report, which prints no
-- code for it: rhc's library of Haskell 98's IO, the names 2010 gives this
-- module, base 4.3's withFile and fixIO, and hSetFileSize,
-- hIsTerminalDevice, hSetEcho, hGetEcho and hShow over a handle's parts
-- (D45) and Core's io primitives, as provenance.tsv says. A modified
-- version of the Report and of 98's code, which does not define Haskell
-- 2010: LICENSE says what was changed.

module System.IO (
    IO, fixIO,
    FilePath,
    Handle, stdin, stdout, stderr,
    withFile, openFile, IOMode(ReadMode, WriteMode, AppendMode, ReadWriteMode),
    hClose,
    readFile, writeFile, appendFile,
    hFileSize, hSetFileSize,
    hIsEOF, isEOF,
    BufferMode(NoBuffering, LineBuffering, BlockBuffering),
    hSetBuffering, hGetBuffering, hFlush,
    hGetPosn, hSetPosn, HandlePosn, hSeek, SeekMode(AbsoluteSeek, RelativeSeek, SeekFromEnd),
    hTell,
    hIsOpen, hIsClosed, hIsReadable, hIsWritable, hIsSeekable,
    hIsTerminalDevice, hSetEcho, hGetEcho,
    hShow,
    hWaitForInput, hReady, hGetChar, hGetLine, hLookAhead, hGetContents,
    hPutChar, hPutStr, hPutStrLn, hPrint,
    interact, putChar, putStr, putStrLn, print,
    getChar, getLine, getContents, readIO, readLn
    ) where

import Data.Ix(Ix)
import PreludeRuntime                      -- Handle, HandlePosn, IOError's details (rhc's)
import PreludeRuntime2010                  -- interact's and getLine's names (rhc's: D23)
import System.IO.Error (try)

-- Handle and HandlePosn are PreludeRuntime's (98's overlay ov.io.handles),
-- and their Eq and Show PreludeRuntime2010's


data IOMode      =  ReadMode | WriteMode | AppendMode | ReadWriteMode
                    deriving (Eq, Ord, Ix, Bounded, Enum, Read, Show)
data SeekMode    =  AbsoluteSeek | RelativeSeek | SeekFromEnd
                    deriving (Eq, Ord, Ix, Bounded, Enum, Read, Show)

openFile              :: FilePath -> IOMode -> IO Handle
openFile f m          =  primOpenFile f (fromEnum m)
hClose                :: Handle -> IO ()
hClose                =  primHClose

hFileSize             :: Handle -> IO Integer
hFileSize             =  primHFileSize
hIsEOF                :: Handle -> IO Bool
hIsEOF                =  primHIsEOF
isEOF                 :: IO Bool
isEOF                 =  hIsEOF stdin

hGetBuffering         :: Handle  -> IO BufferMode
hGetBuffering h       =  primHGetBuffering h >>= \(m, n) ->
                         return (if m == 0 then NoBuffering
                                 else if m == 1 then LineBuffering
                                 else BlockBuffering (if n > 0 then Just n else Nothing))
hFlush                :: Handle -> IO () 
hFlush                =  primHFlush
hGetPosn              :: Handle -> IO HandlePosn
hGetPosn              =  primHGetPosn
hSetPosn              :: HandlePosn -> IO () 
hSetPosn (HandlePosn h p) = primHSeek h 0 p
hSeek                 :: Handle -> SeekMode -> Integer -> IO () 
hSeek h m n           =  primHSeek h (fromEnum m) n
hTell                 :: Handle -> IO Integer
hTell h               =  primHGetPosn h >>= \(HandlePosn _ p) -> return p

hWaitForInput	      :: Handle -> Int -> IO Bool
hWaitForInput         =  primHWaitForInput
hReady                :: Handle -> IO Bool 
hReady h	      =  hWaitForInput h 0
hGetChar              :: Handle -> IO Char
hGetChar              =  primHGetChar
hLookAhead            :: Handle -> IO Char
hLookAhead            =  primHLookAhead
hGetContents          :: Handle -> IO String
hGetContents          =  primHGetContents
hPutChar              :: Handle -> Char -> IO ()
hPutChar              =  primHPutChar
hPutStr               :: Handle -> String -> IO ()
hPutStr               =  primHPutStr
hPutStrLn             :: Handle -> String -> IO ()
hPutStrLn h s         =  hPutStr h s >> hPutChar h '\n'
hPrint                :: Show a => Handle -> a -> IO ()
hPrint h x            =  hPutStrLn h (show x)

hIsOpen               :: Handle -> IO Bool
hIsOpen               =  primHIsOpen
hIsClosed             :: Handle -> IO Bool
hIsClosed             =  primHIsClosed
hIsReadable           :: Handle -> IO Bool
hIsReadable           =  primHIsReadable
hIsWritable           :: Handle -> IO Bool
hIsWritable           =  primHIsWritable
hIsSeekable           :: Handle -> IO Bool
hIsSeekable           =  primHIsSeekable

-- bracket, 98's, which 2010 no longer exports, for withFile: an exception
-- from closing the handle is raised by withFile rather than act's (41)

bracket        :: IO a -> (a -> IO b) -> (a -> IO c) -> IO c
bracket before after m = do
        x  <- before
        rs <- try (m x)
        after x
        case rs of
           Right r -> return r
           Left  e -> ioError e

-- fixIO: base 4.3's (System/IO.hs:459-465), the runtime's cell for its
-- IORef and interleave for unsafeInterleaveIO; the result forced before
-- the action gives it an error, where base's raises NonTermination
fixIO          :: (a -> IO a) -> IO a
fixIO k        =  do r      <- ref_new early
                     ans    <- interleave (ref_get r)
                     result <- k ans
                     ref_set r result
                     return result
  where early  =  error "System.IO.fixIO: the result is needed before it is given"

withFile       :: FilePath -> IOMode -> (Handle -> IO r) -> IO r
withFile name mode = bracket (openFile name mode) hClose

-- the handle open, neither semi-closed nor closed (PreludeRuntime's checkOpen)
usable                :: Handle -> String -> IO ()
usable h what         =  checkOpen h what (const True)

-- hSetFileSize: base 4.3's (GHC/IO/Handle.hs:123-131), a closed or
-- semi-closed handle refused, what a writable one holds written first,
-- then the file cut or extended to the size
hSetFileSize          :: Handle -> Integer -> IO ()
hSetFileSize h n      = do
    usable h "hSetFileSize"
    if handleWrites h then flushed h "hSetFileSize" else return ()
    r <- h_set_size (handleFd h) (fromInteger n)
    if r < 0 then sys_errno >>= primFailWith "hSetFileSize" (Just h) (Just (handleName h))
      else return ()

-- the terminal operations: base 4.3's (GHC/IO/Handle.hs:511-542), the echo
-- of a handle that is not a terminal's False, and set to nothing
hIsTerminalDevice     :: Handle -> IO Bool
hIsTerminalDevice h   =  usable h "hIsTerminalDevice" >> h_is_terminal (handleFd h)

hSetEcho              :: Handle -> Bool -> IO ()
hSetEcho h on         = do
    t <- hIsTerminalDevice h
    if not t then return ()
      else h_set_echo (handleFd h) on >>= \r ->
           if r < 0 then sys_errno >>= primFailWith "hSetEcho" (Just h) (Just (handleName h))
             else return ()

hGetEcho              :: Handle -> IO Bool
hGetEcho h            = do
    t <- hIsTerminalDevice h
    if not t then return False
      else h_get_echo (handleFd h) >>= \r ->
           if r < 0 then sys_errno >>= primFailWith "hGetEcho" (Just h) (Just (handleName h))
             else return (r == 1)

-- hShow: base 4.3's text (GHC/IO/Handle.hs:703-737, GHC/IO/Handle/Types.hs:
-- 408-416), "{closed}" of a closed handle; a block's size where the program
-- set none is the system's, which rhc does not know, so "block (system)"; a
-- file's handle that writes and does not seek is in AppendMode
hShow                 :: Handle -> IO String
hShow h               = do
    st <- ref_get (handleState h)
    mode <- ref_get (handleMode h)
    size <- ref_get (handleSize h)
    let kind | st == 1                         = "semi-closed"
             | handleReads h && handleWrites h = "read-writable"
             | handleReads h                   = "readable"
             | not (handleSeeks h) && handleFd h > 2 = "writable (append)"
             | otherwise                       = "writable"
        buffering = case mode of
                      0 -> "none"
                      1 -> "line"
                      _ -> "block (" ++ (if size > 0 then show size else "system") ++ ")"
    return (if st == 2 then "{closed}"
            else "{loc=" ++ handleName h ++ ",type=" ++ kind ++ ",buffering=" ++ buffering ++ "}")
