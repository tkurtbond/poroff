MODULE indxbib;
(*
 * Translated from a shell script to Oberon-2 for poroff, from the
 * Heirloom Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* indxbib: an inverted index of bibliographies, for refer, lookbib
   and hunt: mkey's keys of the files, made into an index by inv.

   Ported from heirloom-doctools' refer/indxbib.sh, at 2e9b0c6, under
   its licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright 1988 Sun Microsystems, Inc. All rights reserved.
	Use is subject to license terms.

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	from OpenSolaris "indxbib.sh	1.5	05/06/03 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)indxbib.sh	1.3 (gritter) 10/22/05

   What indxbib does, as the C's:
   - indxbib [mkey's options] database [file ...]: the keys of the
     files, the first of them database itself, as mkey makes them
     (RefKeys), made into a new index by inv with its defaults (a
     table of 256 hashes, no .id), written as database.ia, .ib and
     .ic, each made first as _database's and renamed.
   - With no argument, a usage on standard output, and status 0.

   What poroff does differently (PLAN.md, Phase 13.2), the script
   being one program (#2a):
   - A file that can't be read is "Error: No file X", exit 1, and no
     index is made (#3b), where the C makes an index of the files
     before it and exits 0.
   - The database's name is the first argument after mkey's options,
     where the C takes the first argument, an option or not, and
     makes an index named for it; with no argument after the options
     there is the usage.
   - The temporary files of a database in another directory are made
     in that directory, _ put before its last part, where the C puts
     _ before the whole path, so can't make them.
   - A new index is made even if _database's files are there, where
     the C's inv adds to them. *)

IMPORT S := RoffStrings, T := RefText, RefKeys, RefInv, RoffInput,
  RoffOut, RoffDiag, RoffArgs, UnixErrors, UnixFiles;

CONST
  Hashes = 256;	(* inv's table *)

VAR
  o: RefKeys.Options;
  text, keys: T.Buffer;
  x: RefInv.Index;
  name, temp: S.String;	(* the database's name, and _name's *)

PROCEDURE Error(msg-, arg-: ARRAY OF CHAR);
BEGIN
  RoffOut.Flush;
  RoffDiag.Start; RoffDiag.String("Error: "); RoffDiag.String(msg);
  RoffDiag.String(arg); RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Exit(1)
END Error;

PROCEDURE Usage;
BEGIN
  RoffOut.String("Usage:  indxbib database [ ... ]"); RoffOut.Ln;
  RoffOut.Char(09X); RoffOut.String("first argument is the basename for indexes");
  RoffOut.Ln;
  RoffOut.Char(09X);
  RoffOut.String("indexes will be called database.{ia,ib,ic}"); RoffOut.Ln;
  RoffDiag.Exit(0)
END Usage;

(* The keys of the file named name appended to keys; FALSE if it can't
   be read *)
PROCEDURE DoFile(name-: ARRAY OF CHAR): BOOLEAN;
BEGIN
  IF ~T.ReadFile(name, text) THEN RETURN FALSE END;
  RefKeys.File(o, text.s^, text.len, name, keys);
  RETURN TRUE
END DoFile;

(* The index's file ext written as _name's, then renamed name's *)
PROCEDURE Write(ext-: ARRAY OF CHAR; b: T.Buffer);
  VAR from, to: S.String; err: UnixErrors.Error;
BEGIN
  from := S.Concat(temp^, ext); to := S.Concat(name^, ext);
  IF ~T.WriteFile(from^, b, FALSE) THEN Error("Can't write ", from^) END;
  IF ~UnixFiles.Rename(from^, to^, err) THEN Error("Can't write ", to^) END
END Write;

VAR
  k: INTEGER; inlist, file, line, base: S.String; r: RoffInput.Reader;
  err: UnixErrors.Error; len: LONGINT;

BEGIN
  IF RoffArgs.count < 2 THEN Usage END;
  text := T.New(); keys := T.New();
  RefKeys.Args(o, inlist, k);
  IF k >= RoffArgs.count THEN Usage END;
  name := RoffArgs.Get(k);
  base := S.Basename(name^);
  temp := S.Sub(name^, 0, S.Length(name^) - S.Length(base^));
  temp := S.Concat3(temp^, "_", base^);
  IF inlist # NIL THEN
    (* as mkey: -f's list in place of the files *)
    IF ~RoffInput.Open(inlist^, r, err) THEN Error("No file ", inlist^) END;
    line := NIL;
    WHILE RoffInput.ReadLine(r, line, len) DO
      IF line[len - 1] = 0AX THEN line[len - 1] := 0X END;
      file := S.New(line^);
      IF ~DoFile(file^) THEN
        RoffDiag.Start; RoffDiag.String("Can't read "); RoffDiag.String(file^);
        RoffDiag.Ln; RoffDiag.End
      END
    END;
    RoffInput.Close(r)
  ELSE
    WHILE k < RoffArgs.count DO
      file := RoffArgs.Get(k); INC(k);
      IF ~DoFile(file^) THEN Error("No file ", file^) END
    END
  END;
  RefInv.Make(keys.s^, keys.len, Hashes, FALSE, 0, x);
  Write(".ia", x.ia);
  Write(".ib", x.ib);
  Write(".ic", x.ic);
  RoffDiag.Exit(0)
END indxbib.
