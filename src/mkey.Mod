MODULE mkey;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* mkey: the keys of a bibliography's records, a line for each record
   with its place and its keys, for inv to make an index of.

   Ported from heirloom-doctools' refer/mkey1.c (main) and refer/glue5.c
   (err), at 2e9b0c6, under their licence, the Regents of the
   University of California's (LICENSE.d/BERKELEY.LICENSE). Their
   header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "mkey1.c	1.4	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What mkey does, as the C's (the keys themselves are RefKeys'):
   - Options come first, each a word of its own: -c file (the common
     words), -w (each file one record), -f list (the files' names, a
     line each), -i list (the fields left out), -lN (the least length,
     3 if N is not more than 0), -nN (the common words used), -kN (the
     keys a record has at most) and -s (keys with no labels). Others
     are passed over.
   - With no file and no -f, the keys of standard input, named "".
   - A file named that can't be read is "Error: No file X", exit 1,
     the keys of the files before it written; one of -f's list that
     can't be read is "Can't read X", and the rest go on.

   What poroff does differently (PLAN.md, Phase 13.2):
   - -f's names are its list's whole lines, where the C reads them in
     pieces of 199 bytes, each a name.
   - -c, -f or -i with nothing after it is as if it weren't given,
     where the C crashes for -i.
   - -f with a list that can't be read is "Error: No file X", exit 1,
     where the C crashes. *)

IMPORT S := RoffStrings, T := RefText, RefKeys, RoffInput, RoffOut,
  RoffDiag, RoffArgs, UnixErrors;

VAR
  o: RefKeys.Options;
  text, keys: T.Buffer;

PROCEDURE Error(msg-, arg-: ARRAY OF CHAR);
BEGIN
  RoffOut.Flush;
  RoffDiag.Start; RoffDiag.String("Error: "); RoffDiag.String(msg);
  RoffDiag.String(arg); RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Exit(1)
END Error;

(* The keys of the text, named name, written out *)
PROCEDURE DoFile(name-: ARRAY OF CHAR);
BEGIN
  T.Clear(keys);
  RefKeys.File(o, text.s^, text.len, name, keys);
  RoffOut.Bytes(keys.s^, keys.len)
END DoFile;

VAR
  k: INTEGER; inlist, name: S.String; r: RoffInput.Reader;
  err: UnixErrors.Error; line: S.String; len: LONGINT;

BEGIN
  text := T.New(); keys := T.New();
  RefKeys.Args(o, inlist, k);
  IF inlist # NIL THEN
    IF ~RoffInput.Open(inlist^, r, err) THEN Error("No file ", inlist^) END;
    line := NIL;
    WHILE RoffInput.ReadLine(r, line, len) DO
      IF line[len - 1] = 0AX THEN line[len - 1] := 0X END;
      name := S.New(line^);
      IF T.ReadFile(name^, text) THEN DoFile(name^)
      ELSE
        RoffOut.Flush;
        RoffDiag.Start; RoffDiag.String("Can't read "); RoffDiag.String(name^);
        RoffDiag.Ln; RoffDiag.End
      END
    END;
    RoffInput.Close(r)
  ELSIF k >= RoffArgs.count THEN
    r := RoffInput.OpenStdin("standard input");
    T.Clear(text); T.ReadAll(r, text); DoFile("")
  ELSE
    WHILE k < RoffArgs.count DO
      name := RoffArgs.Get(k); INC(k);
      IF ~T.ReadFile(name^, text) THEN Error("No file ", name^) END;
      DoFile(name^)
    END
  END;
  RoffDiag.Exit(0)
END mkey.
