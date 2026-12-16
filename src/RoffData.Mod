MODULE RoffData;
(* RoffData: where the tools' data and helpers are. The data is laid out
   as upstream's mk.config lays out its LIBDIR, but for its doctools
   level, which poroff's own directory has no need of (PLAN.md, decision
   7, and Phase 17.6), in dataDir: macros in tmac, fonts in font
   (PostScript's in font/devpost/postscript), terminal tables in nterm,
   hyphenation patterns in hyphen, and grap's grap.defines, ptx's eign
   and vgrind's vgrindefs in the directory itself. The programs only
   poroff's commands run are in libexecDir: vfontedpr, and refer's
   helpers in reftools (refDir), as upstream's REFDIR. refer's default
   index, written in the machine's format, is in indexDir, as papers/Ind
   (refIndex). The three are apart as the FHS keeps them (Phase 17.7).

   binDir is where the commands are, and Command gives one's installed
   name there, with the prefix `make install PROGRAM_PREFIX=` gave it
   (Phase 17.5), for roffbib and vgrind, which run them as upstream's
   scripts run them from @BINDIR@.

   The directories are written in at build time (RoffConfig, generated
   by tools/mkconfig): the build tree's for the tests, the installed
   ones for `make install`. A tool's options and environment (-F, -M,
   TROFFMACS ...) override these as the C's do; that is the tool's to
   do.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffConfig, RoffStrings;

VAR
  dataDir-, macDir-, fontDir-, pstDir-, tabDir-, hypDir-, grapDefs-,
    eign-, vgrindefs-, libexecDir-, refDir-, indexDir-, refIndex-,
    binDir-: RoffStrings.String;

PROCEDURE Under(dir-: ARRAY OF CHAR; sub-: ARRAY OF CHAR): RoffStrings.String;
BEGIN
  RETURN RoffStrings.Concat3(dir, "/", sub)
END Under;

(* The command name's path as installed: binDir/<prefix>name *)
PROCEDURE Command*(name-: ARRAY OF CHAR): RoffStrings.String;
  VAR prefixed: RoffStrings.String;
BEGIN
  prefixed := RoffStrings.Concat(RoffConfig.ProgramPrefix, name);
  RETURN Under(binDir^, prefixed^)
END Command;

BEGIN
  dataDir := RoffStrings.New(RoffConfig.DataDir);
  macDir := Under(dataDir^, "tmac");
  fontDir := Under(dataDir^, "font");
  pstDir := Under(fontDir^, "devpost/postscript");
  tabDir := Under(dataDir^, "nterm");
  hypDir := Under(dataDir^, "hyphen");
  grapDefs := Under(dataDir^, "grap.defines");
  eign := Under(dataDir^, "eign");
  vgrindefs := Under(dataDir^, "vgrindefs");
  libexecDir := RoffStrings.New(RoffConfig.LibexecDir);
  refDir := Under(libexecDir^, "reftools");
  indexDir := RoffStrings.New(RoffConfig.IndexDir);
  refIndex := Under(indexDir^, "papers/Ind");
  binDir := RoffStrings.New(RoffConfig.BinDir)
END RoffData.
